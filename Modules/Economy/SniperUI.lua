-- Economy: sniper panel beside the auction house, and the Sniper tab.
local _, R = ...
local T, W, P = R.T, R.W, R.Prices
local S = R.Sniper
local E = {} -- this file's bits
R.SniperUI = E

local function db() return R.modules.economy.db end

local TAG = { list = { "gold", "Snipe list" }, vendor = { "vendor", "Vendor" }, de = { "de", "Disenchant" }, rule = { "gain", "Rule" } }

---------------------------------------------------------------------------
-- Panel beside the auction house
---------------------------------------------------------------------------
local ROW_H, WIDTH, TOP, END, PAD = 60, 592, 76, 28, 24

-- One row: either a find (icon, name, details, profit, Buy) or a section header.
local function MakeRow(f, i)
  local r = W.Frame(f.list, WIDTH - PAD * 2 - 9, ROW_H - 5, "raised", "lineSoft")
  r:EnableMouse(true)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(34, 34); r.icon:SetPoint("LEFT", 11, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.buy = W.Button(r, "Buy", "primary", function() if r.find then E.OnBuy(r.find) end end, 84)
  r.buy:SetHeight(28); r.buy:SetPoint("RIGHT", -8, 0)
  -- fixed-width profit column, so the details on the left never run under it
  r.profit = W.Text(r, "", 13, "gain", "bold", "RIGHT"); r.profit:SetWidth(100)
  r.profit:SetPoint("RIGHT", r.buy, "LEFT", -8, 7)
  r.profitNote = W.Text(r, "", 10, "muted", "regular", "RIGHT"); r.profitNote:SetWidth(100)
  r.profitNote:SetPoint("TOPRIGHT", r.profit, "BOTTOMRIGHT", 0, -2)
  r.name = W.Text(r, "", 12, "text", "bold"); r.name:SetPoint("TOPLEFT", 54, -5)
  r.name:SetPoint("RIGHT", r.profit, "LEFT", -8, 0); r.name:SetWordWrap(false)
  r.info = W.Text(r, "", 11, "muted"); r.info:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
  r.info:SetPoint("RIGHT", r.profit, "LEFT", -8, 0); r.info:SetWordWrap(true)
  r.info:SetJustifyV("TOP")
  if r.info.SetMaxLines then r.info:SetMaxLines(2) end
  r.head = W.Text(r, "", 17, "goldSoft", "title"); r.head:SetPoint("BOTTOMLEFT", 2, 6)
  r.headN = W.Text(r, "", 12, "dim"); r.headN:SetPoint("BOTTOMLEFT", r.head, "BOTTOMRIGHT", 8, 1)
  r:SetScript("OnEnter", function(self)
    if not self.find then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.find.itemID)
    local o = self.find.outlook
    if o and o.mats then
      GameTooltip:AddLine(" ")
      GameTooltip:AddDoubleLine(T.Hex("de", "Disenchant now") .. (o.unverified and T.Hex("warn", " (unverified)") or ""),
        "~" .. T.Money(math.floor(o.worth)) .. T.Hex("muted", " after cut"))
      for _, m in ipairs(o.mats) do
        local qty = m.min == m.max and tostring(m.min) or (m.min .. "\226\128\147" .. m.max)
        local right = m.price and T.Money(math.floor(m.price + 0.5)) or T.Hex("dim", "no price")
        if m.price and m.base and math.abs(m.price - m.base) >= 1 then
          local down = m.price < m.base
          right = right .. T.Hex(down and "loss" or "gain", down and " down" or " up")
            .. T.Hex("dim", (m.avg7 and "  7-day " or "  was ")) .. T.Money(math.floor(m.base + 0.5))
        end
        GameTooltip:AddDoubleLine(P.Name(m.id) .. T.Hex("muted", "  " .. qty .. " \195\151 " .. m.chance .. "%"), right, 0.85, 0.85, 0.85, 1, 1, 1)
      end
      if o.drop then
        local pct = math.floor(math.abs(o.drop) * 100 + 0.5)
        local line = (o.drop > 0 and ("Mats " .. pct .. "% lower") or (o.drop < 0 and ("Mats " .. pct .. "% higher") or "Mats steady"))
          .. " than " .. (o.trendFrom == "7-day average" and "their 7-day average" or "when you added it")
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(o.falling and T.Hex("warn", line) or T.Hex("muted", line))
        if o.falling and o.worst then
          GameTooltip:AddLine(T.Hex("dim", "Biggest fall: " .. P.Name(o.worst.id) .. ", " .. math.floor(o.worst.drop * 100 + 0.5) .. "%"))
        end
      end
      if o.since and not (o.trendFrom == "7-day average") then GameTooltip:AddLine(T.Hex("dim", "\"was\" = when you set Disenchant, " .. (R.GoldLedger and R.GoldLedger.Ago(o.since) or ""))) end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Right-click to dismiss", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetScript("OnMouseUp", function(self, button) if button == "RightButton" and self.find then S.Cancel(self.find) end end)
  r:Hide()
  f.rows[i] = r
  return r
end

-- How many rows fit the panel's height
local function Fits(f)
  local h = f.list:GetHeight()
  if not h or h <= 0 then h = 600 - TOP - END end
  return math.max(3, math.floor(h / ROW_H))
end

function E.BuildPanel()
  if E.panel or not AuctionHouseFrame then return end
  local f = CreateFrame("Frame", nil, AuctionHouseFrame)
  f:SetSize(WIDTH, 600); f:EnableMouse(true)
  -- as tall as the auction house, so it never runs off the screen
  f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 15, 0)
  f:SetPoint("BOTTOMLEFT", AuctionHouseFrame, "BOTTOMRIGHT", 15, 0)
  f:SetFrameStrata("HIGH")
  W.Window(f, { title = "Sniper", crest = false })

  local eye = W.Emblem(f, { id = "finder" }, 30); eye:SetPoint("LEFT", f, "TOPLEFT", PAD + 6, -48)
  f.state = W.Text(f, "", 14, "muted"); f.state:SetPoint("LEFT", eye, "RIGHT", 10, 0); f.state:SetPoint("RIGHT", f, "TOPRIGHT", -170, -48)
  f.toggle = W.Button(f, "Start watching", "primary", function() S.SetWatching(not S.watching) end, 130)
  f.toggle:SetHeight(28); f.toggle:SetPoint("RIGHT", f, "TOPRIGHT", -PAD - 6, -48)

  -- the list: scrolls with the mouse wheel or its bar
  f.list = CreateFrame("Frame", nil, f)
  f.list:SetPoint("TOPLEFT", PAD, -TOP); f.list:SetPoint("BOTTOMRIGHT", -PAD, END)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", function(_, d)
    f.offset = math.max(0, (f.offset or 0) - d * 2)
    E.Refresh()
  end)
  f.list:SetScript("OnSizeChanged", function() E.Refresh() end)
  f.bar = W.ScrollBar(f.list, 8, function(at)
    local off = math.floor(at * (f.maxOff or 0) + 0.5)
    if off ~= f.offset then f.offset = off; E.Refresh() end
  end)
  f.bar:Inset(0, 26)
  f.rows, f.offset = {}, 0
  f.empty = W.Text(f, "", 12, "muted", "regular", "CENTER"); f.empty:SetPoint("TOP", 0, -130); f.empty:SetWidth(WIDTH - 100); f.empty:SetWordWrap(true)
  E.panel = f
  f:SetShown(db().snipePanel ~= false)
