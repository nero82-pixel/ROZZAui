-- Procs, warlock: health and mana arcs. Myles's drawing (dev/art/source/
-- HnMbars.png) across the top of the screen for health, flipped for mana
-- (default above the action bars). Each drains from both ends toward the
-- middle, like liquid: a soft edge, a glowing surface, and the level easing
-- down rather than jumping.
--
-- Forever hides health and mana as numbers in combat, so each half of an arc
-- is measured by the game's own StatusBar, which takes hidden values: the
-- left half fills from the middle out to the left (reverse fill), the right
-- half from the middle out to the right. (The game ignored a centre fill
-- style, 1.8.0: it drained one way only.) The bar itself draws nothing: its
-- reverse fill slid the drawing along instead of cutting it (1.8.1). The
-- drawing is a plain texture over the whole half, clipped by a frame pinned to
-- the bar's (invisible) fill, so it stays put and only gets trimmed. A mask
-- stretched over the filled part fades its last stretch, so the end is soft. Flowing
-- light and bubbles sit in frames pinned to the filled parts that clip their
-- children, masked to the arc's shape. Warnings use the game's health/mana
-- curves for an alpha (as the SW:D skull does): low health pulses the health
-- arc; low mana with plenty of health pulses the mana arc and says Life Tap.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.procs

local MEDIA = "Interface\\AddOns\\ROZZAui\\Media\\Vitals\\"
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local TAP_MANA, TAP_HEALTH = 35, 70 -- Life Tap: mana under this %, health over this %
local HOME = { hp = { "TOP", "TOP", 0, 0 }, mp = { "BOTTOM", "BOTTOM", 0, 300 } }

-- The middle line of Myles's arc, 0-1 across and down the texture (top arc;
-- traced by dev/art/make_vitals.py). The mana arc is the same, flipped.
local SA, SB, SC = -2.12723, 2.12338, 0.21396
local function SpineY(u, flip)
  local y = SA * u * u + SB * u + SC
  return flip and 1 - y or y
end
M.VitalsSpine = SpineY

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
-- One arc: two halves, each a StatusBar filling from the middle outward
---------------------------------------------------------------------------
local SIDES = { l = -1, r = 1 }

