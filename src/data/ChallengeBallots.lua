-- Server-owned ballot store. Identity and farm membership must be resolved on
-- the server before these methods are called; ratings are immutable per voter.
ChallengeBallots = CpObject()

local CRITERIA_COUNT = 6

local function cleanRatings(ratings)
    if type(ratings) ~= "table" then return nil end
    local copy = {}
    for index = 1, CRITERIA_COUNT do
        local value = tonumber(ratings[index])
        if value == nil or value % 1 ~= 0 or value < 1 or value > 5 then return nil end
        copy[index] = value
    end
    return copy
end

function ChallengeBallots:init()
    self.participantFarmIds = {}
    self.peerByTarget = {}
    self.communityByTarget = {}
    self.votingOpen = false
end

function ChallengeBallots:setParticipants(farmIds)
    local nextParticipants = {}
    for _, farmId in ipairs(farmIds or {}) do nextParticipants[tonumber(farmId) or farmId] = true end
    local changed = false
    for farmId in pairs(self.participantFarmIds) do
        if not nextParticipants[farmId] then changed = true end
    end
    for farmId in pairs(nextParticipants) do
        if not self.participantFarmIds[farmId] then changed = true end
    end
    self.participantFarmIds = nextParticipants
    -- Ballot denominators depend on the roster. Discard old ballots atomically
    -- whenever the roster changes so nobody inherits a partial/ineligible set.
    if changed then
        self.peerByTarget = {}
        self.communityByTarget = {}
    end
end

function ChallengeBallots:setVotingOpen(isOpen)
    self.votingOpen = isOpen == true
end

function ChallengeBallots:submitParticipant(userId, voterFarmId, targetFarmId, ratings)
    voterFarmId = tonumber(voterFarmId) or voterFarmId
    targetFarmId = tonumber(targetFarmId) or targetFarmId
    if not self.votingOpen then return false, "voting-closed" end
    if userId == nil or voterFarmId == nil or targetFarmId == nil then return false, "missing-voter-identity" end
    if not self.participantFarmIds[voterFarmId] or not self.participantFarmIds[targetFarmId] then
        return false, "farm-not-a-participant"
    end
    if voterFarmId == targetFarmId then return false, "self-rating-forbidden" end
    local clean = cleanRatings(ratings)
    if clean == nil then return false, "ratings-must-be-six-integers-from-1-to-5" end
    self.peerByTarget[targetFarmId] = self.peerByTarget[targetFarmId] or {}
    if self.peerByTarget[targetFarmId][voterFarmId] ~= nil then return false, "duplicate-participant-ballot" end
    self.peerByTarget[targetFarmId][voterFarmId] = { userId = userId, ratings = clean }
    return true
end

function ChallengeBallots:submitCommunity(userId, voterFarmId, targetFarmId, ratings)
    voterFarmId = tonumber(voterFarmId) or voterFarmId
    targetFarmId = tonumber(targetFarmId) or targetFarmId
    if userId == nil then return false, "missing-voter-identity" end
    userId = tostring(userId)
    if not self.votingOpen then return false, "voting-closed" end
    if targetFarmId == nil then return false, "missing-target-farm" end
    if self.participantFarmIds[targetFarmId] ~= true then return false, "farm-not-a-participant" end
    if voterFarmId ~= nil and self.participantFarmIds[voterFarmId] then
        return false, "participants-cannot-vote-in-community"
    end
    local clean = cleanRatings(ratings)
    if clean == nil then return false, "ratings-must-be-six-integers-from-1-to-5" end
    self.communityByTarget[targetFarmId] = self.communityByTarget[targetFarmId] or {}
    if self.communityByTarget[targetFarmId][userId] ~= nil then return false, "duplicate-community-ballot" end
    self.communityByTarget[targetFarmId][userId] = { ratings = clean }
    return true
end

local function summarize(ballots)
    local starSum, count, voterIds = 0, 0, {}
    for voterId, ballot in pairs(ballots or {}) do
        count = count + 1
        voterIds[count] = voterId
        for index = 1, CRITERIA_COUNT do starSum = starSum + ballot.ratings[index] end
    end
    return { starSum = starSum, validBallots = count, validVoters = count, voterUserIds = voterIds }
end

