-- Combat cues: things that help in a fight, as opposed to Buffs (getting
-- ready for one).
--
-- Proc alerts: when the game lights up one of your spells (Clearcasting, Hot
-- Streak, Overpower, Nightfall...), a large copy of its icon pops up near the
-- middle of the screen until you use it or it fades. This uses the game's
-- own proc glow, so it works in combat.
--
-- Shadow Word: Death (priests): see Death.lua.
--
-- Wand: right-click an enemy to start shooting your wand instead of walking
-- up to hit it, and turn sound effects down while the wand is going.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret

local M = R:NewModule("combat", {
  name = "Combat cues",
  icon = "combat",
  order = 36,
  desc = "Proc alerts, a Shadow Word: Death kill icon, and right-click to shoot your wand.",
  replaces = "MageProcs (proc alerts), Shadow Word: Death indicator, MeffortSuite (right-click wand)",
  defaults = {
    procs = true, procSound = true, procPos = {},
    swd = true, swdMode = "kill", swdRisk = 0, swdSound = true, swdPos = {},
    wandClick = true, wandVolume = 100,
  },
})

-- Same spell helpers as Buffs (that file always loads first)
M.Known = function(name) return R.modules.buffs.Known(name) end
local function GetSpellInfo(s) return R.modules.buffs.SpellInfo(s) end

---------------------------------------------------------------------------
-- Settings that used to live in Buffs (procs, SW:D) and Threat (wand sound)
---------------------------------------------------------------------------
function M:Migrate()
  if self.db.migrated then return end
  local b = R.db.modules.buffs or {}
  for _, k in ipairs({ "procs", "procSound", "procPos", "swd", "swdMode", "swdRisk", "swdSound", "swdPos" }) do
    if b[k] ~= nil then self.db[k] = b[k]; b[k] = nil end
  end
  local t = R.db.modules.threat or {}
  if t.wandVolume ~= nil then self.db.wandVolume = t.wandVolume; t.wandVolume = nil end
  self.db.migrated = true
end

---------------------------------------------------------------------------
-- Proc alerts: the game's own spell glow, shown big
---------------------------------------------------------------------------
function M:BuildProcs()
  if self.procFrame then return end
  local f = CreateFrame("Frame", "ROZZAuiProcs", UIParent)
  f:SetSize(220, 64)
  f:SetMovable(true); f:SetClampedToScreen(true)
  f:EnableMouse(false)
  local p = self.db.procPos
  if p and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end
  f.icons = {}
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local a, _, rp, x, y = s:GetPoint()
    M.db.procPos = { a, rp, x, y }
  end)
  self.procFrame = f
  self.active = {}
end

function M:ProcIcon(i)
  local f = self.procFrame
  if f.icons[i] then return f.icons[i] end
  local c = CreateFrame("Frame", nil, f, "BackdropTemplate")
  c:SetSize(56, 56)
  W.Skin(c, "raised", "gold")
  c.tex = c:CreateTexture(nil, "ARTWORK")
  c.tex:SetPoint("TOPLEFT", 3, -3); c.tex:SetPoint("BOTTOMRIGHT", -3, 3)
  c.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.name = W.Text(c, "", 11, "text", "bold", "CENTER")
  c.name:SetPoint("TOP", c, "BOTTOM", 0, -3)
  local ag = c:CreateAnimationGroup()
  local a1 = ag:CreateAnimation("Scale"); a1:SetScale(1.18, 1.18); a1:SetDuration(0.12); a1:SetOrder(1)
  local a2 = ag:CreateAnimation("Scale"); a2:SetScale(1 / 1.18, 1 / 1.18); a2:SetDuration(0.18); a2:SetOrder(2)
  c.pop = ag
  f.icons[i] = c
  return c
end

