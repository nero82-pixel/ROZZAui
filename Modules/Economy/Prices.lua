-- Economy: price sources (vendor sell, vendor buy, Auctioneer).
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
-- Auctioneer
---------------------------------------------------------------------------
local function Auc() return AucAdvanced and AucAdvanced.API end

function P.HasAuc()
  local api = Auc()
  return api and (api.QueryImage or api.GetMarketValue) and true or false
end

-- Cheapest per-unit buyout in Auctioneer's last scan (not your own auctions).
-- Returns each, countAtThatPrice, totalListed
function P.AHMin(itemID)
  local api = Auc()
  if not (api and api.QueryImage) then return nil end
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
  return best, atBest, listed
end

function P.AHAvg(itemID)
  local api = Auc()
  if not (api and api.GetMarketValue) then return nil end
  local link = P.Link(itemID)
  if not link then return nil end
  local ok, value = pcall(api.GetMarketValue, link)
  if ok and type(value) == "number" and value > 0 then return value end
  return nil
end

-- price, source ("ah" | "avg"), countAtPrice
function P.AH(itemID)
  local min, atBest = P.AHMin(itemID)
  if min then return min, "ah", atBest end
  local avg = P.AHAvg(itemID)
  if avg then return avg, "avg" end
  return nil
end

-- Minutes since Auctioneer's scan data last changed, or nil
function P.ScanAgeMinutes()
  local api = Auc()
  if not (api and api.GetScanStats) then return nil end
  local ok, stats = pcall(api.GetScanStats)
  local t = ok and type(stats) == "table" and (stats.ImageUpdated or stats.LastScan)
  if type(t) ~= "number" or t <= 0 then return nil end
  return math.max(0, math.floor((time() - t) / 60))
end

function P.ScanAgeText(short)
  if not P.HasAuc() then return short and "no Auctioneer" or "Auctioneer not loaded" end
  local m = P.ScanAgeMinutes()
  if not m then return short and "no scan" or "no scan yet" end
  local s
  if m < 1 then s = "now"
  elseif m < 60 then s = m .. "m"
  elseif m < 1440 then s = math.floor(m / 60) .. "h"
  else s = math.floor(m / 1440) .. "d" end
  if short then return s end
  return (m < 1) and "scanned just now" or ("scanned " .. s .. " ago")
end

function P.Cut()
  return (db().ahCut or 5) / 100
end
