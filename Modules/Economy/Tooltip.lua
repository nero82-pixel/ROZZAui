-- Economy: one labelled price block on item tooltips.
local _, R = ...
local T, P = R.T, R.Prices
local Tip = {}
R.EconTooltip = Tip

-- IsValid raises an error for an item that is in no bag or slot of yours, so callers use pcall.
local function StackAt(guid)
  local loc = C_Item.GetItemLocation(guid)
  return loc and loc:IsValid() and C_Item.GetStackCount(loc)
end

local function StackCount(tooltip, data)
  if data and data.guid and not R.IsSecret(data.guid) and C_Item and C_Item.GetItemLocation then
    local ok, c = pcall(StackAt, data.guid)
    if ok and c and c > 0 then return c end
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


-- Disenchant block (Goldwright source): possible mats, chance, value range, and the
-- chance-weighted average compared with selling the item to a vendor.
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local addOnLoaded = R.AddOnOn

local function MatLabel(id)
  local name, _, quality, _, _, _, _, _, _, icon = GetItemInfo(id)
  if R.IsSecret(name) or R.IsSecret(quality) or R.IsSecret(icon) then return nil end
  if not name then
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    name = "Item " .. id
  end
  icon = icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or 134400
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  return "|T" .. icon .. ":14:14:0:0|t " .. ((c and c.hex) and (c.hex .. name .. "|r") or name)
end

