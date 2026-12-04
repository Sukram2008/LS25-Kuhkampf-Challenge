---@class ChallengeFarmManager
ChallengeFarmManager = CpObject()

function ChallengeFarmManager:init()
    self._farms = {}
    self._farmIdToFarm = {}
    self._isSetup = false
    self._policyTracker = KuhkampfPolicyTracker({ lowProductivityThreshold = 0.40 })
    self._ballots = ChallengeBallots()
    self._ballots:setVotingOpen(false)
    self.logger = Logger("KuhkampfChallenge")
end

function ChallengeFarmManager:onSetup()
    if self._isSetup then return end
    self._isSetup = true
    if g_messageCenter ~= nil and MessageType ~= nil then
        if MessageType.FARM_CREATED ~= nil then
            g_messageCenter:subscribe(MessageType.FARM_CREATED, self.onFarmCreated, self)
        end
        if MessageType.FARM_DELETED ~= nil then
            g_messageCenter:subscribe(MessageType.FARM_DELETED, self.onFarmDeleted, self)
        end
    end

    -- FARM_CREATED is only raised for farms created after loading. Existing
    -- farms must be seeded explicitly, otherwise every loaded save starts empty.
    local farms = g_farmManager and g_farmManager.farms or {}
    for _, farm in pairs(farms) do
        if farm and farm.farmId ~= nil then self:ensureFarm(farm.farmId) end
    end
    self:refreshBallotParticipants()
end

function ChallengeFarmManager:deleteMap()
    if g_messageCenter ~= nil and MessageType ~= nil then
        if MessageType.FARM_CREATED ~= nil then g_messageCenter:unsubscribe(MessageType.FARM_CREATED, self) end
        if MessageType.FARM_DELETED ~= nil then g_messageCenter:unsubscribe(MessageType.FARM_DELETED, self) end
    end
    self._isSetup = false
end

function ChallengeFarmManager:ensureFarm(farmId)
    farmId = tonumber(farmId)
    if farmId == nil or farmId <= 0 then return nil end
    if self._farmIdToFarm[farmId] ~= nil then return self._farmIdToFarm[farmId] end
    local farm = ChallengeFarm(farmId)
    self._farmIdToFarm[farmId] = farm
    table.insert(self._farms, farm)
    self._policyTracker:getFarmData(farmId)
    if self.logger then self.logger:debug("Registered farm %d", farmId) end
    return farm
end

function ChallengeFarmManager:onFarmCreated(farmId)
    farmId = type(farmId) == "table" and farmId.farmId or farmId
    self:ensureFarm(farmId)
    self:refreshBallotParticipants()
end

function ChallengeFarmManager:onFarmDeleted(farmId)
    farmId = type(farmId) == "table" and farmId.farmId or farmId
    farmId = tonumber(farmId) or farmId
    local farm = self._farmIdToFarm[farmId]
    if farm then
        farm:delete()
        table.removeElement(self._farms, farm)
        self._farmIdToFarm[farmId] = nil
        self._policyTracker.farms[farmId] = nil
        self:refreshBallotParticipants()
    end
end

function ChallengeFarmManager:refreshBallotParticipants()
    local ids = {}
    for _, farm in ipairs(self._farms) do
        if farm:getIsActiveFarm() then table.insert(ids, farm:getFarmId()) end
    end
    self._ballots:setParticipants(ids)
end

function ChallengeFarmManager:setFarmType(farmId, farmType)
    local farm = self:ensureFarm(farmId)
    if farm == nil then return false end
    if farmType ~= ChallengeFarmType.DISABLED and farmType ~= ChallengeFarmType.NORMAL
        and farmType ~= ChallengeFarmType.CONTRACTOR then return false end
    farm:setType(farmType)
    self:refreshBallotParticipants()
    return true
end

function ChallengeFarmManager:setVotingOpen(isOpen)
    self._ballots:setVotingOpen(isOpen)
end

function ChallengeFarmManager:submitParticipantBallot(userId, voterFarmId, targetFarmId, ratings)
    -- In multiplayer, caller-to-farm validation happens again here on the
    -- server; clients cannot choose another farm's voterFarmId.
    if g_farmManager == nil or g_farmManager.getFarmByUserId == nil then return false, "voter-identity-unavailable" end
    local userFarm = g_farmManager:getFarmByUserId(userId)
    if userFarm == nil or tonumber(userFarm.farmId) ~= tonumber(voterFarmId) then return false, "voter-farm-mismatch" end
    return self._ballots:submitParticipant(tostring(userId), voterFarmId, targetFarmId, ratings)
end

function ChallengeFarmManager:submitCommunityBallot(userId, targetFarmId, ratings)
    if userId == nil then return false, "missing-voter-identity" end
    if g_farmManager == nil or g_farmManager.getFarmByUserId == nil then return false, "voter-identity-unavailable" end
    local userFarm = g_farmManager:getFarmByUserId(userId)
    local voterFarmId = userFarm and userFarm.farmId or nil
    return self._ballots:submitCommunity(tostring(userId), voterFarmId, targetFarmId, ratings)
