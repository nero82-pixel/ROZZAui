-- Combat cues: things that help in a fight, as opposed to Buffs (getting
-- ready for one). Proc alerts and Shadow Word: Death moved to Procs (1.1.0).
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
  desc = "Right-click an enemy to shoot your wand, and turn the wand sound down.",
  replaces = "MeffortSuite (right-click wand)",
  defaults = {
    wandClick = true, wandVolume = 100,
  },
})

-- Same spell helpers as Buffs (that file always loads first)
M.Known = function(name) return R.modules.buffs.Known(name) end
local function GetSpellInfo(s) return R.modules.buffs.SpellInfo(s) end

---------------------------------------------------------------------------
-- Wand sound used to live in Threat (procs and SW:D: see Procs)
---------------------------------------------------------------------------
function M:Migrate()
  if self.db.migrated then return end
  local t = R.db.modules.threat or {}
  if t.wandVolume ~= nil then self.db.wandVolume = t.wandVolume; t.wandVolume = nil end
  self.db.migrated = true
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
  local sub = W.Text(page, "Help in a fight: your wand on right-click. Proc alerts and Shadow Word: Death are on the Procs page.", 12, "muted")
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
  for _, other in ipairs({ "MeffortSuite", "Wandcraft" }) do
    if isLoaded and isLoaded(other) then
      R:Print(other .. " is still enabled. ROZZAui Combat cues covers it; disable it if you see doubles.")
    end
  end
end
