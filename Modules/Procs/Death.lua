-- Procs, priest: Shadow Word: Death indicator. It works like a proc: a
-- big icon when the kill is on.
--
-- When your target is low enough for Shadow Word: Death to finish it (so no
-- backlash), Myles's skull shows above your head (default 50% opacity): it
-- fades in as the target nears the line, sits at full strength in range with
-- its eyes flaring, and greys out while SW:D is on cooldown. "Kill range" compares the target's
-- health with the spell's lowest damage (from its tooltip, plus your shadow
-- spell power); or pick a plain health % instead.
--
-- If the game hides the target's health in combat (a secret value), the
-- icon falls back to the health % line, using the game's own health curve
-- to fade it in and out; kill range needs real numbers.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.procs

local SWD = "Shadow Word: Death"
local COEF = 0.429      -- share of shadow spell power SW:D gets
M.SWD_MODES = { "kill", 20, 25, 35 }

local function Bool(v) if IsSecret(v) then return nil end return v end

local function SpellID()
  if C_Spell and C_Spell.GetSpellInfo then
    local i = C_Spell.GetSpellInfo(SWD)
    return i and i.spellID
  end
  return GetSpellInfo and select(7, GetSpellInfo(SWD))
end

-- Lowest hit you can count on, or nil if the tooltip can't be read
function M.DeathDamage()
  local id = SpellID()
  if not id or IsSecret(id) then return nil end
  local desc = (C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id))
    or (GetSpellDescription and GetSpellDescription(id))
  if type(desc) ~= "string" or IsSecret(desc) then return nil end
  local lo = tonumber((desc:gsub(",", "")):match("(%d+) to %d+"))
  if not lo then return nil end
  local sp = GetSpellBonusDamage and GetSpellBonusDamage(6) or 0 -- 6 = shadow
  if IsSecret(sp) or type(sp) ~= "number" then sp = 0 end
  return math.floor(lo + sp * COEF)
end

-- Kill range with your leeway: below 0 waits for a safety margin (resists,
-- absorbs), above 0 lights up sooner and counts on a better roll or a crit
function M.DeathLine(dmg)
  return math.floor(dmg * (1 + (M.db.swdRisk or 0) / 100))
end

-- The % line to use: the picked one, or 20% when kill range can't be worked out
local function Pct(mode) return type(mode) == "number" and mode or 20 end

-- true / false; nil when the game hides the target's health
function M:DeathReady()
  if not UnitExists("target") then return false end
  if Bool(UnitIsDeadOrGhost("target")) then return false end
  local can = UnitCanAttack("player", "target")
  if not IsSecret(can) and not can then return false end
  local hp, max = UnitHealth("target"), UnitHealthMax("target")
  if IsSecret(hp) or IsSecret(max) then return nil end
  if type(hp) ~= "number" or type(max) ~= "number" or max <= 0 or hp <= 0 then return false end
  local mode = self.db.swdMode or "kill"
  if mode == "kill" then
    local dmg = M.DeathDamage()
    -- max of exactly 100 is the game showing a percentage, not real health
    if dmg and max ~= 100 then return hp <= M.DeathLine(dmg) end
  end
  return hp / max * 100 <= Pct(mode)
end

