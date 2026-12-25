-- Bags: bag and bank windows. Both are the same kind of window:
--   R.Bags     your bags (switch to Bank to look at a saved bank, any character)
--   R.BankWin  the live bank while you're at a banker (replaces Blizzard's)
local _, R = ...
local T, W, D = R.T, R.W, R.BagData

local SIZE, GAP, PAD, HEAD_H, BAR_H, SEARCH_H, STRIP_H, FOOT_H = 37, 6, 24, 21, 62, 34, 46, 50
local GetQualityColor = (C_Item and C_Item.GetItemQualityColor) or GetItemQualityColor
local EMPTY_BAG = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
local BACKPACK_ART = "Interface\\Buttons\\Button-Backpack-Up"

local function db() return R.modules.bags.db end

-- Live (secure) buttons are shared by both windows: Blizzard's bag button
-- template, parented to a proxy frame whose ID is the bag. Never created
-- or moved in combat.
local Pool = { proxies = {}, secure = {} }

local Win = {}
Win.__index = Win

---------------------------------------------------------------------------
-- Item buttons
---------------------------------------------------------------------------
-- The game's template has two "new item" lights on it: a shop highlight that
-- is lit until its own bag code turns it off (which never runs for our
-- buttons: every item glowed after each login), and the glow used here.
local function SetGlow(b, on)
  local g = b.NewItemTexture
  if type(g) ~= "table" or b.rglow == on then return end
  b.rglow = on
  local ag = b.newitemglowAnim
  if on then
    g:SetAlpha(1); g:Show()
    if type(ag) == "table" then ag:Play() end
  else
    if type(ag) == "table" then ag:Stop() end
    g:Hide()
  end
end

local function SkinButton(b)
  if type(b.BattlepayItemTexture) == "table" then b.BattlepayItemTexture:Hide() end
  SetGlow(b, false)
  b:HookScript("OnEnter", function(s)
    if s.rid then D.Seen(s.rid); R.Bags:MarkNew() end
    local ct = R.modules.combat -- mage scrolls (Combat/Scrolls.lua)
    if ct and ct.scrollBtn then ct:OverItem(s) end
  end)
  local nt = b.GetNormalTexture and b:GetNormalTexture()
  if nt then nt:SetAlpha(0) end
  W.Nine(b, "slot", { out = 2, sub = -7 })
  b.rfree = W.Text(b, "", 12, "muted", "bold", "CENTER")
  b.rfree:SetPoint("CENTER")
end

local function FillSecure(b, e)
  SetItemButtonTexture(b, e.icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)))
  SetItemButtonCount(b, e.count)
  if SetItemButtonQuality then SetItemButtonQuality(b, e.q, e.link) end
  SetItemButtonDesaturated(b, e.locked)
  b.rfree:SetText("")
  b.rid = e.id
  if type(b.Cooldown) == "table" and CooldownFrame_Set then
    local start, dur, enable = C_Container.GetContainerItemCooldown(e.bag, e.slot)
    CooldownFrame_Set(b.Cooldown, start or 0, dur or 0, enable)
  end
end

local function Blank(b, text)
  SetItemButtonTexture(b, nil)
  SetItemButtonCount(b, 0)
  if SetItemButtonQuality then SetItemButtonQuality(b, nil, nil) end
  if type(b.Cooldown) == "table" then b.Cooldown:Hide() end
  b.rfree:SetText(text or "")
  b.rid = nil
  SetGlow(b, false)
end

-- Light up what's new: one stack of each new item, the smallest (they're
-- sorted largest first, and new ones top up the smallest)
function Win:MarkNew()
  local last = {}
  local on = self.kind == "bags" and db().glowNew
  for _, cell in ipairs(self.cells or {}) do
    local id = cell.btn.rid
    if id and on and D.fresh[id] then last[id] = cell.btn end
  end
  for _, cell in ipairs(self.cells or {}) do
    local b = cell.btn
    if b.rid then SetGlow(b, last[b.rid] == b) end
  end
end

function Win:EnsureButtons(bags)
  if InCombatLockdown() then R.Bags.needButtons = true; return false end
  for _, bag in ipairs(bags) do
    local proxy = Pool.proxies[bag]
    if not proxy then
      proxy = CreateFrame("Frame", nil, self.content)
      proxy:SetID(bag)
      proxy:SetSize(1, 1)
      proxy:SetPoint("TOPLEFT")
      Pool.proxies[bag] = proxy
      Pool.secure[bag] = {}
    end
    local pool = Pool.secure[bag]
    for slot = #pool + 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local name = ("ROZZAuiItem%d_%d"):format(bag + 100, slot)
      local ok, b = pcall(CreateFrame, "ItemButton", name, proxy, "ContainerFrameItemButtonTemplate")
      if not ok then b = CreateFrame("Button", name, proxy, "ContainerFrameItemButtonTemplate") end
      b:SetID(slot)
      SkinButton(b)
      b:Hide()
      pool[slot] = b
    end
  end
  return true
