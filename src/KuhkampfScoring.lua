-- Clean-room scoring core for the LS25 Kuh-Kampf Challenge.
-- Pure calculations only: it never changes a farm balance or game state.
KuhkampfScoring = {}

local function finiteNumber(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function scoreCompliance(affectedAnimalHours, observedAnimalHours, maximum)
    maximum = maximum or 10
    if not finiteNumber(affectedAnimalHours) or not finiteNumber(observedAnimalHours)
        or observedAnimalHours <= 0 or affectedAnimalHours < 0 then
        return nil, "missing-or-invalid-observation"
    end
    local violationRate = clamp(affectedAnimalHours / observedAnimalHours, 0, 1)
    return maximum * (1 - violationRate), violationRate
end

-- Capacity allowance is challenge configuration. The production fraction and
-- floor are explicit settings, so no hidden per-farm maximum is invented.
function KuhkampfScoring.scoreManureUtilization(meanUtilization, maximum)
    maximum = maximum or 10
    if not finiteNumber(meanUtilization) or meanUtilization < 0 then
        return nil, "missing-or-invalid-manure-utilization"
    end
    return maximum * (1 - clamp(meanUtilization, 0, 1))
end

-- Values are ranked high-to-low. Tied participants share the average of the
-- points for the occupied places (competition ranking with averaged ties).
function KuhkampfScoring.rankPoints(participants, valueField, maximum, minimum)
    maximum = maximum or 10
    minimum = minimum or 1
    local ranked = {}
    for _, participant in ipairs(participants or {}) do
        local value = participant[valueField]
        if not finiteNumber(value) then
            return nil, "missing-or-invalid-rank-value:" .. tostring(participant.farmId)
        end
        table.insert(ranked, { participant = participant, value = value })
    end
    local count = #ranked
    if count == 0 then return {}, nil end
    table.sort(ranked, function(a, b)
        if a.value == b.value then return tostring(a.participant.farmId) < tostring(b.participant.farmId) end
        return a.value > b.value
    end)

    local results = {}
    local index = 1
    while index <= count do
        local last = index
        while last < count and ranked[last + 1].value == ranked[index].value do
            last = last + 1
        end
        local tiedPoints = 0
        for place = index, last do
            local placePoints = count == 1 and maximum or maximum - (maximum - minimum) * (place - 1) / (count - 1)
            tiedPoints = tiedPoints + placePoints
        end
        local average = tiedPoints / (last - index + 1)
        for place = index, last do
            results[ranked[place].participant.farmId] = {
                rank = index,
                tiedFrom = index,
                tiedThrough = last,
                points = average
            }
        end
        index = last + 1
    end
    return results, nil
end

function KuhkampfScoring.netAvailableMoney(balance, loan, unpaidInvoices)
    if not finiteNumber(balance) or not finiteNumber(loan) or not finiteNumber(unpaidInvoices)
        or loan < 0 or unpaidInvoices < 0 then
        return nil, "finance-data-incomplete"
    end
    return balance - loan - unpaidInvoices
end

function KuhkampfScoring.participantReviewPoints(starSum, validBallots, participantCount)
    if not finiteNumber(starSum) or not finiteNumber(validBallots) or not finiteNumber(participantCount)
        or participantCount < 2 or validBallots ~= participantCount - 1
        or starSum < validBallots * 6 or starSum > validBallots * 30 then
        return nil, "participant-reviews-incomplete-or-invalid"
    end
    return starSum / (validBallots * 30) * 20
end

function KuhkampfScoring.communityPoints(starSum, validVoters, voterUserIds, participantUserIds, minimumVoters)
    minimumVoters = minimumVoters or 5
    if not finiteNumber(starSum) or not finiteNumber(validVoters) or validVoters < minimumVoters
        or starSum < validVoters * 6 or starSum > validVoters * 30 then
        return nil, "community-minimum-or-data-invalid"
    end
    voterUserIds = voterUserIds or {}
    participantUserIds = participantUserIds or {}
    local uniqueVoters = {}
    local uniqueCount = 0
    for _, userId in ipairs(voterUserIds) do
        if userId == nil or uniqueVoters[userId] then
            return nil, "duplicate-or-invalid-community-voter"
        end
        uniqueVoters[userId] = true
        uniqueCount = uniqueCount + 1
        if participantUserIds[userId] then
            return nil, "participant-cannot-vote-in-community"
        end
    end
    if uniqueCount ~= validVoters then return nil, "community-voter-count-mismatch" end
    return starSum / (validVoters * 30) * 10
end

function KuhkampfScoring.policyPoints(raw, settings)
    settings = settings or {}
    local scores = {}
    local fields = {
        feeding = "feedShortageAnimalHours",
        conditions = "lowProductivityAnimalHours",
        space = "spaceViolationAnimalHours",
        bedding = "strawShortageAnimalHours"
    }
    local errors = {}
    for name, numerator in pairs(fields) do
        local score, detail = scoreCompliance(raw[numerator], raw.metricAnimalHours and raw.metricAnimalHours[name], 10)
        if score == nil then errors[name] = detail else scores[name] = score end
    end

    local manure, detail = KuhkampfScoring.scoreManureUtilization(raw.manureUtilization, 10)
    if manure == nil then errors.manure = detail else scores.manure = manure end
    return scores, next(errors) ~= nil and errors or nil
end

local function rankPositions(rows, valueField)
    local ordered = {}
    for _, row in ipairs(rows) do
        if not finiteNumber(row[valueField]) then return nil end
        table.insert(ordered, row)
    end
    table.sort(ordered, function(a, b)
        if a[valueField] == b[valueField] then return tostring(a.farmId) < tostring(b.farmId) end
        return a[valueField] > b[valueField]
    end)
    local positions, index = {}, 1
    while index <= #ordered do
        local last = index
        while last < #ordered and ordered[last + 1][valueField] == ordered[index][valueField] do last = last + 1 end
        for place = index, last do
            positions[ordered[place].farmId] = { rank = index, tiedThrough = last }
        end
        index = last + 1
    end
    return positions
end

-- Build an auditable final score table. Missing inputs leave the result
-- incomplete; they are never silently converted into a zero or perfect score.
function KuhkampfScoring.calculateChallenge(participants, reviewsByFarm, communityByFarm, settings)
    participants = participants or {}
    settings = settings or {}
    if #participants < 2 then return nil, "at-least-two-participants-required" end
    local cowsRank, reason = KuhkampfScoring.rankPoints(participants, "totalCows", 10, 1)
    if cowsRank == nil then return nil, reason end

    local financeRows = {}
    for _, participant in ipairs(participants) do
        local finance = participant.finance or {}
        local available, financeError = KuhkampfScoring.netAvailableMoney(finance.balance, finance.loan, finance.unpaidInvoices)
        if available == nil then return nil, tostring(participant.farmId) .. ":" .. financeError end
        table.insert(financeRows, { farmId = participant.farmId, netAvailableMoney = available })
    end
    local financeRank, financeError = KuhkampfScoring.rankPoints(financeRows, "netAvailableMoney", 10, 1)
    if financeRank == nil then return nil, financeError end

    local rows = {}
    local participantsCount = #participants
    for _, participant in ipairs(participants) do
        local policy, policyDetails = KuhkampfScoring.policyPoints(participant.policyRaw or {}, settings)
        local review = reviewsByFarm and reviewsByFarm[participant.farmId] or nil
        local community = communityByFarm and communityByFarm[participant.farmId] or nil
        local reviewPoints, reviewError = KuhkampfScoring.participantReviewPoints(
            review and review.starSum, review and review.validBallots, participantsCount)
        local communityPoints, communityError
        if community then
            communityPoints, communityError = KuhkampfScoring.communityPoints(
                community.starSum, community.validVoters, community.voterUserIds,
                settings.participantUserIds, settings.minimumCommunityVoters)
        else
            communityError = "community-data-missing"
        end
        local row = {
            farmId = participant.farmId,
            name = participant.name or tostring(participant.farmId),
            policyPoints = policy,
            policyDetails = policyDetails,
            cowPoints = cowsRank[participant.farmId] and cowsRank[participant.farmId].points,
            cowRank = cowsRank[participant.farmId] and cowsRank[participant.farmId].rank,
            financePoints = financeRank[participant.farmId] and financeRank[participant.farmId].points,
            financeRank = financeRank[participant.farmId] and financeRank[participant.farmId].rank,
            participantPoints = reviewPoints,
            participantError = reviewError,
            communityPoints = communityPoints,
            communityError = communityError
        }
        local policyComplete = policy ~= nil and policyDetails == nil
        if policyComplete and row.cowPoints and row.financePoints and reviewPoints and communityPoints then
            local total = row.cowPoints + row.financePoints + reviewPoints + communityPoints
            for _, value in pairs(policy) do total = total + value end
            row.totalUnrounded = total
            row.total = KuhkampfScoring.roundFinal(total)
            row.complete = true
        else
            row.complete = false
        end
        table.insert(rows, row)
    end

    local completeRows = {}
    for _, row in ipairs(rows) do
        if not row.complete then return rows, "scorecard-incomplete" end
        table.insert(completeRows, row)
    end
    local overallRanks = rankPositions(completeRows, "totalUnrounded")
    for _, row in ipairs(rows) do row.rank = overallRanks[row.farmId].rank end
    table.sort(rows, function(a, b)
        if a.totalUnrounded == b.totalUnrounded then return tostring(a.farmId) < tostring(b.farmId) end
        return a.totalUnrounded > b.totalUnrounded
    end)
    return rows, nil
end

function KuhkampfScoring.roundFinal(value)
    if not finiteNumber(value) then return nil end
    return math.floor(value * 100 + 0.5) / 100
end

KuhkampfScoring._scoreCompliance = scoreCompliance
