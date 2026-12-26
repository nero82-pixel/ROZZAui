-- Buffs: missing-buff reminder with one-tap buffing. (Proc alerts and the
-- Shadow Word: Death icon are in Procs.)
--
-- Reminder: out of combat, checks your class's self buffs (armor, intellect,
-- fortitude, shields, weapon imbues...). The next one missing, or running out,
-- shows as an icon. Click it, press its key (Key Bindings > AddOns > ROZZAui),
-- or (optional) roll the mouse wheel to cast it on yourself. Then the same
-- for your party or raid (group versions when 3+ need it), and optionally
-- a friendly player you target while you're above half mana. Nothing is cast
-- without your click or key press, and nothing happens in combat: auras can't
-- be read there on Forever, and the wheel goes back to zooming the camera.
-- (Removing debuffs in combat is the cleanse grid, Cleanse.lua.)
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret

local M = R:NewModule("buffs", {
  name = "Buffs",
  icon = "buffs",
  order = 35,
  desc = "Missing buffs for you, your group and your target, plus food, flasks, oils and poisons. Cast with a click, key or the mouse wheel.",
  replaces = "BuffTap",
  defaults = {
    reminder = true, wheel = false, refreshMin = 3, pauseMounted = true, pauseResting = false,
    group = true, groupSpells = true, nearby = false, nearbyMana = 50,
    size = 44, pos = {}, off = {},
    consumables = true, consInstances = false, cons = {}, auraFor = {},
    breath = true, breathSound = true, cleansePos = {}, cleanseSize = 100,
  },
})

---------------------------------------------------------------------------
-- What to keep up, per class. spells: what to cast, best first (the first one
-- you know is used). any: buffs that count as having it (group versions too).
-- weapon = true: a main-hand weapon imbue, checked with GetWeaponEnchantInfo.
-- others = true: can go on other players (group and nearby buffing).
-- group / reagents: the group version, and what it needs in your bags.
-- refresh: seconds left that count as running out, for buffs shorter than the
-- "Refresh when under" setting. needPower: only offered when you can pay for it.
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
    { key = "shout", label = "Battle Shout", spells = { "Battle Shout" }, any = { "Battle Shout" }, off = true,
      refresh = 20, needPower = true, note = "Shows with 20 seconds left, once you have the rage." },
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

-- Every rank of the buffs that go on other players: { spell ID, level learned },
-- lowest first. From the game's own data (dev/data/show_buff_ranks.py).
M.RANKS = {
  ["Arcane Intellect"] = { { 1459, 1 }, { 1460, 14 }, { 1461, 28 }, { 10156, 42 }, { 10157, 56 } },
  ["Arcane Brilliance"] = { { 23028, 56 } },
  ["Power Word: Fortitude"] = { { 1243, 1 }, { 1244, 12 }, { 1245, 24 }, { 2791, 36 }, { 10937, 48 }, { 10938, 60 } },
  ["Prayer of Fortitude"] = { { 21562, 48 }, { 21564, 60 } },
  ["Divine Spirit"] = { { 14752, 30 }, { 14818, 40 }, { 14819, 50 }, { 27841, 60 } },
  ["Prayer of Spirit"] = { { 27681, 60 } },
  ["Shadow Protection"] = { { 976, 30 }, { 10957, 42 }, { 10958, 56 } },
  ["Prayer of Shadow Protection"] = { { 27683, 56 } },
  ["Mark of the Wild"] = { { 1126, 1 }, { 5232, 10 }, { 6756, 20 }, { 5234, 30 }, { 8907, 40 }, { 9884, 50 }, { 9885, 60 } },
  ["Gift of the Wild"] = { { 21849, 50 }, { 21850, 60 } },
  ["Blessing of Might"] = { { 19740, 4 }, { 19834, 12 }, { 19835, 22 }, { 19836, 32 }, { 19837, 42 }, { 19838, 52 }, { 25291, 60 } },
  ["Blessing of Wisdom"] = { { 19742, 14 }, { 19850, 24 }, { 19852, 34 }, { 19853, 44 }, { 19854, 54 }, { 25290, 60 } },
  ["Blessing of Kings"] = { { 20217, 20 } },
}
M.RANK_REACH = 10 -- a player can take ranks learned up to this many levels above them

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
M.SpellInfo = GetSpellInfo -- name, icon, id (Class tools uses it too)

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
    if ok and a then
      -- there, but its time is hidden: they have it
      local exp = a.expirationTime
      local left = (not IsSecret(exp) and exp and exp > 0) and (exp - GetTime()) or math.huge
      if not best or left > best then best = left end
    end
  end
  return best
