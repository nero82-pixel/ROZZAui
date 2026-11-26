-- Economy: one labelled price block on item tooltips.
local _, R = ...
local T, P = R.T, R.Prices
local Tip = {}
R.EconTooltip = Tip

local function StackCount(tooltip, data)
  if data and data.guid and not R.IsSecret(data.guid) and C_Item and C_Item.GetItemLocation then
    local ok, loc = pcall(C_Item.GetItemLocation, data.guid)
    if ok and loc and loc:IsValid() then
      local c = C_Item.GetStackCount(loc)
      if c and c > 0 then return c end
    end
  end
  local owner = tooltip.GetOwner and tooltip:GetOwner()
  if owner and owner.GetBagID and owner.GetID then
    local ok, bag = pcall(owner.GetBagID, owner)
    if ok and bag and C_Container then
      local info = C_Container.GetContainerItemInfo(bag, owner:GetID())
      if info and info.stackCount then return info.stackCount end
    end
  end
  return 1
end

-- "10c" or "10c  /  30c" (each / stack [/ full])
local function cols(each, count, full, prefix)
  prefix = prefix or ""
  local s = prefix .. T.Money(each)
  if count > 1 then s = s .. T.Hex("dim", "  /  ") .. prefix .. T.Money(each * count) end
  if full then s = s .. T.Hex("dim", "  /  ") .. prefix .. T.Money(each * full) end
  return s
end

local function Add(tooltip, data)
  local db = R.modules.economy.db
  if not db.tooltip then return end
  if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end

  local itemID = data and data.id
  if not itemID or R.IsSecret(itemID) then
    local _, link = tooltip:GetItem()
    itemID = link and P.GetItemInfoInstant(link)
  end
  local sell, maxStack = P.Sell(itemID)
  if sell == nil then return end

  local count = StackCount(tooltip, data)
  local full = (IsShiftKeyDown() and maxStack > 1 and maxStack ~= count) and maxStack or nil
  local buy, est = P.Buy(itemID)
  local ah, ahSrc, atBest = P.AH(itemID)
  if sell == 0 and not buy and not ah then return end

  -- header: ROZZAui   each / stack ×3 / full ×20
  local head = "each"
  if count > 1 then head = head .. "  /  stack \195\151" .. count end
  if full then head = head .. "  /  full \195\151" .. full end
  tooltip:AddLine(" ")
  tooltip:AddDoubleLine("|cffE0B25AROZZA|r|cff8A919Bui|r", (count > 1 or full) and T.Hex("muted", head) or " ")

  local L = { 0.79, 0.8, 0.83 }
  if sell > 0 then
    tooltip:AddDoubleLine("Vendor sell", cols(sell, count, full), L[1], L[2], L[3], 1, 1, 1)
  else
    tooltip:AddDoubleLine("Vendor sell", T.Hex("dim", "can't sell"), L[1], L[2], L[3], 1, 1, 1)
  end
  if buy then
    tooltip:AddDoubleLine("Vendor buy" .. (est and " (est.)" or ""), cols(buy, count, full, est and "~" or ""),
      0.42, 0.71, 1, 1, 1, 1)
  end
  if ah then
    local label = ahSrc == "ah" and "AH lowest" or "AH average"
    if ahSrc == "ah" and atBest and atBest > 0 then label = label .. T.Hex("muted", " (" .. atBest .. " listed)") end
    if ahSrc == "ah" then
      tooltip:AddDoubleLine(label, cols(ah, count, full), 0.37, 0.83, 0.6, 1, 1, 1)
    else
      tooltip:AddDoubleLine(label, cols(ah, count, full, "~"), 0.95, 0.8, 0.5, 1, 1, 1)
    end
  end
  if buy and ah then
    local cheaper = buy <= ah and T.Hex("vendor", "vendor") or T.Hex("gain", "auction house")
    tooltip:AddLine(T.Hex("muted", "Cheapest to buy: ") .. cheaper)
  end
  if db.flagTooltip and R.Deals then
    local d = R.Deals.Check(itemID)
    if d then
      local how = d.route == "craft" and d.via
        and ("craft " .. d.via.name .. T.Hex("muted", " (" .. d.via.char .. ")") .. ", vendor it")
        or "vendor it"
      tooltip:AddLine(" ")
      tooltip:AddDoubleLine(T.Hex("gold", "BUY FLAG"), T.Signed(d.profit) .. T.Hex("muted", " each"))
      tooltip:AddLine(T.Hex("soft", "Buy at ") .. T.Money(d.buy) .. T.Hex("soft", ", " .. how), 1, 1, 1, true)
      if d.count > 1 then
        tooltip:AddLine(T.Hex("muted", d.count .. " listed at that price: ") .. T.Hex("gain", "+") .. T.Money(d.total) .. T.Hex("muted", " total"))
      end
    end
  end
  if not full and maxStack > 1 and count ~= maxStack then
    tooltip:AddLine(T.Hex("dim", "Hold Shift for a full stack"))
  end
end

function Tip:Enable()
  if self.enabled then return end
  self.enabled = true
  if TooltipDataProcessor and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
      local ok, err = pcall(Add, tt, data)
      if not ok then R:Debug("tooltip", err) end
    end)
  end
end
