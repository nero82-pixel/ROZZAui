-- Buffs: water breathing warning. Big text on screen when Unending Breath or a
-- water breathing potion is about to run out (last 30 seconds) and when it has.
-- Only while you're in the water; if it ran out on land, you're told when you
-- next go under and the breath bar starts.
--
-- The game hides buffs in combat, so the end time is remembered from the last
-- look and counted down here. The breath bar starting is proof it's gone.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.buffs

-- Unending Breath (warlock), Water Breathing (shaman, and the elixir), and the
-- Greater Water Breathing elixir
M.BREATH = { "Unending Breath", "Water Breathing", "Greater Water Breathing" }
local WARN = 30      -- seconds left when the countdown starts
local GONE = 8       -- how long "gone" stays up
local DRY = 600      -- ran out on land: still worth saying this much later

local function Yes(f, ...)
  if not f then return false end
  local v = f(...)
  return not IsSecret(v) and v and true or false
end
local function Wet() return Yes(IsSwimming) or Yes(IsSubmerged) end
local function Hidden()
  return InCombatLockdown() or Yes(C_Secrets and C_Secrets.ShouldAurasBeSecret)
end
-- Druids breathe under water in aquatic form
local function Aquatic()
  if select(2, UnitClass("player")) ~= "DRUID" or not GetShapeshiftFormID then return false end
  local id = GetShapeshiftFormID()
  return not IsSecret(id) and id == 4
end

---------------------------------------------------------------------------
-- The warning itself
---------------------------------------------------------------------------
function M:BuildBreath()
  if self.breath then return self.breath end
  local f = CreateFrame("Frame", "ROZZAuiBreath", UIParent)
  f:SetSize(520, 70)
  f:SetFrameStrata("HIGH")
  f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(false)
  local p = self.db.breathPos
  if p and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 260) end
  f.big = W.Text(f, "", 34, "loss", "bold", "CENTER")
  f.big:SetPoint("TOP"); f.big:SetShadowColor(0, 0, 0, 1); f.big:SetShadowOffset(2, -2)
  f.sub = W.Text(f, "", 16, "text", "bold", "CENTER")
  f.sub:SetPoint("TOP", f.big, "BOTTOM", 0, -4); f.sub:SetShadowColor(0, 0, 0, 1); f.sub:SetShadowOffset(1, -1)
  f:SetScript("OnUpdate", function(s) s:SetAlpha(0.8 + 0.2 * math.sin(GetTime() * 6)) end)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local a, _, rp, x, y = s:GetPoint()
    M.db.breathPos = { a, rp, x, y }
  end)
  f:Hide()
  self.breath = f
  return f
end

local function Say(color, big, sub)
  local f = M:BuildBreath()
  T.SetColor(f.big, color)
  f.big:SetText(big); f.sub:SetText(sub or "")
  f:Show()
end
local function Sound()
  if M.db.breathSound then PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master") end
end

---------------------------------------------------------------------------
-- Keeping track. M.breathEnd: when the buff runs out (nil: none, or no timer)
---------------------------------------------------------------------------
-- sure: the buff was seen to be gone, not just counted down while hidden
function M:BreathGone(sure)
  self.breathEnd, self.breathTold = nil, nil
  if Yes(UnitIsDeadOrGhost, "player") or Aquatic() then return end
  if not Wet() then self.breathDry = GetTime(); return end
  self.breathDry = nil
  self.breathGoneAt = GetTime()
  Say("loss", "WATER BREATHING GONE", sure and "Get to the surface" or "It should have just run out. Get to the surface")
  Sound()
end

function M:BreathLook()
  local left = self.AuraLeft(self.BREATH)
  if left and left ~= math.huge then
    self.breathEnd = GetTime() + left
    self.breathGoneAt, self.breathDry = nil, nil
  elseif not Hidden() then
    if left then self.breathEnd, self.breathGoneAt, self.breathDry = nil, nil, nil -- no timer: never runs out
    elseif self.breathEnd then self:BreathGone(true) end
  end
end

function M:BreathTick()
  if self.breathTest then return end
  if not self.db.breath then
    self.breathEnd, self.breathGoneAt = nil, nil
    if self.breath then self.breath:Hide() end
    return
  end
  if self.breathEnd then self:BreathLook() end
  local now = GetTime()
  if self.breathEnd and self.breathEnd <= now then self:BreathGone(false) end
  local left = self.breathEnd and self.breathEnd - now
  if left and left > WARN then self.breathTold = nil end
  if left and left <= WARN and Wet() and not Aquatic() then
    Say("warn", "WATER BREATHING: " .. math.ceil(left) .. "s", "Running out")
    if not self.breathTold then self.breathTold = true; Sound() end
  elseif not (self.breathGoneAt and now - self.breathGoneAt < GONE and Wet()) then
    self.breathGoneAt = nil
    if self.breath then self.breath:Hide() end
  end
end

-- The breath bar started: you're holding your breath, so nothing is helping
function M:BreathBar(timer)
  if IsSecret(timer) or timer ~= "BREATH" or not self.db.breath then return end
  if self.breathEnd then
    if Hidden() then self:BreathGone(true) else self:BreathLook() end
  elseif self.breathDry then
    local ago = GetTime() - self.breathDry
    self.breathDry = nil
    if ago < DRY then self:BreathGone(true) end
  end
end

function M:TestBreath()
  local f = self:BuildBreath()
  self.breathTest = true
  Say("loss", "WATER BREATHING GONE", "Drag me where you want it")
  Sound()
  f:EnableMouse(true)
  R:Print("Water breathing warning test: drag it where you want it. It goes away in 15 seconds.")
  C_Timer.After(15, function() M.breathTest = false; f:EnableMouse(false); M:BreathTick() end)
end

function M:EnableBreath()
  R:On("UNIT_AURA", function(unit) if unit == "player" and M.db.breath and not M.breathQuiet then M:BreathLook(); M:BreathTick() end end)
  R:On("MIRROR_TIMER_START", function(timer) M:BreathBar(timer) end)
  R:On("PLAYER_REGEN_ENABLED", function() if M.db.breath and not M.breathQuiet then M:BreathLook(); M:BreathTick() end end)
  -- buffs can read as missing for a moment around a loading screen
  local function settle()
    M.breathQuiet = true
    C_Timer.After(3, function() M.breathQuiet = false; if M.db.breath then M:BreathLook() end end)
  end
  R:On("PLAYER_LEAVING_WORLD", function() M.breathQuiet = true end)
  R:On("PLAYER_ENTERING_WORLD", settle)
  settle()
  C_Timer.NewTicker(0.5, function()
    if M.breathQuiet then return end
    if M.breathEnd or M.breathGoneAt or (M.breath and M.breath:IsShown()) then M:BreathTick() end
  end)
end

function M:BuildBreathOptions(card, caps, toggle)
  caps("Water breathing")
  toggle(card("Warn when it runs out", "Big text in the last 30 seconds and when it's gone, while you're in the water."), "breath", function() M:BreathLook(); M:BreathTick() end)
  toggle(card("Warning sound", "Plays at 30 seconds left and when it's gone."), "breathSound")
  W.Button(card("Position", "Shows the warning for 15 seconds so you can drag it."), "Test", "primary", function() M:TestBreath() end):SetPoint("RIGHT", -12, 0)
end
