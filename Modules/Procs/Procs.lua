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
--   def.procs    { key, label, desc, auras = {names}, ids = {spellIDs}, glow = {spell names} }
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
      if source == "aura" then a.exp, a.dur = info.exp, info.dur end
    end
  elseif a then
    a[source] = nil
    if not (a.aura or a.glow or a.test) then self.active[key] = nil end
  end
end

---------------------------------------------------------------------------
-- Seeing procs
---------------------------------------------------------------------------
local function Num(v) return type(v) == "number" and not IsSecret(v) and v or nil end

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
        exp = Num(a.expirationTime), dur = Num(a.duration) })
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
    self:Set("p:" .. p.key, "glow", show, { name = p.label, icon = ProcIcon(p) })
  else
    if show and not self.db.glows then return end
    local name, icon = GetSpellInfo(id)
    self:Set("g:" .. id, "glow", show, { name = (not IsSecret(name)) and name or "", icon = icon })
  end
  self:Layout()
end

function M:Test()
  local cls = self:MyClass()
  local p = cls and cls.procs and cls.procs[1]
  local key = "test"
  self.active[key] = { t = GetTime(), test = true, name = p and p.label or "Proc", icon = p and ProcIcon(p) or 135808 }
  self:Layout()
  self.frame:EnableMouse(true); self.frame:RegisterForDrag("LeftButton")
  R:Print("proc alert test: drag it where you want it. It goes away in 15 seconds.")
  C_Timer.After(15, function()
    M.active[key] = nil; M:Layout()
    M.frame:EnableMouse(false)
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
  local sub = W.Text(page, "A big icon pops up when one of your spells procs, until you use it or it runs out.", 12, "muted")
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
  toggle(card("Proc alerts", "Big icons for your procs."), "on", function() if not M.db.on then M.active = {}; M:Layout() else refresh() end end)
  toggle(card("Sound", "A short chime when a proc starts."), "sound")
  toggle(card("Other spell glows", "Also show any spell the game lights up that isn't listed below."), "glows")
  local tr = card("Position", "Shows a test alert for 15 seconds so you can drag it.")
  W.Button(tr, "Test alert", "primary", function() M:Test() end):SetPoint("RIGHT", -12, 0)

  if cls then
    if cls.procs and #cls.procs > 0 then
      caps(cls.name .. " procs")
      for _, p in ipairs(cls.procs) do
        local row = card(p.label, p.desc or "")
        W.Toggle(row, function() return ProcOn(p) end, function(v) M.db.off[p.key] = (not v) or nil; refresh() end):SetPoint("RIGHT", -12, 0)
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
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(id) M:OnGlow(true, id) end)
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", function(id) M:OnGlow(false, id) end)
  R:On("UNIT_AURA", function(unit) if unit == "player" then M:ScanAuras() end end)
  R:On("PLAYER_ENTERING_WORLD", function() M:ScanAuras() end)
  local cls = self:MyClass()
  if cls and cls.Enable then cls.Enable(self) end
  self:ScanAuras()

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if isLoaded and isLoaded("MageProcs") then
    R:Print("MageProcs is still enabled. ROZZAui Procs covers it; disable it if you see doubles.")
  end
end