end

-- Read-only buttons for an alt's bags or a saved bank
function Win:Cached(i)
  local b = self.cached[i]
  if b then return b end
  b = CreateFrame("Button", nil, self.content, "BackdropTemplate")
  b:SetSize(SIZE, SIZE)
  W.Nine(b, "slot", { out = 2, sub = -8 })
  W.Skin(b, "field", "line")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.count:SetPoint("BOTTOMRIGHT", -3, 3)
  b.rfree = W.Text(b, "", 12, "muted", "bold", "CENTER")
  b.rfree:SetPoint("CENTER")
  b:SetScript("OnEnter", function(s)
    if not s.entry then return end
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    if s.entry.link then GameTooltip:SetHyperlink(s.entry.link) else GameTooltip:SetItemByID(s.entry.id) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", function(s)
    -- the game's own handler: chat links, dressing room, and ROZZAui's snipe box
    -- (ChatEdit_InsertLink may not exist on Forever)
    if s.entry and s.entry.link and HandleModifiedItemClick then pcall(HandleModifiedItemClick, s.entry.link) end
  end)
  self.cached[i] = b
  return b
end

local function FillCached(b, e, text)
  b.entry = e
  local l = T.c.line
  if e then
    b.icon:SetTexture(e.icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)))
    b.icon:Show()
    b.count:SetText(e.count and e.count > 1 and e.count or "")
    if e.q and e.q > 1 then
      local r, g, bl = GetQualityColor(e.q)
      b:SetBackdropBorderColor(r or 1, g or 1, bl or 1, 1)
    else
      b:SetBackdropBorderColor(l[1], l[2], l[3], 1)
    end
    b.rfree:SetText("")
  else
    b.icon:Hide(); b.count:SetText("")
    b:SetBackdropBorderColor(l[1], l[2], l[3], 1)
    b.rfree:SetText(text or "")
  end
end

function Win:Header(i)
  local h = self.headers[i]
  if not h then
    h = CreateFrame("Frame", nil, self.content)
    h:SetHeight(HEAD_H)
    h.text = W.Caps(h, ""); T.SetColor(h.text, "goldSoft")
    h.text:SetPoint("LEFT", 0, 0)
    h.count = W.Text(h, "", 10, "dim")
    h.count:SetPoint("LEFT", h.text, "RIGHT", 6, 0)
    self.headers[i] = h
  end
  return h
end

---------------------------------------------------------------------------
-- Bag slot strip: see, swap, add and remove bags
---------------------------------------------------------------------------
local BANK_TYPE = Enum and Enum.BankType and Enum.BankType.Character or 0

local function InvFor(bag, bankIndex)
  if bag == D.BACKPACK then return nil end
  if C_Container.ContainerIDToInventoryID then
    local ok, inv = pcall(C_Container.ContainerIDToInventoryID, bag)
    if ok and inv then return inv end
  end
  if bankIndex and C_Bank and C_Bank.BankBagTypeAndIDToInvSlot then
    local ok, inv = pcall(C_Bank.BankBagTypeAndIDToInvSlot, BANK_TYPE, bankIndex)
    if ok and inv then return inv end
  end
  if bankIndex and BankButtonIDToInvSlotID then return BankButtonIDToInvSlotID(bankIndex, 1) end
end

local function DropOnSlot(s)
  if not CursorHasItem() then return false end
  if s.bag == D.BACKPACK then
    if PutItemInBackpack then PutItemInBackpack() end
  elseif s.inv then
    PutItemInBag(s.inv)
  end
  return true
end

