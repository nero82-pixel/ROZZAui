-- Farming module: session tracker. Counts what lands in your bags (and gold
-- looted) while a session runs, valued as vendor, AH and craft-with-an-alt.
-- Gains while a vendor, bank, mail, trade, AH or crafting window is open don't count.
local _, R = ...
local T, W, P, V, D = R.T, R.W, R.Prices, R.FarmValues, R.BagData

local M = R:NewModule("farm", {
  name = "Farming",
  icon = "farm",
  order = 25,
  desc = "Farm sessions: what you looted and what it's worth to a vendor, on the AH, or crafted by one of your characters.",
  replaces = "Playfulls (farm sessions)",
  dockHint = "Click: session tracker.  Right-click: details",
  defaults = { history = {}, trackerPos = {}, showTracker = true },
})

---------------------------------------------------------------------------
-- Session state (per character, survives /reload)
---------------------------------------------------------------------------
local function S() return R.char.farm end

local function Elapsed()
  local s = S()
  if not s then return 0 end
  local e = s.elapsed or 0
  if s.running and not s.paused and s.resumedAt then e = e + (time() - s.resumedAt) end
  return e
end

local function Clock(sec)
  sec = math.floor(sec)
  local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
  if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
  return string.format("%d:%02d", m, s)
end

local function PerHour(total, sec)
  if sec < 60 then return nil end
  return total * 3600 / sec
end

function M:Start()
  R.char.farm = { running = true, paused = false, elapsed = 0, resumedAt = time(), items = {}, money = 0,
    zone = GetZoneText and GetZoneText() or "", started = time() }
  self.last = self:Counts()
  self.lastMoney = GetMoney()
  R:Fire("FARM_CHANGED")
end

function M:TogglePause()
  local s = S()
  if not s or not s.running then return end
  if s.paused then
    s.paused, s.resumedAt = false, time()
    self.last = self:Counts()
    self.lastMoney = GetMoney()
  else
    s.elapsed = Elapsed()
    s.paused, s.resumedAt = true, nil
  end
  R:Fire("FARM_CHANGED")
end

function M:Stop()
  local s = S()
  if not s or not s.running then return end
  local t = self:Totals()
  if t.count > 0 or (s.money or 0) > 0 then
    table.insert(self.db.history, 1, {
      started = s.started, duration = Elapsed(), zone = s.zone, money = s.money,
      vendor = t.vendor, safe = t.safe, best = t.best, items = t.count, top = t.topName,
    })
    while #self.db.history > 25 do table.remove(self.db.history) end
  end
  R.char.farm = nil
  R:Fire("FARM_CHANGED")
end

function M:Running() local s = S(); return s and s.running and not s.paused end

---------------------------------------------------------------------------
-- Gain tracking from bag contents
---------------------------------------------------------------------------
function M:Counts()
  local c = {}
  local items = D.Scan(D.BAGS)
  for _, e in ipairs(items) do c[e.id] = (c[e.id] or 0) + e.count end
  return c
end

-- Gains don't count while one of these windows is open (or just after it closes)
local WINDOWS = { "MerchantFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame", "AuctionFrame",
  "ProfessionsFrame", "TradeSkillFrame", "CraftFrame", "GuildBankFrame", "BankFrame" }
local blockUntil = 0
local function Blocked()
  if GetTime() < blockUntil then return true end
  if R.Bags and R.Bags.atBank then return true end
  for _, name in ipairs(WINDOWS) do
    local f = _G[name]
    if type(f) == "table" and f.IsShown and f:IsShown() then return true end
  end
  return false
end
local function Block(_, on)
  -- opening or closing any of them: ignore bag changes for a moment either side
  blockUntil = math.max(blockUntil, GetTime() + (on and 0.5 or 1.5))
end

