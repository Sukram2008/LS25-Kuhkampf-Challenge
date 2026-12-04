
ChallengeFarmType = {}
ChallengeFarmType.DISABLED      = 1
ChallengeFarmType.NORMAL        = 2
ChallengeFarmType.CONTRACTOR    = 3

---@class ChallengeFarm
ChallengeFarm = CpObject()
function ChallengeFarm:init(farmId)
    ---@type number
    self._farmId = farmId
    ---@type PointManager
    self._pointManager = PointManager()
    -- Farm 0 is the public/contractor farm and is never a participant.
    self._type = farmId > 0 and ChallengeFarmType.NORMAL or ChallengeFarmType.DISABLED
end

function ChallengeFarm:delete()
    self._pointManager:delete()
end

function ChallengeFarm:onUpdate(dt)
    -- Final challenge scores are snapshot calculations, never continuously
    -- accumulated victory points. This avoids changing rankings as a side effect.
end

---@return number
function ChallengeFarm:getFarmId()
    return self._farmId
end

function ChallengeFarm:populateCell(cell)
    local gameFarm = g_farmManager and g_farmManager.getFarmById and g_farmManager:getFarmById(self._farmId) or nil
    cell:getAttribute("title"):setText(gameFarm and gameFarm.name or tostring(self._farmId))
end

---@return boolean
function ChallengeFarm:getIsActiveFarm()
    return self._type == ChallengeFarmType.NORMAL
end

function ChallengeFarm:getType()
    return self._type
end

function ChallengeFarm:setType(farmType)
    self._type = farmType
end

---@return PointManager
function ChallengeFarm:getPointManager()
    return self._pointManager
end
