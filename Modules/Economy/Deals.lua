-- Economy: buy flags. An item is flagged when buying it at the cheapest AH
-- listing and then either vendoring it, or crafting it (on any of your
-- characters) and vendoring the result, makes at least your minimum profit.
-- Only guaranteed vendor routes count: no AH resale guesswork.
local _, R = ...
local P = R.Prices
local Deals = {}
R.Deals = Deals

local function db() return R.modules.economy.db end

-- Check one item. ahEach/atBest can be passed in (from a full scan) to skip the lookup.
-- Returns { buy, count, profit, route = "vendor"|"craft", via } or nil
function Deals.Check(itemID, ahEach, atBest)
  if not ahEach then
    local _
    ahEach, atBest = P.AHMin(itemID)
  end
  if not ahEach then return nil end
  -- a vendor sells it for the same or less: buy it there, it's no AH deal
  local vendorBuy = P.Buy(itemID)
  if vendorBuy and vendorBuy <= ahEach then return nil end
  local min = db().flagMin or 10

  local best
  local sell = P.Sell(itemID)
  if sell and sell > 0 then
    local p = sell - ahEach
    if p >= min then best = { profit = p, route = "vendor", out = sell } end
  end

  local V = R.FarmValues
  local craft = V and V:Craft(itemID)
  if craft and craft.vendor then
    local p = craft.vendor - ahEach
    if p >= min and (not best or p > best.profit) then
      best = { profit = p, route = "craft", via = craft.vendorVia, out = craft.vendor }
    end
  end
  if not best then return nil end
  best.buy, best.count = ahEach, atBest or 0
  best.total = best.profit * math.max(1, best.count)
  return best
end

-- Scan everything in Auctioneer's last scan. Returns a sorted list.
function Deals.ScanAll()
  local api = AucAdvanced and AucAdvanced.API
  if not (api and api.QueryImage) then return nil, "Auctioneer isn't loaded." end
  local C = AucAdvanced.Const or {}
  local iBuy, iCount, iSeller, iID = C.BUYOUT or 17, C.COUNT or 11, C.SELLER or 20, C.ITEMID or 23
  local ok, rows = pcall(api.QueryImage, {})
  if not ok or type(rows) ~= "table" then return nil, "Couldn't read Auctioneer's scan." end
  local me = UnitName("player")
  local mins = {}
  for _, d in ipairs(rows) do
    local id, buy, count = d[iID], d[iBuy], d[iCount] or 1
    if id and type(buy) == "number" and buy > 0 and d[iSeller] ~= me then
      local each = buy / math.max(count, 1)
      local m = mins[id]
      if not m or each < m.each - 0.001 then mins[id] = { each = each, n = count }
      elseif math.abs(each - m.each) <= 0.001 then m.n = m.n + count end
    end
  end
  local list = {}
  for id, m in pairs(mins) do
    local d = Deals.Check(id, m.each, m.n)
    if d then d.id = id; d.name = P.Name(id); table.insert(list, d) end
  end
  table.sort(list, function(a, b)
    if a.profit ~= b.profit then return a.profit > b.profit end
    return a.count > b.count
  end)
  return list
end