---------------------------------------------------------------------------
-- The skull. Two frames: the outer one takes the game's health curve when
-- health is hidden (an alpha we can't do sums on), the inner one our own
-- opacity and fade, so the two multiply.
---------------------------------------------------------------------------
local SKULL = "Interface\\AddOns\\ROZZAui\\Media\\Procs\\swd_skull"
local EYES = "Interface\\AddOns\\ROZZAui\\Media\\Procs\\swd_eyes"
local FADE = 0.6 -- starts showing this far above the line (0.6 = at 160% of it)

function M:BuildDeath()
  if self.swd then return self.swd end
  local f = CreateFrame("Frame", "ROZZAuiDeath", UIParent)
  f:SetFrameStrata("LOW")
  f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(false)
  local p = self.db.swdPos
  if p and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 200) end
  f.inner = CreateFrame("Frame", nil, f)
  f.inner:SetAllPoints()
  f.tex = f.inner:CreateTexture(nil, "ARTWORK")
  f.tex:SetAllPoints(); f.tex:SetTexture(SKULL)
  f.eyes = f.inner:CreateTexture(nil, "OVERLAY")
  f.eyes:SetAllPoints(); f.eyes:SetTexture(EYES); f.eyes:SetBlendMode("ADD"); f.eyes:SetAlpha(0)
  -- what it's showing for; only seen while testing ("drag me")
  f.label = W.Text(f, "", 12, "goldText", "bold", "CENTER")
  f.label:SetPoint("TOP", f, "BOTTOM", 0, 4); f.label:SetShadowOffset(1, -1); f.label:Hide()
  local ag = f.inner:CreateAnimationGroup()
  local a1 = ag:CreateAnimation("Scale"); a1:SetScale(1.15, 1.15); a1:SetDuration(0.12); a1:SetOrder(1)
  local a2 = ag:CreateAnimation("Scale"); a2:SetScale(1 / 1.15, 1 / 1.15); a2:SetDuration(0.2); a2:SetOrder(2)
  f.pop = ag
  -- eyes flare while the kill is on
  f:SetScript("OnUpdate", function(s)
    if s.ready then
      local t = GetTime()
      s.eyes:SetAlpha(0.25 + 0.55 * (0.5 + 0.5 * math.sin(t * 4.2)))
      s.lit = true
    elseif s.lit then
      -- never ask the eyes for their alpha: once the skull has taken a hidden
      -- one from the health curve, theirs reads back hidden as well
      s.lit = false; s.eyes:SetAlpha(0)
    end
  end)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local a, _, rp, x, y = s:GetPoint()
    M.db.swdPos = { a, rp, x, y }
  end)
  f.testing = false
  f:Hide()
  self.swd = f
  self:SizeDeath()
  return f
end

function M:SizeDeath()
  local f = self.swd
  if not f then return end
  f:SetSize(self.db.swdSize or 160, self.db.swdSize or 160)
end

-- 0-1: how strongly to show for a target this far from the line (ratio = health / line)
function M.DeathFade(ratio)
  if ratio <= 1 then return 1 end
  if ratio >= 1 + FADE then return 0 end
  return 0.6 * (1 + FADE - ratio) / FADE
end

-- Hidden health: fade the icon in below the % line with the game's health curve
local curve
local function CurveAlpha(f, pct)
  if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and UnitHealthPercent and CreateColor) then return false end
  if not curve or curve.pct ~= pct then
    local ok, c = pcall(function()
      local c = C_CurveUtil.CreateColorCurve()
      if c.SetType and Enum.LuaCurveType then c:SetType(Enum.LuaCurveType.Step) end
      c:AddPoint(0, CreateColor(1, 1, 1, 1))
      c:AddPoint(pct / 100 + 0.0001, CreateColor(1, 1, 1, 0))
      return c
    end)
    if not ok then return false end
    curve = { c = c, pct = pct }
  end
  return (pcall(function()
    local col = UnitHealthPercent("target", false, curve.c)
    f:SetAlpha(select(4, col:GetRGBA()))
    f:Show()
  end))
end

