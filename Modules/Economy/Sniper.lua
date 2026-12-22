-- Economy: auction house sniper.
--
-- Forever's auction house has no pages and no "newest first", so "watch the
-- last page" isn't possible. Instead, while the auction house is open and
-- watching is on, it browses the whole auction house every few seconds: one
-- request gives the lowest buyout of every item listed, so a fresh cheap
-- listing shows up as soon as it lowers that item's lowest price.
--
-- A find is:
--   list     an item on your snipe list at or under your price (or your share of its disenchant value)
--   vendor   a vendor pays more than the buyout (after your minimum profit)
--   de       gear whose disenchant value, after the AH cut, beats the buyout
-- Finds pop up beside the auction house with a Buy button. Buyouts only:
--   gear         one click buys that auction at its buyout
--   commodities  Buy asks the server for the exact total, Confirm buys it
-- Nothing is ever bought without your clicks.
local _, R = ...
local P = R.Prices
local IsSecret = R.IsSecret

local S = {}
R.Sniper = S

local AH = C_AuctionHouse
local function db() return R.modules.economy.db end

local function SortsByPrice()
  local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
  return { { sortOrder = order, reverseSort = false } }
end

---------------------------------------------------------------------------
-- Request queue: one auction house request at a time, only when the game's
-- request throttle is ready. Our own requests are marked so a search you make
-- yourself in the auction house pauses watching instead of being trampled.
---------------------------------------------------------------------------
S.queue = {}
local ours = false
local busyUntil = 0

-- A find's lookup (its listings) waits for nothing else, and nothing is sent
-- while its answer is on the way: a browse request sent meanwhile makes the
-- server drop the search, and the find sat on "Checking" until it timed out.
local LOOKUP_WAIT = 2.5
S.awaitUntil = 0

local function Ready()
  if not S.open then return false end
  if GetTime() < busyUntil then return false end
  if GetTime() < S.awaitUntil then return false end -- a lookup's answer is on the way
  return not AH.IsThrottledMessageSystemReady or AH.IsThrottledMessageSystemReady()
end

function S.Send(kind, fn)
  if kind == "search" then
    -- ahead of browse traffic, behind other lookups
    local at = 1
    while S.queue[at] and S.queue[at].kind == "search" do at = at + 1 end
    table.insert(S.queue, at, { kind = kind, fn = fn })
  else
    table.insert(S.queue, { kind = kind, fn = fn })
  end
  S.Pump()
end

-- a lookup answered: let the queue move on straight away
function S.Answered()
  if S.awaitUntil > 0 then
    S.awaitUntil = 0
    busyUntil = math.min(busyUntil, GetTime() + 0.1)
    S.Pump()
  end
end

