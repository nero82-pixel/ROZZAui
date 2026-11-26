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

local sessionStart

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

function M:OnEnable()
  sessionStart = GetMoney()

  R.Strip:AddSlot("gold", {
    order = 10,
    text = function()
      local money = GetMoney()
      local diff = money - sessionStart
      local s = T.Hex("goldText", "") .. T.Money(money)
      if math.abs(diff) >= 1 then s = s .. "   " .. T.Hex("muted", "Session ") .. T.Signed(diff) end
      return s
    end,
    tooltip = function(lines)
      table.insert(lines, { "This session", T.Signed(GetMoney() - sessionStart) })
      local D = R.BagData
      local chars = D and R:IsEnabled("bags") and D.Characters() or {}
      if #chars > 1 then
        table.insert(lines, " ")
        local total = 0
        for _, c in ipairs(chars) do
          local isMe = c.name == D.Me()
          local money = isMe and GetMoney() or (c.rec.money or 0)
          total = total + money
          local cc = c.rec.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.rec.class]
          local name = cc and ("|c" .. cc.colorStr .. c.name .. "|r") or c.name
          table.insert(lines, { name, T.Money(money) })
        end
        table.insert(lines, { T.Hex("gold", "All characters"), T.Hex("goldText", "") .. T.Money(total) })
      else
        table.insert(lines, { "Now", T.Money(GetMoney()) })
      end
      return "Gold"
    end,
  })

  R.Strip:AddSlot("bags", {
    order = 20,
    text = function()
      local free, total = BagSpace()
      local col = free <= 3 and "loss" or (free <= 10 and "warn" or "text")
      return T.Hex("muted", "Bags ") .. T.Hex(col, (total - free) .. "/" .. total)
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
    order = 30,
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
