-- Bags: container IDs, scanning, categories and the per-character inventory store.
local _, R = ...
local D = {}
R.BagData = D

local GetInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

---------------------------------------------------------------------------
-- Container IDs (Forever: -1 is the keyring, the bank is tab bags after the bags)
---------------------------------------------------------------------------
local BI = Enum and Enum.BagIndex or {}
D.BACKPACK = BI.Backpack or BACKPACK_CONTAINER or 0
local NUM_BAGS = NUM_BAG_SLOTS or 4

D.BAGS = {}
for bag = D.BACKPACK, NUM_BAGS do table.insert(D.BAGS, bag) end
if BI.ReagentBag and (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0) > NUM_BAGS then table.insert(D.BAGS, BI.ReagentBag) end

D.BANK = {}
do
  local newBank = C_Bank and BI.Characterbanktab and true
  if not newBank and BANK_CONTAINER then table.insert(D.BANK, BANK_CONTAINER) end
  local count = (newBank and Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumCharacterBankSlots)
    or NUM_BANKBAGSLOTS or 6
  local offset = ITEM_INVENTORY_BANK_BAG_OFFSET or (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAGS)
  for i = 1, count do table.insert(D.BANK, offset + i) end
end

local isBank = {}
for _, b in ipairs(D.BANK) do isBank[b] = true end
function D.IsBankBag(bag) return isBank[bag] == true end

---------------------------------------------------------------------------
-- Categories
---------------------------------------------------------------------------
D.CATEGORIES = { "Gear", "Consumables", "Trade Goods", "Quest", "Other", "Junk" }
D.CAT_ORDER = {}
for i, c in ipairs(D.CATEGORIES) do D.CAT_ORDER[c] = i end

local IC = Enum and Enum.ItemClass or {}
local CONSUMABLE, WEAPON, ARMOR, REAGENT, TRADE, GEM, QUEST, RECIPE =
  IC.Consumable or 0, IC.Weapon or 2, IC.Armor or 4, IC.Reagent or 5, IC.Tradegoods or 7, IC.Gem or 3, IC.Questitem or 12, IC.Recipe or 9

function D.Category(itemID, quality, isQuest)
  if quality == 0 then return "Junk" end
  local _, _, _, equipLoc, _, classID = GetInfoInstant(itemID)
  if isQuest or classID == QUEST then return "Quest" end
  if (classID == WEAPON or classID == ARMOR) and equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" then return "Gear" end
  if classID == CONSUMABLE then return "Consumables" end
  if classID == TRADE or classID == REAGENT or classID == GEM or classID == RECIPE then return "Trade Goods" end
  return "Other"
end

function D.SortKey(itemID)
  local _, _, _, _, _, classID, subclassID = GetInfoInstant(itemID)
  return (classID or 99) * 100 + (subclassID or 0)
end

local function NameFromLink(link)
  return link and link:match("%[(.-)%]") or ""
end
D.NameFromLink = NameFromLink

---------------------------------------------------------------------------
-- Live scan
-- Returns entries { bag, slot, id, count, link, q, name, cat, locked } and
-- free = { {bag, slot}, ... }, total slots
---------------------------------------------------------------------------
function D.Scan(bags)
  local items, free, total = {}, {}, 0
  for _, bag in ipairs(bags) do
    local n = C_Container.GetContainerNumSlots(bag) or 0
    total = total + n
    for slot = 1, n do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        local quest = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
        local isQuest = quest and (quest.isQuestItem or quest.questID) and true or false
        local e = {
          bag = bag, slot = slot, id = info.itemID, count = info.stackCount or 1,
          link = info.hyperlink, q = info.quality, locked = info.isLocked, icon = info.iconFileID,
        }
        e.name = NameFromLink(e.link)
        e.cat = D.Category(e.id, e.q, isQuest)
        table.insert(items, e)
      else
        table.insert(free, { bag, slot })
      end
    end
  end
  return items, free, total
end