-- Not loot either: gear you take off goes into your bags, and so do the
-- results of disenchanting, milling and prospecting, or of a craft made
-- without the professions window open.
local BREAK_DOWN = { [13262] = true, [51005] = true, [31252] = true } -- Disenchant, Milling, Prospecting
local brokeAt = 0
local function OnPlayerSpell(_, _, spellID)
  if not M:Running() or not spellID or R.IsSecret(spellID) then return end
  local craft = false
  if C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo then
    local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spellID)
    craft = ok and type(info) == "table" and info.learned and true or false
  end
  if BREAK_DOWN[spellID] or craft then
    brokeAt = GetTime()
    blockUntil = math.max(blockUntil, GetTime() + 3)
  end
end

-- counts: what's in the bags, when the Bags module has just counted it
function M:OnBags(counts)
  if not self:Running() then return end -- starting or resuming counts afresh
  local now = counts or self:Counts()
  if self.last and not Blocked() then
    local s = S()
    local gained = false
    for id, n in pairs(now) do
      local d = n - (self.last[id] or 0)
      if d > 0 then s.items[id] = (s.items[id] or 0) + d; gained = true end
    end
    if gained then R:Fire("FARM_CHANGED") end
  end
  self.last = now
end

function M:OnMoney()
  local m = GetMoney()
  local d = m - (self.lastMoney or m)
  if d > 0 and self:Running() and not Blocked() then
    S().money = (S().money or 0) + d
    R:Fire("FARM_CHANGED")
  end
  self.lastMoney = m
end

---------------------------------------------------------------------------
-- Totals
---------------------------------------------------------------------------
function M:Rows()
  local s = S()
  local rows = {}
  if not s then return rows end
  for id, n in pairs(s.items) do
    local v = V:Item(id)
    table.insert(rows, { id = id, n = n, v = v, name = P.Name(id) })
  end
  table.sort(rows, function(a, b)
    local x, y = a.v.best * a.n, b.v.best * b.n
    if x ~= y then return x > y end
    return a.name < b.name
  end)
  return rows
end

function M:Totals(rows)
  rows = rows or self:Rows()
  local s = S()
  local money = s and s.money or 0
  local t = { vendor = money, safe = money, best = money, ah = money, count = 0, money = money }
  for _, r in ipairs(rows) do
    t.vendor = t.vendor + r.v.vendor * r.n
    t.safe = t.safe + r.v.safe * r.n
    t.best = t.best + r.v.best * r.n
    t.ah = t.ah + (r.v.ah or r.v.vendor) * r.n
    t.count = t.count + r.n
  end
  if rows[1] then t.topName = rows[1].name end
  return t
end

-- Rows and totals as they stand. The tracker, the strip and the page all ask
-- every second: worked out when something was gained or prices changed, and
-- every few seconds for prices still loading.
local kept
local function Drop() kept = nil end
R:Listen("FARM_CHANGED", Drop)
R:Listen("PRICES_CHANGED", Drop)
R:Listen("RECIPES_UPDATED", Drop)
function M:Now()
  if not kept or GetTime() - kept.at > 5 then
    local rows = self:Rows()
    kept = { at = GetTime(), rows = rows, totals = self:Totals(rows) }
  end
  return kept.totals, kept.rows
end

---------------------------------------------------------------------------
-- Mini tracker (on screen while a session runs)
---------------------------------------------------------------------------
function M:BuildTracker()
  if self.tracker then return end
  local db = self.db
  local f = CreateFrame("Frame", "ROZZAuiFarm", UIParent, "BackdropTemplate")
  self.tracker = f
  W.Skin(f, "bg", "line", 0.9)
  f:SetSize(230, 112)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    db.trackerPos.point, db.trackerPos.relPoint, db.trackerPos.x, db.trackerPos.y = p, rp, x, y
  end)
  local pos = db.trackerPos
  if pos.point then f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
  else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -200, -220) end
  f:SetScale(R.db.ui.scale)
  f:Hide()

  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", 1, -1); head:SetPoint("TOPRIGHT", -1, -1); head:SetHeight(24)
  W.Fill(head, "bar"):SetAllPoints()
  local title = W.Caps(head, "Farming"); T.SetColor(title, "gold"); title:SetPoint("LEFT", 8, 0)
  f.clock = W.Text(head, "", 12, "text", "bold", "RIGHT"); f.clock:SetPoint("RIGHT", -8, 0)

  local function line(y, label)
    local l = W.Text(f, label, 11, "soft"); l:SetPoint("TOPLEFT", 10, y)
    local r = W.Text(f, "", 11, "text", "bold", "RIGHT"); r:SetPoint("TOPRIGHT", -10, y)
    return r
  end
  f.vendor = line(-32, "Vendor")
  f.safe = line(-48, "Best guaranteed")
  f.best = line(-64, "Best with AH")

  f.pause = W.Button(f, "Pause", "secondary", function() M:TogglePause() end, 70)
  f.pause:SetHeight(22); f.pause:SetPoint("BOTTOMLEFT", 8, 8)
  f.stop = W.Button(f, "Stop", "secondary", function() M:Stop() end, 60)
  f.stop:SetHeight(22); f.stop:SetPoint("LEFT", f.pause, "RIGHT", 6, 0)
  f.more = W.Button(f, "Details", "ghost", function() R.Hub:Open("farm") end, 64)
  f.more:SetHeight(22); f.more:SetPoint("BOTTOMRIGHT", -8, 8)