end
M.AuraLeft = AuraLeft

local function WeaponLeft()
  if not GetWeaponEnchantInfo then return nil end
  local has, ms = GetWeaponEnchantInfo()
  if IsSecret(has) or not has then return nil end
  return (ms or 0) / 1000
end

-- Which buffs are on and which spell you picked are per character (two
-- paladins, one tanking: Righteous Fury on one only). Saved in ROZZAuiCharDB.
-- The first time a character loads this, it starts from the old account-wide
-- settings, so nothing changes until you change it on that character.
function M:Mine()
  local c = R.char
  if type(c) ~= "table" then return self.db end
  if type(c.buffs) ~= "table" then
    local off, pick = {}, {}
    for k, v in pairs(self.db.off or {}) do off[k] = v end
    for k, v in pairs(self.db.pick or {}) do pick[k] = v end
    c.buffs = { off = off, pick = pick }
  end
  c.buffs.off = c.buffs.off or {}
  c.buffs.pick = c.buffs.pick or {}
  return c.buffs
end

-- The spell to cast for a buff: your pick if you made one, else the first you know.
function M:SpellFor(def)
  local pick = self:Mine().pick[def.key]
  if pick and M.Known(pick) then return pick end
  for _, s in ipairs(def.spells) do if M.Known(s) then return s end end
  return nil
end

local function On(def)
  local v = M:Mine().off[def.key]
  if v == nil then return not def.off end
  return not v
end

local function Bool(v) if IsSecret(v) then return nil end return v end

-- Only false when the game clearly says you're short of rage/mana for it
local function CanPay(spell)
  local f = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
  if not f then return true end
  local ok, _, noPower = pcall(f, spell)
  return not (ok and Bool(noPower))
end

-- A short buff is on: its last seconds and your rage need a look every second
function M:Ticking()
  for _, def in ipairs(self:Defs()) do
    if (def.refresh or def.needPower) and On(def) and self:SpellFor(def) then return true end
  end
  return false
end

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
-- quick: your target, the first time: no wait, you picked them.
local function Steady(guid, ok, quick)
  if not guid or IsSecret(guid) then return ok end
  local now = GetTime()
  local s = M.seen[guid] or {}
  if quick and ok and not s.offered then s.offered = true; s.inSince = now - M.STEADY_IN end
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

