-- Travel time: how far your map pin or selected quest is, and how long until
-- you get there, in the info strip.
--
-- Forever has the game's floating marker switched off, so the distance comes
-- from map positions. The time comes from how fast that distance is really
-- dropping, not your running speed, so mounts, flights and going the long way
-- round a hill all count. The strip asks once a second; with nothing tracked
-- the slot is gone and there's nothing to work out.
local _, R = ...
local T = R.T

local M = R:NewModule("travel", {
  name = "Travel time",
  icon = "chevron",
  order = 49,
  desc = "Distance and time to your map pin or selected quest, in the info strip. Needs the Info strip module on.",
})

local WINDOW = 4     -- judge the speed over this many seconds
local ENOUGH = 1.9   -- ...once we have at least this much
local JUMP = 100     -- yards in one look: a new target or a teleport, not travel
local STILL = 0.1    -- yards in one look: standing still
local SLOWEST = 0.5  -- yards a second closer; less isn't heading there
local LONGEST = 3600 -- seconds; past this it's a guess nobody needs
local THERE = 15     -- yards: you've arrived
local KEEP = 5       -- seconds to trust a quest's spot before asking again

-- Ask the game; nil for an error or anything hidden from addons
local function Ask(fn, ...)
  if not fn then return end
  local ok, a, b, c = pcall(fn, ...)
  if not ok or R.IsSecret(a) or R.IsSecret(b) or R.IsSecret(c) then return end
  return a, b, c
end

-- 45s, 3m 20s: to the second under a minute, then to the nearest 5
function M.Clock(s)
  if s < 59.5 then return string.format("%ds", math.max(1, math.floor(s + 0.5))) end
  s = math.floor(s / 5 + 0.5) * 5
  return string.format("%dm %02ds", math.floor(s / 60), s % 60)
end

function M.Yards(d)
  if d >= 100 then d = math.floor(d / 10 + 0.5) * 10 end
  return string.format("%d yds", math.floor(d + 0.5))
end

-- A spot on a map as { land, x, y } in yards
local function World(map, pos)
  if not (map and pos and C_Map) then return end
  local land, w = Ask(C_Map.GetWorldPosFromMapPos, map, pos)
  if not (land and w) or R.IsSecret(w.x) or R.IsSecret(w.y) then return end
  return { land = land, x = w.x, y = w.y }
end

local function MyMap() return C_Map and Ask(C_Map.GetBestMapForUnit, "player") end

function M:Me()
  local map = MyMap()
  return map and World(map, (Ask(C_Map.GetPlayerMapPosition, map, "player")))
end

-- What you're tracking: "quest" and its id, or "pin". A pin counts even when it
-- isn't the tracked thing, as long as no quest is
function M:Target()
  local S = C_SuperTrack
  local pin = C_Map and Ask(C_Map.HasUserWaypoint)
  if pin and S and Ask(S.IsSuperTrackingUserWaypoint) then return "pin" end
  local quest = S and Ask(S.GetSuperTrackedQuestID)
  if quest and quest > 0 then return "quest", quest end
  if pin then return "pin" end
end

-- Where a quest wants you: the next stop if the game gives one, else its spot
-- on the map you're on. Also says which of the two it was (for travelcheck)
function M:QuestSpot(quest)
  local Q = C_QuestLog
  if not (Q and CreateVector2D) then return end
  local map, x, y = Ask(Q.GetNextWaypoint, quest)
  if map and x and y then
    local at = World(map, CreateVector2D(x, y))
    if at then return at, "next stop" end
  end
  map = MyMap()
  for _, q in ipairs(map and Ask(Q.GetQuestsOnMap, map) or {}) do
    if q.questID == quest and q.x and q.y then return World(map, CreateVector2D(q.x, q.y)), "quest map" end
  end
end