function Win:Slot(i)
  local s = self.slotButtons[i]
  if s then return s end
  s = CreateFrame("Button", nil, self.strip, "BackdropTemplate")
  s:SetSize(32, 32)
  W.Nine(s, "slot", { out = 2, sub = -8 })
  W.Skin(s, "field", "line")
  s.icon = s:CreateTexture(nil, "ARTWORK")
  s.icon:SetPoint("TOPLEFT", 2, -2); s.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  s.free = s:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  s.free:SetPoint("BOTTOMRIGHT", -2, 2)
  local hl = s:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
  s:RegisterForClicks("LeftButtonUp")
  s:RegisterForDrag("LeftButton")
  s:SetScript("OnClick", function(b) DropOnSlot(b) end)
  s:SetScript("OnReceiveDrag", function(b) DropOnSlot(b) end)
  s:SetScript("OnDragStart", function(b)
    if b.inv and GetInventoryItemID("player", b.inv) then PickupBagFromSlot(b.inv) end
  end)
  s:SetScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    if b.inv and GetInventoryItemLink("player", b.inv) then
      GameTooltip:SetInventoryItem("player", b.inv)
    elseif b.bag == D.BACKPACK then
      GameTooltip:AddLine(BACKPACK_TOOLTIP or "Backpack", 1, 1, 1)
    else
      GameTooltip:AddLine("Empty bag slot", 1, 1, 1)
      GameTooltip:AddLine("Drop a bag here", 0.6, 0.6, 0.6)
    end
    if b.size and b.size > 0 then
      GameTooltip:AddLine(b.freeCount .. " of " .. b.size .. " slots free", 0.6, 0.6, 0.6)
      GameTooltip:AddLine("Drag a bag on to swap it, drag this one off to take it out", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
    self:HighlightBag(b.bag)
  end)
  s:SetScript("OnLeave", function()
    GameTooltip:Hide()
    self:HighlightBag(nil)
  end)
  self.slotButtons[i] = s
  return s
end

-- Fade every item that isn't in this bag
function Win:HighlightBag(bag)
  if not bag then self:ApplySearch(); return end
  for _, cell in ipairs(self.cells or {}) do
    cell.btn:SetAlpha((cell.e and cell.e.bag == bag) and 1 or 0.15)
  end
end

function Win:UpdateStrip()
  local bags = {}
  if self.kind == "bank" then
    for i, bag in ipairs(D.BANK) do table.insert(bags, { bag = bag, bankIndex = i }) end
  else
    for _, bag in ipairs(D.BAGS) do table.insert(bags, { bag = bag }) end
  end
  for _, s in ipairs(self.slotButtons) do s:Hide() end
  local x = 0
  for i, info in ipairs(bags) do
    local s = self:Slot(i)
    s.bag = info.bag
    s.inv = InvFor(info.bag, info.bankIndex)
    s.size = C_Container.GetContainerNumSlots(info.bag) or 0
    s.freeCount = C_Container.GetContainerNumFreeSlots(info.bag) or 0
    local tex = s.inv and GetInventoryItemTexture("player", s.inv)
    if info.bag == D.BACKPACK then tex = BACKPACK_ART end
    s.icon:SetTexture(tex or EMPTY_BAG)
    s.icon:SetDesaturated(tex == nil)
    s.free:SetText(s.size > 0 and s.freeCount or "")
    s:ClearAllPoints()
    s:SetPoint("LEFT", self.strip, "LEFT", x, 0)
    s:Show()
    x = x + 38
  end
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
local function NewWindow(kind, globalName)
  local self = setmetatable({ kind = kind, globalName = globalName, cached = {}, headers = {}, slotButtons = {}, view = kind }, Win)
  return self
end

R:Movable("bags", { label = "Bags", module = "bags", window = true, at = { "BOTTOMRIGHT", -70, 110 }, db = function() return db(), "pos" end })
R:Movable("bank", { label = "Bank", module = "bags", window = true, at = { "TOPLEFT", 40, -110 }, db = function() return db(), "bankPos" end })