function M:UpdateDeath()
  local f = self.swd
  if not f or f.testing then return end
  if not (self.db.swd and M.Known(SWD)) then f:Hide(); return end
  local ready = self:DeathReady()
  local mode = self.db.swdMode or "kill"
  if ready == nil then
    -- health hidden: show by % if the game lets us, otherwise nothing
    local can = UnitExists("target") and not Bool(UnitIsDeadOrGhost("target"))
    f.label:SetText("under " .. Pct(mode) .. "%")
    f.ready = false; f.inner:SetAlpha(self.db.swdAlpha or 0.5)
    if not (can and CurveAlpha(f, Pct(mode))) then f:Hide() end
    self.swdGUID = nil
  elseif ready then
    f:SetAlpha(1); f.inner:SetAlpha(self.db.swdAlpha or 0.5); f.ready = true
    f.label:SetText(mode == "kill" and "Kill" or ("under " .. mode .. "%"))
    local guid = UnitGUID("target")
    if IsSecret(guid) then guid = "?" end
    if self.swdGUID ~= guid then
      self.swdGUID = guid
      f.pop:Play()
      if self.db.swdSound then PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "SFX") end
    end
    f:Show()
  else
    self.swdGUID = nil
    f.ready = false
    -- getting close: fade in ahead of the line
    local near = self:DeathNear()
    if near and near > 0 then
      f:SetAlpha(1); f.inner:SetAlpha((self.db.swdAlpha or 0.5) * near); f:Show()
    else
      f:Hide()
    end
  end
  -- grey while SW:D is on cooldown (not the global cooldown; fine if the game hides it)
  local cooling = false
  if f:IsShown() and C_Spell and C_Spell.GetSpellCooldown then
    pcall(function()
      local cd = C_Spell.GetSpellCooldown(SWD)
      if not cd then return end
      -- isActive / isOnGCD are never hidden on Forever, so this works in combat
      if cd.isActive ~= nil and not IsSecret(cd.isActive) then
        local gcd = not IsSecret(cd.isOnGCD) and cd.isOnGCD
        cooling = cd.isActive and not gcd or false
      elseif not IsSecret(cd.duration) and not IsSecret(cd.startTime) and cd.duration > 1.6 then
        cooling = cd.startTime + cd.duration > GetTime()
      end
    end)
  end
  f.tex:SetDesaturated(cooling)
  if cooling then f.ready = false end
end