-- Yards to go, or nil when the game won't say; second result: another continent
function M:Distance(kind, quest)
  local at
  if kind == "pin" then
    local p = Ask(C_Map.GetUserWaypoint)
    at = p and World(p.uiMapID, p.position)
  else
    local now, c = GetTime(), self.spot
    if not c or c.quest ~= quest or now - c.when > KEEP then
      c = { quest = quest, when = now, at = self:QuestSpot(quest) }
      self.spot = c
    end
    at = c.at
  end
  local me = at and self:Me()
  if me then
    if me.land ~= at.land then return nil, true end
    return math.sqrt((me.x - at.x) ^ 2 + (me.y - at.y) ^ 2)
  end
  if kind == "quest" and C_QuestLog then
    local sq, near = Ask(C_QuestLog.GetDistanceSqToQuest, quest)
    if sq and near and sq > 0 then return math.sqrt(sq) end
  end
end

function M:Forget() self.seen, self.left = {}, nil end

-- Note the distance now; returns the seconds left, or nil when there's no telling
function M:Look(now, d)
  local seen = self.seen
  local last = seen[#seen]
  if last then
    if now - last.at < 0.3 then return self.left end -- asked twice in one go
    local moved = math.abs(d - last.d)
    if moved > JUMP or moved < STILL or now - last.at > WINDOW then self:Forget(); seen = self.seen end
  end
  self.left = nil
  seen[#seen + 1] = { at = now, d = d }
  while now - seen[1].at > WINDOW + 0.1 do table.remove(seen, 1) end
  local took = now - seen[1].at
  if took < ENOUGH then return end
  local speed = (seen[1].d - d) / took
  if speed < SLOWEST then return end
  local left = d / speed
  self.left = left <= LONGEST and left or nil
  return self.left
end

-- The strip's text; false hides the slot
function M:Text()
  local kind, quest = self:Target()
  if kind ~= self.kind or quest ~= self.quest then
    self.kind, self.quest, self.spot = kind, quest, nil
    self:Forget()
  end
  if not kind then return false end
  local d, abroad = self:Distance(kind, quest)
  local label = T.Hex("muted", kind == "pin" and "Map pin " or "Quest ")
  if abroad then self:Forget(); return label .. T.Hex("dim", "another continent") end
  if not d then self:Forget(); return false end
  local left = self:Look(GetTime(), d)
  if d <= THERE then return label .. T.Hex("gain", "you're there") end
  return label .. T.Hex("text", M.Yards(d)) .. (left and ("   " .. T.Hex("goldText", M.Clock(left))) or "")
end

function M:Tooltip(lines)
  local name = self.kind == "quest" and C_QuestLog and Ask(C_QuestLog.GetTitleForQuestID, self.quest)
  if name then table.insert(lines, T.Hex("text", name)) end
  table.insert(lines, "How far in a straight line, and how long at the speed you're closing in.")
  table.insert(lines, T.Hex("dim", "The time shows while you're heading there."))
  return self.kind == "pin" and "Map pin" or "Selected quest"
end

-- /rozza travelcheck: what the game tells us, for when it doesn't show
function M:Why()
  local kind, quest = self:Target()
  R:Print("travel time: strip slot " .. (self.on and "on" or "off (Info strip module is off)"))
  R:Print("tracking: " .. (kind or "nothing") .. (quest and (" " .. quest) or "")
    .. ", pin set: " .. tostring(C_Map and Ask(C_Map.HasUserWaypoint) or false))
  R:Print("your map: " .. tostring(MyMap()) .. ", your position: " .. (self:Me() and "yes" or "no"))
  if kind == "quest" then
    local at, how = self:QuestSpot(quest)
    R:Print("quest spot: " .. (at and how or "none") .. ", game's distance squared: "
      .. tostring(C_QuestLog and Ask(C_QuestLog.GetDistanceSqToQuest, quest)))
  end
  if kind then
    local d, abroad = self:Distance(kind, quest)
    R:Print("distance: " .. (abroad and "another continent" or d and M.Yards(d) or "none"))
  end
end

function M:OnEnable()
  self:Forget()
  if not R:IsEnabled("infostrip") then return end
  self.on = true
  R.Strip:AddSlot("travel", { order = 40, hold = true,
    text = function() return M:Text() end,
    tooltip = function(lines) return M:Tooltip(lines) end })
end