function Win:Build()
  if self.frame then return end
  local isBank = self.kind == "bank"
  local f = CreateFrame("Frame", self.globalName, UIParent)
  self.frame = f
  W.Window(f, { title = isBank and "Bank" or "Bags", alpha = R.db.ui.alpha, crest = false, close = function() self:Close() end })
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetScale(R.db.ui.scale)
  f:Hide()
  table.insert(UISpecialFrames, self.globalName)
  if isBank then f:SetScript("OnHide", function() self:OnBankHidden() end) end

  -- title bar (drag to move)
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(BAR_H)
  local sep = W.Line(bar, true, "line"); sep:SetPoint("BOTTOMLEFT", PAD, 0); sep:SetPoint("BOTTOMRIGHT", -PAD, 0)
  R.Move.Attach(isBank and "bank" or "bags", f, bar, f.plate)

  -- character picker
  local who = CreateFrame("Button", nil, bar)
  who:SetHeight(24)
  who:SetPoint("BOTTOMLEFT", PAD + 2, 4)
  who.text = W.Text(who, "", 13, "goldText", "bold")
  who.text:SetPoint("LEFT", 2, 0)
  who.chev = W.Icon(who, "chevron", 10, "muted")
  who.chev:SetRotation(-math.pi / 2)
  who.chev:SetPoint("LEFT", who.text, "RIGHT", 6, 0)
  local hl = who:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.85, 0.55, 0.07)
  who:SetScript("OnClick", function() self:ToggleCharMenu() end)
  self.who = who

  if not isBank then
    self.bagsChip = W.Chip(bar, "Bags", function() self:SetView("bags") end, true)
    self.bankChip = W.Chip(bar, "Bank", function()
      if R.Bags.atBank and not self.char and R.BankWin then R.BankWin:Open() else self:SetView("bank") end
    end, true)
    self.mailChip = W.Chip(bar, "Mail", function() self:SetView("mail") end, true)
  end

  self.stackBtn = W.IconButton(bar, "stack", 26, function()
    if self.kind == "bank" then R.Stacker:StackBank() else R.Stacker:StackBags() end
  end)
  self.stackBtn:SetPoint("BOTTOMRIGHT", -PAD, 3)
  self.stackBtn:HookScript("OnEnter", function(s)
    W.Tip(s, "Stack", { self.kind == "bank" and "Merge partial stacks in your bank." or "Merge partial stacks in your bags." })
  end)
  self.slotsBtn = W.IconButton(bar, "bags", 26, function()
    local key = isBank and "showBankSlots" or "showBagSlots"
    db()[key] = not db()[key]
    self:Refresh()
  end)
  self.slotsBtn:SetPoint("RIGHT", self.stackBtn, "LEFT", -2, 0)
  self.slotsBtn:HookScript("OnEnter", function(s)
    W.Tip(s, isBank and "Bank bags" or "Bags", { "Show or hide your bag slots, to add, swap or remove bags." })
  end)

  if isBank then
    self.fillBtn = W.Button(bar, "Fill bank", "primary", function() R.Stacker:FillBank() end)
    self.fillBtn:SetHeight(24)
    self.fillBtn:SetPoint("RIGHT", self.slotsBtn, "LEFT", -6, 0)
    self.fillBtn:HookScript("OnEnter", function(s)
      W.Tip(s, "Fill bank stacks", { "Tops up partial stacks in your bank with the same items from your bags." })
    end)
    self.fillBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)

    -- Buy the next bank tab (or bank bag slot) with Blizzard's own prompt:
    -- buying is Blizzard's to do, so its bank frame comes back on screen.
    self.buyBtn = W.Button(bar, "Buy tab", "secondary", function()
      if self.concealed then
        self:RevealBlizzard()
        R:Print("Blizzard's bank is showing: use its purchase button, then click Buy tab again (or buy) to hide it.")
      else
        self:ConcealBlizzard()
      end
    end)
    self.buyBtn:SetHeight(24)
    self.buyBtn:SetPoint("RIGHT", self.fillBtn, "LEFT", -6, 0)
    self.buyBtn:HookScript("OnEnter", function(s)
      local cost = Win.NextBankCost()
      W.Tip(s, "Buy a bank tab", {
        cost and { "Next one costs", T.Money(cost) } or "Your next bank tab or bag slot.",
        "Shows Blizzard's bank so you can buy it there. Click again to hide it.",
      })
    end)
    self.buyBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
  end

  -- search
  local search = CreateFrame("EditBox", nil, f, "BackdropTemplate")
  W.Skin(search, "field", "lineSoft")
  search:SetHeight(24)
  search:SetPoint("TOPLEFT", PAD, -BAR_H - 6)
  search:SetPoint("TOPRIGHT", -PAD, -BAR_H - 6)
  search:SetAutoFocus(false)
  search:SetFontObject(T.Font("regular", 12))
  search:SetTextInsets(26, 8, 0, 0)
  local sIcon = W.Icon(search, "search", 12, "muted"); sIcon:SetPoint("LEFT", 9, 0)
  search.hint = W.Text(search, "Search", 12, "dim"); search.hint:SetPoint("LEFT", 26, 0)
  search:SetScript("OnEscapePressed", function(s) s:SetText(""); s:ClearFocus() end)
  search:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
  search:SetScript("OnTextChanged", function(s)
    s.hint:SetShown(s:GetText() == "")
    self:ApplySearch()
  end)
  self.search = search

  -- bag slot strip
  local strip = CreateFrame("Frame", nil, f)
  strip:SetHeight(32)
  strip:SetPoint("TOPLEFT", PAD, -BAR_H - SEARCH_H - 6)
  strip:SetPoint("TOPRIGHT", -PAD, -BAR_H - SEARCH_H - 6)
  strip:Hide()
  self.strip = strip

  local content = CreateFrame("Frame", nil, f)
  content:SetHeight(10)
  self.content = content

  self.empty = W.Text(content, "", 12, "muted", "regular", "CENTER")
  self.empty:SetPoint("TOP", 0, -20)
  self.empty:SetWordWrap(true)

  -- footer
  local foot = CreateFrame("Frame", nil, f)
  foot:SetPoint("BOTTOMLEFT", 50, 16); foot:SetPoint("BOTTOMRIGHT", -50, 16); foot:SetHeight(FOOT_H - 20) -- clear of the corners
  local fl = W.Line(foot, true, "lineSoft"); fl:SetPoint("TOPLEFT"); fl:SetPoint("TOPRIGHT")
  self.money = W.Text(foot, "", 12, "text"); self.money:SetPoint("LEFT", 0, 0)
  self.slots = W.Text(foot, "", 11, "muted", "regular", "RIGHT"); self.slots:SetPoint("RIGHT", 0, 0)
  if isBank then
    -- Blizzard's own bank window, for buying bank tabs
    self.blizBtn = W.Button(foot, "Blizzard bank", "ghost", function() R.BankWin:ToggleBlizzard() end)
    self.blizBtn:SetHeight(22)
    self.blizBtn:SetPoint("RIGHT", self.slots, "LEFT", -10, 0)
    self.blizBtn:HookScript("OnEnter", function(s) W.Tip(s, "Blizzard bank", { "Show Blizzard's bank window, for buying bank tabs." }) end)
    self.blizBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
  end

  R:Listen("STACKER", function(running) self.stackBtn:SetAlpha(running and 0.4 or 1) end)
