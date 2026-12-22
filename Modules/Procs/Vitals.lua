-- Procs, warlock: health and mana globes, one each side of the info strip
-- (health left, mana right). Myles's drawing (dev/art/source/globe.png; textures
-- from dev/art/make_globes.py) drains from the top down like liquid: the swirl
-- turns slowly, bubbles rise, waves run along the level. They follow the strip
-- when it's dragged, scaled or grows. (1.8.0-1.8.3 had arcs across the screen;
-- Myles found them obtrusive.)
--
-- Forever hides health and mana as numbers in combat, so the level is the
-- game's own StatusBar, which takes hidden values. It draws nothing itself: a
-- frame pinned to its fill clips the drawing, which stays put, and the waves
-- are pinned to the top of the fill. Warnings use the game's health/mana curves
-- for an alpha (as the SW:D skull does): low health pulses the health globe;
-- low mana with plenty of health pulses the mana globe and says Life Tap.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.procs

local MEDIA = "Interface\\AddOns\\ROZZAui\\Media\\Vitals\\"
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local TAP_MANA, TAP_HEALTH = 35, 70 -- Life Tap: mana under this %, health over this %
local SIZE, GAP = 56, -7 -- globe width; space to the strip (less than none: they cover its ends)
-- the drawing's units: rim 218 wide, ball 208, on 256 square textures; waves 16 tall, 6 of it below the level
local RIM, BALL, SQUARE, WAVE, SINK = 218, 208, 256, 16, 6

local function Num(v) return type(v) == "number" and not IsSecret(v) and v or nil end
local function Bool(v) if IsSecret(v) then return nil end return v end

-- On or off: per character (two warlocks, one levelling, one not)
function M.VitalsOn()
  local o = M:Off().vitals
  if o == nil then return true end
  return not o
end
function M.SetVitalsOn(v)
  M:Off().vitals = not v
  M:UpdateVitals()
end

---------------------------------------------------------------------------
-- One globe
---------------------------------------------------------------------------
local function Layer(parent, level, all)
  local f = CreateFrame("Frame", nil, parent)
  f:SetAllPoints(all or parent)
  f:SetFrameLevel(level)
  return f
end
local function Tex(f, layer, file, r, g, b)
  local t = f:CreateTexture(nil, layer)
  t:SetTexture(MEDIA .. file)
  if r then t:SetVertexColor(r, g, b) end
  return t
