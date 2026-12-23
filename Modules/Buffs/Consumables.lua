-- Buffs: consumables. You pick an item from your bags for each slot; when its
-- effect has worn off (or is running low), the buff reminder offers it next,
-- with the same click, key or mouse wheel. Nothing is used without your input.
--
-- How a buff is recognised:
--   food      the "Well Fed" buff
--   elixirs   at first the buff named like the item's use effect; the first
--             time you use it through the reminder, the buff it really gives
--             is learned (Elixir of Fortitude gives "Health II", for example)
--   weapons   the main- or off-hand temporary enchant (oils, stones, poisons)
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.buffs

M.CONS = {
  { key = "food", label = "Food buff", kind = "food" },
  { key = "elixir1", label = "Elixir or flask", kind = "elixir" },
  { key = "elixir2", label = "Second elixir", kind = "elixir" },
  { key = "mh", label = "Main hand: oil, stone or poison", kind = "weapon", slot = 16 },
  { key = "oh", label = "Off hand: oil, stone or poison", kind = "weapon", slot = 17 },
}

local FOOD_SPELLS = { ["Food"] = true, ["Refreshment"] = true, ["Food & Drink"] = true }
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount

local function cdb()
  M.db.cons = M.db.cons or {}
  M.db.auraFor = M.db.auraFor or {}
  return M.db.cons
end

local function ItemName(id) return (GetItemInfo(id)) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("Item " .. id) end
local function ItemIcon(id) return select(5, GetItemInfoInstant(id)) or 134400 end

-- What kind of consumable an item looks like: "food" | "elixir" | "weapon" | nil
function M.ConsKind(id)
  local _, _, subType, _, _, classID = GetItemInfoInstant(id)
  if classID ~= 0 then return nil end
  local name = ItemName(id)
  local spell = GetItemSpell(id)
  if IsSecret(spell) then return nil end
  if spell and FOOD_SPELLS[spell] then return "food" end
  local st = (not IsSecret(subType) and subType) or ""
  if name:find("Oil$") or name:find("Stone$") or name:find("Poison") or st:find("Enhancement") then return "weapon" end
  if name:find("Elixir") or name:find("Flask") or st:find("Elixir") or st:find("Flask") then return "elixir" end
  if st:find("Food") then return "food" end
  if spell and not name:find("Potion") and not st:find("Potion") and not st:find("Bandage") then return "elixir" end
  return nil
end

-- Consumables in your bags, matching kind first: { id, count, kind }
function M:BagConsumables(kind)
  local seen, out = {}, {}
  local last = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4)
  for bag = 0, last do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      local id = info and info.itemID
      if id and not IsSecret(id) and not seen[id] then
        seen[id] = true
        local k = M.ConsKind(id)
        if k then table.insert(out, { id = id, count = GetItemCount(id) or 0, kind = k }) end
      end
    end
  end
  table.sort(out, function(a, b)
    if (a.kind == kind) ~= (b.kind == kind) then return a.kind == kind end
    return ItemName(a.id) < ItemName(b.id)
  end)
  return out
end

-- Buff names that mean this item's effect is up
local function AuraNames(id)
  local learned = M.db.auraFor[id]
  if learned then return { learned } end
  local spell = GetItemSpell(id)
  if spell and not IsSecret(spell) then return { spell } end
  return { ItemName(id) }
end

local function HasOffhandWeapon()
  local id = GetInventoryItemID("player", 17)
  if not id or IsSecret(id) then return false end
  local _, _, _, _, _, classID = GetItemInfoInstant(id)
  return classID == 2
end

local function WeaponLeft(slot)
  if not GetWeaponEnchantInfo then return nil end
  local hasMain, mainMs, _, _, hasOff, offMs = GetWeaponEnchantInfo()
  if slot == 16 then
    if IsSecret(hasMain) or not hasMain then return nil end
    return (mainMs or 0) / 1000
  end
  if IsSecret(hasOff) or not hasOff then return nil end
  return (offMs or 0) / 1000
end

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

local function WhereOK()
  if not M.db.consInstances then return true end
  local inInstance, kind = IsInInstance()
  return inInstance and (kind == "party" or kind == "raid")