end

function Win:Columns()
  return self.view == "bank" and (db().bankColumns or 12) or (db().columns or 10)
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
-- The free slot to show as the "Free" cell: one in an ordinary bag if there is
-- one (a herb, mining or reagent bag only takes its own kind of item).
local function DropSlot(free)
  local family = {}
  for _, fs in ipairs(free) do
    local bag = fs[1]
    if family[bag] == nil then
      local _, f = C_Container.GetContainerNumFreeSlots(bag)
      family[bag] = (type(f) == "number" and not R.IsSecret(f)) and f or 0
    end
    if family[bag] == 0 then return fs end
  end
  return free[1]
end

local function SortItems(items)
  for _, e in ipairs(items) do
    e.catOrder = D.CAT_ORDER[e.cat] or 99
    e.key = D.SortKey(e.id)
  end
  table.sort(items, function(a, b)
    if a.catOrder ~= b.catOrder then return a.catOrder < b.catOrder end
    if a.key ~= b.key then return a.key < b.key end
    if (a.q or 0) ~= (b.q or 0) then return (a.q or 0) > (b.q or 0) end
    if a.name ~= b.name then return a.name < b.name end
    return (a.count or 0) > (b.count or 0)
  end)
end

function Win:Refresh()
  local f = self.frame
  if not f or not f:IsShown() then return end
  if InCombatLockdown() then self.dirty = true; self:UpdateInPlace(); return end
  self.dirty = false

  local me = D.Me()
  local char = self.char or me
  local view = self.view
  local atBank = R.Bags.atBank
  -- live: your own bags, or your own bank in the bank window while at the bank
  local live = (char == me) and ((view == "bags" and self.kind == "bags") or (view == "bank" and self.kind == "bank" and atBank))
  local cols = self:Columns()
  local width = PAD * 2 + cols * (SIZE + GAP) - GAP

  -- title bar
  local rec = D.CharRecord(char)
  local cc = rec.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[rec.class]
  self.who.text:SetText(cc and ("|c" .. cc.colorStr .. char .. "|r") or char)
  self.who:SetWidth(self.who.text:GetStringWidth() + 22)
  local headW = PAD + 2 + self.who:GetWidth()
  if self.bagsChip then
    for _, c in ipairs({ self.bagsChip, self.bankChip, self.mailChip }) do
      c:SetWidth(math.max(48, c.label:GetStringWidth() + 30)) -- re-measure: fonts may have loaded since creation
    end
    self.bagsChip:ClearAllPoints(); self.bagsChip:SetPoint("BOTTOMLEFT", self.who, "BOTTOMRIGHT", 10, -3)
    self.bankChip:ClearAllPoints(); self.bankChip:SetPoint("LEFT", self.bagsChip, "RIGHT", 2, 0)
    self.mailChip:ClearAllPoints(); self.mailChip:SetPoint("LEFT", self.bankChip, "RIGHT", 2, 0)
    self.bagsChip:SetActive(view == "bags")
    self.bankChip:SetActive(view == "bank")
    self.mailChip:SetActive(view == "mail")
    headW = headW + 10 + self.bagsChip:GetWidth() + self.bankChip:GetWidth() + self.mailChip:GetWidth() + 8
  end
  -- right side: stack, bag slots (+ Fill bank on the bank window), always reserved
  local rightW = PAD + 26 + 2 + 26 + 14
  if self.fillBtn then rightW = rightW + 6 + math.max(60, self.fillBtn:GetWidth()) end
  local canBuy = live and self.buyBtn and Win.CanBuyBank()
  if canBuy then rightW = rightW + 6 + math.max(60, self.buyBtn:GetWidth()) end
  -- never narrower than the title bar needs, whatever the column count or resolution
  width = math.max(width, math.ceil(headW + rightW))
  f:SetWidth(width)
  if self.fillBtn then self.fillBtn:SetShown(live) end
  if self.buyBtn then self.buyBtn:SetShown(canBuy and true or false) end
  self.stackBtn:SetShown(live)
  self.slotsBtn:SetShown(live)

  -- bag slot strip
  local showStrip = live and db()[self.kind == "bank" and "showBankSlots" or "showBagSlots"]
  self.strip:SetShown(showStrip and true or false)
  if showStrip then self:UpdateStrip() end
  local top = BAR_H + SEARCH_H + 6 + (showStrip and STRIP_H or 0)
  self.content:ClearAllPoints()
  self.content:SetPoint("TOPLEFT", PAD, -top)
  self.content:SetPoint("TOPRIGHT", -PAD, -top)

  -- hide everything this window shows
  local myBags = (self.kind == "bank") and D.BANK or D.BAGS
  for _, bag in ipairs(myBags) do
    for _, b in pairs(Pool.secure[bag] or {}) do b:Hide() end
  end
  for _, b in ipairs(self.cached) do b:Hide(); b.entry = nil end
  for _, h in ipairs(self.headers) do h:Hide() end
  self.cells = {}

  local items, free, total, freeCount
  if live then
    self:EnsureButtons(myBags)
    items, free, total = D.Scan(myBags)
    freeCount = #free
  else
    local which = view
    local key = view == "bags" and "bag" or view
    items, rec = D.Saved(char, which)
    total = rec[key .. "Total"]
    freeCount = rec[key .. "Free"]
  end
  SortItems(items)

  local y, hi, ci, cat, col = 0, 0, 0, nil, 0
  local CELL = SIZE + GAP
  local top1, x0, wide = 0, 0, 0 -- this row of sections: its top, where the last one starts, how many cells it takes
  local function place(btn)
    if col >= cols then col = 0; y = y - SIZE - GAP end
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", self.content, "TOPLEFT", col * CELL, y)
    btn:Show()
    col = col + 1
  end
  -- small sections share a row while they fit, with a cell between them
  local function header(name, n)
    hi = hi + 1
    local h = self:Header(hi)
    h.text:SetText(name)
    h.count:SetText(n and tostring(n) or "")
    local need = math.max(n or 1, math.ceil((h.text:GetStringWidth() + 6 + h.count:GetStringWidth()) / CELL))
    local beside = x0 + wide + 1
    if cat and y == top1 - HEAD_H and beside + need <= cols then
      x0 = beside
    else
      if cat then y = y - CELL - 6 end
      top1, x0 = y, 0
      y = y - HEAD_H
    end
    wide, col = need, x0
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", self.content, "TOPLEFT", x0 * CELL, top1)
    h:SetWidth(need * CELL)
    h:Show()
  end

  local counts = {}
  for _, e in ipairs(items) do counts[e.cat] = (counts[e.cat] or 0) + 1 end
  for _, e in ipairs(items) do
    if e.cat ~= cat then header(e.cat, counts[e.cat]); cat = e.cat end
    local btn
    if live then
      btn = Pool.secure[e.bag] and Pool.secure[e.bag][e.slot]
      if btn then FillSecure(btn, e) end
    else
      ci = ci + 1
      btn = self:Cached(ci)
      FillCached(btn, e)
    end
    if btn then
      place(btn)
      table.insert(self.cells, { btn = btn, e = e })
    end
  end

  -- one "free" cell: drop items on it, shows how many slots are free
  if freeCount and freeCount > 0 then
    header("Free", nil); cat = "Free"
    local btn
    local fs = live and DropSlot(free)
    if fs then
      btn = Pool.secure[fs[1]] and Pool.secure[fs[1]][fs[2]]
      if btn then Blank(btn, tostring(freeCount)) end
    else
      ci = ci + 1
      btn = self:Cached(ci)
      FillCached(btn, nil, tostring(freeCount))
    end
    if btn then place(btn) end
  end

  local contentH = cat and (-y + SIZE) or 60
  if #items == 0 and not (freeCount and freeCount > 0) then
    if view == "bank" and not live then
      self.empty:SetText(char == me and "Visit a banker once and your bank will show here." or (char .. "'s bank hasn't been seen yet. Log in and visit a banker."))
    elseif view == "mail" then
      self.empty:SetText("No mail with items. Items you send to your characters show here, and each mailbox is read when you open it.")
    else
      self.empty:SetText("Nothing here yet.")
    end
    self.empty:SetWidth(width - PAD * 2)
    self.empty:Show()
  else
    self.empty:Hide()
  end

  self.content:SetHeight(contentH)
  f:SetHeight(top + contentH + 10 + FOOT_H)
  f:SetScale(R:FitScale(width, top + contentH + 10 + FOOT_H))

  -- footer
  local money = (char == me) and GetMoney() or rec.money
  self.money:SetText(money and T.Money(money) or "")
  local slotTxt = freeCount and (freeCount .. " free") or ""
  if not live then
    local when = (view == "bank" and rec.bankUpdated) or (view == "mail" and rec.mailUpdated) or (view == "bags" and rec.updated)
    if when then
      local mins = math.floor((time() - when) / 60)
      local age = mins < 60 and (mins .. "m") or (mins < 1440 and (math.floor(mins / 60) .. "h") or (math.floor(mins / 1440) .. "d"))
      slotTxt = slotTxt .. T.Hex("dim", "   seen " .. age .. " ago")
    end
  end
  self.slots:SetText(slotTxt)
  if self.blizBtn then self.blizBtn:SetShown(live) end
  self:MarkNew()
  self:ApplySearch()