end

function M:UpdateTracker()
  local f = self.tracker
  if not f then return end
  local s = S()
  if not s or not s.running or not self.db.showTracker then f:Hide(); return end
  local sec = Elapsed()
  local t = self:Now()
  local function fmt(total)
    local ph = PerHour(total, sec)
    return T.Money(total) .. (ph and T.Hex("muted", "  " .. T.Money(ph) .. "/h") or "")
  end
  f.clock:SetText((s.paused and T.Hex("warn", "paused  ") or "") .. Clock(sec))
  f.vendor:SetText(fmt(t.vendor))
  f.safe:SetText(fmt(t.safe))
  f.best:SetText(fmt(t.best))
  f.pause:SetLabel(s.paused and "Resume" or "Pause")
  f:Show()
end

function M:OnDockClick()
  local s = S()
  if not s or not s.running then R.Hub:Open("farm"); return end
  self.db.showTracker = not self.db.showTracker
  self:UpdateTracker()
end
function M:OnDockRightClick() R.Hub:Open("farm") end

---------------------------------------------------------------------------
-- Hub page
---------------------------------------------------------------------------
local ROUTE_TAG = { vendor = "vendor", ah = "ah", craftVendor = "craftV", craftAH = "craftA" }
W.TAGS.craftV = { "vendorBg", "vendor", "CRAFT + VENDOR" }
W.TAGS.craftA = { "gainBg", "gain", "CRAFT + AH" }

local function Card(parent, title, note)
  local c = W.Frame(parent, 10, 66, "raised", "lineSoft")
  c.title = W.Caps(c, title); c.title:SetPoint("TOPLEFT", 10, -9)
  c.value = W.Text(c, "", 16, "text", "bold"); c.value:SetPoint("TOPLEFT", 10, -24)
  c.note = W.Text(c, note or "", 10, "muted"); c.note:SetPoint("TOPLEFT", 10, -47)
  c.note:SetPoint("RIGHT", c, "RIGHT", -8, 0) -- stay inside the card, whatever the font
  c.note:SetWordWrap(false)
  for _, fs in ipairs({ c.title, c.value }) do fs:SetPoint("RIGHT", c, "RIGHT", -8, 0); fs:SetWordWrap(false) end
  return c
end

