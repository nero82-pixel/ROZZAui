-- Info strip: gold ledger. Splits this session's gold in and out by where it
-- happened (auction house, vendor, mailbox, other) and tracks money you're
-- still waiting on from the auction house:
--   sold    auctions the AH lists as Sold but hasn't mailed yet (read when you
--           visit the AH; your own auction list is asked for once per visit)
--   mail    sale money sitting in your mailbox, not collected yet
--   pending sales announced in chat since your last AH visit (amount unknown)
-- Waiting-on totals are kept per character, so alts' money shows too.
local _, R = ...
local L = {}
R.GoldLedger = L

local CATS = { "ah", "vendor", "mail", "other" }
L.LABELS = { ah = "Auction house", vendor = "Vendors and repairs", mail = "Mail", other = "Other" }

local at = {}        -- open windows: ah, vendor, mail
local last           -- money at the last PLAYER_MONEY
local mailSeller = 0 -- sale money in the mailbox at the last inbox read
local mailClaimed = 0
local mailCredit = 0 -- sale money that left the mailbox before PLAYER_MONEY said so

local function Me()
  local D = R.BagData
  return (D and D.Me and D.Me()) or UnitName("player") or "?"
end

local function Store()
  R.db.goldLedger = R.db.goldLedger or { chars = {} }
  local s = R.db.goldLedger
  s.chars = s.chars or {}
  return s
end

function L.Char(name)
  local chars = Store().chars
  name = name or Me()
  chars[name] = chars[name] or { sold = {}, mail = 0, mailN = 0, pending = 0 }
  local c = chars[name]
  c.sold = c.sold or {}
  return c
end

local function NewSession()
  local s = { start = GetMoney(), at = time(), spent = {}, earned = {} }
  for _, k in ipairs(CATS) do s.spent[k], s.earned[k] = 0, 0 end
  return s
end

function L.Session()
  if not R.char.goldSession then R.char.goldSession = NewSession() end
  return R.char.goldSession
end

local function Cut()
  local P = R.Prices
  if P and P.Cut and R.modules.economy and R.modules.economy.db then return P.Cut() end
  return 0.05
end

---------------------------------------------------------------------------
-- Money in and out
---------------------------------------------------------------------------
local function OnMoney()
  local now = GetMoney()
  if not last then last = now; return end
  local delta = now - last
  last = now
  if delta == 0 then return end
  local s = L.Session()
  local cat = (at.ah and "ah") or (at.vendor and "vendor") or (at.mail and "mail") or "other"
  if delta < 0 then
    s.spent[cat] = (s.spent[cat] or 0) - delta
  else
    -- money taken from an auction sale mail counts as auction house income
    local avail = mailCredit + math.max(0, mailSeller - mailClaimed)
    if at.mail and avail > 0 then
      local fromAH = math.min(delta, avail)
      local fromCredit = math.min(fromAH, mailCredit)
      mailCredit = mailCredit - fromCredit
      mailClaimed = mailClaimed + (fromAH - fromCredit)
      s.earned.ah = (s.earned.ah or 0) + fromAH
      delta = delta - fromAH
    end
    if delta > 0 then s.earned[cat] = (s.earned[cat] or 0) + delta end
  end
end

---------------------------------------------------------------------------
-- Your auctions
---------------------------------------------------------------------------
local SOLD = Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1

local function ReadOwned()
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumOwnedAuctions and AH.GetOwnedAuctionInfo) then return end
  local n = AH.GetNumOwnedAuctions() or 0
  local sold = {}
  for i = 1, n do
    local a = AH.GetOwnedAuctionInfo(i)
    if a and a.status == SOLD and not R.IsSecret(a.buyoutAmount) and not R.IsSecret(a.bidAmount) then
      local qty = a.quantity or 1
      local gross
      if a.buyoutAmount then
        local commodity
        local info = a.itemKey and AH.GetItemKeyInfo and AH.GetItemKeyInfo(a.itemKey)
        if info and info.isCommodity ~= nil then
          commodity = info.isCommodity
        else
          local id = a.itemKey and a.itemKey.itemID
          local _, _, _, _, _, _, _, maxStack = (C_Item and C_Item.GetItemInfo or GetItemInfo)(id or 0)
          commodity = (maxStack or 1) > 1
        end
        -- buyoutAmount is per unit for commodities, per auction for other items
        gross = commodity and a.buyoutAmount * qty or a.buyoutAmount
      else
        gross = a.bidAmount
      end
      if gross and gross > 0 then
        local name = a.itemLink and a.itemLink:match("%[(.-)%]")
        if (not name or name == "") and a.itemKey then
          name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(a.itemKey.itemID)) or ("Item " .. a.itemKey.itemID)
        end
        table.insert(sold, { name = name or "?", net = math.floor(gross * (1 - Cut()) + 0.5), qty = qty })
      end
    end
  end
  local c = L.Char()
  c.sold, c.soldAt, c.pending = sold, time(), 0
