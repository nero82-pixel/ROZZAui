-- Economy: disenchant estimates. The tables and rules below are adapted from
-- BlazeDisenchant 0.1.0 (MIT, Blazeflack), which adapts them from Disenchantry
-- 1.2.9 (x_Raven_x) and Disenchant Helper (Rakuga). See Disenchant-LICENSE.txt.
local _, R = ...
local ns = {}
R.Disenchant = ns
local uncommon = {
    {5,15,10940,10938,nil,80,20,20,80,1,2,1,2},
    {16,20,10940,10939,10978,75,20,20,75,2,3,1,2},
    {21,25,10940,10998,10978,75,15,15,75,4,6,1,2},
    {26,30,11083,11082,11084,75,20,20,75,1,2,1,2},
    {31,35,11083,11134,11138,75,20,20,75,2,5,1,2},
    {36,40,11137,11135,11139,75,20,20,75,1,2,1,2},
    {41,45,11137,11174,11177,75,20,20,75,2,5,1,2},
    {46,50,11176,11175,11178,75,20,20,75,1,2,1,2},
    {51,55,11176,16202,14343,75,20,22,75,2,5,1,2},
    {56,60,16204,16203,14344,75,20,22,75,1,2,1,2},
    {61,99,16204,16203,14344,75,20,22,75,2,5,2,3},
}
-- Checked against WoW Forever's own disenchant groups (Goldwright's DisenchantData,
-- build 1.60.1.70938) in ROZZAui 0.11.3: weapons 21-30 give Astral essences like
-- armor does (the essence column), and the top rows run to item level 99.

local overrides = {}
local lowCraft = {approximate=true,foreverCraftEstimate=true,
    {itemID=10940,chance=80,minQuantity=2,maxQuantity=3},
    {itemID=10938,chance=20,minQuantity=2,maxQuantity=3}}
local midCraft = {approximate=true,foreverCraftEstimate=true,
    {itemID=10940,chance=75,minQuantity=3,maxQuantity=4},
    {itemID=10939,chance=20,minQuantity=2,maxQuantity=3},
    {itemID=10978,chance=5,minQuantity=2,maxQuantity=2}}
for _,id in ipairs({250620,250482,250621,252424,252425,252426,252427,253885,253887}) do
    overrides[id]=lowCraft
end
for _,id in ipairs({250513,250514,250515,250516,250517,250508,250509,250510,250511,250512,250489,
    252428,252429,252430,252431,252432,252433,252494,252495,252496,252497,252498,252499,
    253889,253891,253893,253895,253897,253899,253901,253903,253905,253907,253909,253911,
    253913,253915,253917,253919,253921,253923}) do
    overrides[id]=midCraft
end

local excluded = {
    [11287]=true, [11288]=true, [11289]=true, [11290]=true,
    [247789]=true, [249144]=true, [249234]=true, [249232]=true,
    [249237]=true, [249385]=true,
}
local rare = {
    {1,25,10978}, {26,30,11084}, {31,35,11138}, {36,40,11139},
    {41,45,11177}, {46,50,11178}, {51,55,14343}, {56,60,14344}, {61,99,14344,20725},
}
local epic = {
    {40,45,11177,2,4}, {46,50,11178,2,4}, {51,55,14343,2,4},
    {56,60,20725,1,1}, {61,99,20725,1,2},
}
local function find(rows, level)
    for _, row in ipairs(rows) do
        if level >= row[1] and level <= row[2] then return row end
    end
end
local function outcome(id, chance, low, high)
    return {itemID=id, chance=chance, minQuantity=low or 1, maxQuantity=high or low or 1}
end

function ns.Results(id, quality, level, classID)
    if excluded[id] or (classID ~= 2 and classID ~= 4) then return nil end
    if not level or level <= 0 then return nil end
    local weapon = classID == 2
    -- Disenchantry's explicit craft guesses and broad new-rare heuristic.
    -- Keep these visibly unverified, without observation-based replacement.
    if quality == 3 and overrides[id] then return overrides[id], true end
    if quality == 3 and id >= 200000 then
        if level < 5 or level > 99 then return nil end
        if level <= 15 then
            return {outcome(10940,weapon and 20 or 80,2,3), outcome(10938,weapon and 80 or 20,2,3)}, true
        elseif level <= 20 then
            return {outcome(10940,weapon and 20 or 75,3,4), outcome(10939,weapon and 75 or 20,2,3), outcome(10978,5,2)}, true
        end
        local row = find(rare, level)
        if row then
            if row[4] then return {outcome(row[3],99), outcome(row[4],1)}, true end
            return {outcome(row[3],100)}, true
        end
        return nil
    end
    if quality == 2 then
        local row = find(uncommon, level)
        if not row then return nil end
        local dust, essence = row[weapon and 8 or 6], row[weapon and 9 or 7]
        local results = {outcome(row[3],dust,row[10],row[11]), outcome(row[4],essence,row[12],row[13])}
        if row[5] then results[#results+1] = outcome(row[5],100-dust-essence) end
        return results
    elseif quality == 3 then
        local row = find(rare, level)
        if row then
            if row[4] then return {outcome(row[3],99),outcome(row[4],1)} end
            return {outcome(row[3],100)}
        end
    elseif quality == 4 then
        local row = find(epic, level)
        if row then return {outcome(row[3],100,row[4],row[5])} end
    end
end

---------------------------------------------------------------------------
-- Value: what disenchanting one of this item is worth, averaged over the
-- possible results. Mats are priced by the AH source in use (Goldwright's
-- market value, or Auctioneer's cheapest listing), before the AH cut.
---------------------------------------------------------------------------
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

-- Mat prices follow Economy > Options > "Disenchant mats priced at":
--   market  the source's market value (Goldwright's market value, Auctioneer's
--           market price), falling back to the lowest listing
--   lowest  the lowest current listing, falling back to market value
function ns.MatPrice(id)
  local P = R.Prices
  local lowest = P.AHMin(id)
  local market = P.AHAvg(id)
  if R.modules.economy.db.deMatPrice == "lowest" then return lowest or market end
  return market or lowest
end

-- Returns avg (copper, before cut) or nil, plus a details table:
-- { results, prices, complete, unverified, pending }
function ns.Value(itemID, ref)
  if not itemID or R.IsSecret(itemID) then return nil end
  local _, _, quality, level, _, _, _, _, _, _, _, classID = GetItemInfo(ref or itemID)
  if R.IsSecret(quality) or R.IsSecret(level) or R.IsSecret(classID) then return nil end
  if not (quality and level and classID) then
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    return nil, { pending = true }
  end
  local results, unverified = ns.Results(itemID, quality, level, classID)
  if not results then return nil end
  -- Goldwright knows every item the game never lets you disenchant: with the
  -- item loaded (it is, we just read it), "nothing" from it means that.
  local gw = _G.Goldwright
  if type(gw) == "table" and type(gw.DisenchantOutcome) == "function" then
    local ok, gives = pcall(gw.DisenchantOutcome, itemID)
    if ok and gives == nil then return nil end
  end
  local prices, total, complete = {}, 0, true
  for i, r in ipairs(results) do
    local price = ns.MatPrice(r.itemID)
    prices[i] = price
    if price then
      total = total + r.chance / 100 * (r.minQuantity + r.maxQuantity) / 2 * price
    else
      complete = false
    end
  end
  local info = { results = results, prices = prices, complete = complete, unverified = unverified }
  if not complete or total <= 0 then return nil, info end
  return total, info
end
