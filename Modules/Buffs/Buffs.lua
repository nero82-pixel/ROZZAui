-- Buffs: missing-buff reminder with one-tap buffing, and proc alerts.
--
-- Reminder: out of combat, checks your class's self buffs (armor, intellect,
-- fortitude, shields, weapon imbues...). The next one missing, or running out,
-- shows as an icon. Click it, press its key (Key Bindings > AddOns > ROZZAui),
-- or (optional) roll the mouse wheel to cast it on yourself. Nothing is cast
-- without your click or key press, and nothing happens in combat: auras can't
-- be read there on Forever, and the wheel goes back to zooming the camera.
--
-- Procs: when the game lights up one of your spells (Clearcasting, Hot Streak,
-- Overpower, Nightfall...), a large copy of its icon pops up near the
-- middle of the screen until you use it or it fades. This uses the game's
-- own proc glow, so it works in combat.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret

local M = R:NewModule("buffs", {
  name = "Buffs",
  icon = "buffs",
  order = 35,
  desc = "Missing buffs and consumables, cast with a click, key or the mouse wheel, and alerts when a spell procs.",
  replaces = "BuffTap (self buffs, consumables), MageProcs (proc alerts)",
  defaults = {
    reminder = true, wheel = false, refreshMin = 3, pauseMounted = true, pauseResting = false,
    procs = true, procSound = true, size = 44, pos = {}, procPos = {}, off = {},
    consumables = true, consInstances = false, cons = {}, auraFor = {},
  },
})

---------------------------------------------------------------------------
-- What to keep up, per class. spells: what to cast, best first (the first one
-- you know is used). any: buffs that count as having it (group versions too).
-- weapon = true: a main-hand weapon imbue, checked with GetWeaponEnchantInfo.
---------------------------------------------------------------------------
M.BUFFS = {
  MAGE = {
    { key = "int", label = "Arcane Intellect", spells = { "Arcane Intellect" }, any = { "Arcane Intellect", "Arcane Brilliance" } },
    { key = "armor", label = "Armor", spells = { "Molten Armor", "Mage Armor", "Ice Armor", "Frost Armor" },
      any = { "Molten Armor", "Mage Armor", "Ice Armor", "Frost Armor" } },
    { key = "dampen", label = "Dampen Magic", spells = { "Dampen Magic" }, any = { "Dampen Magic" }, off = true },
  },
  PRIEST = {
    { key = "fort", label = "Power Word: Fortitude", spells = { "Power Word: Fortitude" }, any = { "Power Word: Fortitude", "Prayer of Fortitude" } },
    { key = "inner", label = "Inner Fire", spells = { "Inner Fire" }, any = { "Inner Fire" } },
    { key = "spirit", label = "Divine Spirit", spells = { "Divine Spirit" }, any = { "Divine Spirit", "Prayer of Spirit" } },
    { key = "shadowprot", label = "Shadow Protection", spells = { "Shadow Protection" }, any = { "Shadow Protection", "Prayer of Shadow Protection" }, off = true },
  },
  DRUID = {
    { key = "motw", label = "Mark of the Wild", spells = { "Mark of the Wild" }, any = { "Mark of the Wild", "Gift of the Wild" } },
    { key = "thorns", label = "Thorns", spells = { "Thorns" }, any = { "Thorns" } },
    { key = "omen", label = "Omen of Clarity", spells = { "Omen of Clarity" }, any = { "Omen of Clarity" } },
  },
  PALADIN = {
    { key = "blessing", label = "Blessing", spells = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings" },
      any = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Sanctuary", "Blessing of Light",
              "Greater Blessing of Might", "Greater Blessing of Wisdom", "Greater Blessing of Kings", "Greater Blessing of Sanctuary", "Greater Blessing of Light" },
      choose = true },
    { key = "aura", label = "Aura", spells = { "Devotion Aura", "Retribution Aura", "Concentration Aura" },
      any = { "Devotion Aura", "Retribution Aura", "Concentration Aura", "Shadow Resistance Aura", "Frost Resistance Aura",
              "Fire Resistance Aura", "Sanctity Aura", "Crusader Aura" }, choose = true, noTimer = true },
    { key = "rf", label = "Righteous Fury", spells = { "Righteous Fury" }, any = { "Righteous Fury" }, off = true },
  },
  WARRIOR = {
    { key = "shout", label = "Battle Shout", spells = { "Battle Shout" }, any = { "Battle Shout" }, off = true },
  },
  WARLOCK = {
    { key = "armor", label = "Armor", spells = { "Fel Armor", "Demon Armor", "Demon Skin" }, any = { "Fel Armor", "Demon Armor", "Demon Skin" } },
  },
  SHAMAN = {
    { key = "shield", label = "Shield", spells = { "Water Shield", "Lightning Shield" }, any = { "Water Shield", "Lightning Shield", "Earth Shield" }, choose = true },
    { key = "imbue", label = "Weapon imbue", spells = { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon", "Frostbrand Weapon" },
      weapon = true, choose = true },
  },
  HUNTER = {
    { key = "aspect", label = "Aspect", spells = { "Aspect of the Hawk", "Aspect of the Monkey" },
      any = { "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Cheetah", "Aspect of the Pack", "Aspect of the Wild", "Aspect of the Viper", "Aspect of the Beast" },
      choose = true, noTimer = true },
    { key = "trueshot", label = "Trueshot Aura", spells = { "Trueshot Aura" }, any = { "Trueshot Aura" }, noTimer = true },
  },
}

