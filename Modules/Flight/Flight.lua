-- Flight timer: how long until you land on a flight path.
--
-- The game doesn't say how long a flight takes, so ROZZAui times every flight
-- you take and remembers it, account-wide, by where you left from and where
-- you're going. The first time on a route the bar counts up ("learning");
-- after that it counts down to landing. A reload mid-flight carries on.
local _, R = ...
local T, W = R.T, R.W

local M = R:NewModule("flight", {
  name = "Flight timer",
  icon = "chevron",
  order = 48,
  desc = "Time to destination on flight paths. Learns each route the first time you fly it, then counts down.",
  defaults = { pos = {} },
})

function M.Now() return time() end

local function Times()
  R.db.flightTimes = R.db.flightTimes or {}
  return R.db.flightTimes
end

function M.Key(from, to) return (from or "?") .. " > " .. (to or "?") end

-- How long a route took last time (seconds), or nil if you haven't flown it.
function M:Known(from, to)
  local t = Times()[M.Key(from, to)]
  return t and t.secs
end

---------------------------------------------------------------------------
-- Where you are and where you're going (flight map open)
---------------------------------------------------------------------------
local function Plain(v) return type(v) == "string" and v ~= "" and not R.IsSecret(v) and v or nil end

function M:Here()
  if NumTaxiNodes and TaxiNodeGetType and TaxiNodeName then
    local ok, n = pcall(NumTaxiNodes)
    for i = 1, (ok and n or 0) do
      local okT, kind = pcall(TaxiNodeGetType, i)
      if okT and kind == "CURRENT" then
        local okN, name = pcall(TaxiNodeName, i)
        if okN and Plain(name) then return name end
      end
    end
  end
  -- newer flight map
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and GetTaxiMapID then
    local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, GetTaxiMapID())
    local current = Enum and Enum.FlightPathState and Enum.FlightPathState.Current
    if ok and type(nodes) == "table" then
      for _, node in ipairs(nodes) do
        if current ~= nil and node.state == current and Plain(node.name) then return node.name end
      end
    end
  end
end

-- You picked a destination on the flight map.
function M:Depart(slot)
  local ok, to = pcall(TaxiNodeName, slot)
  to = ok and Plain(to)
  if not to then return end
  R.char.flight = { from = self:Here(), to = to, picked = M.Now() }
  self:Watch()
end

---------------------------------------------------------------------------
-- In the air
---------------------------------------------------------------------------
function M:Watch()
  if self.ticker then return end
  self.ticker = R:Every(0.5, function() M:Tick() end)
end

function M:Stop()
  if self.ticker then self.ticker:Cancel(); self.ticker = nil end
  if self.bar then self.bar:Hide() end
end

function M:Tick()
  local f = R.char.flight
  if not f then self:Stop() return end
  local onTaxi = UnitOnTaxi("player")
  if R.IsSecret(onTaxi) then return end
  if not f.start then
    if onTaxi then
      f.start = M.Now() -- wheels up
      R:Fire("FLIGHT_CHANGED")
    elseif M.Now() - (f.picked or 0) > 15 then
      R.char.flight = nil; self:Stop() -- never took off
      return
    end
  elseif not onTaxi then
    self:Landed()
    return
  end
  self:Show()
end

function M:Landed()
  local f = R.char.flight
  R.char.flight = nil
  self:Stop()
  R:Fire("FLIGHT_CHANGED")
  if not (f and f.start and f.from and f.to) then return end
  local secs = M.Now() - f.start
  if secs < 5 or secs > 3600 then return end -- not a real flight time
  local key = M.Key(f.from, f.to)
  local new = not Times()[key]
  Times()[key] = { secs = secs, at = time() } -- shared = who gave it, on ones from Link
  if new then R:Fire("FLIGHT_LEARNED", key, secs) end
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
local function Clock(s)
  s = math.max(0, math.floor(s + 0.5))
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

R:Movable("flight", { label = "Flight time", module = "flight", at = { "TOP", 0, -90 },
  db = function() return M.db, "pos" end, build = function() M:Build() end })

local LEFT = 56 -- past the emblem

function M:Build()
  if self.bar then return end
  local f = W.Frame(UIParent, 300, 64, "bg", "line")
  f:SetFrameStrata("MEDIUM")
  f:EnableMouse(true)
  R.Move.Attach("flight", f)
  W.Emblem(f, self, 32):SetPoint("LEFT", 14, 0)
  f.dest = W.Text(f, "", 13, "text", "bold"); f.dest:SetPoint("TOPLEFT", LEFT, -11); f.dest:SetPoint("RIGHT", -70, 0)
  f.dest:SetWordWrap(false)
  f.time = W.Text(f, "", 14, "goldSoft", "bold", "RIGHT"); f.time:SetPoint("TOPRIGHT", -14, -10)
  f.note = W.Text(f, "", 10, "muted"); f.note:SetPoint("TOPLEFT", LEFT, -39); f.note:SetPoint("RIGHT", -14, 0)
  f.note:SetWordWrap(false)
  f.track = W.Fill(f, "field", nil, "ARTWORK"); f.track:SetHeight(8)
  f.track:SetPoint("TOPLEFT", LEFT, -29); f.track:SetPoint("TOPRIGHT", -14, -29)
  f.fill = f:CreateTexture(nil, "OVERLAY"); f.fill:SetTexture(T.media .. "Skin\\bar"); f.fill:SetVertexColor(0.16, 0.60, 0.80)
  f.fill:SetHeight(8); f.fill:SetPoint("LEFT", f.track)
  f:Hide()
  self.bar = f
end

function M:Show()
  local fl = R.char.flight
  if not (fl and fl.start) then return end
  self:Build()
  local f = self.bar
  local gone = M.Now() - fl.start
  local known = fl.from and self:Known(fl.from, fl.to)
  f.dest:SetText(T.Hex("muted", "To ") .. fl.to)
  if known then
    local left = known - gone
    f.time:SetText(left > 0 and Clock(left) or T.Hex("gain", "landing"))
    f.note:SetText(T.Hex("muted", "of " .. Clock(known) .. (fl.from and ("  \194\183  from " .. fl.from) or "")))
    local w = (f:GetWidth() or 300) - LEFT - 14
    f.fill:SetWidth(math.max(1, w * math.min(1, gone / known)))
    f.fill:Show()
  else
    f.time:SetText(Clock(gone))
    f.note:SetText(T.Hex("muted", "first time on this route: timing it for next time"))
    f.fill:Hide()
  end
  f:Show()
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  if TakeTaxiNode then hooksecurefunc("TakeTaxiNode", function(slot) M:Depart(slot) end) end
  -- reloaded or logged in mid-flight: carry on
  local f = R.char.flight
  if f then
    local on = UnitOnTaxi("player")
    if on and not R.IsSecret(on) then self:Watch() else R.char.flight = nil end
  end
end
