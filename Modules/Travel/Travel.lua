-- Travel time: how long until you reach the marker the game shows in the world
-- for your map pin or selected quest, written under its distance.
--
-- Worked out from how fast the distance is really dropping, not your running
-- speed, so mounts, flights and going the long way round a hill all count. Our
-- text hangs on the game's marker: it hides and fades with it, and our timer
-- doesn't run at all while there's no marker.
local _, R = ...

local M = R:NewModule("travel", {
  name = "Travel time",
  icon = "chevron",
  order = 49,
  desc = "Shows how long until you get there under the marker for your map pin or selected quest, while you're heading towards it.",
})

local EVERY = 0.5    -- seconds between looks
local WINDOW = 4     -- judge the speed over this long
local ENOUGH = 1.5   -- ...once we have at least this much
local JUMP = 60      -- yards in one look: a new target or a teleport, not travel
local STILL = 0.05   -- yards in one look: standing still
local SLOWEST = 0.5  -- yards a second closer; less isn't heading there
local LONGEST = 3600 -- seconds; past this it's a guess nobody needs

-- 45s, 3m 20s: to the second under a minute, then to the nearest 5
function M.Clock(s)
  if s < 59.5 then return string.format("%ds", math.max(1, math.floor(s + 0.5))) end
  s = math.floor(s / 5 + 0.5) * 5
  return string.format("%dm %02ds", math.floor(s / 60), s % 60)
end

-- Yards to the marker, or nil when the game won't say (none set, instances)
function M:Distance()
  if not (C_Navigation and C_Navigation.GetDistance) then return end
  local ok, d = pcall(C_Navigation.GetDistance)
  if not ok or R.IsSecret(d) or type(d) ~= "number" or d <= 0 then return end
  return d
end

function M:Forget() self.seen = {} end

-- Take a look now; returns the seconds left, or nil when there's no telling
function M:Look(now)
  local d = self:Distance()
  local seen = self.seen
  local last = seen[#seen]
  if not d then self:Forget() return end
  if last then
    local moved = math.abs(d - last.d)
    if moved > JUMP or moved < STILL or now - last.at > WINDOW then self:Forget(); seen = self.seen end
  end
  seen[#seen + 1] = { at = now, d = d }
  while now - seen[1].at > WINDOW + 0.01 do table.remove(seen, 1) end
  local took = now - seen[1].at
  if took < ENOUGH then return end
  local speed = (seen[1].d - d) / took
  if speed < SLOWEST then return end
  local left = d / speed
  return left <= LONGEST and left or nil
end

function M:Update()
  local left = self:Look(GetTime())
  -- the game hides its distance while the marker sits at the edge of the screen
  local dist = self.marker.DistanceText
  local shown = left and dist:IsShown()
  self.text:SetText(shown and self.Clock(left) or "")
end

function M:Attach()
  local marker = _G.SuperTrackedFrame
  if self.frame or not (marker and marker.DistanceText) then return end
  self.marker = marker
  self:Forget()
  local f = CreateFrame("Frame", nil, marker)
  f:SetSize(1, 1)
  f:SetPoint("TOP", marker.DistanceText, "BOTTOM", 0, 3)
  local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight") -- the game's own font, to match the distance
  t:SetPoint("TOP")
  self.frame, self.text = f, t
  local since = 0
  f:SetScript("OnUpdate", R:Guard("travel time", function(_, dt)
    since = since + dt
    if since < EVERY then return end
    since = 0
    M:Update()
  end))
end

function M:OnEnable()
  self:Attach()
  R:On("NAVIGATION_FRAME_CREATED", function() M:Attach() end) -- if the game's marker loads late
  R:On("SUPER_TRACKING_CHANGED", function()                   -- a different pin or quest
    if M.frame then M:Forget(); M.text:SetText("") end
  end)
end