function ChallengeBallots:getScoreInputs()
    local reviews, community = {}, {}
    for targetFarmId in pairs(self.participantFarmIds) do
        reviews[targetFarmId] = summarize(self.peerByTarget[targetFarmId])
        community[targetFarmId] = summarize(self.communityByTarget[targetFarmId])
    end
    return reviews, community
end

function ChallengeBallots.registerXmlSchema(xmlSchema, baseKey)
    local peerKey = baseKey .. ".peerBallot(?)"
    local communityKey = baseKey .. ".communityBallot(?)"
    for _, key in ipairs({ peerKey, communityKey }) do
        xmlSchema:register(XMLValueType.INT, key .. "#targetFarmId", "Target farm ID", nil, true)
        xmlSchema:register(XMLValueType.INT, key .. "#voterFarmId", "Voter farm ID", nil, false)
        xmlSchema:register(XMLValueType.STRING, key .. "#userId", "Voter user ID", nil, false)
        for index = 1, CRITERIA_COUNT do
            xmlSchema:register(XMLValueType.INT, key .. "#r" .. index, "Rating from 1 to 5", nil, true)
        end
    end
    xmlSchema:register(XMLValueType.BOOL, baseKey .. "#votingOpen", "Voting state", false)
end

local function writeBallot(xmlFile, key, targetFarmId, voterFarmId, voterId, ratings)
    xmlFile:setValue(key .. "#targetFarmId", targetFarmId)
    if voterFarmId ~= nil then xmlFile:setValue(key .. "#voterFarmId", voterFarmId) end
    xmlFile:setValue(key .. "#userId", tostring(voterId))
    for index = 1, CRITERIA_COUNT do xmlFile:setValue(key .. "#r" .. index, ratings[index]) end
end

function ChallengeBallots:saveToXMLFile(xmlFile, baseKey)
    xmlFile:setValue(baseKey .. "#votingOpen", self.votingOpen)
    local peerIndex = 0
    for targetFarmId, ballots in pairs(self.peerByTarget) do
        for voterFarmId, ballot in pairs(ballots) do
            writeBallot(xmlFile, string.format("%s.peerBallot(%d)", baseKey, peerIndex), targetFarmId,
                voterFarmId, ballot.userId, ballot.ratings)
            peerIndex = peerIndex + 1
        end
    end
    local communityIndex = 0
    for targetFarmId, ballots in pairs(self.communityByTarget) do
        for userId, ballot in pairs(ballots) do
            writeBallot(xmlFile, string.format("%s.communityBallot(%d)", baseKey, communityIndex),
                targetFarmId, nil, userId, ballot.ratings)
            communityIndex = communityIndex + 1
        end
    end
end

local function readRatings(xmlFile, key)
    local ratings = {}
    for index = 1, CRITERIA_COUNT do ratings[index] = xmlFile:getValue(key .. "#r" .. index) end
    return cleanRatings(ratings)
end

function ChallengeBallots:loadFromXMLFile(xmlFile, baseKey)
    self.votingOpen = xmlFile:getValue(baseKey .. "#votingOpen", false)
    xmlFile:iterate(baseKey .. ".peerBallot", function(_, key)
        local targetFarmId = xmlFile:getValue(key .. "#targetFarmId")
        local voterFarmId = xmlFile:getValue(key .. "#voterFarmId")
        local userId = xmlFile:getValue(key .. "#userId")
        local ratings = readRatings(xmlFile, key)
        if targetFarmId and voterFarmId and userId and ratings and voterFarmId ~= targetFarmId then
            self.peerByTarget[targetFarmId] = self.peerByTarget[targetFarmId] or {}
            self.peerByTarget[targetFarmId][voterFarmId] = { userId = userId, ratings = ratings }
        end
    end)
    xmlFile:iterate(baseKey .. ".communityBallot", function(_, key)
        local targetFarmId = xmlFile:getValue(key .. "#targetFarmId")
        local userId = xmlFile:getValue(key .. "#userId")
        local ratings = readRatings(xmlFile, key)
        if targetFarmId and userId and ratings then
            self.communityByTarget[targetFarmId] = self.communityByTarget[targetFarmId] or {}
            self.communityByTarget[targetFarmId][userId] = { ratings = ratings }
        end
    end)
end

ChallengeBallots.CRITERIA_COUNT = CRITERIA_COUNT
