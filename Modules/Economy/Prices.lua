-- Economy: price sources (vendor sell, vendor buy, Auctioneer or Goldwright).
local _, R = ...
local P = {}
R.Prices = P

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
P.GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local IsSecret = R.IsSecret

local function db() return R.modules.economy.db end

---------------------------------------------------------------------------
-- Item basics
---------------------------------------------------------------------------
-- Returns sellPrice (copper), maxStack, or nil if not cached yet.
function P.Sell(itemID)
  if not itemID or IsSecret(itemID) then return nil end
  local name, _, _, _, _, _, _, maxStack, _, _, sellPrice = GetItemInfo(itemID)
  if not name then
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    return nil
  end
  return sellPrice or 0, maxStack or 1
end

function P.Name(itemID)
  return GetItemInfo(itemID) or ("Item " .. tostring(itemID))
end

function P.Icon(itemID)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(itemID) end
  return select(10, GetItemInfo(itemID))
end

function P.Link(itemID)
  local _, link = GetItemInfo(itemID)
  return link
end

---------------------------------------------------------------------------
-- Vendor buy prices: learned from merchants, else 4x sell for known vendor mats
---------------------------------------------------------------------------
P.VENDOR_REAGENTS = {
  [2678] = true, [2692] = true, [3713] = true, [4289] = true, [159] = true, [1179] = true,
  [2320] = true, [2321] = true, [4291] = true, [8343] = true, [14341] = true,
  [2324] = true, [2325] = true, [2604] = true, [2605] = true, [4340] = true, [4341] = true,
  [4342] = true, [6260] = true, [6261] = true, [10290] = true,
  [3371] = true, [3372] = true, [8925] = true, [2880] = true, [3466] = true,
}

-- price, isEstimate  (nil if not known to be sold by a vendor)
function P.Buy(itemID)
  local learned = db().buy[itemID]
  if learned then return learned, false end
  if P.VENDOR_REAGENTS[itemID] then
    local sell = P.Sell(itemID)
    if sell and sell > 0 then return sell * 4, true end
  end
  return nil
end

-- Weapons and armour aren't crafting mats: their vendor prices aren't kept
function P.IsGear(itemID)
  local _, _, _, equipLoc, _, classID = P.GetItemInfoInstant(itemID)
  local IC = Enum and Enum.ItemClass or {}
  if classID == (IC.Weapon or 2) or classID == (IC.Armor or 4) then
    return equipLoc ~= nil and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
  end
  return false
end

function P.ScanMerchant()
  local buy = db().buy
  local n = GetMerchantNumItems and GetMerchantNumItems() or 0
  local changed = false
  for i = 1, n do
    local price, qty, extCost
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
      local info = C_MerchantFrame.GetItemInfo(i)
      if info then price, qty, extCost = info.price, info.stackCount, info.hasExtendedCost end
    else
      local _
      _, _, price, qty, _, _, _, extCost = GetMerchantItemInfo(i)
    end
    local link = GetMerchantItemLink(i)
    local id = link and P.GetItemInfoInstant(link)
    if id and price and not IsSecret(price) and price > 0 and not extCost and not P.IsGear(id) then
      local each = price / math.max(qty or 1, 1)
      if not buy[id] or each < buy[id] then buy[id] = each; changed = true end
    end
  end
  if changed then R:Fire("PRICES_CHANGED") end
end

---------------------------------------------------------------------------
-- Auction house price sources: Auctioneer or Goldwright, picked in Economy
-- options. Everything that wants an AH price goes through P.AH / P.AHMin,
-- so tooltips, the craft panel, deals and farming all follow the switch.
---------------------------------------------------------------------------
P.SOURCES = { auctioneer = "Auctioneer", goldwright = "Goldwright" }

local function Auc() return AucAdvanced and AucAdvanced.API end
local function GW()
  local g = _G.Goldwright
  if type(g) == "table" and type(g.ItemData) == "function" and type(g.House) == "function" then return g end
end

function P.HasSource(id)
  if id == "goldwright" then return GW() ~= nil end
  local api = Auc()
  return api and (api.QueryImage or api.GetMarketValue) and true or false
end

-- The source in use: the one picked, or the other one if the picked one isn't loaded.
function P.Source()
  local want = db().priceSource or "auctioneer"
  if P.HasSource(want) then return want end
  local other = want == "goldwright" and "auctioneer" or "goldwright"
  if P.HasSource(other) then return other end
  return nil
end

function P.SourceName()
  local s = P.Source()
  return s and P.SOURCES[s] or nil