local retrying = false
function S.Pump()
  if #S.queue == 0 then return end
  if not Ready() then
    -- not yet (our own spacing or the game's throttle): look again shortly
    if S.open and not retrying then
      retrying = true
      R:After(0.25, function() retrying = false; S.Pump() end)
    end
    return
  end
  local job = table.remove(S.queue, 1)
  ours = true
  local ok, err = pcall(job.fn)
  ours = false
  busyUntil = GetTime() + 0.4
  if ok and job.kind == "search" then S.awaitUntil = GetTime() + LOOKUP_WAIT end
  if not ok and R.db.debug then R:Print("sniper request failed: " .. tostring(err)) end
  if #S.queue > 0 and not retrying then
    retrying = true
    R:After(0.25, function() retrying = false; S.Pump() end)
  end
end

---------------------------------------------------------------------------
-- Watching loop
---------------------------------------------------------------------------
S.MAX_FINDS = 30 -- vendor/disenchant finds kept (your snipe list and rules don't count down)
S.finds = {}   -- key -> find
S.order = {}   -- keys, newest first
S.passes, S.items = 0, 0

function S.Interval() return db().snipeInterval or 5 end

---------------------------------------------------------------------------
-- Sound while watching: keep playing when the game is in the background, and
-- (optionally) only the chime. Your settings are saved first and put back
-- when watching stops, the auction house closes, or you log out; if the game
-- crashed mid-watch, they're put back at the next login.
---------------------------------------------------------------------------
local QUIET = { "Sound_EnableMusic", "Sound_EnableAmbience", "Sound_EnableSFX", "Sound_EnableDialog" }

function S.SoundOn()
  if R.db.snipeSoundSaved then return end
  local saved = { Sound_EnableSoundWhenGameIsInBG = GetCVar("Sound_EnableSoundWhenGameIsInBG") }
  local changed = false
  if db().snipeBG ~= false then SetCVar("Sound_EnableSoundWhenGameIsInBG", "1"); changed = true end
  if db().snipeQuiet ~= false then
    for _, cv in ipairs(QUIET) do saved[cv] = GetCVar(cv); SetCVar(cv, "0") end
    changed = true
  end
  if changed then R.db.snipeSoundSaved = saved end
end

function S.SoundBack()
  local saved = R.db.snipeSoundSaved
  if not saved then return end
  for cv, v in pairs(saved) do if v ~= nil then SetCVar(cv, v) end end
  R.db.snipeSoundSaved = nil
end

function S.Chime()
  if db().snipeSound == false then return end
  PlaySound(SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN or 5274, "Master")
end

S.loop = 0
function S.SetWatching(v)
  local was = S.watching
  S.watching = v and true or false
  db().snipeOn = S.watching
  if S.watching and not was then
    S.loop = S.loop + 1 -- one timer chain at a time
    S.SoundOn()
    S.Tick(S.loop)
  elseif not S.watching then
    S.SoundBack()
    -- stop now: drop queued requests and the check in progress; finds stay
    -- on screen (you can still buy them) but stop changing
    S.loop = S.loop + 1
    S.queue, S.inPass, S.awaitUntil = {}, false, 0
  end
  R:Fire("SNIPER_CHANGED")
end

function S.Tick(id)
  if id ~= S.loop or not (S.open and S.watching) then return end
  if S.YouAreBusy() then
    R:After(1, function() S.Tick(id) end)
    return
  end
  if not S.inPass then
    S.inPass = true
    S.passStarted = GetTime()
    S.checked = 0
    S.Send("browse", function()
      AH.SendBrowseQuery({ searchString = "", sorts = SortsByPrice(), filters = {}, itemClassFilters = {} })
    end)
  end
  -- next pass: interval after this one started (and only once it's done)
  R:After(S.Interval(), function()
    if S.inPass and GetTime() - (S.passStarted or 0) > 30 then S.inPass = false end -- stuck: start again
    S.Tick(id)
  end)
end

-- Read browse results; ask for more until we have them all.
function S.OnBrowse()
  if not S.inPass or not S.watching then return end
  if S.browseOurs == false then return end -- the results on screen are from your own search
  local list = AH.GetBrowseResults and AH.GetBrowseResults() or {}
  -- the list grows a page at a time: only look at what this page added
  if S.checkedPass ~= S.passes or #list < (S.checked or 0) then S.checkedPass, S.checked = S.passes, 0 end
  local from = (S.checked or 0) + 1
  S.checked = #list
  S.Check(list, from)
  if AH.HasFullBrowseResults and not AH.HasFullBrowseResults() then
    S.Send("more", function() AH.RequestMoreBrowseResults() end)
  else
    S.inPass = false
    S.passes = S.passes + 1
    S.items = #list
    S.lastPass = GetTime()
    R:Fire("SNIPER_CHANGED")
  end
end

---------------------------------------------------------------------------
-- What counts as a find
---------------------------------------------------------------------------
-- one find per item: different suffixes/levels of the same item count as one,
-- and the cheapest of them is the one offered
local function KeyOf(k) return tostring(k.itemID) end

-- Vendor and disenchant values, cached (the whole auction house is checked
-- every few seconds, so these are worked out once per item, then reused)
local sellCache, deCache = {}, {}
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local function SellOf(id)
  local v = sellCache[id]
  if v == nil then
    v = P.Sell(id)
    if v == nil then return nil end -- not loaded yet: try again next pass
    sellCache[id] = v
  end
  return v
end
local function DEOf(id)
  local c = deCache[id]
  if c and c.gen == P.gen and GetTime() - c.t < 120 then return c.v end
  local _, _, _, _, _, classID = GetItemInfoInstant(id)
  local v = false
  if classID == 2 or classID == 4 then -- weapons, armor
    local value, info = R.Disenchant.Value(id)
    if not value and info and info.pending then return false end -- not loaded yet: try again next pass
    v = value or false
  end
  deCache[id] = { v = v, t = GetTime(), gen = P.gen }
  return v
end

-- Your most for an item on the snipe list (nil: not on it). A Disenchant item
-- can follow the mats instead of a fixed price: a share of what it disenchants
-- for after the AH cut. With no price for its mats that's 0, so it's never found.
function S.DEPct(itemID)
  local p = db().snipeDEPct
  return p and p[itemID] and R.Disenchant and S.Why(itemID) == "de" and p[itemID] or nil
end
function S.ListMax(itemID)
  local l = db().snipeList
  local max = l and l[itemID]
  local pct = max and S.DEPct(itemID)
  if not pct then return max end
  local v = DEOf(itemID)
  return v and math.floor(v * (1 - P.Cut()) * pct / 100) or 0
end


-- The most one buy may cost: your cap (if set), and never more than you carry.
function S.Budget()
  local cap = db().snipeMaxSpend or 0
  local have = GetMoney()
  if cap > 0 then return math.min(cap, have) end
  return have
end

---------------------------------------------------------------------------
-- Rules: broad filters instead of one item at a time, e.g. "uncommon or
-- better gear, required level 20 to 30, up to 5g each" or "at most 70% of
-- its market value". A rule needs a max price, a market %, or both.
---------------------------------------------------------------------------
S.KINDS = { { id = "gear", label = "Gear" }, { id = "armor", label = "Armor" }, { id = "weapon", label = "Weapons" } }
S.QUALITIES = { 2, 3, 4 }
S.QUALITY_NAME = { [2] = "Uncommon", [3] = "Rare", [4] = "Epic" }
local QUALITY_HEX = { [2] = "1eff00", [3] = "0070dd", [4] = "a335ee" }
function S.QualityText(q, text)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  local hex = (c and c.hex) or ("|cff" .. (QUALITY_HEX[q] or "ffffff"))
  return hex .. (text or S.QUALITY_NAME[q] or "?") .. "|r"
end

-- quality, required level, item level and class: never change, so cached.
-- Not loaded yet: asked for, and tried again next pass.
local factsCache = {}
function S.ItemFacts(id)
  local c = factsCache[id]
  if c then return c end
  local name, _, q, ilvl, req, _, _, _, _, _, _, classID = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
  if not name or IsSecret(q) or IsSecret(req) then
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return nil
  end
  c = { q = q or 0, req = req or 0, ilvl = ilvl or 0, class = classID }
  factsCache[id] = c
  return c
end

local function KindOK(kind, class)
  if kind == "armor" then return class == 4 end
  if kind == "weapon" then return class == 2 end
  return class == 2 or class == 4
end

local mvCache = {}
local function MarketOf(id)
  local c = mvCache[id]
  if c and GetTime() - c.t < 120 then return c.v end
  local v = P.AHAvg(id) or false
  mvCache[id] = { v = v, t = GetTime() }
  return v
end

function S.RuleLabel(r)
  local kind = "gear"
  for _, k in ipairs(S.KINDS) do if k.id == r.kind then kind = k.label:lower() end end
  local parts = { S.QualityText(r.q or 2, (S.QUALITY_NAME[r.q or 2] or "?") .. "+") .. " " .. kind .. ", level " .. (r.lo or 1) .. "\226\128\147" .. (r.hi or 60) }
  if r.max and r.max > 0 then table.insert(parts, "up to " .. R.T.Money(r.max)) end
  if r.pct and r.pct > 0 then table.insert(parts, "\226\137\164" .. r.pct .. "% of market") end
  return table.concat(parts, ", ")
end

-- The first rule this item and price fit: rule, worth (each), most to pay (each)
function S.RuleFor(itemID, price)
  local rules = db().snipeRules
  if not rules or #rules == 0 then return nil end
  local facts
  for _, r in ipairs(rules) do
    if r.on ~= false then
      facts = facts or S.ItemFacts(itemID)
      if not facts then return nil end
      if facts.q >= (r.q or 2) and facts.req >= (r.lo or 1) and facts.req <= (r.hi or 60) and KindOK(r.kind, facts.class) then
        local limit, worth = math.huge, nil
        if r.max and r.max > 0 then limit, worth = r.max, r.max end
        if r.pct and r.pct > 0 then
          local mv = MarketOf(itemID)
          if mv then limit, worth = math.min(limit, math.floor(mv * r.pct / 100)), mv
          elseif not (r.max and r.max > 0) then limit = 0 end -- no market value and no max: can't judge it
        end
        if worth and price <= limit then return r, worth, limit end
      end
    end
  end
end

function S.AddRule(r)
  local d = db()
  d.snipeRules = d.snipeRules or {}
  r.on = true
  table.insert(d.snipeRules, r)
  R:Fire("SNIPER_CHANGED")
end

function S.RemoveRule(i)
  local rules = db().snipeRules
  if rules and rules[i] then table.remove(rules, i) end
  R:Fire("SNIPER_CHANGED")
end

-- Returns reason, profit (per unit), worth (per unit), rule, limit (per unit) or nil.
-- budget and cut can be handed in, when judging a whole page at once
function S.Judge(itemID, price, budget, cut)
  if price > (budget or S.Budget()) then return nil end -- can't afford even one
  local max = S.ListMax(itemID)
  if max and price <= max then return "list", max - price, max end
  local rule, rworth, rlimit = S.RuleFor(itemID, price)
  if rule then return "rule", rworth - price, rworth, rule, rlimit end
  -- profit must also be at least this share of what you pay (10s on 10g is 1%: not worth it)
  local minPct = (db().snipeMinPct or 0) / 100
  local function worthIt(profit, min) return profit >= min and profit >= price * minPct end
  if db().snipeVendor then
    local sell = SellOf(itemID)
    if sell and sell > 0 and worthIt(sell - price, db().snipeVendorMin or 10) then return "vendor", sell - price, sell end
  end
  if db().snipeDE and R.Disenchant then
    local v = DEOf(itemID)
    if v then
      local net = v * (1 - (cut or P.Cut()))
      if worthIt(net - price, db().snipeDEMin or 100) then return "de", net - price, net end
    end
  end
  return nil
end

function S.Check(list, from)
  local now = GetTime()
  local budget, cut = S.Budget(), P.Cut()
  for i = from or 1, #list do
    local r = list[i]
    local k = r.itemKey
    local price = r.minPrice
    if k and k.itemID and type(price) == "number" and price > 0 and not IsSecret(price)
       and not (k.battlePetSpeciesID and k.battlePetSpeciesID > 0) then
      local reason, profit, worth, rule, limit = S.Judge(k.itemID, price, budget, cut)
      local key = KeyOf(k)
      local f = S.finds[key]
      if f and (f.state == "quoting" or f.state == "quoted" or f.state == "buying" or f.state == "bought") then
        -- you're buying this one: leave it alone
      elseif reason and f and f.seenPass == S.passes and f.price <= price then
        -- a pricier variant of an item already found this pass: ignore
      elseif reason then
        if f then f.seenPass = S.passes end
        if not f or f.price ~= price then
          local fresh = not f
          f = f or { key = key }
          f.itemKey, f.commodity = k, nil
          f.itemID, f.price, f.reason, f.profit, f.worth = k.itemID, price, reason, profit, worth
          f.rule, f.limit = rule, limit
          f.total, f.at = r.totalQuantity, now
          f.seenPass = S.passes
          f.state, f.quote, f.auctionID, f.qty, f.lookTries = "new", nil, nil, nil, nil
          S.finds[key] = f
          if fresh then
            table.insert(S.order, 1, key)
            S.Chime()
          end
          S.Lookup(f)
        elseif reason == "list" and f.reason == "list" then
          f.worth, f.profit = worth, profit -- your max moved with the mats
        end
      elseif f and f.state ~= "bought" and f.seenPass ~= S.passes then
        S.Drop(key) -- gone or no longer cheap
      end
    end
  end
  -- keep the list manageable: the oldest vendor/disenchant finds go first.
  -- Never one you're buying, and never your snipe list or rules.
  local BUSY = { quoting = true, quoted = true, buying = true }
  local i = #S.order
  while #S.order > S.MAX_FINDS and i >= 1 do
    local key = S.order[i]
    local f = S.finds[key]
    if not (f and (BUSY[f.state] or f == S.pending or f.reason == "list" or f.reason == "rule")) then
      S.finds[key] = nil
      table.remove(S.order, i)
    end
    i = i - 1
  end
  R:Fire("SNIPER_CHANGED")
end

function S.Drop(key)
  S.finds[key] = nil
  for i, k in ipairs(S.order) do if k == key then table.remove(S.order, i) break end end
  R:Fire("SNIPER_CHANGED")
end

-- Finds, biggest profit first (snipe-list finds first of all)
function S.List()
  local out = {}
  for _, k in ipairs(S.order) do if S.finds[k] then table.insert(out, S.finds[k]) end end
  table.sort(out, function(a, b)
    if (a.reason == "list") ~= (b.reason == "list") then return a.reason == "list" end
    return (a.profit or 0) * (a.qty or 1) > (b.profit or 0) * (b.qty or 1)
  end)
  return out
end

---------------------------------------------------------------------------
-- Getting a find ready to buy: look up its listings
---------------------------------------------------------------------------
function S.IsCommodity(f)
  if f.commodity ~= nil then return f.commodity end
  local info = AH.GetItemKeyInfo and AH.GetItemKeyInfo(f.itemKey)
  if info and info.isCommodity ~= nil then f.commodity = info.isCommodity
  elseif AH.GetItemCommodityStatus then
    local st = AH.GetItemCommodityStatus(f.itemID)
    f.commodity = Enum and Enum.ItemCommodityStatus and st == Enum.ItemCommodityStatus.Commodity or false
  else
    f.commodity = false
  end
  return f.commodity
end

function S.Lookup(f, now)
  if not (S.watching or (now and S.open)) then return end
  f.state, f.since = "looking", GetTime()
  local job = function() AH.SendSearchQuery(f.itemKey, SortsByPrice(), true) end
  if now then
    table.insert(S.queue, 1, { kind = "search", fn = job }) -- straight after a buy: ahead of the rest
    S.Pump()
  else
    S.Send("search", job)
  end
end

-- The most to pay per unit for this find: the same rules as finding it
-- (minimum profit and minimum return %), so the buy step never pays more
-- than the find was worth.
local function Limit(f)
  if f.reason == "list" then return math.min(f.worth, S.ListMax(f.itemID) or f.worth) end -- (it may have moved since)
  if f.reason == "rule" then return f.limit or f.price end
  local min = f.reason == "vendor" and (db().snipeVendorMin or 10) or (db().snipeDEMin or 100)
  local pct = (db().snipeMinPct or 0) / 100
  return math.min(f.worth - min, f.worth / (1 + pct))
end

function S.OnCommodityResults(itemID)
  S.Answered()
  for _, f in pairs(S.finds) do
    if f.itemID == itemID and f.state == "looking" then
      -- cheapest units first, while each is under the limit, up to your
      -- snipe-list quantity and what your budget covers
      local limit, budget = Limit(f), S.Budget()
      local want = f.reason == "list" and db().snipeListQty and db().snipeListQty[itemID] or math.huge
      local qty, cost = 0, 0
      for i = 1, (AH.GetNumCommoditySearchResults(itemID) or 0) do
        local r = AH.GetCommoditySearchResultInfo(itemID, i)
        if not r or not r.unitPrice or r.unitPrice > limit then break end
        local avail = (r.quantity or 0) - (r.numOwnerItems or 0)
        local n = math.min(avail, want - qty, math.floor((budget - cost) / r.unitPrice))
        if n > 0 then qty, cost = qty + n, cost + n * r.unitPrice end
        if n < avail then break end -- out of budget or quantity
      end
      if qty > 0 then f.qty, f.cost, f.state, f.lookTries = qty, cost, "ready", nil else S.Drop(f.key) end
    end
  end
  R:Fire("SNIPER_CHANGED")
end

-- Gear and other items that don't stack: one click buys one auction at its
-- full buyout. (The auction house groups identical auctions, and their
-- "quantity" is how many there are, not a stack: don't divide by it.)
function S.OnItemResults(itemKey)
  S.Answered()
  for _, f in pairs(S.finds) do
    if f.state == "looking" and f.itemKey.itemID == (itemKey and itemKey.itemID)
       and not ((AH.GetNumItemSearchResults(f.itemKey) or 0) == 0
         and AH.HasFullItemSearchResults and not AH.HasFullItemSearchResults(f.itemKey)) then -- more on the way
      local limit, budget, best = Limit(f), S.Budget(), nil
      for i = 1, (AH.GetNumItemSearchResults(f.itemKey) or 0) do
        local r = AH.GetItemSearchResultInfo(f.itemKey, i)
        local cost = r and r.buyoutAmount
        if cost and cost <= limit and cost <= budget and not r.containsOwnerItem
           and (not best or cost < best.buyoutAmount) then
          best = r
        end
      end
      if best then
        -- how many auctions sit at that same lowest buyout (grouped ones count each)
        local avail = 0
        for i = 1, (AH.GetNumItemSearchResults(f.itemKey) or 0) do
          local r = AH.GetItemSearchResultInfo(f.itemKey, i)
          if r and r.buyoutAmount == best.buyoutAmount and not r.containsOwnerItem then avail = avail + math.max(r.quantity or 1, 1) end
        end
        f.avail = avail
        f.auctionID, f.buyout, f.qty, f.cost, f.state = best.auctionID, best.buyoutAmount, 1, best.buyoutAmount, "ready"
        f.lookTries = nil
        f.price = best.buyoutAmount
        f.profit = f.worth - best.buyoutAmount
      else
        S.Drop(f.key)
      end
    end
  end
  R:Fire("SNIPER_CHANGED")
end

---------------------------------------------------------------------------
-- Buying (only from your clicks)
---------------------------------------------------------------------------
function S.Buy(f)
  if f.state ~= "ready" then return end
  if S.IsCommodity(f) then
    S.pending = f
    f.state, f.since = "quoting", GetTime()
    AH.StartCommoditiesPurchase(f.itemID, f.qty)
  else
    if f.reason == "list" and f.buyout > Limit(f) then -- your max dropped since the lookup
      R:Print("sniper: " .. P.Name(f.itemID) .. " is over your max now. Skipped.")
      S.Drop(f.key)
      return
    end
    S.pending = f
    f.state, f.since = "buying", GetTime()
    AH.PlaceBid(f.auctionID, f.buyout)
  end
  R:Fire("SNIPER_CHANGED")
end

function S.Confirm(f)
  if f.state ~= "quoted" then return end
  f.state, f.since = "buying", GetTime()
  AH.ConfirmCommoditiesPurchase(f.itemID, f.qty)
  R:Fire("SNIPER_CHANGED")
end

function S.Cancel(f)
  if f.state == "quoted" or f.state == "quoting" then
    if AH.CancelCommoditiesPurchase then AH.CancelCommoditiesPurchase() end
  end
  S.pending = nil
  S.Drop(f.key)
end

function S.OnQuote(unit, total)
  local f = S.pending
  if not f or f.state ~= "quoting" then return end
  f.quote, f.quoteUnit = total, unit
  -- price moved past the limit since the lookup: don't offer it
  if unit and unit > Limit(f) then
    if AH.CancelCommoditiesPurchase then AH.CancelCommoditiesPurchase() end
    R:Print("sniper: " .. P.Name(f.itemID) .. " went up to " .. R.T.Money(unit) .. " each. Skipped.")
    S.pending = nil
    S.Drop(f.key)
    return
  end
  f.state, f.since = "quoted", GetTime()
  R:Fire("SNIPER_CHANGED")
end

function S.Bought(ok)
  local f = S.pending
  S.pending = nil
  if not f then return end
  if ok then
    S.Tag(f)
    R:Print("sniper: bought " .. (f.qty or 1) .. "\195\151 " .. P.Name(f.itemID) .. " for " .. R.T.Money(f.quote or f.buyout or 0) .. ".")
    -- snipe list with a quantity: count down what's still wanted
    if f.reason == "list" and db().snipeListQty and db().snipeListQty[f.itemID] then
      local left = db().snipeListQty[f.itemID] - (f.qty or 1)
      if left <= 0 then
        S.RemoveFromList(f.itemID)
        R:Print("sniper: got all the " .. P.Name(f.itemID) .. " you wanted; taken off your snipe list.")
        S.Drop(f.key)
        return
      end
      db().snipeListQty[f.itemID] = left
    end
    -- keep buying from the same pool: look again right away
    f.fails = 0
    f.quote, f.auctionID, f.buyout = nil, nil, nil
    if f.avail and f.avail > 0 then f.avail = f.avail - 1 end
    S.Lookup(f, true)
  else
    R:Print("sniper: couldn't buy " .. P.Name(f.itemID) .. " (someone may have beaten you to it). Checking for more.")
    S.Retry(f)
  end
  R:Fire("SNIPER_CHANGED")
end

---------------------------------------------------------------------------
-- Failsafes: nothing waits forever
---------------------------------------------------------------------------
-- A buy failed (or got no answer): look again, in case more are still
-- listed under your limit. Three failures in a row and it gives up on it.
function S.Retry(f)
  if S.pending == f then S.pending = nil end
  f.fails = (f.fails or 0) + 1
  f.quote, f.auctionID, f.buyout = nil, nil, nil
  if f.fails >= 3 or not S.open then
    if f.fails >= 3 then R:Print("sniper: giving up on " .. P.Name(f.itemID) .. " after 3 tries.") end
    S.Drop(f.key)
    return
  end
  S.Lookup(f, true)
end

local LIMITS = { looking = 4, quoting = 8, quoted = 30, buying = 10 }

function S.Watchdog()
  local now = GetTime()
  for _, f in pairs(S.finds) do
    local limit = LIMITS[f.state]
    if limit and f.since and now - f.since > limit then
      local name = P.Name(f.itemID)
      if f.state == "looking" then
        -- no answer: ask once more, straight away, then give up (likely gone)
        f.lookTries = (f.lookTries or 0) + 1
        if f.lookTries < 2 then S.Lookup(f, true) else S.Drop(f.key) end
      elseif f.state == "quoting" then
        if AH.CancelCommoditiesPurchase then pcall(AH.CancelCommoditiesPurchase) end
        R:Print("sniper: no price came back for " .. name .. ". Checking again.")
        S.Retry(f)
      elseif f.state == "quoted" then
        -- the server only holds a quoted price for a short while
        if AH.CancelCommoditiesPurchase then pcall(AH.CancelCommoditiesPurchase) end
        R:Print("sniper: the price for " .. name .. " ran out before you confirmed. Checking again.")
        f.fails = (f.fails or 0) - 1 -- not a failure as such: don't count it
        S.Retry(f)
      elseif f.state == "buying" then
        R:Print("sniper: no answer buying " .. name .. ". It may or may not have gone through (check your mail). Checking again.")
        S.Retry(f)
      end
    end
  end
end

-- The auction house said no (sold already, not enough money, etc.)
-- Errors that only come from posting or cancelling your own auctions, never
-- from buying (Enum.AuctionHouseError names, spaced and lowercased)
S.POST_ERRORS = {
  ["not enough items"] = true, ["repair item"] = true, ["used charges"] = true, ["quest item"] = true,
  ["bound item"] = true, ["conjured item"] = true, ["limited duration item"] = true, ["is bag"] = true,
  ["equipped bag"] = true, ["wrapped item"] = true, ["loot item"] = true, ["item bound to account until equip"] = true,
}

-- Is this error about the buy we're waiting on? Not when it's a posting error,
-- or when you posted or cancelled something yourself since the buy's last step.
function S.ErrorIsOurs(err, f)
  if type(err) == "string" and not IsSecret(err) and S.POST_ERRORS[err] then return false end
  if S.userActedAt and f and f.since and S.userActedAt >= f.since then return false end
  return true
end

function S.OnError(err)
  local f = S.pending
  if not f then return end
  if not S.ErrorIsOurs(err, f) then return end
  S.pending = nil
  local why = type(err) == "string" and not IsSecret(err) and err or "the auction house refused"
  if why:find("database") or why:find("not found") or why:find("item not") then why = "someone bought it first" end
  if why:find("money") then why = "not enough gold" end
  R:Print("sniper: couldn't buy " .. P.Name(f.itemID) .. " (" .. why .. "). Checking for more.")
  if AH.CancelCommoditiesPurchase and (f.state == "quoting" or f.state == "quoted") then pcall(AH.CancelCommoditiesPurchase) end
  S.Retry(f)
end

---------------------------------------------------------------------------
-- Tags: what each bought item was bought for, shown on its tooltip so you
-- don't disenchant something meant for a vendor (or the other way round).
-- A tag goes once you no longer have that item (after it reached your bags),
-- or after two weeks.
---------------------------------------------------------------------------
local TAG_DAYS = 14

local function Tags()
  R.db.snipeTags = R.db.snipeTags or {}
  return R.db.snipeTags
end

function S.Tag(f)
  local t = Tags()
  local old = t[f.itemID]
  local n = (f.qty or 1) + ((old and old.reason == f.reason and old.n) or 0)
  local each = f.cost and f.qty and f.qty > 0 and (f.cost / f.qty) or f.buyout or f.price
  t[f.itemID] = { reason = f.reason, n = n, each = math.floor((each or 0) + 0.5), worth = f.worth, at = time(),
                  rule = f.rule and S.RuleLabel(f.rule) or nil }
end

function S.TagFor(itemID)
  local tag = itemID and Tags()[itemID]
  if not tag then return nil end
  if time() - (tag.at or 0) > TAG_DAYS * 86400 then Tags()[itemID] = nil return nil end
  return tag
end

-- Drop tags for items you no longer have (only once they've been in your bags,
-- since bought items wait in the mail first).
function S.SweepTags()
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  for id, tag in pairs(Tags()) do
    local have = count(id, true) or 0
    if have > 0 then tag.seen = true
    elseif tag.seen then Tags()[id] = nil end
    if time() - (tag.at or 0) > TAG_DAYS * 86400 then Tags()[id] = nil end
  end
end

---------------------------------------------------------------------------
-- Snipe list
---------------------------------------------------------------------------
-- Why an item is on the list. It changes what a find shows (disenchant value
-- and mat prices, vendor price, or market value), not whether it's found.
S.WHY = {
  { id = "want", label = "Just want it" },
  { id = "de", label = "Disenchant" },
  { id = "vendor", label = "Vendor" },
  { id = "resell", label = "Resell on AH" },
}
S.WHY_LABEL = {}
for _, w in ipairs(S.WHY) do S.WHY_LABEL[w.id] = w.label end

function S.Why(itemID)
  local w = db().snipeWhy and db().snipeWhy[itemID]
  return S.WHY_LABEL[w or ""] and w or "want"
end

-- Remember what the disenchant mats cost now, so a find can show which way
-- they've moved since. Taken when the reason is set (or first priced).
local function SnapshotMats(itemID)
  local d = db()
  d.snipeAdded = d.snipeAdded or {}
  if not R.Disenchant then return false end
  local _, info = R.Disenchant.Value(itemID)
  if not (info and info.results) then return false end
  local mats = {}
  for i, r in ipairs(info.results) do
    if info.prices[i] then mats[r.itemID] = math.floor(info.prices[i] + 0.5) end
  end
  if not next(mats) then return false end
  d.snipeAdded[itemID] = { at = time(), mats = mats }
  return true
end

function S.SetWhy(itemID, why)
  local d = db()
  d.snipeWhy = d.snipeWhy or {}
  -- no longer following the mats, and never had a price of its own: keep what it was just now
  if why ~= "de" and d.snipeList and d.snipeList[itemID] == 0 then d.snipeList[itemID] = S.ListMax(itemID) end
  d.snipeWhy[itemID] = (why ~= "want") and why or nil
  if why == "de" then
    if not (d.snipeAdded and d.snipeAdded[itemID]) then SnapshotMats(itemID) end
  elseif d.snipeAdded then
    d.snipeAdded[itemID] = nil
  end
  R:Fire("SNIPER_CHANGED")
end

-- Follow the mats: your max is pct % of what it disenchants for. nil: your fixed price
function S.SetDEPct(itemID, pct)
  local d = db()
  d.snipeDEPct = d.snipeDEPct or {}
  d.snipeDEPct[itemID] = pct
  if pct then S.SetWhy(itemID, "de") else R:Fire("SNIPER_CHANGED") end
end

-- pct: follow the mats instead of a price (maxEach can then be 0)
function S.AddToList(itemID, maxEach, qty, why, pct)
  local d = db()
  d.snipeList = d.snipeList or {}
  d.snipeListQty = d.snipeListQty or {}
  d.snipeDEPct = d.snipeDEPct or {}
  d.snipeDEPct[itemID] = pct
  if pct then why = "de" end
  d.snipeList[itemID] = maxEach
  d.snipeListQty[itemID] = qty
  if d.snipeAdded then d.snipeAdded[itemID] = nil end -- fresh start for the mat prices
  S.SetWhy(itemID, why or "want")
end

function S.RemoveFromList(itemID)
  local d = db()
  if d.snipeList then d.snipeList[itemID] = nil end
  if d.snipeListQty then d.snipeListQty[itemID] = nil end
  if d.snipeWhy then d.snipeWhy[itemID] = nil end
  if d.snipeDEPct then d.snipeDEPct[itemID] = nil end
  if d.snipeAdded then d.snipeAdded[itemID] = nil end
  R:Fire("SNIPER_CHANGED")
end

-- Are the disenchant mats falling? Compares what the mats are worth now with
-- what they'd be worth at their 7-day average (Goldwright), or, without one,
-- at the prices when you put the item on your list. Sets on o:
--   drop     how much lower the mats are now, 0.12 = 12% (nil: nothing to compare)
--   falling  drop is at least S.FALL_PCT
--   trendFrom "7-day average" | "when added"
--   worst    the mat that fell most (m.base = its price then)
S.FALL_PCT = 10
function S.MatTrend(o)
  local now, base, compared, used7 = 0, 0, false, false
  local gw = P.Source and P.Source() == "goldwright" and P.GWSide
  for _, m in ipairs(o.mats or {}) do
    if m.price then
      local weight = m.chance / 100 * (m.min + m.max) / 2
      local side = gw and P.GWSide(m.id)
      local avg7 = side and type(side.avg7) == "number" and side.avg7 > 0 and side.avg7 or nil
      m.avg7 = avg7
      m.base = avg7 or m.was
      if avg7 then used7 = true end
      if m.base then compared = true end
      now = now + weight * m.price
      base = base + weight * (m.base or m.price)
      if m.base and m.base > 0 then
        m.drop = (m.base - m.price) / m.base
        if not o.worst or m.drop > o.worst.drop then o.worst = m end
      end
    end
  end
  if not compared or base <= 0 then return end
  o.drop = (base - now) / base
  o.falling = o.drop * 100 >= S.FALL_PCT
  o.trendFrom = used7 and "7-day average" or "when added"
end

-- What a snipe-list item is worth to you right now, for its reason:
--   { why, worth = per unit after the AH cut (or vendor price), what = "DE" | "vendor" | "market",
--     max = your snipe max, under = worth < max (your max no longer pays),
--     mats = { { id, chance, min, max, price, was, value } }, main = the mat that matters most }
-- nil for "Just want it", or when there's no price to go on.
function S.Outlook(itemID)
  local why = S.Why(itemID)
  local max = S.ListMax(itemID)
  local o = { why = why, max = max }
  if why == "de" then
    if not R.Disenchant then return nil end
    local total, info = R.Disenchant.Value(itemID)
    if not total then return nil end
    local added = db().snipeAdded and db().snipeAdded[itemID]
    if not added then SnapshotMats(itemID); added = db().snipeAdded and db().snipeAdded[itemID] end
    o.worth, o.what, o.unverified = total * (1 - P.Cut()), "DE", info.unverified
    o.mats = {}
    for i, r in ipairs(info.results) do
      local m = { id = r.itemID, chance = r.chance, min = r.minQuantity, max = r.maxQuantity, price = info.prices[i],
        was = added and added.mats and added.mats[r.itemID] }
      m.value = (m.price or 0) * r.chance / 100 * (r.minQuantity + r.maxQuantity) / 2
      table.insert(o.mats, m)
      if not o.main or m.value > o.main.value then o.main = m end
    end
    o.since = added and added.at
    S.MatTrend(o)
  elseif why == "vendor" then
    local sell = P.Sell(itemID)
    if not sell or sell <= 0 then return nil end
    o.worth, o.what = sell, "vendor"
  elseif why == "resell" then
    local mv = P.AHAvg(itemID)
    if not mv then return nil end
    o.worth, o.what = mv * (1 - P.Cut()), "market"
  else
    return nil
  end
  o.under = max ~= nil and o.worth < max
  return o
end

-- "1g 20s 5c", "50s", "75c", or a bare number in gold ("1.5" = 1g 50s).
-- A bare number after a unit is the next unit down: "1g 50" = 1g 50s,
-- "3s 20" = 3s 20c. Anything it can't read (a bare number after copper,
-- two of the same unit, other text) gives nil rather than a wrong price.
local UNIT = { g = 10000, s = 100, c = 1 }
local NEXT = { g = "s", s = "c" }
function S.ParseMoney(text)
  if type(text) ~= "string" then return nil end
  text = text:lower():gsub(",", "."):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return nil end
  local total, last, used, pos = 0, nil, {}, 1
  while pos <= #text do
    local s1, e1, num, unit = text:find("^%s*([%d%.]+)%s*([gsc]?)", pos)
    if not s1 then return nil end -- something that isn't a number or g/s/c
    local n = tonumber(num)
    if not n then return nil end
    if unit == "" then
      if last == nil then unit = "g"           -- "1.5" on its own: gold
      else unit = NEXT[last] end               -- "1g 50": silver
      if not unit then return nil end          -- "5c 3": no unit below copper
    end
    if used[unit] then return nil end
    used[unit], last = true, unit
    total = total + n * UNIT[unit]
    pos = e1 + 1
  end
  return math.floor(total + 0.5)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
function S.Init()
  AH = AH or C_AuctionHouse
  if S.inited or not AH then return end
  S.inited = true
  S.SoundBack() -- left changed by a crash mid-watch
  R:On("BAG_UPDATE_DELAYED", function()
    if S.sweepPending then return end
    S.sweepPending = true
    R:After(2, function() S.sweepPending = false; S.SweepTags() end)
  end)
  R:On("PLAYER_LOGOUT", S.SoundBack)
  R:On("AUCTION_HOUSE_SHOW", function()
    S.open = true
    S.finds, S.order, S.queue = {}, {}, {}
    S.browseOurs, S.pausedUntil = nil, nil
    -- always starts stopped: watching only when you press Start watching
    S.watching, db().snipeOn = false, false
    R:Fire("SNIPER_CHANGED")
  end)
  R:On("AUCTION_HOUSE_CLOSED", function()
    if S.watching then S.SetWatching(false) end -- closing the auction house stops watching
    db().snipeOn = false
    S.open, S.inPass, S.pending, S.awaitUntil = false, false, nil, 0
    S.watching = false
    S.SoundBack()
    S.queue = {}
    R:Fire("SNIPER_CHANGED")
  end)
  R:On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", S.OnBrowse)
  R:On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", S.OnBrowse)
  R:On("AUCTION_HOUSE_BROWSE_FAILURE", function() S.inPass = false end)
  R:On("COMMODITY_SEARCH_RESULTS_UPDATED", S.OnCommodityResults)
  R:On("ITEM_SEARCH_RESULTS_UPDATED", S.OnItemResults)
  R:On("COMMODITY_PRICE_UPDATED", S.OnQuote)
  R:On("COMMODITY_PRICE_UNAVAILABLE", function() if S.pending then S.Retry(S.pending) end end)
  R:On("COMMODITY_PURCHASE_SUCCEEDED", function() S.Bought(true) end)
  R:On("COMMODITY_PURCHASE_FAILED", function() S.Bought(false) end)
  R:On("AUCTION_HOUSE_PURCHASE_COMPLETED", function() S.Bought(true) end)
  R:On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", S.Pump)
  R:On("AUCTION_HOUSE_SHOW_ERROR", function(code)
    local msg = code
    if type(code) == "number" and Enum and Enum.AuctionHouseError then
      for name, v in pairs(Enum.AuctionHouseError) do if v == code then msg = name:gsub("(%l)(%u)", "%1 %2"):lower() end end
    end
    S.OnError(msg)
  end)
  R:On("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", function() end)
  R:Every(1, function() if S.open then S.Watchdog() end end)
  R:On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function()
    busyUntil = GetTime() + 5 -- the server dropped one: back off
    if R.db.debug then R:Print("sniper: the auction house dropped a request; slowing down.") end
  end)
  -- a search you make yourself in the auction house pauses watching for 10s,
  -- and the pass in progress is dropped so your results aren't read as its
  for _, fn in ipairs({ "SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery" }) do
    if AH[fn] then
      hooksecurefunc(AH, fn, function()
        if fn == "SendBrowseQuery" then S.browseOurs = ours end
        if not ours then S.YouSearched() end
      end)
    end
  end
  -- posting or cancelling your own auctions: their errors aren't a buy failing
  for _, fn in ipairs({ "PostItem", "PostCommodity", "CancelAuction" }) do
    if AH[fn] then hooksecurefunc(AH, fn, function() S.userActedAt = GetTime() end) end
  end
end

S.PAUSE_SECS = 10
function S.YouSearched()
  S.pausedUntil = GetTime() + S.PAUSE_SECS
  if S.inPass then
    S.inPass = false
    local keep = {}
    for _, job in ipairs(S.queue) do if job.kind ~= "browse" and job.kind ~= "more" then keep[#keep + 1] = job end end
    S.queue = keep
  end
end

-- Watching waits while you're using the auction house: for a while after your
-- own search, and while the pointer is over the auction house's Browse
-- results (so the list doesn't change under you).
function S.YouAreBusy()
  if S.pausedUntil and GetTime() < S.pausedUntil then return true end
  local list = type(AuctionHouseFrame) == "table" and AuctionHouseFrame.BrowseResultsFrame
  if type(list) ~= "table" or type(list.IsMouseOver) ~= "function" then return false end
  local ok, over = pcall(function() return list:IsVisible() and list:IsMouseOver() end)
  return ok and over == true
end