function M:BuildSession(tab)
  local PAD = 18
  -- controls
  local status = W.Text(tab, "", 13, "text", "bold"); status:SetPoint("TOPLEFT", PAD, -14)
  local zone = W.Text(tab, "", 11, "muted"); zone:SetPoint("LEFT", status, "RIGHT", 10, 0)
  local start = W.Button(tab, "Start session", "primary", function()
    if S() and S().running then M:TogglePause() else M:Start() end
  end, 110)
  start:SetPoint("TOPRIGHT", -PAD, -10)
  local stop = W.Button(tab, "Stop & save", "secondary", function() M:Stop() end, 96)
  stop:SetPoint("RIGHT", start, "LEFT", -6, 0)

  -- summary cards
  local cards = {}
  local defs = {
    { "Vendor", "Raw items to a vendor" },
    { "Best guaranteed", "Vendor, or craft then vendor" },
    { "Best with AH", "Best of every route" },
    { "Gold looted", "Included in all totals" },
  }
  local cw = math.floor((690 - PAD * 2 - 8 * 3) / 4)
  for i, d in ipairs(defs) do
    local c = Card(tab, d[1], d[2])
    c:SetWidth(cw)
    c:SetPoint("TOPLEFT", PAD + (i - 1) * (cw + 8), -46)
    cards[i] = c
  end

  -- list header
  local head = CreateFrame("Frame", nil, tab)
  head:SetPoint("TOPLEFT", PAD, -124); head:SetPoint("TOPRIGHT", -PAD, -124); head:SetHeight(22)
  local hs = W.Line(head, true, "lineSoft"); hs:SetPoint("BOTTOMLEFT"); hs:SetPoint("BOTTOMRIGHT")
  local COLS = { best = 150, craft = 80, ah = 72, vendor = 72 }
  local hx = -6
  local function hcol(label, w)
    local t = W.Caps(head, label); t:SetJustifyH("RIGHT"); t:SetWidth(w)
    t:SetPoint("RIGHT", hx - 8, 0); hx = hx - 8 - w
  end
  hcol("Best route", COLS.best); hcol("Craft", COLS.craft); hcol("AH", COLS.ah); hcol("Vendor", COLS.vendor)
  W.Caps(head, "Looted"):SetPoint("LEFT", 8, 0)

  local list = W.List(tab, 30, function(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.bestHolder = CreateFrame("Frame", nil, row)
    row.bestHolder:SetSize(COLS.best, 20); row.bestHolder:SetPoint("RIGHT", -8, 0)
    row.bestVal = W.Text(row.bestHolder, "", 12, "text", "bold", "RIGHT"); row.bestVal:SetPoint("RIGHT")
    row.tag = W.Tag(row.bestHolder, "vendor"); row.tag:SetPoint("RIGHT", row.bestVal, "LEFT", -6, 0)
    local rx = -8 - COLS.best
    local function col(w)
      local t = W.Text(row, "", 12, "soft", "regular", "RIGHT"); t:SetWidth(w)
      t:SetPoint("RIGHT", rx - 8, 0); rx = rx - 8 - w
      return t
    end
    row.craft = col(COLS.craft); row.ah = col(COLS.ah); row.vendor = col(COLS.vendor)
    row.name = W.Text(row, "", 12, "text")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0); row.name:SetPoint("RIGHT", row.vendor, "LEFT", -8, 0)
    row:SetScript("OnEnter", function(self)
      local it = self.item; if not it then return end
      local v = it.v
      local lines = {
        { "Vendor, each", T.Money(v.vendor) },
        { "AH lowest after cut, each", v.ah and T.Money(v.ah) or T.Hex("dim", "no AH data") },
      }
      if v.craft and v.craft.vendorVia then
        local c = v.craft.vendorVia
        table.insert(lines, " ")
        table.insert(lines, T.Hex("vendor", "Craft, then vendor") .. "  " .. T.Money(v.craft.vendor) .. " each")
        table.insert(lines, "  " .. c.name .. " (" .. c.prof .. ") by " .. c.char)
      end
      if v.craft and v.craft.ahVia then
        local c = v.craft.ahVia
        table.insert(lines, T.Hex("gain", "Craft, then AH") .. "  " .. T.Money(v.craft.ah) .. " each")
        table.insert(lines, "  " .. c.name .. " (" .. c.prof .. ") by " .. c.char)
      end
      table.insert(lines, " ")
      table.insert(lines, "Craft values take off the cost of the recipe's other mats.")
      W.Tip(self, it.name .. " \195\151" .. it.n, lines, "ANCHOR_RIGHT")
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, it)
    local v = it.v
    row.icon:SetTexture(P.Icon(it.id))
    row.name:SetText(it.name .. T.Hex("muted", "  \195\151" .. it.n))
    row.vendor:SetText(T.Money(v.vendor * it.n))
    row.ah:SetText(v.ah and T.Money(v.ah * it.n) or T.Hex("dim", "—"))
    local craft = v.craft and math.max(v.craft.vendor or -1e9, v.craft.ah or -1e9)
    row.craft:SetText((craft and craft > -1e9) and T.Money(math.max(0, craft) * it.n) or T.Hex("dim", "—"))
    row.tag:Set(ROUTE_TAG[v.bestRoute] or "vendor")
    row.bestVal:SetText(T.Money(v.best * it.n))
  end)
  list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  list:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -PAD, 14)

  local empty = W.Text(tab, "", 12, "muted", "regular", "CENTER")
  empty:SetPoint("TOP", head, "BOTTOM", 0, -40)
  empty:SetWidth(480); empty:SetWordWrap(true)

  function tab:Fill()
    local s = S()
    local sec = Elapsed()
    if s and s.running then
      status:SetText((s.paused and "Paused  " or "Farming  ") .. Clock(sec))
      zone:SetText(s.zone or "")
      start:SetLabel(s.paused and "Resume" or "Pause")
      stop:Show()
    else
      status:SetText("No session running")
      zone:SetText("")
      start:SetLabel("Start session")
      stop:Hide()
    end
    local t, rows = M:Now()
    local function set(c, total)
      local ph = PerHour(total, sec)
      c.value:SetText(T.Money(total))
      if ph then c.note:SetText(T.Money(ph) .. " per hour") end
    end
    set(cards[1], t.vendor); set(cards[2], t.safe); set(cards[3], t.best)
    cards[4].value:SetText(T.Money(t.money))
    list:SetItems(rows)
    empty:SetShown(#rows == 0)
    empty:SetText(s and s.running and "Loot something and it shows up here." or
      "Start a session, then go farm. Everything that lands in your bags is counted and valued. "
      .. "Craft values use recipes from all your characters: open each profession once on each character.")
  end
end

function M:BuildHistory(tab)
  local PAD = 18
  local list = W.List(tab, 44, function(row)
    row.when = W.Text(row, "", 12, "text", "bold"); row.when:SetPoint("TOPLEFT", 8, -7)
    row.info = W.Text(row, "", 11, "muted"); row.info:SetPoint("TOPLEFT", 8, -24)
    row.best = W.Text(row, "", 12, "text", "bold", "RIGHT"); row.best:SetPoint("TOPRIGHT", -8, -7)
    row.rate = W.Text(row, "", 11, "muted", "regular", "RIGHT"); row.rate:SetPoint("TOPRIGHT", -8, -24)
  end, function(row, h)
    row.when:SetText(date("%a %d %b  %H:%M", h.started or 0) .. (h.zone and h.zone ~= "" and T.Hex("muted", "   " .. h.zone) or ""))
    row.info:SetText(Clock(h.duration or 0) .. "  \194\183  " .. (h.items or 0) .. " items"
      .. ((h.money or 0) > 0 and ("  \194\183  " .. T.Money(h.money) .. T.Hex("muted", " gold looted")) or "")
      .. (h.top and ("  \194\183  mostly " .. h.top) or ""))
    row.best:SetText(T.Hex("muted", "vendor ") .. T.Money(h.vendor or 0) .. T.Hex("muted", "   best ") .. T.Money(h.best or 0))
    local ph = PerHour(h.best or 0, h.duration or 0)
    local pv = PerHour(h.vendor or 0, h.duration or 0)
    row.rate:SetText(ph and (T.Money(pv or 0) .. " / " .. T.Money(ph) .. " per hour") or "")
  end)
  list:SetPoint("TOPLEFT", PAD, -12)
  list:SetPoint("BOTTOMRIGHT", -PAD, 14)
  local empty = W.Text(tab, "Finished sessions are kept here.", 12, "muted", "regular", "CENTER")
  empty:SetPoint("TOP", 0, -60)
  function tab:Fill()
    list:SetItems(M.db.history)
    empty:SetShown(#M.db.history == 0)
  end
end

function M:BuildPage(page)
  local tabs = {}
  local bar = W.Tabs(page, { "Session", "History" }, function(i)
    for j, t in ipairs(tabs) do t:SetShown(i == j) end
    if tabs[i] and tabs[i].Fill then tabs[i]:Fill() end
  end)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT")
  for i, build in ipairs({ "BuildSession", "BuildHistory" }) do
    local t = CreateFrame("Frame", nil, page)
    t:SetPoint("TOPLEFT", bar, "BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT")
    M[build](M, t)
    tabs[i] = t
  end
  bar:Select(1)
  page.tabs, page.bar = tabs, bar
  page.OnShow = function()
    local t = tabs[bar.selected or 1]
    if t and t.Fill then t:Fill() end
  end
  R:Listen("FARM_CHANGED", function() if page:IsVisible() then page.OnShow() end end)
  R:Every(1, function() if page:IsVisible() and M:Running() and bar.selected == 1 then tabs[1]:Fill() end end)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self.last = self:Counts()
  self.lastMoney = GetMoney()
  -- a session left running before a reload carries on from now
  local s = S()
  if s and s.running and not s.paused then s.resumedAt = time() end

  if R:IsEnabled("bags") then R:Listen("BAGS_SCANNED", function(counts) M:OnBags(counts) end)
  else R:On("BAG_UPDATE_DELAYED", function() M:OnBags() end) end
  R:On("PLAYER_MONEY", function() M:OnMoney() end)
  for _, p in ipairs({ { "MERCHANT_SHOW", "MERCHANT_CLOSED", "merchant" }, { "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "bank" },
    { "MAIL_SHOW", "MAIL_CLOSED", "mail" }, { "TRADE_SHOW", "TRADE_CLOSED", "trade" },
    { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "ah" }, { "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "craft" },
    { "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "gbank" } }) do
    R:On(p[1], function() Block(p[3], true) end)
    R:On(p[2], function() Block(p[3], false) end)
  end
  R:On("PLAYER_EQUIPMENT_CHANGED", function() Block("gear", false) end)
  -- bags fill in over the first seconds after a loading screen: that's not loot
  R:On("PLAYER_ENTERING_WORLD", function() blockUntil = math.max(blockUntil, GetTime() + 3.5) end)
  R:OnUnit("player", "UNIT_SPELLCAST_SUCCEEDED", OnPlayerSpell)
  -- disenchant results come through the loot window: block as it closes too
  R:On("LOOT_CLOSED", function() if GetTime() - brokeAt < 10 then Block("loot", false) end end)
  R:Listen("RECIPES_UPDATED", function() V:Invalidate() end)

  self:BuildTracker()
  R:Listen("FARM_CHANGED", function() M:UpdateTracker() end)
  R:Every(1, function() if S() and S().running then M:UpdateTracker() end end)
  self:UpdateTracker()
  R:Listen("APPEARANCE_CHANGED", function() if M.tracker then M.tracker:SetScale(R.db.ui.scale) end end)

  R.Strip:AddSlot("farm", {
    order = 35,
    text = function()
      local st = S()
      if not st or not st.running then return T.Hex("muted", "Farm") end
      local sec = Elapsed()
      local ph = PerHour(M:Now().best, sec)
      return T.Hex(st.paused and "warn" or "gain", "Farm ") .. Clock(sec) .. (ph and ("  " .. T.Money(ph) .. T.Hex("muted", "/h")) or "")
    end,
    onClick = function()
      if S() and S().running then M:OnDockClick() else R.Hub:Open("farm") end
    end,
    tooltip = function(lines)
      local st = S()
      if not st or not st.running then table.insert(lines, "Click to start a farm session") return "Farming" end
      local t = M:Now()
      table.insert(lines, { "Vendor", T.Money(t.vendor) })
      table.insert(lines, { "Best guaranteed", T.Money(t.safe) })
      table.insert(lines, { "Best with AH", T.Money(t.best) })
      table.insert(lines, "Click to show or hide the tracker")
      return "Farming  " .. Clock(Elapsed())
    end,
  })
end
