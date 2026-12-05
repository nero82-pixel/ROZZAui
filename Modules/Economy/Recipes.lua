-- Economy: learned recipe cache + the one profit calculation everything uses.
local _, R = ...
local P = R.Prices
local Rec = {}
R.Recipes = Rec

-- Learned recipes, saved account-wide per character (grouped like bags), so
-- the Farming module can see what any of your characters can craft.
function Rec.All()
  local db = R.modules.economy.db
  db.recipesByChar = db.recipesByChar or {}
  local g = R.BagData.GroupKey()
  db.recipesByChar[g] = db.recipesByChar[g] or {}
  return db.recipesByChar[g]
end

function Rec.Store(name)
  local all = Rec.All()
  name = name or R.BagData.Me()
  all[name] = all[name] or {}
  return all[name]
end

-- The open profession's name. Forever can answer with an empty name from
-- some of these, so take the first real one.
local function ProfessionName()
  local f = C_TradeSkillUI
  local function real(v) return type(v) == "string" and v ~= "" and not R.IsSecret(v) and v or nil end
  local base = f.GetBaseProfessionInfo and f.GetBaseProfessionInfo()
  local child = f.GetChildProfessionInfo and f.GetChildProfessionInfo()
  local name = (base and real(base.professionName))
    or (child and (real(child.parentProfessionName) or real(child.professionName)))
  if not name and GetTradeSkillLine then name = real((GetTradeSkillLine())) end
  if not name and ProfessionsFrame and ProfessionsFrame.GetProfessionInfo then
    local ok, info = pcall(ProfessionsFrame.GetProfessionInfo, ProfessionsFrame)
    if ok and info then name = real(info.parentProfessionName) or real(info.professionName) end
  end
  return name
end

-- Compact recipe: { n = name, o = outputItemID, a = qtyMin, b = qtyMax, m = { {id, qty}, ... } }
function Rec.FromSchematic(recipeID)
  local schem = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
  if not schem then return nil end
  local basic = Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
  local r = { m = {} }
  for _, slot in ipairs(schem.reagentSlotSchematics or {}) do
    local isBasic = (slot.reagentType == nil) or (basic == nil) or (slot.reagentType == basic)
    local first = slot.reagents and slot.reagents[1]
    if isBasic and first and first.itemID then
      table.insert(r.m, { first.itemID, slot.quantityRequired or 1 })
    end
  end
  r.o = schem.outputItemID
  if not r.o and C_TradeSkillUI.GetRecipeOutputItemData then
    local ok, out = pcall(C_TradeSkillUI.GetRecipeOutputItemData, recipeID)
    if ok and out then r.o = out.itemID or (out.hyperlink and P.GetItemInfoInstant(out.hyperlink)) end
  end
  r.a = math.max(1, schem.quantityMin or 1)
  r.b = math.max(r.a, schem.quantityMax or r.a)
  return r
end

-- Store every learned recipe of the open profession (for the Craft profit page).
function Rec:Capture()
  local f = C_TradeSkillUI
  if not f or not f.GetAllRecipeIDs then return end
  if (f.IsTradeSkillLinked and f.IsTradeSkillLinked()) or (f.IsTradeSkillGuild and f.IsTradeSkillGuild()) then return end
  local prof = ProfessionName()
  if not prof then return end
  local now = GetTime()
  self.last = self.last or {}
  if self.last[prof] and now - self.last[prof] < 20 then return end
  self.last[prof] = now

  local store, count = {}, 0
  for _, id in ipairs(f.GetAllRecipeIDs() or {}) do
    local info = f.GetRecipeInfo(id)
    if info and info.learned then
      local ok, r = pcall(Rec.FromSchematic, id)
      if ok and r and r.o then
        r.n = info.name
        store[id] = r
        count = count + 1
      end
    end
  end
  if count > 0 then
    Rec.Store()[prof] = store
    R:Fire("RECIPES_UPDATED", prof)
  end
end

---------------------------------------------------------------------------
-- Evaluate a recipe with current prices.
-- Mats are priced at the cheapest place to BUY them: vendor buy price or the
-- cheapest AH listing. Returns:
--   mats[]      { id, qty, each, src, make, buy }   src: vendor | vendorE | ah | avg | craft | none
--               (craft: cheaper made by one of your characters; make = how, buy = buying price)
--   matsCost    total to buy one craft's mats
--   matsOwn     total vendor-sell value of the mats (if you already own them)
--   qty         average items made
--   vendorEach / vendorOut / vendorGain
--   ahEach, ahSrc, ahCount, ahOut (after cut), ahGain
--   deEach (avg value, before cut) / deOut (after cut) / deGain, deUnverified
--   best        "vendor" | "ah" | "de" | nil
--   approx, missing, pending
---------------------------------------------------------------------------
-- What one unit of a mat costs to buy: the vendor's price or the cheapest AH
-- listing, whichever is lower. Returns each, src (vendor | vendorE | ah | avg) or nil.
function Rec.MatPrice(id)
  local db = R.modules.economy.db
  local ah, ahSrc = P.AH(id)
  local buy, est
  if db.useBuy then buy, est = P.Buy(id) end
  if buy and (not ah or buy <= ah) then return buy, est and "vendorE" or "vendor" end
  if ah then return ah, ahSrc end
  return nil
