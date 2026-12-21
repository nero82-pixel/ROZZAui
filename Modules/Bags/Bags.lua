-- Bags module: replaces Blizzard's bags, item counts on tooltips, alt inventories.
local _, R = ...
local T, W, D = R.T, R.W, R.BagData
local B = R.Bags
local BK = R.BankWin

local M = R:NewModule("bags", {
  name = "Bags",
  icon = "bags",
  order = 20,
  desc = "One combined bag sorted by type, your bank and alts' bags, stack and fill-bank buttons, counts on tooltips.",
  replaces = "BagSmith, BankStack",
  dockHint = "Click: open bags.  Right-click: bag options",
  defaults = {
    replace = true,
    replaceBank = true,
    showBagSlots = false,
    showBankSlots = true,
    tooltipCounts = true,
    sellJunk = true,
    glowNew = true,
    columns = 10,
    bankColumns = 12,
    pos = {},
    bankPos = {},
    chars = {},
  },
})

function M:OnDockClick() B:Toggle() end
function M:OnDockRightClick() R.Hub:Open("bags") end

---------------------------------------------------------------------------
-- Replace Blizzard's bags (post-hooks only, Blizzard's frames parked)
---------------------------------------------------------------------------
local parked = CreateFrame("Frame", nil, UIParent)
parked:Hide()
local home = ContainerFrameContainer or UIParent

local ours = {}
for _, bag in ipairs(D.BAGS) do ours[bag] = true end

local function Park(frame, bag)
  if not frame or not frame.SetParent then return end
  if M.db.replace and ours[bag] then
    if frame:GetParent() ~= parked then frame:SetParent(parked) end
  elseif frame:GetParent() == parked then
    frame:SetParent(home)
  end
end

local function ParkAll()
  for i = 1, (NUM_CONTAINER_FRAMES or 13) do
    local f = _G["ContainerFrame" .. i]
    if f and f.GetID then Park(f, f:GetID()) end
  end
  if ContainerFrameCombinedBags and ContainerFrameCombinedBags.GetID then
    Park(ContainerFrameCombinedBags, ContainerFrameCombinedBags:GetID())
  end
end

local handled = false
local keepOpenUntil = 0
local function Request(kind, bag, opener)
  if not M.db.replace then return end
  if bag and not ours[bag] then return end
  local before = B:IsShown()
  if handled then return end
  if kind == "toggle" then
    if before and GetTime() < keepOpenUntil then return end -- a window just opened the bags for you
    B:Toggle()
  elseif kind == "open" then
    if not before then B:Open(); if opener then B.auto = true end end
  elseif kind == "close" then
    if before and (not opener or B.auto) and GetTime() >= keepOpenUntil then B:Close() end
  end
  if B:IsShown() ~= before then
    handled = true
    R:After(0, function() handled = false end)
  end
end

local function InstallHooks()
  local function hook(name, fn) if type(_G[name]) == "function" then hooksecurefunc(name, fn) end end
  hook("ContainerFrame_GenerateFrame", function(frame, _, id) Park(frame, id) end)
  hook("UpdateContainerFrameAnchors", ParkAll)
  hook("ToggleAllBags", function() Request("toggle") end)
  hook("ToggleBackpack", function() Request("toggle", D.BACKPACK) end)
  hook("ToggleBag", function(bag) Request("toggle", bag) end)
  hook("ToggleBackpack_Combined", function() Request("toggle") end)
  hook("OpenAllBags", function(frame) Request("open", nil, frame ~= nil) end)
  hook("CloseAllBags", function(frame) Request("close", nil, frame ~= nil) end)
  ParkAll()
end

-- Windows that open the bags for you (vendor, mail, trade, AH, bank)
local function AutoOpen()
  if not M.db.replace then return end
  keepOpenUntil = GetTime() + 0.4
  if not B:IsShown() then B:Open(); B.auto = true end
end
local function AutoClose()
  if B.auto and B:IsShown() then B:Close() end
  B.auto = false
end

---------------------------------------------------------------------------
-- Tooltip: how many you have, here and on alts
---------------------------------------------------------------------------
local function AddCounts(tooltip, data)
  if not M.db.tooltipCounts then return end
  if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
  local id = data and data.id
  if not id or R.IsSecret(id) then
    local _, link = tooltip:GetItem()
    id = link and R.Prices and R.Prices.GetItemInfoInstant(link)
  end
  if not id then return end
  local owners, total = D.Owners(id)
  if total == 0 then return end
  tooltip:AddLine(" ")
  tooltip:AddDoubleLine(T.Hex("gold", "Owned"), T.Hex("muted", total .. " total"))
  for _, o in ipairs(owners) do
    local cc = o.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[o.class]
    local name = cc and ("|c" .. cc.colorStr .. o.name .. "|r") or o.name
    local parts = {}
    if o.bags > 0 then table.insert(parts, "Bags " .. o.bags) end
    if o.bank > 0 then table.insert(parts, "Bank " .. o.bank) end
    if o.mail > 0 then table.insert(parts, "Mail " .. o.mail) end
    tooltip:AddDoubleLine(name, table.concat(parts, T.Hex("dim", "  \194\183  ")), 1, 1, 1, 0.79, 0.8, 0.83)
  end