-- How close the target is to the line, 0-1 (nil if it can't be told)
function M:DeathNear()
  if not UnitExists("target") or Bool(UnitIsDeadOrGhost("target")) then return nil end
  local can = UnitCanAttack("player", "target")
  if IsSecret(can) or not can then return nil end
  local hp, max = UnitHealth("target"), UnitHealthMax("target")
  if IsSecret(hp) or IsSecret(max) or type(hp) ~= "number" or type(max) ~= "number" or max <= 0 or hp <= 0 then return nil end
  local mode = self.db.swdMode or "kill"
  local ratio
  if mode == "kill" and max ~= 100 then
    local dmg = M.DeathDamage()
    if dmg then ratio = hp / M.DeathLine(dmg) end
  end
  ratio = ratio or (hp / max * 100) / Pct(mode)
  return M.DeathFade(ratio)
end

function M:TestDeath()
  local f = self:BuildDeath()
  f.testing = true
  f:SetAlpha(1); f.inner:SetAlpha(self.db.swdAlpha or 0.5); f.ready = true
  f.label:SetText("Drag me"); f.label:Show(); f:Show(); f.pop:Play()
  f:EnableMouse(true)
  R:Print("Shadow Word: Death test: drag the skull where you want it. It goes back to normal in 15 seconds.")
  C_Timer.After(15, function()
    f.testing = false; f:EnableMouse(false); f.label:Hide()
    M:UpdateDeath()
  end)
end

function M:EnableDeath()
  if select(2, UnitClass("player")) ~= "PRIEST" then return end
  self:BuildDeath()
  local function upd() M:UpdateDeath() end
  R:On("PLAYER_TARGET_CHANGED", upd)
  R:On("UNIT_HEALTH", function(unit) if unit == "target" then upd() end end)
  R:On("UNIT_MAXHEALTH", function(unit) if unit == "target" then upd() end end)
  R:On("SPELL_UPDATE_COOLDOWN", upd)
  R:On("SPELL_UPDATE_USABLE", upd)
  R:On("SPELLS_CHANGED", upd)
  R:On("PLAYER_REGEN_ENABLED", upd)
  R:On("PLAYER_REGEN_DISABLED", upd)
  upd()
end

---------------------------------------------------------------------------
-- Settings (Procs page, priest section)
---------------------------------------------------------------------------
function M:BuildDeathOptions(card, caps, toggle)
  if select(2, UnitClass("player")) ~= "PRIEST" then return end
  caps("Shadow Word: Death")
  toggle(card("Kill indicator", "Lights up when your target is low enough for SW:D to finish it."), "swd", function() M:UpdateDeath() end)
  local r = card("Show it", "Kill range uses the spell's lowest hit plus your spell power.")
  local function label()
    local m = M.db.swdMode or "kill"
    if m == "kill" then
      local d = M.DeathDamage()
      return d and ("Kill range (" .. M.DeathLine(d) .. ")") or "Kill range"
    end
    return "Under " .. m .. "% health"
  end
  local b
  b = W.Button(r, "", "secondary", function()
    local idx = 1
    for i, m in ipairs(M.SWD_MODES) do if m == (M.db.swdMode or "kill") then idx = i end end
    M.db.swdMode = M.SWD_MODES[idx % #M.SWD_MODES + 1]
    b:SetLabel(label()); M:UpdateDeath()
  end, 170)
  b:SetLabel(label()); b:SetHeight(24); b:SetPoint("RIGHT", -12, 0)
  local lr = card("Leeway", "Left: safer. Right: sooner, but may not kill.")
  local sl = W.Slider(lr, function() return M.db.swdRisk or 0 end, function(v)
    M.db.swdRisk = v; b:SetLabel(label()); M:UpdateDeath()
  end, -20, 50, 5, function(v)
    if v == 0 then return T.Hex("text", "exact") end
    return T.Hex(v < 0 and "gain" or "warn", (v > 0 and "+" or "") .. v .. "%")
  end, 120)
  sl:SetPoint("RIGHT", -12, 0)
  toggle(card("Sound", "A warning sound when a target comes into range."), "swdSound")
  local zr = card("Skull size", "How big the skull is.")
  W.Slider(zr, function() return M.db.swdSize or 160 end, function(v) M.db.swdSize = v; M:SizeDeath() end,
    80, 300, 10, function(v) return v .. "px" end, 120):SetPoint("RIGHT", -12, 0)
  local or_ = card("Skull opacity", "How solid it is when the kill is on. Lower is less in the way.")
  W.Slider(or_, function() return math.floor((M.db.swdAlpha or 0.5) * 100 + 0.5) end, function(v)
    M.db.swdAlpha = v / 100; if M.swd and M.swd.testing then M.swd.inner:SetAlpha(v / 100) end; M:UpdateDeath()
  end, 20, 100, 5, function(v) return v .. "%" end, 120):SetPoint("RIGHT", -12, 0)
  local tr = card("Position", "Shows the skull for 15 seconds so you can drag it.")
  W.Button(tr, "Test", "primary", function() M:TestDeath() end):SetPoint("RIGHT", -12, 0)
end

-- Priest section of the Procs page. Holy Fire's proc that makes the next
-- Holy Nova free isn't listed yet: its buff name on Forever is still unknown
-- (/rozza proccheck with it up will show it).
M:Class("PRIEST", {
  name = "Priest",
  -- not checked in game yet; the Holy Fire -> free Holy Nova proc still needs its buff name (proccheck)
  procs = {
    { key = "surge", label = "Surge of Light",
      desc = "A healing crit: your next Smite or Flash Heal is instant and free.",
      auras = { "Surge of Light" }, art = "holy", side = "left",
      free = { "Smite", "Flash Heal" } },
    { key = "clearcasting", label = "Clearcasting",
      desc = "Holy Concentration: your next heal costs less mana.",
      auras = { "Clearcasting", "Holy Concentration" }, art = "clearcast", side = "right" },
  },
  minis = {
    { key = "spirittap", label = "Spirit Tap", spot = "left", startOff = true,
      desc = "You got a kill: more Spirit and mana regen for a while.",
      auras = { "Spirit Tap" } },
  },
  Options = function(m, card, caps, toggle) m:BuildDeathOptions(card, caps, toggle) end,
  Enable = function(m) m:EnableDeath() end,
})
