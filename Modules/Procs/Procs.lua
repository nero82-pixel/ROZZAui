-- Procs: big alerts when something procs, with a section per class.
--
-- Two ways a proc is seen:
--  * a buff on you (Clearcasting, Hot Streak, Missile Barrage...), read from
--    your auras; some procs only ever show this way;
--  * the game's own spell glow (SPELL_ACTIVATION_OVERLAY_GLOW_SHOW), which
--    works in combat even when buffs can't be read.
-- A proc shows while either says it's up. Glows that belong to no listed proc
-- still show (the "Other spell glows" setting).
--
-- Each class file (Mage.lua, Priest.lua...) calls M:Class(file, def):
--   def.name     shown as the section header
--   def.procs    { key, label, desc, auras = {names}, ids = {spellIDs}, glow = {spell names},
--                  art = texture name in Media/Procs (shows as flank brackets),
--                  side = "left"|"right" (its home side), charges = max charges }
--   def.counters { key, label, auras = {names}, ids = {spellIDs}, max, color = {r,g,b} }
--                  stack counters shown as pips over your head (Arcane Blast)
--   def.Options  optional: function(M, card, caps, toggle) for extra settings
--   def.Enable   optional: function(M) at login
-- The page only shows the class you're playing.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret

local M = R:NewModule("procs", {
  name = "Procs",
  icon = "combat",
  order = 35,
  desc = "Big alerts when your spells proc, set up per class. Priests: the Shadow Word: Death kill icon.",
  replaces = "MageProcs, Shadow Word: Death indicator",
  defaults = {
    on = true, sound = true, glows = true, pos = {}, off = {},
    brackets = true, bracketSize = 320, bracketGap = 220, bracketNames = true, bracketPos = {}, counters = true,
    swd = true, swdMode = "kill", swdRisk = 0, swdSound = true, swdPos = {},
  },
})

M.classes = {}
function M:Class(file, def) def.file = file; self.classes[file] = def; return def end
function M:MyClass() return self.classes[select(2, UnitClass("player"))] end

M.Known = function(name) return R.modules.buffs.Known(name) end
local function GetSpellInfo(s) return R.modules.buffs.SpellInfo(s) end

---------------------------------------------------------------------------
-- Settings that used to live in Combat cues (and before that, Buffs)
---------------------------------------------------------------------------
local MOVE = { procs = "on", procSound = "sound", procPos = "pos",
  swd = "swd", swdMode = "swdMode", swdRisk = "swdRisk", swdSound = "swdSound", swdPos = "swdPos" }
function M:Migrate()
  -- 1.2.1: brackets moved out wide and up (Myles's screenshot); first layout was too close and low
  if (self.db.bracketLayout or 1) < 2 then
    self.db.bracketSize, self.db.bracketGap, self.db.bracketPos = 320, 220, {}
    self.db.bracketLayout = 2
  end
  if self.db.migrated then return end
  for _, from in ipairs({ "buffs", "combat" }) do
    local old = R.db.modules[from]
    if type(old) == "table" then
      for k, to in pairs(MOVE) do
        if old[k] ~= nil then self.db[to] = old[k]; old[k] = nil end
      end
    end
  end
  self.db.migrated = true
end

local function ProcOn(p) return M.db.off[p.key] ~= true end
local function Num(v) return type(v) == "number" and not IsSecret(v) and v or nil end

---------------------------------------------------------------------------
-- The alert row
---------------------------------------------------------------------------
function M:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "ROZZAuiProcs", UIParent)
  f:SetSize(220, 64)
  f:SetMovable(true); f:SetClampedToScreen(true)
  f:EnableMouse(false)
  local p = self.db.pos
  if p and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end
  f.icons = {}
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local a, _, rp, x, y = s:GetPoint()
    M.db.pos = { a, rp, x, y }
  end)
  self.frame = f
  self.active = {}   -- key -> { t, icon, name, aura, glow, exp, dur }
end