end

---------------------------------------------------------------------------
-- Sell junk (grey items) when a vendor opens, one item at a time
---------------------------------------------------------------------------
local selling
local function SellJunk()
  if not M.db.sellJunk or selling then return end
  local queue, total, n = {}, 0, 0
  for _, bag in ipairs(D.BAGS) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID and info.quality == 0 and not info.hasNoValue and not info.isLocked then
        local price = select(11, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(info.itemID)) or 0
        if price > 0 then
          table.insert(queue, { bag, slot, info.itemID })
          total = total + price * (info.stackCount or 1)
          n = n + (info.stackCount or 1)
        end
      end
    end
  end
  if #queue == 0 then return end
  selling = true
  local i = 0
  local ticker
  ticker = R:Every(0.15, function()
    i = i + 1
    local q = queue[i]
    if not q or not (MerchantFrame and MerchantFrame:IsShown()) then
      ticker:Cancel()
      selling = false
      if not q and i > 1 then R:Print("sold " .. n .. " junk item" .. (n == 1 and "" or "s") .. " for " .. T.Money(total) .. ".") end
      return
    end
    local info = C_Container.GetContainerItemInfo(q[1], q[2])
    if info and info.itemID == q[3] and info.quality == 0 then
      pcall(C_Container.UseContainerItem, q[1], q[2])
    end
  end)
end

