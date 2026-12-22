-- Economy: craft panel docked beside the professions window.
local _, R = ...
local T, W, P, Rec = R.T, R.W, R.Prices, R.Recipes
local CP = {}
R.CraftPanel = CP

local WIDTH, PAD, TOP, END = 340, 24, 80, 34 -- TOP: under the item's name; END: clear of the bottom corners
local SRC_TAG = { vendor = "vendor", vendorE = "vendorE", ah = "ah", avg = "avg", craft = "craft", none = "none" }

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
-- Result card: the profit (green) or loss (red) of one way to sell it.
local function VerdictCard(parent, title)
  local c = W.Frame(parent, 10, 64, "raised", "line")
  c.title = W.Text(c, title, 11, "soft")
  c.title:SetPoint("TOPLEFT", 11, -8)
  c.value = W.Text(c, "", 18, "text", "bold")
  c.value:SetPoint("TOPLEFT", 11, -22)
  c.note = W.Text(c, "", 10, "muted")
  c.note:SetPoint("TOPLEFT", 11, -44); c.note:SetPoint("RIGHT", -8, 0)
  c.best = W.Tag(c, "best")
  c.best:SetPoint("TOPRIGHT", -7, -7)
  return c
end

-- Skill-ups: the recipe's colour by your skill. Orange is everything below
-- yellow; green starts halfway from yellow to grey (checked in game). Returns
-- the four texts, or nil for a recipe we have no numbers for.
local UPS = { { "Orange", "ff8040" }, { "Yellow", "ffff00" }, { "Green", "40bf40" }, { "Grey", "9d9d9d" } }
local UPS_H = 40
function CP.SkillUps(recipeID)
  local v = R.SkillUps and R.SkillUps[recipeID]
  if not v then return nil end
  local yellow, grey = math.floor(v / 1000), v % 1000
  local orange = yellow > 1 and ("under " .. yellow) or "-"
  if yellow == grey then return { orange, "-", "-", tostring(grey) } end -- straight to grey (smelting)
  return { orange, tostring(yellow), tostring(math.floor((yellow + grey) / 2)), tostring(grey) }
end

-- Which of the four the recipe is for you now, by the game's own answer (it
-- counts racial bonuses too). nil: not learned, or the game doesn't say.
local function Now(info)
  local d = info and info.learned and info.relativeDifficulty
  if type(d) == "number" and not R.IsSecret(d) and UPS[d + 1] then return d + 1 end
end

-- Fill the row and light the one you're at
function CP:SetUps(ups, info)
  local now = ups and Now(info)
  if now and ups[now] == "-" then now = nil end
  self.ups.now = now
  for i, cell in ipairs(self.ups.cells) do
    cell:SetText(ups and ups[i] or "")
    T.SetColor(cell, (now and i ~= now) and "muted" or "text")
    cell.lit:SetShown(i == now); cell.bar:SetShown(i == now)
  end
end