end

-- In combat: refresh what each shown button holds, without moving anything.
function Win:UpdateInPlace()
  for _, cell in ipairs(self.cells or {}) do
    local b = cell.btn
    local bag = b:GetParent() and b:GetParent():GetID()
    local slot = b:GetID()
    if bag and Pool.secure[bag] and Pool.secure[bag][slot] == b then
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        FillSecure(b, { bag = bag, slot = slot, id = info.itemID, count = info.stackCount, q = info.quality, link = info.hyperlink, icon = info.iconFileID, locked = info.isLocked })
      else
        Blank(b)
      end
    end
  end
  self:MarkNew()
  self.money:SetText(T.Money(GetMoney()))
end

function Win:ApplySearch()
  local q = self.search and self.search:GetText():lower() or ""
  for _, cell in ipairs(self.cells or {}) do
    local match = q == "" or (cell.e.name or ""):lower():find(q, 1, true) ~= nil
    if self.only then match = self.only(cell.e.id) end
    cell.btn:SetAlpha(match and 1 or 0.2)
  end
end

-- Fade everything this doesn't say yes to (item ID -> true); nil: back to normal
function Win:Spotlight(only)
  self.only = only
  self:ApplySearch()
end

---------------------------------------------------------------------------
-- Character menu
---------------------------------------------------------------------------
function Win:ToggleCharMenu()
  local m = self.menu
  if not m then
    m = CreateFrame("Frame", nil, self.frame, "BackdropTemplate")
    W.Skin(m, "bg", "line")
    m:SetFrameStrata("DIALOG")
    m.rows = {}
    self.menu = m
  end
  if m:IsShown() then m:Hide(); return end
  local chars = D.Characters()
  local y = -10
  for i, c in ipairs(chars) do
    local row = m.rows[i]
    if not row then
      row = CreateFrame("Button", nil, m)
      row:SetHeight(24)
      row.name = W.Text(row, "", 12, "text"); row.name:SetPoint("LEFT", 10, 0)
      row.info = W.Text(row, "", 11, "muted", "regular", "RIGHT"); row.info:SetPoint("RIGHT", -10, 0)
      local hl = row:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.85, 0.55, 0.08)
      m.rows[i] = row
    end
    local cc = c.rec.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.rec.class]
    row.name:SetText(cc and ("|c" .. cc.colorStr .. c.name .. "|r") or c.name)
    row.info:SetText(c.rec.money and T.Money(c.rec.money) or "")
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 7, y); row:SetPoint("TOPRIGHT", -7, y)
    row:SetScript("OnClick", function()
      self.char = (c.name ~= D.Me()) and c.name or nil
      m:Hide()
      self:Refresh()
    end)
    row:Show()
    y = y - 24
  end
  for i = #chars + 1, #m.rows do m.rows[i]:Hide() end
  m:SetSize(250, -y + 10)
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", self.who, "BOTTOMLEFT", -4, -4)
  m:Show()