local function AddDisenchant(tooltip, itemID, ref, sell)
  local db = R.modules.economy.db
  if not db.disenchant or P.Source() ~= "goldwright" or not R.Disenchant then return end
  if addOnLoaded("BlazeDisenchant") then return end -- it already shows this
  local total, info = R.Disenchant.Value(itemID, ref)
  if not info or not info.results then return end
  local unverified, complete = info.unverified, total ~= nil
  local rows = {}
  for i, r in ipairs(info.results) do
    local label = MatLabel(r.itemID)
    if not label then return end
    local price = info.prices[i]
    local amount = r.minQuantity == r.maxQuantity and tostring(r.minQuantity) or (r.minQuantity .. "\226\128\147" .. r.maxQuantity)
    local right = T.Hex("muted", amount .. " \195\151 " .. r.chance .. "%")
    if price then
      local v = T.Money(r.minQuantity * price)
      if r.maxQuantity ~= r.minQuantity then v = v .. T.Hex("dim", " \226\128\147 ") .. T.Money(r.maxQuantity * price) end
      right = right .. "   " .. v
    end
    rows[i] = { label, right }
  end

  tooltip:AddLine(" ")
  tooltip:AddDoubleLine(T.Hex("de", "Disenchant"),
    unverified and T.Hex("warn", "unverified estimate") or T.Hex("muted", "approximate"))
  for _, r in ipairs(rows) do tooltip:AddDoubleLine(r[1], r[2], 0.85, 0.85, 0.85, 1, 1, 1) end
  if complete and total > 0 then
    tooltip:AddDoubleLine("Average value" .. T.Hex("muted", R.modules.economy.db.deMatPrice == "lowest" and " (lowest)" or " (market)"), T.Money(total), 0.72, 0.58, 1, 1, 1, 1)
    if sell and sell > 0 then
      local net = total * (1 - P.Cut())
      tooltip:AddDoubleLine(T.Hex("muted", "vs vendor, after " .. math.floor(P.Cut() * 100) .. "% cut"),
        T.Signed(net - sell), 0.6, 0.6, 0.6, 1, 1, 1)
    end
  end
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

  -- bought by the sniper: say what for, before anything else
  local tag = R.Sniper and R.Sniper.TagFor(itemID)
  if tag then
    local what = tag.reason == "vendor" and T.Hex("vendor", "bought to VENDOR")
      or tag.reason == "de" and T.Hex("de", "bought to DISENCHANT")
      or tag.reason == "rule" and T.Hex("gain", "bought by a rule")
      or T.Hex("gold", "bought from your snipe list")
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine(T.Hex("gold", "ROZZAsnipe: ") .. what,
      T.Hex("muted", "paid ") .. T.Money(tag.each or 0) .. (tag.n and tag.n > 1 and T.Hex("muted", " each") or ""))
    if tag.reason == "vendor" and tag.worth then
      tooltip:AddLine(T.Hex("muted", "Vendor pays " .. T.Money(tag.worth) .. " each"))
    elseif tag.reason == "rule" and tag.rule then
      tooltip:AddLine(T.Hex("muted", tag.rule))
    elseif tag.reason == "de" and tag.worth then
      tooltip:AddLine(T.Hex("muted", "Disenchant worth ~" .. T.Money(math.floor(tag.worth)) .. " each, after the AH cut"))
    end
  end

  local count = StackCount(tooltip, data)
  local full = (IsShiftKeyDown() and maxStack > 1 and maxStack ~= count) and maxStack or nil
  local buy, est = P.Buy(itemID)
  local ah, ahSrc, atBest = P.AH(itemID)
  if sell == 0 and not buy and not ah then
    AddDisenchant(tooltip, itemID, nil, sell)
    return
  end

  -- header: ROZZAui   each / stack ×3 / full ×20
  local head = "each"
  if count > 1 then head = head .. "  /  stack \195\151" .. count end
  if full then head = head .. "  /  full \195\151" .. full end
  tooltip:AddLine(" ")
  tooltip:AddDoubleLine(T.Hex("gold", "ROZZA") .. T.Hex("muted", "ui"), (count > 1 or full) and T.Hex("muted", head) or " ")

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
    if ahSrc == "ah" and not atBest and P.Source() == "goldwright" then
      local d = P.GWSide(itemID)
      if d and (d.units or 0) > 0 then label = label .. T.Hex("muted", " (" .. d.units .. " listed)") end
    end
    if ahSrc == "ah" then
      tooltip:AddDoubleLine(label, cols(ah, count, full), 0.37, 0.83, 0.6, 1, 1, 1)
    else
      tooltip:AddDoubleLine(label, cols(ah, count, full, "~"), 0.95, 0.8, 0.5, 1, 1, 1)
    end
  end
  if ah and P.Source() == "goldwright" then
    local d = P.GWSide(itemID)
    local mv = d and type(d.mv) == "number" and d.mv > 0 and d.mv
    if mv and ahSrc == "ah" and math.abs(mv - ah) >= 1 then
      tooltip:AddDoubleLine("AH market value", cols(mv, count, full), 0.6, 0.75, 0.7, 1, 1, 1)
    end
    local rate = d and ((d.boughtPerDay and d.boughtPerDay > 0 and d.boughtPerDay) or d.soldPerDay)
    if rate and rate > 0 then
      local n = rate >= 10 and tostring(math.floor(rate + 0.5)) or string.format("%.1f", rate)
      tooltip:AddLine(T.Hex("muted", "~" .. n .. " sold per day"))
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
        tooltip:AddLine(T.Hex("muted", d.count .. (d.countIsTotal and " listed" or " listed at that price")))
      end
    end
  end
  AddDisenchant(tooltip, itemID, data and not R.IsSecret(data.hyperlink) and data.hyperlink or nil, sell)
  if db.disenchant ~= false and R.Shopping and R.Shopping.IsRaw(itemID) then
    local s = R.Shopping.For(itemID)
    if s then
      local good = ah and ahSrc == "ah" and ah <= s.max
      tooltip:AddDoubleLine(T.Hex("de", "Disenchant buy-under"), T.Money(s.max, good and "gain" or nil) .. T.Hex("muted", " each"))
      tooltip:AddLine(T.Hex("muted", "craft " .. s.via.name .. ", disenchant it"), 1, 1, 1, true)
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
      if not ok then R:Error("tooltip", err) end
    end)
  end
end
