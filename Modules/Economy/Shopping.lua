-- Economy: disenchant shopping list. For every cloth and leather your
-- characters' recipes use, the most you can pay per unit and still break even
-- by crafting the best disenchantable item and disenchanting it:
--
--   pay up to = (disenchant value after AH cut and safety margin
--                - everything else the craft needs) / units of it per craft
--
-- Bolts, cured hides and other in-between mats you can make yourself are
-- traced back to the raw cloth or leather (Bolt of Linen Cloth = 2 Linen Cloth).
-- Every other mat is bought or made, whichever is cheaper (thread, dyes and
-- salt at the cheapest place to buy them).
local _, R = ...
local P, Rec = R.Prices, R.Recipes
local Shop = {}
R.Shopping = Shop

local function db() return R.modules.economy.db end

local TRADE_GOODS, CLOTH, LEATHER = 7, 5, 6

-- Cloth or leather (raw, or a bolt/cured hide nobody on your account can make)
function Shop.IsRaw(id)
  -- thread, dyes, salt: things a vendor sells are supplies, not what you shop for
  local buy, est = P.Buy(id)
  if buy and not est then return false end
  local name = P.Name(id)
  if name:find("Thread") or name:find("Dye") or name:find("Salt") then return false end
  local _, _, _, _, _, classID, subclassID = P.GetItemInfoInstant(id)
  if classID == TRADE_GOODS and (subclassID == CLOTH or subclassID == LEATHER) then return true end
  if classID == nil then
    return name:find(" Cloth$") ~= nil or name:find(" Leather$") ~= nil or name:find(" Hide$") ~= nil
  end
  return false
end

-- What a craft costs, for one shopping-list row (one cloth or leather, the
-- "target"). Every other mat is bought or made, whichever is cheaper; an
-- in-between mat is always made when that's how the target goes into the
-- craft (Cured Medium Hide from Medium Hide). So Medium Leather you'd rather
-- buy isn't turned into Light Leather and Ruined Leather Scraps.
-- acc = { x = target units used, cost = everything else, buys = { [id] = { id, qty, each } },
--         steps = { made first }, ok = false if something has no price }
local function NewAcc() return { x = 0, cost = 0, buys = {}, steps = {}, ok = true } end
local function Merge(a, b)
  a.x, a.cost, a.ok = a.x + b.x, a.cost + b.cost, a.ok and b.ok
  for id, bq in pairs(b.buys) do
    local t = a.buys[id]
    if t then t.qty = t.qty + bq.qty else a.buys[id] = { id = id, qty = bq.qty, each = bq.each } end
  end
  for _, s in ipairs(b.steps) do table.insert(a.steps, s) end
end

local function Cost(id, qty, target, producers, depth)
  local acc = NewAcc()
  if id == target then acc.x = qty return acc end
  local make
  local pr = depth < 3 and producers[id]
  if pr then
    make = NewAcc()
    local made = ((pr.rec.a or 1) + (pr.rec.b or pr.rec.a or 1)) / 2
    table.insert(make.steps, { id = id, qty = qty, char = pr.char, prof = pr.prof })
    for _, m in ipairs(pr.rec.m or {}) do Merge(make, Cost(m[1], m[2] * qty / made, target, producers, depth + 1)) end
    if make.ok and make.x > 0 then return make end -- the target goes in this way: make it
  end
  local each = Rec.MatPrice(id)
  local buy = each and each * qty
  if make and make.ok and (not buy or make.cost < buy) then return make end -- cheaper to make
  if buy then
    acc.cost, acc.buys[id] = buy, { id = id, qty = qty, each = each }
  else
    acc.ok = false
  end
  return acc
end

-- Every cloth or leather a craft could use, made-into-something included
local function Raws(rec, producers)
  local seen, out = {}, {}
  local function walk(id, depth)
    if seen[id] then return end
    seen[id] = true
    if Shop.IsRaw(id) then table.insert(out, id) end
    local pr = depth < 3 and producers[id]
    if pr then for _, m in ipairs(pr.rec.m or {}) do walk(m[1], depth + 1) end end
  end
  for _, m in ipairs(rec.m or {}) do walk(m[1], 0) end
  return out
end