end

---------------------------------------------------------------------------
-- Refused: "A more powerful spell is already active" (Arcane Intellect against
-- Elixir of Wisdom). Which buff is in the way isn't said, so the reminder for
-- that item waits until any long buff you had at that moment has ended.
-- R.char.refused[item] = { names = {...}, till = time() when none could be read }
---------------------------------------------------------------------------
local LONG = 60 -- shorter buffs (procs) come and go, and aren't what's in the way

local function LongBuffs()
  local out = {}
  if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return out end
  for i = 1, 60 do
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
    if not ok or not a then break end
    if not IsSecret(a.name) and a.name and not IsSecret(a.duration) and ((a.duration or 0) == 0 or a.duration >= LONG) then
      out[#out + 1] = a.name
    end
  end
  return out
end

function M:Refused(id)
  local r = R.char.refused and R.char.refused[id]
  if not r then return false end
  if M.breathQuiet then return true end -- buffs can read as missing around a loading screen
  local over = r.till and time() >= r.till
  for _, n in ipairs(r.names) do if not AuraLeft({ n }) then over = true end end
  if over then R.char.refused[id] = nil end
  return not over
end

local function Refuse(id)
  M.used, M.learn, M.bounced = nil, nil, nil
  local names = LongBuffs()
  R.char.refused = R.char.refused or {}
  R.char.refused[id] = { names = names, till = #names == 0 and time() + 600 or nil }
  R:Print(ItemName(id) .. ": a stronger buff is already on you. Its reminder waits until one of your buffs ends.")
  M:Update()
end

-- Any red error text. It can come just before or a moment after the click is handled
function M:ConsumableError(msg)
  if type(msg) ~= "string" or IsSecret(msg) then return end
  if msg ~= SPELL_FAILED_AURA_BOUNCED and msg ~= "A more powerful spell is already active" then return end
  if self.used and GetTime() - self.used.at < 3 then Refuse(self.used.id) else self.bounced = GetTime() end
end

-- The next consumable to use, or nil: { item, slot, def, left, count, icon, spell }
function M:NextConsumable(refresh)
  if not M.db.consumables or not WhereOK() then return nil end
  local picks = cdb()
  for _, def in ipairs(M.CONS) do
    local id = picks[def.key]
    local count = id and (GetItemCount(id) or 0) or 0
    if id and count > 0 and not (def.key == "oh" and not HasOffhandWeapon()) and not self:Refused(id) then
      local left
      if def.kind == "food" then left = AuraLeft({ "Well Fed" })
      elseif def.kind == "weapon" then left = WeaponLeft(def.slot)
      else left = AuraLeft(AuraNames(id)) end
      local low = left and left ~= math.huge and left < refresh
      if not left or low then
        return { item = id, slot = def.kind == "weapon" and def.slot or nil, def = def, left = left,
                 count = count, icon = ItemIcon(id), spell = ItemName(id) }
      end
    end
  end
  return nil
end

-- Learn which buff an elixir really gives: the first long buff that appears
-- within a few seconds of using it through the reminder.
function M:WatchUse(cur)
  self.used = nil
  if cur and cur.item and cur.def and cur.def.kind == "elixir" then
    if self.bounced and GetTime() - self.bounced < 0.3 then return Refuse(cur.item) end
    self.used = { id = cur.item, at = GetTime() }
  end
  if cur and cur.item and cur.def and cur.def.kind == "elixir" and not M.db.auraFor[cur.item] then
    self.learn = { id = cur.item, at = GetTime() }
  end
end

function M:LearnFromAura(info)
  local l = self.learn
  if not l or GetTime() - l.at > 4 then self.learn = nil return end
  if not info or IsSecret(info) or not info.addedAuras or IsSecret(info.addedAuras) then return end
  for _, a in ipairs(info.addedAuras) do
    if not IsSecret(a.isHelpful) and a.isHelpful and not IsSecret(a.duration) and (a.duration or 0) >= 60
       and not IsSecret(a.name) and a.name then
      M.db.auraFor[l.id] = a.name
      self.learn = nil
      return
    end
  end
end

---------------------------------------------------------------------------
-- Options: the consumables section of the Buffs page
---------------------------------------------------------------------------
function M:Picker(anchor, def, onPick)
  local p = self.picker
  if not p then
    p = W.Frame(UIParent, 310, 330, "bg", "line")
    p:SetFrameStrata("DIALOG"); p:SetClampedToScreen(true); p:EnableMouse(true)
    p.title = W.Text(p, "", 16, "goldSoft", "title"); p.title:SetPoint("TOPLEFT", 16, -13)
    local x = W.IconButton(p, "close", 24, function() p:Hide() end, "Close"); x:SetPoint("TOPRIGHT", -10, -9)
    p.empty = W.Text(p, "No consumables in your bags.", 11, "muted"); p.empty:SetPoint("TOP", 0, -60)
    p.list = W.List(p, 30, function(row)
      row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 8, 0)
      row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      row.count = W.Text(row, "", 11, "muted", "regular", "RIGHT"); row.count:SetPoint("RIGHT", -8, 0)
      row.name = W.Text(row, "", 12, "text"); row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0); row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
      row:SetScript("OnClick", function(self) if self.item and p.onPick then p.onPick(self.item.id); p:Hide() end end)
      row:SetScript("OnEnter", function(self) if self.item then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetItemByID(self.item.id); GameTooltip:Show() end end)
      row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end, function(row, e)
      row.icon:SetTexture(ItemIcon(e.id))
      row.name:SetText(ItemName(e.id) .. (e.kind ~= p.kind and T.Hex("dim", "  (" .. e.kind .. ")") or ""))
      row.count:SetText("x" .. e.count)
    end)
    p.list:SetPoint("TOPLEFT", 11, -38); p.list:SetPoint("BOTTOMRIGHT", -11, 12)
    self.picker = p
  end
  p.kind, p.onPick = def.kind, onPick
  p.title:SetText(def.label)
  local items = self:BagConsumables(def.kind)
  p.list:SetItems(items)
  p.empty:SetShown(#items == 0)
  p:ClearAllPoints(); p:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
  p:Show()
end

-- Adds the consumables cards to the Buffs page (card and caps place things
-- and move the page's cursor down).
function M:BuildConsumables(card, caps)
  caps("Consumables")
  local r = card("Remind me about consumables", "Your picks below join the reminder once their effect wears off.")
  W.Toggle(r, function() return M.db.consumables end, function(v) M.db.consumables = v; M:Update() end):SetPoint("RIGHT", -12, 0)
  local r2 = card("Only in dungeons and raids", "Off: everywhere.")
  W.Toggle(r2, function() return M.db.consInstances end, function(v) M.db.consInstances = v; M:Update() end):SetPoint("RIGHT", -12, 0)

  for _, def in ipairs(M.CONS) do
    local row = card(def.label, "")
    local line = W.Text(row, "", 11, "muted"); line:SetPoint("TOPLEFT", 12, -28); line:SetPoint("RIGHT", -170, 0)
    local function paint()
      local id = cdb()[def.key]
      if id then
        local n = GetItemCount(id) or 0
        line:SetText("|T" .. ItemIcon(id) .. ":14:14:0:0|t " .. ItemName(id) .. T.Hex(n > 0 and "muted" or "loss", "  x" .. n)
          .. (M:Refused(id) and T.Hex("warn", "  waiting: a stronger buff is up") or ""))
      else
        line:SetText(T.Hex("dim", "Nothing picked"))
      end
    end
    local clear = W.Button(row, "Clear", "secondary", function() cdb()[def.key] = nil; paint(); M:Update() end, 60)
    clear:SetHeight(24); clear:SetPoint("RIGHT", -12, 0)
    local pick
    pick = W.Button(row, "Pick", "primary", function()
      M:Picker(pick, def, function(id)
        cdb()[def.key] = id
        if R.char.refused then R.char.refused[id] = nil end -- picked again: offer it again
        paint(); M:Update() end)
    end, 70)
    pick:SetHeight(24); pick:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    row:SetScript("OnShow", paint)
    paint()
  end
end
