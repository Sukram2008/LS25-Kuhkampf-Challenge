-- Server-side, clean-room tracker for the five Kuh-Kampf animal-care metrics.
-- It records raw exposure units; scoring is performed separately by KuhkampfScoring.
KuhkampfPolicyTracker = CpObject()

local METRICS = { "feeding", "conditions", "space", "bedding" }

local function numberOrNil(value)
    if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
        return value
    end
    return nil
end

local function newFarmData()
    return {
        cows = 0,
        calves = 0,
        metricAnimalHours = { feeding = 0, conditions = 0, space = 0, bedding = 0 },
        feedShortageAnimalHours = 0,
        lowProductivityAnimalHours = 0,
        spaceViolationAnimalHours = 0,
        strawShortageAnimalHours = 0,
        manureUtilizationSum = 0,
        manureObservations = 0,
        sampledHours = 0
    }
end

function KuhkampfPolicyTracker:init(settings)
    self.settings = settings or {}
    self.farms = {}
end

function KuhkampfPolicyTracker:getFarmData(farmId)
    if farmId == nil then return nil end
    if self.farms[farmId] == nil then self.farms[farmId] = newFarmData() end
    return self.farms[farmId]
end

function KuhkampfPolicyTracker.getCowSpace(ageMonths)
    ageMonths = numberOrNil(ageMonths)
    if ageMonths == nil then return nil end
    return 2 + 4 * math.max(0, math.min(ageMonths, 24)) / 24
end

local function getAnimalCountAndAge(husbandry)
    local clusters = husbandry.getClusters and husbandry:getClusters() or nil
    if type(clusters) ~= "table" then return nil end
    local count, calves = 0, 0
    local calfAgeLimit = tonumber(KuhkampfPolicyTracker.CALF_AGE_LIMIT_MONTHS) or 12
    local desiredSpace = 0
    for _, cluster in pairs(clusters) do
        if cluster and cluster.getNumAnimals and cluster.getAge then
            local animals = numberOrNil(cluster:getNumAnimals())
            local age = numberOrNil(cluster:getAge())
            if animals == nil or age == nil then return nil end
            count = count + animals
            if age < calfAgeLimit then calves = calves + animals end
            local perAnimalSpace = KuhkampfPolicyTracker.getCowSpace(age)
            if perAnimalSpace == nil then return nil end
            desiredSpace = desiredSpace + animals * perAnimalSpace
        end
    end
    return count, calves, desiredSpace
end

local function readFoodLevel(husbandry, animalType)
    local foodSpec = husbandry.spec_husbandryFood
    if foodSpec == nil or type(foodSpec.fillLevels) ~= "table" then return nil end
    local total = 0
    local meadow = husbandry.spec_husbandryMeadow
    if meadow and meadow.info and numberOrNil(meadow.info.value) then
        total = meadow.info.value
    end
    local system = g_currentMission and g_currentMission.animalFoodSystem
    if system == nil or system.getAnimalFood == nil then return nil end
    local food = system:getAnimalFood(animalType)
    if food == nil or type(food.groups) ~= "table" then return nil end
    for _, group in pairs(food.groups) do
        if type(group.fillTypes) ~= "table" then return nil end
        for _, fillType in pairs(group.fillTypes) do
            local level = numberOrNil(foodSpec.fillLevels[fillType])
            if level == nil then return nil end
            total = total + level
        end
    end
    return total
end

local function readStrawLevel(husbandry)
    local foodSpec = husbandry.spec_husbandryFood
    local strawIndex = FillType and FillType.STRAW or nil
    if foodSpec and foodSpec.fillLevels and strawIndex ~= nil then
        return numberOrNil(foodSpec.fillLevels[strawIndex])
    end
    local infos = husbandry.getConditionInfos and husbandry:getConditionInfos() or nil
    if type(infos) == "table" then
        for _, info in pairs(infos) do
            if type(info) == "table" and (info.fillType == strawIndex or info.fillTypeIndex == strawIndex) then
                return numberOrNil(info.value)
            end
        end
    end
    return nil
end

local function readProductivity(husbandry)
    local infos = husbandry.getConditionInfos and husbandry:getConditionInfos() or nil
    if type(infos) ~= "table" then return nil end
    local first = infos[1]
    if type(first) == "table" then return numberOrNil(first.value) end
    return nil
end

local function readNavigableArea(husbandry)
    local animalSpec = husbandry.spec_husbandryAnimals
    if animalSpec == nil or animalSpec.navigationMesh == nil or type(getNavMeshSurfaceArea) ~= "function" then
        return nil
    end
    local ok, area = pcall(getNavMeshSurfaceArea, animalSpec.navigationMesh)
    if not ok then return nil end
    return numberOrNil(area)
end

