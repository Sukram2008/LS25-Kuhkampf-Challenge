-- Run from the repository root with: lua tests/test_scoring.lua
dofile("src/KuhkampfScoring.lua")

local function eq(actual, expected, message)
    assert(actual == expected, (message or "values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function near(actual, expected, message)
    assert(actual ~= nil and math.abs(actual - expected) < 0.000001,
        (message or "values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function makeParticipants(values)
    local participants = {}
    for i, value in ipairs(values) do
        participants[i] = { farmId = i, cows = value }
    end
    return participants
end

for _, example in ipairs({
    { values = { 20, 10 }, expected = { 10, 1 } },
    { values = { 30, 20, 10 }, expected = { 10, 5.5, 1 } },
    { values = { 40, 30, 20, 10 }, expected = { 10, 7, 4, 1 } }
}) do
    local rows = makeParticipants(example.values)
    local points = KuhkampfScoring.rankPoints(rows, "cows")
    for i, expected in ipairs(example.expected) do near(points[i].points, expected, "rank example") end
end

local tied = makeParticipants({ 10, 10, 0 })
local tiedPoints = KuhkampfScoring.rankPoints(tied, "cows")
near(tiedPoints[1].points, 7.75, "first-place tie averages places 1 and 2")
near(tiedPoints[2].points, 7.75, "first-place tie is symmetric")
near(tiedPoints[3].points, 1, "last place")

local negativeMoney = {
    { farmId = 1, netMoney = -100 },
    { farmId = 2, netMoney = -200 }
}
local moneyPoints = KuhkampfScoring.rankPoints(negativeMoney, "netMoney")
near(moneyPoints[1].points, 10, "negative balances still rank")
near(moneyPoints[2].points, 1, "lower negative balance ranks last")

local compliance = KuhkampfScoring._scoreCompliance(50, 1000, 10)
near(compliance, 9.5, "animal-hour normalization")
local missing = KuhkampfScoring._scoreCompliance(0, 0, 10)
eq(missing, nil, "zero exposure is missing data, not a perfect score")

local manure = KuhkampfScoring.scoreManureUtilization(0.4, 10)
near(manure, 6, "manure score is the mean unused-capacity fraction")

near(KuhkampfScoring.netAvailableMoney(300000, 100000, 20000), 180000, "net available money")
near(KuhkampfScoring.participantReviewPoints(50, 2, 3), 50 / 60 * 20, "participant review normalization")
eq(KuhkampfScoring.communityPoints(0, 0, {}, {}, 5), nil, "zero community votes remain incomplete")
eq(KuhkampfScoring.communityPoints(510, 20, {}, {}, 5), nil, "missing community voter identities are rejected")
local twentyVoters = {}
for i = 1, 20 do twentyVoters[i] = "voter-" .. i end
near(KuhkampfScoring.communityPoints(510, 20, twentyVoters, {}, 5), 8.5, "community normalization independent of vote count")
eq(KuhkampfScoring.roundFinal(8.555), 8.56, "final-only rounding")

local fullParticipants, fullReviews, fullCommunity = {}, {}, {}
for farmId = 1, 2 do
    fullParticipants[farmId] = {
        farmId = farmId, name = "Farm " .. farmId,
        totalCows = farmId == 1 and 20 or 10,
        finance = { balance = farmId == 1 and 20000 or 10000, loan = 0, unpaidInvoices = 0 },
        policyRaw = {
            metricAnimalHours = { feeding = 100, conditions = 100, space = 100, bedding = 100 },
            feedShortageAnimalHours = 10, lowProductivityAnimalHours = 20,
            spaceViolationAnimalHours = 0, strawShortageAnimalHours = 5, manureUtilization = 0.5
        }
    }
    fullReviews[farmId] = { starSum = 24, validBallots = 1 }
    fullCommunity[farmId] = {
        starSum = 120, validVoters = 5, voterUserIds = { "c1", "c2", "c3", "c4", "c5" }
    }
end
local fullRows, fullError = KuhkampfScoring.calculateChallenge(fullParticipants, fullReviews, fullCommunity, {
    minimumCommunityVoters = 5, participantUserIds = {}
})
eq(fullError, nil, "complete scorecard has no error")
eq(fullRows[1].complete, true, "complete scorecard is flagged complete")
near(fullRows[1].total, 85.5, "end-to-end score for winning farm")
near(fullRows[2].total, 67.5, "end-to-end score for second farm")
local incomplete = KuhkampfScoring.calculateChallenge(fullParticipants, {}, fullCommunity, {})
eq(incomplete[1].complete, false, "missing peer reviews do not create a total")

print("Kuhkampf scoring examples passed")