function M:Icon(i)
  local f = self.frame
  if f.icons[i] then return f.icons[i] end
  local c = CreateFrame("Frame", nil, f, "BackdropTemplate")
  c:SetSize(56, 56)
  W.Skin(c, "raised", "gold")
  c.tex = c:CreateTexture(nil, "ARTWORK")
  c.tex:SetPoint("TOPLEFT", 3, -3); c.tex:SetPoint("BOTTOMRIGHT", -3, 3)
  c.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.cd = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
  c.cd:SetAllPoints(c.tex)
  if c.cd.SetReverse then c.cd:SetReverse(true) end
  c.name = W.Text(c, "", 11, "text", "bold", "CENTER")
  c.name:SetPoint("TOP", c, "BOTTOM", 0, -3)
  local ag = c:CreateAnimationGroup()
  local a1 = ag:CreateAnimation("Scale"); a1:SetScale(1.18, 1.18); a1:SetDuration(0.12); a1:SetOrder(1)
  local a2 = ag:CreateAnimation("Scale"); a2:SetScale(1 / 1.18, 1 / 1.18); a2:SetDuration(0.18); a2:SetOrder(2)
  c.pop = ag
  f.icons[i] = c
  return c
end

function M:Layout()
  local f = self.frame
  if not f then return end
  local list = {}
  for key, a in pairs(self.active) do list[#list + 1] = { key = key, a = a } end
  table.sort(list, function(x, y) return x.a.t < y.a.t end)
  -- procs with art go to the brackets if a side is free; the rest are icons
  list = self:PlaceOnBrackets(list)
  local n = #list
  for i, e in ipairs(list) do
    local c = self:Icon(i)
    c.tex:SetTexture(e.a.icon)
    c.name:SetText(e.a.name or "")
    c:ClearAllPoints()
    c:SetPoint("CENTER", f, "CENTER", (i - (n + 1) / 2) * 66, 6)
    if not c:IsShown() or c.key ~= e.key then c.pop:Play() end
    c.key = e.key
    if e.a.exp and e.a.dur and e.a.dur > 0 then c.cd:SetCooldown(e.a.exp - e.a.dur, e.a.dur); c.cd:Show()
    else c.cd:Hide() end
    c:Show()
  end
  for i = n + 1, #f.icons do f.icons[i]:Hide(); f.icons[i].key = nil end
end

---------------------------------------------------------------------------
-- Flank brackets: a crescent of art either side of you, for procs that have
-- art. Each proc has a home side; if that's taken it uses the other, and if
-- both are taken it falls back to an icon. Timed procs burn down from the
-- top; procs with charges lose a share per charge used.
-- Textures are 256x512, crescent bowing left with its tips ~89% across; the
-- right side is the same texture flipped.
---------------------------------------------------------------------------
local ART = "Interface\\AddOns\\ROZZAui\\Media\\Procs\\"
local TIPS = 0.89
-- flicker: seconds per half-pulse, and how low it dips
local FLICKER = { arcane = { 0.11, 0.72 }, clearcast = { 0.13, 0.75 }, brainfreeze = { 0.13, 0.75 },
  fire = { 0.18, 0.8 }, frost = { 1.4, 0.86 } }

function M:BuildBrackets()
  if self.holder then return end
  local h = CreateFrame("Frame", "ROZZAuiProcBrackets", UIParent)
  h:SetSize(40, 40)
  h:SetMovable(true); h:EnableMouse(false)
  local p = self.db.bracketPos
  if p and p[1] then h:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else h:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
  h:SetScript("OnDragStart", function(s) s:StartMoving() end)
  h:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local a, _, rp, x, y = s:GetPoint()
    M.db.bracketPos = { a, rp, x, y }
  end)
  h.sides = {}
  for _, side in ipairs({ "left", "right" }) do
    local b = CreateFrame("Frame", nil, h)
    b.side = side
    b.ghost = b:CreateTexture(nil, "BACKGROUND")
    b.ghost:SetAllPoints(); b.ghost:SetAlpha(0.14)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("BOTTOMLEFT"); b.tex:SetPoint("BOTTOMRIGHT")
    b.name = W.Text(h, "", 13, "goldText", "bold", "CENTER")
    b.time = W.Text(h, "", 11, "muted", nil, "CENTER")
    b.name:SetShadowOffset(1, -1); b.time:SetShadowOffset(1, -1)
    b.flicker = b.tex:CreateAnimationGroup()
    b.flicker:SetLooping("BOUNCE")
    b.flickerA = b.flicker:CreateAnimation("Alpha")
    b.fade = b:CreateAnimationGroup()
    local fa = b.fade:CreateAnimation("Alpha"); fa:SetFromAlpha(0); fa:SetToAlpha(1); fa:SetDuration(0.2)
    b:Hide()
    h.sides[side] = b
  end
  h.elapsed = 0
  h:SetScript("OnUpdate", function(s, el)
    s.elapsed = s.elapsed + el
    if s.elapsed < 0.05 then return end
    s.elapsed = 0
    M:TickBrackets()
  end)
  self.holder = h
  self:PlaceBrackets()