function KuhkampfPolicyTracker:recordObservation(farmId, sample)
    local data = self:getFarmData(farmId)
    if data == nil or type(sample) ~= "table" then return false end
    local animals = numberOrNil(sample.cows)
    if animals == nil or animals < 0 then return false end
    data.cows = data.cows + animals
    data.calves = data.calves + (numberOrNil(sample.calves) or 0)

    local measurements = {
        feeding = { sample.totalFood, "feedShortageAnimalHours" },
        conditions = { sample.productivity, "lowProductivityAnimalHours" },
        space = { sample.navigableArea and sample.desiredSpace and (sample.navigableArea - sample.desiredSpace), "spaceViolationAnimalHours" },
        bedding = { sample.straw, "strawShortageAnimalHours" }
    }
    for _, metric in ipairs(METRICS) do
        local value = numberOrNil(measurements[metric][1])
        if value ~= nil then
            data.metricAnimalHours[metric] = data.metricAnimalHours[metric] + animals
            local failed = false
            if metric == "feeding" or metric == "bedding" then failed = value <= 0 end
            if metric == "conditions" then failed = value < (tonumber(self.settings.lowProductivityThreshold) or 0.40) end
            if metric == "space" then failed = value < 0 end
            if failed then data[measurements[metric][2]] = data[measurements[metric][2]] + animals end
        end
    end

    local utilization = numberOrNil(sample.manureUtilization)
    if utilization ~= nil and utilization >= 0 then
        data.manureUtilizationSum = data.manureUtilizationSum + math.min(utilization, 1)
        data.manureObservations = data.manureObservations + 1
    end
    return true
end

local function getManureUtilizationByFarm()
    local totals = {}
    local placeables = g_currentMission and g_currentMission.placeableSystem and g_currentMission.placeableSystem.placeables or {}
    for _, placeable in pairs(placeables) do
        if placeable and not placeable.isDeleted and not placeable.isDeleting and placeable.getOwnerFarmId then
            local farmId = placeable:getOwnerFarmId()
            local storage = placeable.spec_husbandry and placeable.spec_husbandry.storage or nil
            if storage == nil and placeable.spec_manureHeap then
                storage = placeable.spec_manureHeap.manureHeap
            end
            local manureIndex = FillType and FillType.MANURE or nil
            if farmId ~= nil and storage ~= nil and manureIndex ~= nil then
                local fillLevels = storage.fillLevels
                local stored = fillLevels and numberOrNil(fillLevels[manureIndex]) or nil
                local capacity = storage.getCapacity and numberOrNil(storage:getCapacity(manureIndex)) or nil
                if capacity == nil and storage.capacities then capacity = numberOrNil(storage.capacities[manureIndex]) end
                if stored ~= nil and capacity ~= nil and capacity > 0 then
                    totals[farmId] = totals[farmId] or { stored = 0, capacity = 0 }
                    totals[farmId].stored = totals[farmId].stored + stored
                    totals[farmId].capacity = totals[farmId].capacity + capacity
                end
            end
        end
    end
    local ratios = {}
    for farmId, total in pairs(totals) do
        if total.capacity > 0 then ratios[farmId] = total.stored / total.capacity end
    end
    return ratios
end

function KuhkampfPolicyTracker:sampleHour()
    if g_currentMission == nil or g_currentMission.husbandrySystem == nil then return end
    local farmSamples = {}
    for farmId, data in pairs(self.farms) do
        data.cows = 0
        data.calves = 0
        farmSamples[farmId] = true
    end
    local husbandries = g_currentMission.husbandrySystem.placeables or {}
    for _, husbandry in pairs(husbandries) do
        if husbandry and not husbandry.isDeleted and not husbandry.isDeleting
            and husbandry.spec_husbandryFood and husbandry.spec_husbandryAnimals
            and husbandry.spec_husbandryFood.animalTypeIndex == (AnimalType and AnimalType.COW) then
            local farmId = husbandry.getOwnerFarmId and husbandry:getOwnerFarmId() or nil
            local cows, calves, desiredSpace = getAnimalCountAndAge(husbandry)
            if farmId ~= nil and cows ~= nil and cows > 0 then
                local food = readFoodLevel(husbandry, AnimalType.COW)
                local straw = readStrawLevel(husbandry)
                local productivity = readProductivity(husbandry)
                local area = readNavigableArea(husbandry)
                self:recordObservation(farmId, {
                    cows = cows,
                    calves = calves,
                    totalFood = food,
                    straw = straw,
                    productivity = productivity,
                    navigableArea = area,
                    desiredSpace = area ~= nil and desiredSpace or nil
                })
                farmSamples[farmId] = true
            end
        end
    end

    local manureRatios = getManureUtilizationByFarm()
    for farmId, ratio in pairs(manureRatios) do
        local data = self:getFarmData(farmId)
        data.manureUtilizationSum = data.manureUtilizationSum + math.min(ratio, 1)
        data.manureObservations = data.manureObservations + 1
        farmSamples[farmId] = true
    end
    for farmId in pairs(farmSamples) do
        local data = self:getFarmData(farmId)
        data.sampledHours = data.sampledHours + 1
    end
end