end

function P.HasAH() return P.Source() ~= nil end
P.HasAuc = P.HasAH -- older name

-- When the price data in use was last updated (a time), or nil
local function ScannedAt()
  local t
  if P.Source() == "goldwright" then
    local g = GW()
    t = g and g.pack and g.pack.snapshotAt
    local ok, scans = pcall(function() return g and g.HouseScans and g.HouseScans() end)
    local side = ok and g and g.house and g.house.side
    local sc = side and type(scans) == "table" and scans[side]
    if sc and type(sc.at) == "number" and (type(t) ~= "number" or sc.at > t) then t = sc.at end
  else
    local api = Auc()
    if not (api and api.GetScanStats) then return nil end
    local ok, stats = pcall(api.GetScanStats)
    t = ok and type(stats) == "table" and (stats.ImageUpdated or stats.LastScan)
  end
  return type(t) == "number" and t > 0 and t or nil
end

---------------------------------------------------------------------------
-- Prices looked up are kept until they can have changed: a different source,
-- new scan data, the other auction house, or a setting (PRICES_CHANGED). One
-- cloth tooltip asks for well over a thousand prices, mostly the same few.
-- P.gen goes up each time they're dropped, so lists built from them can tell.
---------------------------------------------------------------------------
P.KEEP_SECS = 300 -- and never longer than this
P.gen = 0
local gwSides, mins, avgs = {}, {}, {}
local keptAt, lookAt, stamp, fnA, fnB = 0, 0, nil, nil, nil
local function Forget()
  P.gen = P.gen + 1
  gwSides, mins, avgs = {}, {}, {}
  keptAt = GetTime()
end
P.Forget = Forget
R:Listen("PRICES_CHANGED", Forget)

local function GWHouse(g) local h = g.House(); return h and h.side end
-- Call before reading what's kept. Returns the source in use
local function Kept()
  local src = P.Source()
  local a, b
  if src == "goldwright" then local g = GW(); a, b = g.ItemData, g.House
  elseif src then local api = Auc(); a, b = api.QueryImage, api.GetMarketValue end
  local now = GetTime()
  if a ~= fnA or b ~= fnB or now - keptAt > P.KEEP_SECS then
    fnA, fnB, lookAt = a, b, 0
    Forget()
  end
  if now >= lookAt then
    lookAt = now + 2
    local s = tostring(ScannedAt())
    if src == "goldwright" then
      local ok, side = pcall(GWHouse, GW())
      s = s .. tostring(ok and side)
    end
    if s ~= stamp then stamp = s; Forget() end
  end
  return src
end

P.Kept = Kept

-- Goldwright's numbers for this item on your auction house (its own house pick).
local function ReadSide(g, itemID)
  local house = g.House()
  local data = g.ItemData(itemID)
  return house and data and data[house.side]
end
local function GWSide(itemID)
  local g = GW()
  if not g or not itemID then return nil end
  Kept()
  local kept = gwSides[itemID]
  if kept ~= nil then return kept or nil end
  local ok, side = pcall(ReadSide, g, itemID)
  if not ok then return nil end
  if type(side) ~= "table" or IsSecret(side.mv) or IsSecret(side.min) then side = false end
  gwSides[itemID] = side
  return side or nil
end
P.GWSide = GWSide

local function positive(v) return type(v) == "number" and v > 0 and v < math.huge and v or nil end

