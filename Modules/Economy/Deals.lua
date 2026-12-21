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
  local total
  local given = ahEach ~= nil
  if not given then
    ahEach, atBest, total = P.AHMin(itemID)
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

  -- one item at a time (tooltips): the farm values kept for half a minute will do
  local V = R.FarmValues
  local craft
  if V then if given then craft = V:Craft(itemID) else craft = V:Item(itemID).craft end end
  if craft and craft.vendor then
    local p = craft.vendor - ahEach
    if p >= min and (not best or p > best.profit) then
      best = { profit = p, route = "craft", via = craft.vendorVia, out = craft.vendor }
    end
  end
  if not best then return nil end
  best.buy, best.count = ahEach, atBest or total or 0
  -- Goldwright gives units listed, not how many sit at the cheapest price
  best.countIsTotal = P.Source() == "goldwright"
  best.total = best.profit * math.max(1, best.count)
  return best
end

-- Scan everything the price source has. Returns a sorted list.
function Deals.ScanAll()
  local mins, err = P.AllMins()
  if not mins then return nil, err end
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
