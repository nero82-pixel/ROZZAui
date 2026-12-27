-- Minimal WoW API mock for smoke-testing ROZZAui outside the game.
LOG = {}
local function log(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end LOG[#LOG+1] = table.concat(t, " ") end
ERRORS = {}

local Methods = {}
local function newObj(kind, name, parent)
  local o = { __kind = kind, __scripts = {}, __shown = true, __w = 0, __h = 0, __text = "", __parent = parent, __events = {} }
  return setmetatable(o, { __index = function(t, k)
    if type(k) == "string" and k:sub(1, 2) == "__" then return nil end
    -- like WoW: methods are Capitalised; anything else unset (b.key, b.leaving) is nil
    if type(k) == "string" and k:sub(1, 1):match("%l") then return nil end
    local f = Methods[k]; if f then return f end
    return function() return nil end
  end })
end
NEWOBJ = newObj

function Methods.GetWidth(s) return s.__w end
function Methods.GetHeight(s) return s.__h end
function Methods.SetWidth(s, w) s.__w = w end
function Methods.SetHeight(s, h) s.__h = h end
function Methods.SetSize(s, w, h) s.__w, s.__h = w, h end
function Methods.SetScript(s, k, fn) s.__scripts[k] = fn end
function Methods.GetScript(s, k) return s.__scripts[k] end
function Methods.HookScript(s, k, fn)
  local old = s.__scripts[k]
  s.__scripts[k] = function(...) if old then old(...) end fn(...) end
end
function Methods.Show(s) s.__shown = true; if s.__scripts.OnShow then s.__scripts.OnShow(s) end end
function Methods.Hide(s) s.__shown = false; if s.__scripts.OnHide then s.__scripts.OnHide(s) end end
function Methods.SetShown(s, v) if v then s:Show() else s:Hide() end end
function Methods.IsShown(s) return s.__shown end
function Methods.IsVisible(s) return s.__shown end
function Methods.CreateFontString(s) return newObj("FontString", nil, s) end
function Methods.CreateTexture(s) return newObj("Texture", nil, s) end
function Methods.CreateMaskTexture(s) return newObj("MaskTexture", nil, s) end
function Methods.GetStatusBarTexture(s) if s.__kind ~= "StatusBar" then return nil end s.__fill = s.__fill or newObj("Texture", nil, s) return s.__fill end
function Methods.SetText(s, t) s.__text = t or ""; if s.__kind == "FontString" and t and t ~= "" then log("TEXT", t) end end
function Methods.GetText(s) return s.__text end
function Methods.GetStringWidth(s) return #(s.__text or "") * 6 end
function Methods.GetStringHeight(s) return 14 end
function Methods.GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function Methods.GetTop() return 500 end
function Methods.GetLeft() return 100 end
function Methods.GetRight() return 300 end
function Methods.GetScale() return 1 end
function Methods.GetEffectiveScale() return 1 end
function Methods.IsMouseOver() return false end
function Methods.SetFont(s, path, size) if path ~= BADFONT then s.__font, s.__size = path, size end end -- no answer, like the game's font objects
function Methods.EnableMouse(s, on) s.__mouse = on and true or false end
function Methods.GetFont(s) return s.__font, s.__size, "" end
function Methods.GetParent(s) return s.__parent end
function Methods.SetParent(s, p) s.__parent = p end
function Methods.RegisterEvent(s, e) s.__events[e] = true; EVENT_FRAMES[s] = true end
function Methods.RegisterUnitEvent(s, e, unit) s.__events[e] = unit; EVENT_FRAMES[s] = true end
function Methods.IsTradeSkillReady() return true end
function Methods.GetItem() return nil, nil end
function Methods.GetOwner(s) return s.__owner end
function Methods.SetOwner(s, o) s.__owner = o end
function Methods.AddLine(s, t) log("TIP", t) end
function Methods.AddDoubleLine(s, a, b) log("TIP", a, "|", b) end
function Methods.SetSpacing() end
function Methods.IsValid() return true end

EVENT_FRAMES = {}
function FIRE(event, ...)
  for f in pairs(EVENT_FRAMES) do
    local want = f.__events[event]
    if want and (want == true or want == (...)) and f.__scripts.OnEvent then
      local ok, err = pcall(f.__scripts.OnEvent, f, event, ...)
      if not ok then ERRORS[#ERRORS+1] = event .. ": " .. tostring(err) end
    end
  end
end

function CreateFrame(kind, name, parent) local o = newObj(kind, name, parent); if name then _G[name] = o end; return o end
function CreateFont(name) local o = newObj("Font", name); return o end
function Mixin(o) return o end
BackdropTemplateMixin = {}
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
UIParent = newObj("Frame"); UIParent.__w = 1920
function UIParent.GetTop() return UIParent.__h > 0 and UIParent.__h or 1080 end
function UIParent.GetBottom() return 0 end
function UIParent.GetLeft() return 0 end
function UIParent.GetRight() return UIParent.__w end
UISpecialFrames = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
NUM_BAG_SLOTS = 4

TIMERS = {}
C_Timer = {
  After = function(d, fn) TIMERS[#TIMERS+1] = fn end,
  NewTimer = function(d, fn) TIMERS[#TIMERS+1] = fn; return { Cancel = function() end } end,
  NewTicker = function(d, fn) TICKER = fn; TICKERS = TICKERS or {}; local t = { fn = fn, Cancel = function(self) self.dead = true end }; TICKERS[#TICKERS + 1] = t; return t end,
}
function FLUSH()
  for i = 1, 5 do
    local q = TIMERS; TIMERS = {}
    for _, fn in ipairs(q) do local ok, err = pcall(fn); if not ok then ERRORS[#ERRORS+1] = "timer: " .. tostring(err) end end
    if #TIMERS == 0 then break end
  end
end

function hooksecurefunc(a, b, c)
  if type(a) == "table" then local old = a[b]; a[b] = function(...) local r = { old(...) }; c(...); return table.unpack(r) end
  else local old = _G[a]; _G[a] = function(...) local r = { old(...) }; b(...); return table.unpack(r) end end
end

GameTooltip = newObj("GameTooltip"); ItemRefTooltip = newObj("GameTooltip")
GameTooltip.NineSlice = newObj("Frame", nil, GameTooltip)
function GameTooltip.RefreshData() end
function GameTooltip.SetItemByID() end
EventRegistry = { RegisterCallback = function(_, ev, fn) EVENT_CB = fn end }

issecretvalue = nil
function time() return os.time() end
function GetTime() return os.clock() + 100 end
function IsShiftKeyDown() return SHIFT == true end
function ReloadUI() end
function UnitName() return "Me" end
function GetMoney() return MONEY or 60000 end
function GetInventoryItemDurability(slot) if slot == 1 then return 45, 50 end if slot == 5 then return 90, 100 end end
function ToggleAllBags() end
C_Container = {
  GetContainerNumSlots = function(b) return 16 end,
  GetContainerNumFreeSlots = function(b) return 3 end,
  GetContainerItemInfo = function() return { stackCount = 3 } end,
}
C_AddOns = { GetAddOnMetadata = function() return "0.1.0" end, IsAddOnLoaded = function(n) return n == "VendorValue" end }

ITEMS = { [10] = { "Tangy Clam Meat", 22, 20 }, [2692] = { "Hot Spices", 10, 20 }, [20] = { "Goblin Deviled Clams", 95, 20 }, [30] = { "Crocolisk Meat", 30, 10 }, [31] = { "Crocolisk Gumbo", 160, 20 } }
C_Item = {
  GetItemInfo = function(id)
    if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
    local i = ITEMS[id]; if not i then return nil end
    return i[1], "|Hitem:" .. id .. "|h", i[4], i[5], nil, nil, nil, i[3], nil, 134400, i[2], i[6]
  end,
  GetItemInfoInstant = function(l) return tonumber(tostring(l):match("item:(%d+)")) end,
  RequestLoadItemDataByID = function() end,
  GetItemIconByID = function() return 134400 end,
  GetItemLocation = function() return nil end,
}
Enum = { CraftingReagentType = { Basic = 1 }, TooltipDataType = { Item = 0 } }
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) TIP_FN = fn end }

RECIPES = {
  [1] = { name = "Goblin Deviled Clams", out = 20, mats = { { 10, 1 }, { 2692, 1 } } },
  [2] = { name = "Crocolisk Gumbo", out = 31, mats = { { 30, 2 }, { 2692, 1 } } },
}
C_TradeSkillUI = {
  GetAllRecipeIDs = function() return { 1, 2 } end,
  GetRecipeInfo = function(id) return { learned = true, name = RECIPES[id].name, recipeID = id, relativeDifficulty = DIFF } end,
  GetRecipeSchematic = function(id)
    local r = RECIPES[id]; local slots = {}
    for _, m in ipairs(r.mats) do slots[#slots+1] = { reagentType = 1, quantityRequired = m[2], reagents = { { itemID = m[1] } } } end
    return { reagentSlotSchematics = slots, outputItemID = r.out, quantityMin = 1, quantityMax = 1 }
  end,
  GetBaseProfessionInfo = function() return { professionName = "Cooking" } end,
  IsTradeSkillLinked = function() return false end,
  IsTradeSkillGuild = function() return false end,
}
AucAdvanced = { Const = {}, API = {
  QueryImage = function(q)
    if q.itemId == 10 then return { { [17] = 55, [11] = 1, [20] = "X" }, { [17] = 1100, [11] = 20, [20] = "Y" } } end
    if q.itemId == 20 then return { { [17] = 330, [11] = 3, [20] = "Y" } } end
    if q.itemId == 2692 then return { { [17] = 45, [11] = 1, [20] = "Z" } } end
    return {}
  end,
  GetMarketValue = function() return 53 end,
  GetScanStats = function() return { ImageUpdated = os.time() - 600 } end,
} }
GetMerchantNumItems = function() return 1 end
C_MerchantFrame = { GetItemInfo = function() return { price = 36, stackCount = 1 } end }
GetMerchantItemLink = function() return "|Hitem:2692|h" end
VendorValueDB = { buy = { [2692] = 40 }, ahCut = 5 }
SlashCmdList = {}

-- ===== container simulation =====
Enum.BagIndex = { Backpack = 0, ReagentBag = 5, Characterbanktab = -2 }
C_Bank = {}
Constants = { InventoryConstants = { NumCharacterBankSlots = 2 } }
ITEM_INVENTORY_BANK_BAG_OFFSET = 5
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
Enum.ItemClass = { Consumable = 0, Weapon = 2, Armor = 4, Tradegoods = 7, Questitem = 12 }
ITEMS[50] = { "Linen Cloth", 1, 20 }
ITEMS[51] = { "Worn Shortsword", 5, 1 }
ITEMS[52] = { "Broken Tooth", 4, 5 }
CLASS = { [10] = { 7, 8, "" }, [2692] = { 7, 8, "" }, [20] = { 0, 5, "" }, [50] = { 7, 5, "" }, [51] = { 2, 7, "INVTYPE_WEAPON" }, [52] = { 15, 0, "" }, [30] = { 7, 8, "" }, [31] = { 0, 5, "" } }
C_Item.GetItemInfoInstant = function(x)
  local id = type(x) == "number" and x or tonumber(tostring(x):match("item:(%d+)"))
  local c = CLASS[id] or { 15, 0, "" }
  return id, "t", "s", c[3], 134400, c[1], c[2]
end
INV = {}
local function setbag(bag, size, contents)
  INV[bag] = { size = size }
  for slot, v in pairs(contents) do INV[bag][slot] = { id = v[1], count = v[2], q = v[3] or 1 } end
end
setbag(0, 16, { [1] = { 50, 7 }, [2] = { 50, 12 }, [3] = { 51, 1, 2 }, [4] = { 52, 3, 0 }, [5] = { 20, 4 }, [6] = { 2692, 5 } })
setbag(1, 8, { [1] = { 50, 20 }, [2] = { 10, 3 } })
setbag(2, 0, {}); setbag(3, 0, {}); setbag(4, 0, {})
setbag(6, 10, { [1] = { 50, 15 }, [2] = { 2692, 18 } })
setbag(7, 10, {})
CURSOR = nil
local function link(id) return "|cffffffff|Hitem:" .. id .. "::|h[" .. ITEMS[id][1] .. "]|h|r" end
C_Container.GetContainerNumSlots = function(bag) return INV[bag] and INV[bag].size or 0 end
C_Container.GetContainerNumFreeSlots = function(bag)
  local n = 0; for s = 1, (INV[bag] and INV[bag].size or 0) do if not INV[bag][s] then n = n + 1 end end; return n
end
C_Container.GetContainerItemInfo = function(bag, slot)
  local it = INV[bag] and INV[bag][slot]
  if not it then return nil end
  return { itemID = it.id, stackCount = it.count, quality = it.q, hyperlink = link(it.id), iconFileID = 1, isLocked = false }
end
C_Container.GetContainerItemQuestInfo = function() return { isQuestItem = false } end
C_Container.GetContainerItemCooldown = function() return 0, 0, 1 end
C_Container.PickupContainerItem = function(bag, slot)
  local it = INV[bag][slot]
  if not CURSOR then
    if it then CURSOR = { id = it.id, count = it.count, q = it.q, from = { bag, slot } }; INV[bag][slot] = nil end
    return
  end
  if not it then INV[bag][slot] = { id = CURSOR.id, count = CURSOR.count, q = CURSOR.q }; CURSOR = nil; return end
  if it.id == CURSOR.id then
    local max = ITEMS[it.id][3]
    local add = math.min(max - it.count, CURSOR.count)
    it.count = it.count + add
    CURSOR.count = CURSOR.count - add
    if CURSOR.count > 0 then
      local f = CURSOR.from; local src = INV[f[1]][f[2]]
      if src then src.count = src.count + CURSOR.count else INV[f[1]][f[2]] = { id = CURSOR.id, count = CURSOR.count, q = CURSOR.q } end
    end
    CURSOR = nil
  end
end
C_Container.SplitContainerItem = function(bag, slot, n)
  local it = INV[bag][slot]
  it.count = it.count - n
  CURSOR = { id = it.id, count = n, q = it.q, from = { bag, slot } }
  if it.count == 0 then INV[bag][slot] = nil end
end
function GetCursorInfo() if CURSOR then return "item", CURSOR.id end end
function ClearCursor() CURSOR = nil end
function InCombatLockdown() return false end
function GetRealmName() return "Forever" end
function UnitClass() return "Mage", "MAGE" end
RAID_CLASS_COLORS = { MAGE = { colorStr = "ff3fc7eb" } }
function SetItemButtonTexture() end
function SetItemButtonCount() end
function SetItemButtonQuality() end
function SetItemButtonDesaturated() end
function CooldownFrame_Set() end
function IsModifiedClick() return false end
function ChatEdit_InsertLink() end
C_Item.GetItemQualityColor = function() return 1, 1, 1 end
ALLFRAMES = {}
local oldCF = CreateFrame
function CreateFrame(...) local f = oldCF(...); ALLFRAMES[#ALLFRAMES + 1] = f; return f end
function TICK(n)
  for i = 1, n do
    for _, f in ipairs(ALLFRAMES) do
      if f.__shown and f.__scripts.OnUpdate then
        local ok, err = pcall(f.__scripts.OnUpdate, f, 0.1)
        if not ok then ERRORS[#ERRORS + 1] = "OnUpdate: " .. tostring(err) end
      end
    end
  end
end
function DUMP(bags)
  local out = {}
  for _, bag in ipairs(bags) do
    for s = 1, INV[bag].size do local it = INV[bag][s]; if it then out[#out + 1] = bag .. ":" .. s .. "=" .. ITEMS[it.id][1] .. "x" .. it.count end end
  end
  return table.concat(out, ", ")
end
function ContainerFrame_GenerateFrame() end
function UpdateContainerFrameAnchors() end
function ToggleAllBags() end
function OpenAllBags() end
function CloseAllBags() end
function ToggleBackpack() end
function ToggleBag() end
function CursorHasItem() return CURSOR ~= nil end
function PutItemInBag(inv) PUT = inv end
function PutItemInBackpack() PUT = 0 end
function PickupBagFromSlot(inv) PICKED = inv end
function GetInventoryItemTexture(_, inv) if inv == 31 then return 133 end end
function GetInventoryItemID(_, inv) if inv == 31 then return 4500 end end
function GetInventoryItemLink(_, inv) if inv == 31 then return "|Hitem:4500|h[Bag]|h" end end
C_Container.ContainerIDToInventoryID = function(bag) if bag == 0 then error("no") end return 30 + bag end
BankFrame = NEWOBJ("Frame")
function BankFrame.GetNumPoints() return 1 end
C_Bank.CloseBankFrame = function() BANK_CLOSED_CALLED = true end
-- mail
SENDITEMS = { [1] = { "Linen Cloth", 50, 1, 10, 1 } }
function GetSendMailItem(i) local s = SENDITEMS[i]; if s then return s[1], s[2], s[3], s[4], s[5] end end
function SendMail() end
INBOX = { { { "Hot Spices", 2692, 1, 7, 1 } } }
function GetInboxNumItems() return #INBOX end
function GetInboxItem(i, a) local m = INBOX[i] and INBOX[i][a]; if m then return m[1], m[2], m[3], m[4], m[5] end end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
-- threat
function UnitExists(u) return u == "player" or u == "target" or u == "party1" end
function UnitIsDead() return false end
function UnitCanAttack() return true end
function UnitIsUnit(a, b) return a == b end
function UnitAffectingCombat() return true end
function IsInRaid() return false end
function IsInGroup() return true end
function GetNumSubgroupMembers() return 1 end
local names = { player = "Me", party1 = "Tankard", target = "Boar" }
function UnitName(u) return names[u] or "Me" end
local oldUC = UnitClass
function UnitClass(u) if u == "party1" then return "Warrior", "WARRIOR" end return "Mage", "MAGE" end
THREAT = { player = { false, 1, 72.5, 70, 120000 }, party1 = { true, 3, 100, 100, 170000 } }
function UnitDetailedThreatSituation(u) local t = THREAT[u]; if t then return t[1], t[2], t[3], t[4], t[5] end end
function UnitGUID() return "Player-6925-0ABC" end
function GetUnitName(u) if u == "player" then return "Me Darklotus" end end
date = os.date
local QI = AucAdvanced.API.QueryImage
AucAdvanced.API.QueryImage = function(q)
  if q.itemId then return QI(q) end
  local all = {}
  for _, id in ipairs({ 10, 20, 2692, 52 }) do for _, r in ipairs(QI({ itemId = id })) do local c = {}; for k, v in pairs(r) do c[k] = v end; c[23] = id; all[#all + 1] = c end end
  return all
end
TIP_FNS = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) TIP_FNS[#TIP_FNS + 1] = fn; TIP_FN = function(...) for _, f in ipairs(TIP_FNS) do f(...) end end end
C_Map = { GetBestMapForUnit = function() return 1429 end,
  GetPlayerMapPosition = function() return { GetXY = function() return POSX or 0.42, POSY or 0.61 end } end,
  GetMapInfo = function(id) return { name = "Elwynn Forest" } end }
C_Spell = { GetSpellInfo = function(id) if id == 2366 then return { name = "Herb Gathering" } end if id == 2575 then return { name = "Mining" } end end }
WorldMapFrame = NEWOBJ("Frame"); WorldMapFrame.ScrollContainer = NEWOBJ("Frame"); WorldMapFrame.ScrollContainer.Child = NEWOBJ("Frame")
WorldMapFrame.ScrollContainer.Child.__w = 1000; WorldMapFrame.ScrollContainer.Child.__h = 667
function WorldMapFrame.GetMapID() return 1429 end
function WorldMapFrame.ScrollContainer.GetCanvasScale() return 2 end
EMOTES = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() return 0 end, PerformEmote = function(t, target) EMOTES[#EMOTES + 1] = t .. "@" .. tostring(target) end }
C_Secrets = { ShouldAurasBeSecret = function() return false end }
C_UnitAuras = { GetAuraCasterGUID = function() return "Player-6925-BEEF" end }
function UnitNameFromGUID() return "Kindly Stranger" end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
function UnitInParty() return false end
function UnitInRaid() return false end
CURX, CURY = 500, 500
function GetCursorPosition() return CURX, CURY end
function IsMouseButtonDown() return MOUSEDOWN or false end
OVERRIDES = {}
function SetOverrideBinding(_, _, key, cmd) OVERRIDES[key] = cmd end
function ClearOverrideBindings() OVERRIDES = {} end
Enum.DamageMeterSessionType = { Current = 1 }
Enum.DamageMeterType = { Dps = 1 }
DM = { combatSources = { { name = "Me Darklotus", classFilename = "MAGE", amountPerSecond = 412.4 }, { name = "Tankard Stone", classFilename = "WARRIOR", amountPerSecond = 12345 } }, maxAmount = 12345 }
C_DamageMeter = { GetCombatSessionFromType = function() return DM end, IsDamageMeterAvailable = function() return true end }
function AbbreviateNumbers(v) return "ABBR" end
SOLD = {}
C_Container.UseContainerItem = function(b, s) SOLD[#SOLD + 1] = b .. ":" .. s; INV[b][s] = nil end

-- Buffs module
BINDS = {}
function RegisterStateDriver(f, state, cond) f.__driver = cond end
function UnregisterStateDriver(f, state) f.__driver = nil end
function SetOverrideBindingClick(owner, prio, key, btn, mb) BINDS[key] = btn end
local _clear = ClearOverrideBindings
function ClearOverrideBindings(owner) BINDS = {}; if _clear then _clear(owner) end end
-- the game's own debuff drawing: frames are made straight away, as out of combat
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
Enum.CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 3 }
function NoScripts(f) for _, k in ipairs({ "SetScript", "HookScript" }) do f[k] = function() error("Cannot assign script handler (cannot replace a forbidden script handler)") end end end
do
  local cf = CreateFrame
  function CreateFrame(kind, ...) local f = cf(kind, ...); if kind == "AuraContainer" then NoScripts(f) end return f end
end
function Methods.AddAuraSlot(s, key, filter, o)
  s.__slots = s.__slots or {}
  assert(not s.__slots[key], "slot added twice")
  local ab = newObj("Button", nil, s)
  NoScripts(ab)
  s.__slots[key] = { frame = ab, filter = filter, candidates = o.candidateFilters, on = true }
  pcall(o.initializeFrame, ab) -- the game calls it securely: an error doesn't come back
  -- then it closes the button to addons (in the game: while auras are secret)
  for _, k in ipairs({ "ClearAllPoints", "SetPoint", "SetAllPoints", "SetSize", "EnableMouse", "AddDispelTypeTexture" }) do
    ab[k] = function() error("aura button is restricted: " .. k) end
  end
end
function Methods.SetAuraSlotCandidateFilters(s, key, f) s.__slots[key].candidates = f end
function Methods.GetAuraSlotFrame(s, key) return s.__slots[key].frame end
function Methods.SetAuraSlotEnabled(s, key, on) s.__slots[key].on = on end
function Methods.SetUnit(s, u) s.__unit = u end
function GetRaidRosterInfo(i) return nil end
-- spells you know; setting one tells the addon, as the game would
do
  local have = {}
  KNOWN = setmetatable({}, { __index = have, __newindex = function(_, k, v)
    have[k] = v
    local pr = ROZZAui and ROZZAui.modules and ROZZAui.modules.procs
    if pr and pr.ForgetKnown then pr.ForgetKnown() end
  end })
end
SPELLS = { ["Arcane Intellect"] = { 1459, 135932 }, ["Frost Armor"] = { 168, 135843 }, ["Ice Armor"] = { 7302, 135843 }, ["Fireball"] = { 133, 135812 } }
C_Spell = C_Spell or {}
C_Spell.GetSpellInfo = function(s)
  if type(s) == "number" then for n, v in pairs(SPELLS) do if v[1] == s then return { name = n, spellID = s, iconID = v[2] } end end return nil end
  local v = SPELLS[s]; if not v then return nil end
  return { name = s, spellID = v[1], iconID = v[2] }
end
function IsPlayerSpell(id) return KNOWN[id] == true end
function IsSpellKnown(id) return KNOWN[id] == true end
PAURAS = {}
UnitLevel = UnitLevel or function() return 60 end
C_UnitAuras = C_UnitAuras or {}
C_UnitAuras.GetAuraDataBySpellName = function(unit, name) local a = PAURAS[name]; if a then return { name = name, expirationTime = a } end end
function GetWeaponEnchantInfo() return false end
PCLASS = "MAGE"
function UnitClass() return "Mage", PCLASS end
function IsMounted() return false end
ONTAXI = false
function UnitOnTaxi() return ONTAXI end
-- flight map: TAXI = { { name, type } }, slot = index
TAXI = {}
function NumTaxiNodes() return #TAXI end
function TaxiNodeName(i) return TAXI[i] and TAXI[i][1] end
function TaxiNodeGetType(i) return TAXI[i] and TAXI[i][2] end
function TakeTaxiNode(i) end
function IsResting() return false end
function UnitIsDeadOrGhost() return false end
function SecondsToTime(s) return math.floor(s) .. " sec" end
SOUNDKIT = SOUNDKIT or { ALARM_CLOCK_WARNING_3 = 12889 }
function PlaySound() end
function Methods.SetAttribute(s, k, v) s.__attr = s.__attr or {}; s.__attr[k] = v end
function Methods.GetAttribute(s, k) return s.__attr and s.__attr[k] end
function Methods.SetAlpha(s, a) s.__alpha = a end
function Methods.GetAlpha(s) return s.__alpha or 1 end
function Methods.CreateAnimationGroup(s) local g = newObj("AnimationGroup", nil, s); return g end
function Methods.CreateAnimation(s) return newObj("Animation", nil, s) end
ITEMSPELL = {}
C_Item.GetItemSpell = function(id) return ITEMSPELL[id] end
C_Item.GetItemCount = function(id) local n = 0; for _, b in pairs(INV) do for s, v in pairs(b) do if type(v) == "table" and v.id == id then n = n + v.count end end end; return n end
function IsInInstance() return false, "none" end
NPLATES = {}   -- [unit] = { name, guid, mark, dead }
local _UnitExists, _UnitName, _UnitGUID = UnitExists, UnitName, UnitGUID
function UnitExists(u) if NPLATES[u] then return true end return _UnitExists and _UnitExists(u) end
function UnitName(u) if NPLATES[u] then return NPLATES[u].name end return _UnitName(u) end
function UnitGUID(u) if NPLATES[u] then return NPLATES[u].guid end return _UnitGUID and _UnitGUID(u) end
function GetRaidTargetIndex(u) return NPLATES[u] and NPLATES[u].mark end
function SetRaidTarget(u, i) if NPLATES[u] then NPLATES[u].mark = i end end
function UnitIsDead(u) return NPLATES[u] and NPLATES[u].dead or false end
function IsInGroup() return false end
function SetPortraitTexture() end
function Methods.SetFrameLevel(s, l) s.__level = l end
function Methods.GetFrameLevel(s) return s.__level or 1 end
function UnitIsFriend() return true end
MACROS = {}
function GetMacroIndexByName(n) for i, m in pairs(MACROS) do if m.name == n then return i end end return 0 end
function CreateMacro(n, icon, body) table.insert(MACROS, { name = n, body = body }); return #MACROS end
function EditMacro(i, n, icon, body) MACROS[i].body = body; return i end
ACTIONS = {}
function GetActionInfo(slot) local a = ACTIONS[slot]; if a then return a[1], a[2] end end
function GetMacroInfo(i) return MACROS[i] and MACROS[i].name end
function PickupMacro(i) CURSOR_MACRO = i end
HOOKS = HOOKS or {}
local _hsf = hooksecurefunc
function hooksecurefunc(a, b, c)
  if type(a) == "string" and a == "UseAction" then HOOKS.UseAction = b return end
  if _hsf then return _hsf(a, b, c) end
end
function UseAction(slot) if HOOKS.UseAction then HOOKS.UseAction(slot) end end
function SecureHandlerWrapScript(frame, script, header, body) frame.__wrap = body end
function HandleModifiedItemClick(link) return false end
function IsModifiedClick() return true end
function GetCursorInfo() return CURSOR_ITEM and "item", CURSOR_ITEM, CURSOR_ITEM and ("|Hitem:" .. CURSOR_ITEM .. "|h") end
function ClearCursor() CURSOR_ITEM = nil end