---------------------------------------------------------------------------
-- Saved inventory per character (account wide)
-- Forever characters have a first name and a surname, and GetRealmName()
-- can come back empty, so characters are filed under their full name and
-- grouped by the server number in their GUID ("Player-6925-...").
---------------------------------------------------------------------------
local function TwoWords(v, first)
  if type(v) ~= "string" then return nil end
  local a, b = v:match("^(%S+) (%S+)$")
  if a and b and (not first or a == first) and not b:find("[,%.%-]") then return v end
end

local fullName
function D.Me()
  if fullName then return fullName end
  local first = UnitName("player")
  if type(first) ~= "string" or first == "" then return "?" end
  local found
  if C_PlayerInfo then
    for _, fn in ipairs({ "GetPlayerFullName", "GetFullName", "GetPlayerName" }) do
      if not found and type(C_PlayerInfo[fn]) == "function" then
        local ok, v = pcall(C_PlayerInfo[fn], "player")
        if ok then found = TwoWords(v, first) end
      end
    end
  end
  for _, fname in ipairs({ "UnitFullName", "GetUnitName", "UnitPVPName" }) do
    local fn = _G[fname]
    if not found and type(fn) == "function" then
      local ok, v = pcall(fn, "player", false)
      if ok then found = TwoWords(v, first) end
    end
  end
  fullName = found or first
  return fullName
end

local groupKey
local function GroupKey()
  if groupKey then return groupKey end
  local guid = UnitGUID and UnitGUID("player")
  local server = type(guid) == "string" and guid:match("^Player%-(%d+)%-")
  if server then groupKey = "S" .. server; return groupKey end
  local r = GetRealmName and GetRealmName()
  return (type(r) == "string" and r ~= "") and r or "Forever"
end

D.GroupKey = GroupKey

local function store()
  local db = R.modules.bags.db
  local key = GroupKey()
  db.chars[key] = db.chars[key] or {}
  local chars = db.chars[key]
  -- 0.3 filed characters under the realm name (often empty) and first name only: fold those in once
  if not db.migratedNames and key:sub(1, 1) == "S" then
    db.migratedNames = true
    for k, bucket in pairs(db.chars) do
      if k ~= key and type(bucket) == "table" and not k:match("^S%d+$") then
        for name, rec in pairs(bucket) do if chars[name] == nil then chars[name] = rec end end
        db.chars[k] = nil
      end
    end
  end
  -- this character's old first-name-only record
  local me, first = D.Me(), UnitName("player")
  if me ~= first and first and chars[first] and not chars[me] then
    chars[me] = chars[first]
  end
  if me ~= first and first then chars[first] = nil end
  return chars, key
end

function D.Forget(name)
  local chars = store()
  chars[name] = nil
end

