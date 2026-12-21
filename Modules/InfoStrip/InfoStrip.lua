-- Info strip module: gold + session earnings, free bag slots, durability.
local _, R = ...
local T = R.T

local M = R:NewModule("infostrip", {
  name = "Info strip",
  icon = "graphics",
  order = 90,
  desc = "Gold, session earnings, free bag slots, durability and AH scan age at the top of the screen.",
  replaces = "minimap buttons, SlideBar",
})


local function BagSpace()
  local free, total = 0, 0
  local last = NUM_BAG_SLOTS or 4
  for bag = 0, last do
    local n = C_Container.GetContainerNumSlots(bag) or 0
    local f = C_Container.GetContainerNumFreeSlots(bag) or 0
    total = total + n
    free = free + f
  end
  return free, total
end

local function Durability()
  local lowest, any = 1, false
  for slot = 1, 18 do
    local cur, max = GetInventoryItemDurability(slot)
    if cur and max and max > 0 then
      any = true
      lowest = math.min(lowest, cur / max)
    end
  end
  return any and lowest or nil
end

local function CharName(c)
  local cc = c.rec.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.rec.class]
  return cc and ("|c" .. cc.colorStr .. c.name .. "|r") or c.name
end

function M:OnEnable()
  local GL = R.GoldLedger
  GL:Enable()

  local was = {}
  R.Strip:AddSlot("gold", {
    order = 10,
    text = function()
      local money, start, due = GetMoney(), GL.Session().start, GL.Due()
      if was.text and was.money == money and was.start == start and was.due == due then return was.text end
      local diff = money - start
      local s = T.Money(money, "goldText")
      if math.abs(diff) >= 1 then s = s .. "   " .. T.Hex("muted", "Session ") .. T.Signed(diff) end
      if due > 0 then s = s .. "   " .. T.Hex("muted", "AH due ") .. T.Hex("gain", "+") .. T.Money(due) end
      was.text, was.money, was.start, was.due = s, money, start, due
      return s
    end,
    onClick = function()
      if IsShiftKeyDown() then GL.Reset(); R:Print("gold session reset.") end
    end,
    tooltip = function(lines)
      local ses = GL.Session()
      local function sub(label, v, signed)
        if v and v >= 1 then
          table.insert(lines, { T.Hex("muted", "   " .. label), signed and T.Signed(v) or (T.Hex("loss", "\226\136\146") .. T.Money(v)) })
        end
      end

      -- this session
      table.insert(lines, { T.Hex("gold", "This session"), T.Signed(GetMoney() - ses.start) })
      local spent, earned = GL.SpentTotal(), GL.EarnedTotal()
      table.insert(lines, { "Spent", spent >= 1 and (T.Hex("loss", "\226\136\146") .. T.Money(spent)) or T.Hex("dim", "nothing") })
      for _, k in ipairs({ "ah", "vendor", "mail", "other" }) do sub(GL.LABELS[k], ses.spent[k]) end
      table.insert(lines, { "Earned", earned >= 1 and T.Signed(earned) or T.Hex("dim", "nothing") })
      local elabels = { ah = "Auction sales collected", vendor = "Sold to vendors", mail = "Mail", other = "Loot and other" }
      for _, k in ipairs({ "ah", "vendor", "mail", "other" }) do sub(elabels[k], ses.earned[k], true) end

      -- auction house: spent vs waiting on
      local inc = GL.Incoming()
      local ahSpent = ses.spent.ah or 0
      local ahGot = ses.earned.ah or 0
      if ahSpent >= 1 or ahGot >= 1 or inc.total > 0 or inc.pending > 0 then
        table.insert(lines, " ")
        table.insert(lines, T.Hex("gold", "Auction house"))
        table.insert(lines, { "Spent this session", ahSpent >= 1 and (T.Hex("loss", "\226\136\146") .. T.Money(ahSpent)) or T.Hex("dim", "nothing") })
        if inc.soldN > 0 then
          table.insert(lines, { "Sold, waiting for mail" .. T.Hex("muted", " (" .. inc.soldN .. ")"), T.Signed(inc.sold) })
        end
        if inc.mailN > 0 then
          table.insert(lines, { "In your mailbox" .. T.Hex("muted", " (" .. inc.mailN .. ")"), T.Signed(inc.mail) })
        end
        if inc.pending > 0 then
          table.insert(lines, { T.Hex("muted", inc.pending .. " more sold since your last AH visit"), T.Hex("dim", "amount at next visit") })
        end
        if inc.total > 0 then
          table.insert(lines, { "Waiting on", T.Hex("gain", "+") .. T.Money(inc.total) })
        end
        -- one plain answer: where you stand on the AH once everything due arrives
        -- (what you've collected and what's still due, minus what you've spent)
        local net = ahGot + inc.total - ahSpent
        table.insert(lines, { T.Hex("text", "AH net this session"), T.Signed(net) })
        local parts = { "spent " .. T.Money(ahSpent) }
        if ahGot >= 1 then table.insert(parts, "collected " .. T.Money(ahGot)) end
        if inc.total > 0 then table.insert(parts, "still due " .. T.Money(inc.total)) end
        table.insert(lines, T.Hex("dim", "   " .. table.concat(parts, ", ")))
        local seen = GL.Ago(inc.soldAt)
        if seen then table.insert(lines, { T.Hex("dim", "Your auctions read " .. seen .. ", after the " .. math.floor((R.Prices and R.Prices.Cut and R.modules.economy and R.Prices.Cut() or 0.05) * 100) .. "% cut") }) end
      end

      -- characters
      local D = R.BagData
      local chars = D and R:IsEnabled("bags") and D.Characters() or {}
      if #chars > 1 then
        table.insert(lines, " ")
        local total, dueAll = 0, 0
        for _, c in ipairs(chars) do
          local isMe = c.name == D.Me()
          local money = isMe and GetMoney() or (c.rec.money or 0)
          total = total + money
          local due = GL.Incoming(c.name).total
          dueAll = dueAll + due
          table.insert(lines, { CharName(c), T.Money(money) .. (due > 0 and ("  " .. T.Hex("muted", "+") .. T.Money(due) .. T.Hex("muted", " due")) or "") })
        end
        table.insert(lines, { T.Hex("gold", "All characters"), T.Money(total, "goldText") })
        if dueAll > 0 then table.insert(lines, { T.Hex("muted", "   AH money due, all characters"), T.Hex("gain", "+") .. T.Money(dueAll) }) end
      else
        table.insert(lines, " ")
        table.insert(lines, { "Now", T.Money(GetMoney()) })
      end
      table.insert(lines, T.Hex("dim", "Shift-click to start a new session"))
      return "Gold"
    end,
  })

  -- free slots and wear only change with these
  local function look(id) return function() R.Strip:Dirty(id) end end
  for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "PLAYER_ENTERING_WORLD" }) do R:On(ev, look("bags")) end
  for _, ev in ipairs({ "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "MERCHANT_CLOSED" }) do R:On(ev, look("durability")) end

  R.Strip:AddSlot("bags", {
    order = 20, every = 15,
    text = function()
      local free = BagSpace()
      local col = free <= 3 and "loss" or (free <= 10 and "warn" or "text")
      return T.Hex("muted", "Bags ") .. T.Hex(col, free .. " free")
    end,
    onClick = function()
      if R.Bags and R:IsEnabled("bags") then R.Bags:Toggle() elseif ToggleAllBags then ToggleAllBags() end
    end,
    tooltip = function(lines)
      local free = BagSpace()
      table.insert(lines, free .. " free slots")
      table.insert(lines, "Click to open your bags")
      return "Bags"
    end,
  })

  R.Strip:AddSlot("durability", {
    order = 30, every = 15,
    text = function()
      local d = Durability()
      if not d then return T.Hex("muted", "Durability —") end
      local pct = math.floor(d * 100 + 0.5)
      local col = pct < 25 and "loss" or (pct < 50 and "warn" or "text")
      return T.Hex("muted", "Durability ") .. T.Hex(col, pct .. "%")
    end,
    tooltip = function(lines)
      table.insert(lines, "Lowest item durability")
      return "Durability"
    end,
  })
end