_G["BINDING_NAME_CLICK ROZZAuiBuffButton:LeftButton"] = "Cast next buff"

local function Class() return select(2, UnitClass("player")) end
function M:Defs() return M.BUFFS[Class()] or {} end

---------------------------------------------------------------------------
-- Spells and auras
---------------------------------------------------------------------------
local GetSpellInfo = function(s)
  if C_Spell and C_Spell.GetSpellInfo then
    local i = C_Spell.GetSpellInfo(s)
    if i then return i.name, i.iconID, i.spellID end
    return nil
  end
  local name, _, icon, _, _, _, id = _G.GetSpellInfo(s)
  return name, icon, id
end

-- Do you know this spell (any rank)? Returns name, icon.
function M.Known(name)
  local n, icon, id = GetSpellInfo(name)
  if not n or not id or IsSecret(id) then return nil end
  local known = (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))
  if not known and C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell then
    known = C_SpellBook.FindSpellBookSlotForSpell(name) ~= nil
  end
  if not known then return nil end
  return n, icon
end

-- Seconds left on one of these buffs (math.huge for no timer), or nil if none.
local function AuraLeft(names)
  if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
  local best
  for _, n in ipairs(names) do
    local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", n, "HELPFUL")
    if ok and a and not IsSecret(a.expirationTime) then
      local left = (a.expirationTime and a.expirationTime > 0) and (a.expirationTime - GetTime()) or math.huge
      if not best or left > best then best = left end
    end
  end
  return best
end

local function WeaponLeft()
  if not GetWeaponEnchantInfo then return nil end
  local has, ms = GetWeaponEnchantInfo()
  if IsSecret(has) or not has then return nil end
  return (ms or 0) / 1000
end

-- The spell to cast for a buff: your pick if you made one, else the first you know.
function M:SpellFor(def)
  local pick = self.db.pick and self.db.pick[def.key]
  if pick and M.Known(pick) then return pick end
  for _, s in ipairs(def.spells) do if M.Known(s) then return s end end
  return nil
end

-- The next buff to cast, or nil: { def, spell, icon, left }
function M:Next()
  if InCombatLockdown() or UnitIsDeadOrGhost("player") then return nil end
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return nil end
  if self.db.pauseMounted and (IsMounted() or UnitOnTaxi("player")) then return nil end
  if self.db.pauseResting and IsResting() then return nil end
  local refresh = (self.db.refreshMin or 3) * 60
  for _, def in ipairs(self:Defs()) do
    local on = self.db.off[def.key]
    if on == nil then on = not def.off else on = not on end
    if on then
      local spell = self:SpellFor(def)
      if spell then
        local left
        if def.weapon then left = WeaponLeft() else left = AuraLeft(def.any) end
        local missing = not left
        local low = left and left ~= math.huge and not def.noTimer and left < refresh
        if missing or low then
          local _, icon = M.Known(spell)
          return { def = def, spell = spell, icon = icon, left = left }
        end
      end
    end
  end
  if self.NextConsumable then return self:NextConsumable(refresh) end
  return nil
end