end

---------------------------------------------------------------------------
-- Open / close
---------------------------------------------------------------------------
function Win:Open()
  self:Build()
  self.frame:Show()
  self:Refresh()
end

function Win:Close()
  if not self.frame then return end
  self.frame:Hide()
  if self.menu then self.menu:Hide() end
  self.char = nil
  self.auto = false
  if self.kind == "bags" then self.view = "bags" end
end

function Win:Toggle()
  if self.frame and self.frame:IsShown() then self:Close() else self:Open() end
end

function Win:IsShown() return self.frame and self.frame:IsShown() or false end

function Win:SetView(v)
  self.view = v
  self:Refresh()
end

function Win:ApplyAppearance()
  if not self.frame then return end
  self.frame:SetScale(R:FitScale(self.frame:GetWidth(), self.frame:GetHeight()))
  W.Alpha(self.frame, R.db.ui.alpha)
end

---------------------------------------------------------------------------
-- Bank window: stands in for Blizzard's. Blizzard's stays open but hidden
-- off screen (closing it would end the bank session).
---------------------------------------------------------------------------
function Win:ConcealBlizzard()
  local bf = BankFrame
  if not bf or self.concealed then return end
  self.savedPoints = {}
  for i = 1, (bf.GetNumPoints and bf:GetNumPoints() or 0) do self.savedPoints[i] = { bf:GetPoint(i) } end
  bf:SetAlpha(0)
  bf:EnableMouse(false)
  pcall(function()
    bf:ClearAllPoints()
    bf:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 4000, -4000)
  end)
  self.concealed = true