function KuhkampfPolicyTracker:getPolicyRaw(farmId)
    local data = self.farms[farmId]
    if data == nil then return nil end
    local utilization = data.manureObservations > 0 and data.manureUtilizationSum / data.manureObservations or nil
    return {
        metricAnimalHours = data.metricAnimalHours,
        feedShortageAnimalHours = data.feedShortageAnimalHours,
        lowProductivityAnimalHours = data.lowProductivityAnimalHours,
        spaceViolationAnimalHours = data.spaceViolationAnimalHours,
        strawShortageAnimalHours = data.strawShortageAnimalHours,
        manureUtilization = utilization,
        cows = data.cows,
        calves = data.calves,
        sampledHours = data.sampledHours
    }
end

function KuhkampfPolicyTracker.registerXmlSchema(xmlSchema, baseKey)
    local key = baseKey .. ".farm(?)"
    for _, name in ipairs({ "feedingAnimalHours", "conditionsAnimalHours", "spaceAnimalHours", "beddingAnimalHours" }) do
        xmlSchema:register(XMLValueType.FLOAT, key .. "#" .. name, "Observed animal-hours", 0)
    end
    for _, name in ipairs({ "feedShortageAnimalHours", "lowProductivityAnimalHours", "spaceViolationAnimalHours", "strawShortageAnimalHours", "cows", "calves", "sampledHours", "manureObservations" }) do
        xmlSchema:register(XMLValueType.FLOAT, key .. "#" .. name, "Challenge raw statistic", 0)
    end
    xmlSchema:register(XMLValueType.FLOAT, key .. "#manureUtilizationSum", "Sum of hourly manure-capacity ratios", 0)
    xmlSchema:register(XMLValueType.INT, key .. "#farmId", "Farm ID", nil, true)
end

function KuhkampfPolicyTracker:saveToXMLFile(xmlFile, baseKey)
    local index = 0
    for farmId, data in pairs(self.farms) do
        local key = string.format("%s.farm(%d)", baseKey, index)
        xmlFile:setValue(key .. "#farmId", farmId)
        xmlFile:setValue(key .. "#feedingAnimalHours", data.metricAnimalHours.feeding)
        xmlFile:setValue(key .. "#conditionsAnimalHours", data.metricAnimalHours.conditions)
        xmlFile:setValue(key .. "#spaceAnimalHours", data.metricAnimalHours.space)
        xmlFile:setValue(key .. "#beddingAnimalHours", data.metricAnimalHours.bedding)
        xmlFile:setValue(key .. "#feedShortageAnimalHours", data.feedShortageAnimalHours)
        xmlFile:setValue(key .. "#lowProductivityAnimalHours", data.lowProductivityAnimalHours)
        xmlFile:setValue(key .. "#spaceViolationAnimalHours", data.spaceViolationAnimalHours)
        xmlFile:setValue(key .. "#strawShortageAnimalHours", data.strawShortageAnimalHours)
        xmlFile:setValue(key .. "#cows", data.cows)
        xmlFile:setValue(key .. "#calves", data.calves)
        xmlFile:setValue(key .. "#sampledHours", data.sampledHours)
        xmlFile:setValue(key .. "#manureUtilizationSum", data.manureUtilizationSum)
        xmlFile:setValue(key .. "#manureObservations", data.manureObservations)
        index = index + 1
    end
end

function KuhkampfPolicyTracker:loadFromXMLFile(xmlFile, baseKey)
    xmlFile:iterate(baseKey .. ".farm", function(_, key)
        local farmId = xmlFile:getValue(key .. "#farmId")
        if farmId ~= nil then
            local data = newFarmData()
            data.metricAnimalHours.feeding = xmlFile:getValue(key .. "#feedingAnimalHours", 0)
            data.metricAnimalHours.conditions = xmlFile:getValue(key .. "#conditionsAnimalHours", 0)
            data.metricAnimalHours.space = xmlFile:getValue(key .. "#spaceAnimalHours", 0)
            data.metricAnimalHours.bedding = xmlFile:getValue(key .. "#beddingAnimalHours", 0)
            data.feedShortageAnimalHours = xmlFile:getValue(key .. "#feedShortageAnimalHours", 0)
            data.lowProductivityAnimalHours = xmlFile:getValue(key .. "#lowProductivityAnimalHours", 0)
            data.spaceViolationAnimalHours = xmlFile:getValue(key .. "#spaceViolationAnimalHours", 0)
            data.strawShortageAnimalHours = xmlFile:getValue(key .. "#strawShortageAnimalHours", 0)
            data.cows = xmlFile:getValue(key .. "#cows", 0)
            data.calves = xmlFile:getValue(key .. "#calves", 0)
            data.sampledHours = xmlFile:getValue(key .. "#sampledHours", 0)
            data.manureUtilizationSum = xmlFile:getValue(key .. "#manureUtilizationSum", 0)
            data.manureObservations = xmlFile:getValue(key .. "#manureObservations", 0)
            self.farms[farmId] = data
        end
    end)
end

KuhkampfPolicyTracker.CALF_AGE_LIMIT_MONTHS = 12
