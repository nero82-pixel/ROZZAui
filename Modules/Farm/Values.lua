-- Farming: what one unit of an item is worth, three ways.
--   vendor  sell to a vendor (guaranteed baseline)
--   ah      cheapest AH listing, after cut
--   craft   best recipe any of your characters knows that uses it:
--           (what the crafted item sells for - what the other mats cost) / units used
--           worked out both ways: crafted item to a vendor, or on the AH
local _, R = ...
local P, Rec = R.Prices, R.Recipes
local V = {}
R.FarmValues = V

-- matID -> { { char, prof, recipeID, rec }, ... }
function V:Index()
  if self.index and self.indexAge and GetTime() - self.indexAge < 30 then return self.index end
  local idx = {}
  for char, profs in pairs(Rec.All()) do
    for prof, list in pairs(profs) do
      for id, rec in pairs(list) do
        for _, m in ipairs(rec.m or {}) do
          idx[m[1]] = idx[m[1]] or {}
          table.insert(idx[m[1]], { char = char, prof = prof, recipeID = id, rec = rec })
        end
      end
    end
  end
  self.index, self.indexAge = idx, GetTime()
  return idx
end

-- Item values are reused for this long: the tracker, the strip and the farm
-- page all ask every second, and each value is many price lookups.
V.CACHE_SECS = 30
V.cache = {}
function V:Invalidate() self.index = nil; self.cache = {} end
R:Listen("PRICES_CHANGED", function() V.cache = {} end)

-- Best craft route for one unit of itemID. Returns
-- { vendor = perUnit|nil, ah = perUnit|nil, vendorVia = use, ahVia = use } where use = { char, prof, name, out }
function V:Craft(itemID)
  local uses = self:Index()[itemID]
  if not uses then return nil end
  local best = {}
  for _, u in ipairs(uses) do
    local e = Rec.Evaluate(u.rec)
    local myEach, myQty
    for _, m in ipairs(e.mats) do
      if m.id == itemID then myEach, myQty = m.each, m.qty end
    end
    if myQty and myQty > 0 then
      local others = e.matsCost - (myEach or 0) * myQty
      local via = { char = u.char, prof = u.prof, name = u.rec.n or P.Name(u.rec.o), out = u.rec.o, qty = myQty }
      if e.vendorOut then
        local per = (e.vendorOut - others) / myQty
        if not best.vendor or per > best.vendor then best.vendor, best.vendorVia = per, via end
      end
      if e.ahOut then
        local per = (e.ahOut - others) / myQty
        if not best.ah or per > best.ah then best.ah, best.ahVia = per, via end
      end
    end
  end
  if not best.vendor and not best.ah then return nil end
  return best
end

-- All values for one unit, plus the single best route
function V:Item(itemID)
  local c = self.cache[itemID]
  if c and GetTime() - c.t < self.CACHE_SECS then return c.v end
  local v = self:Work(itemID)
  if not v.pending then self.cache[itemID] = { v = v, t = GetTime() } end
  return v
end

function V:Work(itemID)
  local v = {}
  local sell = P.Sell(itemID)
  v.pending = sell == nil
  v.vendor = sell or 0
  local ah, src, count = P.AH(itemID)
  if ah then v.ah, v.ahSrc, v.ahCount = ah * (1 - P.Cut()), src, count end
  v.craft = self:Craft(itemID)

  -- best guaranteed (vendor) route: sell raw or craft then vendor
  v.safe, v.safeRoute = v.vendor, "vendor"
  if v.craft and v.craft.vendor and v.craft.vendor > v.safe then v.safe, v.safeRoute = v.craft.vendor, "craftVendor" end

  -- best overall
  v.best, v.bestRoute = v.safe, v.safeRoute
  if v.ah and v.ah > v.best then v.best, v.bestRoute = v.ah, "ah" end
  if v.craft and v.craft.ah and v.craft.ah > v.best then v.best, v.bestRoute = v.craft.ah, "craftAH" end
  return v
end

V.ROUTE_LABEL = {
  vendor = "Vendor",
  ah = "AH",
  craftVendor = "Craft, vendor",
  craftAH = "Craft, AH",
}