end

function E.OnBuy(find)
  if find.state == "ready" then S.Buy(find)
  elseif find.state == "quoted" then S.Confirm(find) end
end

-- Fill one find row
function E.FillRow(r, find)
  r.find = find
  r.icon:SetTexture(P.Icon(find.itemID))
  r.name:SetText(P.Name(find.itemID))
  local tag = TAG[find.reason] or TAG.list
  local n = find.qty or 1
  local each = find.cost and n > 0 and (find.cost / n) or find.price
  local priceText = n > 1 and (n .. " \195\151 " .. T.Money(math.floor(each + 0.5)) .. " = " .. T.Money(find.cost or each * n))
    or T.Money(find.buyout or find.price)
  if find.state == "quoted" and find.quote then priceText = T.Hex("text", "Total ") .. T.Money(find.quote) end
  local o = find.reason == "list" and S.Outlook(find.itemID) or nil
  find.outlook = o
  local count = (find.avail and find.avail > 1) and find.avail or n -- how many at this price
  local eachNow = math.floor(each + 0.5)
  local tagText = T.Hex(tag[1], tag[2])
  -- two short lines: what/price/how many, then how far under your max (and the total).
  -- Disenchant value and each mat's price are in the hover tooltip.
  local sep = T.Hex("muted", "  \194\183  ")
  local first = { tagText .. "  " .. priceText }
  if find.avail and find.avail > 1 then table.insert(first, T.Hex("muted", find.avail .. " at this price")) end
  local extras = {}
  if find.reason == "list" then
    local why = S.Why(find.itemID)
    if why ~= "want" then first[1] = tagText .. T.Hex("muted", ": ") .. T.Hex(tag[1], S.WHY_LABEL[why]) .. "  " .. priceText end
    local under = (find.worth or 0) - eachNow
    table.insert(extras, under > 0 and (T.Money(under) .. T.Hex("muted", " under your max")) or T.Hex("muted", "at your max"))
    local pct = S.DEPct(find.itemID)
    if pct then table.insert(extras, T.Hex("muted", "max is " .. pct .. "% of DE")) end
  end
  if find.reason == "rule" and find.rule then
    local r = find.rule
    local lvl = S.ItemFacts(find.itemID)
    table.insert(extras, T.Hex("muted", "level " .. (lvl and lvl.req or "?")))
    if r.pct and r.pct > 0 and find.worth then
      table.insert(extras, T.Hex("muted", "market ~") .. T.Money(math.floor(find.worth)))
    end
  end
  if find.reason == "vendor" and find.worth then table.insert(extras, T.Hex("muted", "vendor pays ") .. T.Money(find.worth)) end
  if find.reason == "de" and find.worth then table.insert(extras, T.Hex("muted", "disenchant ~") .. T.Money(math.floor(find.worth))) end
  if o and count > 1 then
    local all = (o.worth - eachNow) * count
    table.insert(extras, T.Hex("muted", "all " .. count .. ": ") .. (all >= 0 and ("+" .. T.Money(math.floor(all), "gain")) or (T.Hex("loss", "\226\136\146") .. T.Money(-all, "loss"))))
  end
  r.info:SetText(table.concat(first, sep) .. (#extras > 0 and ("\n" .. table.concat(extras, sep)) or ""))
  -- warning tint: the disenchant mats are falling
  W.Tint(r, o and o.falling and "warn" or nil)
  if o then
    local per = o.worth - eachNow
    r.profit:SetText(per >= 0.5 and ("+" .. T.Money(math.floor(per))) or (T.Hex("loss", "\226\136\146") .. T.Money(-per, "loss")))
    local what = o.what == "DE" and "DE" or o.what
    if o.falling then r.profitNote:SetText(T.Hex("warn", "mats falling " .. math.floor(o.drop * 100 + 0.5) .. "%"))
    else r.profitNote:SetText(what .. " profit each") end
  elseif find.reason == "rule" then
    -- how far under the market value, or under the rule's max
    local under = (find.worth or 0) - eachNow
    local market = find.rule and find.rule.pct and find.rule.pct > 0
    r.profit:SetText(under > 0 and T.Money(math.floor(under)) or "")
    r.profitNote:SetText(under > 0 and (market and "under market" or "under your max") or "at your max")
  elseif find.reason == "list" then
    -- how far under your price (each)
    local under = (find.worth or 0) - eachNow
    r.profit:SetText(under > 0 and T.Money(under) or "")
    r.profitNote:SetText(under > 0 and (n > 1 and "under, each" or "under your max") or "at your max")
  else
    local total = (find.profit or 0) * n
    r.profit:SetText(total > 0 and ("+" .. T.Money(math.floor(total))) or "")
    r.profitNote:SetText(total > 0 and "profit" or "")
  end
  local st = find.state
  if st == "ready" then r.buy:SetLabel("Buy"); r.buy:Enable()
  elseif st == "quoted" then r.buy:SetLabel("Confirm"); r.buy:Enable()
  elseif st == "looking" or st == "new" then r.buy:SetLabel("Checking"); r.buy:Disable()
  elseif st == "quoting" or st == "buying" then r.buy:SetLabel("Buying"); r.buy:Disable()
  elseif st == "bought" then r.buy:SetLabel("Bought"); r.buy:Disable() end
end

function E.Refresh()
  local f = E.panel
  if not f then return end
  f.toggle:SetLabel(S.watching and "Stop" or "Start watching")
  if not S.open then
    f.state:SetText("")
  elseif S.watching then
    local paused = S.pausedUntil and GetTime() < S.pausedUntil
    f.state:SetText(paused and T.Hex("warn", "Paused while you search") or
      (T.Hex("gain", "Watching") .. T.Hex("muted", ", every " .. S.Interval() .. "s" ..
        (S.passes > 0 and ("  \194\183  " .. S.items .. " items") or ""))))
  else
    f.state:SetText(T.Hex("dim", "Stopped"))
  end
  -- your snipe list and rules first, in their own section, then the profit finds
  local mine, other = {}, {}
  for _, find in ipairs(S.List()) do
    if find.reason == "list" or find.reason == "rule" then mine[#mine + 1] = find else other[#other + 1] = find end
  end
  local entries = {}
  if #mine > 0 then
    entries[#entries + 1] = { head = "Your snipe list and rules", n = #mine }
    for _, x in ipairs(mine) do entries[#entries + 1] = x end
  end
  if #other > 0 then
    entries[#entries + 1] = { head = "Vendor and disenchant profit", n = #other }
    for _, x in ipairs(other) do entries[#entries + 1] = x end
  end
  local n = Fits(f)
  local maxOff = math.max(0, #entries - n)
  f.maxOff = maxOff
  if (f.offset or 0) > maxOff then f.offset = maxOff end
  for i = 1, math.max(n, #f.rows) do
    local r = f.rows[i] or (i <= n and MakeRow(f, i))
    if r then
      local e = i <= n and entries[i + f.offset] or nil
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H); r:SetPoint("TOPRIGHT", -9, -(i - 1) * ROW_H)
      if e and e.head then
        r.find = nil
        W.Alpha(r, 0)
        r.head:SetText(e.head); r.head:Show(); r.headN:SetText(e.n); r.headN:Show()
        r.icon:Hide(); r.buy:Hide(); r.profit:Hide(); r.profitNote:Hide(); r.name:Hide(); r.info:Hide()
        r:Show()
      elseif e then
        W.Alpha(r, 1)
        r.head:Hide(); r.headN:Hide()
        r.icon:Show(); r.buy:Show(); r.profit:Show(); r.profitNote:Show(); r.name:Show(); r.info:Show()
        E.FillRow(r, e)
        r:Show()
      else
        r.find = nil
        r:Hide()
      end
    end
  end
  -- scrollbar
  local h = f.list:GetHeight() or (n * ROW_H)
  f.bar:Update(h, h * #entries / n, f.bar.grab and f.bar.at or maxOff > 0 and f.offset / maxOff or 0)
  local list = entries
  if #list == 0 then
    f.empty:SetText(S.watching and "Nothing yet. Finds show up here with a Buy button." or
      "Start watching to check the auction house every few seconds for your snipe list, your rules, vendor profit and disenchant profit.")
    f.empty:Show()
  else
    f.empty:Hide()
  end
end

---------------------------------------------------------------------------
-- Sniper tab (Economy page)
---------------------------------------------------------------------------
local STEPS_MONEY = { 0, 1, 5, 10, 25, 50, 100, 500, 1000, 5000, 10000, 50000 }
local STEPS_SEC = { 3, 5, 10, 15, 30, 60 }

function E.BuildTab(host)
  local scroll, tab = W.Page(host)
  local PAD = 18
  local L = W.Cards(tab, { pad = PAD, y = -16 })

  local intro = W.Text(tab, "While the auction house is open and watching is on, ROZZAui checks every item's lowest buyout every few seconds. "
    .. "Finds pop up beside the auction house with a Buy button. Buyouts only, never bids, and nothing is bought without your click.", 11, "muted")
  intro:SetPoint("TOPLEFT", PAD, L.y); intro:SetPoint("RIGHT", tab, "RIGHT", -PAD, 0); intro:SetWordWrap(true)
  L.y = L.y - 46

  local function row(label, desc) return L.card(label, desc, 180) end
  local function stepper(r, key, steps, default, fmt, x)
    L.stepper(r, steps, function() return db()[key] or default end, function(v) db()[key] = v; R:Fire("SNIPER_CHANGED") end, fmt, 110, x)
  end
  local money = function(v) return v == 0 and "any" or T.Money(v) end

  local r1 = row("Check every", "How often the whole auction house is checked while you watch.")
  stepper(r1, "snipeInterval", STEPS_SEC, 5, function(v) return v .. " sec" end)
  local r2 = row("Vendor profit", "Flag anything a vendor pays at least this much more for than its buyout.")
  W.Toggle(r2, function() return db().snipeVendor end, function(v) db().snipeVendor = v end):SetPoint("RIGHT", -12, 0)
  stepper(r2, "snipeVendorMin", STEPS_MONEY, 10, money, -66)
  local r3 = row("Disenchant profit", "Flag gear whose disenchant value, after the AH cut, beats its buyout by this much.")
  W.Toggle(r3, function() return db().snipeDE end, function(v) db().snipeDE = v end):SetPoint("RIGHT", -12, 0)
  stepper(r3, "snipeDEMin", STEPS_MONEY, 100, money, -66)
  local PCTS = { 0, 5, 10, 20, 25, 50, 100 }
  local rp = row("Minimum return", "Vendor and disenchant finds: profit must be at least this % of the price. 20%: pay 10s, make 2s or more.")
  stepper(rp, "snipeMinPct", PCTS, 20, function(v) return v == 0 and "off" or (v .. "%") end)
  local CAPS = { 0, 1000, 5000, 10000, 50000, 100000, 250000, 500000, 1000000, 5000000 }
  local rc = row("Most to spend on one buy", "Finds that would cost more are skipped (or cut down to fit). Never more than the gold you carry.")
  stepper(rc, "snipeMaxSpend", CAPS, 0, function(v) return v == 0 and "your gold" or T.Money(v) end)
  local r4 = row("Chime", "A chime when something new turns up.")
  W.Toggle(r4, function() return db().snipeSound ~= false end, function(v) db().snipeSound = v end):SetPoint("RIGHT", -12, 0)
  local rbg = row("Sound in the background while watching", "So you hear the chime from another window. Put back when you stop.")
  W.Toggle(rbg, function() return db().snipeBG ~= false end, function(v) db().snipeBG = v end):SetPoint("RIGHT", -12, 0)
  local rq = row("Only the chime while watching", "Music, ambience, effects and voices off while you watch; all put back when you stop.")
  W.Toggle(rq, function() return db().snipeQuiet ~= false end, function(v) db().snipeQuiet = v end):SetPoint("RIGHT", -12, 0)
  local r5 = row("Show the sniper beside the auction house", "")
  W.Toggle(r5, function() return db().snipePanel ~= false end, function(v)
    db().snipePanel = v; if E.panel then E.panel:SetShown(v) end
  end):SetPoint("RIGHT", -12, 0)

  -- rules: whole groups of items at once
  L.caps("Rules")
  local rhint = W.Text(tab, "Flag every item that fits: quality or better, required level in the range, under your max price and/or a share of its market value.", 11, "muted")
  rhint:SetPoint("TOPLEFT", PAD, L.y); rhint:SetPoint("RIGHT", tab, "RIGHT", -PAD, 0); rhint:SetWordWrap(true)
  L.y = L.y - 32
  local radd = L.card()
  local function box(parent, w, hint, numeric)
    local b = W.Edit(parent, w, hint)
    if numeric then b:SetNumeric(true); b:SetMaxLetters(2) end
    return b
  end
  local new = { q = 2, kind = "gear", pct = 0 }
  local PCT_STEPS = { 0, 50, 60, 70, 80, 90, 100 }
  local qb = W.Button(radd, "", "secondary", nil, 96); qb:SetHeight(26); qb:SetPoint("LEFT", 10, 0)
  local kb = W.Button(radd, "", "secondary", nil, 76); kb:SetHeight(26); kb:SetPoint("LEFT", qb, "RIGHT", 6, 0)
  local lo = box(radd, 44, "Lvl", true); lo:SetPoint("LEFT", kb, "RIGHT", 6, 0)
  local dash = W.Text(radd, "\226\128\147", 12, "muted"); dash:SetPoint("LEFT", lo, "RIGHT", 4, 0)
  local hi = box(radd, 44, "Lvl", true); hi:SetPoint("LEFT", dash, "RIGHT", 4, 0)
  local rmax = box(radd, 110, "Max each"); rmax:SetPoint("LEFT", hi, "RIGHT", 6, 0)
  local pb = W.Button(radd, "", "secondary", nil, 110); pb:SetHeight(26); pb:SetPoint("LEFT", rmax, "RIGHT", 6, 0)
  local function paintRule()
    qb:SetLabel(S.QualityText(new.q, S.QUALITY_NAME[new.q] .. "+"))
    for _, k in ipairs(S.KINDS) do if k.id == new.kind then kb:SetLabel(k.label) end end
    pb:SetLabel(new.pct == 0 and T.Hex("muted", "Any vs market") or ("\226\137\164 " .. new.pct .. "% market"))
  end
  qb:SetScript("OnClick", function()
    for i, q in ipairs(S.QUALITIES) do if q == new.q then new.q = S.QUALITIES[i % #S.QUALITIES + 1] break end end
    paintRule()
  end)
  kb:SetScript("OnClick", function()
    for i, k in ipairs(S.KINDS) do if k.id == new.kind then new.kind = S.KINDS[i % #S.KINDS + 1].id break end end
    paintRule()
  end)
  pb:SetScript("OnClick", function()
    for i, v in ipairs(PCT_STEPS) do if v == new.pct then new.pct = PCT_STEPS[i % #PCT_STEPS + 1] break end end
    paintRule()
  end)
  pb:SetScript("OnEnter", function(s) W.Tip(s, "Share of market value", {
    "Only flag items at or under this % of their market value (Auctioneer or Goldwright).",
    "Items with no market value are skipped unless you also set a max price." }) end)
  pb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  paintRule()
  local rlist
  local addRule = W.Button(radd, "Add", "primary", function()
    local a, b = tonumber(lo:GetText()) or 1, tonumber(hi:GetText()) or tonumber(lo:GetText())
    local max = rmax:GetText() ~= "" and S.ParseMoney(rmax:GetText()) or 0
    if not b then R:Print("sniper: give the rule a level range, like 20 to 30.") return end
    if a > b then a, b = b, a end
    if rmax:GetText() ~= "" and not max then R:Print("sniper: the max price should look like 1g 50s.") return end
    if (max or 0) == 0 and new.pct == 0 then R:Print("sniper: a rule needs a max price, a % of market value, or both.") return end
    S.AddRule({ q = new.q, kind = new.kind, lo = a, hi = b, max = max or 0, pct = new.pct })
    lo:SetText(""); hi:SetText(""); rmax:SetText("")
    rlist:SetItems(E.RuleItems())
  end, 60)
  addRule:SetHeight(26); addRule:SetPoint("RIGHT", -10, 0)

  rlist = W.List(tab, 34, function(r)
    r.label = W.Text(r, "", 12, "text"); r.label:SetPoint("LEFT", 12, 0); r.label:SetPoint("RIGHT", -90, 0)
    r.on = W.Toggle(r, function() return type(r.item) == "table" and r.item.rule.on ~= false end, function(v)
      if type(r.item) == "table" then r.item.rule.on = v; R:Fire("SNIPER_CHANGED") end
    end)
    r.on:SetPoint("RIGHT", -40, 0)
    r.x = W.IconButton(r, "close", 18, function() if r.item then S.RemoveRule(r.item.i); rlist:SetItems(E.RuleItems()) end end, "Remove")
    r.x:SetPoint("RIGHT", -8, 0)
  end, function(r, it)
    r.label:SetText(S.RuleLabel(it.rule))
    r.on:Refresh()
  end)
  rlist:SetPoint("TOPLEFT", PAD, L.y)
  rlist:SetPoint("RIGHT", tab, "RIGHT", -PAD, 0)
  rlist:SetHeight(34 * 4)
  tab.rlist = rlist
  L.y = L.y - 34 * 4 - 10

  -- snipe list
  L.caps("Snipe list")
  local add = L.card()
  local function field(w, hint) return W.Edit(add, w, hint) end
  local item = field(200, "Shift-click or drag an item here")
  item:SetPoint("LEFT", 10, 0)
  local price = field(130, "Max: 1g 50s or 80%")
  price:SetScript("OnEnter", function(s) W.Tip(s, "The most you'd pay for one", {
    "A price, like 1g 50s.",
    "Or a share, like 80%: that much of what it disenchants for, after the auction house cut. It moves with the mat prices." }) end)
  price:SetScript("OnLeave", function() GameTooltip:Hide() end)
  price:SetPoint("LEFT", item, "RIGHT", 6, 0)
  local qty = field(56, "Qty")
  qty:SetPoint("LEFT", price, "RIGHT", 6, 0)
  -- why it's on the list: click to cycle (remembers your last pick)
  local function nextWhy(cur)
    for i, w in ipairs(S.WHY) do if w.id == cur then return S.WHY[i % #S.WHY + 1].id end end
    return S.WHY[1].id
  end
  E.addWhy = E.addWhy or db().snipeLastWhy or "want"
  local why = W.Button(add, "", "secondary", nil, 130)
  why:SetHeight(26); why:SetPoint("LEFT", qty, "RIGHT", 6, 0)
  local function paintWhy() why:SetLabel(T.Hex("muted", "Why: ") .. S.WHY_LABEL[E.addWhy]) end
  why:SetScript("OnClick", function() E.addWhy = nextWhy(E.addWhy); db().snipeLastWhy = E.addWhy; paintWhy() end)
  why:SetScript("OnEnter", function(s) W.Tip(s, "Why it's on your list", {
    "Disenchant: finds show the disenchant profit; hover a find for each mat's price now and when you added it.",
    "Vendor: what a vendor pays.  Resell on AH: the market value.",
    "Click to change.  Click the reason in the list below to change it there." }) end)
  why:SetScript("OnLeave", function() GameTooltip:Hide() end)
  paintWhy()
  E.nextWhy = nextWhy
  E.itemBox = item
  local function fromCursor()
    local kind, id, link = GetCursorInfo()
    if kind == "item" and id then
      item.link = link or ("item:" .. id)
      item:SetText(link or tostring(id))
      ClearCursor()
      item:SetFocus()
      return true
    end
  end
  item:SetScript("OnReceiveDrag", fromCursor)
  item:HookScript("OnMouseDown", fromCursor)
  item:SetScript("OnEnterPressed", function(s) price:SetFocus() end)
  item:HookScript("OnTextChanged", function(s, user) if user then s.link = nil end end)
  local addBtn = W.Button(add, "Add", "primary", function()
    local id = tonumber((item.link or item:GetText()):match("item:(%d+)") or item:GetText():match("^%s*(%d+)%s*$"))
    local pct = tonumber(price:GetText():match("^%s*(%d+)%s*%%%s*$"))
    local max = pct and 0 or S.ParseMoney(price:GetText())
    if not id or not max then R:Print("sniper: pick an item (Shift-click it) and a price, like 1g 50s, or 80% of what it disenchants for.") return end
    if pct and (pct < 1 or pct > 100) then R:Print("sniper: the share should be from 1% to 100%.") return end
    S.AddToList(id, max, tonumber(qty:GetText()), E.addWhy, pct)
    if pct and S.ListMax(id) == 0 then
      R:Print("sniper: no disenchant value for " .. P.Name(id) .. " right now, so it won't be found until there is one.")
    end
    item:SetText(""); item.link = nil; price:SetText(""); qty:SetText("")
    tab.list:SetItems(E.ListItems())
  end, 70)
  addBtn:SetHeight(26); addBtn:SetPoint("RIGHT", -10, 0)

  local list
  list = W.List(tab, 34, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 8, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = W.Text(r, "", 12, "text"); r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.name:SetPoint("RIGHT", -340, 0)
    -- your max. For Disenchant items, click to have it follow the mats
    r.max = W.Button(r, "", "ghost", function(_, button)
      if r.item then S.SetDEPct(r.item.id, E.NextPct(r.item.id, button == "RightButton" and -1 or 1)); list:SetItems(E.ListItems()) end
    end, 116)
    r.max:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.max:SetHeight(24); r.max:SetPoint("RIGHT", -106, 0)
    r.max.label:ClearAllPoints(); r.max.label:SetPoint("RIGHT", -4, 0)
    r.max:HookScript("OnEnter", function(s) W.Tip(s, "The most you'd pay for one", {
      "A price, or a share of what it disenchants for (after the auction house cut), which moves with the mat prices.",
      "Click for the next, right-click for the one before." }) end)
    r.max:HookScript("OnLeave", function() GameTooltip:Hide() end)
    r.qty = W.Text(r, "", 11, "muted", "regular", "RIGHT"); r.qty:SetWidth(60); r.qty:SetPoint("RIGHT", -40, 0)
    r.why = W.Button(r, "", "ghost", function()
      if r.item then S.SetWhy(r.item.id, E.nextWhy(S.Why(r.item.id))); list:SetItems(E.ListItems()) end
    end, 110)
    r.why:SetHeight(24); r.why:SetPoint("RIGHT", -228, 0)
    r.why:HookScript("OnEnter", function(s) W.Tip(s, "Why it's on your list", { "Click to change." }) end)
    r.why:HookScript("OnLeave", function() GameTooltip:Hide() end)
    r.x = W.IconButton(r, "close", 18, function() if r.item then S.RemoveFromList(r.item.id); list:SetItems(E.ListItems()) end end, "Remove")
    r.x:SetPoint("RIGHT", -8, 0)
  end, function(r, it)
    r.icon:SetTexture(P.Icon(it.id))
    r.name:SetText(P.Name(it.id))
    local none = it.max <= 0
    r.max:SetLabel(T.Hex("muted", it.pct and (it.pct .. "%: ") or "up to ") .. (none and T.Hex("warn", "no price") or T.Money(it.max)))
    r.max:EnableMouse(S.Why(it.id) == "de")
    r.qty:SetText(it.qty and ("max " .. it.qty) or "")
    local why = S.Why(it.id)
    r.why:SetLabel(why == "want" and T.Hex("dim", S.WHY_LABEL[why]) or T.Hex(why == "de" and "de" or (why == "vendor" and "vendor" or "gain"), S.WHY_LABEL[why]))
    -- what it's worth to you now, beside the name
    local o = S.Outlook(it.id)
    if o then
      local label = o.what == "DE" and "DE ~" or (o.what == "vendor" and "vendor " or "market ~")
      r.name:SetText(P.Name(it.id) .. T.Hex("muted", "  " .. label) .. T.Money(math.floor(o.worth), o.under and "warn" or nil))
    end
  end)
  list:SetPoint("TOPLEFT", PAD, L.y)
  list:SetPoint("RIGHT", tab, "RIGHT", -PAD, 0)
  list:SetHeight(34 * 8)
  tab.list = list
  scroll:SetContentHeight(-L.y + 34 * 8 + 20)

  function host:Fill() list:SetItems(E.ListItems()); rlist:SetItems(E.RuleItems()) end
end

function E.RuleItems()
  local out = {}
  for i, r in ipairs(db().snipeRules or {}) do out[#out + 1] = { i = i, rule = r } end
  return out
end

-- Your fixed price (if you gave one), then shares of the disenchant value
local SHARES = { 50, 60, 70, 75, 80, 85, 90, 95, 100 }
function E.NextPct(id, step)
  local list = {}
  if (db().snipeList[id] or 0) > 0 then list[1] = false end
  for _, v in ipairs(SHARES) do list[#list + 1] = v end
  local cur, at = S.DEPct(id) or false, nil
  for i, v in ipairs(list) do if v == cur then at = i end end
  if not at then -- one you typed, like 82: on to the nearest that way
    for i, v in ipairs(list) do if v and v > cur then at = step > 0 and i - 1 or i; break end end
    at = at or #list
  end
  return list[(at - 1 + step) % #list + 1] or nil
end

function E.ListItems()
  local out = {}
  for id in pairs(db().snipeList or {}) do
    table.insert(out, { id = id, max = S.ListMax(id), pct = S.DEPct(id), qty = db().snipeListQty and db().snipeListQty[id] })
  end
  table.sort(out, function(a, b) return P.Name(a.id) < P.Name(b.id) end)
  return out
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
function E.Init()
  S.Init()
  R:Listen("SNIPER_CHANGED", function() E.Refresh() end)
  R:On("AUCTION_HOUSE_SHOW", function() E.BuildPanel(); E.Refresh() end)
  R:Every(1, function() if E.panel and E.panel:IsVisible() then E.Refresh() end end)
  -- Shift-click an item into the snipe list box. Forever's client names the
  -- "insert a link" function differently from older ones, so hook whichever
  -- exist, plus the general modified-click handler.
  local function take(link)
    local b = E.itemBox
    if b and b:HasFocus() and type(link) == "string" and link:find("item:") then
      b.link = link
      b:SetText(link)
      return true
    end
  end
  if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", take) end
  if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then hooksecurefunc(ChatFrameUtil, "InsertLink", take) end
  if type(HandleModifiedItemClick) == "function" then
    hooksecurefunc("HandleModifiedItemClick", function(link) if IsModifiedClick("CHATLINK") then take(link) end end)
  end
end
