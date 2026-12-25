-- Class tools, mage: right-click an untranslated scroll in your bags to cast
-- Comprehend Scroll on it, and hold Alt to pick those scrolls out in the bag.
--
-- Casting needs a secure button, and a bag button can't be made into one. So
-- while you point at a scroll, an invisible secure button lies over it. It
-- hands left clicks, drags and the tooltip on to the item itself: letting them
-- fall through (SetPassThroughButtons, SetPropagateMouseMotion) isn't allowed on
-- every frame, and 1.20.0, which relied on it, did nothing in game. It is gone
-- in combat, and wherever right-click already does something (vendor, mail,
-- trade, bank, auction house). ROZZAui's own bags only.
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

-- What happened, step by step, for /rozza scrollcheck. Saved with the character
-- (the last 40), so it can be read from the file after a /reload.
local function Trace(...)
  local out = {}
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    out[i] = IsSecret(v) and "hidden" or tostring(v)
  end
  local log = R.char.scrollLog
  if type(log) ~= "table" then log = {}; R.char.scrollLog = log end
  local s = table.concat(out, " ")
  if M.traced == s then return end -- once is enough
  M.traced = s
  log[#log + 1] = ("%.1f "):format(GetTime()) .. s
  if #log > 40 then table.remove(log, 1) end
end
local function Under() -- what the mouse is on
  local t = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
  local out = {}
  for _, f in ipairs(t or {}) do out[#out + 1] = tostring(f.GetDebugName and f:GetDebugName() or f:GetName()) end
  return #out > 0 and table.concat(out, ",") or "nothing"
end

function M:HideScroll(why)
  local b = self.scrollBtn
  if not b or InCombatLockdown() then return end
  if b.over then Trace("hide:", why or "?") end
  b.over = nil
  b:Hide(); b:ClearAllPoints()
end

-- Do to the item what was done to the button lying over it
local function Pass(b, script, ...)
  local o = b.over
  local fn = o and o:GetScript(script)
  if fn then
    local ok, err = pcall(fn, o, ...)
    if not ok then R:Error("scrolls", err) end
  end
end

-- Two ways to aim the spell at the scroll. If a click comes to nothing (no
-- cast, no error from the game) the other one is used from then on.
local function Aim(b)
  if M.scrollMacro then
    b:SetAttribute("*type2", "macro")
    b:SetAttribute("*macrotext2", "/cast Comprehend Scroll\n/use " .. b.bag .. " " .. b.slot)
  else
    b:SetAttribute("*type2", "spell")
    b:SetAttribute("*spell2", COMPREHEND)
  end
  b:SetAttribute("target-bag", b.bag)
  b:SetAttribute("target-slot", b.slot)
end

local function Note(s) M.scrollLast = s; Trace("result:", s) end
function M:ScrollNews(what)
  local c = self.scrollClicked
  if not c or c.done then return end
  c.done = true
  Note((c.macro and "macro" or "direct") .. ": " .. what)
end
local function Clicked()
  local c = { macro = M.scrollMacro }
  local early = M.scrollEarly -- the game can answer during the click itself
  M.scrollClicked, M.scrollEarly = c, nil
  if early then M:ScrollNews(early) end
  R:After(1.5, function()
    if M.scrollClicked ~= c then return end
    M.scrollClicked = nil
    if c.done then return end
    Note((c.macro and "macro" or "direct") .. ": nothing happened" .. (SpellIsTargeting and SpellIsTargeting() and ", spell left on the cursor" or ""))
    if not c.macro then
      M.scrollMacro = true
      if M.scrollBtn.over and not InCombatLockdown() then Aim(M.scrollBtn) end
      R:Print(T.Hex("warn", "the game didn't cast Comprehend Scroll.") .. " Right-click it once more: this time another way is used.")
    else
      R:Print(T.Hex("warn", "the game didn't cast Comprehend Scroll.") .. " Please send a picture of /rozza scrollcheck.")
    end
  end)
end

function M:BuildScroll()
  if self.scrollBtn or InCombatLockdown() then return end
  local b = CreateFrame("Button", "ROZZAuiScrollButton", UIParent, "SecureActionButtonTemplate")
  b:Hide()
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:EnableMouse(true)
  b:SetAttribute("useOnKeyDown", false)
  b:SetScript("OnEnter", function(s) Trace("button: mouse on it"); Pass(s, "OnEnter") end)
  b:SetScript("OnLeave", function(s) Trace("button: mouse left it"); Pass(s, "OnLeave"); M:HideScroll("left") end)
  b:SetScript("OnDragStart", function(s) Pass(s, "OnDragStart", "LeftButton") end)
  b:SetScript("OnReceiveDrag", function(s) Pass(s, "OnReceiveDrag") end)
  b:HookScript("PreClick", function(_, button) Trace("button: click", button); if button == "RightButton" then M.scrollClicked, M.scrollEarly, M.scrollPress = nil, nil, true end end)
  b:HookScript("PostClick", function(s, button)
    if button == "RightButton" then M.scrollPress = nil; Clicked() else Pass(s, "OnClick", button, false) end
  end)
  b:SetScript("OnUpdate", function(s)
    if InCombatLockdown() then return end
    if not s.over or not s.over:IsVisible() or Busy() then M:HideScroll(Busy() or "bag closed") end
  end)
  self.scrollBtn = b
end

-- You point at one of our bag buttons (Bags/Window.lua): is it a scroll?
function M:OverItem(o)
  local ok, err = pcall(self.PlaceOver, self, o)
  if not ok then Trace("ERROR", err); R:Error("scrolls", err) end
end
function M:PlaceOver(o)
  local b = self.scrollBtn
  if not b or not self.db.scrollClick or InCombatLockdown() then return end
  local bag, slot = o:GetParent():GetID(), o:GetID()
  if not ScrollAt(bag, slot) then return end
  if not o.rozzaHeard then
    o.rozzaHeard = true
    o:HookScript("OnClick", function(_, button) Trace("the ITEM got a click:", button, "| mouse on", Under()) end)
  end
  Trace("pointing at bag", bag, "slot", slot, Busy() or "")
  if Busy() then return end
  if not (b:IsShown() and b.over == o) then
    b.over, b.bag, b.slot = o, bag, slot
    Aim(b)
    b:ClearAllPoints(); b:SetAllPoints(o)
    -- a layer above the bag window (HIGH), not just a higher level: the game
    -- raises that window as a whole, over anything else on its own layer
    b:SetFrameStrata("DIALOG")
    b:Show()
    Trace("placed: shown", b:IsShown(), "visible", b:IsVisible(), "mouse", b:IsMouseEnabled(), b:GetFrameStrata(), b:GetFrameLevel(), "item", o:GetFrameStrata(), o:GetFrameLevel(),
      "size", math.floor(b:GetWidth() or 0), math.floor(b:GetHeight() or 0))
    R:After(0.3, function() if b.over == o then Trace("mouse now on:", Under()) end end)
  end
  self:ScrollHint(GameTooltip, bag, slot)
end

function M:ScrollHint(tt, bag, slot)
  local b = self.scrollBtn
  if not (b and b:IsShown() and b.over and b.bag == bag and b.slot == slot and tt:GetOwner() == b.over) or M.scrollHinted then return end
  M.scrollHinted = true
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
  local known = (IsPlayerSpell and IsPlayerSpell(COMPREHEND)) or (IsSpellKnown and IsSpellKnown(COMPREHEND))
  say("Comprehend Scroll: " .. (known and "known" or "the game says NOT KNOWN"))
  say("button: " .. (not self.scrollBtn and "NOT MADE" or "ready") .. (InCombatLockdown() and ", in combat" or "")
    .. (Busy() and (", waiting: " .. Busy()) or "") .. ", aims " .. (self.scrollMacro and "by macro" or "directly"))
  say("last right-click: " .. (self.scrollLast or "none caught"))
  local log = R.char.scrollLog or {}
  for i = math.max(1, #log - 7), #log do say("  " .. log[i]) end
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
  -- the game fills the tooltip again several times a second: put the line back
  if GameTooltip.SetBagItem then
    hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot)
      M.scrollHinted = nil
      M:ScrollHint(tt, bag, slot)
    end)
  end
  local function news(what)
    if M.scrollPress then M.scrollEarly = M.scrollEarly or what else M:ScrollNews(what) end
  end
  for ev, what in pairs({ UNIT_SPELLCAST_SENT = "cast sent", UNIT_SPELLCAST_START = "casting", UNIT_SPELLCAST_SUCCEEDED = "cast", UNIT_SPELLCAST_FAILED = "the cast failed" }) do
    R:OnUnit("player", ev, function() news(what) end)
  end
  R:On("UI_ERROR_MESSAGE", function(_, msg) news("the game said: " .. (type(msg) == "string" and not IsSecret(msg) and msg or "an error")) end)
  R:On("PLAYER_REGEN_DISABLED", function() M:HideScroll() end) -- just before the lock
  R:On("PLAYER_REGEN_ENABLED", function() M:BuildScroll() end) -- logged in fighting
  R:On("BAG_UPDATE_DELAYED", function()
    local b = M.scrollBtn
    if b and b.over and not ScrollAt(b.bag, b.slot) then M:HideScroll() end
  end)
  R:On("MODIFIER_STATE_CHANGED", function(key) if key == "LALT" or key == "RALT" then M:AltScrolls() end end)
end