function M:LayoutProcs()
  local f = self.procFrame
  local list = {}
  for id, t in pairs(self.active) do table.insert(list, { id = id, t = t }) end
  table.sort(list, function(a, b) return a.t < b.t end)
  local n = #list
  for i, e in ipairs(list) do
    local c = self:ProcIcon(i)
    local name, icon = GetSpellInfo(e.id)
    c.tex:SetTexture(icon)
    c.name:SetText(name or "")
    c:ClearAllPoints()
    c:SetPoint("CENTER", f, "CENTER", (i - (n + 1) / 2) * 66, 6)
    if not c:IsShown() or c.id ~= e.id then c.pop:Play() end
    c.id = e.id
    c:Show()
  end
  for i = n + 1, #f.icons do f.icons[i]:Hide(); f.icons[i].id = nil end
end

function M:OnGlow(show, id)
  if not self.db.procs or not id or IsSecret(id) then return end
  if show then
    if not self.active[id] then
      self.active[id] = GetTime()
      if self.db.procSound then PlaySound(SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3 or 12889, "SFX") end
    end
  else
    self.active[id] = nil
  end
  self:LayoutProcs()
end

function M:TestProcs()
  -- one of your own spells if we can find one, Fireball's icon if not
  local any
  local B = R.modules.buffs
  for _, def in ipairs(B.Defs and B:Defs() or {}) do
    for _, s in ipairs(def.spells) do
      local _, _, id = GetSpellInfo(s)
      if id and not IsSecret(id) then any = id break end
    end
    if any then break end
  end
  any = any or 133
  self.active[any] = GetTime()
  self:LayoutProcs()
  self.procFrame:EnableMouse(true); self.procFrame:RegisterForDrag("LeftButton")
  R:Print("proc alert test: drag it where you want it. It goes away in 15 seconds.")
  C_Timer.After(15, function()
    M.active[any] = nil; M:LayoutProcs()
    M.procFrame:EnableMouse(false)
  end)
end

---------------------------------------------------------------------------
-- Wand
---------------------------------------------------------------------------
local SHOOT = 5019

local function WandEquipped()
  for _, slot in ipairs({ 18, 16 }) do
    local id = GetInventoryItemID("player", slot)
    if id and not IsSecret(id) then
      local _, _, _, _, _, classID, subclassID = (C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant)(id)
      if classID == 2 and subclassID == 19 then return true end
    end
  end
  return false
end
M.WandEquipped = WandEquipped

-- Sound: the game can't turn one sound down, so while you're shooting a wand
-- the sound-effects volume is lowered, and put back when you stop. The volume
-- to put back is saved, so a crash or /reload mid-shot restores it.
function M:WandStart()
  local pct = self.db.wandVolume or 100
  if pct >= 100 or not WandEquipped() or R.db.wandRestore then return end
  local cur = tonumber(GetCVar("Sound_SFXVolume"))
  if not cur then return end
  R.db.wandRestore = cur
  SetCVar("Sound_SFXVolume", tostring(cur * pct / 100))
end

function M:WandStop()
  local v = R.db.wandRestore
  if v then
    SetCVar("Sound_SFXVolume", tostring(v))
    R.db.wandRestore = nil
  end
end