-- Work the whole list out. rest() is called after each recipe worth anything.
-- Each entry: { id, max, via = { char, prof, name, out }, qty, deOut, others = { {id, qty, each} },
--               steps, unverified, ah, room }
local function Work(rest)
  P.Kept()
  local gen = P.gen -- as prices were at the start: if they change on the way it's made again
  local best = {}
  if R.Disenchant and P.HasAH() and db().disenchant ~= false then
    local producers = Rec.Producers()
    local cut, margin = P.Cut(), (db().shopMargin or 10) / 100
    -- a plain list first: recipes can be learned between two slices
    local todo = {}
    for char, profs in pairs(Rec.All()) do
      for prof, list in pairs(profs) do
        for _, rec in pairs(list) do todo[#todo + 1] = { rec, char, prof } end
      end
    end
    for _, t in ipairs(todo) do
      local rec, char, prof = t[1], t[2], t[3]
      local de, info
      if rec.o then de, info = R.Disenchant.Value(rec.o) end
      if de and info then
        local made = ((rec.a or 1) + (rec.b or rec.a or 1)) / 2
        local deOut = de * made * (1 - cut) * (1 - margin)
        for _, id in ipairs(Raws(rec, producers)) do
          local acc = NewAcc()
          for _, m in ipairs(rec.m or {}) do Merge(acc, Cost(m[1], m[2], id, producers, 0)) end
          if acc.ok and acc.x > 0 then
            local max = (deOut - acc.cost) / acc.x
            if max > 0 and (not best[id] or max > best[id].max) then
              local others = {}
              for _, o in pairs(acc.buys) do table.insert(others, o) end
              table.sort(others, function(a, b) return a.each * a.qty > b.each * b.qty end)
              best[id] = {
                id = id, max = max, qty = acc.x, deOut = deOut, de = de, made = made,
                others = others, steps = acc.steps, unverified = info.unverified,
                via = { char = char, prof = prof, name = rec.n or P.Name(rec.o), out = rec.o },
              }
            end
          end
        end
        if rest then rest() end
      end
    end
  end
  local list = {}
  for _, e in pairs(best) do
    e.ah = P.AHMin(e.id)
    e.room = e.ah and (e.max - e.ah) or nil
    table.insert(list, e)
  end
  table.sort(list, function(a, b)
    local ga, gb = a.room and a.room >= 0, b.room and b.room >= 0
    if ga ~= gb then return ga end
    if ga then return a.room / a.max > b.room / b.max end
    return a.max > b.max
  end)
  Shop.cache, Shop.cacheAt, Shop.byID, Shop.gen = list, GetTime(), best, gen
  return list
end

-- The list, up to date (for the Shopping page)
function Shop.Build(force)
  if not force and Shop.cache and Shop.gen == P.gen and GetTime() - Shop.cacheAt < 30 then return Shop.cache end
  if force then Rec.producers = nil; P.Forget() end -- read everything again
  Shop.job = nil
  return Work()
end

-- The same a few milliseconds a frame, so pointing at a cloth never stutters
local SLICE_MS = 2
local function Slice()
  local job = Shop.job
  if not job then return end
  local t0 = debugprofilestop and debugprofilestop() or 0
  repeat
    local ok, err = coroutine.resume(job)
    if not ok then Shop.job = nil; error(err, 0) end
  until coroutine.status(job) == "dead" or not debugprofilestop or debugprofilestop() - t0 > SLICE_MS
  if coroutine.status(job) == "dead" then Shop.job = nil else R:After(0, Slice) end
end
function Shop.Later()
  if Shop.job then return end
  Shop.job = coroutine.create(function() Work(coroutine.yield) end)
  R:After(0, Slice)
end

-- For tooltips: what the last list says about this item. If prices or recipes
-- changed since (or it's five minutes old) a new one is made behind the scenes.
function Shop.For(id)
  if not Shop.cache or Shop.gen ~= P.gen or GetTime() - Shop.cacheAt > 300 then Shop.Later() end
  return Shop.byID and Shop.byID[id]
end

-- start again if it's being made from what just changed
local function Stale() Shop.cache, Shop.job = nil, nil end
R:Listen("PRICES_CHANGED", Stale)
R:Listen("RECIPES_UPDATED", Stale)