-- Cheapest per-unit buyout (not your own auctions).
-- Returns each, countAtThatPrice, totalListed
-- (Goldwright doesn't say how many sit at the cheapest price: count is nil, total is its units.)
function P.AHMin(itemID)
  if not itemID then return nil end
  local src = Kept()
  if src == "goldwright" then
    local d = GWSide(itemID)
    local min = d and positive(d.min)
    if not min then return nil end
    return min, nil, d.units or 0
  end
  local api = Auc()
  if not (api and api.QueryImage) then return nil end
  local kept = mins[itemID]
  if kept then return kept[1], kept[2], kept[3] end
  local C = AucAdvanced.Const or {}
  local iBuy, iCount, iSeller = C.BUYOUT or 17, C.COUNT or 11, C.SELLER or 20
  local ok, rows = pcall(api.QueryImage, { itemId = itemID })
  if not ok or type(rows) ~= "table" then return nil end
  local me = UnitName("player")
  local best, atBest, listed = nil, 0, 0
  for _, d in ipairs(rows) do
    local buy, count = d[iBuy], d[iCount] or 1
    if type(buy) == "number" and buy > 0 and d[iSeller] ~= me then
      local each = buy / math.max(count, 1)
      listed = listed + count
      if not best or each < best - 0.001 then best, atBest = each, count
      elseif math.abs(each - best) <= 0.001 then atBest = atBest + count end
    end
  end
  mins[itemID] = { best, atBest, listed }
  return best, atBest, listed
end

-- Market value: Goldwright's market value, or Auctioneer's market price.
function P.AHAvg(itemID)
  if not itemID then return nil end
  if Kept() == "goldwright" then
    local d = GWSide(itemID)
    return d and (positive(d.mv) or positive(d.avg7))
  end
  local api = Auc()
  if not (api and api.GetMarketValue) then return nil end
  local kept = avgs[itemID]
  if kept ~= nil then return kept or nil end
  local link = P.Link(itemID)
  if not link then return nil end -- not loaded yet: ask again next time
  local ok, value = pcall(api.GetMarketValue, link)
  value = ok and type(value) == "number" and value > 0 and value or false
  avgs[itemID] = value
  return value or nil
end

-- price, source ("ah" | "avg"), countAtPrice
function P.AH(itemID)
  local min, atBest = P.AHMin(itemID)
  if min then return min, "ah", atBest end
  local avg = P.AHAvg(itemID)
  if avg then return avg, "avg" end
  return nil
end

-- Minutes since the price data was last updated, or nil
function P.ScanAgeMinutes()
  local t = ScannedAt()
  if not t then return nil end
  local now = P.Source() == "goldwright" and GetServerTime and GetServerTime() or time()
  return math.max(0, math.floor((now - t) / 60))
end

function P.ScanAgeText(short)
  if not P.HasAH() then return short and "no AH addon" or "no AH addon loaded" end
  local m = P.ScanAgeMinutes()
  if not m then return short and "no data" or "no data yet" end
  local s
  if m < 1 then s = "now"
  elseif m < 60 then s = m .. "m"
  elseif m < 1440 then s = math.floor(m / 60) .. "h"
  else s = math.floor(m / 1440) .. "d" end
  if short then return s end
  local word = P.Source() == "goldwright" and "updated" or "scanned"
  return (m < 1) and (word .. " just now") or (word .. " " .. s .. " ago")
end

-- The auction house cut. With Goldwright as the price source, its cut for the
-- house you're at (measured from your sale mails when it has them); otherwise
-- the setting (5%, or 15% for the neutral auction house).
function P.Cut()
  if P.Source() == "goldwright" then
    local g = GW()
    local ok, cut = pcall(function() return g.CUT and g.CUT[g.House().side] end)
    -- cuts are whole percents; measured ones come out like 0.0499
    if ok and type(cut) == "number" and cut >= 0 and cut < 1 then return math.floor(cut * 100 + 0.5) / 100 end
  end
  return (db().ahCut or 5) / 100
end

-- Every item the source has a cheapest price for: { [itemID] = { each, n } }
-- (n = count at that price for Auctioneer, units listed for Goldwright)
function P.AllMins()
  local src = P.Source()
  if not src then return nil, "No auction house addon is loaded." end
  local mins = {}
  if src == "goldwright" then
    local g = GW()
    local items = g.pack and g.pack.items
    if type(items) ~= "table" then return nil, "Goldwright has no price data yet." end
    for key in pairs(items) do
      if type(key) == "number" then
        local d = GWSide(key)
        local min = d and positive(d.min)
        if min then mins[key] = { each = min, n = d.units or 0 } end
      end
    end
    return mins
  end
  local api = Auc()
  if not (api and api.QueryImage) then return nil, "Auctioneer isn't loaded." end
  local C = AucAdvanced.Const or {}
  local iBuy, iCount, iSeller, iID = C.BUYOUT or 17, C.COUNT or 11, C.SELLER or 20, C.ITEMID or 23
  local ok, rows = pcall(api.QueryImage, {})
  if not ok or type(rows) ~= "table" then return nil, "Couldn't read Auctioneer's scan." end
  local me = UnitName("player")
  for _, d in ipairs(rows) do
    local id, buy, count = d[iID], d[iBuy], d[iCount] or 1
    if id and type(buy) == "number" and buy > 0 and d[iSeller] ~= me then
      local each = buy / math.max(count, 1)
      local m = mins[id]
      if not m or each < m.each - 0.001 then mins[id] = { each = each, n = count }
      elseif math.abs(each - m.each) <= 0.001 then m.n = m.n + count end
    end
  end
  return mins
end
