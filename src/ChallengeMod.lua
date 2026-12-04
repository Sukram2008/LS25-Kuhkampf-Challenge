--- Single-mod entry point for the LS25 Kuh-Kampf Challenge.
ChallengeMod = CpObject()
ChallengeMod.MOD_NAME = g_currentModName
ChallengeMod.BASE_DIRECTORY = g_currentModDirectory
ChallengeMod.savegameXmlKey = "KuhkampfChallenge"

function ChallengeMod:init()
    self.isServer = g_server ~= nil
    self.actionEvents = {}
    if g_messageCenter and MessageType and MessageType.HOUR_CHANGED then
        g_messageCenter:subscribe(MessageType.HOUR_CHANGED, self.onHourChanged, self)
    end
end

function ChallengeMod:registerXmlSchema()
    self.xmlSchemaSavegame = XMLSchema.new("KuhkampfChallengeSavegame")
    ChallengeFarmManager.registerXmlSchema(self.xmlSchemaSavegame, self.savegameXmlKey)
end

function ChallengeMod:loadMap()
    self:registerXmlSchema()
    g_challengeFarmManager:onSetup()
    if g_server ~= nil and g_currentMission.missionInfo.savegameDirectory ~= nil then
        local path = g_currentMission.missionInfo.savegameDirectory .. "/Challenge.xml"
        local xmlFile = XMLFile.loadIfExists("kuhkampfChallengeXml", path, self.xmlSchemaSavegame)
        if xmlFile ~= nil then
            g_challengeFarmManager:loadFromXMLFile(xmlFile, self.savegameXmlKey)
            xmlFile:delete()
        end
    end
    ChallengeMenu.setupGui()
    if g_inputBinding and InputAction and InputAction.CHALLENGE_OPEN_INGAME_MENU then
        local _, eventId = g_inputBinding:registerActionEvent(
            InputAction.CHALLENGE_OPEN_INGAME_MENU, self, self.onOpenMenu, false, true, false, true)
        if eventId ~= nil then
            g_inputBinding:setActionEventText(eventId, "Kuh-Kampf Challenge")
            table.insert(self.actionEvents, eventId)
        end
    end
end

function ChallengeMod:onOpenMenu(_, _, isDown)
    if isDown == nil or isDown then
        ChallengeMenu.openMenu()
    end
end

function ChallengeMod:onHourChanged()
    if g_server ~= nil and g_challengeFarmManager ~= nil then
        g_challengeFarmManager:onHourChanged()
    end
end

function ChallengeMod:deleteMap()
    if g_messageCenter and MessageType and MessageType.HOUR_CHANGED then
        g_messageCenter:unsubscribe(MessageType.HOUR_CHANGED, self)
    end
    if g_inputBinding then
        for _, eventId in ipairs(self.actionEvents) do
            g_inputBinding:removeActionEvent(eventId)
        end
    end
    self.actionEvents = {}
    if g_challengeFarmManager ~= nil then g_challengeFarmManager:deleteMap() end
end

function ChallengeMod.saveToXMLFile(missionInfo)
    if missionInfo == nil or not missionInfo.isValid or missionInfo.savegameDirectory == nil then return end
    local mod = g_challengeMod
    if mod == nil or mod.xmlSchemaSavegame == nil or g_server == nil then return end
    local path = missionInfo.savegameDirectory .. "/Challenge.xml"
    local xmlFile = XMLFile.create("kuhkampfChallengeXml", path, mod.savegameXmlKey, mod.xmlSchemaSavegame)
    if xmlFile ~= nil then
        g_challengeFarmManager:saveToXMLFile(xmlFile, mod.savegameXmlKey)
        xmlFile:save()
        xmlFile:delete()
    end
end

FSCareerMissionInfo.saveToXMLFile = Utils.prependedFunction(
    FSCareerMissionInfo.saveToXMLFile, ChallengeMod.saveToXMLFile)

function ChallengeMod:update(dt)
    g_challengeFarmManager:onUpdate(dt)
end

function ChallengeMod:draw() end
function ChallengeMod:mouseEvent(posX, posY, isDown, isUp, button) end
function ChallengeMod:keyEvent(unicode, sym, modifier, isDown) end

g_challengeMod = ChallengeMod()
addModEventListener(g_challengeMod)
