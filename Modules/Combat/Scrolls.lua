-- Class tools, mage: right-click an untranslated scroll in your bags to cast
-- Comprehend Scroll on it, and hold Alt to pick those scrolls out in the bag.
--
-- Casting needs a secure button, and a bag button can't be made into one. So
-- while you point at a scroll, an invisible secure button lies over it that
-- takes the right button only: left clicks, drags and pointing go through to
-- the item. It is gone in combat, and wherever right-click already does
-- something (vendor, mail, trade, bank, auction house).
local _, R = ...
local T = R.T
local IsSecret = R.IsSecret
local M = R.modules.combat

local COMPREHEND = 1296017 -- "Decipher an untranslated scroll.", cast on an item
-- "Scroll: KWYJIBO" and so on: everything that asks for the Comprehension skill
local SCROLLS = {}
for _, id in ipairs({ 211780, 211784, 211785, 211786, 211787, 211853, 211854, 211855, 213543, 213544, 213545,
                      213546, 213547, 281015, 281016, 281017, 281018 }) do SCROLLS[id] = true end
local ICON = 237446 -- they share an icon, and no other scroll has it: catches ones added later

function M.IsScroll(id)
  if not id or IsSecret(id) then return false end
  if SCROLLS[id] == nil then
    local _, _, _, _, icon, class, sub = (C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant)(id)
    if not class then return false end
    SCROLLS[id] = icon == ICON and class == 0 and sub == 4
  end
  return SCROLLS[id]
end

local function Known(id) return (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) or false end
function M:ComprehendSpell()
  if Known(COMPREHEND) then return COMPREHEND end
  return (M.Known("Comprehend Scroll"))
end

-- Right-click means something else while one of these is open
local function Busy()
  if R.Bags and R.Bags.atBank then return "the bank is open" end
  for _, n in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame", "BankFrame", "GuildBankFrame" }) do
    local f = _G[n]
    if f and f.IsShown and f:IsShown() then return n .. " is open" end
  end
end

local function ScrollAt(bag, slot)
  local info = C_Container.GetContainerItemInfo(bag, slot)
  return info and M.IsScroll(info.itemID) and info or nil
end

function M:HideScroll()
  local b = self.scrollBtn
  if not b or InCombatLockdown() then return end
  b.over = nil
  b:Hide(); b:ClearAllPoints()
end

function M:BuildScroll()
  if self.scrollBtn or InCombatLockdown() then return end
  local b = CreateFrame("Button", "ROZZAuiScrollButton", UIParent, "SecureActionButtonTemplate")
  b:Hide()
  b:RegisterForClicks("RightButtonUp")
  b:SetAttribute("useOnKeyDown", false)
  b:SetAttribute("*type2", "spell")
  -- without these it would swallow left clicks and the tooltip: then don't use it
  self.scrollThrough = pcall(function()
    b:SetPassThroughButtons("LeftButton", "MiddleButton", "Button4", "Button5")
    b:SetPropagateMouseMotion(true)
  end)
  b:SetScript("OnUpdate", function(s)
    if InCombatLockdown() then return end
    if not s.over or not s.over:IsVisible() or not s:IsMouseOver() or Busy() then M:HideScroll() end
  end)
  self.scrollBtn = b
end

-- The tooltip of a bag item is up: is it a scroll we can read?
function M:OverItem(tt, bag, slot)
  if not self.db.scrollClick or InCombatLockdown() or not self.scrollBtn or not self.scrollThrough then return end
  if type(bag) ~= "number" or type(slot) ~= "number" or not ScrollAt(bag, slot) or Busy() then return end
  local spell = self:ComprehendSpell()
  if not spell then return end
  -- only over the bag button itself (other things show bag tooltips too)
  local o = tt:GetOwner()
  if not o or not o.GetID or o:GetID() ~= slot then return end
  local p = o:GetParent()
  if not ((p and p.GetID and p:GetID() == bag) or (o.GetBagID and o:GetBagID() == bag)) then return end
  local b = self.scrollBtn
  if b.over ~= o or b.bag ~= bag or b.slot ~= slot then
    b.over, b.bag, b.slot = o, bag, slot
    b:SetAttribute("*spell2", spell)
    b:SetAttribute("target-bag", bag)
    b:SetAttribute("target-slot", slot)
    b:ClearAllPoints(); b:SetAllPoints(o)
    b:SetFrameStrata(o:GetFrameStrata() or "HIGH")
    b:SetFrameLevel((o:GetFrameLevel() or 1) + 20)
    b:Show()
  end
  tt:AddLine(T.Hex("gold", "Right-click to comprehend"))
  tt:Show()
end

-- Alt held: everything in the bag but those scrolls fades
function M:AltScrolls()
  local B = R.Bags
  if not (B and B.Spotlight) then return end
  local on = false
  if self.db.scrollAlt and IsAltKeyDown() and B:IsShown() then
    for _, c in ipairs(B.cells or {}) do if M.IsScroll(c.e and c.e.id) then on = true; break end end
  end
  if on ~= (B.only ~= nil) then B:Spotlight(on and M.IsScroll or nil) end
  -- letting go while the game isn't in front sends no word: keep looking
  if on and not self.altLook then
    self.altLook = true
    R:After(0.3, function() M.altLook = false; M:AltScrolls() end)
  end
end

-- /rozza scrollcheck
function M:ScrollWhy()
  local out = {}
  local function say(s) out[#out + 1] = s; R:Print(s) end
  local class = select(2, UnitClass("player"))
  say("class: " .. tostring(class) .. (class == "MAGE" and "" or " (scrolls are for mages)"))
  say("right-click: " .. (self.db.scrollClick and "on" or "OFF") .. ", Alt: " .. (self.db.scrollAlt and "on" or "OFF"))
  say("Comprehend Scroll: " .. (self:ComprehendSpell() and "known" or "NOT KNOWN"))
  say("button: " .. (not self.scrollBtn and "not made" or self.scrollThrough and "ready" or "can't let left clicks through, so it isn't used")
    .. (InCombatLockdown() and ", in combat" or "") .. (Busy() and (", waiting: " .. Busy()) or ""))
  local n = 0
  for _, bag in ipairs(R.BagData.BAGS) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = ScrollAt(bag, slot)
      if info then n = n + 1; say("  bag " .. bag .. " slot " .. slot .. ": " .. tostring(info.hyperlink or info.itemID)) end
    end
  end
  say(n .. " untranslated in your bags")
  return out
end

function M:EnableScrolls()
  if select(2, UnitClass("player")) ~= "MAGE" then return end
  self:BuildScroll()
  if GameTooltip.SetBagItem then
    hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot)
      local ok, err = pcall(M.OverItem, M, tt, bag, slot)
      if not ok then R:Error("scrolls", err) end
    end)
  end
  R:On("PLAYER_REGEN_DISABLED", function() M:HideScroll() end) -- just before the lock
  R:On("PLAYER_REGEN_ENABLED", function() M:BuildScroll() end) -- logged in fighting
  R:On("BAG_UPDATE_DELAYED", function()
    local b = M.scrollBtn
    if b and b.over and not ScrollAt(b.bag, b.slot) then M:HideScroll() end
  end)
  R:On("MODIFIER_STATE_CHANGED", function(key) if key == "LALT" or key == "RALT" then M:AltScrolls() end end)
end