function CP:Build(anchor)
  local f = CreateFrame("Frame", "ROZZAuiCraftPanel", anchor)
  self.frame = f
  f:SetWidth(WIDTH)
  f:SetClampedToScreen(true)
  f:SetFrameStrata("HIGH")
  W.Window(f, { title = "Craft", crest = false, alpha = R.db.ui.alpha })
  f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", R.modules.economy.db.panelOffset or 44, 0)
  f:EnableMouse(true)

  -- header
  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", PAD + 4, -34); head:SetPoint("TOPRIGHT", -PAD, -34); head:SetHeight(36)
  local spot = CreateFrame("Frame", nil, head); spot:SetSize(34, 34); spot:SetPoint("LEFT")
  W.Nine(spot, "slot", { out = 2 })
  self.icon = spot:CreateTexture(nil, "ARTWORK"); self.icon:SetAllPoints()
  self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  self.name = W.Text(head, "", 14, "goldText", "bold")
  self.name:SetPoint("TOPLEFT", 46, -1); self.name:SetPoint("RIGHT")
  self.scan = W.Text(head, "", 11, "muted")
  self.scan:SetPoint("TOPLEFT", 46, -19); self.scan:SetPoint("RIGHT")

  -- skill-up numbers
  local ups = W.Frame(f, WIDTH - PAD * 2, UPS_H - 4, "raised", "line")
  ups:SetPoint("TOPLEFT", PAD, -TOP)
  ups.cells = {}
  for i, u in ipairs(UPS) do
    local w = (WIDTH - PAD * 2) / 4
    local name = W.Text(ups, "|cff" .. u[2] .. u[1] .. "|r", 10, "soft", "regular", "CENTER")
    name:SetPoint("TOP", ups, "TOPLEFT", w * (i - 0.5), -4)
    local num = W.Text(ups, "", 12, "text", "bold", "CENTER")
    num:SetPoint("TOP", ups, "TOPLEFT", w * (i - 0.5), -18)
    ups.cells[i] = num
    local r, g, b = tonumber(u[2]:sub(1, 2), 16) / 255, tonumber(u[2]:sub(3, 4), 16) / 255, tonumber(u[2]:sub(5, 6), 16) / 255
    num.lit = ups:CreateTexture(nil, "BORDER")
    num.lit:SetColorTexture(r, g, b, 0.24)
    num.lit:SetPoint("TOPLEFT", w * (i - 1) + (i == 1 and 4 or 1), -3); num.lit:SetSize(w - ((i == 1 or i == 4) and 5 or 2), UPS_H - 10)
    num.bar = ups:CreateTexture(nil, "ARTWORK")
    num.bar:SetColorTexture(r, g, b, 1)
    num.bar:SetPoint("BOTTOMLEFT", num.lit); num.bar:SetPoint("BOTTOMRIGHT", num.lit); num.bar:SetHeight(2)
    num.lit:Hide(); num.bar:Hide()
    if i > 1 then
      local l = W.Line(ups, false, "lineSoft"); l:SetPoint("TOP", ups, "TOPLEFT", w * (i - 1), -2); l:SetPoint("BOTTOM", ups, "BOTTOMLEFT", w * (i - 1), 2)
    end
  end
  self.ups = ups

  -- verdict cards
  local cw = math.floor((WIDTH - PAD * 2 - 8) / 2)
  self.vCard = VerdictCard(f, "Sell to vendor")
  self.vCard:SetWidth(cw); self.vCard:SetPoint("TOPLEFT", PAD, -TOP)
  self.aCard = VerdictCard(f, "Sell on AH")
  self.aCard:SetWidth(cw); self.aCard:SetPoint("TOPLEFT", self.vCard, "TOPRIGHT", 8, 0)

  -- disenchant: full width under the two cards, only for items that can be disenchanted
  self.dCard = VerdictCard(f, "Craft and disenchant")
  self.dCard:SetPoint("TOPLEFT", PAD, -TOP - 72); self.dCard:SetPoint("TOPRIGHT", -PAD, -TOP - 72)
  self.dCard:Hide()

  self.buyHead = W.Text(f, "Buy mats at or below", 17, "goldSoft", "title")
  self.buyHead:SetPoint("TOPLEFT", PAD, -TOP - 76)

  self.rows = {}
  self.lines = {}

  -- "already own the mats" toggle
  local own = CreateFrame("Button", nil, f, "BackdropTemplate")
  W.Skin(own, "raised", "line")
  own:SetHeight(28)
  own.label = W.Text(own, "If you already own the mats", 11, "soft")
  own.label:SetPoint("LEFT", 10, 0)
  own.chev = W.Icon(own, "chevron", 10, "muted")
  own.chev:SetPoint("RIGHT", -10, 0)
  own.detail = W.Text(f, "", 11, "muted")
  own.detail:SetWordWrap(true)
  own:SetScript("OnClick", function()
    R.modules.economy.db.showOwn = not R.modules.economy.db.showOwn
    CP:Refresh()
  end)
  self.own = own

  f:SetScript("OnEnter", nil)
  f:Hide()
end

local function Row(i)
  local f = CP.frame
  local r = CP.rows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, f)
  r:SetHeight(28)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 0, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.name = W.Text(r, "", 12, "text")
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
  r.price = W.Text(r, "", 12, "text", "regular", "RIGHT")
  r.price:SetPoint("RIGHT", 0, 0)
  r.tag = W.Tag(r, "ah")
  r.tag:SetPoint("RIGHT", r.price, "LEFT", -8, 0)
  r.name:SetPoint("RIGHT", r.tag, "LEFT", -6, 0)
  r.sep = W.Line(r, true, "lineSoft")
  r.sep:SetPoint("BOTTOMLEFT"); r.sep:SetPoint("BOTTOMRIGHT")
  r:EnableMouse(true)
  r:SetScript("OnEnter", function(self)
    if self.itemID then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.itemID)
      local mk = self.make
      if mk then
        -- cheaper to make than to buy: what goes into it
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine(T.Hex("gold", "Cheaper to make"), T.Hex("muted", mk.char .. ", " .. mk.prof))
        for _, m in ipairs(mk.mats) do
          GameTooltip:AddDoubleLine(T.Hex("muted", "  " .. m.qty .. "\195\151 " .. P.Name(m.id)), T.Money(math.floor(m.each * m.qty + 0.5)))
        end
        if mk.made and mk.made > 1 then GameTooltip:AddLine(T.Hex("dim", "makes " .. mk.made .. " at a time")) end
        if self.buy then GameTooltip:AddDoubleLine(T.Hex("muted", "Buying it instead"), T.Money(math.floor(self.buy + 0.5))) end
      end
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  CP.rows[i] = r
  return r
