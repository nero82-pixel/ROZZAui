-- Buffs: missing-buff reminder with one-tap buffing, and proc alerts.
--
-- Reminder: out of combat, checks your class's self buffs (armor, intellect,
-- fortitude, shields, weapon imbues...). The next one missing, or running out,
-- shows as an icon. Click it, press its key (Key Bindings > AddOns > ROZZAui),
-- or (optional) roll the mouse wheel to cast it on yourself. Then the same
-- for your party or raid (group versions when 3+ need it), and optionally
-- friendly players nearby while you're above half mana. Nothing is cast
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
    group = true, groupSpells = true, nearby = false, nearbyMana = 50,
    swd = true, swdMode = "kill", swdRisk = 0, swdSound = true, swdPos = {},
    procs = true, procSound = true, size = 44, pos = {}, procPos = {}, off = {},
    consumables = true, consInstances = false, cons = {}, auraFor = {},
  },
})

---------------------------------------------------------------------------
-- What to keep up, per class. spells: what to cast, best first (the first one
-- you know is used). any: buffs that count as having it (group versions too).
-- weapon = true: a main-hand weapon imbue, checked with GetWeaponEnchantInfo.
-- others = true: can go on other players (group and nearby buffing).
-- group / reagents: the group version, and what it needs in your bags.
---------------------------------------------------------------------------
M.BUFFS = {
  MAGE = {
    { key = "int", label = "Arcane Intellect", spells = { "Arcane Intellect" }, any = { "Arcane Intellect", "Arcane Brilliance" },
      others = true, group = "Arcane Brilliance", reagents = { 17020 } },
    { key = "armor", label = "Armor", spells = { "Molten Armor", "Mage Armor", "Ice Armor", "Frost Armor" },
      any = { "Molten Armor", "Mage Armor", "Ice Armor", "Frost Armor" } },
    { key = "dampen", label = "Dampen Magic", spells = { "Dampen Magic" }, any = { "Dampen Magic" }, off = true },
  },
  PRIEST = {
    { key = "fort", label = "Power Word: Fortitude", spells = { "Power Word: Fortitude" }, any = { "Power Word: Fortitude", "Prayer of Fortitude" },
      others = true, group = "Prayer of Fortitude", reagents = { 17028, 17029 } },
    { key = "inner", label = "Inner Fire", spells = { "Inner Fire" }, any = { "Inner Fire" } },
    { key = "spirit", label = "Divine Spirit", spells = { "Divine Spirit" }, any = { "Divine Spirit", "Prayer of Spirit" },
      others = true, group = "Prayer of Spirit", reagents = { 17029 } },
    { key = "shadowprot", label = "Shadow Protection", spells = { "Shadow Protection" }, any = { "Shadow Protection", "Prayer of Shadow Protection" }, off = true,
      others = true, group = "Prayer of Shadow Protection", reagents = { 17029 } },
  },
  DRUID = {
    { key = "motw", label = "Mark of the Wild", spells = { "Mark of the Wild" }, any = { "Mark of the Wild", "Gift of the Wild" },
      others = true, group = "Gift of the Wild", reagents = { 17021, 17026 } },
    { key = "thorns", label = "Thorns", spells = { "Thorns" }, any = { "Thorns" } },
    { key = "omen", label = "Omen of Clarity", spells = { "Omen of Clarity" }, any = { "Omen of Clarity" } },
  },
  PALADIN = {
    { key = "blessing", label = "Blessing", spells = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings" },
      any = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Sanctuary", "Blessing of Light",
              "Greater Blessing of Might", "Greater Blessing of Wisdom", "Greater Blessing of Kings", "Greater Blessing of Sanctuary", "Greater Blessing of Light" },
      choose = true, others = true },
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
local function AuraLeft(names, unit)
  if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
  local best
  for _, n in ipairs(names) do
    local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, unit or "player", n, "HELPFUL")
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

local function On(def)
  local v = M.db.off[def.key]
  if v == nil then return not def.off end
  return not v
end

local function Bool(v) if IsSecret(v) then return nil end return v end