end

-- outputID -> { rec, char, prof }: everything your characters can make.
-- Rebuilt when recipes change.
function Rec.Producers()
  if Rec.producers then return Rec.producers end
  local out = {}
  for char, profs in pairs(Rec.All()) do
    for prof, list in pairs(profs) do
      for _, rec in pairs(list) do
        if rec.o and not out[rec.o] then out[rec.o] = { rec = rec, char = char, prof = prof } end
      end
    end
  end
  Rec.producers = out
  return out
end
R:Listen("RECIPES_UPDATED", function() Rec.producers = nil end)

-- What one unit of a mat costs: bought (vendor or AH) or made by one of your
-- characters from mats priced the same way, whichever is cheaper.
-- Returns each, src (as MatPrice, or "craft"), make = { char, prof, mats = { {id, qty, each, src} } } or nil.
function Rec.MatCost(id, depth)
  depth = depth or 0
  local each, src = Rec.MatPrice(id)
  local pr = depth < 3 and Rec.Producers()[id]
  if pr and pr.rec.m and #pr.rec.m > 0 then
    local made = ((pr.rec.a or 1) + (pr.rec.b or pr.rec.a or 1)) / 2
    local total, mats = 0, {}
    for _, m in ipairs(pr.rec.m) do
      local e2, s2, mk2 = Rec.MatCost(m[1], depth + 1)
      if not e2 then total = nil break end
      total = total + e2 * m[2]
      table.insert(mats, { id = m[1], qty = m[2], each = e2, src = s2, make = mk2 })
    end
    if total then
      local makeEach = total / made
      -- a little cheaper isn't worth the extra crafting: needs to save 1c or more
      if not each or makeEach < each - 0.5 then
        return makeEach, "craft", { char = pr.char, prof = pr.prof, made = made, mats = mats, buy = each, buySrc = src }
      end
    end
  end
  if each then return each, src end
  return nil
end

function Rec.Evaluate(rec)
  local db = R.modules.economy.db
  local e = { mats = {}, matsCost = 0, matsOwn = 0 }
  e.qty = ((rec.a or 1) + (rec.b or rec.a or 1)) / 2

  for _, mat in ipairs(rec.m or {}) do
    local id, qty = mat[1], mat[2]
    local sell = P.Sell(id)
    if sell == nil then e.pending = true end
    local each, src, make = Rec.MatCost(id)
    if not each then
      each, src = sell or 0, "none"
      e.missing = true
    end
    if src == "vendorE" or src == "avg" then e.approx = true end
    e.matsCost = e.matsCost + each * qty
    e.matsOwn = e.matsOwn + (sell or 0) * qty
    local buy, buySrc
    if make then buy, buySrc = Rec.MatPrice(id) end
    table.insert(e.mats, { id = id, qty = qty, each = each, src = src, sell = sell, make = make,
      buy = buy, buySrc = buySrc })
  end

  if rec.o then
    local sell = P.Sell(rec.o)
    if sell == nil then e.pending = true end
    if sell and sell > 0 then
      e.vendorEach = sell
      e.vendorOut = sell * e.qty
      e.vendorGain = e.vendorOut - e.matsCost
      e.ownGain = e.vendorOut - e.matsOwn
    end
    local ah, src, count = P.AH(rec.o)
    if ah then
      e.ahEach, e.ahSrc, e.ahCount = ah, src, count
      e.ahOut = ah * e.qty * (1 - P.Cut())
      e.ahGain = e.ahOut - e.matsCost
      if src == "avg" then e.approx = true end
    end

    -- craft it, disenchant it, sell the mats on the AH
    if db.disenchant ~= false and R.Disenchant and P.HasAH() then
      local de, info = R.Disenchant.Value(rec.o)
      if info and info.pending then e.pending = true end
      if de then
        e.deEach, e.deUnverified = de, info.unverified
        e.deOut = de * e.qty * (1 - P.Cut())
        e.deGain = e.deOut - e.matsCost
        e.deInfo = info
      end
    end
  end

  -- best route: vendor wins ties (it's guaranteed), then AH, then disenchant (an estimate)
  local routes = { { "vendor", e.vendorGain }, { "ah", e.ahGain }, { "de", e.deGain } }
  for _, r in ipairs(routes) do
    if r[2] and (not e.bestGain or r[2] > e.bestGain) then e.best, e.bestGain = r[1], r[2] end
  end
  return e
end