---------------------------------------------------------------------------
-- Hub page: options and saved characters
---------------------------------------------------------------------------
function M:BuildPage(page)
  local PAD = 22
  local y = -20
  local head = W.Text(page, "Bags", 16, "text", "bold"); head:SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "Press B or click the dock icon to open your bags. Drag the title bar to move them.", 12, "muted")
  sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
  y = y - 52

  local function opt(label, desc, get, set)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    local d = W.Text(row, desc, 11, "muted"); d:SetPoint("TOPLEFT", 12, -28)
    local tg = W.Toggle(row, get, set); tg:SetPoint("RIGHT", -12, 0)
    y = y - 60
  end
  opt("Use ROZZAui bags", "Off gives you Blizzard's bags back. Takes effect after a reload.",
    function() return M.db.replace end, function(v) M.db.replace = v; R.needsReload = true; R:Fire("RELOAD_NEEDED") end)
  opt("Use ROZZAui bank window", "Shows your bank in the same style as your bags. Off gives you Blizzard's bank window.",
    function() return M.db.replaceBank end, function(v) M.db.replaceBank = v end)
  opt("Sell junk at vendors", "Grey items are sold automatically when you open a vendor.",
    function() return M.db.sellJunk end, function(v) M.db.sellJunk = v end)
  opt("Item counts on tooltips", "How many of an item you have in bags, bank and mail, on this character and your alts.",
    function() return M.db.tooltipCounts end, function(v) M.db.tooltipCounts = v end)

  opt("Glow on new items", "What you've picked up since you last had your bags open. Point at it, or close the bags, to clear it.",
    function() return M.db.glowNew end, function(v) M.db.glowNew = v; B:MarkNew() end)

  local row = W.Frame(page, 10, 52, "raised", "lineSoft")
  row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
  W.Text(row, "Columns", 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
  W.Text(row, "Bags and bank width.", 11, "muted"):SetPoint("TOPLEFT", 12, -28)
  local s2 = W.Stepper(row, function() return M.db.bankColumns end, function(v) M.db.bankColumns = v; B:Refresh() end, 1, 6, 20, function(v) return "Bank " .. v end)
  s2:SetWidth(120); s2:SetPoint("RIGHT", -12, 0)
  local s1 = W.Stepper(row, function() return M.db.columns end, function(v) M.db.columns = v; B:Refresh() end, 1, 6, 20, function(v) return "Bags " .. v end)
  s1:SetWidth(120); s1:SetPoint("RIGHT", s2, "LEFT", -12, 0)
  y = y - 76

  local ch = W.Text(page, "Saved characters", 13, "text", "bold"); ch:SetPoint("TOPLEFT", PAD, y)
  y = y - 24
  local list = CreateFrame("Frame", nil, page)
  list:SetPoint("TOPLEFT", PAD, y); list:SetPoint("BOTTOMRIGHT", -PAD, 14)
  list.rows = {}
  function list:Fill()
    for _, r in ipairs(self.rows) do r:Hide() end
    for i, c in ipairs(D.Characters()) do
      local r = self.rows[i]
      if not r then
        r = W.Frame(self, 10, 30, "raised", "lineSoft")
        r.name = W.Text(r, "", 12, "text"); r.name:SetPoint("LEFT", 10, 0)
        r.info = W.Text(r, "", 11, "muted"); r.info:SetPoint("LEFT", 170, 0)
        r.forget = W.Button(r, "Forget", "ghost", nil, 60); r.forget:SetPoint("RIGHT", -4, 0)
        self.rows[i] = r
      end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -(i - 1) * 34); r:SetPoint("TOPRIGHT", 0, -(i - 1) * 34)
      local cc = c.rec.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.rec.class]
      r.name:SetText(cc and ("|c" .. cc.colorStr .. c.name .. "|r") or c.name)
      local bank = c.rec.bankCounts and "bank saved" or "bank not seen yet"
      r.info:SetText((c.rec.money and (T.Money(c.rec.money) .. "   ") or "") .. T.Hex("dim", bank))
      local isMe = c.name == D.Me()
      r.forget:SetShown(not isMe)
      r.forget:SetScript("OnClick", function()
        D.Forget(c.name)
        list:Fill()
      end)
      r:Show()
    end
  end
  page.OnShow = function() list:Fill() end
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable(db)
  local dirtyQueued = false
  local function queue()
    if dirtyQueued then return end
    dirtyQueued = true
    R:After(0.05, function()
      dirtyQueued = false
      if B:IsShown() then B:Refresh() end
      if BK:IsShown() then BK:Refresh() end
    end)
  end

  D.SaveBags()
  D.Settle()
  R:On("PLAYER_ENTERING_WORLD", D.Settle)
  R.BagMail:Enable()
  R:Listen("MAIL_RECORD_CHANGED", queue)
  R:On("BAG_UPDATE_DELAYED", function()
    D.SaveBags()
    if B.atBank then D.SaveBank() end
    queue()
  end)
  R:On("ITEM_LOCK_CHANGED", queue)
  R:On("BAG_UPDATE_COOLDOWN", function() if (B:IsShown() or BK:IsShown()) and not InCombatLockdown() then queue() end end)
  R:On("PLAYER_EQUIPMENT_CHANGED", queue)
  R:On("BAG_CONTAINER_UPDATE", queue)
  R:On("PLAYER_MONEY", function() D.CharRecord().money = GetMoney(); queue() end)
  R:On("PLAYERBANKSLOTS_CHANGED", function() if B.atBank then D.SaveBank(); queue() end end)
  -- bought a bank tab or bag slot: pick it up, and hide Blizzard's bank again
  local function Bought()
    if not B.atBank then return end
    R:After(0.3, function()
      if InCombatLockdown() then B.needButtons = true else BK:EnsureButtons(D.BANK) end
      D.SaveBank()
      if M.db.replaceBank and not BK.concealed then BK:ConcealBlizzard() end
      if BK:IsShown() then BK:Refresh() end
    end)
  end
  for _, ev in ipairs({ "BANK_TABS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "BANK_TAB_SETTINGS_UPDATED" }) do R:On(ev, Bought) end
  R:On("BANKFRAME_OPENED", function()
    B.atBank = true
    BK:Build()
    R:After(0.1, function()
      BK:EnsureButtons(D.BANK)
      D.SaveBank()
      if M.db.replaceBank then
        BK:ConcealBlizzard()
        BK:Open()
      end
      AutoOpen()
      if B:IsShown() then B:Refresh() end
    end)
  end)
  R:On("BANKFRAME_CLOSED", function()
    B.atBank = false
    BK.closingFromGame = true
    BK:Close()
    BK.closingFromGame = false
    BK:RevealBlizzard()
    if B.view == "bank" then B.view = "bags" end
    AutoClose()
    queue()
  end)
  R:On("PLAYER_REGEN_ENABLED", function()
    if B.needButtons then
      B.needButtons = false
      B:EnsureButtons(D.BAGS)
      if B.atBank then BK:EnsureButtons(D.BANK) end
    end
    if B.dirty then B:Refresh() end
    if BK.dirty then BK:Refresh() end
  end)

  for _, ev in ipairs({ "MERCHANT_SHOW", "MAIL_SHOW", "TRADE_SHOW", "AUCTION_HOUSE_SHOW" }) do R:On(ev, AutoOpen) end
  R:On("MERCHANT_SHOW", function() R:After(0.3, SellJunk) end)
  for _, ev in ipairs({ "MERCHANT_CLOSED", "MAIL_CLOSED", "TRADE_CLOSED", "AUCTION_HOUSE_CLOSED" }) do R:On(ev, AutoClose) end

  -- buttons for your own bags exist from login (they can't be made in combat)
  B:Build()
  B:EnsureButtons(D.BAGS)
  InstallHooks()

  if TooltipDataProcessor and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
      local ok, err = pcall(AddCounts, tt, data)
      if not ok then R:Error("bag counts", err) end
    end)
  end
  R:Listen("APPEARANCE_CHANGED", function() B:ApplyAppearance(); BK:ApplyAppearance() end)

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  for _, other in ipairs({ "BagSmith", "BankStack" }) do
    if isLoaded and isLoaded(other) then
      R:Print(other .. " is still enabled. ROZZAui Bags replaces it; disable it to avoid two bag windows.")
    end
  end
end

SLASH_ROZZABAGS1 = "/rbags"
SlashCmdList.ROZZABAGS = function() B:Toggle() end