end

function Win:RevealBlizzard()
  local bf = BankFrame
  if not bf or not self.concealed then return end
  bf:SetAlpha(1)
  bf:EnableMouse(true)
  pcall(function()
    bf:ClearAllPoints()
    if self.savedPoints and #self.savedPoints > 0 then
      for _, p in ipairs(self.savedPoints) do bf:SetPoint(unpack(p)) end
    else
      bf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
    end
  end)
  self.concealed = false
end

-- Can another bank tab (or, on the old bank, bag slot) be bought?
function Win.CanBuyBank()
  if C_Bank and C_Bank.CanPurchaseBankTab and Enum and Enum.BankType then
    local ok, can = pcall(C_Bank.CanPurchaseBankTab, Enum.BankType.Character)
    return ok and can == true
  end
  if GetNumBankSlots then
    local _, full = GetNumBankSlots()
    return full == false
  end
  return false
end

function Win.NextBankCost()
  if C_Bank and C_Bank.FetchNextPurchasableBankTabData and Enum and Enum.BankType then
    local ok, d = pcall(C_Bank.FetchNextPurchasableBankTabData, Enum.BankType.Character)
    if ok and type(d) == "table" and type(d.tabCost) == "number" then return d.tabCost end
  end
  if GetNumBankSlots and GetBankSlotCost then
    local n = GetNumBankSlots()
    local ok, c = pcall(GetBankSlotCost, n)
    if ok and type(c) == "number" then return c end
  end
  return nil
end

function Win:ToggleBlizzard()
  if self.concealed then self:RevealBlizzard() else self:ConcealBlizzard() end
end

-- Our bank window closed while at the bank: end the bank session too.
function Win:OnBankHidden()
  if self.closingFromGame then return end
  if R.Bags.atBank then
    if C_Bank and C_Bank.CloseBankFrame then pcall(C_Bank.CloseBankFrame)
    elseif CloseBankFrame then pcall(CloseBankFrame) end
  end
end

R.Bags = NewWindow("bags", "ROZZAuiBags")
R.BankWin = NewWindow("bank", "ROZZAuiBank")
R.Bags.Pool = Pool
