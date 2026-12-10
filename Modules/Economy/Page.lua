-- Economy: hub page with Craft profit and Vendor prices tabs.
local _, R = ...
local T, W, P, Rec = R.T, R.W, R.Prices, R.Recipes
local Page = {}
R.EconPage = Page

local PAD = 18
local COLS = { mats = 76, vendor = 82, ah = 82, de = 82, best = 64 } -- right-side column widths

local function db() return R.modules.economy.db end

---------------------------------------------------------------------------
-- Craft profit tab
---------------------------------------------------------------------------
local function BuildCraft(tab)
  -- filters
  local chips = CreateFrame("Frame", nil, tab)
  chips:SetPoint("TOPLEFT", PAD, -12); chips:SetPoint("TOPRIGHT", -PAD, -12); chips:SetHeight(24)
  tab.chips = {}

  local profitLabel = W.Text(chips, "Profit only", 11, "muted")
  local profitToggle = W.Toggle(chips, function() return db().profitOnly end, function(v) db().profitOnly = v; tab:Fill() end)
  profitToggle:SetPoint("RIGHT", 0, 0)
  profitLabel:SetPoint("RIGHT", profitToggle, "LEFT", -8, 0)

  -- header row
  local head = CreateFrame("Frame", nil, tab)
  head:SetPoint("TOPLEFT", PAD, -48); head:SetPoint("TOPRIGHT", -PAD, -48); head:SetHeight(22)
  local hsep = W.Line(head, true, "lineSoft"); hsep:SetPoint("BOTTOMLEFT"); hsep:SetPoint("BOTTOMRIGHT")
  local x = -6
  local function hcol(label, w)
    local t = W.Caps(head, label); t:SetJustifyH("RIGHT")
    t:SetPoint("RIGHT", x - 8, 0); t:SetWidth(w)
    x = x - 8 - w
  end
  hcol("Best", COLS.best); hcol("DE gain", COLS.de); hcol("AH gain", COLS.ah); hcol("Vendor gain", COLS.vendor); hcol("Mats", COLS.mats)
  local hl = W.Caps(head, "Recipe"); hl:SetPoint("LEFT", 8, 0)

  -- list
  local list = W.List(tab, 34, function(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local rx = 0
    local function col(w)
      local t = W.Text(row, "", 12, "text", "regular", "RIGHT")
      t:SetPoint("RIGHT", rx - 8, 0); t:SetWidth(w)
      rx = rx - 8 - w
      return t
    end
    row.bestHolder = CreateFrame("Frame", nil, row)
    row.bestHolder:SetSize(COLS.best, 20); row.bestHolder:SetPoint("RIGHT", -8, 0)
    row.best = W.Tag(row.bestHolder, "ah"); row.best:SetPoint("RIGHT")
    rx = -8 - COLS.best
    row.de = col(COLS.de)
    row.ah = col(COLS.ah)
    row.vendor = col(COLS.vendor)
    row.mats = col(COLS.mats); T.SetColor(row.mats, "soft")
    row.name = W.Text(row, "", 12, "text")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.mats, "LEFT", -8, 0)
    row:SetScript("OnEnter", function(self)
      local it = self.item
      if not it then return end
      local lines = {}
      for _, m in ipairs(it.e.mats) do
        local tag = ({ vendor = "vendor", vendorE = "vendor ~est", ah = "AH", avg = "AH avg", craft = "craft it", none = "no price" })[m.src]
        table.insert(lines, { m.qty .. "\195\151 " .. P.Name(m.id) .. T.Hex("muted", "  " .. tag), T.Money(m.each * m.qty) })
      end
      table.insert(lines, { "Mats cost", T.Money(it.e.matsCost) })
      if it.e.vendorOut then table.insert(lines, { "Vendor pays", T.Money(it.e.vendorOut) }) end
      if it.e.ahOut then table.insert(lines, { "AH after cut", T.Money(it.e.ahOut) }) end
      if it.e.deOut then
        table.insert(lines, { "Disenchant, mats after cut" .. (it.e.deUnverified and T.Hex("warn", " (unverified)") or ""), "~" .. T.Money(it.e.deOut) })
      end
      W.Tip(self, it.name, lines, "ANCHOR_RIGHT")
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, it)
    row.icon:SetTexture(P.Icon(it.rec.o))
    row.name:SetText(it.name)
    row.mats:SetText(T.Money(it.e.matsCost))
    row.vendor:SetText(T.Signed(it.e.vendorGain, it.e.approx))
    row.ah:SetText(T.Signed(it.e.ahGain, it.e.approx))
    row.de:SetText(it.e.deGain and T.Signed(it.e.deGain, true) or T.Hex("dim", "\226\128\148"))
    local g = it.e.bestGain
    if not g or g <= 0 then row.best:Set("skip")
    else row.best:Set(it.e.best) end
  end)
  list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  list:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -PAD, 52)
  tab.list = list

  -- footer
  local foot = W.Text(tab, "", 11, "muted")
  foot:SetPoint("BOTTOMLEFT", PAD, 12); foot:SetPoint("BOTTOMRIGHT", -PAD, 12)
  foot:SetWordWrap(true)
  tab.foot = foot

  local empty = W.Text(tab, "Open each of your professions once and its recipes will show up here.", 12, "muted", "regular", "CENTER")
  empty:SetPoint("CENTER", 0, 0)
  tab.empty = empty

  -- whose professions: any of your characters (yours first), click for the next one
  local who = W.Button(chips, "", "secondary", nil, 160)
  who:SetHeight(22); who:SetPoint("LEFT", 0, 0)
  who:SetScript("OnEnter", function(s) W.Tip(s, "Whose recipes", { "Every character's professions, whoever you're logged in as.", "Click for the next character." }) end)
  who:SetScript("OnLeave", function() GameTooltip:Hide() end)
  tab.who = who

  -- characters with recipes saved, you first, then by name
  local function Crafters()
    local me, out = R.BagData.Me(), {}
    for char, profs in pairs(Rec.All()) do
      profs[""] = nil -- saved under an empty name by 0.6.1; reopening that profession saves it properly
      local any = false
      for _, list in pairs(profs) do if next(list) then any = true end end
      if any then table.insert(out, char) end
    end
    table.sort(out, function(a, b)
      if (a == me) ~= (b == me) then return a == me end
      return a < b
    end)
    return out
  end
  -- the character being looked at (you, unless you picked another)
  function tab:Char()
    local list = Crafters()
    local pick = db().craftChar
    for _, c in ipairs(list) do if c == pick then return pick, list end end
    return list[1], list
  end
  who:SetScript("OnClick", function()
    local cur, list = tab:Char()
    for i, c in ipairs(list) do
      if c == cur then db().craftChar = list[i % #list + 1] break end
    end
    db().profession = nil
    tab:Fill()
  end)
  function tab:Recipes() local c = self:Char(); return c and Rec.All()[c] or {} end

  function tab:Chips()
    for _, c in ipairs(self.chips) do c:Hide() end
    local char, crafters = self:Char()
    who:SetShown(#crafters > 1) -- one character: nothing to pick
    if char then who:SetLabel(char .. (char == R.BagData.Me() and T.Hex("muted", " (you)") or "")) end
    local profs = {}
    local store = self:Recipes()
    for prof, list in pairs(store) do
      if next(list) then table.insert(profs, prof) end
    end
    table.sort(profs)
    if not db().profession or not store[db().profession] then db().profession = profs[1] end
    local cx = #crafters > 1 and 168 or 0
    for i, prof in ipairs(profs) do
      local c = self.chips[i] or W.Chip(chips, prof)
      self.chips[i] = c
      c.label:SetText(prof)
      c:SetWidth(c.label:GetStringWidth() + 22)
      c:ClearAllPoints(); c:SetPoint("LEFT", cx, 0)
      c:SetScript("OnClick", function() db().profession = prof; tab:Fill() end)
      c:SetActive(prof == db().profession)
      c:Show()
      cx = cx + c:GetWidth() + 6
    end
  end

  function tab:Fill()
    self:Chips()
    local recipes = self:Recipes()[db().profession] or {}
    local items, pending = {}, false
    for id, rec in pairs(recipes) do
      local e = Rec.Evaluate(rec)
      if e.pending then pending = true end
      if not db().profitOnly or (e.bestGain and e.bestGain > 0) then
        table.insert(items, { id = id, rec = rec, e = e, name = rec.n or P.Name(rec.o) })
      end
    end
    table.sort(items, function(a, b)
      local ga, gb = a.e.bestGain or -1e9, b.e.bestGain or -1e9
      if ga ~= gb then return ga > gb end
      return a.name < b.name
    end)
    self.list:SetItems(items)
    local none = next(recipes) == nil
    self.empty:SetShown(none or #items == 0)
    if none then
      self.empty:SetText("Open each of your professions once and its recipes will show up here.")
    elseif #items == 0 then
      self.empty:SetText("Nothing in " .. (db().profession or "this profession") .. " makes a profit right now. Turn off Profit only to see every recipe.")
    end
    self.foot:SetText(T.Hex("vendor", "Vendor gain") .. " = buy mats, sell the crafted item to a vendor (guaranteed).   "
      .. T.Hex("gain", "AH gain") .. " = cheapest listing, after " .. math.floor(P.Cut() * 100) .. "% cut.   "
      .. T.Hex("de", "DE gain") .. " = disenchant it, sell the mats (estimate).")
    if pending and not self.retry then
      self.retry = C_Timer.NewTimer(0.5, function() self.retry = nil; if self:IsVisible() then self:Fill() end end)
    end
  end
end

---------------------------------------------------------------------------
-- Shopping tab: the most to pay for cloth and leather to craft and disenchant
---------------------------------------------------------------------------
local function BuildShopping(tab)
  local intro = W.Text(tab, "", 11, "muted")
  intro:SetPoint("TOPLEFT", PAD, -14); intro:SetPoint("RIGHT", tab, "RIGHT", -PAD, 0)
  intro:SetWordWrap(true)

  local head = CreateFrame("Frame", nil, tab)
  head:SetPoint("TOPLEFT", PAD, -58); head:SetPoint("TOPRIGHT", -PAD, -58); head:SetHeight(22)
  local hs = W.Line(head, true, "lineSoft"); hs:SetPoint("BOTTOMLEFT"); hs:SetPoint("BOTTOMRIGHT")
  local C = { room = 78, ah = 78, max = 84, via = 220 }
  local hx = -6
  local function hcol(label, w, left)
    local t = W.Caps(head, label); t:SetJustifyH(left and "LEFT" or "RIGHT"); t:SetWidth(w)
    t:SetPoint("RIGHT", hx - 8, 0); hx = hx - 8 - w
  end
  hcol("Room", C.room); hcol("AH now", C.ah); hcol("Pay up to", C.max); hcol("Craft and disenchant", C.via, true)
  W.Caps(head, "Cloth / leather"):SetPoint("LEFT", 8, 0)

  local list = W.List(tab, 30, function(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local rx = 0
    local function col(w, color, kind, justify)
      local t = W.Text(row, "", 12, color or "text", kind or "regular", justify or "RIGHT"); t:SetWidth(w)
      t:SetPoint("RIGHT", rx - 8, 0); rx = rx - 8 - w
      return t
    end
    row.room = col(C.room); row.ah = col(C.ah, "soft"); row.max = col(C.max, "text", "bold")
    row.via = col(C.via, "soft", "regular", "LEFT")
    row.name = W.Text(row, "", 12, "text")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0); row.name:SetPoint("RIGHT", row.via, "LEFT", -8, 0)
    row:SetScript("OnEnter", function(self)
      local e = self.item
      if not e then return end
      local lines = {}
      local function num(q) return q == math.floor(q) and tostring(q) or string.format("%.1f", q) end
      table.insert(lines, { "Craft " .. e.via.name, T.Hex("muted", e.via.char .. ", " .. e.via.prof) })
      for _, st in ipairs(e.steps) do
        table.insert(lines, { T.Hex("muted", "   makes " .. num(st.qty) .. "\195\151 " .. P.Name(st.id) .. " first"), T.Hex("muted", st.prof) })
      end
      table.insert(lines, { "Uses " .. num(e.qty) .. "\195\151 " .. P.Name(e.id), "" })
      local other = 0
      for _, o in ipairs(e.others) do
        other = other + o.each * o.qty
        table.insert(lines, { T.Hex("muted", "   + " .. num(o.qty) .. "\195\151 " .. P.Name(o.id)), T.Money(o.each * o.qty) })
      end
      table.insert(lines, " ")
      table.insert(lines, { T.Hex("de", "Disenchant value") .. T.Hex("muted", e.made > 1 and (" \195\151" .. num(e.made)) or ""), "~" .. T.Money(e.de * e.made) })
      table.insert(lines, { T.Hex("muted", "after " .. math.floor(P.Cut() * 100) .. "% cut and " .. (db().shopMargin or 10) .. "% margin"), "~" .. T.Money(e.deOut) })
      table.insert(lines, { T.Hex("muted", "minus other mats"), T.Hex("loss", "\226\136\146") .. T.Money(other) })
      table.insert(lines, { T.Hex("gold", "Break even per " .. P.Name(e.id)), T.Money(e.max) })
      if e.unverified then table.insert(lines, T.Hex("warn", "Disenchant results for this item are an unverified estimate.")) end
      W.Tip(self, P.Name(e.id), lines, "ANCHOR_RIGHT")
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, e)
    row.icon:SetTexture(P.Icon(e.id))
    row.name:SetText(P.Name(e.id))
    row.via:SetText(e.via.name .. T.Hex("muted", ", " .. (e.via.char:match("^(%S+)") or e.via.char)))
    row.max:SetText(T.Money(e.max))
    if e.ah then
      row.ah:SetText(T.Money(e.ah))
      row.room:SetText(T.Signed(e.room))
      T.SetColor(row.ah, e.room >= 0 and "gain" or "soft")
    else
      row.ah:SetText(T.Hex("dim", "none listed")); row.room:SetText("")
    end
  end)
  list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  list:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -PAD, 14)

  local empty = W.Text(tab, "", 12, "muted", "regular", "CENTER")
  empty:SetPoint("TOP", head, "BOTTOM", 0, -40); empty:SetWidth(480); empty:SetWordWrap(true)

  function tab:Fill()
    local items = R.Shopping.Build(true)
    intro:SetText("The most to pay per unit to craft the best disenchantable item your characters know, then disenchant it and sell the mats, and still come out ahead. "
      .. "Thread and other mats are counted at the cheapest place to buy them. Allows for the " .. math.floor(P.Cut() * 100)
      .. "% AH cut and a " .. (db().shopMargin or 10) .. "% safety margin (Options). Green = buy at today's lowest listing.")
    list:SetItems(items)
    empty:SetShown(#items == 0)
    if not P.HasAH() then
      empty:SetText("Needs Auctioneer or Goldwright for disenchant mat prices.")
    elseif db().disenchant == false then
      empty:SetText("Turn on Disenchant estimates in Options.")
    else
      empty:SetText("Nothing yet. Open Tailoring and Leatherworking on the characters that have them, so their recipes are known.")
    end
  end
end

---------------------------------------------------------------------------
-- Vendor prices tab: everything learned from merchants
---------------------------------------------------------------------------
local function BuildVendor(tab)
  local intro = W.Text(tab, "Buy prices learned from merchants you've opened. Items marked ~est use 4\195\151 their sell price until you visit a vendor that sells them.", 11, "muted")
  intro:SetPoint("TOPLEFT", PAD, -14); intro:SetPoint("TOPRIGHT", -PAD, -14)
  intro:SetWordWrap(true)

  local head = CreateFrame("Frame", nil, tab)
  head:SetPoint("TOPLEFT", PAD, -48); head:SetPoint("TOPRIGHT", -PAD, -48); head:SetHeight(22)
  local hsep = W.Line(head, true, "lineSoft"); hsep:SetPoint("BOTTOMLEFT"); hsep:SetPoint("BOTTOMRIGHT")
  local c1 = W.Caps(head, "AH lowest"); c1:SetJustifyH("RIGHT"); c1:SetWidth(90); c1:SetPoint("RIGHT", -14, 0)
  local c2 = W.Caps(head, "Vendor sell"); c2:SetJustifyH("RIGHT"); c2:SetWidth(90); c2:SetPoint("RIGHT", c1, "LEFT", -8, 0)
  local c3 = W.Caps(head, "Vendor buy"); c3:SetJustifyH("RIGHT"); c3:SetWidth(90); c3:SetPoint("RIGHT", c2, "LEFT", -8, 0)
  local c4 = W.Caps(head, "Item"); c4:SetPoint("LEFT", 8, 0)

  local list = W.List(tab, 30, function(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.ah = W.Text(row, "", 12, "text", "regular", "RIGHT"); row.ah:SetWidth(90); row.ah:SetPoint("RIGHT", -8, 0)
    row.sell = W.Text(row, "", 12, "soft", "regular", "RIGHT"); row.sell:SetWidth(90); row.sell:SetPoint("RIGHT", row.ah, "LEFT", -8, 0)
    row.buy = W.Text(row, "", 12, "text", "regular", "RIGHT"); row.buy:SetWidth(90); row.buy:SetPoint("RIGHT", row.sell, "LEFT", -8, 0)
    row.name = W.Text(row, "", 12, "text")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0); row.name:SetPoint("RIGHT", row.buy, "LEFT", -8, 0)
    row:SetScript("OnEnter", function(self)
      if self.item then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetItemByID(self.item.id); GameTooltip:Show() end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, it)
    row.icon:SetTexture(P.Icon(it.id))
    row.name:SetText(P.Name(it.id))
    row.buy:SetText(T.Money(it.buy))
    local sell = P.Sell(it.id)
    row.sell:SetText(sell and (sell > 0 and T.Money(sell) or T.Hex("dim", "can't sell")) or T.Hex("dim", "loading"))
    local ah = P.AHMin(it.id)
    row.ah:SetText(ah and T.Money(ah) or T.Hex("dim", "—"))
  end)
  list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  list:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -PAD, 14)

  function tab:Fill()
    local items, pending = {}, false
    for id, buy in pairs(db().buy) do
      if P.IsGear(id) then
        db().buy[id] = nil -- gear saved by older versions
      else
        local sell = P.Sell(id) -- also asks the game to load the item
        local loaded = sell ~= nil
        if not loaded then pending = true end
        table.insert(items, { id = id, buy = buy, sell = sell, name = P.Name(id), loaded = loaded })
      end
    end
    table.sort(items, function(a, b)
      if a.loaded ~= b.loaded then return a.loaded end
      return a.name < b.name
    end)
    list:SetItems(items)
    -- names and sell prices arrive a moment later: draw again once they do
    if pending and not self.retry then
      self.retry = C_Timer.NewTimer(0.5, function() self.retry = nil; if self:IsVisible() then self:Fill() end end)
    end
  end
end

---------------------------------------------------------------------------
-- Deals tab: everything in the price source's data that gets a buy flag
---------------------------------------------------------------------------
local function BuildDeals(tab)
  local intro = W.Text(tab, "", 11, "muted")
  intro:SetPoint("TOPLEFT", PAD, -16); intro:SetPoint("RIGHT", tab, "RIGHT", -150, 0)
  intro:SetWordWrap(true)
  local scan = W.Button(tab, "Find deals", "primary", function() tab:Scan() end, 110)
  scan:SetPoint("TOPRIGHT", -PAD, -12)

  local head = CreateFrame("Frame", nil, tab)
  head:SetPoint("TOPLEFT", PAD, -48); head:SetPoint("TOPRIGHT", -PAD, -48); head:SetHeight(22)
  local hs = W.Line(head, true, "lineSoft"); hs:SetPoint("BOTTOMLEFT"); hs:SetPoint("BOTTOMRIGHT")
  local C = { each = 80, listed = 60, buy = 80, how = 210 }
  local hx = -6
  local function hcol(label, w)
    local t = W.Caps(head, label); t:SetJustifyH("RIGHT"); t:SetWidth(w); t:SetPoint("RIGHT", hx - 8, 0); hx = hx - 8 - w
  end
  hcol("Profit each", C.each); hcol("Listed", C.listed); hcol("Buy at", C.buy)
  local hh = W.Caps(head, "How"); hh:SetWidth(C.how); hh:SetPoint("RIGHT", hx - 8, 0); hx = hx - 8 - C.how
  W.Caps(head, "Item"):SetPoint("LEFT", 8, 0)

  local list = W.List(tab, 30, function(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local rx = 0
    local function col(w, color, kind, justify)
      local t = W.Text(row, "", 12, color or "text", kind or "regular", justify or "RIGHT"); t:SetWidth(w)
      t:SetPoint("RIGHT", rx - 8, 0); rx = rx - 8 - w
      return t
    end
    row.each = col(C.each, "text", "bold"); row.listed = col(C.listed, "soft")
    row.buy = col(C.buy, "soft"); row.how = col(C.how, "soft", "regular", "LEFT")
    row.name = W.Text(row, "", 12, "text")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0); row.name:SetPoint("RIGHT", row.how, "LEFT", -8, 0)
    row:SetScript("OnEnter", function(self)
      if self.item then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetItemByID(self.item.id); GameTooltip:Show() end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, d)
    row.icon:SetTexture(P.Icon(d.id))
    row.name:SetText(P.Name(d.id))
    if d.route == "craft" and d.via then
      row.how:SetText(T.Hex("vendor", "Craft ") .. d.via.name .. T.Hex("muted", ", " .. (d.via.char:match("^(%S+)") or d.via.char)))
    else
      row.how:SetText(T.Hex("vendor", "Vendor it"))
    end
    row.buy:SetText(T.Money(d.buy))
    row.listed:SetText(d.count)
    row.each:SetText(T.Signed(d.profit))
  end)
  list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  list:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -PAD, 14)

  local empty = W.Text(tab, "", 12, "muted", "regular", "CENTER")
  empty:SetPoint("TOP", head, "BOTTOM", 0, -40); empty:SetWidth(460); empty:SetWordWrap(true)

  function tab:Scan()
    local items, err = R.Deals.ScanAll()
    list:SetItems(items or {})
    -- item names load a moment later: redraw until they're all in
    local function names(tries)
      local missing = false
      for _, d in ipairs(items or {}) do
        if not ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(d.id) then missing = true end
      end
      if self:IsVisible() then list:Refresh() end
      if missing and tries > 0 then C_Timer.After(0.5, function() names(tries - 1) end) end
    end
    names(10)
    empty:SetShown(not items or #items == 0)
    empty:SetText(err or "Nothing in the last scan makes at least " .. T.Money(db().flagMin) .. " an item. Get fresher AH data, or lower the minimum in Options.")
    self.scanned = true
  end
  function tab:Fill()
    intro:SetText("Items you can buy on the AH and vendor, or craft on one of your characters and vendor, for at least "
      .. T.Money(db().flagMin) .. " profit each. Uses " .. (P.SourceName() or "AH") .. " (" .. P.ScanAgeText() .. ").")
    if not self.scanned then
      empty:SetShown(true)
      empty:SetText("Click Find deals to check " .. (P.SourceName() or "the AH data") .. ".")
    end
  end
end

---------------------------------------------------------------------------
-- Options tab
---------------------------------------------------------------------------
local function BuildOptions(host)
  local scroll, tab = W.Scroll(host)
  scroll:SetAllPoints()
  tab:SetWidth((host:GetWidth() and host:GetWidth() > 0) and host:GetWidth() or 690)
  local y = -18
  local function opt(label, desc, get, set)
    local row = W.Frame(tab, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    local t = W.Text(row, label, 12, "text", "bold"); t:SetPoint("TOPLEFT", 12, -10)
    local d = W.Text(row, desc, 11, "muted"); d:SetPoint("TOPLEFT", 12, -28); d:SetPoint("RIGHT", -60, 0)
    local tg = W.Toggle(row, get, function(v) set(v); R:Fire("PRICES_CHANGED") end)
    tg:SetPoint("RIGHT", -12, 0)
    y = y - 60
    return tg
  end
  -- AH price source: Auctioneer or Goldwright
  do
    local row = W.Frame(tab, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, "AH price source", 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    local d = W.Text(row, "", 11, "muted"); d:SetPoint("TOPLEFT", 12, -28); d:SetPoint("RIGHT", -200, 0)
    local chips = {}
    local function paint()
      for id, c in pairs(chips) do
        c:SetActive((db().priceSource or "auctioneer") == id)
        c.label:SetAlpha(P.HasSource(id) and 1 or 0.45)
      end
      local want = db().priceSource or "auctioneer"
      local using = P.Source()
      if not using then
        d:SetText("Neither Auctioneer nor Goldwright is loaded: vendor prices only.")
      elseif using ~= want then
        d:SetText(P.SOURCES[want] .. " isn't loaded, so " .. P.SOURCES[using] .. " is used for now.")
      elseif using == "goldwright" then
        d:SetText("Daily prices for every item, no scan needed. Adds disenchant estimates to tooltips.")
      else
        d:SetText("Your own Auctioneer scans: exact listings, including how many are at the cheapest price.")
      end
    end
    local prev
    for _, id in ipairs({ "goldwright", "auctioneer" }) do
      local c = W.Chip(row, P.SOURCES[id], function()
        db().priceSource = id
        paint(); R:Fire("PRICES_CHANGED")
      end)
      c:SetWidth(96)
      if prev then c:SetPoint("RIGHT", prev, "LEFT", -4, 0) else c:SetPoint("RIGHT", -12, 0) end
      chips[id], prev = c, c
    end
    row:SetScript("OnShow", paint)
    tab.paintSource = paint
    paint()
    y = y - 60
  end

  opt("Prices on item tooltips", "Vendor sell, vendor buy and AH lowest, each and for the stack.",
    function() return db().tooltip end, function(v) db().tooltip = v end)
  opt("Craft panel", "Shows beside the professions window: profit both ways and what to pay for mats.",
    function() return db().craftPanel end, function(v) db().craftPanel = v end)
  opt("Use vendor buy prices for mats", "Mats a vendor sells are priced at the vendor's price when that's cheaper than the AH.",
    function() return db().useBuy end, function(v) db().useBuy = v end)
  opt("Buy flags on tooltips", "Flags items you can buy on the AH and vendor, or craft and vendor, for a profit.",
    function() return db().flagTooltip end, function(v) db().flagTooltip = v end)

  -- minimum profit for a buy flag
  local STEPS = { 1, 5, 10, 25, 50, 100, 200, 500, 1000, 2500, 5000, 10000 }
  local row = W.Frame(tab, 10, 52, "raised", "lineSoft")
  row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
  W.Text(row, "Buy flag minimum profit", 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
  W.Text(row, "Profit per item before an item is flagged.", 11, "muted"):SetPoint("TOPLEFT", 12, -28)
  local function idx()
    for i, v in ipairs(STEPS) do if v >= (db().flagMin or 10) then return i end end
    return #STEPS
  end
  local st = W.Stepper(row, idx, function(i) db().flagMin = STEPS[i] end, 1, 1, #STEPS, function(i) return T.Money(STEPS[i]) end)
  st:SetWidth(130); st:SetPoint("RIGHT", -12, 0)
  y = y - 60

  opt("Neutral auction house (15% cut)", "Off: 5%. On: 15%. With Goldwright, its measured cut is used instead.",
    function() return db().ahCut == 15 end, function(v) db().ahCut = v and 15 or 5 end)
  opt("Disenchant estimates", "Craft-and-disenchant profit in crafting, and (with Goldwright) possible mats and value on gear tooltips.",
    function() return db().disenchant end, function(v) db().disenchant = v end)
  do
    local row = W.Frame(tab, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, "Disenchant mats priced at", 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    local d = W.Text(row, "", 11, "muted"); d:SetPoint("TOPLEFT", 12, -28); d:SetPoint("RIGHT", -230, 0)
    local chips = {}
    local function paint()
      local cur = db().deMatPrice or "market"
      for id, c in pairs(chips) do c:SetActive(cur == id) end
      d:SetText(cur == "lowest" and "The lowest listing right now: cautious, but one cheap listing drags it down."
        or "The market value: what the mats typically sell for, ignoring one-off undercuts.")
    end
    local prev
    for _, def in ipairs({ { "lowest", "Lowest" }, { "market", "Market value" } }) do
      local c = W.Chip(row, def[2], function() db().deMatPrice = def[1]; paint(); R:Fire("PRICES_CHANGED") end)
      c:SetWidth(def[1] == "market" and 110 or 76)
      if prev then c:SetPoint("RIGHT", prev, "LEFT", -4, 0) else c:SetPoint("RIGHT", -12, 0) end
      chips[def[1]], prev = c, c
    end
    row:SetScript("OnShow", paint)
    paint()
    y = y - 60
  end
  do
    local STEPS = { 0, 5, 10, 15, 20, 25, 30 }
    local row = W.Frame(tab, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, "Shopping list safety margin", 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    W.Text(row, "Knocked off the disenchant value before working out what to pay. Disenchants are luck, so leave room.", 11, "muted"):SetPoint("TOPLEFT", 12, -28)
    local function idx()
      for i, v in ipairs(STEPS) do if v >= (db().shopMargin or 10) then return i end end
      return #STEPS
    end
    local st = W.Stepper(row, idx, function(i) db().shopMargin = STEPS[i]; R:Fire("PRICES_CHANGED") end, 1, 1, #STEPS, function(i) return STEPS[i] .. "%" end)
    st:SetWidth(110); st:SetPoint("RIGHT", -12, 0)
    y = y - 60
  end
  scroll:SetContentHeight(-y + 10)
  function host:Fill() if tab.paintSource then tab.paintSource() end end
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
function Page:Build(page)
  local tabs = {}
  local bar = W.Tabs(page, { "Craft profit", "Deals", "Shopping", "Sniper", "Vendor prices", "Options" }, function(i)
    for j, t in ipairs(tabs) do t:SetShown(i == j) end
    if tabs[i] and tabs[i].Fill then tabs[i]:Fill() end
  end)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT")
  for i, build in ipairs({ BuildCraft, BuildDeals, BuildShopping, function(t) R.SniperUI.BuildTab(t) end, BuildVendor, BuildOptions }) do
    local t = CreateFrame("Frame", nil, page)
    t:SetPoint("TOPLEFT", bar, "BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT")
    build(t)
    tabs[i] = t
  end
  page.tabs, page.bar = tabs, bar
  bar:Select(1)

  page.OnShow = function()
    R.Hub:SetFooter("Prices: " .. (P.HasAuc() and (P.SourceName() .. "\n" .. P.ScanAgeText()) or "vendor only\nno AH addon loaded"))
    local t = tabs[bar.selected or 1]
    if t and t.Fill then t:Fill() end
  end
  R:Listen("RECIPES_UPDATED", function() if page:IsVisible() then page.OnShow() end end)
  R:Listen("PRICES_CHANGED", function() if page:IsVisible() then page.OnShow() end end)
end
