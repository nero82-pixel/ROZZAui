-- Economy: disenchant shopping list. For every cloth and leather your
-- characters' recipes use, the most you can pay per unit and still break even
-- by crafting the best disenchantable item and disenchanting it:
--
--   pay up to = (disenchant value after AH cut and safety margin
--                - everything else the craft needs) / units of it per craft
--
-- Bolts, cured hides and other in-between mats you can make yourself are
-- traced back to the raw cloth or leather (Bolt of Linen Cloth = 2 Linen Cloth).
-- Thread, dyes, salt and the rest are priced at the cheapest place to buy them.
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

-- outputID -> { rec, char, prof } for everything your characters can make
local function Producers()
  local out = {}
  for char, profs in pairs(Rec.All()) do
    for prof, list in pairs(profs) do
      for _, rec in pairs(list) do
        if rec.o and not out[rec.o] then out[rec.o] = { rec = rec, char = char, prof = prof } end
      end
    end
  end
  return out
end

-- Flatten a recipe's mats: an in-between mat you can make from raw cloth or
-- leather is replaced by what goes into it. Returns { [id] = qty }, steps text.
local function Flatten(rec, producers)
  local flat, steps = {}, {}
  local function add(id, qty, depth)
    local pr = producers[id]
    if depth < 3 and pr then -- bolts count as cloth too: trace them back to raw cloth
      local leadsToRaw = false
      for _, m in ipairs(pr.rec.m or {}) do
        if Shop.IsRaw(m[1]) or producers[m[1]] then leadsToRaw = true end
      end
      if leadsToRaw then
        local made = ((pr.rec.a or 1) + (pr.rec.b or pr.rec.a or 1)) / 2
        table.insert(steps, { id = id, qty = qty, char = pr.char, prof = pr.prof })
        for _, m in ipairs(pr.rec.m or {}) do add(m[1], m[2] * qty / made, depth + 1) end
        return
      end
    end
    flat[id] = (flat[id] or 0) + qty
  end
  for _, m in ipairs(rec.m or {}) do add(m[1], m[2], 0) end
  return flat, steps
end

-- Build the list. Cached for 30 seconds.
-- Each entry: { id, max, via = { char, prof, name, out }, qty, deOut, others = { {id, qty, each} },
--               steps, unverified, ah, room }
function Shop.Build(force)
  if not force and Shop.cache and GetTime() - Shop.cacheAt < 30 then return Shop.cache end
  local best = {}
  if R.Disenchant and P.HasAH() and db().disenchant ~= false then
    local producers = Producers()
    local cut, margin = P.Cut(), (db().shopMargin or 10) / 100
    for char, profs in pairs(Rec.All()) do
      for prof, list in pairs(profs) do
        for _, rec in pairs(list) do
          local de, info
          if rec.o then de, info = R.Disenchant.Value(rec.o) end
          if de and info then
            local made = ((rec.a or 1) + (rec.b or rec.a or 1)) / 2
            local deOut = de * made * (1 - cut) * (1 - margin)
            local flat, steps = Flatten(rec, producers)
            -- price every mat; skip the recipe if a non-raw mat has no price
            local priced, ok = {}, true
            for id, qty in pairs(flat) do
              local each = Rec.MatPrice(id)
              if not each and not Shop.IsRaw(id) then ok = false end
              priced[id] = { id = id, qty = qty, each = each }
            end
            if ok then
              for id, me in pairs(priced) do
                if Shop.IsRaw(id) then
                  local others, list2, complete = 0, {}, true
                  for oid, o in pairs(priced) do
                    if oid ~= id then
                      if not o.each then complete = false break end
                      others = others + o.each * o.qty
                      table.insert(list2, o)
                    end
                  end
                  if complete then
                    local max = (deOut - others) / me.qty
                    if max > 0 and (not best[id] or max > best[id].max) then
                      best[id] = {
                        id = id, max = max, qty = me.qty, deOut = deOut, de = de, made = made,
                        others = list2, steps = steps, unverified = info.unverified,
                        via = { char = char, prof = prof, name = rec.n or P.Name(rec.o), out = rec.o },
                      }
                    end
                  end
                end
              end
            end
          end
        end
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
  Shop.cache, Shop.cacheAt, Shop.byID = list, GetTime(), best
  return list
end

function Shop.For(id)
  Shop.Build()
  return Shop.byID and Shop.byID[id]
end

R:Listen("PRICES_CHANGED", function() Shop.cache = nil end)
R:Listen("RECIPES_UPDATED", function() Shop.cache = nil end)