-- A name as typed (mail recipient): full name, or a first name that only one of your characters has
function D.Match(typed)
  if type(typed) ~= "string" then return nil end
  typed = typed:gsub("%-.*$", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
  if typed == "" then return nil end
  local byFirst = {}
  for name in pairs((store())) do
    if name:lower() == typed then return name end
    local first = name:match("^(%S+)")
    if first and first:lower() == typed then table.insert(byFirst, name) end
  end
  if #byFirst == 1 then return byFirst[1] end
end

function D.CharRecord(name)
  local chars = store()
  name = name or D.Me()
  chars[name] = chars[name] or {}
  return chars[name]
end

function D.Characters()
  local chars = store()
  local list = {}
  for name, rec in pairs(chars) do table.insert(list, { name = name, rec = rec }) end
  table.sort(list, function(a, b)
    if a.name == D.Me() then return true end
    if b.name == D.Me() then return false end
    return a.name < b.name
  end)
  return list
end

local function Compact(items)
  local out, counts = {}, {}
  for _, e in ipairs(items) do
    table.insert(out, { e.id, e.count, e.link, e.q, e.cat })
    counts[e.id] = (counts[e.id] or 0) + e.count
  end
  return out, counts
end

function D.SaveBags()
  local rec = D.CharRecord()
  local items, free, total = D.Scan(D.BAGS)
  rec.bags, rec.bagCounts = Compact(items)
  rec.bagFree, rec.bagTotal = #free, total
  rec.class = select(2, UnitClass("player"))
  rec.money = GetMoney()
  rec.updated = time()
  D.NoteNew(rec.bagCounts, total)
  R:Fire("BAGS_SCANNED", rec.bagCounts)
  return items, free, total
end

---------------------------------------------------------------------------
-- What's new since you last looked. The game's own "new" mark is only ever
-- cleared by its own bag windows, so ours keeps count itself: an item you have
-- more of than at the last scan (bags and worn gear together, so swapping gear
-- isn't new) is new until you point at it, saved with the character. Nothing counts as
-- new in the first seconds after a loading screen, when bags may still be
-- filling in, or while you take things out of the bank.
---------------------------------------------------------------------------
D.fresh = {}
local had, hadSlots
local settled = false

local function Worn(counts, inv)
  local id = GetInventoryItemID and GetInventoryItemID("player", inv)
  if type(id) ~= "number" or R.IsSecret(id) then return end
  local n = GetInventoryItemCount and GetInventoryItemCount("player", inv)
  counts[id] = (counts[id] or 0) + math.max(1, (type(n) == "number" and not R.IsSecret(n)) and n or 1)
end

function D.NoteNew(bagCounts, slots)
  if not settled then return end
  local now = {}
  for id, n in pairs(bagCounts) do now[id] = n end
  for inv = 1, 19 do Worn(now, inv) end
  if C_Container.ContainerIDToInventoryID then
    for _, bag in ipairs(D.BAGS) do
      if bag ~= D.BACKPACK then
        local ok, inv = pcall(C_Container.ContainerIDToInventoryID, bag)
        if ok and inv then Worn(now, inv) end
      end
    end
  end
  -- a bag came or went: start again from here (it may have come with things in it)
  if had and hadSlots == slots and not (R.Bags and R.Bags.atBank) then
    for id, n in pairs(bagCounts) do
      if (now[id] or 0) > (had[id] or 0) then D.fresh[id] = true end
    end
  end
  for id in pairs(D.fresh) do if not bagCounts[id] then D.fresh[id] = nil end end
  had, hadSlots = now, slots
end

-- Loading screen: wait for the bags to settle before calling anything new
function D.Settle()
  settled = false
  R:After(3, function() settled = true; D.SaveBags() end)
end
-- The marks from last time (the same table is kept in the character's record)
function D.LoadFresh()
  local rec = D.CharRecord()
  rec.fresh = type(rec.fresh) == "table" and rec.fresh or {}
  D.fresh = rec.fresh
end
function D.Seen(id) D.fresh[id] = nil end
function D.SeenAll() wipe(D.fresh) end

function D.SaveBank()
  local rec = D.CharRecord()
  local items, free, total = D.Scan(D.BANK)
  if total == 0 then return items, free, total end -- not at the bank
  rec.bank, rec.bankCounts = Compact(items)
  rec.bankFree, rec.bankTotal = #free, total
  rec.bankUpdated = time()
  return items, free, total
end

-- Saved entries of a character for display: same shape as live entries (no bag/slot)
function D.Saved(name, which)
  local rec = D.CharRecord(name)
  local list = {}
  for _, t in ipairs(rec[which] or {}) do
    local e = { id = t[1], count = t[2], link = t[3], q = t[4], cat = t[5] }
    e.name = NameFromLink(e.link)
    e.cat = e.cat or D.Category(e.id, e.q, false)
    table.insert(list, e)
  end
  return list, rec
end

-- { {name, class, bags, bank}, ... } for one item, current character first
function D.Owners(itemID)
  local out, total = {}, 0
  for _, c in ipairs(D.Characters()) do
    local b = c.rec.bagCounts and c.rec.bagCounts[itemID] or 0
    local k = c.rec.bankCounts and c.rec.bankCounts[itemID] or 0
    local m = c.rec.mailCounts and c.rec.mailCounts[itemID] or 0
    if b + k + m > 0 then
      table.insert(out, { name = c.name, class = c.rec.class, bags = b, bank = k, mail = m })
      total = total + b + k + m
    end
  end
  return out, total
end