end

function M:PlaceBrackets()
  local h = self.holder
  if not h then return end
  local hgt = self.db.bracketSize or 300
  local w = hgt / 2
  local gap = self.db.bracketGap or 70 -- centre of the screen to the bracket's tips
  h:SetSize(math.max(40, gap * 2), hgt) -- the grab area between them when testing
  for side, b in pairs(h.sides) do
    local dir = side == "left" and -1 or 1
    b:SetSize(w, hgt)
    b:ClearAllPoints()
    b:SetPoint("CENTER", h, "CENTER", dir * (gap + (TIPS - 0.5) * w), 0)
    b.name:ClearAllPoints()
    b.name:SetPoint("TOP", b, "BOTTOM", -dir * (TIPS - 0.5) * w * 0.6, -2)
    b.time:ClearAllPoints()
    b.time:SetPoint("TOP", b.name, "BOTTOM", 0, -1)
  end
end

-- Takes the sorted active list, puts what fits on the brackets, returns the rest.
function M:PlaceOnBrackets(list)
  local h = self.holder
  if not h then return list end
  local taken, rest = {}, {}
  if self.db.brackets then
    -- newest first, so a fresh proc gets its home side
    for i = #list, 1, -1 do
      local e = list[i]
      local art = e.a.art
      if art then
        local home = e.a.side == "right" and "right" or "left"
        local other = home == "left" and "right" or "left"
        local side = (not taken[home] and home) or (not taken[other] and other) or nil
        if side then taken[side] = e; e.onBracket = true end
      end
    end
  end
  for _, e in ipairs(list) do if not e.onBracket then rest[#rest + 1] = e end end
  for side, b in pairs(h.sides) do
    local e = taken[side]
    if e then
      local a = e.a
      if b.key ~= e.key or not b:IsShown() then
        local file = ART .. a.art
        b.tex:SetTexture(file); b.ghost:SetTexture(file)
        local l, r = 0, 1
        if side == "right" then l, r = 1, 0 end
        b.ghost:SetTexCoord(l, r, 0, 1)
        local fl = FLICKER[a.art] or { 0.2, 0.85 }
        b.flicker:Stop()
        b.flickerA:SetFromAlpha(1); b.flickerA:SetToAlpha(fl[2]); b.flickerA:SetDuration(fl[1])
        b:Show(); b.fade:Play(); b.flicker:Play()
      end
      b.key, b.a = e.key, a
      b.name:SetText(self.db.bracketNames and (a.name or "") or "")
      b.name:SetShown(self.db.bracketNames); b.time:SetShown(self.db.bracketNames)
    elseif b:IsShown() then
      b.flicker:Stop(); b:Hide(); b.key, b.a = nil, nil
      b.name:Hide(); b.time:Hide()
    end
  end
  self:TickBrackets()
  return rest
end

-- How much of the bracket is left: charges, else time, else full.
function M.BracketFill(a, now)
  if a.max and a.max > 1 and a.stacks and a.stacks > 0 then
    return math.min(1, a.stacks / a.max), a.stacks .. " of " .. a.max
  end
  if a.exp and a.dur and a.dur > 0 then
    local left = math.max(0, a.exp - now)
    return math.min(1, left / a.dur), (left >= 1 and math.floor(left + 0.5) .. "s" or "")
  end
  return 1, ""
end

function M:TickBrackets()
  local h = self.holder
  if not h then return end
  local now = GetTime()
  for side, b in pairs(h.sides) do
    if b.a and b:IsShown() then
      local f, label = M.BracketFill(b.a, now)
      local hgt = b:GetHeight()
      if f <= 0.01 then
        b.tex:Hide()
      else
        b.tex:Show()
        b.tex:SetHeight(math.max(1, hgt * f))
        local l, r = 0, 1
        if side == "right" then l, r = 1, 0 end
        b.tex:SetTexCoord(l, r, 1 - f, 1)
      end
      b.time:SetText(label)
    end
  end
end

---------------------------------------------------------------------------
-- Stack counters: pips over your head for a stacking buff or debuff on you
-- (Arcane Blast). Lit pips = stacks; all lit pulses.
---------------------------------------------------------------------------
local PIP = 22
function M:BuildCounter()
  local h = self.holder
  if not h or self.counter then return end
  local c = CreateFrame("Frame", nil, h)
  c:SetSize(PIP * 5, PIP)
  c.pips = {}
  c.pulse = c:CreateAnimationGroup(); c.pulse:SetLooping("BOUNCE")
  local pa = c.pulse:CreateAnimation("Alpha"); pa:SetFromAlpha(1); pa:SetToAlpha(0.55); pa:SetDuration(0.35)
  c.fade = c:CreateAnimationGroup()
  local fa = c.fade:CreateAnimation("Alpha"); fa:SetFromAlpha(0); fa:SetToAlpha(1); fa:SetDuration(0.15)
  c:Hide()
  self.counter = c
  self:PlaceCounter()
end

function M:PlaceCounter()
  local h = self.holder
  local c = self.counter
  if not c then return end
  c:ClearAllPoints()
  c:SetPoint("CENTER", h, "CENTER", 0, (self.db.bracketSize or 320) / 2 - 20)
end

function M:Pip(i)
  local c = self.counter
  if c.pips[i] then return c.pips[i] end
  local p = CreateFrame("Frame", nil, c)
  p:SetSize(PIP, PIP)
  p.empty = p:CreateTexture(nil, "ARTWORK"); p.empty:SetAllPoints(); p.empty:SetTexture(ART .. "pip_empty")
  p.lit = p:CreateTexture(nil, "OVERLAY"); p.lit:SetAllPoints(); p.lit:SetTexture(ART .. "pip")
  p.glow = p:CreateTexture(nil, "OVERLAY"); p.glow:SetPoint("CENTER"); p.glow:SetSize(PIP * 1.8, PIP * 1.8)
  p.glow:SetTexture(ART .. "pip"); p.glow:SetBlendMode("ADD"); p.glow:SetAlpha(0.45)
  c.pips[i] = p
  return p
end

-- The stacking aura for a counter, or nil. Debuffs (Arcane Blast) and buffs both.
local function FindCounter(k)
  local U = C_UnitAuras
  if not U then return nil end
  for _, id in ipairs(k.ids or {}) do
    if U.GetPlayerAuraBySpellID then
      local ok, a = pcall(U.GetPlayerAuraBySpellID, id)
      if ok and a then return a end
    end
  end
  for _, n in ipairs(k.auras or {}) do
    for _, filter in ipairs({ "HARMFUL", "HELPFUL" }) do
      if U.GetAuraDataBySpellName then
        local ok, a = pcall(U.GetAuraDataBySpellName, "player", n, filter)
        if ok and a then return a end
      end
    end
  end
end

function M:ScanCounters()
  local h = self.holder
  local c = self.counter
  if not c then return end
  local cls = self:MyClass()
  local show, k, stacks
  if self.db.on and self.db.counters and cls then
    for _, kk in ipairs(cls.counters or {}) do
      if self.db.off[kk.key] ~= true then
        local a = FindCounter(kk)
        local n = a and Num(a.applications)
        if n and n > 0 then show, k, stacks = true, kk, n; break end
      end
    end
  end
  if self.counterTest then show, k, stacks = true, self.counterTest.k, self.counterTest.n end
  if not show then
    if c:IsShown() then c.pulse:Stop(); c:Hide() end
    c.last = nil
    return
  end
  local max = k.max or 4
  local col = k.color or { 0.37, 0.9, 1 }
  c:SetSize(PIP * max + 6 * (max - 1), PIP)
  for i = 1, max do
    local p = self:Pip(i)
    p:ClearAllPoints()
    p:SetPoint("LEFT", c, "LEFT", (i - 1) * (PIP + 6), 0)
    local on = i <= stacks
    p.lit:SetShown(on); p.glow:SetShown(on)
    p.lit:SetVertexColor(col[1], col[2], col[3]); p.glow:SetVertexColor(col[1], col[2], col[3])
    p.empty:SetVertexColor(col[1], col[2], col[3])
    p:Show()
  end
  for i = max + 1, #c.pips do c.pips[i]:Hide() end
  if not c:IsShown() then c:Show(); c.fade:Play() end
  if stacks >= max then if not c.pulse:IsPlaying() then c.pulse:Play() end else c.pulse:Stop() end
  c.last = stacks
end

-- source is "aura" or "glow"; up true/false
function M:Set(key, source, up, info)
  local a = self.active[key]
  if up then
    if not a then
      a = { t = GetTime() }
      self.active[key] = a
      if self.db.sound then PlaySound(SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3 or 12889, "SFX") end
    end
    a[source] = true
    if info then
      a.name = info.name or a.name
      a.icon = info.icon or a.icon
      a.art, a.side, a.max = info.art or a.art, info.side or a.side, info.max or a.max
      if source == "aura" then a.exp, a.dur, a.stacks = info.exp, info.dur, info.stacks end
    end
  elseif a then
    a[source] = nil
    if not (a.aura or a.glow or a.test) then self.active[key] = nil end
  end
end

---------------------------------------------------------------------------
-- Seeing procs
---------------------------------------------------------------------------

-- The buff for this proc on you, or nil. A buff whose details are hidden
-- (secret) still counts as there.
local function FindAura(p)
  local U = C_UnitAuras
  if not U then return nil end
  for _, id in ipairs(p.ids or {}) do
    if U.GetPlayerAuraBySpellID then
      local ok, a = pcall(U.GetPlayerAuraBySpellID, id)
      if ok and a then return a end
    end
  end
  for _, n in ipairs(p.auras or {}) do
    if U.GetAuraDataBySpellName then
      local ok, a = pcall(U.GetAuraDataBySpellName, "player", n, "HELPFUL")
      if ok and a then return a end
    end
  end
  return nil
end
M.FindAura = FindAura

local function ProcIcon(p, a)
  local icon = a and Num(a.icon)
  if not icon and a and type(a.icon) == "string" and not IsSecret(a.icon) then icon = a.icon end
  if icon then return icon end
  for _, id in ipairs(p.ids or {}) do local _, i = GetSpellInfo(id); if i and not IsSecret(i) then return i end end
  for _, s in ipairs(p.glow or {}) do local _, i = GetSpellInfo(s); if i and not IsSecret(i) then return i end end
  return 134400
end

function M:ScanAuras()
  local cls = self:MyClass()
  if not (cls and self.db.on) then return end
  for _, p in ipairs(cls.procs or {}) do
    local a = ProcOn(p) and FindAura(p)
    if a then
      self:Set("p:" .. p.key, "aura", true, { name = p.label, icon = ProcIcon(p, a),
        exp = Num(a.expirationTime), dur = Num(a.duration), stacks = Num(a.applications),
        art = p.art, side = p.side, max = p.charges })
    else
      self:Set("p:" .. p.key, "aura", false)
    end
  end
  self:Layout()
end

-- Which listed proc does a glowing spell belong to?
function M:ProcForGlow(id)
  local cls = self:MyClass()
  if not cls then return nil end
  local name = GetSpellInfo(id)
  if not name or IsSecret(name) then return nil end
  for _, p in ipairs(cls.procs or {}) do
    for _, g in ipairs(p.glow or {}) do if g == name then return p end end
  end
end

function M:OnGlow(show, id)
  if not self.db.on or not id or IsSecret(id) then return end
  local p = self:ProcForGlow(id)
  if p then
    if not ProcOn(p) then return end
    self:Set("p:" .. p.key, "glow", show, { name = p.label, icon = ProcIcon(p), art = p.art, side = p.side, max = p.charges })
  else
    if show and not self.db.glows then return end
    local name, icon = GetSpellInfo(id)
    self:Set("g:" .. id, "glow", show, { name = (not IsSecret(name)) and name or "", icon = icon })
  end
  self:Layout()
end

function M:Test()
  local cls = self:MyClass()
  local now = GetTime()
  local keys = {}
  -- one bracket proc per side (burning down over the test), plus an icon
  local used = {}
  for _, p in ipairs(cls and cls.procs or {}) do
    if self.db.brackets and p.art and not used[p.side or "left"] then
      used[p.side or "left"] = true
      local key = "test:" .. p.key
      self.active[key] = { t = now, test = true, name = p.label, icon = ProcIcon(p), art = p.art, side = p.side,
        exp = now + 15, dur = 15 }
      keys[#keys + 1] = key
    end
  end
  local p = cls and cls.procs and cls.procs[1]
  self.active.test = { t = now, test = true, name = (#keys > 0) and "Other glows" or (p and p.label or "Proc"), icon = p and ProcIcon(p) or 135808 }
  keys[#keys + 1] = "test"
  self:Layout()
  local ck = cls and cls.counters and cls.counters[1]
  if ck and self.db.counters then self.counterTest = { k = ck, n = (ck.max or 4) - 1 }; self:ScanCounters() end
  self.frame:EnableMouse(true); self.frame:RegisterForDrag("LeftButton")
  if self.holder then self.holder:EnableMouse(true); self.holder:RegisterForDrag("LeftButton") end
  R:Print("proc alert test: drag the icon, or drag between the brackets, to move them. Gone in 15 seconds.")
  C_Timer.After(15, function()
    for _, k in ipairs(keys) do M.active[k] = nil end
    M:Layout()
    M.counterTest = nil; M:ScanCounters()
    M.frame:EnableMouse(false)
    if M.holder then M.holder:EnableMouse(false) end
  end)
end

---------------------------------------------------------------------------
-- /rozza proccheck: what the addon can see right now
---------------------------------------------------------------------------
function M:Why()
  local out = {}
  local function say(s) out[#out + 1] = s end
  local cls = self:MyClass()
  say("procs: " .. (self.db.on and "on" or "OFF") .. ", class: " .. (cls and cls.name or (select(2, UnitClass("player")) .. " (none listed yet)")))
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then say("buffs are hidden by the game right now (glows still work)") end
  for _, p in ipairs(cls and cls.procs or {}) do
    local a = self.active["p:" .. p.key]
    say("  " .. p.label .. ": " .. (not ProcOn(p) and "off" or FindAura(p) and "buff found" or "no buff")
      .. (a and a.glow and ", spell glowing" or ""))
  end
  for _, k in ipairs(cls and cls.counters or {}) do
    local a = FindCounter(k)
    local n = a and a.applications
    say("  " .. k.label .. " stacks: " .. (not ProcOn(k) and "off" or not a and "none" or IsSecret(n) and "hidden by the game" or tostring(n)))
  end
  -- your buffs, so a missing proc's real name can be found
  local list = {}
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 40 do
      local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
      if not ok or not a then break end
      local n, id = a.name, a.spellId
      list[#list + 1] = ((n and not IsSecret(n)) and n or "?") .. ((id and not IsSecret(id)) and (" (" .. id .. ")") or "")
    end
  end
  say("your buffs: " .. (#list > 0 and table.concat(list, ", ") or "none readable"))
  for _, s in ipairs(out) do R:Print(s) end
  return out
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(outer)
  local scroll, page = W.Scroll(outer)
  scroll:SetAllPoints()
  page:SetWidth((outer:GetWidth() and outer:GetWidth() > 0) and outer:GetWidth() or (860 - 168 - 2))
  local PAD, y = 22, -20
  local cls = self:MyClass()
  W.Text(page, "Procs", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "When one of your spells procs, glowing brackets light up either side of you (or a big icon) until you use it or it runs out.", 12, "muted")
  sub:SetPoint("TOPLEFT", PAD, y - 24); sub:SetPoint("RIGHT", page, "RIGHT", -PAD, 0); sub:SetWordWrap(true)
  y = y - 66

  local function card(label, desc)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    local d = W.Text(row, desc, 11, "muted"); d:SetPoint("TOPLEFT", 12, -28); d:SetPoint("RIGHT", -170, 0)
    y = y - 60
    return row
  end
  local function toggle(row, key, after)
    W.Toggle(row, function() return M.db[key] end, function(v) M.db[key] = v; if after then after() end end):SetPoint("RIGHT", -12, 0)
  end
  local function caps(label) y = y - 6; W.Caps(page, label):SetPoint("TOPLEFT", PAD, y); y = y - 20 end
  local function refresh() M:ScanAuras() end

  caps("Alerts")
  toggle(card("Proc alerts", "Brackets or big icons for your procs."), "on", function() if not M.db.on then M.active = {}; M:Layout() else refresh() end end)
  toggle(card("Sound", "A short chime when a proc starts."), "sound")
  toggle(card("Other spell glows", "Also show any spell the game lights up that isn't listed below."), "glows")
  local tr = card("Position", "Shows a test alert for 15 seconds so you can drag it.")
  W.Button(tr, "Test alert", "primary", function() M:Test() end):SetPoint("RIGHT", -12, 0)

  caps("Flank brackets")
  toggle(card("Flank brackets", "Procs with art show as glowing brackets either side of you instead of icons."), "brackets", function() M:Layout() end)
  toggle(card("Names under them", "The proc's name and time left under each bracket."), "bracketNames", function() M:Layout() end)
  local sr = card("Size", "How tall the brackets are.")
  W.Slider(sr, function() return M.db.bracketSize or 300 end, function(v) M.db.bracketSize = v; M:PlaceBrackets(); M:PlaceCounter(); M:TickBrackets() end,
    180, 500, 10, function(v) return v .. " px" end, 140):SetPoint("RIGHT", -12, 0)
  local gr = card("Distance", "How far from the middle of the screen they sit.")
  W.Slider(gr, function() return M.db.bracketGap or 70 end, function(v) M.db.bracketGap = v; M:PlaceBrackets() end,
    20, 400, 5, function(v) return v .. " px" end, 140):SetPoint("RIGHT", -12, 0)
  toggle(card("Stack counters", "Pips over your head for stacking spells (mage: Arcane Blast)."), "counters", function() M:ScanCounters() end)

  if cls then
    if cls.procs and #cls.procs > 0 then
      caps(cls.name .. " procs")
      for _, p in ipairs(cls.procs) do
        local row = card(p.label, p.desc or "")
        W.Toggle(row, function() return ProcOn(p) end, function(v) M.db.off[p.key] = (not v) or nil; refresh() end):SetPoint("RIGHT", -12, 0)
      end
      for _, k in ipairs(cls.counters or {}) do
        local row = card(k.label .. " stacks", k.desc or "")
        W.Toggle(row, function() return ProcOn(k) end, function(v) M.db.off[k.key] = (not v) or nil; M:ScanCounters() end):SetPoint("RIGHT", -12, 0)
      end
    end
    if cls.Options then cls.Options(M, card, caps, toggle) end
  else
    caps("Your class")
    card("Nothing listed yet", "Spell glows still show. Type /rozza proccheck with a proc up to see its buff name.")
  end

  scroll:SetContentHeight(-y + 40)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self:Migrate()
  self:Build()
  self:BuildBrackets()
  self:BuildCounter()
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(id) M:OnGlow(true, id) end)
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", function(id) M:OnGlow(false, id) end)
  R:On("UNIT_AURA", function(unit) if unit == "player" then M:ScanAuras(); M:ScanCounters() end end)
  R:On("PLAYER_ENTERING_WORLD", function() M:ScanAuras(); M:ScanCounters() end)
  local cls = self:MyClass()
  if cls and cls.Enable then cls.Enable(self) end
  self:ScanAuras()

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if isLoaded and isLoaded("MageProcs") then
    R:Print("MageProcs is still enabled. ROZZAui Procs covers it; disable it if you see doubles.")
  end
end