end

function ChallengeFarmManager:onHourChanged()
    if g_server == nil then return end
    self._policyTracker:sampleHour()
end

function ChallengeFarmManager:onUpdate(dt)
    -- Snapshot-based scoring has no per-frame side effects.
end

function ChallengeFarmManager:getNumFarms()
    return #self._farms
end

function ChallengeFarmManager:getNumActiveFarms()
    local count = 0
    for _, farm in ipairs(self._farms) do
        if farm:getIsActiveFarm() then count = count + 1 end
    end
    return count
end

function ChallengeFarmManager:getFarmByIndex(index)
    return self._farms[index]
end

function ChallengeFarmManager:getActiveFarmByIndex(index)
    local activeIndex = 0
    for _, farm in ipairs(self._farms) do
        if farm:getIsActiveFarm() then
            activeIndex = activeIndex + 1
            if activeIndex == index then return farm end
        end
    end
    return nil
end

local function lookupGameFarm(farmId)
    if g_farmManager == nil then return nil end
    if g_farmManager.getFarmById then return g_farmManager:getFarmById(farmId) end
    return g_farmManager.farmIdToFarm and g_farmManager.farmIdToFarm[farmId] or nil
end

function ChallengeFarmManager:getParticipantsForScoring()
    local participants = {}
    for _, challengeFarm in ipairs(self._farms) do
        if challengeFarm:getIsActiveFarm() then
            local farmId = challengeFarm:getFarmId()
            local gameFarm = lookupGameFarm(farmId)
            local raw = self._policyTracker:getPolicyRaw(farmId) or {}
            if gameFarm ~= nil then
                participants[#participants + 1] = {
                    farmId = farmId,
                    name = gameFarm.name or tostring(farmId),
                    totalCows = raw.cows,
                    policyRaw = raw,
                    finance = {
                        balance = tonumber(gameFarm.money),
                        loan = tonumber(gameFarm.loan),
                        -- Base-game FS25 does not expose a universal invoice
                        -- ledger. If an invoice mod is used, it must provide
                        -- this field before finalization; absent means unknown.
                        unpaidInvoices = tonumber(gameFarm.unpaidInvoices)
                    }
                }
            end
        end
    end
    return participants
end

function ChallengeFarmManager:getChallengeResults()
    local participants = self:getParticipantsForScoring()
    local reviews, community = self._ballots:getScoreInputs()
    local participantUserIds = {}
    local settings = { lowProductivityThreshold = 0.40, minimumCommunityVoters = 5, participantUserIds = participantUserIds }
    return KuhkampfScoring.calculateChallenge(participants, reviews, community, settings)
end

function ChallengeFarmManager:getPolicyTracker()
    return self._policyTracker
end

function ChallengeFarmManager:getBallots()
    return self._ballots
end

function ChallengeFarmManager:saveToXMLFile(xmlFile, baseKey)
    local index = 0
    for _, farm in ipairs(self._farms) do
        local key = string.format("%s.farm(%d)", baseKey .. ".Farms", index)
        xmlFile:setValue(key .. "#farmId", farm:getFarmId())
        xmlFile:setValue(key .. "#type", farm:getType())
        index = index + 1
    end
    self._policyTracker:saveToXMLFile(xmlFile, baseKey .. ".PolicyStats")
    self._ballots:saveToXMLFile(xmlFile, baseKey .. ".Ballots")
end

function ChallengeFarmManager:loadFromXMLFile(xmlFile, baseKey)
    self._policyTracker:loadFromXMLFile(xmlFile, baseKey .. ".PolicyStats")
    xmlFile:iterate(baseKey .. ".Farms.farm", function(_, key)
        local farmId = xmlFile:getValue(key .. "#farmId")
        local farmType = xmlFile:getValue(key .. "#type")
        local farm = self:ensureFarm(farmId)
        if farm and farmType then farm:setType(farmType) end
    end)
    self:refreshBallotParticipants()
    -- Load ballots only after restoring the saved participant roster; changing
    -- the roster correctly clears ballots during normal play.
    self._ballots:loadFromXMLFile(xmlFile, baseKey .. ".Ballots")
end

function ChallengeFarmManager.registerXmlSchema(xmlSchema, baseKey)
    xmlSchema:register(XMLValueType.INT, baseKey .. ".Farms.farm(?)#farmId", "Farm ID", nil, true)
    xmlSchema:register(XMLValueType.INT, baseKey .. ".Farms.farm(?)#type", "Challenge farm type", nil, true)
    KuhkampfPolicyTracker.registerXmlSchema(xmlSchema, baseKey .. ".PolicyStats")
    ChallengeBallots.registerXmlSchema(xmlSchema, baseKey .. ".Ballots")
end

---@type ChallengeFarmManager
g_challengeFarmManager = ChallengeFarmManager()