-- The ranks of a spell you know: { id, level, n = rank }, lowest first
local function KnownRanks(spell)
  local all, out = M.RANKS[spell], {}
  if not all then return out end
  local top = 0
  for i, r in ipairs(all) do
    if (IsPlayerSpell and IsPlayerSpell(r[1])) or (IsSpellKnown and IsSpellKnown(r[1])) then
      out[#out + 1] = { id = r[1], level = r[2], n = i }; top = i
    end
  end
  -- the game only owns up to your highest: you trained the ones below it too
  if #out == 1 and top > 1 then
    out = {}
    for i = 1, top do out[i] = { id = all[i][1], level = all[i][2], n = i } end
  end
  return out
end

-- Which rank can this player take? Returns ok, rank. ok is false when even
-- your lowest is too high for them. rank is nil when your highest is fine (or
-- their level can't be read): that is cast by name, as for yourself.
-- M.low[guid][spell]: the game refused a rank learned at `level` on them.
M.low = {}
function M:RankFor(spell, unit, guid)
  local ranks = KnownRanks(spell)
  if #ranks == 0 then return true end
  local lvl = UnitLevel(unit)
  if type(lvl) ~= "number" or IsSecret(lvl) or lvl < 1 then lvl = nil end
  if IsSecret(guid) then guid = nil end
  local no = guid and M.low[guid] and M.low[guid][spell]
  if no and no.at ~= lvl then no = nil end -- they've levelled since
  for i = #ranks, 1, -1 do
    local r = ranks[i]
    if (not lvl or r.level <= lvl + M.RANK_REACH) and not (no and r.level >= no.level) then
      return true, i < #ranks and r or nil
    end
  end
  return false
end

-- "Target is too low level" just after a click: remember it, so the next rank
-- down is offered. Returns true if that's what the message was.
function M:TooLow(msg)
  local p = self.pressed
  if not p or IsSecret(msg) or msg ~= SPELL_FAILED_LOWLEVEL or GetTime() - p.at > 3 then return false end
  self.pressed = nil
  local cur = p.cur
  local ranks = KnownRanks(cur.spell)
  local r = cur.rank or ranks[#ranks]
  if not r then return false end
  local lvl = UnitGUID(cur.unit) == cur.guid and UnitLevel(cur.unit) or nil
  if type(lvl) ~= "number" or IsSecret(lvl) or lvl < 1 then lvl = nil end
  M.low[cur.guid] = M.low[cur.guid] or {}
  M.low[cur.guid][cur.spell] = { level = r.level, at = lvl }
  cur.refused = true
  M.tried[cur.guid] = nil -- not their doing: no wait
  if self.watch and self.watch.cur == cur then self.watch.done = true end
  R:Print(T.Hex("warn", cur.spell .. ": rank " .. r.n .. " is too high for " .. (cur.who or "them") .. ".")
    .. T.Hex("muted", r.n > 1 and " A lower one is next." or ""))
  return true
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
          local ok, rank
          if yes then ok, rank = self:RankFor(spell, m.unit, guid) end
          if ok then
            need[#need + 1] = { unit = m.unit, sub = m.sub, left = left, guid = guid, rank = rank }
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
          -- one rank for all of them; anyone too low for it: one at a time
          local fits, grank = true, nil
          for _, e in ipairs(need) do
            if e.sub == best then
              local ok, r = self:RankFor(gs, e.unit, e.guid)
              if not ok then fits = false
              elseif r and (not grank or r.level < grank.level) then grank = r end
            end
          end
          if bestN >= 3 and fits then
            for _, e in ipairs(need) do
              if e.sub == best then
                local _, icon = M.Known(gs)
                return { def = def, spell = gs, rank = grank, icon = icon, unit = e.unit, guid = e.guid,
                         who = bestN .. " in " .. (IsInRaid() and ("group " .. best) or "your party"), left = e.left }
              end
            end
          end
        end
        local e = need[1]
        local _, icon = M.Known(spell)
        return { def = def, spell = spell, rank = e.rank, icon = icon, unit = e.unit, guid = e.guid, who = UnitLabel(e.unit), left = e.left }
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

-- The friendly player you have targeted (not in your group). Only the target
-- since 0.11.7: Myles found offers to strangers by nameplate too busy.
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
  add("target")
  return out
end

-- Your target's icon must not blink. M.offer: what was last offered for this
-- target. If the game briefly won't answer, that offer is kept for a moment.
-- M.has[guid][buff]: they were seen with it (until it runs low; forgotten when
-- you change target), or you just cast it on them (5 minutes), so one later
-- look that comes back empty doesn't offer it again.
M.HOLD = 5
M.has = {}
local function Held()
  local o = M.offer
  if not o or not M.db.nearby or GetTime() - o.at > M.HOLD or not UnitExists("target") then return nil end
  local guid = UnitGUID("target")
  if not IsSecret(guid) and guid ~= o.guid then return nil end
  return o
end
local function Has(guid, key)
  local h = M.has[guid] and M.has[guid][key]
  return h and GetTime() < h.untl
end
local function Remember(guid, key, untl, cast)
  if not guid or IsSecret(guid) then return end
  M.has[guid] = M.has[guid] or {}
  M.has[guid][key] = { untl = untl, cast = cast }
end
function M:NewTarget()
  self.offer = nil
  if self.btn then self.btn.fadeFor = nil end
  for guid, list in pairs(self.has) do
    for key, h in pairs(list) do if not h.cast or GetTime() >= h.untl then list[key] = nil end end
    if not next(list) then self.has[guid] = nil end
  end
  local guid = UnitExists("target") and UnitGUID("target")
  if guid and not IsSecret(guid) then self.seen[guid] = nil end
end

function M:NextNearby(refresh)
  if not self.db.nearby then return nil end
  local enough, pct = ManaOK()
  -- once offered, mana has to fall a little further before it goes
  if not enough and not (M.offer and pct and pct >= (self.db.nearbyMana or 50) - 5) then
    M.offer = nil; M.why = "mana below the line"; return nil
  end
  local units = Nearby()
  if #units == 0 then return nil end
  for _, u in ipairs(units) do
    local guid = UnitGUID(u)
    if IsSecret(guid) then M.why = "can't identify your target"; return Held()
    elseif Skipped(guid) then M.why = "target skipped (didn't take it)"
    else
      -- the buffs they're missing, and whether any of them reaches: one range
      -- answer per person, so different spells can't flip it every second
      local due, reach, why, low = {}, false, nil, false
      for _, def in ipairs(self:Defs()) do
        local spell = def.others and On(def) and self:SpellFor(def)
        if spell then
          local yes, left = Needs(def, u, refresh)
          if left and not yes then Remember(guid, def.key, GetTime() + left - refresh) end
          if yes and not left and Has(guid, def.key) then yes = false end
          local fits, rank
          if yes then fits, rank = self:RankFor(spell, u, guid); low = low or not fits end
          if fits then
            due[#due + 1] = { def = def, spell = spell, rank = rank, left = left }
            local ok, r = Reachable(u, spell, true)
            if ok then reach = true else why = why or r end
          end
        end
      end
      if #due == 0 then M.offer = nil; M.why = low and "target is too low level" or "target has every buff"
      elseif not Steady(guid, reach, true) then
        M.offer = nil; M.why = "target " .. (reach and "just came in range" or (why or "out of range"))
      else
        local d = due[1]
        local _, icon = M.Known(d.spell)
        M.offer = { def = d.def, spell = d.spell, rank = d.rank, icon = icon, unit = u, guid = guid, who = UnitLabel(u), left = d.left, nearby = true, at = GetTime() }
        return M.offer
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
    or ("hidden, so the game fades the nearby button below " .. (self.db.nearbyMana or 50) .. "%, checked once per target (UnitPower" .. kind(UnitPower("player", 0)) .. ", max " .. kind(UnitPowerMax("player", 0))
      .. ", percent " .. (UnitPowerPercent and kind((select(2, pcall(UnitPowerPercent, "player", 0)))) or "none") .. ")")))
  if InCombatLockdown() then say("in combat: nothing until it ends") end
  if self.db.pauseMounted and (IsMounted() or UnitOnTaxi("player")) then say("mounted: paused (Buffs page > Pause while mounted)") end
  if self.db.pauseResting and IsResting() then say("resting: paused (Buffs page > Pause in cities and inns)") end
  if not self.db.reminder then say("the reminder is OFF (Buffs page > Show the reminder)") end
  local first = self:Next()
  if first and not first.nearby then say("first up: " .. first.spell .. (first.who and (" for " .. first.who) or "") .. " (yours and your group's come first)") end
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then say("auras are hidden right now") end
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
        local fits, rank = self:RankFor(spell, u, guid)
        local lvl = UnitLevel(u)
        local r = IsSecret(guid) and "can't identify them"
          or Skipped(guid) and "skipped (didn't take it)"
          or not ok and reason
          or not yes and ("already has " .. def.label)
          or not fits and ("too low level for " .. spell)
          or ("would get " .. spell .. (rank and (" rank " .. rank.n) or ", your highest rank"))
        r = r .. " (level " .. (IsSecret(lvl) and "hidden" or tostring(lvl)) .. ")"
        say("  " .. UnitLabel(u) .. ": " .. r)
      end
    end
  end
  if #units == 0 and #why == 0 then say("  no one targeted") end
  if #M.log > 0 then
    say("the icon lately (seconds ago):")
    for i = math.max(1, #M.log - 19), #M.log do say(("  %.0f: %s"):format(GetTime() - M.log[i][1], M.log[i][2])) end
  end
  for _, s in ipairs(out) do R:Print(s) end
  return out
end

-- the last times the button came or went, for buffcheck
M.log = {}
function M:Note(s)
  self.log[#self.log + 1] = { GetTime(), s }
  if #self.log > 40 then table.remove(self.log, 1) end
end

-- The next buff to cast, or nil: { def, spell, icon, left, unit, who, nearby }
function M:Next()
  M.why = nil
  if InCombatLockdown() or UnitIsDeadOrGhost("player") then M.why = "combat or dead"; return nil end
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then M.why = "auras hidden by the game"; return Held() end
  if self.db.pauseMounted and (IsMounted() or UnitOnTaxi("player")) then M.why = "mounted"; return nil end
  if self.db.pauseResting and IsResting() then M.why = "resting"; return nil end
  local refresh = (self.db.refreshMin or 3) * 60
  for _, def in ipairs(self:Defs()) do
    if On(def) then
      local spell = self:SpellFor(def)
      if spell then
        local left
        if def.weapon then left = WeaponLeft() else left = AuraLeft(def.any) end
        local missing = not left
        local low = left and left ~= math.huge and not def.noTimer and left < math.min(refresh, def.refresh or refresh)
        if (missing or low) and (not def.needPower or CanPay(spell)) then
          local _, icon = M.Known(spell)
          return { def = def, spell = spell, icon = icon, left = left }
        end
      end
    end
  end
  local g = self.db.group and self:NextGroup(refresh)
  if g then return g end
  -- your target before food and items: they may walk off, the food won't
  local n = self:NextNearby(refresh)
  if n then return n end
  return self.NextConsumable and self:NextConsumable(refresh) or nil
end

-- After a click that should buff someone else, say in chat what happened:
-- the game's error, or that no cast started at all.
local function Text(v)
  if v == nil or IsSecret(v) then return nil end
  local ok, s = pcall(tostring, v)
  return ok and s or nil
end
function M:WatchCast(cur)
  local w = { spell = cur.spell, who = cur.who or "them", unit = cur.unit, cur = cur }
  self.watch = w
  R:After(1.5, function()
    if self.watch ~= w then return end
    self.watch = nil
    if not w.done then
      R:Print(T.Hex("warn", w.spell .. " on " .. w.who .. ": the click didn't start a cast, and the game gave no error.")
        .. T.Hex("muted", " (unit " .. w.unit .. ")"))
    end
  end)
end
-- It went off: they have it now, whatever the next look says
function M:CastLanded(id)
  local cur = self.watch and self.watch.cur
  if not (cur and cur.nearby and cur.def) then return end
  if id and not IsSecret(id) then
    local name = GetSpellInfo(id)
    if name and not IsSecret(name) and name ~= cur.spell then return end
  end
  Remember(cur.guid, cur.def.key, GetTime() + 300, true)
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
R:Movable("buffs", { label = "Buff reminder", module = "buffs", shift = true, at = { "CENTER", 0, -170 },
  db = function() return M.db, "pos" end, on = function() return M.db.reminder end })

function M:BuildButton()
  if self.btn then return end
  local b = CreateFrame("Button", "ROZZAuiBuffButton", UIParent, "SecureActionButtonTemplate")
  b:SetSize(self.db.size, self.db.size)
  -- act on the release, whatever the "cast on key down" setting (Forever
  -- quietly skips secure buttons set up any other way)
  b:RegisterForClicks("LeftButtonUp")
  b:SetAttribute("useOnKeyDown", false)
  b:SetAttribute("unit", "player")
  b.ring = W.IconFrame(b)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.label = W.Text(b, "", 11, "text", "bold", "CENTER")
  b.label:SetPoint("TOP", b, "BOTTOM", 0, -7)
  b.sub = W.Text(b, "", 10, "muted", "regular", "CENTER")
  b.sub:SetPoint("TOP", b.label, "BOTTOM", 0, -1)
  b:SetScript("OnEnter", function(s)
    if not s.cur then return end
    W.Tip(s, s.cur.spell .. (s.cur.rank and (" (rank " .. s.cur.rank.n .. ")") or ""), {
      s.cur.left and ("Runs out in " .. SecondsToTime(math.max(0, s.cur.left))) or "Missing",
      T.Hex("muted", s.cur.item and (s.cur.slot and ("Click to put it on your " .. (s.cur.slot == 16 and "main" or "off") .. "-hand weapon.") or "Click to use it.")
        or s.cur.unit and ("Click to cast it on " .. (s.cur.who or "them") .. (s.cur.nearby and " (nearby, not in your group)." or "."))
        or "Click to cast it on yourself."),
      T.Hex("muted", "Shift-drag to move."),
    }, "ANCHOR_RIGHT")
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- the game can refuse during the click itself, before `after` runs
  local function before(s)
    local cur = s.cur or (s == M.wheelBtn and M.btn.cur)
    M.pressed = type(cur) == "table" and cur.guid and { cur = cur, at = GetTime() } or nil
  end
  b:HookScript("PreClick", before)
  local function after(s)
    local cur = s.cur or (s == M.wheelBtn and M.btn.cur)
    if M.WatchUse then M:WatchUse(cur) end
    local refused = cur and cur.refused
    if cur and cur.unit and cur.unit ~= "player" and not refused then M:WatchCast(cur) end
    if refused then M.offer = nil
    elseif cur and cur.guid then
      M.offer = nil
      local t = M.tried[cur.guid] or { n = 0 }
      t.n, t.at = t.n + 1, GetTime()
      M.tried[cur.guid] = t
    end
    R:After(0.6, function() M:Update() end)
    R:After(11, function() M:Update() end) -- food: Well Fed shows after eating
  end
  b:HookScript("PostClick", after)
  -- hidden in combat by the game itself (secure), shown again after
  b:HookScript("OnHide", function(s) if s.cur then M:Note("out of sight (combat started, or the UI was hidden)") end end)
  b:HookScript("OnShow", function(s) if s.cur then M:Note("back in sight") end end)
  RegisterStateDriver(b, "visibility", "[combat] hide; show")
  self.btn = b
  R.Move.Attach("buffs", b)
  b:SetAlpha(0); b:EnableMouse(false) -- until something is due

  -- The mouse wheel has no "release", so a wheel binding only ever sends a
  -- key-down click, which the reminder button (acting on release) ignores.
  -- The wheel gets its own invisible button that acts on the press.
  local wb = CreateFrame("Button", "ROZZAuiBuffWheel", UIParent, "SecureActionButtonTemplate")
  wb:SetSize(1, 1); wb:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
  wb:SetAlpha(0); wb:EnableMouse(false)
  wb:RegisterForClicks("AnyDown")
  wb:SetAttribute("useOnKeyDown", true)
  wb:SetAttribute("unit", "player")
  wb:HookScript("PreClick", before)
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

function M:Update()
  if not self.btn or InCombatLockdown() then return end
  local cur = self.db.reminder and self:Next() or nil
  local b, wb = self.btn, self.wheelBtn
  -- /rozza debug: say when the button comes and goes, and why
  local name = cur and (cur.spell .. (cur.rank and (" (rank " .. cur.rank.n .. ")") or ""))
  local said = cur and (name .. (cur.who and (" for " .. cur.who) or "")) or nil
  if said ~= self.lastSaid then
    R:Debug("buff button: " .. (said and ("shows " .. said) or ("hides (" .. (M.why or "nothing due") .. ")")))
    self.lastSaid = said
    self:Note(said and ("shows " .. said) or ("hides (" .. (M.why or "nothing due") .. ")"))
  end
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
      set("spell", cur.rank and cur.rank.id or cur.spell) -- by name = your highest rank
      set("macrotext", nil)
      set("item", nil)
      set("target-slot", nil)
      set("unit", cur.unit or "player")
    end
    b.icon:SetTexture(cur.icon)
    b.label:SetText(name)
    local state = cur.left and ("refresh, " .. SecondsToTime(math.max(0, cur.left), true)) or "missing"
    if cur.item and cur.count and cur.count <= 3 then state = state .. T.Hex("warn", ", " .. cur.count .. " left") end
    if cur.unit then
      state = (cur.nearby and T.Hex("muted", "nearby  ") or "") .. T.Hex("text", cur.who or "") .. T.Hex("muted", ", " .. state)
    end
    b.sub:SetText(state)
    -- yours and your group's: bright frame; someone nearby: dull
    local shine = cur.nearby and 0.55 or 1
    if b.shine ~= shine then b.ring:Color(shine, shine, shine); b.shine = shine end
    b:EnableMouse(true)
    -- nearby with hidden mana: shown or faded by the game's mana curve, and
    -- the wheel stays off so you can't cast blind while it's faded. One look
    -- per target: looking again each second made it blink on the line.
    local same = cur.nearby and b.fadeFor ~= nil and b.fadeFor == cur.guid
    local blind = cur.nearby and (same or not ManaPct())
    if not same then
      b:SetAlpha(1)
      b.fading = blind and ManaFade(b) or false
      b.fadeFor = blind and cur.guid or nil
      if blind then self:Note("mana hidden: the game shows or fades it by your mana line") end
    end
    if self.db.wheel and not cur.item and not blind then -- consumables: click (or key) only, never the wheel
      SetOverrideBindingClick(self.wheelOwner, true, "MOUSEWHEELUP", "ROZZAuiBuffWheel", "LeftButton")
      SetOverrideBindingClick(self.wheelOwner, true, "MOUSEWHEELDOWN", "ROZZAuiBuffWheel", "LeftButton")
    end
  else
    set("type", nil)
    b.fadeFor = nil
    b:SetAlpha(0); b:EnableMouse(false)
  end
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(outer)
  local scroll, page = W.Page(outer)
  local L = W.Cards(page, { db = function() return M.db end, after = function() M:Update() end })
  local card, toggle, caps = L.card, L.toggle, L.caps
  L.head("Buffs", "Out of combat, the next buff that's due shows as an icon: yours first, then your group's. Click it, press its key or roll the wheel to cast it.", 60)

  -- your class's buffs
  caps("Your buffs (this character)")
  local defs = self:Defs()
  if #defs == 0 then
    local t = W.Text(page, "Nothing to keep up for your class yet.", 11, "muted"); t:SetPoint("TOPLEFT", 22, L.y); L.y = L.y - 26
  end
  for _, def in ipairs(defs) do
    local known = {}
    for _, s in ipairs(def.spells) do if M.Known(s) then table.insert(known, s) end end
    local row = card(def.label, #known > 0 and (def.note or table.concat(known, ", ")) or "Not learned yet")
    W.Toggle(row, function()
      local v = M:Mine().off[def.key]; if v == nil then return not def.off end; return not v
    end, function(v) M:Mine().off[def.key] = not v; M:Update() end):SetPoint("RIGHT", -12, 0)
    if def.choose and #known > 1 then
      -- pick which one: cycles through what you know
      local b
      b = W.Button(row, "", "secondary", function()
        local cur = M:SpellFor(def)
        local idx = 1
        for i, s in ipairs(known) do if s == cur then idx = i end end
        local mine = M:Mine()
        mine.pick[def.key] = known[idx % #known + 1]
        b:SetLabel(mine.pick[def.key]); M:Update()
      end, 150)
      b:SetLabel(M:SpellFor(def) or known[1]); b:SetHeight(24)
      b:SetPoint("RIGHT", -64, 0)
    end
  end
  L.y = L.y - 6

  -- buffing other people
  local castable = {}
  for _, def in ipairs(defs) do if def.others then castable[#castable + 1] = def.label end end
  if #castable > 0 then
    caps("Other players")
    toggle(card("Buff your group", "Party and raid members in range, after your own buffs. Lower levels get a rank they can take."), "group")
    toggle(card("Use the group version", "When 3 or more in one group need it and you have the reagent."), "groupSpells")
    toggle(card("Buff your target", "A friendly player you target who isn't in your group, before food and items, while above " .. (M.db.nearbyMana or 50) .. "% mana."), "nearby")
  end

  if M.BuildCleanseOptions then M:BuildCleanseOptions(L) end
  if M.BuildConsumables then M:BuildConsumables(card, caps) end
  if M.BuildBreathOptions then M:BuildBreathOptions(card, caps, toggle) end
  caps("Reminder")
  toggle(card("Show the reminder", "The icon for the next missing buff. Shift-drag it to move it."), "reminder")
  L.stepper(card("Refresh when under", "A buff with less time than this left counts as missing."), { 1, 2, 3, 5, 10 },
    function() return M.db.refreshMin or 3 end, function(v) M.db.refreshMin = v; M:Update() end, function(v) return v .. " min" end)
  toggle(card("Buff with the mouse wheel", "While a class buff is due, rolling the wheel casts it. Consumables are click only. Back to zooming once you're buffed, and always in combat."), "wheel")
  toggle(card("Pause while mounted", "Also on flight paths."), "pauseMounted")
  toggle(card("Pause in cities and inns", "No reminders while resting."), "pauseResting")

  local note = W.Text(page, "Key binding: Options > Key Bindings > AddOns > ROZZAui > Cast next buff.", 11, "muted")
  note:SetPoint("TOPLEFT", 22, L.y - 6)
  scroll:SetContentHeight(-L.y + 40)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self:BuildButton()
  if self.EnableBreath then self:EnableBreath() end
  if self.EnableCleanse then self:EnableCleanse() end
  local function soon()
    if M.pending then return end
    M.pending = true
    R:After(0.3, function() M.pending = false; M:Update() end)
  end
  R:OnUnit("player", "UNIT_AURA", function(_, info) if M.LearnFromAura then M:LearnFromAura(info) end soon() end)
  R:OnUnit("target", "UNIT_AURA", function() if M.db.nearby then soon() end end)
  -- (a raid is looked over every second below; no need to hear of each buff)
  for i = 1, 4 do R:OnUnit("party" .. i, "UNIT_AURA", function() if M.db.group then soon() end end) end
  R:On("GROUP_ROSTER_UPDATE", soon)
  R:On("PLAYER_TARGET_CHANGED", function() M:NewTarget(); if M.db.nearby then soon() end end)
  -- mana crossing the line for nearby buffing
  R:OnUnit("player", "UNIT_POWER_UPDATE", function()
    if not M.db.nearby then return end
    local above = ManaOK()
    if above ~= M.wasAbove then M.wasAbove = above; soon() end
  end)
  -- people walk in and out of range: look again every second while it matters
  R:Every(1, function()
    if InCombatLockdown() then return end
    if (M.db.group and IsInGroup()) or M.db.nearby or M:Ticking() then M:Update() end
  end)
  -- what became of a click on someone else's buff
  R:On("UI_ERROR_MESSAGE", function(_, msg)
    if not M:TooLow(msg) and M.watch then M:CastNews("error", msg) end
    if M.ConsumableError then M:ConsumableError(msg) end
  end)
  R:OnUnit("player", "UNIT_SPELLCAST_SENT", function() if M.watch then M:CastNews("sent") end end)
  R:OnUnit("player", "UNIT_SPELLCAST_START", function() if M.watch then M:CastNews("sent") end end)
  R:OnUnit("player", "UNIT_SPELLCAST_SUCCEEDED", function(_, _, id) if M.watch then M:CastLanded(id); M:CastNews("sent") end end)
  R:OnUnit("player", "UNIT_SPELLCAST_FAILED", function() if M.watch then M:CastNews("error", "it failed") end end)
  R:On("BAG_UPDATE_DELAYED", soon)
  R:On("ZONE_CHANGED_NEW_AREA", soon)
  R:On("PLAYER_REGEN_ENABLED", soon)
  R:On("PLAYER_ENTERING_WORLD", soon)
  R:On("SPELLS_CHANGED", soon)
  R:OnUnit("player", "UNIT_INVENTORY_CHANGED", soon)
  R:On("PLAYER_MOUNT_DISPLAY_CHANGED", soon)
  R:On("PLAYER_UPDATE_RESTING", soon)
  R:On("PLAYER_ALIVE", soon); R:On("PLAYER_UNGHOST", soon)
  -- timers run down without an aura event: look again every 20 seconds
  R:Every(20, function() if not InCombatLockdown() then M:Update() end end)
  soon()

  R:Overlaps({ "BuffTap" }, "ROZZAui Buffs covers its reminders; disable it if you see doubles.")
end