---------------------------------------------------------------------------
-- Reminder button (secure: casting needs your click or key press)
---------------------------------------------------------------------------
function M:BuildButton()
  if self.btn then return end
  local b = CreateFrame("Button", "ROZZAuiBuffButton", UIParent, "SecureActionButtonTemplate, BackdropTemplate")
  b:SetSize(self.db.size, self.db.size)
  -- act on the release, whatever the "cast on key down" setting (Forever
  -- quietly skips secure buttons set up any other way)
  b:RegisterForClicks("LeftButtonUp")
  b:SetAttribute("useOnKeyDown", false)
  b:SetAttribute("unit", "player")
  b:SetMovable(true); b:SetClampedToScreen(true)
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function(s) if IsShiftKeyDown() and not InCombatLockdown() then s:StartMoving() end end)
  b:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    M.db.pos = { p, rp, x, y }
  end)
  W.Skin(b, "raised", "gold")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 3, -3); b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.label = W.Text(b, "", 11, "text", "bold", "CENTER")
  b.label:SetPoint("TOP", b, "BOTTOM", 0, -4)
  b.sub = W.Text(b, "", 10, "muted", "regular", "CENTER")
  b.sub:SetPoint("TOP", b.label, "BOTTOM", 0, -1)
  b:SetScript("OnEnter", function(s)
    if not s.cur then return end
    W.Tip(s, s.cur.spell, {
      s.cur.left and ("Runs out in " .. SecondsToTime(math.max(0, s.cur.left))) or "Missing",
      T.Hex("muted", s.cur.item and (s.cur.slot and ("Click to put it on your " .. (s.cur.slot == 16 and "main" or "off") .. "-hand weapon.") or "Click to use it.") or "Click to cast it on yourself."),
      T.Hex("muted", "Shift-drag to move."),
    }, "ANCHOR_RIGHT")
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:HookScript("PostClick", function(s)
    if M.WatchUse then M:WatchUse(s.cur) end
    C_Timer.After(0.6, function() M:Update() end)
    C_Timer.After(11, function() M:Update() end) -- food: Well Fed shows after eating
  end)
  -- hidden in combat by the game itself (secure), shown again after
  RegisterStateDriver(b, "visibility", "[combat] hide; show")
  self.btn = b
  self:PlaceButton()

  -- mouse wheel: bound only while a buff is due, and dropped the moment combat starts
  local h = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
  h:SetFrameRef("btn", b)
  h:SetAttribute("_onstate-combat", [[
    if newstate == "1" then self:ClearBindings() end
  ]])
  RegisterStateDriver(h, "combat", "[combat] 1; 0")
  self.wheelOwner = h
end

function M:PlaceButton()
  local b = self.btn
  b:ClearAllPoints()
  local p = self.db.pos
  if p and p[1] then b:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else b:SetPoint("CENTER", UIParent, "CENTER", 0, -170) end
end

function M:Update()
  if not self.btn or InCombatLockdown() then return end
  local cur = self.db.reminder and self:Next() or nil
  local b = self.btn
  b.cur = cur
  ClearOverrideBindings(self.wheelOwner)
  if cur then
    if cur.item then
      b:SetAttribute("type", "item")
      b:SetAttribute("item", "item:" .. cur.item)
      b:SetAttribute("spell", nil)
      b:SetAttribute("target-slot", cur.slot)
    else
      b:SetAttribute("type", "spell")
      b:SetAttribute("spell", cur.spell)
      b:SetAttribute("item", nil)
      b:SetAttribute("target-slot", nil)
    end
    b.icon:SetTexture(cur.icon)
    b.label:SetText(cur.spell)
    local state = cur.left and ("refresh, " .. SecondsToTime(math.max(0, cur.left), true)) or "missing"
    if cur.item and cur.count and cur.count <= 3 then state = state .. T.Hex("warn", ", " .. cur.count .. " left") end
    b.sub:SetText(state)
    b:SetAlpha(1); b:EnableMouse(true)
    if self.db.wheel and not cur.item then -- consumables: click (or key) only, never the wheel
      SetOverrideBindingClick(self.wheelOwner, true, "MOUSEWHEELUP", "ROZZAuiBuffButton", "LeftButton")
      SetOverrideBindingClick(self.wheelOwner, true, "MOUSEWHEELDOWN", "ROZZAuiBuffButton", "LeftButton")
    end
  else
    b:SetAttribute("type", nil)
    b:SetAlpha(0); b:EnableMouse(false)
  end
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
  local any
  for _, def in ipairs(self:Defs()) do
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
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(outer)
  local scroll, page = W.Scroll(outer)
  scroll:SetAllPoints()
  page:SetWidth((outer:GetWidth() and outer:GetWidth() > 0) and outer:GetWidth() or (860 - 168 - 2))
  local PAD, y = 22, -20
  W.Text(page, "Buffs", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "Out of combat, the next buff you're missing shows as an icon. Click it, or press its key, to cast it on yourself.", 12, "muted")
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
    W.Toggle(row, function() return M.db[key] end, function(v) M.db[key] = v; if after then after() end; M:Update() end):SetPoint("RIGHT", -12, 0)
  end

  -- your class's buffs
  W.Caps(page, "Your buffs"):SetPoint("TOPLEFT", PAD, y); y = y - 20
  local defs = self:Defs()
  if #defs == 0 then
    local t = W.Text(page, "Nothing to keep up for your class yet.", 11, "muted"); t:SetPoint("TOPLEFT", PAD, y); y = y - 26
  end
  for _, def in ipairs(defs) do
    local known = {}
    for _, s in ipairs(def.spells) do if M.Known(s) then table.insert(known, s) end end
    local row = card(def.label, #known > 0 and table.concat(known, ", ") or "Not learned yet")
    W.Toggle(row, function()
      local v = M.db.off[def.key]; if v == nil then return not def.off end; return not v
    end, function(v) M.db.off[def.key] = not v; M:Update() end):SetPoint("RIGHT", -12, 0)
    if def.choose and #known > 1 then
      -- pick which one: cycles through what you know
      local b
      b = W.Button(row, "", "secondary", function()
        local cur = M:SpellFor(def)
        local idx = 1
        for i, s in ipairs(known) do if s == cur then idx = i end end
        M.db.pick = M.db.pick or {}
        M.db.pick[def.key] = known[idx % #known + 1]
        b:SetLabel(M.db.pick[def.key]); M:Update()
      end, 150)
      b:SetLabel(M:SpellFor(def) or known[1]); b:SetHeight(24)
      b:SetPoint("RIGHT", -64, 0)
    end
  end
  y = y - 6

  if M.BuildConsumables then
    y = y - 6
    M:BuildConsumables(card, function(label) W.Caps(page, label):SetPoint("TOPLEFT", PAD, y); y = y - 20 end)
  end
  y = y - 6
  W.Caps(page, "Reminder"):SetPoint("TOPLEFT", PAD, y); y = y - 20
  toggle(card("Show the reminder", "The icon for the next missing buff. Shift-drag it to move it."), "reminder")
  local REF = { 1, 2, 3, 5, 10 }
  local r = card("Refresh when under", "A buff with less time than this left counts as missing.")
  local function ri() for i, v in ipairs(REF) do if v >= (M.db.refreshMin or 3) then return i end end return #REF end
  local st = W.Stepper(r, ri, function(i) M.db.refreshMin = REF[i]; M:Update() end, 1, 1, #REF, function(i) return REF[i] .. " min" end)
  st:SetWidth(110); st:SetPoint("RIGHT", -12, 0)
  toggle(card("Buff with the mouse wheel", "While a class buff is due, rolling the wheel casts it. Consumables are click only. Back to zooming once you're buffed, and always in combat."), "wheel")
  toggle(card("Pause while mounted", "Also on flight paths."), "pauseMounted")
  toggle(card("Pause in cities and inns", "No reminders while resting."), "pauseResting")

  y = y - 6
  W.Caps(page, "Proc alerts"):SetPoint("TOPLEFT", PAD, y); y = y - 20
  toggle(card("Proc alerts", "When the game lights up one of your spells, a big copy of its icon pops up until you use it. Works in combat."), "procs")
  toggle(card("Sound", "A short chime when a proc starts."), "procSound")
  local tr = card("Position", "Shows a test alert for 15 seconds so you can drag it.")
  W.Button(tr, "Test alert", "primary", function() M:TestProcs() end):SetPoint("RIGHT", -12, 0)

  local note = W.Text(page, "Key binding: Options > Key Bindings > AddOns > ROZZAui > Cast next buff.", 11, "muted")
  note:SetPoint("TOPLEFT", PAD, y - 6)
  scroll:SetContentHeight(-y + 40)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self:BuildButton()
  self:BuildProcs()
  local function soon()
    if M.pending then return end
    M.pending = true
    C_Timer.After(0.3, function() M.pending = false; M:Update() end)
  end
  R:On("UNIT_AURA", function(unit, info) if unit == "player" then if M.LearnFromAura then M:LearnFromAura(info) end soon() end end)
  R:On("BAG_UPDATE_DELAYED", soon)
  R:On("ZONE_CHANGED_NEW_AREA", soon)
  R:On("PLAYER_REGEN_ENABLED", soon)
  R:On("PLAYER_ENTERING_WORLD", soon)
  R:On("SPELLS_CHANGED", soon)
  R:On("UNIT_INVENTORY_CHANGED", function(unit) if unit == "player" then soon() end end)
  R:On("PLAYER_MOUNT_DISPLAY_CHANGED", soon)
  R:On("PLAYER_UPDATE_RESTING", soon)
  R:On("PLAYER_ALIVE", soon); R:On("PLAYER_UNGHOST", soon)
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(id) M:OnGlow(true, id) end)
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", function(id) M:OnGlow(false, id) end)
  -- timers run down without an aura event: look again every 20 seconds
  C_Timer.NewTicker(20, function() if not InCombatLockdown() then M:Update() end end)
  soon()

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  for _, other in ipairs({ "BuffTap", "MageProcs" }) do
    if isLoaded and isLoaded(other) then
      R:Print(other .. " is still enabled. ROZZAui Buffs covers its reminders; disable it if you see doubles.")
    end
  end
end