-- Right-click: while your mouse is over an enemy, the right button is bound
-- to a secure button that targets it and starts Shoot. A secure state driver
-- switches the binding on and off as the mouse moves, which keeps working in
-- combat. Anywhere else, right-click and right-drag work as normal.
function M:BuildWand()
  if self.wandBtn then return end
  local b = CreateFrame("Button", "ROZZAuiWandShoot", UIParent, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyDown")
  b:SetAttribute("useOnKeyDown", true)
  b:SetAttribute("type", "macro")
  local h = CreateFrame("Frame", "ROZZAuiWandHeader", UIParent, "SecureHandlerStateTemplate")
  h:SetAttribute("_onstate-wand", [[
    if newstate == "on" then
      self:SetBindingClick(true, "BUTTON2", "ROZZAuiWandShoot", "LeftButton")
    else
      self:ClearBindings()
    end
  ]])
  self.wandBtn, self.wandHeader = b, h
end

function M:WandReady()
  if not self.db.wandClick then return false, "off" end
  local name = GetSpellInfo(SHOOT)
  if not name or IsSecret(name) then return false, "no Shoot spell" end
  local known = (IsPlayerSpell and IsPlayerSpell(SHOOT)) or (IsSpellKnown and IsSpellKnown(SHOOT))
  if not known then return false, "you can't use wands" end
  if not WandEquipped() then return false, "no wand equipped" end
  return name
end

-- Bindings can only be set up out of combat; changes wait for it to end
function M:ApplyWand()
  if not self.wandHeader then return end
  if InCombatLockdown() then self.wandPending = true; return end
  self.wandPending = false
  local shoot = self:WandReady()
  local h = self.wandHeader
  if shoot then
    self.wandBtn:SetAttribute("macrotext", "/target [@mouseover,harm,nodead]\n/cast [@target,harm,nodead] !" .. shoot)
    if not self.wandOn then RegisterStateDriver(h, "wand", "[@mouseover,harm,nodead] on; off"); self.wandOn = true end
  elseif self.wandOn then
    UnregisterStateDriver(h, "wand")
    ClearOverrideBindings(h)
    self.wandOn = false
  end
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(outer)
  local scroll, page = W.Scroll(outer)
  scroll:SetAllPoints()
  page:SetWidth((outer:GetWidth() and outer:GetWidth() > 0) and outer:GetWidth() or (860 - 168 - 2))
  local PAD, y = 22, -20
  W.Text(page, "Combat cues", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "Help in a fight: big proc alerts, a kill icon for Shadow Word: Death, and your wand on right-click.", 12, "muted")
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

  caps("Proc alerts")
  toggle(card("Proc alerts", "When the game lights up one of your spells, a big copy of its icon pops up until you use it."), "procs")
  toggle(card("Sound", "A short chime when a proc starts."), "procSound")
  local tr = card("Position", "Shows a test alert for 15 seconds so you can drag it.")
  W.Button(tr, "Test alert", "primary", function() M:TestProcs() end):SetPoint("RIGHT", -12, 0)

  if M.BuildDeathOptions then M:BuildDeathOptions(card, caps, toggle) end

  caps("Wand")
  toggle(card("Right-click shoots", "Right-click an enemy to start your wand. Elsewhere right-click works as normal."), "wandClick", function() M:ApplyWand() end)
  local VOL = { 0, 10, 25, 50, 75, 100 }
  local r5 = card("Wand sound", "Sound effects go down while you're shooting, back up when you stop.")
  local function vi() for i, v in ipairs(VOL) do if v >= (M.db.wandVolume or 100) then return i end end return #VOL end
  local vs = W.Stepper(r5, vi, function(i) M.db.wandVolume = VOL[i] end, 1, 1, #VOL,
    function(i) return VOL[i] == 0 and "Muted" or VOL[i] == 100 and "Normal" or (VOL[i] .. "%") end)
  vs:SetWidth(110); vs:SetPoint("RIGHT", -12, 0)

  scroll:SetContentHeight(-y + 40)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self:Migrate()
  self:BuildProcs()
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(id) M:OnGlow(true, id) end)
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", function(id) M:OnGlow(false, id) end)
  if self.EnableDeath then self:EnableDeath() end

  self:WandStop() -- left lowered by a crash or reload mid-shot
  R:On("START_AUTOREPEAT_SPELL", function() M:WandStart() end)
  R:On("STOP_AUTOREPEAT_SPELL", function() M:WandStop() end)
  R:On("PLAYER_LOGOUT", function() M:WandStop() end)
  self:BuildWand()
  local function wand() M:ApplyWand() end
  R:On("PLAYER_ENTERING_WORLD", wand)
  R:On("SPELLS_CHANGED", wand)
  R:On("UNIT_INVENTORY_CHANGED", function(unit) if unit == "player" then wand() end end)
  R:On("PLAYER_REGEN_ENABLED", function() if M.wandPending then wand() end end)
  wand()

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  for _, other in ipairs({ "MageProcs", "MeffortSuite", "Wandcraft" }) do
    if isLoaded and isLoaded(other) then
      R:Print(other .. " is still enabled. ROZZAui Combat cues covers it; disable it if you see doubles.")
    end
  end
end