-- A half over its half of arc a: an invisible StatusBar that measures, a frame
-- pinned to its fill that clips, and the drawing (fixed in place) inside that,
-- its drained end faded by a mask stretched over the filled part.
local function Half(a, parent, tex, side, blend)
  local b = CreateFrame("StatusBar", nil, parent)
  if side == "l" then
    b:SetPoint("TOPLEFT", a, "TOPLEFT"); b:SetPoint("BOTTOMRIGHT", a, "BOTTOM")
    pcall(b.SetReverseFill, b, true) -- fills from the middle out to the left
  else
    b:SetPoint("TOPLEFT", a, "TOP"); b:SetPoint("BOTTOMRIGHT", a, "BOTTOMRIGHT")
  end
  b:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  pcall(b.SetStatusBarColor, b, 1, 1, 1, 0)
  local ft = b:GetStatusBarTexture()
  if ft then ft:SetAlpha(0) end
  -- the filled part
  local c = CreateFrame("Frame", nil, b)
  if ft then c:SetPoint("TOPLEFT", ft, "TOPLEFT"); c:SetPoint("BOTTOMRIGHT", ft, "BOTTOMRIGHT") else c:SetAllPoints(b) end
  pcall(c.SetClipsChildren, c, true)
  -- the drawing, the size of the whole half so it never stretches or slides
  local hold = CreateFrame("Frame", nil, c)
  hold:SetAllPoints(b)
  local art = hold:CreateTexture(nil, "ARTWORK")
  art:SetAllPoints(); art:SetTexture(MEDIA .. tex .. "_" .. side)
  if blend then art:SetBlendMode(blend) end
  local m = hold:CreateMaskTexture()
  m:SetAllPoints(c)
  m:SetTexture(MEDIA .. "edge_" .. side, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  art:AddMaskTexture(m)
  b.clip, b.hold, b.art, b.edge, b.side = c, hold, art, m, side
  return b
end

local function Arc(parent, kind, flip)
  local a = CreateFrame("Frame", nil, parent)
  a.kind, a.flip = kind, flip
  a.key = kind == "health" and "hp" or "mp"
  a.core = kind == "health" and { 1, 0.55, 0.5 } or { 0.6, 0.75, 1 }
  a.bars = {}
  local function add(b) a.bars[#a.bars + 1] = b; return b end

  a.track = a:CreateTexture(nil, "BACKGROUND")
  a.track:SetAllPoints(); a.track:SetTexture(MEDIA .. (flip and "track_mana" or "track"))

  -- a soft glow behind, breathing
  a.glowF = CreateFrame("Frame", nil, a); a.glowF:SetAllPoints()
  -- Myles's drawing, one half each side
  a.barF = CreateFrame("Frame", nil, a); a.barF:SetAllPoints()
  a.barF:SetFrameLevel(a.glowF:GetFrameLevel() + 1)
  a.half, a.clips, a.masks = {}, {}, {}
  for side in pairs(SIDES) do
    add(Half(a, a.glowF, kind .. "_glow", side, "ADD"))
    local b = add(Half(a, a.barF, kind, side))
    a.half[side] = b
    -- the filled part of this half: flowing light and bubbles only show here
    local c = CreateFrame("Frame", nil, b.clip)
    c:SetAllPoints(a); c:SetFrameLevel(b.hold:GetFrameLevel() + 1)
    local m = c:CreateMaskTexture()
    m:SetAllPoints(a)
    m:SetTexture(MEDIA .. (flip and "mask_mana" or "mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    a.clips[side], a.masks[side] = c, m
  end

  a.sheens = {}
  for i = 1, 4 do
    local side = (i % 2 == 1) and "r" or "l"
    local s = a.clips[side]:CreateTexture(nil, "OVERLAY")
    s:SetTexture(MEDIA .. "sheen"); s:SetBlendMode("ADD"); s:AddMaskTexture(a.masks[side])
    a.sheens[i] = { tex = s, side = SIDES[side], off = i <= 2 and 0 or 0.5, peak = i <= 2 and 0.55 or 0.3 }
  end
  a.bubbles = {}
  local seed = kind == "health" and 17 or 29
  local function rnd() seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646 end
  for i = 1, 14 do
    local side = (i % 2 == 1) and "r" or "l"
    local b = a.clips[side]:CreateTexture(nil, "OVERLAY", nil, 1)
    b:SetTexture(MEDIA .. "bubble"); b:SetBlendMode("ADD"); b:AddMaskTexture(a.masks[side])
    local dur = 4.5 + rnd() * 4
    a.bubbles[i] = { tex = b, side = SIDES[side], dur = dur, off = rnd() * dur,
      dy = (rnd() - 0.5) * 0.07, size = 0.035 + rnd() * 0.035 }
  end

  -- the liquid's surface at each end: a soft glow pinned to where it has
  -- drained to, masked to the arc so only the bar itself lights up
  a.sparkF = CreateFrame("Frame", nil, a.barF)
  a.sparkF:SetAllPoints(a)
  a.sparkF:SetFrameLevel(a.barF:GetFrameLevel() + 3)
  a.sparkMask = a.sparkF:CreateMaskTexture()
  a.sparkMask:SetAllPoints(a)
  a.sparkMask:SetTexture(MEDIA .. (flip and "mask_mana" or "mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  a.sparks = {}
  for i, side in ipairs({ "l", "r" }) do
    local s = a.sparkF:CreateTexture(nil, "OVERLAY")
    s:SetTexture(MEDIA .. "spark"); s:SetBlendMode("ADD"); s:AddMaskTexture(a.sparkMask)
    s:SetVertexColor(a.core[1], a.core[2], a.core[3])
    local ft = a.half[side]:GetStatusBarTexture()
    -- just inside the end, so the glow sits on the fading liquid
    local edge = side == "l" and "LEFT" or "RIGHT"
    if ft then s:SetPoint("CENTER", ft, edge) else s:SetPoint("CENTER", a, edge) end
    a.sparks[i] = s
  end

  -- warning: a bright copy that pulses. Its frames take the game's curve alpha.
  a.warn = CreateFrame("Frame", nil, a)
  a.warn:SetAllPoints(); a.warn:SetAlpha(0)
  a.warn:SetFrameLevel(a.barF:GetFrameLevel() + 4)
  a.warn2 = CreateFrame("Frame", nil, a.warn) -- Life Tap: a second condition (health high)
  a.warn2:SetAllPoints()
  a.warnF = CreateFrame("Frame", nil, a.warn2); a.warnF:SetAllPoints()
  for side in pairs(SIDES) do add(Half(a, a.warnF, kind, side, "ADD")) end
  local ag = a.warnF:CreateAnimationGroup()
  local fade = ag:CreateAnimation("Alpha")
  fade:SetFromAlpha(0.1); fade:SetToAlpha(0.9); fade:SetDuration(0.55)
  ag:SetLooping("BOUNCE")
  a.pulse = ag
  a.label = W.Text(a.warn2, "", 13, "text", "bold", "CENTER")
  a.label:SetShadowOffset(1, -1)
  a.label:SetTextColor(0.75, 0.84, 1)

  -- dragging (only while testing)
  a:SetMovable(true); a:EnableMouse(false); a:RegisterForDrag("LeftButton")
  a:SetScript("OnDragStart", function(s) s:StartMoving() end)
  a:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    M.db.vitalsPos = M.db.vitalsPos or {}
    M.db.vitalsPos[s.key] = { p, rp, x, y }
  end)
  a.grip = W.Text(a, "Drag me", 12, "goldText", "bold", "CENTER")
  a.grip:SetShadowOffset(1, -1); a.grip:Hide()
  return a
end

-- Size and place both arcs from the settings
function M:PlaceVitals()
  local v = self.vit
  if not v then return end
  local w = self.db.vitalsWidth or 640
  local h = w / 4
  for _, a in ipairs({ v.hp, v.mp }) do
    a:SetSize(w, h)
    for _, s in ipairs(a.sheens) do s.tex:SetSize(w * 0.16, h) end
    for _, b in ipairs(a.bubbles) do b.tex:SetSize(h * b.size * 2, h * b.size * 2) end
    for _, s in ipairs(a.sparks) do s:SetSize(h * 0.35, h) end
    local p = self.db.vitalsPos and self.db.vitalsPos[a.key]
    if not (p and p[1]) then p = HOME[a.key] end
    a:ClearAllPoints(); a:SetPoint(p[1], UIParent, p[2], p[3], p[4]); a.at = p
    a.grip:ClearAllPoints()
    a.grip:SetPoint("CENTER", a, "TOPLEFT", w / 2, -h * SpineY(0.5, a.flip) + (a.flip and -h * 0.2 or h * 0.2))
  end
  -- Life Tap sits just inside the mana arc's middle
  v.mp.label:ClearAllPoints()
  v.mp.label:SetPoint("BOTTOM", v.mp, "TOPLEFT", w / 2, -h * SpineY(0.5, true) + h * 0.12)
end

function M:ResetVitals()
  self.db.vitalsPos = {}
  self:PlaceVitals()
end

---------------------------------------------------------------------------
-- Movement: flowing light, drifting bubbles, breathing glow, a gently
-- shimmering surface where it has drained to
---------------------------------------------------------------------------
local function Animate(a, t)
  local w, h = a:GetWidth(), a:GetHeight()
  if not (Num(w) and Num(h)) or w <= 0 then return end
  for _, s in ipairs(a.sheens) do
    local ph = (t / 2.8 + s.off) % 1
    s.tex:SetPoint("CENTER", a, "CENTER", s.side * ph * (w * 0.5 + w * 0.08), 0)
    s.tex:SetAlpha(s.peak * (1 - ph))
  end
  for _, b in ipairs(a.bubbles) do
    local prog = ((t + b.off) / b.dur) % 1
    local u = 0.5 + b.side * 0.45 * prog
    local y = SpineY(u, a.flip) + b.dy
    b.tex:SetPoint("CENTER", a, "TOPLEFT", u * w, -y * h)
    b.tex:SetAlpha(0.9 * math.max(0, math.min(1, prog / 0.15, (1 - prog) / 0.2)))
  end
  a.glowF:SetAlpha(0.3 + 0.35 * (0.5 + 0.5 * math.sin(t * 1.85)))
  if a.sparkF:IsShown() then
    a.sparks[1]:SetAlpha(0.55 + 0.25 * math.sin(t * 3.1))
    a.sparks[2]:SetAlpha(0.55 + 0.25 * math.sin(t * 2.7 + 1.3))
  end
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
local function SetBars(a, cur, max)
  for _, b in ipairs(a.bars) do
    pcall(b.SetMinMaxValues, b, 0, max)
    if not (EASE and pcall(b.SetValue, b, cur, EASE)) then pcall(b.SetValue, b, cur) end
  end
end
M.VitalsSetBars = SetBars

function M:UpdateVitals()
  local v = self.vit
  if not v then
    if self.VitalsOn() and select(2, UnitClass("player")) == "WARLOCK" then self:BuildVitals() end
    return
  end
  if v.testing then return end
  if not self.VitalsOn() then v:Hide(); return end
  v:Show()
  -- dead: fade out, but keep checking so they come back when you do
  if Bool(UnitIsDeadOrGhost("player")) then v.want = 0; return end
  SetBars(v.hp, UnitHealth("player"), UnitHealthMax("player"))
  SetBars(v.mp, UnitPower("player", MANA), UnitPowerMax("player", MANA))
  local hp, mp = Pcts()

  -- low health: the health arc pulses
  local low = self.db.vitalsLowHP or 30
  if low > 0 and Gate(v.hp.warn, "health", low, true, hp) then v.hp.warn:Show() else v.hp.warn:Hide() end
  -- Life Tap: mana low and health high (two frames, so the curve alphas multiply)
  if self.db.vitalsTap and M.Known and M.Known("Life Tap")
    and Gate(v.mp.warn, "mana", TAP_MANA, true, mp) and Gate(v.mp.warn2, "health", TAP_HEALTH, false, hp) then
    v.mp.label:SetText("Life Tap"); v.mp.warn:Show()
  else
    v.mp.warn:Hide()
  end

  -- the surface glow only while partly drained (always, if we can't tell)
  v.hp.sparkF:SetShown(not hp or (hp > 0.5 and hp < 99.5))
  v.mp.sparkF:SetShown(not mp or (mp > 0.5 and mp < 99.5))

  -- in a fight: full strength. Out of one: fade away once both are full.
  local fight = Bool(InCombatLockdown()) or Bool(UnitAffectingCombat("player"))
  v.want = fight and 1 or ((hp and mp and hp >= 99.5 and mp >= 99.5) and 0 or 0.8)
end

function M:BuildVitals()
  if self.vit then return self.vit end
  local v = CreateFrame("Frame", "ROZZAuiVitals", UIParent)
  v:SetFrameStrata("LOW"); v:EnableMouse(false)
  v:SetAllPoints(UIParent)
  v.hp = Arc(v, "health", false)
  v.mp = Arc(v, "mana", true)
  v.alpha, v.want = 0, 0.8
  v:SetAlpha(0)
  for _, a in ipairs({ v.hp, v.mp }) do a.pulse:Play() end
  local next = 0
  v:SetScript("OnUpdate", function(s, el)
    local ok, err = pcall(function()
      local t = GetTime()
      if t >= next then next = t + 0.05; M:UpdateVitals() end
      -- ease toward how visible it should be
      local d = (s.want or 0) - s.alpha
      if math.abs(d) > 0.01 then
        s.alpha = s.alpha + d * math.min(1, el * 4)
        s:SetAlpha(s.alpha)
      end
      if s.alpha > 0.01 then Animate(s.hp, t); Animate(s.mp, t) end
    end)
    if not ok then
      s:SetScript("OnUpdate", nil)
      R:Print("Health/mana arcs stopped: " .. tostring(err))
    end
  end)
  self.vit = v
  self:PlaceVitals()
  return v
end

-- Shows both for 15 seconds, draggable: health low (pulsing), mana low with Life Tap
function M:TestVitals()
  local v = self:BuildVitals()
  v.testing = true
  SetBars(v.hp, 25, 100); SetBars(v.mp, 15, 100)
  v.hp.warn:SetAlpha(1); v.hp.warn:Show()
  v.mp.warn:SetAlpha(1); v.mp.warn2:SetAlpha(1); v.mp.label:SetText("Life Tap"); v.mp.warn:Show()
  v.hp.sparkF:Show(); v.mp.sparkF:Show()
  for _, a in ipairs({ v.hp, v.mp }) do a:EnableMouse(true); a.grip:Show() end
  v.want = 1; v:Show()
  R:Print("Health and mana arcs: drag them where you want them. Back to normal in 15 seconds.")
  C_Timer.After(15, function()
    for _, a in ipairs({ v.hp, v.mp }) do a:EnableMouse(false); a.grip:Hide() end
    v.testing = false; M:UpdateVitals()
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
  caps("Health and mana arcs")
  local r = card("Show them", "Health across the top of the screen, mana above your action bars. This character only.")
  W.Toggle(r, function() return M.VitalsOn() end, function(on) M.SetVitalsOn(on) end):SetPoint("RIGHT", -12, 0)
  local lr = card("Low health pulse", "The health arc pulses below this. 0 turns it off.")
  W.Slider(lr, function() return M.db.vitalsLowHP or 30 end, function(x) M.db.vitalsLowHP = x; M:UpdateVitals() end,
    0, 60, 5, function(x) return x == 0 and T.Hex("muted", "off") or (x .. "%") end, 120):SetPoint("RIGHT", -12, 0)
  toggle(card("Life Tap reminder", "Mana under " .. TAP_MANA .. "% while health is over " .. TAP_HEALTH .. "%: the mana arc pulses and says Life Tap."), "vitalsTap", function() M:UpdateVitals() end)
  local wr = card("Width", "How wide the arcs are.")
  W.Slider(wr, function() return M.db.vitalsWidth or 640 end, function(x) M.db.vitalsWidth = x; M:PlaceVitals() end,
    300, 1400, 20, function(x) return x .. "px" end, 120):SetPoint("RIGHT", -12, 0)
  local te = card("Position", "Test shows both for 15 seconds so you can drag them. Reset puts them back.")
  W.Button(te, "Test", "primary", function() M:TestVitals() end):SetPoint("RIGHT", -12, 0)
  W.Button(te, "Reset", "secondary", function() M:ResetVitals() end):SetPoint("RIGHT", -100, 0)
end