---------------------------------------------------------------------------
-- Other players: your group, and (optional) friendly players nearby
---------------------------------------------------------------------------
-- Group members other than you: { unit, sub }; and your own subgroup
local function Members()
  local out, mine = {}, 1
  if IsInRaid and IsInRaid() then
    for i = 1, (GetNumGroupMembers() or 0) do
      local u = "raid" .. i
      local _, _, sub = GetRaidRosterInfo(i)
      if UnitIsUnit(u, "player") then mine = sub or 1
      else out[#out + 1] = { unit = u, sub = sub or 1 } end
    end
  elseif IsInGroup and IsInGroup() then
    for i = 1, (GetNumSubgroupMembers() or 0) do out[#out + 1] = { unit = "party" .. i, sub = 1 } end
  end
  return out, mine
end
M.Members = Members

-- Can this spell reach this player right now?
-- loose: for strangers, when the spell range is unknown, use the 28-yard
-- distance check instead; still unknown counts as out of range.
-- Returns ok, and why not.
local function Reachable(unit, spell, loose)
  if not UnitExists(unit) then return false, "gone" end
  if Bool(UnitIsDeadOrGhost(unit)) then return false, "dead" end
  if UnitIsConnected and Bool(UnitIsConnected(unit)) == false then return false, "offline" end
  if UnitIsVisible and Bool(UnitIsVisible(unit)) == false then return false, "not visible" end
  local r
  local _, _, id = GetSpellInfo(spell)
  if C_Spell and C_Spell.IsSpellInRange then r = C_Spell.IsSpellInRange(id or spell, unit)
  elseif IsSpellInRange then r = IsSpellInRange(spell, unit); if r ~= nil then r = (r == 1) end end
  if IsSecret(r) then r = nil end
  if r == nil and not loose and UnitInRange then r = Bool((UnitInRange(unit))) end
  if r == nil and loose and CheckInteractDistance and not InCombatLockdown() then
    local ok, d = pcall(CheckInteractDistance, unit, 4)
    if ok and not IsSecret(d) and d ~= nil then r = d and true or false end
  end
  if r ~= true then return false, "out of range" end
  return true
end

-- No flicker at the edge of range: someone has to be in range a moment
-- before they're offered, and out of range a moment before they're dropped.
M.STEADY_IN, M.STEADY_OUT = 2, 3
M.seen = {}
local function Steady(guid, ok)
  if not guid or IsSecret(guid) then return ok end
  local now = GetTime()
  local s = M.seen[guid] or {}
  M.seen[guid] = s
  if ok then s.outSince = nil; s.inSince = s.inSince or now
  else s.inSince = nil; s.outSince = s.outSince or now end
  local cur = M.btn and M.btn.cur
  local showing = type(cur) == "table" and cur.guid == guid
  if showing then return ok or (now - s.outSince) < M.STEADY_OUT end
  return ok and (now - s.inSince) >= M.STEADY_IN
end

-- Someone who didn't take a buff (too low level, out of sight...) is skipped
-- a few seconds, and for 10 minutes after two tries
M.tried = {}
local function Skipped(guid)
  local t = guid and M.tried[guid]
  if not t then return false end
  local ago = GetTime() - t.at
  return ago < 5 or (t.n >= 2 and ago < 600)
end

-- Does this player need the buff? Returns need, left
local function Needs(def, unit, refresh)
  local left = AuraLeft(def.any, unit)
  return (not left) or (left ~= math.huge and not def.noTimer and left < refresh), left
end

local function UnitLabel(unit)
  local n = UnitName(unit)
  if not n or IsSecret(n) then return "a player" end
  return n
end

local function HasReagent(def)
  if not def.reagents then return true end
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  for _, id in ipairs(def.reagents) do if (count(id) or 0) > 0 then return true end end
  return false
end

function M:NextGroup(refresh)
  local members, mine = Members()
  if #members == 0 then return nil end
  for _, def in ipairs(self:Defs()) do
    local spell = def.others and On(def) and self:SpellFor(def)
    if spell then
      local need, bySub = {}, {}
      -- you count towards a group spell for your own subgroup
      if Needs(def, "player", refresh) then bySub[mine] = 1 end
      for _, m in ipairs(members) do
        local guid = UnitGUID(m.unit)
        if not Skipped(guid) and Steady(guid, (Reachable(m.unit, spell))) then
          local yes, left = Needs(def, m.unit, refresh)
          if yes then
            need[#need + 1] = { unit = m.unit, sub = m.sub, left = left, guid = guid }
            bySub[m.sub] = (bySub[m.sub] or 0) + 1
          end
        end
      end
      if #need > 0 then
        -- the group version when 3 or more in one subgroup need it
        local gs = self.db.groupSpells and def.group and M.Known(def.group) and HasReagent(def) and def.group
        if gs then
          local best, bestN = nil, 0
          for sub, n in pairs(bySub) do if n > bestN then best, bestN = sub, n end end
          if bestN >= 3 then
            for _, e in ipairs(need) do
              if e.sub == best then
                local _, icon = M.Known(gs)
                return { def = def, spell = gs, icon = icon, unit = e.unit, guid = e.guid,
                         who = bestN .. " in " .. (IsInRaid() and ("group " .. best) or "your party"), left = e.left }
              end
            end
          end
        end
        local e = need[1]
        local _, icon = M.Known(spell)
        return { def = def, spell = spell, icon = icon, unit = e.unit, guid = e.guid, who = UnitLabel(e.unit), left = e.left }
      end
    end
  end
end

-- Mana as a percentage, or nil if it can't be read. Tries a few ways, since
-- Forever can hand some of them back as secret values. Second return: how.
local function Num(v) return type(v) == "number" and not IsSecret(v) and v or nil end
local function ManaPct()
  local pt = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
  if UnitPowerPercent then
    local ok, p = pcall(UnitPowerPercent, "player", pt)
    p = ok and Num(p)
    if p then return (p <= 1 and p * 100 or p), "percent" end
  end
  local cur, max = Num(UnitPower("player", pt)), Num(UnitPowerMax("player", pt))
  if cur and max and max > 0 then return cur / max * 100, "mana" end
  if UnitPowerType and Num((UnitPowerType("player"))) == pt then
    cur, max = Num(UnitPower("player")), Num(UnitPowerMax("player"))
    if cur and max and max > 0 then return cur / max * 100, "power" end
  end
  return nil
end
M.ManaPct = ManaPct

-- Is there enough mana to buff strangers? If the game won't say how much
-- mana you have, it doesn't block nearby buffing (out of combat only anyway).
local function ManaOK()
  local pct = ManaPct()
  if not pct then return true, nil end
  return pct >= (M.db.nearbyMana or 50), pct
end

-- Hidden mana: the game won't tell us the number, but it will turn it into an
-- alpha through a curve. Below the line the button fades out. Returns false
-- if the game can't do that either.
local manaCurve
local function ManaFade(b)
  if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and UnitPowerPercent and CreateColor) then return false end
  local pct = M.db.nearbyMana or 50
  if not manaCurve or manaCurve.pct ~= pct then
    local ok, c = pcall(function()
      local c = C_CurveUtil.CreateColorCurve()
      if c.SetType and Enum.LuaCurveType then c:SetType(Enum.LuaCurveType.Step) end
      c:AddPoint(0, CreateColor(1, 1, 1, 0))
      c:AddPoint(pct / 100, CreateColor(1, 1, 1, 1))
      return c
    end)
    if not ok then return false end
    manaCurve = { c = c, pct = pct }
  end
  local pt = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
  return (pcall(function()
    local col = UnitPowerPercent("player", pt, false, manaCurve.c)
    b:SetAlpha(select(4, col:GetRGBA()))
  end))
end
M.ManaFade = ManaFade

-- Friendly players around you, by nameplate (and your target / mouseover).
-- why (optional) collects the ones left out and the reason.
local function Nearby(why)
  local out, seen = {}, {}
  local function no(u, r) if why then why[#why + 1] = { u, r } end end
  local function add(u)
    if not u or seen[u] then return end
    seen[u] = true
    if not UnitExists(u) or UnitIsUnit(u, "player") then return end
    -- your target usually has a nameplate too: list them once
    for _, o in ipairs(out) do if Bool(UnitIsUnit(u, o)) then return end end
    -- secret answers count as "yes": the cast itself is the real test
    local pl, fr = UnitIsPlayer(u), UnitIsFriend("player", u)
    if not IsSecret(pl) and not pl then return no(u, "not a player") end
    if not IsSecret(fr) and not fr then return no(u, "not friendly") end
    if Bool(UnitInParty(u)) or Bool(UnitInRaid(u)) then return no(u, "in your group") end
    out[#out + 1] = u
  end
  -- your target first: "target" is a unit the click can cast on for sure
  add("target")
  if C_NamePlate and C_NamePlate.GetNamePlates then
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
      add(plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
    end
  end
  return out
end

function M:NextNearby(refresh)
  if not self.db.nearby then return nil end
  if not ManaOK() then return nil end
  local units = Nearby()
  if #units == 0 then return nil end
  for _, def in ipairs(self:Defs()) do
    local spell = def.others and On(def) and self:SpellFor(def)
    if spell then
      for _, u in ipairs(units) do
        local guid = UnitGUID(u)
        if not IsSecret(guid) and not Skipped(guid) and Steady(guid, (Reachable(u, spell, true))) then
          local yes, left = Needs(def, u, refresh)
          if yes then
            local _, icon = M.Known(spell)
            return { def = def, spell = spell, icon = icon, unit = u, guid = guid, who = UnitLabel(u), left = left, nearby = true }
          end
        end
      end
    end
  end
end

-- /rozza buffcheck: why nobody nearby is being offered a buff
function M:Why()
  local out = {}
  local function say(s) out[#out + 1] = s end
  say("nearby buffing: " .. (self.db.nearby and "on" or "OFF (Buffs page > Other players)"))
  local mana, how = ManaPct()
  local function kind(v) return IsSecret(v) and "secret" or type(v) end
  say("mana: " .. (mana and (math.floor(mana) .. "% (needs " .. (self.db.nearbyMana or 50) .. "%, read by " .. how .. ")")
    or ("hidden, so the nearby button fades out below " .. (self.db.nearbyMana or 50) .. "% instead (UnitPower" .. kind(UnitPower("player", 0)) .. ", max " .. kind(UnitPowerMax("player", 0))
      .. ", percent " .. (UnitPowerPercent and kind((select(2, pcall(UnitPowerPercent, "player", 0)))) or "none") .. ")")))
  if InCombatLockdown() then say("in combat: nothing until it ends") end
  if self.db.pauseMounted and (IsMounted() or UnitOnTaxi("player")) then say("mounted: paused (Buffs page > Pause while mounted)") end
  if self.db.pauseResting and IsResting() then say("resting: paused (Buffs page > Pause in cities and inns)") end
  if not self.db.reminder then say("the reminder is OFF (Buffs page > Show the reminder)") end
  local first = self:Next()
  if first and not first.nearby then say("first up: " .. first.spell .. (first.who and (" for " .. first.who) or "") .. " (yours and your group's come first)") end
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then say("auras are hidden right now") end
  local plates = C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates() or {}
  local fr = GetCVar and GetCVar("nameplateShowFriends")
  say("nameplates on screen: " .. #plates .. (fr == "0" and "  (friendly nameplates are OFF: Shift+V)" or ""))
  local why = {}
  local units = Nearby(why)
  for _, w in ipairs(why) do say("  " .. UnitLabel(w[1]) .. ": " .. w[2]) end
  local refresh = (self.db.refreshMin or 3) * 60
  for _, u in ipairs(units) do
    local guid = UnitGUID(u)
    for _, def in ipairs(self:Defs()) do
      local spell = def.others and On(def) and self:SpellFor(def)
      if spell then
        local ok, reason = Reachable(u, spell, true)
        local yes = Needs(def, u, refresh)
        local r = IsSecret(guid) and "can't identify them"
          or Skipped(guid) and "skipped (didn't take it)"
          or not ok and reason
          or not yes and ("already has " .. def.label)
          or ("would get " .. spell)
        say("  " .. UnitLabel(u) .. ": " .. r)
      end
    end
  end
  if #units == 0 and #why == 0 then say("  no friendly players found") end
  for _, s in ipairs(out) do R:Print(s) end
  return out
end

-- The next buff to cast, or nil: { def, spell, icon, left, unit, who, nearby }
function M:Next()
  if InCombatLockdown() or UnitIsDeadOrGhost("player") then return nil end
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return nil end
  if self.db.pauseMounted and (IsMounted() or UnitOnTaxi("player")) then return nil end
  if self.db.pauseResting and IsResting() then return nil end
  local refresh = (self.db.refreshMin or 3) * 60
  for _, def in ipairs(self:Defs()) do
    if On(def) then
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
  local g = self.db.group and self:NextGroup(refresh)
  if g then return g end
  local c = self.NextConsumable and self:NextConsumable(refresh)
  if c then return c end
  return self:NextNearby(refresh)
end

-- After a click that should buff someone else, say in chat what happened:
-- the game's error, or that no cast started at all.
local function Text(v)
  if v == nil or IsSecret(v) then return nil end
  local ok, s = pcall(tostring, v)
  return ok and s or nil
end
function M:WatchCast(cur)
  local w = { spell = cur.spell, who = cur.who or "them", unit = cur.unit }
  self.watch = w
  C_Timer.After(1.5, function()
    if self.watch ~= w then return end
    self.watch = nil
    if not w.done then
      R:Print(T.Hex("warn", w.spell .. " on " .. w.who .. ": the click didn't start a cast, and the game gave no error.")
        .. T.Hex("muted", " (unit " .. w.unit .. ")"))
    end
  end)
end
function M:CastNews(kind, msg)
  local w = self.watch
  if not w or w.done then return end
  w.done = true
  if kind == "error" then
    R:Print(T.Hex("warn", "Couldn't cast " .. w.spell .. " on " .. w.who .. ": " .. (Text(msg) or "the game said no")))
  end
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
      T.Hex("muted", s.cur.item and (s.cur.slot and ("Click to put it on your " .. (s.cur.slot == 16 and "main" or "off") .. "-hand weapon.") or "Click to use it.")
        or s.cur.unit and ("Click to cast it on " .. (s.cur.who or "them") .. (s.cur.nearby and " (nearby, not in your group)." or "."))
        or "Click to cast it on yourself."),
      T.Hex("muted", "Shift-drag to move."),
    }, "ANCHOR_RIGHT")
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local function after(s)
    local cur = s.cur or (s == M.wheelBtn and M.btn.cur)
    if M.WatchUse then M:WatchUse(cur) end
    if cur and cur.unit and cur.unit ~= "player" then M:WatchCast(cur) end
    if cur and cur.guid then
      local t = M.tried[cur.guid] or { n = 0 }
      t.n, t.at = t.n + 1, GetTime()
      M.tried[cur.guid] = t
    end
    C_Timer.After(0.6, function() M:Update() end)
    C_Timer.After(11, function() M:Update() end) -- food: Well Fed shows after eating
  end
  b:HookScript("PostClick", after)
  -- hidden in combat by the game itself (secure), shown again after
  RegisterStateDriver(b, "visibility", "[combat] hide; show")
  self.btn = b
  self:PlaceButton()

  -- The mouse wheel has no "release", so a wheel binding only ever sends a
  -- key-down click, which the reminder button (acting on release) ignores.
  -- The wheel gets its own invisible button that acts on the press.
  local wb = CreateFrame("Button", "ROZZAuiBuffWheel", UIParent, "SecureActionButtonTemplate")
  wb:SetSize(1, 1); wb:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
  wb:SetAlpha(0); wb:EnableMouse(false)
  wb:RegisterForClicks("AnyDown")
  wb:SetAttribute("useOnKeyDown", true)
  wb:SetAttribute("unit", "player")
  wb:HookScript("PostClick", after)
  self.wheelBtn = wb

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
  local b, wb = self.btn, self.wheelBtn
  b.cur = cur
  ClearOverrideBindings(self.wheelOwner)
  -- the reminder and the wheel button always do the same thing
  local function set(k, v) b:SetAttribute(k, v); if wb then wb:SetAttribute(k, v) end end
  if cur then
    if cur.item then
      set("type", "item")
      set("item", "item:" .. cur.item)
      set("spell", nil)
      set("target-slot", cur.slot)
      set("unit", "player")
    elseif cur.unit and cur.unit:find("^nameplate") then
      -- a click won't cast straight onto a nameplate unit: target them,
      -- cast, then go back to whoever you had targeted
      set("type", "macro")
      set("macrotext", "/target " .. cur.unit .. "\n/cast [@target] " .. cur.spell .. "\n/targetlasttarget")
      set("spell", nil)
      set("item", nil)
      set("target-slot", nil)
      set("unit", nil)
    else
      set("type", "spell")
      set("spell", cur.spell)
      set("macrotext", nil)
      set("item", nil)
      set("target-slot", nil)
      set("unit", cur.unit or "player")
    end
    b.icon:SetTexture(cur.icon)
    b.label:SetText(cur.spell)
    local state = cur.left and ("refresh, " .. SecondsToTime(math.max(0, cur.left), true)) or "missing"
    if cur.item and cur.count and cur.count <= 3 then state = state .. T.Hex("warn", ", " .. cur.count .. " left") end
    if cur.unit then
      state = (cur.nearby and T.Hex("muted", "nearby  ") or "") .. T.Hex("text", cur.who or "") .. T.Hex("muted", ", " .. state)
    end
    b.sub:SetText(state)
    -- yours and your group's: gold edge; someone nearby: plain edge
    local edge = cur.nearby and "line" or "gold"
    if b.edge ~= edge then W.Skin(b, "raised", edge); b.edge = edge end
    b:SetAlpha(1); b:EnableMouse(true)
    -- nearby with hidden mana: fade by the game's mana curve, and keep the
    -- wheel off so you can't cast blind while it's faded
    local blind = cur.nearby and not ManaPct()
    b.fading = blind and ManaFade(b) or false
    if self.db.wheel and not cur.item and not blind then -- consumables: click (or key) only, never the wheel
      SetOverrideBindingClick(self.wheelOwner, true, "MOUSEWHEELUP", "ROZZAuiBuffWheel", "LeftButton")
      SetOverrideBindingClick(self.wheelOwner, true, "MOUSEWHEELDOWN", "ROZZAuiBuffWheel", "LeftButton")
    end
  else
    set("type", nil)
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
  local sub = W.Text(page, "Out of combat, the next buff that's due shows as an icon: yours first, then your group's. Click it, press its key or roll the wheel to cast it.", 12, "muted")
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

  -- buffing other people
  local castable = {}
  for _, def in ipairs(defs) do if def.others then castable[#castable + 1] = def.label end end
  if #castable > 0 then
    y = y - 6
    W.Caps(page, "Other players"):SetPoint("TOPLEFT", PAD, y); y = y - 20
    toggle(card("Buff your group", "Party and raid members in range, after your own buffs."), "group")
    toggle(card("Use the group version", "When 3 or more in one group need it and you have the reagent."), "groupSpells")
    toggle(card("Buff nearby players", "Strangers near you, while above " .. (M.db.nearbyMana or 50) .. "% mana. Needs friendly nameplates (Shift+V)."), "nearby")
  end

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

  if M.BuildDeathOptions then
    M:BuildDeathOptions(card, function(label) y = y - 6; W.Caps(page, label):SetPoint("TOPLEFT", PAD, y); y = y - 20 end, toggle)
  end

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
  if self.EnableDeath then self:EnableDeath() end
  local function soon()
    if M.pending then return end
    M.pending = true
    C_Timer.After(0.3, function() M.pending = false; M:Update() end)
  end
  R:On("UNIT_AURA", function(unit, info)
    if unit == "player" then if M.LearnFromAura then M:LearnFromAura(info) end soon()
    elseif type(unit) == "string" and not IsSecret(unit) then
      if (M.db.group and (unit:find("^party") or unit:find("^raid"))) or (M.db.nearby and unit:find("^nameplate")) then soon() end
    end
  end)
  R:On("GROUP_ROSTER_UPDATE", soon)
  R:On("NAME_PLATE_UNIT_ADDED", function() if M.db.nearby then soon() end end)
  R:On("NAME_PLATE_UNIT_REMOVED", function() if M.db.nearby then soon() end end)
  R:On("PLAYER_TARGET_CHANGED", function() if M.db.nearby then soon() end end)
  -- mana crossing the line for nearby buffing
  R:On("UNIT_POWER_UPDATE", function(unit)
    if unit ~= "player" or not M.db.nearby then return end
    if M.btn and M.btn.fading then ManaFade(M.btn) end
    local above = ManaOK()
    if above ~= M.wasAbove then M.wasAbove = above; soon() end
  end)
  -- people walk in and out of range: look again every second while it matters
  C_Timer.NewTicker(1, function()
    if InCombatLockdown() then return end
    if (M.db.group and IsInGroup()) or M.db.nearby then M:Update() end
  end)
  -- what became of a click on someone else's buff
  R:On("UI_ERROR_MESSAGE", function(_, msg) if M.watch then M:CastNews("error", msg) end end)
  R:On("UNIT_SPELLCAST_SENT", function(unit) if unit == "player" and M.watch then M:CastNews("sent") end end)
  R:On("UNIT_SPELLCAST_START", function(unit) if unit == "player" and M.watch then M:CastNews("sent") end end)
  R:On("UNIT_SPELLCAST_SUCCEEDED", function(unit) if unit == "player" and M.watch then M:CastNews("sent") end end)
  R:On("UNIT_SPELLCAST_FAILED", function(unit) if unit == "player" and M.watch then M:CastNews("error", "it failed") end end)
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