end

local function Line(i, bold)
  local l = CP.lines[i]
  if not l then
    l = CreateFrame("Frame", nil, CP.frame)
    l:SetHeight(20)
    l.left = W.Text(l, "", 12, "soft"); l.left:SetPoint("LEFT")
    l.right = W.Text(l, "", 12, "text", "regular", "RIGHT"); l.right:SetPoint("RIGHT")
    CP.lines[i] = l
  end
  l.left:SetFontObject(T.Font(bold and "bold" or "regular", 12))
  l.right:SetFontObject(T.Font(bold and "bold" or "regular", 12))
  T.SetColor(l.left, bold and "text" or "soft")
  return l
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
-- how: "guaranteed" or "after 5% cut"
local function SetCard(card, gain, approx, how, emptyText)
  if gain == nil then
    card.value:SetFontObject(T.Font("regular", 12))
    card.value:SetText(T.Hex("muted", emptyText))
    card.note:SetText("")
    return
  end
  card.value:SetFontObject(T.Font("bold", 18))
  card.value:SetText(T.Signed(gain, approx))
  if gain > 0.5 then
    card.note:SetText("Profit, " .. how)
  elseif gain < -0.5 then
    card.note:SetText("Loss, " .. how)
  else
    card.note:SetText("Break even")
  end
end

function CP:Show(recipeID, anchor)
  if not self.frame then self:Build(anchor) end
  self.recipeID = recipeID
  self:Refresh()
end

function CP:Hide()
  if self.frame then self.frame:Hide() end
end

-- No auction addon (so no real profit to work out): just the recipe's name and
-- its skill-up numbers. Nothing to say at all: no box.
function CP:LevelsOnly(ups, name, icon, info)
  local f = self.frame
  if not ups then f:Hide(); return end
  self.name:SetText(name); self.scan:SetText("Skill-ups"); self.icon:SetTexture(icon)
  self:SetUps(ups, info)
  self.ups:Show()
  for _, x in ipairs({ self.vCard, self.aCard, self.dCard, self.buyHead, self.own, self.own.detail }) do x:Hide() end
  for _, x in ipairs(self.rows) do x:Hide() end
  for _, x in ipairs(self.lines) do x:Hide() end
  f:SetHeight(TOP + UPS_H - 4 + END - 4)
  W.Alpha(f, R.db.ui.alpha)
  f:Show()
end