end
local function Round(f, on) -- the ball's shape, for things that move inside it
  local m = f:CreateMaskTexture()
  m:SetAllPoints(on)
  m:SetTexture(MEDIA .. "mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  return m
end

local function Globe(parent, kind)
  local a = CreateFrame("Frame", nil, parent)
  a.kind, a.key = kind, kind == "health" and "hp" or "mp"
  local c = kind == "health" and { 1, 0.29, 0.29 } or { 0.31, 0.49, 1 }
  local lv = a:GetFrameLevel()

  -- behind: a soft glow, breathing, and the empty ball
  a.square = {} -- everything drawn on the 256 square
  a.glow = Tex(a, "BACKGROUND", "glow", c[1], c[2], c[3])
  a.back = a:CreateTexture(nil, "BORDER"); a.back:SetTexture(MEDIA .. "empty")
  a.square[1], a.square[2] = a.glow, a.back

  a.ball = CreateFrame("Frame", nil, a)
  a.ball:SetPoint("CENTER"); a.ball:SetFrameLevel(lv + 1)
  local ghost = Tex(a.ball, "BACKGROUND", kind) -- a trace of the swirl in the empty part
  ghost:SetAllPoints(); ghost:SetAlpha(0.13)

  -- the level: an invisible bar that only measures
  local b = CreateFrame("StatusBar", nil, a.ball)
  b:SetAllPoints(); b:SetFrameLevel(lv + 2)
  b:SetOrientation("VERTICAL")
  b:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  pcall(b.SetStatusBarColor, b, 1, 1, 1, 0)
  local ft = b:GetStatusBarTexture()
  if ft then ft:SetAlpha(0) end
  a.bar = b
  a.clip = CreateFrame("Frame", nil, b)
  a.clip:SetFrameLevel(lv + 3)
  if ft then a.clip:SetPoint("TOPLEFT", ft, "TOPLEFT"); a.clip:SetPoint("BOTTOMRIGHT", ft, "BOTTOMRIGHT") else a.clip:SetAllPoints(b) end
  pcall(a.clip.SetClipsChildren, a.clip, true)

  -- in it: the drawing, the size of the whole ball, and bubbles
  local hold = Layer(a.clip, lv + 4, a.ball)
  a.art = Tex(hold, "ARTWORK", kind); a.art:SetAllPoints()
  local mask = Round(hold, a.ball)
  a.bubbles = {}
  local seed = kind == "health" and 17 or 29
  local function rnd() seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646 end
  for i = 1, 8 do
    local t = Tex(hold, "OVERLAY", "bubble"); t:AddMaskTexture(mask)
    local dur = 3 + rnd() * 3
    a.bubbles[i] = { tex = t, dur = dur, off = rnd() * dur, x = 0.18 + rnd() * 0.64, size = 0.05 + rnd() * 0.05 }
  end

  -- waves along the level; the texture tiles sideways
  local wf = Layer(a.ball, lv + 5)
  a.waves = wf:CreateTexture(nil, "ARTWORK")
  a.waves:SetTexture(MEDIA .. kind .. "_crest", "REPEAT", "CLAMP")
  a.waves:AddMaskTexture(Round(wf, a.ball))
  a.level = ft or b

  -- in front: shading, shine and the gold rim
  local gf = Layer(a, lv + 6)
  a.square[3] = gf:CreateTexture(nil, "ARTWORK"); a.square[3]:SetTexture(MEDIA .. "glass")

  -- warning: a bright halo that pulses. Its frames take the game's curve alpha.
  a.warn = Layer(a, lv + 7); a.warn:SetAlpha(0)
  a.warn2 = Layer(a.warn, lv + 7) -- Life Tap: a second condition (health high)
  local pf = Layer(a.warn2, lv + 7)
  for i = 4, 5 do -- two, so it's bright enough over daylight
    a.square[i] = Tex(pf, "ARTWORK", "glow", c[1], c[2], c[3]); a.square[i]:SetBlendMode("ADD")
  end
  local ag = pf:CreateAnimationGroup()
  local fade = ag:CreateAnimation("Alpha")
  fade:SetFromAlpha(0.1); fade:SetToAlpha(1); fade:SetDuration(0.45)
  ag:SetLooping("BOUNCE")
  a.pulse = ag
  a.label = W.Text(a.warn2, "", 12, "text", "bold", "CENTER")
  a.label:SetPoint("TOP", a, "BOTTOM", 0, -5)
  a.label:SetShadowOffset(1, -1)
  a.label:SetTextColor(0.73, 0.81, 1)
  return a
end

-- Size both, and put them either side of the strip (or where it would be)
function M:PlaceVitals()
  local v = self.vit
  if not v then return end
  local d = self.db.vitalsSize or SIZE
  local u = d / RIM
  for _, a in ipairs({ v.hp, v.mp }) do
    a:SetSize(d, d)
    a.ball:SetSize(BALL * u, BALL * u)
    for _, t in ipairs(a.square) do t:ClearAllPoints(); t:SetPoint("CENTER", a); t:SetSize(SQUARE * u, SQUARE * u) end
    for _, b in ipairs(a.bubbles) do b.tex:SetSize(BALL * u * b.size, BALL * u * b.size) end
    a.waves:ClearAllPoints()
    a.waves:SetPoint("BOTTOMLEFT", a.level, "TOPLEFT", 0, -SINK * u)
    a.waves:SetPoint("BOTTOMRIGHT", a.level, "TOPRIGHT", 0, -SINK * u)
    a.waves:SetHeight(WAVE * u)
    a:ClearAllPoints()
  end
  local ui = R.db.ui
  v.strip, v.scale = R.Strip.frame, ui.scale
  v:SetScale(ui.scale or 1)
  if v.strip then
    v.hp:SetPoint("RIGHT", v.strip, "LEFT", -GAP, 0)
    v.mp:SetPoint("LEFT", v.strip, "RIGHT", GAP, 0)
  else
    v.hp:SetPoint("TOPRIGHT", UIParent, "TOP", -10, -10)
    v.mp:SetPoint("TOPLEFT", UIParent, "TOP", 10, -10)
  end
end

---------------------------------------------------------------------------
-- Movement: turning swirl, rising bubbles, running waves, breathing glow
---------------------------------------------------------------------------
local function Animate(a, t)
  local d = (M.db.vitalsSize or SIZE) / RIM * BALL
  a.art:SetRotation(-(t % 50) / 50 * 2 * math.pi)
  for _, b in ipairs(a.bubbles) do
    local p = ((t + b.off) / b.dur) % 1
    b.tex:SetPoint("CENTER", a.ball, "BOTTOMLEFT", b.x * d, p * d)
    b.tex:SetAlpha(0.8 * math.max(0, math.min(1, p / 0.15, (1 - p) / 0.2)))
  end
  local o = (t / 7.2) % 1
  a.waves:SetTexCoord(o, o + 1, 0, 1)
  a.glow:SetAlpha(0.35 + 0.2 * math.sin(t * 1.85))
end

---------------------------------------------------------------------------
-- Values and warnings
---------------------------------------------------------------------------
local curves = {}
-- A step curve: alpha 1 below `at` (0-1) and 0 above it, or the other way round
local function StepCurve(key, at, below)
  local c = curves[key]
  if c and c.at == at then return c.c end
  if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
  local ok, cv = pcall(function()
    local cv = C_CurveUtil.CreateColorCurve()
    if cv.SetType and Enum.LuaCurveType then cv:SetType(Enum.LuaCurveType.Step) end
    cv:AddPoint(0, CreateColor(1, 1, 1, below and 1 or 0))
    cv:AddPoint(at + 0.0001, CreateColor(1, 1, 1, below and 0 or 1))
    return cv
  end)
  if not ok then return nil end
  curves[key] = { c = cv, at = at }
  return cv
end

-- Readable percentages (nil when the game hides them)
local function Pcts()
  local hp, hm = Num(UnitHealth("player")), Num(UnitHealthMax("player"))
  local mp, mm = Num(UnitPower("player", MANA)), Num(UnitPowerMax("player", MANA))
  return (hp and hm and hm > 0) and hp / hm * 100 or nil, (mp and mm and mm > 0) and mp / mm * 100 or nil
end

-- frame alpha 1 when the unit's health/mana is below (or above) pct; numbers
-- if readable, else the game's curve. false if neither works.
local function Gate(f, what, pct, below, known)
  if known then
    f:SetAlpha(((below and known < pct) or (not below and known > pct)) and 1 or 0)
    return true
  end
  local cv = StepCurve(what .. (below and "<" or ">"), pct / 100, below)
  if not cv then return false end
  return (pcall(function()
    local col
    if what == "health" then col = UnitHealthPercent("player", false, cv)
    else col = UnitPowerPercent("player", MANA, false, cv) end
    f:SetAlpha(select(4, col:GetRGBA()))
  end))
end

-- the level eases toward a new value (liquid), where the game can do that
local EASE = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
local function SetLevel(a, cur, max)
  local b = a.bar
  pcall(b.SetMinMaxValues, b, 0, max)
  if not (EASE and pcall(b.SetValue, b, cur, EASE)) then pcall(b.SetValue, b, cur) end
end

function M:UpdateVitals()
  local v = self.vit
  if not v then
    if self.VitalsOn() and select(2, UnitClass("player")) == "WARLOCK" then self:BuildVitals() end
    return
  end
  -- the strip is built after the modules, and its size setting can change
  if v.strip ~= R.Strip.frame or v.scale ~= R.db.ui.scale then self:PlaceVitals() end
  if v.testing then return end
  if not self.VitalsOn() then v:Hide(); return end
  v:Show()
  SetLevel(v.hp, UnitHealth("player"), UnitHealthMax("player"))
  SetLevel(v.mp, UnitPower("player", MANA), UnitPowerMax("player", MANA))
  if Bool(UnitIsDeadOrGhost("player")) then v.hp.warn:Hide(); v.mp.warn:Hide(); return end
  local hp, mp = Pcts()

  -- low health: the health globe pulses
  local low = self.db.vitalsLowHP or 30
  if low > 0 and Gate(v.hp.warn, "health", low, true, hp) then v.hp.warn:Show() else v.hp.warn:Hide() end
  -- Life Tap: mana low and health high (two frames, so the curve alphas multiply)
  if self.db.vitalsTap and M.Known and M.Known("Life Tap")
    and Gate(v.mp.warn, "mana", TAP_MANA, true, mp) and Gate(v.mp.warn2, "health", TAP_HEALTH, false, hp) then
    v.mp.label:SetText("Life Tap"); v.mp.warn:Show()
  else
    v.mp.warn:Hide()
  end
end

function M:BuildVitals()
  if self.vit then return self.vit end
  local v = CreateFrame("Frame", "ROZZAuiVitals", UIParent)
  v:SetFrameStrata("MEDIUM"); v:EnableMouse(false)
  v:SetFrameLevel(30) -- over the strip
  v:SetAllPoints(UIParent)
  v.hp = Globe(v, "health")
  v.mp = Globe(v, "mana")
  v.hp.pulse:Play(); v.mp.pulse:Play()
  local next = 0
  local drawn = 0
  local function Frame(s)
    local t = GetTime()
    if t >= next then next = t + 0.05; M:UpdateVitals() end
    -- slow drifting shapes: 30 times a second looks the same as every frame
    if t - drawn >= 0.03 then drawn = t; Animate(s.hp, t); Animate(s.mp, t) end
  end
  v:SetScript("OnUpdate", function(s)
    local ok, err = pcall(Frame, s)
    if not ok then
      s:SetScript("OnUpdate", nil)
      R:Error("globes", err)
      R:Print("Health and mana globes stopped: " .. tostring(err))
    end
  end)
  self.vit = v
  self:PlaceVitals()
  return v
end

-- Shows both for 15 seconds: health low (pulsing), mana low with Life Tap
function M:TestVitals()
  local v = self:BuildVitals()
  local run = {}
  v.testing = run
  SetLevel(v.hp, 22, 100); SetLevel(v.mp, 14, 100)
  v.hp.warn:SetAlpha(1); v.hp.warn:Show()
  v.mp.warn:SetAlpha(1); v.mp.warn2:SetAlpha(1); v.mp.label:SetText("Life Tap"); v.mp.warn:Show()
  v:Show()
  R:Print("Health and mana globes: test for 15 seconds (low health, and a Life Tap reminder).")
  R:After(15, function()
    if v.testing == run then v.testing = nil; M:UpdateVitals() end
  end)
end

function M:EnableVitals()
  if select(2, UnitClass("player")) ~= "WARLOCK" then return end
  if self.VitalsOn() then self:BuildVitals(); self:UpdateVitals() end
end

---------------------------------------------------------------------------
-- Settings (Procs page, warlock section)
---------------------------------------------------------------------------
function M:BuildVitalsOptions(card, caps, toggle)
  caps("Health and mana globes")
  local r = card("Show them", "Health left of the info strip, mana right. They move with it. This character only.")
  W.Toggle(r, function() return M.VitalsOn() end, function(on) M.SetVitalsOn(on) end):SetPoint("RIGHT", -12, 0)
  local lr = card("Low health pulse", "The health globe pulses below this. 0 turns it off.")
  W.Slider(lr, function() return M.db.vitalsLowHP or 30 end, function(x) M.db.vitalsLowHP = x; M:UpdateVitals() end,
    0, 60, 5, function(x) return x == 0 and T.Hex("muted", "off") or (x .. "%") end, 120):SetPoint("RIGHT", -12, 0)
  toggle(card("Life Tap reminder", "Mana under " .. TAP_MANA .. "% while health is over " .. TAP_HEALTH .. "%: the mana globe pulses and says Life Tap."), "vitalsTap", function() M:UpdateVitals() end)
  local wr = card("Size", "How wide each globe is.")
  W.Slider(wr, function() return M.db.vitalsSize or SIZE end, function(x) M.db.vitalsSize = x; M:PlaceVitals() end,
    36, 120, 4, function(x) return x .. "px" end, 120):SetPoint("RIGHT", -12, 0)
  local te = card("Test", "15 seconds of low health and a Life Tap reminder.")
  W.Button(te, "Test", "primary", function() M:TestVitals() end):SetPoint("RIGHT", -12, 0)
end