end

local function QueryOwned()
  local AH = C_AuctionHouse
  if not (AH and AH.QueryOwnedAuctions) then return end
  local sorts = {}
  if Enum and Enum.AuctionHouseSortOrder then
    sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } }
  end
  pcall(AH.QueryOwnedAuctions, sorts)
end

---------------------------------------------------------------------------
-- Mailbox
---------------------------------------------------------------------------
local function ReadMail()
  if not (GetInboxNumItems and GetInboxHeaderInfo and GetInboxInvoiceInfo) then return end
  local total, n, names = 0, 0, {}
  for i = 1, (GetInboxNumItems() or 0) do
    local _, _, _, _, money = GetInboxHeaderInfo(i)
    local kind, itemName = GetInboxInvoiceInfo(i)
    if kind == "seller" and type(money) == "number" and money > 0 then
      total, n = total + money, n + 1
      if itemName then names[itemName] = (names[itemName] or 0) + 1 end
    end
  end
  local c = L.Char()
  c.mail, c.mailN, c.mailAt = total, n, time()
  -- sales that have reached the mailbox are no longer "sold, waiting"
  if next(names) then
    for i = #c.sold, 1, -1 do
      local nm = c.sold[i].name
      if names[nm] and names[nm] > 0 then names[nm] = names[nm] - 1; table.remove(c.sold, i) end
    end
  end
  mailCredit = mailCredit + math.max(0, mailSeller - total - mailClaimed)
  mailSeller, mailClaimed = total, 0
end

---------------------------------------------------------------------------
-- Sale messages
---------------------------------------------------------------------------
local salePattern
local function OnSystem(msg)
  if type(msg) ~= "string" or R.IsSecret(msg) then return end
  if not salePattern then
    local t = ERR_AUCTION_SOLD_S or "A buyer has been found for your auction of %s."
    local esc = t:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    salePattern = "^" .. esc:gsub("%%s", "(.+)") .. "$"
  end
  local ok, hit = pcall(string.match, msg, salePattern)
  if ok and hit then
    local c = L.Char()
    c.pending = (c.pending or 0) + 1
  end
end

---------------------------------------------------------------------------
-- Totals
---------------------------------------------------------------------------
-- { sold, soldN, mail, mailN, pending, total, soldAt, mailAt } for one character
function L.Incoming(name)
  local c = L.Char(name)
  local sold = 0
  for _, e in ipairs(c.sold) do sold = sold + (e.net or 0) end
  return {
    sold = sold, soldN = #c.sold, mail = c.mail or 0, mailN = c.mailN or 0,
    pending = c.pending or 0, total = sold + (c.mail or 0),
    soldAt = c.soldAt, mailAt = c.mailAt,
  }
end

function L.SpentTotal()
  local s, t = L.Session(), 0
  for _, k in ipairs(CATS) do t = t + (s.spent[k] or 0) end
  return t
end

function L.EarnedTotal()
  local s, t = L.Session(), 0
  for _, k in ipairs(CATS) do t = t + (s.earned[k] or 0) end
  return t
end

function L.Ago(t)
  if not t then return nil end
  local m = math.floor((time() - t) / 60)
  if m < 1 then return "just now" end
  if m < 60 then return m .. "m ago" end
  if m < 1440 then return math.floor(m / 60) .. "h ago" end
  return math.floor(m / 1440) .. "d ago"
end

function L.Reset()
  R.char.goldSession = NewSession()
  last = GetMoney()
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
function L:Enable()
  if self.enabled then return end
  self.enabled = true
  last = GetMoney()
  L.Session()

  -- A /reload keeps the session; a fresh login starts a new one.
  R:On("PLAYER_ENTERING_WORLD", function(initial, reloading)
    if initial and not reloading then L.Reset() end
    last = GetMoney()
  end)
  R:On("PLAYER_MONEY", OnMoney)

  R:On("AUCTION_HOUSE_SHOW", function()
    at.ah = true
    C_Timer.After(1.5, function() if at.ah then QueryOwned() end end)
  end)
  R:On("AUCTION_HOUSE_CLOSED", function() at.ah = false end)
  R:On("OWNED_AUCTIONS_UPDATED", ReadOwned)
  R:On("MERCHANT_SHOW", function() at.vendor = true end)
  R:On("MERCHANT_CLOSED", function() at.vendor = false end)
  R:On("MAIL_SHOW", function() at.mail = true; ReadMail() end)
  R:On("MAIL_INBOX_UPDATE", ReadMail)
  R:On("MAIL_CLOSED", function() at.mail = false; mailCredit = 0 end)
  R:On("CHAT_MSG_SYSTEM", OnSystem)
end