function CP:Refresh()
  local f = self.frame
  if not f then return end
  local db = R.modules.economy.db
  if not db.craftPanel or not self.recipeID then f:Hide(); return end

  local rec = Rec.FromSchematic(self.recipeID)
  local info = C_TradeSkillUI.GetRecipeInfo(self.recipeID)
  local ups = CP.SkillUps(self.recipeID)
  local icon = rec and rec.o and P.Icon(rec.o) or info and info.icon or 134400
  if not rec or not P.HasAH() then
    self:LevelsOnly(ups, info and info.name or (rec and rec.o and P.Name(rec.o)) or "", icon, info)
    return
  end
  self.vCard:Show(); self.aCard:Show(); self.buyHead:Show(); self.own:Show()
  local e = Rec.Evaluate(rec)

  self.name:SetText(info and info.name or (rec.o and P.Name(rec.o)) or "")
  self.icon:SetTexture(icon)
  self.scan:SetText(P.HasAuc() and (P.SourceName() .. " " .. P.ScanAgeText(true)) or "")

  -- verdicts
  if not rec.o then
    SetCard(self.vCard, nil, false, "", "No item made")
    SetCard(self.aCard, nil, false, "", "No item made")
  else
    SetCard(self.vCard, e.vendorGain, e.approx, "guaranteed", "No sell price")
    SetCard(self.aCard, P.HasAuc() and e.ahGain or nil, e.approx,
      "after " .. math.floor(P.Cut() * 100) .. "% cut", P.HasAuc() and "No AH data" or "No AH addon")
  end
  -- skill-ups sit above the cards and push everything down; no numbers, no gap
  local shift = ups and UPS_H or 0
  self.ups:SetShown(ups ~= nil)
  self:SetUps(ups, info)
  self.vCard:ClearAllPoints(); self.vCard:SetPoint("TOPLEFT", PAD, -TOP - shift)
  self.dCard:ClearAllPoints()
  self.dCard:SetPoint("TOPLEFT", PAD, -TOP - 72 - shift); self.dCard:SetPoint("TOPRIGHT", -PAD, -TOP - 72 - shift)

  local routes = (e.vendorGain and 1 or 0) + (e.ahGain and 1 or 0) + (e.deGain and 1 or 0)
  local good = (e.bestGain or 0) > 0 and routes > 1
  self.vCard.best:SetShown(good and e.best == "vendor")
  self.aCard.best:SetShown(good and e.best == "ah")

  local top = -TOP - 76 - shift
  if rec.o and e.deEach then
    SetCard(self.dCard, e.deGain, true,
      (e.deUnverified and "unverified estimate" or "estimate") .. ", mats sold after " .. math.floor(P.Cut() * 100) .. "% cut", "")
    self.dCard.best:SetShown(good and e.best == "de")
    self.dCard:Show()
    top = top - 72
  else
    self.dCard:Hide()
  end
  self.buyHead:ClearAllPoints(); self.buyHead:SetPoint("TOPLEFT", PAD, top)

  -- mats; a mat that's cheaper to make gets its ingredients listed under it
  -- (each with where to buy it), then what buying it outright would cost
  local y = top - 25
  local used = 0
  local function money(each, src) return (src == "vendorE" or src == "avg") and ("~" .. T.Money(each)) or T.Money(each) end
  local function place(indent, h)
    used = used + 1
    local r = Row(used)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", PAD + indent, y); r:SetPoint("TOPRIGHT", -PAD, y)
    r:SetHeight(h)
    local sz = indent > 0 and 16 or 20
    r.icon:SetSize(sz, sz)
    r.name:SetFontObject(T.Font("regular", indent > 0 and 11 or 12))
    r.price:SetFontObject(T.Font("regular", indent > 0 and 11 or 12))
    T.SetColor(r.name, indent > 0 and "soft" or "text")
    r.sep:SetShown(indent == 0)
    r.itemID, r.make, r.buy = nil, nil, nil
    y = y - h
    r:Show()
    return r
  end
  -- rows show the whole amount needed and what that amount costs, so the
  -- top-level rows add up to "Mats cost"; ingredients are scaled to how many
  -- of the made mat you need
  local function count(n)
    if math.abs(n - math.floor(n + 0.5)) < 0.01 then return tostring(math.floor(n + 0.5)) end
    return string.format("%.1f", n)
  end
  local function addMat(m, indent, mult)
    mult = mult or 1
    local n = m.qty * mult
    local r = place(indent, indent > 0 and 22 or 28)
    r.itemID, r.make, r.buy = m.id, m.make, m.buy or (m.make and m.make.buy)
    r.icon:SetTexture(P.Icon(m.id)); r.icon:Show()
    r.name:SetText(count(n) .. "\195\151 " .. P.Name(m.id))
    r.tag:Set(SRC_TAG[m.src] or "none"); r.tag:Show()
    r.price:SetText(money(math.floor(m.each * n + 0.5), m.src))
    if m.make then
      local batches = n / (m.make.made or 1)
      for _, sub in ipairs(m.make.mats) do addMat(sub, indent + 18, batches) end
      local buy, buySrc = m.make.buy, m.make.buySrc
      local b = place(indent + 18, 22)
      b.icon:Hide()
      b.name:SetText(T.Hex("muted", buy and ("or buy " .. count(n) .. "\195\151 " .. P.Name(m.id)) or ("no " .. P.Name(m.id) .. " for sale")))
      if buy then b.tag:Set(SRC_TAG[buySrc] or "none"); b.tag:Show(); b.price:SetText(T.Hex("muted", money(math.floor(buy * n + 0.5), buySrc)))
      else b.tag:Hide(); b.price:SetText("") end
      if m.make.made and m.make.made > 1 then
        b.name:SetText(b.name:GetText() .. T.Hex("dim", "  (makes " .. m.make.made .. ")"))
      end
    end
  end
  for _, m in ipairs(e.mats) do addMat(m, 0) end
  for i = used + 1, #self.rows do self.rows[i]:Hide() end

  local n = 0
  local function line(left, right, bold, gapBefore)
    n = n + 1
    if gapBefore then y = y - gapBefore end
    local l = Line(n, bold)
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", PAD, y); l:SetPoint("TOPRIGHT", -PAD, y)
    l.left:SetText(left); l.right:SetText(right)
    l:Show()
    y = y - 20
  end

  line("Mats cost", T.Money(e.matsCost) .. (e.missing and T.Hex("warn", " *") or ""), true, 4)

  if rec.o then
    local q = e.qty
    local qtxt = q > 1 and (" " .. T.Hex("muted", "\195\151" .. (q == math.floor(q) and q or string.format("%.1f", q)))) or ""
    if e.vendorEach then line("Vendor pays" .. qtxt, T.Money(e.vendorOut), false, 8) end
    if e.ahEach then
      local label = e.ahSrc == "ah" and "AH lowest" or "AH average"
      if e.ahSrc == "ah" and e.ahCount then label = label .. T.Hex("muted", " (" .. e.ahCount .. " listed)") end
      line(label, (e.ahSrc == "avg" and "~" or "") .. T.Money(e.ahEach) .. (q > 1 and T.Hex("muted", " ea") or ""), false, e.vendorEach and 0 or 8)
      line("After " .. math.floor(P.Cut() * 100) .. "% cut", T.Money(e.ahOut))
    end
    if e.deEach then
      line(T.Hex("de", "Disenchant") .. T.Hex("muted", " avg mats value"), "~" .. T.Money(e.deEach) .. (q > 1 and T.Hex("muted", " ea") or ""), false, 8)
      line("After " .. math.floor(P.Cut() * 100) .. "% cut", "~" .. T.Money(e.deOut))
    end
  end
  for i = n + 1, #self.lines do self.lines[i]:Hide() end

  -- own-mats section
  y = y - 8
  local own = self.own
  own:ClearAllPoints()
  own:SetPoint("TOPLEFT", PAD, y); own:SetPoint("TOPRIGHT", -PAD, y)
  y = y - 28
  if db.showOwn then
    own.chev:SetRotation(-math.pi / 2)
    local txt = "Mats valued at what a vendor pays for them: " .. T.Money(e.matsOwn) .. "."
    if e.ownGain then txt = txt .. "\nSelling the crafted item to a vendor: " .. T.Signed(e.ownGain) .. "." end
    own.detail:SetText(txt)
    own.detail:ClearAllPoints()
    own.detail:SetPoint("TOPLEFT", PAD + 2, y - 6); own.detail:SetPoint("TOPRIGHT", -PAD, y - 6)
    own.detail:Show()
    y = y - 6 - own.detail:GetStringHeight()
  else
    own.chev:SetRotation(0)
    own.detail:Hide()
  end

  f:SetHeight(-y + END)
  W.Alpha(f, R.db.ui.alpha)
  f:Show()
  if e.pending then
    if not self.retry then
      self.retry = C_Timer.NewTimer(0.3, function() self.retry = nil; CP:Refresh() end)
    end
  end
end

---------------------------------------------------------------------------
-- Hooks into the professions window
---------------------------------------------------------------------------
function CP:Hook()
  local pf = ProfessionsFrame
  if not pf or self.hooked then return end
  self.hooked = true
  local function current()
    if not pf:IsShown() or not pf.CraftingPage or not pf.CraftingPage:IsShown() then CP:Hide(); return end
    local form = pf.CraftingPage.SchematicForm
    local info = form and form.GetRecipeInfo and form:GetRecipeInfo()
    if info and info.recipeID then CP:Show(info.recipeID, pf) else CP:Hide() end
  end
  self.Update = function() R:After(0, current) end
  local form = pf.CraftingPage and pf.CraftingPage.SchematicForm
  if form and form.Init then hooksecurefunc(form, "Init", self.Update) end
  if EventRegistry then
    EventRegistry:RegisterCallback("ProfessionsRecipeListMixin.Event.OnRecipeSelected", self.Update, CP)
  end
  if pf.CraftingPage then
    pf.CraftingPage:HookScript("OnShow", self.Update)
    pf.CraftingPage:HookScript("OnHide", function() CP:Hide() end)
  end
  pf:HookScript("OnHide", function() CP:Hide() end)
end
