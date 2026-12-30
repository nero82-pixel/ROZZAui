-- Load ROZZAui in toc order against the mock and exercise it.
ROZZAuiDB = { debug = true, modules = { bags = { chars = { [""] = { Me = { bagCounts = { [50] = 1 } }, Oldalt = { class = "MAGE", bagCounts = { [50] = 4 } } } } } } }
local root = ROOT
local ns = {}
local toc = io.open(root .. "/ROZZAui.toc"):read("a")
for line in toc:gmatch("[^\r\n]+") do
  if not line:match("^#") and line:match("%.lua$") then
    local path = root .. "/" .. line:gsub("\\", "/")
    local chunk, err = loadfile(path)
    if not chunk then error("LOAD " .. err) end
    local ok, e = pcall(chunk, "ROZZAui", ns)
    if not ok then error("RUN " .. path .. ": " .. tostring(e)) end
  end
end
local R = ns

local function step(name, fn)
  local ok, err = pcall(fn)
  print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or (": " .. tostring(err))))
end

step("ADDON_LOADED", function() FIRE("ADDON_LOADED", "ROZZAui") end)
step("PLAYER_LOGIN", function() FIRE("PLAYER_LOGIN"); FLUSH() end)
step("strip tick", function() TICKER() end)
step("merchant scan", function() FIRE("MERCHANT_SHOW") end)
print("  learned Hot Spices buy:", R.modules.economy.db.buy[2692])

-- professions window
ProfessionsFrame = NEWOBJ("Frame")
ProfessionsFrame.CraftingPage = NEWOBJ("Frame")
local form = NEWOBJ("Frame")
form.Init = function() end
form.GetRecipeInfo = function() return { recipeID = SELECTED or 1 } end
ProfessionsFrame.CraftingPage.SchematicForm = form
step("Blizzard_Professions load", function() FIRE("ADDON_LOADED", "Blizzard_Professions") end)
LOG = {}
step("TRADE_SKILL_SHOW", function() FIRE("TRADE_SKILL_SHOW"); FLUSH() end)
print("  craft panel shown:", R.CraftPanel.frame and R.CraftPanel.frame:IsShown(), "height", R.CraftPanel.frame and R.CraftPanel.frame:GetHeight())
for _, l in ipairs(LOG) do print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
print("  recipes cached:", R.char.recipes and R.char.recipes.Cooking and "yes" or "no")

LOG = {}
step("select recipe 2", function() SELECTED = 2; form.Init(); FLUSH() end)
step("craft panel: skill-up numbers", function()
  local cp = R.CraftPanel
  local function t(id) local u = cp.SkillUps(id); return u and table.concat(u, " ") end
  assert(t(3961) == "under 170 170 190 210", "Gyrochronatom")
  assert(t(3955) == "under 175 175 187 200", "halves round down")
  assert(t(3569) == "under 165 - - 165", "smelting goes straight to grey")
  assert(t(3275) == "under 30 30 45 60", "First Aid: Linen Bandage")
  assert(t(2538) == "under 45 45 65 85", "Cooking: Charred Wolf Meat")
  assert(t(1262990) == "under 140 - - 140" and t(1262985) and t(1229705) and t(7359) and t(1309965), "Fishing, Skinning, Herbalism, Survival, Comprehension")
  assert(t(987654321) == nil)
  cp:Show(1, ProfessionsFrame); local h = cp.frame:GetHeight(); assert(not cp.ups:IsShown(), "no numbers: no row")
  R.SkillUps[1] = 170210; cp:Refresh()
  assert(cp.ups:IsShown() and cp.ups.cells[3]:GetText() == "190" and cp.frame:GetHeight() == h + 40, "the row makes room for itself")
  local function lit() local s = ""; for i, c in ipairs(cp.ups.cells) do if c.lit:IsShown() then s = s .. i end end return s end
  assert(lit() == "", "the game doesn't say: nothing lit")
  for d = 0, 3 do DIFF = d; FIRE("SKILL_LINES_CHANGED"); FLUSH(); cp:Show(1, ProfessionsFrame); assert(lit() == tostring(d + 1), "lit " .. d) end
  R.SkillUps[1] = 165165; DIFF = 1; cp:Refresh(); assert(lit() == "", "no number there: not lit")
  R.SkillUps[1] = 170210; DIFF = nil; cp:Refresh(); assert(lit() == "")
  R.SkillUps[1] = nil; cp:Show(SELECTED or 1, ProfessionsFrame)
end)
step("alerts never take the mouse, except in their test", function()
  local M = R.modules
  M.procs:Build(); M.procs:BuildBrackets(); M.procs:BuildCounter(); M.buffs:BuildBreath()
  local seen = 0
  for _, id in ipairs({ "procs", "pips", "skull", "breath" }) do
    local d = R.Move.byId[id]; assert(d and d.quiet, id .. " is quiet")
    if d.frame then seen = seen + 1; assert(d.frame.__mouse == false, id .. " takes clicks") end
  end
  assert(seen >= 3, "frames made: " .. seen)
  assert(R.Move.byId.threat.frame == nil or R.Move.byId.threat.frame.__mouse, "the threat meter still drags")
  if M.buffs.btn and not M.buffs.btn.cur then assert(M.buffs.btn.__mouse == false, "no buff due: no clicks") end
  M.procs:Test(); assert(M.procs.frame.__mouse == true, "test: drag it"); FLUSH(); assert(M.procs.frame.__mouse == false, "given back")
end)
step("scroll bar: drag the grip, click the groove, wheel leaves sliders alone", function()
  local W, x, y = R.W, CURX, CURY
  local host = CreateFrame("Frame", nil, UIParent); host:SetSize(200, 100)
  local function to(bar, down) CURY = bar:GetTop() - down end -- the mouse, that far down the bar
  local function tick(bar) bar.__scripts.OnUpdate(bar, 0.02) end
  -- a page: 100 high, 500 of content
  local sf = W.Scroll(host); sf:SetSize(200, 100); sf:SetContentHeight(500)
  local at = 0; sf.SetVerticalScroll = function(_, v) at = v end; sf.GetVerticalScroll = function() return at end
  local bar = sf.bar; assert(bar:IsShown() and bar.th == 24, "bar shown, grip " .. bar.th)
  MOUSEDOWN = true; to(bar, 10); bar.__scripts.OnMouseDown(bar, "LeftButton"); assert(at == 0, "taking the grip doesn't jump")
  to(bar, 48); tick(bar); assert(math.abs(at - 200) < 0.01, "half way: " .. at)
  to(bar, 900); tick(bar); assert(at == 400, "stops at the end")
  MOUSEDOWN = false; tick(bar); assert(not bar.grab and not bar.__scripts.OnUpdate, "let go")
  to(bar, 0); bar.__scripts.OnMouseDown(bar, "RightButton"); assert(at == 400, "left button only")
  MOUSEDOWN = true; to(bar, 50); bar.__scripts.OnMouseDown(bar, "LeftButton"); assert(math.abs(at - 200) < 0.01, "groove: goes there, " .. at)
  bar.__scripts.OnMouseUp(bar); MOUSEDOWN = false
  sf:SetContentHeight(80); assert(not bar:IsShown(), "all fits: no bar")
  -- a list: 5 rows of 20 show, 25 in all
  local got
  local l = W.List(host, 20, function() end, function(_, item, i) got = got or i end); l:SetSize(200, 100)
  local items = {}; for i = 1, 25 do items[i] = i end
  l:SetItems(items); assert(l.bar:IsShown() and l.offset == 0)
  MOUSEDOWN = true; to(l.bar, 5); l.bar.__scripts.OnMouseDown(l.bar, "LeftButton")
  to(l.bar, 5 + 76 / 2); got = nil; tick(l.bar); assert(l.offset == 10 and got == 11, "row 11 on top: " .. l.offset)
  to(l.bar, 500); tick(l.bar); assert(l.offset == 20, "last rows"); MOUSEDOWN = false; tick(l.bar)
  l.__scripts.OnMouseWheel(l, 1); assert(l.offset == 17 and math.abs(l.bar.at - 17 / 20) < 0.001, "the wheel moves the grip")
  local v = 5
  local s = W.Slider(host, function() return v end, function(n) v = n end, 0, 10, 1, tostring)
  assert(not s.slider.__scripts.OnMouseWheel, "a slider has no wheel")
  CURX, CURY = x, y
end)
step("fonts: ours, or the game's when the file won't load", function()
  assert(R.T.Font("regular", 71):GetFont():find("Cabin%-Regular"), "our font stays")
  BADFONT = R.T.fonts.title
  local f = R.T.Font("title", 72):GetFont(); BADFONT = nil
  assert(f == STANDARD_TEXT_FONT, "fallback")
end)
step("craft panel without an AH addon: just the skill-up numbers", function()
  local cp, auc, gw = R.CraftPanel, AucAdvanced, Goldwright
  R.SkillUps[1] = 170210; cp:Show(1, ProfessionsFrame); local full = cp.frame:GetHeight()
  AucAdvanced, Goldwright = nil, nil
  local ok, err = pcall(function()
    cp:Refresh()
    assert(cp.frame:IsShown() and cp.ups:IsShown() and cp.ups.cells[2]:GetText() == "170", "box with the levels")
    assert(cp.name:GetText() == RECIPES[1].name and cp.frame:GetHeight() < full, "named, and small")
    for _, k in ipairs({ "vCard", "aCard", "dCard", "buyHead", "own" }) do assert(not cp[k]:IsShown(), k .. " hidden") end
    for _, x in ipairs(cp.rows) do assert(not x:IsShown(), "mats hidden") end
    for _, x in ipairs(cp.lines) do assert(not x:IsShown(), "costs hidden") end
    R.SkillUps[1] = nil; cp:Refresh(); assert(not cp.frame:IsShown(), "no numbers: no box")
    R.SkillUps[1] = 170210
  end)
  AucAdvanced, Goldwright = auc, gw
  cp:Refresh()
  assert(ok, err)
  assert(cp.vCard:IsShown() and cp.own:IsShown() and cp.rows[1]:IsShown() and cp.frame:GetHeight() == full, "full box back with the addon")
  R.SkillUps[1] = nil; cp:Show(SELECTED or 1, ProfessionsFrame)
end)
step("toggle own", function() R.CraftPanel.own.__scripts.OnClick(); end)

LOG = {}
step("tooltip stack", function() TIP_FN(GameTooltip, { id = 2692 }) end)
for _, l in ipairs(LOG) do print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
step("tooltip for an item that is nowhere", function()
  local err, real, get, cnt = nil, R.Error, C_Item.GetItemLocation, C_Item.GetStackCount
  R.Error = function(_, _, e) err = e end
  local function lines() local n = 0; for _, l in ipairs(LOG) do if l:find("TIP") then n = n + 1 end end; return n end
  C_Item.GetItemLocation = function() return { IsValid = function() error("bad argument #1 to 'DoesItemExist'") end } end
  LOG = {}; TIP_FN(GameTooltip, { id = 2692, guid = "Item-1" })
  local shown = lines()
  local asked
  C_Item.GetItemLocation = function() return { IsValid = function() return true end } end
  C_Item.GetStackCount = function() asked = true; return 7 end
  TIP_FN(GameTooltip, { id = 2692, guid = "Item-1" })
  R.Error, C_Item.GetItemLocation, C_Item.GetStackCount = real, get, cnt
  assert(not err, err); assert(shown > 0, "prices still shown"); assert(asked, "stack size still read")
end)
SHIFT = true
LOG = {}
step("tooltip shift", function() TIP_FN(GameTooltip, { id = 10 }) end)
for _, l in ipairs(LOG) do print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
SHIFT = false

LOG = {}
step("hub open economy", function() SlashCmdList.ROZZAUI(""); FLUSH() end)
step("economy tab 2", function() R.Hub.pages.economy.bar:Select(2) end)
step("economy tab 3", function() R.Hub.pages.economy.bar:Select(3) end)
step("economy tab 1", function() R.Hub.pages.economy.bar:Select(1) end)
local list = R.Hub.pages.economy.tabs[1].list
list.__h = 340; list:Refresh()
print("  craft profit rows:", #list.items)
for _, it in ipairs(list.items) do print("   ", it.name, "mats", it.e.matsCost, "vendor", it.e.vendorGain, "ah", it.e.ahGain, "best", it.e.best) end
step("hub settings", function() SlashCmdList.ROZZAUI("settings") end)
step("toggle module", function() R:SetEnabled("infostrip", false) end)
step("appearance", function() R.db.ui.scale = 1.1; R:ApplyAppearance() end)
step("combat", function() FIRE("PLAYER_REGEN_DISABLED"); FIRE("PLAYER_REGEN_ENABLED") end)
step("dock hover", function() R.Dock.buttons[1].__scripts.OnEnter(R.Dock.buttons[1]); R.Dock.buttons[1].__scripts.OnLeave(R.Dock.buttons[1]) end)
step("dock click", function() R.Dock.buttons[1].__scripts.OnClick(R.Dock.buttons[1], "LeftButton") end)
step("strip slots", function() for _, c in ipairs(R.Strip.cells) do if c.__scripts.OnEnter then c.__scripts.OnEnter(c) end end end)
step("rcut", function() SlashCmdList.ROZZAECON() end)
step("modifier", function() FIRE("MODIFIER_STATE_CHANGED", "LSHIFT", 1) end)
step("rallying cry: the real time left", function()
  local U, gt, fight, was = C_UnitAuras, GetTime, InCombatLockdown, issecretvalue
  local by, nm = U.GetPlayerAuraBySpellID, U.GetAuraDataBySpellName
  local now, inFight, aura = 1000, false, nil
  GetTime = function() return now end; InCombatLockdown = function() return inFight end
  U.GetPlayerAuraBySpellID = function(id) if id == 355363 then return aura end end
  U.GetAuraDataBySpellName = function() end
  local slot; for _, s in ipairs(R.Strip.slots) do if s.id == "rallyingcry" then slot = s end end
  local function text() local t = slot.text(); return t and t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
  local function is(want) local got = text(); assert(got == want, tostring(got)) end
  is(false)
  aura = { expirationTime = now + 7200 }; is("Ony 2h 00m")
  now = now + 779; is("Ony 1h 47m")
  inFight = true; aura = nil; now = now + 60; is("Ony 1h 46m") -- hidden in a fight: counts on
  issecretvalue = function(v) return v == "SECRET" end
  aura = { expirationTime = "SECRET" }; now = now + 60; is("Ony 1h 45m")
  issecretvalue = was
  inFight = false; aura = { expirationTime = now + 2700 }; is("Ony 45m")
  local lines = {}; assert(slot.tooltip(lines) == "Rallying Cry of the Dragonslayer" and lines[1][2] == "45m")
  aura = { expirationTime = now + 65 }; is("Ony 1:05")
  now = now + 66; is(false)
  aura = { expirationTime = now + 7200 }; is("Ony 2h 00m"); aura = nil; is(false)
  U.GetAuraDataBySpellName = function(_, n) if n == "Rallying Cry of the Dragonslayer" then return { expirationTime = now + 3600 } end end
  is("Ony 1h 00m"); U.GetAuraDataBySpellName = function() end; is(false)
  GetTime, InCombatLockdown, U.GetPlayerAuraBySpellID, U.GetAuraDataBySpellName = gt, fight, by, nm
end)
step("shift redraws item tooltips only, never a unit's", function()
  local G, n, data = GameTooltip, 0, nil
  local shown, redraw, get, was = rawget(G, "IsShown"), rawget(G, "RefreshData"), rawget(G, "GetPrimaryTooltipData"), issecretvalue
  G.IsShown = function() return true end
  G.RefreshData = function() n = n + 1 end
  G.GetPrimaryTooltipData = function() return data end
  local function press(d) data, n = d, 0; FIRE("MODIFIER_STATE_CHANGED", "LSHIFT", 1); return n end
  local item, unit, none = press({ type = 0 }), press({ type = 2 }), press(nil)
  issecretvalue = function(v) return v == 0 end
  local hidden = press({ type = 0 })
  issecretvalue = was
  G.IsShown, G.RefreshData, G.GetPrimaryTooltipData = shown, redraw, get
  assert(item == 1, "an item is redrawn"); assert(unit == 0, "a unit isn't"); assert(none == 0, "plain text isn't"); assert(hidden == 0, "a hidden kind isn't")
end)
step("item info", function() FIRE("GET_ITEM_INFO_RECEIVED", 10); FLUSH() end)
print("strip texts:")
for _, c in ipairs(R.Strip.cells) do print("   ", (c.text.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end

-- resolutions / header fit
local function needW(win)
  local who = win.who:GetWidth()
  return 40 + who
end
for _, res in ipairs({ {1920,1080}, {1366,768}, {1024,768}, {800,600} }) do
  UIParent.__w, UIParent.__h = res[1], res[2]
  local fs = R:FitScale(912, 700)
  local fits = 912 * fs <= res[1] and 700 * fs <= res[2]
  print(string.format("  %dx%d hub scale %.2f fits=%s", res[1], res[2], fs, tostring(fits)))
  if not fits then table.insert(ERRORS, "hub does not fit " .. res[1] .. "x" .. res[2]) end
end
UIParent.__w, UIParent.__h = 1920, 1080
for _, cols in ipairs({ 4, 6, 8, 10 }) do
  for _, nm in ipairs({ "Nero Wildleaves", "Theodore Thunderhoof-Longname" }) do
    step("header cols=" .. cols .. " " .. nm, function()
      R.modules.bags.db.columns = cols
      R.Bags:Close(); R.Bags:Open(); R.Bags.who.text:SetText(nm); R.Bags:Refresh()
      local f = R.Bags.frame
      local need = 26 + R.Bags.who:GetWidth() + 10 + R.Bags.bagsChip:GetWidth() + R.Bags.bankChip:GetWidth() + R.Bags.mailChip:GetWidth() + 8 + 24+26+2+26+14
      if f:GetWidth() < need - 0.5 then error(string.format("width %d < need %d", f:GetWidth(), need)) end
    end)
  end
end
R.modules.bags.db.columns = 10

print("---- GOLDWRIGHT ----")
ITEMS[60] = { "Woven Bracers", 40, 1, 2, 18, 4 }   -- green armor ilvl 18
ITEMS[10940] = { "Strange Dust", 0, 20, 1 }
ITEMS[10939] = { "Greater Magic Essence", 0, 20, 2 }
ITEMS[10978] = { "Small Glimmering Shard", 0, 20, 3 }
GWDATA = { [10] = { mv = 70, min = 50, units = 140, boughtPerDay = 32 }, [20] = { mv = 300, min = 280, units = 8 },
  [10940] = { mv = 25, min = 20, units = 900 }, [10939] = { mv = 400, min = 380, units = 40 }, [10978] = { mv = 900, min = 850, units = 12 } }
Goldwright = { house = { side = "A" }, pack = { snapshotAt = time() - 7200, items = {} } }
for id in pairs(GWDATA) do Goldwright.pack.items[id] = "x" end
function Goldwright.House() return Goldwright.house end
function Goldwright.ItemData(id) local d = GWDATA[id]; return d and { A = d } end
local P, E = R.Prices, R.modules.economy.db
E.priceSource = "goldwright"
step("source", function() assert(P.Source() == "goldwright", P.Source()) end)
print("  source:", P.SourceName(), P.ScanAgeText())
local m, at, tot = P.AHMin(10); print("  ahmin tangy:", m, at, tot)
step("gw tooltip tangy", function()
  LOG = {}; GameTooltip.__lines = nil
  TIP_FN(GameTooltip, { id = 10 })
end)
for _, l in ipairs(LOG) do if l:find("TIP") then print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T[^|]*|t", "[i]"))) end end
step("gw tooltip bracers (disenchant)", function()
  LOG = {}
  TIP_FN(GameTooltip, { id = 60, hyperlink = "|Hitem:60|h" })
end)
for _, l in ipairs(LOG) do if l:find("TIP") then print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T[^|]*|t", "[i]"))) end end
E.flagMin = 1
step("gw deals", function()
  local list, err = R.Deals.ScanAll(); print("  deals:", list and #list, err)
  for _, d in ipairs(list or {}) do print("   ", d.name, d.route, d.buy, d.profit, d.count, d.countIsTotal) end
end)
step("gw options page", function() R.Hub.pages.economy = nil; R.Hub:Open("economy"); local pg = R.Hub.pages.economy; pg.bar:Select(6) end)
step("fallback when missing", function()
  local g = Goldwright; Goldwright = nil
  assert(P.Source() == "auctioneer", tostring(P.Source()))
  Goldwright = g
end)

print("---- CRAFT + DISENCHANT ----")
E.priceSource = "goldwright"
RECIPES[3] = { name = "Woven Bracers", out = 60, mats = { { 50, 3 } } }
GWDATA[50] = { mv = 8, min = 6, units = 500 }
step("evaluate DE route", function()
  local e = R.Recipes.Evaluate({ o = 60, a = 1, b = 1, m = { { 50, 3 } } })
  print("  mats", e.matsCost, "vendor", e.vendorGain, "ah", e.ahGain, "de", e.deEach, e.deOut, e.deGain, "best", e.best, e.bestGain)
  assert(e.best == "de")
end)
step("disenchant table matches Forever's groups", function()
  local D = R.Disenchant
  local function ids(list) local t = {} for _, o in ipairs(list) do t[#t + 1] = o.itemID .. "@" .. o.chance end return table.concat(t, " ") end
  local w25, w28, a25 = D.Results(1, 2, 25, 2), D.Results(1, 2, 28, 2), D.Results(1, 2, 25, 4)
  local b58, b70, g70, p95 = D.Results(1, 3, 58, 4), D.Results(1, 3, 70, 2), D.Results(1, 2, 70, 4), D.Results(1, 4, 95, 2)
  print("  green weapon 25:", ids(w25), "| 28:", ids(w28), "| blue 58:", ids(b58), "| blue 70:", ids(b70))
  assert(ids(w25):find("10998@75") and ids(w28):find("11082@75") and ids(a25):find("10998@15"))
  assert(ids(b58) == "14344@100" and ids(b70) == "14344@99 20725@1" and g70 and p95)
end)
step("disenchant: Goldwright's never-disenchant list and measured cut", function()
  local g = Goldwright
  g.CUT = { A = 0.0499, H = 0.05, N = 0.15 }
  print("  cut with Goldwright:", P.Cut())
  assert(P.Cut() == 0.05)
  g.house.side = "N"; assert(P.Cut() == 0.15, "neutral"); g.house.side = "A"
  local before = R.Disenchant.Value(60)
  g.DisenchantOutcome = function() return nil end
  local never = R.Disenchant.Value(60)
  g.DisenchantOutcome = function() return { {} } end
  local after = R.Disenchant.Value(60)
  print("  bracers DE:", before, "on never list:", never, "back:", after)
  assert(before and not never and after == before)
  g.DisenchantOutcome, g.CUT = nil, nil
end)
step("craft panel DE card", function()
  R.CraftPanel:Show(3, ProfessionsFrame)
  local cp = R.CraftPanel
  print("  dCard shown", cp.dCard:IsShown(), "best tag", cp.dCard.best:IsShown(), "height", cp.frame:GetHeight())
  for _, l in ipairs(cp.lines) do if l:IsShown() then print("   ", (l.left:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), (l.right:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end
  R.CraftPanel:Show(1, ProfessionsFrame)
  print("  clams dCard shown", cp.dCard:IsShown())
end)
step("craft profit tab with DE", function()
  local store = R.Recipes.Store(); store.Tailoring = { [3] = { n = "Woven Bracers", o = 60, a = 1, b = 1, m = { { 50, 3 } } } }
  R.modules.economy.db.profession = "Tailoring"
  R.Hub.pages.economy = nil; R.Hub:Open("economy"); R.Hub.pages.economy.bar:Select(1)
end)
step("craft profit: an alt's professions, from this character", function()
  local all = R.Recipes.All()
  all["Zed Altfellow"] = { Leatherworking = { [901] = { n = "Light Leather Bracers", o = 73, a = 1, b = 1, m = { { 50, 2 } } } } }
  local tab = R.Hub.pages.economy.tabs[1]
  R.modules.economy.db.craftChar = nil
  tab:Fill()
  local me = R.BagData.Me()
  print("  showing", (tab:Char()), "who shown", tab.who:IsShown(), "profession", R.modules.economy.db.profession)
  assert(tab:Char() == me and tab.who:IsShown())
  tab.who.__scripts.OnClick(tab.who)
  local names = {}
  for _, it in ipairs(tab.list.items or {}) do names[#names + 1] = it.name end
  print("  after click:", (tab:Char()), R.modules.economy.db.profession, "recipes:", table.concat(names, ", "))
  assert(tab:Char() == "Zed Altfellow" and R.modules.economy.db.profession == "Leatherworking")
  tab.who.__scripts.OnClick(tab.who)
  assert(tab:Char() == me, "click again: back to you")
  all["Zed Altfellow"] = nil; R.modules.economy.db.craftChar = nil; R.modules.economy.db.profession = "Tailoring"
end)
step("auctioneer DE route", function()
  E.priceSource = "auctioneer"
  local e = R.Recipes.Evaluate({ o = 60, a = 1, b = 1, m = { { 50, 3 } } })
  print("  auctioneer de", e.deEach, e.deGain)
end)

step("DE mat price switch", function()
  E.priceSource = "goldwright"
  local D = R.Disenchant
  local m = D.MatPrice(10940); E.deMatPrice = "lowest"; local l = D.MatPrice(10940); E.deMatPrice = "market"
  print("  strange dust market", m, "lowest", l)
  assert(m == 25 and l == 20)
  E.priceSource = "auctioneer"
end)

print("---- SHOPPING ----")
E.priceSource = "goldwright"
ITEMS[70] = { "Bolt of Linen Cloth", 40, 10 }
ITEMS[71] = { "Coarse Thread", 3, 20 }
ITEMS[72] = { "Light Leather", 15, 20 }
ITEMS[73] = { "Light Leather Bracers", 30, 1, 2, 14, 4 }
GWDATA[50] = { mv = 8, min = 6, units = 500 }   -- linen
GWDATA[72] = { mv = 30, min = 25, units = 60 }  -- light leather
E.buy = E.buy or {}; E.buy[71] = 10             -- thread from a vendor
local all = R.Recipes.All()
all["Nero Wildleaves"] = { Tailoring = {
  [101] = { n = "Bolt of Linen Cloth", o = 70, a = 1, b = 1, m = { { 50, 2 } } },
  [102] = { n = "Woven Bracers", o = 60, a = 1, b = 1, m = { { 70, 3 }, { 71, 1 } } } } }
all["Rozza Manabuns"] = { Leatherworking = {
  [201] = { n = "Light Leather Bracers", o = 73, a = 1, b = 1, m = { { 72, 4 }, { 71, 2 } } } } }
ITEMS[10938] = { "Lesser Magic Essence", 0, 20, 2 }
CLASS[70] = { 7, 5, "" }; CLASS[71] = { 7, 5, "" }; CLASS[72] = { 7, 6, "" }
CLASS[60] = { 4, 1, "INVTYPE_WRIST" }; CLASS[73] = { 4, 2, "INVTYPE_WRIST" }
GWDATA[10938] = { mv = 120, min = 100, units = 30 }
local savedMe = all["Me Darklotus"]; all["Me Darklotus"] = nil
local list
step("build list", function() list = R.Shopping.Build(true) end)
for _, e in ipairs(list or {}) do
  for _, o in ipairs(e.others) do print("      other", P.Name(o.id), o.qty, o.each) end
  print("  ", P.Name(e.id), "max", string.format("%.1f", e.max), "ah", e.ah, "room", e.room and string.format("%.1f", e.room), "via", e.via.name, e.via.char, "qty", e.qty, "steps", #e.steps)
end
step("shopping: buys an in-between mat when that's cheaper than making it", function()
  -- Medium Hide -> Cured Medium Hide (+ salt); Shoulders also need 4 Medium Leather,
  -- which can be made from 3 Light Leather each (90c) but costs 20c on the AH
  ITEMS[9101] = { "Medium Hide", 10, 20 }; CLASS[9101] = { 7, 6, "" }
  ITEMS[9102] = { "Cured Medium Hide", 20, 20 }; CLASS[9102] = { 7, 6, "" }
  ITEMS[9103] = { "Salt", 1, 20 }; CLASS[9103] = { 7, 11, "" }
  ITEMS[9104] = { "Medium Leather", 15, 20 }; CLASS[9104] = { 7, 6, "" }
  ITEMS[9105] = { "Test Shoulders", 30, 1, 2, 14, 4 }; CLASS[9105] = { 4, 2, "INVTYPE_SHOULDER" }
  -- (the mock's disenchant value is ~66c, so keep the other mats small)
  GWDATA[9101] = { mv = 10, min = 10, units = 50 }
  GWDATA[9104] = { mv = 4, min = 4, units = 50 }     -- 4c to buy; making it takes 3 Light Leather at 25c+
  E.buy[9103] = 1
  all["Test Leatherworker"] = { Leatherworking = {
    [301] = { n = "Cured Medium Hide", o = 9102, a = 1, b = 1, m = { { 9101, 1 }, { 9103, 1 } } },
    [302] = { n = "Medium Leather", o = 9104, a = 1, b = 1, m = { { 72, 3 } } },
    [303] = { n = "Test Shoulders", o = 9105, a = 1, b = 1, m = { { 9102, 1 }, { 9104, 4 }, { 71, 1 } } } } }
  R.Shopping.Build(true)
  local e = R.Shopping.For(9101)
  assert(e and e.via.out == 9105, "no Medium Hide row via the shoulders")
  local names = {}
  for _, o in ipairs(e.others) do names[#names + 1] = P.Name(o.id) .. " x" .. o.qty end
  local steps = {}
  for _, s in ipairs(e.steps) do steps[#steps + 1] = P.Name(s.id) end
  print("  medium hide: others", table.concat(names, ", "), "| makes", table.concat(steps, ", "), "| max", math.floor(e.max))
  local boughtML, madeML = false, false
  for _, o in ipairs(e.others) do if o.id == 9104 and o.qty == 4 then boughtML = true end end
  for _, s in ipairs(e.steps) do if s.id == 9104 then madeML = true end end
  assert(boughtML and not madeML, "Medium Leather should be bought (20c), not made from Light Leather (90c)")
  -- Medium Leather dearer than making it: made instead
  local keepLL = GWDATA[72]
  GWDATA[9104] = { mv = 500, min = 500, units = 50 }; GWDATA[72] = { mv = 1, min = 1, units = 60 }
  R.Shopping.Build(true); e = R.Shopping.For(9101)
  madeML = false; for _, s in ipairs(e and e.steps or {}) do if s.id == 9104 then madeML = true end end
  print("  medium leather at 5s, light leather 1c: made", madeML)
  assert(madeML)
  GWDATA[72] = keepLL
  -- craft panel: Cured Medium Hide on the AH at 5s 44c, made from Medium Hide (10c) + Salt (1c): craft it
  GWDATA[9102] = { mv = 544, min = 544, units = 10 }; GWDATA[9104] = { mv = 4, min = 4, units = 50 }
  R.Recipes.producers = nil; P.Forget()
  local ev = R.Recipes.Evaluate(all["Test Leatherworker"].Leatherworking[303])
  for _, m in ipairs(ev.mats) do print("  craft panel mat:", P.Name(m.id), m.src, math.floor(m.each), "buy", m.buy) end
  local cured = ev.mats[1]
  assert(cured.id == 9102 and cured.src == "craft" and math.floor(cured.each) == 11 and cured.buy == 544, "cured hide should be crafted")
  assert(ev.mats[2].src == "ah", "medium leather 4c on the AH beats 3 light leather")
  -- the panel lists what goes into the crafted mat, then the buying price
  RECIPES[9303] = { name = "Test Shoulders", out = 9105, mats = { { 9102, 2 }, { 9104, 4 }, { 71, 1 } } }
  R.CraftPanel:Show(9303, ProfessionsFrame)
  local shown = {}
  local function plain(s) return ((s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  for _, r in ipairs(R.CraftPanel.rows) do
    if r:IsShown() then
      local t = plain(r.name:GetText()) .. " [" .. (r.tag:IsShown() and r.tag.text:GetText() or "-") .. "] " .. plain(r.price:GetText())
      shown[#shown + 1] = t; print("   panel row:", t)
    end
  end
  assert(#shown == 6, "expected 3 mats + 2 ingredients + buy line")
  assert(shown[2]:find("Medium Hide %[AH%]") and shown[3]:find("Salt %[VENDOR%]") and shown[4]:find("or buy 2\195\151 Cured Medium Hide %[AH%]"))
  -- rows are totals for the amount needed: 2 cured hides, so the buy line is 2 x 5s 44c
  assert(shown[1]:find("^2\195\151") and shown[4]:find("10s 88c"), "rows should show the whole amount")
  -- cheaper on the AH than making it: bought
  GWDATA[9102] = { mv = 5, min = 5, units = 10 }; P.Forget()
  ev = R.Recipes.Evaluate(all["Test Leatherworker"].Leatherworking[303])
  print("  cured hide at 5c:", ev.mats[1].src)
  assert(ev.mats[1].src == "ah")
  GWDATA[9102] = nil
  all["Test Leatherworker"] = nil; R.Recipes.producers = nil; R.Shopping.Build(true)
end)
step("shopping tab", function() R.Hub.pages.economy = nil; R.Hub:Open("economy"); R.Hub.pages.economy.bar:Select(3) end)
step("row tooltip", function()
  local pg = R.Hub.pages.economy; local t = pg.tabs[3]
  LOG = {}
end)
step("linen tooltip", function() LOG = {}; TIP_FN(GameTooltip, { id = 50 }) end)
for _, l in ipairs(LOG) do if l:find("Disenchant buy") or l:find("craft Woven") then print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end
all["Nero Wildleaves"] = nil; all["Rozza Manabuns"] = nil; all["Me Darklotus"] = savedMe
E.priceSource = "auctioneer"
E.flagMin = 10
E.priceSource = "auctioneer"
step("back to auctioneer", function() assert(P.Source() == "auctioneer") end)

print("---- GOLD LEDGER ----")
local GL = R.GoldLedger
MONEY = 100000; GL.Reset()
step("ah spend", function()
  FIRE("AUCTION_HOUSE_SHOW"); MONEY = 90000; FIRE("PLAYER_MONEY"); MONEY = 89700; FIRE("PLAYER_MONEY")
  Enum.AuctionStatus = { Sold = 1 }
  C_AuctionHouse = { GetNumOwnedAuctions = function() return 3 end,
    GetOwnedAuctionInfo = function(i)
      return ({ { status = 1, buyoutAmount = 10000, quantity = 20, itemKey = { itemID = 50 }, itemLink = "|Hitem:50|h[Linen Cloth]|h" },
                { status = 1, buyoutAmount = 8000, quantity = 1, itemKey = { itemID = 60 }, itemLink = "|Hitem:60|h[Woven Bracers]|h" },
                { status = 0, buyoutAmount = 999, quantity = 1, itemKey = { itemID = 60 } } })[i]
    end,
    GetItemKeyInfo = function(k) return { isCommodity = k.itemID == 50 } end }
  FIRE("OWNED_AUCTIONS_UPDATED"); FIRE("AUCTION_HOUSE_CLOSED")
end)
local inc = GL.Incoming(); print("  incoming", inc.sold, inc.soldN, "spent ah", GL.Session().spent.ah)
step("vendor spend", function() FIRE("MERCHANT_SHOW"); MONEY = 89000; FIRE("PLAYER_MONEY"); FIRE("MERCHANT_CLOSED") end)
step("sale message", function() FIRE("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.") end)
print("  pending", GL.Incoming().pending)
-- mailbox with the bracers sale arrived
INBOX = { {} }
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", "Auction successful", 7600 end
function GetInboxInvoiceInfo(i) return "seller", "Woven Bracers" end
step("mail arrives", function() FIRE("MAIL_SHOW") end)
inc = GL.Incoming(); print("  after mail: sold", inc.sold, inc.soldN, "mail", inc.mail, "total", inc.total)
step("collect", function() MONEY = 89000 + 7600; FIRE("PLAYER_MONEY"); INBOX = {}; FIRE("MAIL_INBOX_UPDATE"); FIRE("MAIL_CLOSED") end)
inc = GL.Incoming(); local ses = GL.Session()
print("  after collect: mail", inc.mail, "total", inc.total, "earned ah", ses.earned.ah, "earned mail", ses.earned.mail)
step("strip text + tooltip", function()
  local slot = R.Strip.slots and R.Strip.slots.gold or nil
  local def
  for _, d in pairs(R.Strip.defs or R.Strip.slots or {}) do if d.order == 10 then def = d end end
  def = def or slot
  print("  text:", (def.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  local lines = {}; def.tooltip(lines)
  for _, l in ipairs(lines) do
    if type(l) == "table" then print("   ", ((l[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", ((l[2] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    else print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
  end
end)
step("reload keeps session", function() FIRE("PLAYER_ENTERING_WORLD", false, true); assert(GL.Session().spent.ah == 10300) end)
step("login resets", function() FIRE("PLAYER_ENTERING_WORLD", true, false); assert(GL.SpentTotal() == 0) end)

print("---- 0.7.7 ----")
local SOm = R.modules.social
step("varied thanks", function()
  local seen = {}
  for i = 1, 40 do R.char.lastThank = nil; R.char.thanked = {}; EMOTES = {}; SOm.db.thankEveryone = false
    T0 = (T0 or 100000) + 100
    FIRE("UNIT_AURA", "player", { isFullUpdate = false, addedAuras = { { isHelpful = true, auraInstanceID = 5, duration = 1800 } } })
    for _, e in ipairs(EMOTES) do seen[(e:match("^(%u+)"))] = true end end
  local k = {}; for e in pairs(seen) do table.insert(k, e) end; table.sort(k); print("  emotes used:", table.concat(k, ","))
end)
step("wand volume", function()
  CVARS = CVARS or {}; CVARS.Sound_SFXVolume = "1"
  GetCVar = function(k) return CVARS[k] end; SetCVar = function(k, v) CVARS[k] = v end
  GetInventoryItemID = function(_, slot) return slot == 18 and 90 or nil end
  CLASS[90] = { 2, 19, "INVTYPE_RANGEDRIGHT" }
  R.modules.combat.db.wandVolume = 25
  FIRE("START_AUTOREPEAT_SPELL"); print("  shooting:", CVARS.Sound_SFXVolume)
  FIRE("STOP_AUTOREPEAT_SPELL"); print("  stopped:", CVARS.Sound_SFXVolume)
  assert(CVARS.Sound_SFXVolume == "1")
end)
step("wand right-click", function()
  local CB = R.modules.combat
  SPELLS["Shoot"] = { 5019, 135474 }
  CB.db.wandClick = true
  KNOWN[5019] = nil; CB:ApplyWand(); local notKnown = CB.wandHeader.__driver
  KNOWN[5019] = true; CB:ApplyWand()
  print("  driver:", CB.wandHeader.__driver, "| macro:", (CB.wandBtn:GetAttribute("macrotext"):gsub("\n", " / ")))
  assert(not notKnown and CB.wandHeader.__driver and CB.wandBtn:GetAttribute("macrotext"):find("!Shoot", 1, true))
  local gi = GetInventoryItemID; GetInventoryItemID = function() return nil end
  CB:ApplyWand(); local noWand = CB.wandHeader.__driver; GetInventoryItemID = gi
  CB.db.wandClick = false; CB:ApplyWand(); local off = CB.wandHeader.__driver
  print("  no wand:", noWand, "off:", off)
  assert(not noWand and not off)
  CB.db.wandClick = true
end)
step("old settings move: wand to combat cues, procs and SW:D to Procs", function()
  local CB, PR = R.modules.combat, R.modules.procs
  CB.db.migrated = nil; PR.db.migrated = nil
  R.db.modules.buffs.swdMode = 25; R.db.modules.buffs.procSound = false; R.db.modules.threat.wandVolume = 50
  R.db.modules.combat.swdRisk = 10; R.db.modules.combat.procPos = { "TOP", "TOP", 1, 2 }
  CB:Migrate(); PR:Migrate()
  print("  procs: swdMode", PR.db.swdMode, "sound", PR.db.sound, "swdRisk", PR.db.swdRisk, "| combat wandVolume", CB.db.wandVolume)
  assert(PR.db.swdMode == 25 and PR.db.sound == false and PR.db.swdRisk == 10 and PR.db.pos[1] == "TOP")
  assert(CB.db.wandVolume == 50 and R.db.modules.buffs.swdMode == nil and R.db.modules.combat.swdRisk == nil and R.db.modules.threat.wandVolume == nil)
  PR.db.swdMode = "kill"; PR.db.sound = true; PR.db.swdRisk = 0; PR.db.pos = {}; CB.db.wandVolume = 25
end)
step("combat cues page", function() R.Hub.pages.combat = nil; R.Hub:Open("combat") end)
step("threat no tank word", function() R.modules.threat:Test() end)
step("social + econ options pages", function() R.Hub.pages.social = nil; R.Hub:Open("social"); R.Hub.pages.economy = nil; R.Hub:Open("economy"); R.Hub.pages.economy.bar:Select(6) end)
step("buy tab button", function()
  Enum.BankType = { Character = 0 }
  C_Bank.CanPurchaseBankTab = function() return true end
  C_Bank.FetchNextPurchasableBankTabData = function() return { tabCost = 250000 } end
  R.Bags.atBank = true; R.BankWin:Open(); R.BankWin:Refresh()
  print("  buy shown:", R.BankWin.buyBtn:IsShown())
end)

print("---- BUFFS ----")
local BU = R.modules.buffs
BU.STEADY_IN = 0 -- range delay tested on its own below
step("buffs enabled", function() assert(BU and BU.btn, "no button") end)
KNOWN[1459] = true; KNOWN[168] = true; KNOWN[7302] = true
PAURAS = { ["Arcane Intellect"] = GetTime() + 1700 }
step("next = armor (Ice > Frost)", function() local n = BU:Next(); print("  next:", n and n.spell, n and n.left); assert(n.spell == "Ice Armor") end)
step("update sets button", function() BU:Update(); print("  type", BU.btn:GetAttribute("type"), "spell", BU.btn:GetAttribute("spell"), "label", BU.btn.label:GetText(), "alpha", BU.btn:GetAlpha()) end)
step("buff on/off is per character, starting from the old account setting", function()
  local saved = R.char.buffs
  BU.db.off = { dampen = false }; R.char.buffs = nil
  assert(BU:Mine().off.dampen == false, "first load copies the account setting")
  BU:Mine().off.dampen = true -- off on this character
  local first = R.char.buffs
  R.char.buffs = nil -- another character
  assert(BU:Mine().off.dampen == false, "the other character keeps its own")
  assert(first.off.dampen == true)
  R.char.buffs = saved; BU.db.off = {}
end)step("wheel bound when on", function() BU.db.wheel = true; BU:Update(); print("  binds:", BINDS.MOUSEWHEELUP, BINDS.MOUSEWHEELDOWN); BU.db.wheel = false; BU:Update(); assert(not BINDS.MOUSEWHEELUP) end)
PAURAS["Frost Armor"] = GetTime() + 1700
step("all buffed -> hidden", function() BU:Update(); print("  type", BU.btn:GetAttribute("type"), "alpha", BU.btn:GetAlpha()); assert(BU.btn:GetAttribute("type") == nil) end)
PAURAS["Arcane Intellect"] = GetTime() + 60
step("int running low -> refresh", function() local n = BU:Next(); print("  next:", n and n.spell, n and math.floor(n.left)); assert(n.spell == "Arcane Intellect") end)
step("wheel uses its own key-down button", function()
  BU.db.wheel = true; BU:Update()
  print("  wheel bind:", BINDS.MOUSEWHEELUP, "acts on", BU.wheelBtn:GetAttribute("useOnKeyDown") and "press" or "release",
    "spell", BU.wheelBtn:GetAttribute("spell"))
  assert(BINDS.MOUSEWHEELUP == "ROZZAuiBuffWheel" and BU.wheelBtn:GetAttribute("spell") == "Arcane Intellect")
  BU.db.wheel = false; BU:Update()
end)
print("---- BUFFS: water breathing ----")
do
  local gt, icl, auras, sec, ps = GetTime, InCombatLockdown, PAURAS, C_Secrets.ShouldAurasBeSecret, PlaySound
  local clk, wet, fight, sounds = 5000, true, false, 0
  GetTime = function() return clk end
  InCombatLockdown = function() return fight end
  C_Secrets.ShouldAurasBeSecret = function() return fight end
  IsSwimming = function() return wet end
  PlaySound = function() sounds = sounds + 1 end
  -- hidden in combat: the buff can't be seen at all
  local look = BU.AuraLeft
  BU.AuraLeft = function(n) if fight then return nil end return look(n) end
  PAURAS = {}; BU.breathQuiet = false
  local function shown() return BU.breath and BU.breath:IsShown() or false end
  local function text() return shown() and BU.breath.big:GetText() or nil end
  local function go(s) clk = clk + s; BU:BreathTick() end
  local function put(name, left) PAURAS = { [name] = clk + left }; FIRE("UNIT_AURA", "player") end
  local function reset() PAURAS = {}; wet, fight, sounds = true, false, 0; BU.breathEnd, BU.breathGoneAt, BU.breathDry, BU.breathTold = nil, nil, nil, nil; BU:BreathTick() end
  for _, name in ipairs({ "Unending Breath", "Water Breathing", "Greater Water Breathing" }) do
    step("water breathing: " .. name .. " counts down, then gone", function()
      reset(); put(name, 600); assert(not shown(), "plenty left")
      go(565); assert(not shown(), "35s left")
      go(10); assert(text() == "WATER BREATHING: 25s", text()); assert(sounds == 1)
      go(5); assert(sounds == 1, "one sound, not one a tick")
      PAURAS = {}; FIRE("UNIT_AURA", "player"); assert(text() == "WATER BREATHING GONE" and sounds == 2)
      go(9); assert(not shown(), "goes away")
    end)
  end
  step("water breathing: renewed in time", function()
    reset(); put("Unending Breath", 20); assert(shown()); put("Unending Breath", 600); assert(not shown())
  end)
  step("water breathing: in combat, counted from the last look", function()
    reset(); put("Unending Breath", 40); fight = true; FIRE("UNIT_AURA", "player"); assert(not shown(), "hidden is not gone")
    go(20); assert(text() == "WATER BREATHING: 20s", text())
    go(21); assert(text() == "WATER BREATHING GONE")
    PAURAS = { ["Unending Breath"] = clk + 600 }; fight = false; FIRE("PLAYER_REGEN_ENABLED"); assert(not shown(), "was renewed in the fight")
  end)
  step("water breathing: breath bar in combat proves it's gone", function()
    reset(); put("Unending Breath", 400); fight = true; FIRE("MIRROR_TIMER_START", "BREATH"); assert(text() == "WATER BREATHING GONE")
  end)
  step("water breathing: quiet on land, told on the next dive", function()
    reset(); wet = false; put("Water Breathing", 20); assert(not shown())
    PAURAS = {}; FIRE("UNIT_AURA", "player"); assert(not shown() and sounds == 0)
    wet = true; go(60); assert(not shown()); FIRE("MIRROR_TIMER_START", "FATIGUE"); assert(not shown())
    FIRE("MIRROR_TIMER_START", "BREATH"); assert(text() == "WATER BREATHING GONE")
    go(9); FIRE("MIRROR_TIMER_START", "BREATH"); assert(not shown(), "said once")
  end)
  step("water breathing: never had it, dead, or switched off: nothing", function()
    reset(); FIRE("MIRROR_TIMER_START", "BREATH"); assert(not shown())
    local dead = UnitIsDeadOrGhost; put("Unending Breath", 300)
    UnitIsDeadOrGhost = function() return true end; PAURAS = {}; FIRE("UNIT_AURA", "player"); UnitIsDeadOrGhost = dead; assert(not shown())
    BU.db.breath = false; put("Unending Breath", 10); BU:BreathTick(); assert(not shown()); BU.db.breath = true
  end)
  step("water breathing: test button", function() BU:TestBreath(); assert(shown()); BU.breathTest = false end)
  reset()
  GetTime, InCombatLockdown, PAURAS, C_Secrets.ShouldAurasBeSecret, PlaySound, IsSwimming, BU.AuraLeft = gt, icl, auras, sec, ps, nil, look
end
print("---- BUFFS: cure warning ----")
do
  local cls, mine, icl, pf, party = PCLASS, R.char.buffs, InCombatLockdown, PlayerFrame, PartyFrame
  local fight = false
  local learned = {}
  local function learn(name, id) SPELLS[name] = { id, 135900 }; KNOWN[id] = true; learned[name] = id end
  local function forget(name) if learned[name] then KNOWN[learned[name]] = false; SPELLS[name] = nil; learned[name] = nil end end
  local function host(unit) local f = CreateFrame("Button", nil, UIParent); f.unit = unit; f.GetObjectType = function() return "Button" end; return f end
  R.char.buffs = { off = {}, pick = {} }
  InCombatLockdown = function() return fight end
  PlayerFrame = host("player"); PlayerFrame.portrait = PlayerFrame:CreateTexture()
  PartyFrame = {}
  for i = 1, 4 do local f = host(); f.unitToken = "party" .. i; f.Portrait = f:CreateTexture(); PartyFrame["MemberFrame" .. i] = f end
  local tank = PartyFrame.MemberFrame1
  local function slot(f, i) local s = BU.signs[f].box.__slots["ROZZA_CURE_" .. i]; return s and s.on and s or nil end
  local function kinds(f, i) local o = {}; for k in pairs(slot(f, i).candidates.includeDispelTypes) do o[#o + 1] = k end table.sort(o); return table.concat(o, " ") end
  step("cure warning: no cure, nothing made on the game's frames", function()
    PCLASS = "WARRIOR"; BU:CureSync(); assert(not next(BU.signs))
    PCLASS = "PRIEST"; BU:CureSync(); assert(not next(BU.signs), "not learned yet")
  end)
  step("cure warning: a sign on you and the party, only for what you can remove", function()
    learn("Dispel Magic", 527); FIRE("SPELLS_CHANGED")
    local c = BU.signs[tank]
    assert(c and BU.signs[PlayerFrame] and c.box.__unit == "party1" and BU.signs[PlayerFrame].box.__unit == "player")
    assert(kinds(tank, 1) == "Magic" and not slot(tank, 2) and slot(tank, 1).filter == "HARMFUL")
    assert(slot(tank, 1).candidates.excludeSpellIDs[28169], "Mutating Injection isn't offered")
    assert(c.portrait == tank.Portrait)
    assert(c.__mouse == false and c.box.__mouse == false and slot(tank, 1).frame.__mouse == false, "takes no clicks")
    assert(not tank.__attr and not PlayerFrame.__attr, "the game's frames keep their own clicks")
  end)
  step("cure warning: a second cure gets its own sign", function()
    learn("Cure Disease", 528); FIRE("SPELLS_CHANGED"); assert(kinds(tank, 2) == "Disease" and kinds(tank, 1) == "Magic")
  end)
  step("cure warning: nothing is set up in a fight, it catches up after", function()
    local late = host("party2"); CompactPartyFrameMember3 = late
    fight = true; FIRE("GROUP_ROSTER_UPDATE"); FLUSH(); assert(not BU.signs[late])
    fight = false; FIRE("PLAYER_REGEN_ENABLED"); assert(BU.signs[late] and BU.signs[late].box.__unit == "party2" and not BU.signs[late].portrait)
  end)
  step("cure warning: raid-style frame handed to someone else mid-fight", function()
    local f = CompactPartyFrameMember3
    fight = true; f.unit = "party4"; BU:CureMoved(f); assert(BU.signs[f].box.__unit == "party4")
    f.unit = "nameplate3"; BU:CureMoved(f); assert(BU.signs[f].unit == nil)
    fight = false; FIRE("PLAYER_REGEN_ENABLED"); assert(not BU.signs[f]:IsShown(), "not a group member: no sign")
    CompactPartyFrameMember3 = nil
  end)
  step("cure warning: raid frames too", function()
    CompactRaidGroup2Member5, CompactRaidFrame7 = host("raid10"), host("raid7")
    FIRE("GROUP_ROSTER_UPDATE"); FLUSH()
    assert(BU.signs[CompactRaidGroup2Member5].box.__unit == "raid10" and BU.signs[CompactRaidFrame7].box.__unit == "raid7")
    CompactRaidGroup2Member5, CompactRaidFrame7 = nil, nil
  end)
  step("cure warning: test shows it, a fight ends it", function()
    BU:TestCure(); local f = BU.signs[tank].fake; assert(f[1]:IsShown() and f[2]:IsShown())
    FIRE("PLAYER_REGEN_DISABLED"); assert(not f[1]:IsShown() and not BU.cureTest); FLUSH()
  end)
  step("cure warning: check, and off again", function()
    local s = table.concat(BU:WhyCure(), "\n"); assert(s:find("Dispel Magic: Magic", 1, true) and s:find("party1", 1, true), s)
    BU:Mine().cureWarn = false; BU:CureSync(); assert(not BU.signs[tank]:IsShown())
    BU:Mine().cureWarn = nil; BU:CureSync(); assert(BU.signs[tank]:IsShown())
  end)
  step("cure warning: paladin, all kinds in one sign", function()
    PCLASS = "PALADIN"; learn("Purify", 1152); FIRE("SPELLS_CHANGED"); assert(kinds(tank, 1) == "Disease Poison" and not slot(tank, 2))
    learn("Cleanse", 4987); FIRE("SPELLS_CHANGED"); assert(kinds(tank, 1) == "Disease Magic Poison")
  end)
  step("cure warning: an error while dressing the game's button is caught too", function()
    local had, errs, cc = BU.signs, #R.errors, CreateColor
    BU.signs = {}; CreateColor = function() error("no colours") end
    BU:CureSync(); CreateColor = cc
    assert(BU.cureBroken and BU.cureBroken:find("no colours") and #R.errors == errs + 1)
    for _, s in pairs(BU.signs) do assert(not s:IsShown()) end
    BU.signs, BU.cureBroken = had, nil
    table.remove(R.errors)
  end)
  step("cure warning: the stand-in refuses what the game refuses", function()
    assert(not pcall(function() BU.signs[tank].box:HookScript("OnShow", function() end) end))
    assert(not pcall(function() slot(tank, 1).frame:ClearAllPoints() end))
  end)
  step("cure warning: the game refuses: one error, nothing left behind", function()
    local cf, had, errs = CreateFrame, BU.signs, #R.errors
    BU.signs = {}
    CreateFrame = function(kind, ...) if kind == "AuraContainer" then error("unknown frame type") end return cf(kind, ...) end
    BU:CureSync(); BU:CureSync(); CreateFrame = cf
    assert(BU.cureBroken and not next(BU.signs) and #R.errors == errs + 1)
    BU.signs, BU.cureBroken = had, nil
    table.remove(R.errors)
  end)
  PCLASS = "WARRIOR"; BU:CureSync()
  for _, n in ipairs({ "Dispel Magic", "Cure Disease", "Purify", "Cleanse" }) do forget(n) end
  PCLASS, R.char.buffs, InCombatLockdown, PlayerFrame, PartyFrame = cls, mine, icl, pf, party
end
print("---- BUFFS: Battle Shout (warrior) ----")
do
  local cls, auras, mine, known, usable = PCLASS, PAURAS, R.char.buffs, KNOWN[6673], C_Spell.IsSpellUsable
  PCLASS = "WARRIOR"; PAURAS = {}; KNOWN[6673] = true; SPELLS["Battle Shout"] = { 6673, 132333 }
  R.char.buffs = { off = {}, pick = {} }
  local ok, noPower = true, false
  C_Spell.IsSpellUsable = function() return ok, noPower end
  local function due() local n = BU:Next(); return n and n.spell == "Battle Shout" or false end
  step("battle shout: off until you turn it on", function() assert(not due() and not BU:Ticking()) end)
  BU:Mine().off.shout = false
  step("battle shout: missing, with the rage -> shows", function() assert(due()) end)
  step("battle shout: fresh 2 minutes -> gone, back for the last 20 seconds", function()
    PAURAS["Battle Shout"] = GetTime() + 120; assert(not due(), "just cast")
    PAURAS["Battle Shout"] = GetTime() + 25; assert(not due(), "25 seconds left")
    PAURAS["Battle Shout"] = GetTime() + 15; assert(due(), "15 seconds left")
    assert(BU:Ticking(), "looks every second, or the 20 seconds would be missed")
  end)
  step("battle shout: not enough rage -> hidden", function()
    ok, noPower = false, true; assert(not due())
    BU:Update(); assert(BU.btn:GetAttribute("type") == nil)
    ok, noPower = true, false; assert(due())
  end)
  step("battle shout: hidden rage answer -> still shows, no error", function()
    local was = issecretvalue
    issecretvalue = function(v) return v == "SECRET" end
    ok, noPower = "SECRET", "SECRET"; local d = due()
    issecretvalue = was; assert(d)
  end)
  PCLASS, PAURAS, R.char.buffs, KNOWN[6673], C_Spell.IsSpellUsable = cls, auras, mine, known, usable
  SPELLS["Battle Shout"] = nil; BU:Update()
end
print("---- BUFFS: group and nearby ----")
do
  -- you're buffed; party1 (Tankard) and party2 (Healy) aren't
  PAURAS["Arcane Intellect"] = GetTime() + 1700
  UAURAS = { party1 = {}, party2 = {}, party3 = {}, party4 = {}, target = {} }
  local getAura = C_UnitAuras.GetAuraDataBySpellName
  C_UnitAuras.GetAuraDataBySpellName = function(unit, name)
    if unit == "player" then return getAura(unit, name) end
    local a = UAURAS[unit] and UAURAS[unit][name]
    if a then return { name = name, expirationTime = a } end
  end
  local NAMES = { party1 = "Tankard Stone", party2 = "Healy Bright", party3 = "Far Away", party4 = "Dps Dan",
                  target = "Kind Stranger" }
  local INRANGE = { party1 = true, party2 = true, party4 = true, target = true }
  local oIG, oSub, oUE, oUN, oGUID = IsInGroup, GetNumSubgroupMembers, UnitExists, UnitName, UnitGUID
  IsInGroup = function() return true end
  GetNumSubgroupMembers = function() return 4 end
  UnitExists = function(u) return NAMES[u] ~= nil or oUE(u) end
  UnitName = function(u) return NAMES[u] or oUN(u) end
  UnitGUID = function(u) return NAMES[u] and ("Player-6925-" .. u) or oGUID(u) end
  C_Spell.IsSpellInRange = function(spell, u) return INRANGE[u] == true end
  step("group member missing int", function()
    local n = BU:Next(); print("  next:", n and n.spell, n and n.unit, n and n.who)
    assert(n and n.unit == "party1" and n.spell == "Arcane Intellect")
    BU:Update(); print("  btn unit", BU.btn:GetAttribute("unit"), "wheel unit", BU.wheelBtn:GetAttribute("unit"), "|", BU.btn.sub:GetText())
    assert(BU.btn:GetAttribute("unit") == "party1" and BU.wheelBtn:GetAttribute("unit") == "party1")
  end)
  step("out of range skipped", function()
    UAURAS.party1["Arcane Intellect"] = GetTime() + 1700; UAURAS.party2["Arcane Intellect"] = GetTime() + 1700
    local n = BU:Next(); print("  next:", n and n.unit); assert(n and n.unit == "party4", "party3 is out of range")
  end)
  step("3 need it + powder: Arcane Brilliance", function()
    UAURAS.party1 = {}; UAURAS.party2 = {}
    SPELLS["Arcane Brilliance"] = { 23028, 135869 }; KNOWN[23028] = true
    INV[3] = { size = 4, [1] = { id = 17020, count = 5, q = 1 } }
    local n = BU:Next(); print("  next:", n and n.spell, n and n.who); assert(n and n.spell == "Arcane Brilliance")
    BU.db.groupSpells = false
    n = BU:Next(); assert(n and n.spell == "Arcane Intellect"); BU.db.groupSpells = true
    INV[3] = nil
    n = BU:Next(); print("  no powder:", n and n.spell); assert(n and n.spell == "Arcane Intellect")
  end)
  step("someone who won't take it is skipped", function()
    BU:Update(); BU.btn:GetScript("PostClick")(BU.btn)
    local n = BU:Next(); print("  just tried party1, next:", n and n.unit); assert(n and n.unit ~= "party1")
  end)
  -- whole group buffed; nearby strangers
  for u in pairs(UAURAS) do if u:find("^party") then UAURAS[u]["Arcane Intellect"] = GetTime() + 1700 end end
  BU.tried = {}
  C_NamePlate = { GetNamePlates = function() return { { namePlateUnitToken = "nameplate1" }, { namePlateUnitToken = "nameplate2" } } end }
  UnitIsPlayer = function(u) return NAMES[u] ~= nil end
  MANA = 80
  UnitPower = function() return MANA end
  UnitPowerMax = function() return 100 end
  step("nearby off by default", function() assert(BU:Next() == nil) end)
  step("nearby on, 80% mana", function()
    BU.db.nearby = true
    local n = BU:Next(); print("  next:", n and n.spell, n and n.who, "nearby", n and n.nearby); assert(n and n.unit == "target" and n.nearby)
    BU:Update(); print("  sub:", (BU.btn.sub:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  end)
  step("buffcheck", function() SlashCmdList.ROZZAUI("buffcheck"); local o = BU:Why(); assert(#o >= 3 and table.concat(o, "\n"):find("Kind Stranger")) end)
  step("no range answer for strangers: 28-yard check decides", function()
    local r = C_Spell.IsSpellInRange; C_Spell.IsSpellInRange = function() return nil end
    CheckInteractDistance = function() return true end
    local n = BU:Next(); assert(n and n.nearby, "close by: offered")
    local saved = BU.btn.cur
    BU.btn.cur = false; BU.seen = {}
    CheckInteractDistance = function() return false end
    n = BU:Next(); local far = n and n.nearby
    BU.seen = {}; CheckInteractDistance = nil
    n = BU:Next(); local unknown = n and n.nearby
    C_Spell.IsSpellInRange = r; BU.btn.cur = saved; BU.seen = {}
    assert(not far, "far: not offered"); assert(not unknown, "unknown: not offered")
  end)
  step("under 50% mana: nothing", function() MANA = 40; assert(BU:Next() == nil); MANA = 80 end)
  step("mana unreadable: not blocked", function()
    issecretvalue = function(v) return v == "SECRET" end
    MANA = "SECRET"
    local n = BU:Next(); print("  mana secret, next:", n and n.who); assert(n and n.nearby)
    local o = BU:Why(); print("  ", o[2])
    MANA = 80; issecretvalue = nil
  end)
  step("mana hidden: fades by curve, no wheel", function()
    issecretvalue = function(v) return v == "SECRET" end
    MANA = "SECRET"
    local seen
    C_CurveUtil = { CreateColorCurve = function() return { AddPoint = function() end } end }
    CreateColor = CreateColor or function(r, g, b, a) return { GetRGBA = function() return r, g, b, a end } end
    UnitPowerPercent = function(_, _, _, curve)
      if curve then seen = true; return { GetRGBA = function() return 1, 1, 1, 0 end } end
      return "SECRET"
    end
    BU.db.wheel = true; BU:Update()
    print("  faded alpha", BU.btn:GetAlpha(), "wheel", BINDS.MOUSEWHEELUP)
    assert(seen and BU.btn.fading and BU.btn:GetAlpha() == 0 and not BINDS.MOUSEWHEELUP)
    BU.db.wheel = false; C_CurveUtil = nil; UnitPowerPercent = nil
    MANA = 80; issecretvalue = nil; BU:Update()
  end)
  step("mana hidden: one look per target, so the fade can't blink", function()
    issecretvalue = function(v) return v == "SECRET" end
    MANA = "SECRET"
    local line = 1
    C_CurveUtil = { CreateColorCurve = function() return { AddPoint = function() end } end }
    UnitPowerPercent = function(_, _, _, curve)
      if curve then return { GetRGBA = function() return 1, 1, 1, line end } end
      return "SECRET"
    end
    BU:NewTarget(); BU:Update(); local a = BU.btn:GetAlpha()
    line = 0; BU:Update(); FIRE("UNIT_POWER_UPDATE", "player"); local still = BU.btn:GetAlpha()
    MANA = 80; UnitPowerPercent = nil; BU:Update(); local read = BU.btn:GetAlpha()
    MANA = "SECRET"; UnitPowerPercent = function(_, _, _, curve)
      if curve then return { GetRGBA = function() return 1, 1, 1, line end } end
      return "SECRET"
    end
    BU:Update(); local again = BU.btn:GetAlpha()
    BU:NewTarget(); BU:Update(); local fresh = BU.btn:GetAlpha()
    C_CurveUtil = nil; UnitPowerPercent = nil; MANA = 80; issecretvalue = nil; BU:NewTarget(); BU:Update()
    assert(a == 1 and still == 1, "mana crossing the line leaves it alone")
    assert(read == 1 and again == 1, "mana readable for a moment: still no blink")
    assert(fresh == 0, "a new target gets a new look")
    assert(BU.btn:GetAlpha() == 1, "readable again: solid")
  end)
  step("your target: cast straight on them", function()
    BU.btn.cur = nil
    local n = BU:Next(); BU:Update()
    print("  unit", n.unit, "type", BU.btn:GetAttribute("type"))
    assert(n.unit == "target" and BU.btn:GetAttribute("type") == "spell" and BU.btn:GetAttribute("unit") == "target")
  end)
  step("strangers by nameplate aren't offered", function()
    local savedNames = NAMES.target
    NAMES.target = nil; NAMES.nameplate1 = "Plate Stranger"; UAURAS.nameplate1 = {}
    BU.btn.cur = nil; BU.seen = {}
    local n = BU:Next()
    print("  no target, a stranger's nameplate on screen: next", n and n.who)
    assert(not (n and n.nearby))
    NAMES.target = savedNames; NAMES.nameplate1 = nil; UAURAS.nameplate1 = nil; BU.seen = {}
  end)
  step("range edge: no flicker", function()
    local gt = GetTime
    local clk = gt()
    GetTime = function() return clk end
    BU.STEADY_IN = 2; BU.seen = {}; BU.btn.cur = nil; BU:Update()
    local first = BU.btn.cur
    clk = clk + 2.5; BU:Update()
    local later = BU.btn.cur
    first = type(first) == "table" and first or nil
    later = type(later) == "table" and later or nil
    print("  at once:", first and first.who, "after 2.5s:", later and later.who)
    assert(first and first.nearby and later and later.nearby, "your target: offered at once")
    local r = C_Spell.IsSpellInRange; C_Spell.IsSpellInRange = function() return false end
    clk = clk + 1; BU:Update(); local brief = type(BU.btn.cur) == "table" and BU.btn.cur or nil
    clk = clk + 3; BU:Update(); local gone = type(BU.btn.cur) == "table" and BU.btn.cur or nil
    print("  out 1s:", brief and brief.who, "out 4s:", gone and gone.who)
    assert(brief and brief.guid == later.guid and not (gone and gone.guid == later.guid))
    C_Spell.IsSpellInRange = r; GetTime = gt; BU.STEADY_IN = 0; BU.seen = {}; BU:Update()
  end)
  step("click on a stranger: game error is reported", function()
    BU:WatchCast({ spell = "Divine Spirit", who = "Ladro", unit = "target" })
    local w = BU.watch
    FIRE("UI_ERROR_MESSAGE", 50, "Out of range.")
    assert(w.done)
    BU:WatchCast({ spell = "Divine Spirit", who = "Ladro", unit = "target" })
    w = BU.watch
    FIRE("UNIT_SPELLCAST_SENT", "player")
    assert(w.done)
  end)
  step("percent API", function()
    UnitPowerPercent = function() return 0.3 end
    assert(BU.ManaPct() == 30 and BU:Next() == nil); UnitPowerPercent = nil
  end)
  step("buffed target drops off; a new target is offered", function()
    UAURAS.target["Arcane Intellect"] = GetTime() + 1700
    assert(BU:Next() == nil)
    NAMES.target = "Other Stranger"; UAURAS.target = {}; BU:NewTarget()
    local n = BU:Next(); assert(n and n.who and n.nearby, "new target")
  end)
  step("target icon does not blink", function()
    local gt, clk = GetTime, GetTime()
    GetTime = function() return clk end
    BU.seen, BU.has, BU.tried = {}, {}, {}; BU.btn.cur = nil; BU:NewTarget()
    UAURAS.target = {}
    local function up() BU:Update(); local c = BU.btn.cur; return type(c) == "table" and c.nearby or false end
    assert(up(), "offered")
    -- the game stops answering for a moment
    local oSec = C_Secrets
    C_Secrets = { ShouldAurasBeSecret = function() return true end }
    clk = clk + 1; assert(up(), "held through a blackout")
    clk = clk + 9; assert(not up(), "not held for ever")
    C_Secrets = oSec; assert(up(), "back")
    -- mana wobbling on the line
    MANA = 47; assert(up(), "47%: stays"); MANA = 40; assert(not up()); MANA = 47; assert(not up(), "47%: not offered afresh"); MANA = 80
    -- their buff is seen, then a look comes back empty
    UAURAS.target["Arcane Intellect"] = clk + 1700; assert(not up(), "has it")
    UAURAS.target = {}
    for _ = 1, 10 do clk = clk + 1; assert(not up(), "an empty look does not bring it back") end
    BU:NewTarget(); assert(up(), "target again: a fresh look")
    -- cast on them, and the buff never reads
    BU:WatchCast(BU.btn.cur); FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g", nil)
    clk = clk + 8; assert(not up(), "just cast it"); BU:NewTarget(); assert(not up(), "still, after retargeting")
    clk = clk + 301; assert(up(), "offered again later")
    -- buff there but its time is hidden
    issecretvalue = function(v) return v == "SECRET" end
    UAURAS.target["Arcane Intellect"] = "SECRET"; assert(not up(), "hidden time still counts as having it")
    issecretvalue = nil; UAURAS.target = {}
    local o = table.concat(BU:Why(), "\n"); assert(o:find("the icon lately"), "buffcheck lists comings and goings")
    GetTime = gt; BU.seen, BU.has, BU.tried = {}, {}, {}; BU.offer = nil; BU.watch = nil; BU:Update()
  end)
  step("ranks: lower levels get a rank they can take", function()
    local ul, LV = UnitLevel, { target = 60 }
    UnitLevel = function(u) return LV[u] or ul(u) end
    SPELL_FAILED_LOWLEVEL = "Target is too low level"
    for _, id in ipairs({ 1460, 1461, 10156, 10157 }) do KNOWN[id] = true end
    UAURAS.target = {}; BU:NewTarget()
    local function got() BU:Update(); if not BU.btn:GetAttribute("type") then return nil end return BU.btn:GetAttribute("spell"), BU.wheelBtn:GetAttribute("spell") end
    for lvl, want in pairs({ [60] = "Arcane Intellect", [46] = "Arcane Intellect", [45] = 10156, [32] = 10156, [31] = 1461, [18] = 1461, [17] = 1460, [4] = 1460, [3] = 1459, [1] = 1459, [-1] = "Arcane Intellect" }) do
      LV.target = lvl; local a, b = got(); assert(a == want and b == want, "level " .. lvl .. " got " .. tostring(a))
    end
    LV.target = 17; got(); assert(BU.btn.label:GetText() == "Arcane Intellect (rank 2)", BU.btn.label:GetText())
    assert(table.concat(BU:Why(), "\n"):find("would get Arcane Intellect rank 2 (level 17)", 1, true))
    -- only the highest rank is listed as known: the lower ones are still used
    for _, id in ipairs({ 1459, 1460, 1461, 10156 }) do KNOWN[id] = false end
    SPELLS["Arcane Intellect"][1] = 10157 -- a name gives the highest rank
    assert(got() == 1460, "only the top one listed")
    SPELLS["Arcane Intellect"][1] = 1459
    for _, id in ipairs({ 1459, 1460, 1461, 10156 }) do KNOWN[id] = true end
    -- refused anyway, during the click and after it: one rank down each time, no wait
    LV.target = 45; assert(got() == 10156)
    local b = BU.btn
    b:GetScript("PreClick")(b); FIRE("UI_ERROR_MESSAGE", 1, SPELL_FAILED_LOWLEVEL); b:GetScript("PostClick")(b)
    assert(got() == 1461, "one down")
    b:GetScript("PreClick")(b); b:GetScript("PostClick")(b); FIRE("UI_ERROR_MESSAGE", 1, SPELL_FAILED_LOWLEVEL)
    assert(got() == 1460, "two down")
    LV.target = 46; assert(got() == "Arcane Intellect", "levelled up: a fresh look"); LV.target = 45
    -- the message without a click of ours means nothing
    BU.low, BU.pressed = {}, nil; FIRE("UI_ERROR_MESSAGE", 1, SPELL_FAILED_LOWLEVEL); assert(got() == 10156)
    -- hidden level: highest rank
    issecretvalue = function(v) return v == "SECRET" end
    LV.target = "SECRET"; assert(got() == "Arcane Intellect"); BU:Why(); issecretvalue = nil
    -- too low for any rank: not offered
    local all = BU.RANKS["Arcane Intellect"]; BU.RANKS["Arcane Intellect"] = { { 10157, 56 } }
    LV.target = 20; assert(got() == nil and BU.why == "target is too low level", BU.why); BU.RANKS["Arcane Intellect"] = all
    -- a group: Brilliance only if everyone who needs it can take it
    BU.db.nearby = false
    INV[3] = { size = 4, [1] = { id = 17020, count = 5, q = 1 } }
    UAURAS.party1, UAURAS.party2, UAURAS.party4 = {}, {}, {}
    LV.party1, LV.party2, LV.party4 = 50, 50, 50
    assert(got() == "Arcane Brilliance", "all high enough")
    LV.party4 = 12; assert(got() == "Arcane Intellect", "one is too low: one at a time")
    LV.party1 = 12; assert(got() == 1460 and b:GetAttribute("unit") == "party1")
    INV[3] = nil; for _, u in ipairs({ "party1", "party2", "party4" }) do UAURAS[u]["Arcane Intellect"] = GetTime() + 1700 end
    -- yourself: always by name
    PAURAS["Arcane Intellect"] = nil; assert(got() == "Arcane Intellect" and b:GetAttribute("unit") == "player")
    PAURAS["Arcane Intellect"] = GetTime() + 1700
    for _, id in ipairs({ 1460, 1461, 10156, 10157 }) do KNOWN[id] = nil end
    UnitLevel = ul; BU.low, BU.tried, BU.watch, BU.pressed = {}, {}, nil, nil; BU:Update()
  end)
  step("ranks: every buff for others has its list", function()
    for _, defs in pairs(BU.BUFFS) do for _, d in ipairs(defs) do if d.others then
      local names = { d.group }; for _, s in ipairs(d.spells) do names[#names + 1] = s end
      for _, s in ipairs(names) do
        local r = assert(BU.RANKS[s], s)
        for i = 2, #r do assert(r[i][2] > r[i - 1][2], s) end
      end
    end end end
  end)
  step("your target comes before food and items", function()
    local nc = BU.NextConsumable
    BU.db.nearby = true
    BU.NextConsumable = function() return { spell = "Food", item = 81 } end
    UAURAS.target = {}; BU:NewTarget(); BU.seen, BU.has, BU.tried = {}, {}, {}
    local n = BU:Next(); assert(n and n.nearby, "the target first")
    UAURAS.target["Arcane Intellect"] = GetTime() + 1700
    n = BU:Next(); assert(n and n.item == 81, "then the food")
    BU.db.nearby = false; BU.NextConsumable = nc; UAURAS.target = {}; BU:NewTarget(); BU.has = {}
  end)
  step("group page", function() R.Hub.pages.buffs = nil; R.Hub:Open("buffs") end)
  BU.db.nearby = false; BU.tried = {}
  IsInGroup, GetNumSubgroupMembers, UnitExists, UnitName, UnitGUID = oIG, oSub, oUE, oUN, oGUID
  C_UnitAuras.GetAuraDataBySpellName = getAura
  C_NamePlate, C_Spell.IsSpellInRange = nil, nil
  PAURAS["Arcane Intellect"] = GetTime() + 60
  BU:Update()
end
print("---- PROCS: Shadow Word: Death (priest) ----")
local CB = R.modules.procs
do
  PCLASS = "PRIEST"
  SPELLS["Shadow Word: Death"] = { 32379, 136149 }; KNOWN[32379] = true
  C_Spell.GetSpellDescription = function() return "A word of dark binding that inflicts 572 to 664 Shadow damage to the target." end
  GetSpellBonusDamage = function() return 500 end   -- 572 + 500 * 0.429 = 786
  local HP, MAX = 5000, 5000
  UnitHealth = function() return HP end
  UnitHealthMax = function() return MAX end
  step("enable for priests", function() CB:EnableDeath(); assert(CB.swd) end)
  print("  SW:D lowest hit:", CB.DeathDamage()); assert(CB.DeathDamage() == 786)
  step("full health: hidden", function() FIRE("PLAYER_TARGET_CHANGED"); assert(not CB.swd:IsShown()) end)
  step("2000 hp: well above the line, hidden", function() HP = 2000; FIRE("UNIT_HEALTH", "target"); assert(not CB.swd:IsShown()) end)
  step("1100 hp: fading in, faint, not ready", function()
    HP = 1100; FIRE("UNIT_HEALTH", "target")
    print("  near:", CB.swd:IsShown(), "inner alpha", CB.swd.inner:GetAlpha(), "ready", CB.swd.ready)
    assert(CB.swd:IsShown() and not CB.swd.ready and CB.swd.inner:GetAlpha() > 0 and CB.swd.inner:GetAlpha() < 0.5 * 0.6)
  end)
  step("800 hp: not yet", function() HP = 800; FIRE("UNIT_HEALTH", "target"); assert(not CB.swd.ready) end)
  step("780 hp: kill, at the set opacity", function()
    HP = 780; FIRE("UNIT_HEALTH", "target")
    print("  shown", CB.swd:IsShown(), CB.swd.label:GetText(), "alpha", CB.swd.inner:GetAlpha(), "size", CB.swd:GetWidth())
    assert(CB.swd:IsShown() and CB.swd.ready and CB.swd.label:GetText() == "Kill" and CB.swd.inner:GetAlpha() == 0.5 and CB.swd:GetWidth() == 160)
    assert(not CB.swd.label:IsShown(), "no label outside testing")
  end)
  step("fade curve", function()
    assert(CB.DeathFade(1) == 1 and CB.DeathFade(0.5) == 1 and CB.DeathFade(1.6) == 0 and CB.DeathFade(2) == 0)
    assert(CB.DeathFade(1.3) > 0 and CB.DeathFade(1.3) < 0.6)
  end)
  step("leeway", function()
    CB.db.swdRisk = 20; HP = 900; CB:UpdateDeath(); local risky = CB.swd.ready
    CB.db.swdRisk = -10; HP = 750; CB:UpdateDeath(); local safe = CB.swd.ready
    HP = 700; CB:UpdateDeath(); local safe2 = CB.swd.ready
    print("  +20% at 900:", risky, " -10% at 750:", safe, "at 700:", safe2, "line", CB.DeathLine(786))
    assert(risky and not safe and safe2)
    CB.db.swdRisk = 0
  end)
  step("20% mode", function()
    CB.db.swdMode = 20; HP = 1100; CB:UpdateDeath(); assert(not CB.swd.ready)
    HP = 2000; CB:UpdateDeath(); assert(not CB.swd:IsShown())
    HP = 1000; CB:UpdateDeath(); print("  at 20%:", CB.swd:IsShown(), CB.swd.label:GetText()); assert(CB.swd:IsShown() and CB.swd.ready)
  end)
  step("hidden health: fades by the health curve", function()
    issecretvalue = function(v) return v == "SECRET" end
    HP = "SECRET"
    local pts = {}
    C_CurveUtil = { CreateColorCurve = function() return { SetType = function() end, AddPoint = function(_, x, c) pts[#pts + 1] = x end } end }
    Enum.LuaCurveType = { Step = 1 }
    CreateColor = function(r, g, b, a) return { GetRGBA = function() return r, g, b, a end } end
    UnitHealthPercent = function() return CreateColor(1, 1, 1, 1) end
    CB:UpdateDeath()
    print("  shown", CB.swd:IsShown(), "alpha", CB.swd:GetAlpha(), "curve at", pts[2])
    assert(CB.swd:IsShown() and CB.swd:GetAlpha() == 1)
    issecretvalue = nil; C_CurveUtil = nil; UnitHealthPercent = nil
  end)
  step("hidden health: the eyes never read their opacity back (it is hidden too)", function()
    local s, ga = CB.swd, CB.swd.eyes.GetAlpha
    s.eyes.GetAlpha = function() error("attempt to compare a secret number value") end
    local tick = s:GetScript("OnUpdate")
    s.ready = true; tick(s); s.ready = false; tick(s); tick(s)
    s.eyes.GetAlpha = ga
    assert(s.eyes:GetAlpha() == 0, "eyes out once the kill is off")
  end)
  step("procs page shows SW:D options for priests", function() R.Hub.pages.procs = nil; R.Hub:Open("procs") end)
  step("SW:D greys while on its cooldown (isActive), not for the global cooldown", function()
    HP = 780; CB.swd.testing = false
    C_Spell.GetSpellCooldown = function() return { isActive = true, isOnGCD = false, duration = "SECRET", startTime = "SECRET" } end
    issecretvalue = function(v) return v == "SECRET" end
    CB:UpdateDeath(); assert(CB.swd:IsShown() and not CB.swd.ready, "on cooldown: shown, grey, not ready")
    C_Spell.GetSpellCooldown = function() return { isActive = true, isOnGCD = true } end
    CB:UpdateDeath(); assert(CB.swd.ready, "only the global cooldown")
    C_Spell.GetSpellCooldown = nil; issecretvalue = nil
  end)
  step("test button", function() CB:TestDeath(); assert(CB.swd:IsShown() and CB.swd.label:IsShown()) end)
  CB.db.swdMode = "kill"; HP = 5000; CB.swd.testing = false; CB:UpdateDeath()
  PCLASS = "MAGE"
end
print("---- PROCS: warlock health and mana globes ----")
do
  PCLASS = "WARLOCK"
  local oUH, oUHM, oUP, oUPM = UnitHealth, UnitHealthMax, UnitPower, UnitPowerMax
  local H, HM, P, PM = 25, 100, 80, 100
  UnitHealth = function() return H end; UnitHealthMax = function() return HM end
  UnitPower = function() return P end; UnitPowerMax = function() return PM end
  SPELLS["Life Tap"] = { 1454, 136126 }; KNOWN[1454] = true
  step("built for a warlock, on by default, either side of the strip", function()
    CB:Off().vitals = nil; CB.vit = nil
    CB:EnableVitals()
    local v = CB.vit
    assert(v and v.hp and v.mp and #v.hp.bubbles == 8 and v.hp.level, "globes built")
    assert(v.hp:GetWidth() == 56 and v.hp:GetHeight() == 56)
    local tick = v:GetScript("OnUpdate"); tick(v, 0.02); assert(v:GetScript("OnUpdate") == tick, "animates without an error")
  end)
  step("waits for the strip, follows its scale", function()
    local v, f, s = CB.vit, R.Strip.frame, R.db.ui.scale
    R.Strip.frame = nil; CB:UpdateVitals(); assert(v.strip == nil, "no strip yet")
    R.Strip.frame = f or CreateFrame("Frame"); CB:UpdateVitals(); assert(v.strip == R.Strip.frame, "pinned once it exists")
    R.db.ui.scale = 1.25; CB:UpdateVitals(); assert(v.scale == 1.25)
    R.db.ui.scale = s; R.Strip.frame = f; CB:UpdateVitals()
  end)
  step("low health pulses the health globe; values go to the game's bars", function()
    local v = CB.vit
    local got = {}
    for _, a in ipairs({ v.hp, v.mp }) do
      a.bar.SetValue = function(_, x) got[#got + 1] = a.key .. "=" .. tostring(x) end
    end
    CB:UpdateVitals()
    local s = table.concat(got, " ")
    print("  bar values:", s, "health warn", v.hp.warn:IsShown(), v.hp.warn:GetAlpha())
    assert(s == "hp=25 mp=80")
    assert(v.hp.warn:IsShown() and v.hp.warn:GetAlpha() == 1, "under 30%: pulsing")
    H = 60; CB:UpdateVitals(); assert(v.hp.warn:GetAlpha() == 0, "over 30%: no pulse")
  end)
  step("Life Tap: mana low and health high", function()
    local v = CB.vit
    H, P = 90, 10; CB:UpdateVitals()
    print("  life tap:", v.mp.warn:IsShown(), v.mp.warn:GetAlpha(), v.mp.warn2:GetAlpha(), v.mp.label:GetText())
    assert(v.mp.warn:IsShown() and v.mp.warn:GetAlpha() == 1 and v.mp.warn2:GetAlpha() == 1 and v.mp.label:GetText() == "Life Tap")
    H = 50; CB:UpdateVitals(); assert(v.mp.warn2:GetAlpha() == 0, "health too low to tap")
    CB.db.vitalsTap = false; H = 90; CB:UpdateVitals(); assert(not v.mp.warn:IsShown(), "reminder off"); CB.db.vitalsTap = true
  end)
  step("hidden health and mana: bars still get them, warnings use the game's curves", function()
    local v = CB.vit
    issecretvalue = function(x) return x == "SECRET" end
    H, P = "SECRET", "SECRET"
    C_CurveUtil = { CreateColorCurve = function() return { SetType = function() end, AddPoint = function() end } end }
    Enum.LuaCurveType = { Step = 1 }
    CreateColor = function(r, g, b, a) return { GetRGBA = function() return r, g, b, a end } end
    UnitHealthPercent = function() return CreateColor(1, 1, 1, 1) end
    UnitPowerPercent = function() return CreateColor(1, 1, 1, 0) end
    CB:UpdateVitals()
    print("  hidden: health warn", v.hp.warn:IsShown(), v.hp.warn:GetAlpha(), "mana warn", v.mp.warn:GetAlpha())
    assert(v.hp.warn:IsShown() and v.hp.warn:GetAlpha() == 1 and v.mp.warn:GetAlpha() == 0)
    C_CurveUtil = nil; UnitHealthPercent = nil; UnitPowerPercent = nil
    CB:UpdateVitals(); assert(not v.hp.warn:IsShown(), "no curve: no warning, no error")
    issecretvalue = nil; H, P = 100, 100
  end)
  step("dead: no warnings; off: hidden", function()
    local v, dead = CB.vit, UnitIsDeadOrGhost
    H = 0; UnitIsDeadOrGhost = function() return true end
    CB:UpdateVitals(); assert(v:IsShown() and not v.hp.warn:IsShown())
    UnitIsDeadOrGhost = dead; H = 100
    CB.SetVitalsOn(false); assert(not v:IsShown() and CB:Off().vitals == true)
    CB.SetVitalsOn(true); assert(v:IsShown())
  end)
  step("settings and test", function()
    R.Hub.pages.procs = nil; R.Hub:Open("procs")
    CB.db.vitalsSize = 80; CB:PlaceVitals(); assert(CB.vit.hp:GetHeight() == 80)
    CB.db.vitalsSize = 56; CB:PlaceVitals()
    CB:TestVitals(); assert(CB.vit.testing and CB.vit.mp.label:GetText() == "Life Tap" and CB.vit.hp.warn:IsShown())
    CB.vit.testing = nil
  end)
  CB.vit:Hide(); CB.vit = nil
  UnitHealth, UnitHealthMax, UnitPower, UnitPowerMax = oUH, oUHM, oUP, oUPM
  PCLASS = "MAGE"
end
print("---- PROCS: mage ----")
CB.db.brackets = false -- these check the icons; brackets are tested below
step("other spell glow", function() FIRE("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 133); local c = CB.frame.icons[1]; print("  proc icon:", c and c:IsShown(), c and c.name:GetText())
  assert(c and c:IsShown())
  FIRE("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 133); print("  after hide:", c:IsShown()); assert(not c:IsShown()) end)
step("Clearcasting buff shows (it has no glow)", function()
  PAURAS["Clearcasting"] = GetTime() + 15
  FIRE("UNIT_AURA", "player")
  local c = CB.frame.icons[1]; print("  icon:", c and c:IsShown(), c and c.name:GetText())
  assert(c and c:IsShown() and c.name:GetText() == "Clearcasting")
  PAURAS["Clearcasting"] = nil; FIRE("UNIT_AURA", "player"); assert(not c:IsShown())
end)
step("Pyroblast glow is Hot Streak, once even with the buff too", function()
  SPELLS["Pyroblast"] = { 11366, 135808 }
  FIRE("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 11366)
  PAURAS["Hot Streak"] = GetTime() + 10; FIRE("UNIT_AURA", "player")
  local shown = 0; for _, c in ipairs(CB.frame.icons) do if c:IsShown() then shown = shown + 1 end end
  print("  shown:", shown, CB.frame.icons[1].name:GetText())
  assert(shown == 1 and CB.frame.icons[1].name:GetText() == "Heating Up")
  FIRE("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 11366); assert(CB.frame.icons[1]:IsShown(), "buff still up")
  PAURAS["Hot Streak"] = nil; FIRE("UNIT_AURA", "player"); assert(not CB.frame.icons[1]:IsShown())
end)
step("a proc turned off doesn't show", function()
  CB:Off().clearcasting = true
  PAURAS["Clearcasting"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  local c = CB.frame.icons[1]; assert(not (c and c:IsShown()))
  CB:Off().clearcasting = nil; PAURAS["Clearcasting"] = nil; FIRE("UNIT_AURA", "player")
end)
step("hidden buff details still count", function()
  issecretvalue = function(v) return v == "SECRET" end
  local get = C_UnitAuras.GetAuraDataBySpellName
  C_UnitAuras.GetAuraDataBySpellName = function(u, n) if n == "Missile Barrage" then return { name = "SECRET", expirationTime = "SECRET" } end end
  FIRE("UNIT_AURA", "player")
  local c = CB.frame.icons[1]; print("  secret buff:", c and c:IsShown(), c and c.name:GetText())
  assert(c and c:IsShown() and c.name:GetText() == "Missile Barrage")
  C_UnitAuras.GetAuraDataBySpellName = get; issecretvalue = nil; FIRE("UNIT_AURA", "player")
end)
print("---- PROCS: brackets ----")
CB.db.brackets = true
local function side(s) local b = CB.holder.sides[s]; return b:IsShown() and b.a and b.a.name or nil end
local function icons() local n = 0; for _, c in ipairs(CB.frame.icons) do if c:IsShown() then n = n + 1 end end; return n end
step("Clearcasting lights the right bracket, no icon", function()
  PAURAS["Clearcasting"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  print("  left:", side("left"), "right:", side("right"), "icons:", icons())
  assert(side("right") == "Clearcasting" and not side("left") and icons() == 0)
end)
step("Missile Barrage takes the left", function()
  PAURAS["Missile Barrage"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  print("  left:", side("left"), "right:", side("right"), "icons:", icons())
  assert(side("left") == "Missile Barrage" and side("right") == "Clearcasting")
end)
step("a third proc with both sides taken goes on the top arc; a fourth is an icon", function()
  SPELLS["Pyroblast"] = { 11366, 135808 }
  FIRE("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 11366)
  print("  left:", side("left"), "right:", side("right"), "top:", side("top"), "icons:", icons())
  assert(icons() == 0 and side("left") and side("right") and side("top") == "Heating Up")
  -- the top arc lies down: wider than tall, spark on the art's curve inside it
  local tb = CB.holder.sides.top
  CB:TickBrackets()
  print("  top size:", tb:GetWidth(), tb:GetHeight(), "spark:", tb.sparkX, tb.sparkY)
  assert(tb:GetWidth() > tb:GetHeight() and tb.sparkX > 0 and tb.sparkX <= tb:GetWidth() and tb.sparkY > 0 and tb.sparkY < tb:GetHeight())
  PAURAS["Fingers of Frost"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  print("  fourth:", icons(), CB.frame.icons[1].name:GetText())
  assert(icons() == 1)
  PAURAS["Fingers of Frost"] = nil
  FIRE("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 11366)
  PAURAS["Missile Barrage"] = nil; PAURAS["Clearcasting"] = nil; FIRE("UNIT_AURA", "player")
  assert(not side("left") and not side("right") and not side("top") and icons() == 0)
end)
step("home side taken: uses the other side", function()
  PAURAS["Hot Streak"] = GetTime() + 10; FIRE("UNIT_AURA", "player")
  PAURAS["Missile Barrage"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  print("  left:", side("left"), "right:", side("right"))
  assert(side("left") and side("right") and side("left") ~= side("right"))
  PAURAS["Hot Streak"] = nil; PAURAS["Missile Barrage"] = nil; FIRE("UNIT_AURA", "player")
end)
step("burn down and charges", function()
  local now = GetTime()
  local f1 = CB.BracketFill({ exp = now + 5, dur = 10 }, now)
  local f2, l2 = CB.BracketFill({ max = 2, stacks = 1, exp = now + 5, dur = 10 }, now)
  local f3 = CB.BracketFill({}, now)
  print("  half time:", f1, "1 of 2:", f2, l2, "no info:", f3)
  assert(math.abs(f1 - 0.5) < 0.01 and f2 == 0.5 and l2 == "1 of 2" and f3 == 1)
end)
step("brackets off: back to icons", function()
  CB.db.brackets = false
  PAURAS["Clearcasting"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  print("  right:", side("right"), "icons:", icons())
  assert(not side("right") and icons() == 1)
  CB.db.brackets = true; PAURAS["Clearcasting"] = nil; FIRE("UNIT_AURA", "player")
end)
step("test alert with brackets", function() CB:Test(); print("  left:", side("left"), "right:", side("right"), "icons:", icons()); assert(side("left") and side("right")) end)
step("brackets moved out on upgrade", function()
  CB.db.bracketLayout = nil; CB.db.bracketGap = 70; CB.db.bracketSize = 300
  CB:Migrate(); print("  gap", CB.db.bracketGap, "size", CB.db.bracketSize); assert(CB.db.bracketGap == 220 and CB.db.bracketSize == 460)
  CB.db.bracketGap = 150; CB:Migrate(); assert(CB.db.bracketGap == 150, "only once")
end)
step("Arcane Blast stacks show as pips", function()
  CB.counterTest = nil -- the test alert above leaves its demo counter up until its timer
  local get = C_UnitAuras.GetAuraDataBySpellName
  local stacks = 3
  C_UnitAuras.GetAuraDataBySpellName = function(u, n, f) if n == "Arcane Blast" and f == "HARMFUL" then return { name = n, applications = stacks } end end
  FIRE("UNIT_AURA", "player")
  local c = CB.counter
  local lit = 0; for i = 1, 4 do if c.pips[i]:IsShown() and c.pips[i].lit:IsShown() then lit = lit + 1 end end
  print("  counter shown:", c:IsShown(), "lit:", lit)
  assert(c:IsShown() and lit == 3)
  stacks = 0; FIRE("UNIT_AURA", "player"); assert(not c:IsShown(), "gone at 0")
  stacks = 2; CB:Off().abstacks = true; FIRE("UNIT_AURA", "player"); assert(not c:IsShown(), "turned off")
  CB:Off().abstacks = nil
  C_UnitAuras.GetAuraDataBySpellName = get; FIRE("UNIT_AURA", "player"); assert(not c:IsShown())
end)
step("bracket animation runs: arrive, burn, charge burst, leave", function()
  local b = CB.holder.sides.left
  CB.db.brackets = true
  CB.active = {}; CB:Layout() -- clear the test alert's entries (its timer never runs here)
  for _, s in pairs(CB.holder.sides) do s:Hide(); s.art, s.leaving = nil, nil end
  PAURAS["Missile Barrage"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  assert(b.a and b.art == "arcane", "on the left")
  local t0 = GetTime
  local now = t0()
  GetTime = function() return now end
  for _, dt in ipairs({ 0.1, 0.4, 1, 5 }) do now = now + dt; CB:TickBrackets() end
  print("  spark at", math.floor(b.sparkX or -1), math.floor(b.sparkY or -1), "glow", b.glow:GetAlpha())
  assert(b.sparkX and b.sparkY and b.sparkY > 0)
  PAURAS["Missile Barrage"] = nil; FIRE("UNIT_AURA", "player")
  assert(b.leaving and not b.a, "leaving")
  now = now + 0.5; CB:TickBrackets()
  print("  after fade: shown", b:IsShown())
  assert(not b:IsShown(), "gone after the fade")
  GetTime = t0
end)
step("every art has a spine and a texture name", function()
  for name, a in pairs(R.ProcArt) do assert(#a.spine == 33 and a.top < a.bottom, name) end
  for _, p in ipairs(CB.classes.MAGE.procs) do assert(R.ProcArt[p.art], p.key) end
  -- every class: art exists, sides valid, keys unique across the class
  local n = 0
  for file, def in pairs(CB.classes) do
    local seen = {}
    for _, list in ipairs({ def.procs or {}, def.minis or {}, def.counters or {} }) do
      for _, p in ipairs(list) do
        assert(not seen[p.key], file .. " duplicate key " .. p.key); seen[p.key] = true
        assert(p.label and (p.auras or p.glow or p.ids), file .. " " .. p.key .. " has nothing to watch")
        if p.art then assert(R.ProcArt[p.art], file .. " " .. p.key .. " art " .. p.art) end
        if p.side then assert(p.side == "left" or p.side == "right" or p.side == "top", p.key) end
        if p.spot then assert(p.spot == "left" or p.spot == "right", p.key) end
        n = n + 1
      end
    end
  end
  print("  classes:", n, "entries")
  assert(CB.classes.WARRIOR and CB.classes.DRUID and CB.classes.SHAMAN and CB.classes.PALADIN)
  -- startOff: off until turned on, and the toggle remembers it
  local fl = CB.classes.WARRIOR.minis[2]
  assert(fl.key == "flurry" and CB.ProcOn(fl) == false)
  CB:Off().flurry = false; assert(CB.ProcOn(fl) == true); CB:Off().flurry = nil
end)
step("Quickening shows as a small reminder above the right bracket", function()
  CB.miniTest = nil
  PAURAS["Quickening"] = GetTime() + 12; FIRE("UNIT_AURA", "player")
  local m = CB.minis and CB.minis[1]
  print("  mini:", m and m:IsShown(), m and m.name:GetText())
  assert(m and m:IsShown() and m.name:GetText() == "Quickening")
  CB:TickMinis(); print("  time:", m.time:GetText())
  PAURAS["Quickening"] = nil; FIRE("UNIT_AURA", "player")
  assert(not m:IsShown(), "gone with the buff")
  CB:Off().quickening = true; PAURAS["Quickening"] = GetTime() + 12; FIRE("UNIT_AURA", "player")
  assert(not m:IsShown(), "turned off")
  CB:Off().quickening = nil; PAURAS["Quickening"] = nil; FIRE("UNIT_AURA", "player")
end)
step("in combat a hidden read keeps the proc (no flicker); leaving combat puts it right", function()
  CB.counterTest = nil; CB.miniTest = nil
  PAURAS["Clearcasting"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  assert(CB.active["p:clearcasting"], "seen")
  C_Secrets.ShouldAurasBeSecret = function() return true end
  PAURAS["Clearcasting"] = nil
  for _ = 1, 3 do FIRE("UNIT_AURA", "player") end
  print("  held:", CB.active["p:clearcasting"] ~= nil, "holding", CB.holding, "right:", CB.holder.sides.right.a and CB.holder.sides.right.a.name)
  assert(CB.active["p:clearcasting"] and CB.holding and CB.holder.sides.right.a.name == "Clearcasting")
  C_Secrets.ShouldAurasBeSecret = function() return false end
  FIRE("PLAYER_REGEN_ENABLED")
  assert(not CB.active["p:clearcasting"], "gone once buffs can be read")
end)
step("in combat, the game saying the buff was removed ends it", function()
  local get = C_UnitAuras.GetAuraDataBySpellName
  C_UnitAuras.GetAuraDataBySpellName = function(u, n, f) local a = get(u, n, f); if a then a.auraInstanceID = 77 end; return a end
  PAURAS["Clearcasting"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  assert(CB.active["p:clearcasting"].auraID == 77)
  C_Secrets.ShouldAurasBeSecret = function() return true end
  PAURAS["Clearcasting"] = nil
  FIRE("UNIT_AURA", "player", { removedAuraInstanceIDs = { 77 } })
  assert(not CB.active["p:clearcasting"], "removed")
  C_Secrets.ShouldAurasBeSecret = function() return false end
  C_UnitAuras.GetAuraDataBySpellName = get; FIRE("UNIT_AURA", "player")
end)
step("a buff found by name teaches its real spell ID, which works in combat", function()
  CB.db.learned = {}
  local get = C_UnitAuras.GetAuraDataBySpellName
  local byID = C_UnitAuras.GetPlayerAuraBySpellID
  -- Forever's Missile Barrage has its own ID; by name it can only be read out of combat
  C_UnitAuras.GetAuraDataBySpellName = function(u, n, f)
    if C_Secrets.ShouldAurasBeSecret() then return nil end
    local a = get(u, n, f); if a and n == "Missile Barrage" then a.spellId = 999001 end; return a
  end
  C_UnitAuras.GetPlayerAuraBySpellID = function(id) if id == 999001 and PAURAS["Missile Barrage"] then return { spellId = id, expirationTime = "SECRET" } end end
  PAURAS["Missile Barrage"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  print("  learned:", CB.db.learned.barrage and CB.db.learned.barrage[1])
  assert(CB.db.learned.barrage and CB.db.learned.barrage[1] == 999001)
  PAURAS["Missile Barrage"] = nil; C_Secrets.ShouldAurasBeSecret = function() return false end; FIRE("UNIT_AURA", "player")
  assert(not CB.active["p:barrage"])
  -- next one procs mid-combat: found by the learned ID
  C_Secrets.ShouldAurasBeSecret = function() return true end
  PAURAS["Missile Barrage"] = GetTime() + 15; FIRE("UNIT_AURA", "player")
  print("  in combat:", CB.active["p:barrage"] ~= nil)
  assert(CB.active["p:barrage"], "seen in combat by ID")
  assert(table.concat(CB:Why(), "\n"):find("999001"), "proccheck shows it")
  PAURAS["Missile Barrage"] = nil; C_Secrets.ShouldAurasBeSecret = function() return false end
  C_UnitAuras.GetAuraDataBySpellName = get; C_UnitAuras.GetPlayerAuraBySpellID = byID; FIRE("UNIT_AURA", "player")
  CB.db.learned = {}
end)
step("in combat, a proc the game says was added shows even when lookups fail", function()
  CB.trace = true; CB.lastTrace = nil
  local byID = C_UnitAuras.GetPlayerAuraBySpellID
  C_UnitAuras.GetPlayerAuraBySpellID = function() return nil end
  C_Secrets.ShouldAurasBeSecret = function() return true end
  FIRE("UNIT_AURA", "player", { addedAuras = { { spellId = 12536, auraInstanceID = 55, name = "SECRET" } } })
  print("  from added:", CB.active["p:clearcasting"] ~= nil, CB.lastTrace)
  assert(CB.active["p:clearcasting"] and CB.active["p:clearcasting"].auraID == 55)
  assert(CB.lastTrace and CB.lastTrace:find("added 12536"), "trace line")
  FIRE("UNIT_AURA", "player", { removedAuraInstanceIDs = { 55 } })
  assert(not CB.active["p:clearcasting"], "removed again")
  C_Secrets.ShouldAurasBeSecret = function() return false end
  C_UnitAuras.GetPlayerAuraBySpellID = byID; CB.trace = false
  SlashCmdList.ROZZAUI("proctrace"); assert(CB.trace); SlashCmdList.ROZZAUI("proctrace"); assert(not CB.trace)
end)
step("in combat, a spell turning free shows its proc (Clearcasting, Missile Barrage)", function()
  CB.db.costly = {}; CB.costState = {}
  SPELLS["Arcane Blast"] = { 30451, 135735 }; SPELLS["Arcane Missiles"] = { 5143, 136096 }
  KNOWN[30451] = true; KNOWN[5143] = true
  local COST = { ["Arcane Blast"] = 120, ["Arcane Missiles"] = 150 }
  C_Spell.GetSpellPowerCost = function(s) local c = COST[s]; if c then return { { type = 0, name = "MANA", cost = c } } end end
  CB:ScanCosts()
  assert(CB.db.costly["Arcane Blast"] and CB.db.costly["Arcane Missiles"], "learns they cost mana")
  C_Secrets.ShouldAurasBeSecret = function() return true end
  COST["Arcane Missiles"] = 0; CB:ScanCosts()
  print("  barrage by cost:", CB.active["p:barrage"] ~= nil, "clearcasting:", CB.active["p:clearcasting"] ~= nil)
  assert(CB.active["p:barrage"] and not CB.active["p:clearcasting"])
  COST["Arcane Missiles"] = 150; CB:ScanCosts(); assert(not CB.active["p:barrage"], "used")
  COST["Arcane Blast"] = 0; COST["Arcane Missiles"] = 0; CB:ScanCosts()
  assert(CB.active["p:clearcasting"] and not CB.active["p:barrage"], "all free = Clearcasting, not Barrage")
  COST["Arcane Blast"] = 120; COST["Arcane Missiles"] = 150; CB:ScanCosts()
  assert(not CB.active["p:clearcasting"])
  -- hidden costs: no change, and the trace says so
  C_Spell.GetSpellPowerCost = function() return "SECRET" end
  issecretvalue = function(v) return v == "SECRET" end
  CB.trace = true; CB.lastTrace = nil; FIRE("UNIT_AURA", "player")
  print("  trace:", CB.lastTrace)
  assert(CB.lastTrace:find("Arcane Missiles costs hidden"))
  CB.trace = false; issecretvalue = nil; C_Spell.GetSpellPowerCost = nil
  C_Secrets.ShouldAurasBeSecret = function() return false end; FIRE("UNIT_AURA", "player")
end)
step("Heating Up from Pyroblast casting faster than Fireball; haste doesn't count", function()
  CB.db.castBase = {}; CB.costState = {}
  SPELLS["Pyroblast"] = { 11366, 135808 }; SPELLS["Fireball"] = { 133, 135812 }; KNOWN[11366] = true; KNOWN[133] = true
  local CT = { Pyroblast = 6000, Fireball = 3500 }
  local gsi = C_Spell.GetSpellInfo
  C_Spell.GetSpellInfo = function(s) local i = gsi(s); if i and CT[i.name] then i.castTime = CT[i.name] end; return i end
  CB:ScanCosts(); assert(not CB.active["p:hotstreak"], "usual speed")
  CT.Pyroblast, CT.Fireball = 4800, 2800; CB:ScanCosts(); assert(not CB.active["p:hotstreak"], "haste: both faster")
  C_Secrets.ShouldAurasBeSecret = function() return true end
  CT.Pyroblast, CT.Fireball = 4500, 3500; CB:ScanCosts()
  local a = CB.active["p:hotstreak"]
  print("  heating up:", a ~= nil, a and a.stacks)
  assert(a and a.stacks == 1)
  CT.Pyroblast = 1500; CB:ScanCosts(); assert(CB.active["p:hotstreak"].stacks == 3, "three stacks")
  CT.Pyroblast = 0; CB:ScanCosts(); assert(CB.active["p:hotstreak"].stacks == 3, "instant = full")
  CT.Pyroblast = 6000; CB:ScanCosts(); assert(not CB.active["p:hotstreak"], "used")
  C_Spell.GetSpellInfo = gsi; C_Secrets.ShouldAurasBeSecret = function() return false end
end)
step("Clearcasting needs every spell free; one freed spell is another proc", function()
  CB.db.costly = {}; CB.costState = {}
  SPELLS["Arcane Blast"] = { 30451, 135735 }; SPELLS["Frostbolt"] = { 116, 135846 }; KNOWN[30451] = true; KNOWN[116] = true
  local COST = { ["Arcane Blast"] = 120, Frostbolt = 65 }
  C_Spell.GetSpellPowerCost = function(s) local c = COST[s]; if c then return { { type = 0, cost = c } } end end
  CB:ScanCosts()
  COST.Frostbolt = 0; CB:ScanCosts(); assert(not CB.active["p:clearcasting"], "only one free")
  COST["Arcane Blast"] = 0; CB:ScanCosts(); assert(CB.active["p:clearcasting"], "all free")
  COST["Arcane Blast"] = 120; COST.Frostbolt = 65; CB:ScanCosts(); assert(not CB.active["p:clearcasting"])
  C_Spell.GetSpellPowerCost = nil
end)
step("proc on/off is per character, starting from the old account setting", function()
  local saved = R.char.procs
  CB.db.off = { fof = true }; R.char.procs = nil
  local fof = CB:MyClass().procs[3]
  assert(fof.key == "fof" and not CB.ProcOn(fof), "first load copies the account setting")
  CB:Off().fof = nil -- back on for this character
  local first = R.char.procs
  R.char.procs = nil -- another character
  assert(not CB.ProcOn(fof), "the other character keeps its own")
  assert(first.off.fof == nil)
  R.char.procs = saved; CB.db.off = {}
end)
step("the Cooldown Manager shows procs and reminders in combat", function()
  CB.cdmState = {}; CB.miniTest = nil; CB.mstate = {}
  local fof = { cooldownInfo = { spellID = 44544 } }
  SPELLS["Quickening"] = { 777001, 134400 }
  local quick = { cooldownInfo = { spellID = 777001 } }
  BuffIconCooldownViewer = { IsVisible = function() return true end, GetChildren = function() return fof, quick end }
  CB:ScanCDM(); assert(not CB.active["p:fof"], "tracked, not up")
  assert(CB.cdmState.fof == false)
  C_Secrets.ShouldAurasBeSecret = function() return true end
  fof.auraInstanceID = "SECRET"; quick.auraInstanceID = "SECRET"
  CB:ScanCDM()
  local m = CB.minis and CB.minis[1]
  print("  cdm fof:", CB.active["p:fof"] ~= nil, "quickening:", m and m:IsShown(), m and m.name:GetText())
  assert(CB.active["p:fof"] and CB.active["p:fof"].cdm)
  assert(m and m:IsShown() and m.name:GetText() == "Quickening")
  local why = table.concat(CB:Why(), "\n"); print("  " .. why:match("Cooldown Manager[^\n]*"))
  assert(why:find("Cooldown Manager: on") and why:find("Fingers of Frost"))
  fof.auraInstanceID = nil; quick.auraInstanceID = nil
  CB:ScanCDM(); FIRE("UNIT_AURA", "player")
  assert(not CB.active["p:fof"], "gone when the icon empties")
  assert(not m:IsShown(), "reminder gone too")
  BuffIconCooldownViewer = { IsVisible = function() return false end, GetChildren = function() return fof end }
  fof.auraInstanceID = "SECRET"; CB:ScanCDM(); assert(not CB.active["p:fof"], "a hidden row isn't trusted")
  BuffIconCooldownViewer = nil; C_Secrets.ShouldAurasBeSecret = function() return false end; CB:ScanCDM(); FIRE("UNIT_AURA", "player")
end)
step("Arcane Blast stacks from its mana cost in combat, 18s from the first", function()
  CB.counterTest = nil; CB.cstate = {}; CB.costBase = {}
  SPELLS["Arcane Blast"] = { 30451, 135735 }; SPELLS["Frostbolt"] = { 116, 135846 }; KNOWN[30451] = true; KNOWN[116] = true
  local COST = { ["Arcane Blast"] = 95, Frostbolt = 65 }
  C_Spell.GetSpellPowerCost = function(s) local c = COST[s]; if c then return { { type = 0, cost = c } } end end
  CB:ScanCounters() -- out of combat, no debuff: learns the usual cost
  C_Secrets.ShouldAurasBeSecret = function() return true end
  local c = CB.counter
  COST["Arcane Blast"] = 190; CB:ScanCounters()
  print("  1 stack:", c:IsShown(), c.last, "time", c.time:GetText())
  assert(c:IsShown() and c.last == 1 and c.time:GetText() == "18")
  local exp1 = c.exp
  COST["Arcane Blast"] = 380; CB:ScanCounters(); assert(c.last == 3 and c.exp == exp1, "3 stacks, time from the first")
  FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 30451); assert(c.last == 3, "casts aren't counted while the cost says")
  -- Arcane Power: every cost up 30%, stacks unchanged
  COST["Arcane Blast"] = 380 * 1.3; COST.Frostbolt = 65 * 1.3; CB:ScanCounters(); assert(c.last == 3, "Arcane Power cancels out")
  COST["Arcane Blast"] = 95; COST.Frostbolt = 65; CB:ScanCounters(); assert(not c:IsShown(), "gone")
  C_Spell.GetSpellPowerCost = nil; C_Secrets.ShouldAurasBeSecret = function() return false end; CB.cstate = {}; CB:ScanCounters()
end)
step("a buff event checks costs straight away (no waiting for the poll)", function()
  CB.db.costly = { ["Arcane Missiles"] = true }; CB.costState = {}
  SPELLS["Arcane Missiles"] = { 5143, 136096 }; KNOWN[5143] = true
  local COST = { ["Arcane Missiles"] = 0 }
  C_Spell.GetSpellPowerCost = function(s) local c = COST[s]; if c then return { { type = 0, cost = c } } end end
  C_Secrets.ShouldAurasBeSecret = function() return true end
  FIRE("UNIT_AURA", "player")
  assert(CB.active["p:barrage"] and CB.active["p:barrage"].cost, "shown on the event")
  local b = CB.active["p:barrage"]
  print("  barrage timer:", b.dur, b.exp and math.floor(b.exp - GetTime() + 0.5))
  assert(b.dur and b.exp and b.exp > GetTime(), "a timer even with the buff hidden")
  COST["Arcane Missiles"] = 150; FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 5143)
  assert(not CB.active["p:barrage"], "gone as soon as it's cast")
  C_Spell.GetSpellPowerCost = nil; C_Secrets.ShouldAurasBeSecret = function() return false end; FIRE("UNIT_AURA", "player")
end)
step("the game's proc overlay shows a proc by spell ID", function()
  FIRE("SPELL_ACTIVATION_OVERLAY_SHOW", 44401)
  assert(CB.active["p:barrage"] and CB.active["p:barrage"].overlay)
  FIRE("SPELL_ACTIVATION_OVERLAY_HIDE", 44401)
  assert(not CB.active["p:barrage"])
end)
step("Arcane Blast pips count casts in combat", function()
  CB.counterTest = nil; CB.cstate = {}
  SPELLS["Arcane Blast"] = { 30451, 135735 }; SPELLS["Arcane Missiles"] = { 5143, 136096 }
  C_Secrets.ShouldAurasBeSecret = function() return true end
  for _ = 1, 3 do FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 30451) end
  local c = CB.counter
  print("  pips after 3 casts:", c:IsShown(), c.last, "time", c.time:GetText(), "bar", c.bar:IsShown())
  assert(c:IsShown() and c.last == 3)
  assert(c.time:GetText() == "18" and c.bar:IsShown(), "countdown: 18s from the first stack")
  for _ = 1, 3 do FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 30451) end
  assert(c.last == 4, "caps at 4")
  FIRE("UNIT_AURA", "player"); assert(c:IsShown() and c.last == 4, "a hidden read keeps the count")
  FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 5143)
  assert(not c:IsShown(), "Arcane Missiles uses them")
  C_Secrets.ShouldAurasBeSecret = function() return false end
  FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 30451)
  assert(not c:IsShown(), "out of combat only real reads count")
end)
step("proccheck", function() SlashCmdList.ROZZAUI("proccheck"); local o = CB:Why(); assert(#o >= 8) end)
step("mage procs page", function() R.Hub.pages.procs = nil; R.Hub:Open("procs") end)
step("class with nothing listed: page", function() PCLASS = "PALADIN"; R.Hub.pages.procs = nil; R.Hub:Open("procs"); PCLASS = "MAGE" end)
step("page", function() R.Hub.pages.buffs = nil; R.Hub:Open("buffs") end)
step("other class page", function() PCLASS = "PALADIN"; R.Hub.pages.buffs = nil; R.Hub:Open("buffs"); PCLASS = "MAGE" end)

print("---- CONSUMABLES ----")
ITEMS[80] = { "Smoked Desert Dumplings", 50, 20 }; CLASS[80] = { 0, 5, "" }; ITEMSPELL[80] = "Food"
ITEMS[81] = { "Elixir of Fortitude", 30, 5 }; CLASS[81] = { 0, 2, "" }; ITEMSPELL[81] = "Elixir of Fortitude"
ITEMS[82] = { "Dense Sharpening Stone", 10, 20 }; CLASS[82] = { 0, 6, "" }; ITEMSPELL[82] = "Sharpen Blade V"
setbag = setbag
INV[2] = { size = 8, [1] = { id = 80, count = 6, q = 1 }, [2] = { id = 81, count = 2, q = 1 }, [3] = { id = 82, count = 9, q = 1 } }
PAURAS = { ["Arcane Intellect"] = GetTime() + 1700, ["Ice Armor"] = GetTime() + 1700 }
step("bag consumables", function()
  local l = BU:BagConsumables("food"); local t = {}
  for _, e in ipairs(l) do table.insert(t, P.Name(e.id) .. "=" .. e.kind .. "x" .. e.count) end
  print("  ", table.concat(t, ", "))
end)
BU.db.cons = { food = 80, elixir1 = 81, mh = 82 }
step("wheel off for consumables", function() BU.db.wheel = true; BU:Update(); print("  wheel bind with food due:", BINDS.MOUSEWHEELUP); assert(not BINDS.MOUSEWHEELUP); BU.db.wheel = false end)
step("next = food", function() local n = BU:Next(); print("  next:", n and n.spell, n and n.item); assert(n.item == 80); BU:Update(); print("  btn", BU.btn:GetAttribute("type"), BU.btn:GetAttribute("item"), BU.btn.sub:GetText()) end)
PAURAS["Well Fed"] = GetTime() + 900
step("next = elixir (count low)", function() BU:Update(); print("  btn", BU.btn:GetAttribute("item"), BU.btn.sub:GetText()) end)
step("learn real buff", function()
  BU:WatchUse(BU.btn.cur)
  FIRE("UNIT_AURA", "player", { isFullUpdate = false, addedAuras = { { isHelpful = true, name = "Health II", duration = 3600 } } })
  print("  learned:", BU.db.auraFor[81])
  PAURAS["Health II"] = GetTime() + 3600
end)
do
  local byIndex, had, bq = C_UnitAuras.GetAuraDataByIndex, PAURAS, BU.breathQuiet
  local dur = { ["Clearcasting"] = 15 }
  C_UnitAuras.GetAuraDataByIndex = function(_, i)
    local t = {}; for n in pairs(PAURAS) do t[#t + 1] = n end; table.sort(t)
    return t[i] and { name = t[i], duration = dur[t[i]] or 1800, expirationTime = PAURAS[t[i]] }
  end
  local function offered() local n = BU:Next(); return n and n.item == 81 end
  local function start()
    BU.breathQuiet = false; BU.used, BU.bounced, BU.learn, R.char.refused = nil, nil, nil, nil
    PAURAS = { ["Arcane Intellect"] = GetTime() + 1700, ["Ice Armor"] = GetTime() + 1700, ["Well Fed"] = GetTime() + 900, ["Clearcasting"] = GetTime() + 15 }
    BU:Update(); assert(offered())
  end
  local NO = "A more powerful spell is already active"
  step("elixir refused: waits for a buff to end", function()
    start(); BU:WatchUse(BU.btn.cur); FIRE("UI_ERROR_MESSAGE", 50, NO); assert(not offered())
    assert(not BU.learn and #R.char.refused[81].names == 3)
    PAURAS["Clearcasting"] = nil; assert(not offered(), "a proc ending changes nothing")
    BU.breathQuiet = true; PAURAS["Arcane Intellect"] = nil; assert(not offered(), "loading screen"); BU.breathQuiet = false
    PAURAS["Arcane Intellect"] = GetTime() + 1700; assert(not offered())
    PAURAS["Arcane Intellect"] = nil; PAURAS["Arcane Intellect Rank"] = 1; assert(BU:NextConsumable(180).item == 81)
    assert(not R.char.refused[81])
  end)
  step("elixir refused: error before the click is handled", function()
    start(); FIRE("UI_ERROR_MESSAGE", 50, NO); assert(offered()); BU:WatchUse(BU.btn.cur); assert(not offered())
  end)
  step("elixir: other errors, other clicks", function()
    start(); BU:WatchUse(BU.btn.cur); FIRE("UI_ERROR_MESSAGE", 50, "Item is not ready yet."); assert(offered())
    BU:WatchUse({ spell = "Ice Armor" }); FIRE("UI_ERROR_MESSAGE", 50, NO); assert(offered(), "a spell was refused, not the elixir")
  end)
  C_UnitAuras.GetAuraDataByIndex, PAURAS, BU.breathQuiet = byIndex, had, bq
  BU.used, BU.bounced, BU.learn, R.char.refused = nil, nil, nil, nil
end
step("next = weapon stone", function() BU:Update(); print("  btn", BU.btn:GetAttribute("item"), "slot", BU.btn:GetAttribute("target-slot")) end)
step("instances only", function() BU.db.consInstances = true; BU:Update(); print("  type", BU.btn:GetAttribute("type")); BU.db.consInstances = false end)
step("page with consumables", function() R.Hub.pages.buffs = nil; R.Hub:Open("buffs") end)
step("picker", function() local anchor = UIParent; BU:Picker(anchor, BU.CONS[1], function(id) print("  picked", id) end); print("  picker rows", #BU:BagConsumables("food")) end)

print("---- FINDER ----")
local FI = R.modules.finder
local function body() return (FI.body or ""):gsub("\n", " | ") end
step("one name", function() FI:SetShown(true); FI.box:SetText("Nightbane"); FI.box:GetScript("OnEnterPressed")(FI.box)
  print("  macro:", body()); print("  status:", FI.bar.status:GetText()) end)
step("hand over", function() FI:HandOver(); ACTIONS[20] = { "macro", CURSOR_MACRO }; FI:ShowNext(); print("  status:", FI.bar.status:GetText()) end)
step("press x2 same name", function() UseAction(20); print("  macro:", body()); UseAction(20); print("  macro:", body()) end)
step("three names cycle", function() SlashCmdList.ROZZAUIFIND("Defias Bandit, Kobold Miner, Murloc")
  for i = 1, 4 do print("  macro:", body()); UseAction(20) end end)
step("alert: one chime per match, none for your target", function()
  local chimes, savedPS, savedUIU = 0, PlaySound, UnitIsUnit
  PlaySound = function() chimes = chimes + 1 end
  local tgt
  UnitIsUnit = function(a, b) if b == "target" and a == tgt then return true end return a == b end
  FI.alerted = {}; FI.db.alert = true
  NPLATES = { nameplate1 = { name = "Murloc", guid = "Creature-1" } }
  FI:CheckPlates(); FI:CheckPlates()
  NPLATES = {}; FI:CheckPlates()                                        -- nameplate goes...
  NPLATES = { nameplate1 = { name = "Murloc", guid = "Creature-1" } }; FI:CheckPlates() -- ...and comes back
  print("  chimes for one murloc, plate flickering:", chimes); assert(chimes == 1)
  tgt = "nameplate2"
  NPLATES = { nameplate2 = { name = "Kobold Miner", guid = "Creature-2" } }; FI:CheckPlates()
  print("  chimes after your own target's plate shows:", chimes); assert(chimes == 1)
  NPLATES = {}; PlaySound, UnitIsUnit = savedPS, savedUIU
end)
step("page", function() R.Hub.pages.finder = nil; R.Hub:Open("finder") end)

print("---- FLIGHT ----")
step("flight timer: learns a route, then counts down", function()
  local FL = R.modules.flight
  local now = 5000
  FL.Now = function() return now end
  local function fly(secs)
    TAXI = { { "Tarren Mill, Hillsbrad", "CURRENT" }, { "Southshore, Hillsbrad", "REACHABLE" } }
    TakeTaxiNode(2)
    ONTAXI = true; now = now + 2; FL:Tick()                      -- wheels up
    now = now + 30; FL:Tick()
    local shown = FL.bar and FL.bar:IsShown()
    local t, note = FL.bar.time:GetText(), FL.bar.note:GetText()
    now = now + secs - 30; ONTAXI = false; FL:Tick()            -- landed
    return shown, t, note
  end
  local shown, t, note = fly(75)
  print("  first flight, 30s in:", shown, t, "|", (note:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  assert(shown and t == "0:30", "first time counts up")
  print("  learned:", FL:Known("Tarren Mill, Hillsbrad", "Southshore, Hillsbrad"))
  assert(FL:Known("Tarren Mill, Hillsbrad", "Southshore, Hillsbrad") == 75)
  shown, t = fly(75)
  print("  second flight, 30s in:", t, "bar hidden after landing:", not FL.bar:IsShown())
  assert(t == "0:45" and not FL.bar:IsShown() and R.char.flight == nil)
  -- picked a destination but never took off: forgotten
  TAXI = { { "Tarren Mill, Hillsbrad", "CURRENT" }, { "Undercity", "REACHABLE" } }
  TakeTaxiNode(2); now = now + 20; FL:Tick()
  assert(R.char.flight == nil)
  FL.Now = function() return time() end; TAXI = {}
end)
step("link: two ROZZAuis in a group", function()
  local L, FL, N, ST = R.modules.link, R.modules.flight, R.modules.nodes, R.Strip
  local gt, grp, cnt, ex, guid, con, ci, xp, xm, me, rnd, nodes, ft, pr = GetTime, IsInGroup, GetNumGroupMembers, UnitExists, UnitGUID, UnitIsConnected, C_ChatInfo, UnitXP, UnitXPMax, UnitName, IsInRaid, N.db.nodes, R.db.flightTimes, R.Print
  local now, grouped, partner, said, SENT, answer = 9000, false, true, {}, {}, 0
  GetTime = function() return now end
  R.Print = function(_, s) said[#said + 1] = s end
  IsInRaid = function() return false end
  IsInGroup = function(c) return c == nil and grouped end
  GetNumGroupMembers = function() return grouped and 2 or 0 end
  UnitExists = function(u) return u == "player" or (u == "party1" and grouped and partner) end
  UnitGUID = function(u) return u == "party1" and "Player-6923-0B0B" or "Player-6797-0ABC" end
  UnitIsConnected = function() return true end
  UnitXP = function() return 437 end; UnitXPMax = function() return 1000 end
  C_ChatInfo = { SendAddonMessage = function(p, m, c) if answer == 0 then SENT[#SENT + 1] = m; assert(#m <= 255 and c == "PARTY" and p == "ROZZAui") end return answer end }
  local function pump(n) for _ = 1, n or 1 do now = now + 1.1; L:Pump() end end
  local function hear(m, c) FIRE("CHAT_MSG_ADDON", "ROZZAui", m, c or "PARTY", "Bob") end
  local function plain(s) return s and (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  local function strip() L:Draw(); local b = L.bar; if not (b and b:IsShown()) then return false end return plain(b.text:GetText()), b end
  local uac, fighting = UnitAffectingCombat, false
  UnitAffectingCombat = function() return fighting end
  L.fight, L.sent = false, nil
  N.db.nodes = { [1429] = { { x = 0.42, y = 0.61, name = "Peacebloom", kind = "herb", count = 3, last = 1 } } }
  for i = 1, 60 do table.insert(N.db.nodes[1429], { x = i / 100, y = 0.1, name = "Copper Vein", kind = "ore", count = 1, last = 1 }) end
  R.db.flightTimes = { ["Tarren Mill, Hillsbrad > Southshore, Hillsbrad"] = { secs = 75, at = 5 } }
  L.db.got, L.peers, L.queue, L.linked, L.size = {}, {}, {}, {}, 0
  local id = L:Id()
  pump(3); assert(#SENT == 0 and strip() == false, "alone: silent, no slot")
  -- join: a hello by itself, and only one
  grouped = true; FIRE("GROUP_ROSTER_UPDATE"); FIRE("GROUP_ROSTER_UPDATE"); pump(3)
  print("  hello:", SENT[1]); assert(#SENT == 1 and SENT[1]:find("^S~" .. id .. "~1~") and SENT[1]:find("~43~"), "hello with 43%")
  hear(SENT[1]); assert(not next(L.peers), "our own echo is ignored")
  hear("S~b0b0b0b0~0~Player-6923-0B0B~Bob Stone~MAGE~32~43~~~~", "WHISPER"); assert(not next(L.peers), "whispers are ignored")
  hear("S~b0b0b0b0~0~Player-6923-0B0B~Bob Stone~MAGE~32~43~~~~")
  local a, cell = strip(); print("  strip:", a, "| chat:", plain(said[1])); assert(a == "Bob 43%" and cell:IsShown())
  local thin = cell.wide
  for _, s in ipairs(ST.slots) do assert(s.id ~= "link", "not on the main bar") end
  pump(2); assert(SENT[2]:find("^S~" .. id .. "~0~") and SENT[3] == "R~" .. id .. "~b0b0b0b0~0", "answers, then asks for what we lack")
  -- flying: a route nobody knows, then one we know and they don't
  hear("S~b0b0b0b0~0~Player-6923-0B0B~Bob Stone~MAGE~32~43~Undercity, Tirisfal~Tarren Mill, Hillsbrad~10~")
  a = strip(); print("  strip:", a); assert(a == "Bob 43%   flying Undercity to Tarren Mill  ETA: unknown", a)
  local wide = cell.wide; assert(wide > thin)
  hear("S~b0b0b0b0~0~Player-6923-0B0B~Bob Stone~MAGE~32~43~Tarren Mill, Hillsbrad~Southshore, Hillsbrad~10~")
  a = strip(); print("  strip:", a); assert(a:find("ETA: 1:05$"), a)
  now = now + 20; a = strip(); assert(a:find("ETA: 0:45$"), a)
  now = now + 60; a = strip(); assert(a:find("landing$"), a)
  hear("S~b0b0b0b0~0~Player-6923-0B0B~Bob Stone~MAGE~33~2~~~~"); a = strip(); assert(a == "Bob 2%" and cell.wide < wide, "landed, and the slot shrinks")
  -- a fight: red when they say so, or when the game shows it; ours goes over at once
  local function red() L:Draw(); return L.bar.text:GetText():find("|cffff4a3c2%%|r") ~= nil end
  assert(not red()); hear("S~b0b0b0b0~0~Player-6923-0B0B~Bob Stone~MAGE~33~2~~~~~1"); assert(red(), "told")
  hear("S~b0b0b0b0~0~Player-6923-0B0B~Bob Stone~MAGE~33~2~~~~~0"); assert(not red()); fighting = true; assert(red(), "seen"); fighting = false; assert(not red())
  SENT, L.tell, L.said = {}, nil, now; now = now + 2
  FIRE("PLAYER_REGEN_DISABLED"); assert(#SENT == 1 and SENT[1]:find("~1$"), "straight away")
  FIRE("PLAYER_REGEN_ENABLED"); assert(#SENT == 1, "not too fast"); pump(); assert(SENT[2]:find("~0$"))
  -- they ask for ours: everything, in order, in messages that fit
  SENT = {}; hear("R~b0b0b0b0~" .. id .. "~0"); pump(12)
  local data = {}; for _, m in ipairs(SENT) do if m:find("^[TNE]") then data[#data + 1] = m end end
  local last = data[#data]; print("  shared in", #data, "messages, last:", last)
  assert(last:match("^E~%x+~b0b0b0b0~%d+~(%d+)$") == tostring(#data - 1))
  -- the other side: empty saved data, hearing just that
  N.db.nodes, R.db.flightTimes = {}, {}
  L.peers.b0b0b0b0.count = 0
  for _, m in ipairs(data) do hear((m:gsub(id, "TT"):gsub("b0b0b0b0", id):gsub("TT", "b0b0b0b0"))) end
  assert(#N.db.nodes[1429] == 61 and FL:Known("Tarren Mill, Hillsbrad", "Southshore, Hillsbrad") == 75)
  assert(L.db.got.b0b0b0b0 and said[#said]:find("got 1 flight time and 61 herb and ore spots"), said[#said])
  for _, n in ipairs(N.db.nodes[1429]) do if n.kind == "herb" then assert(math.abs(n.x - 0.42) < 0.0002 and n.shared == "Bob Stone") end end
  SENT, L.queue = {}, {}; L:SendAll("b0b0b0b0", 0); assert(#L.queue == 1 and L.queue[1]:find("~0$"), "what they gave us isn't sent back")
  -- some went missing: asked for again, and not taken as complete
  L.queue, L.db.got = {}, {}; hear("E~b0b0b0b0~" .. id .. "~500~4"); assert(L.queue[1]:find("^R~") and not L.db.got.b0b0b0b0)
  -- found while linked goes over at once; a throttled one is kept
  L.queue, L.tell, L.said = {}, nil, now; POSX, POSY = 0.9, 0.9; N:Record("ore", "Tin Vein"); assert(L.queue[1]:find("^N~" .. id .. "~%*~1429~o~Tin Vein~89998999$") or L.queue[1]:find("Tin Vein"), L.queue[1])
  answer = 3; pump(); assert(#L.queue == 1); answer = 11; pump(); assert(#L.queue == 1); answer = 0; pump(); assert(#L.queue == 0)
  -- nonsense does no harm
  for _, m in ipairs({ "", "S", "N~b0b0b0b0~*", "N~b0b0b0b0~*~x~h~A~1", "T~b0b0b0b0~*~a > b~zz", "E~b0b0b0b0~" .. id, "Q~b0b0b0b0~*", "R~cccc~" .. id .. "~0" }) do hear(m) end
  SlashCmdList.ROZZAUI("linkcheck")
  partner = false; pump(); assert(not next(L.peers) and strip() == false, "they left")
  grouped = false; FIRE("GROUP_ROSTER_UPDATE"); assert(#L.queue == 0)
  POSX, POSY = nil, nil; UnitAffectingCombat = uac
  GetTime, IsInGroup, GetNumGroupMembers, UnitExists, UnitGUID, UnitIsConnected, C_ChatInfo, UnitXP, UnitXPMax, UnitName, IsInRaid, N.db.nodes, R.db.flightTimes, R.Print = gt, grp, cnt, ex, guid, con, ci, xp, xm, me, rnd, nodes, ft, pr
end)
-- Real messages from released versions: add new ones, never change these. Link has to
-- understand every version's, and send what the oldest understands
step("link: other versions", function()
  local L, FL, N = R.modules.link, R.modules.flight, R.modules.nodes
  local gt, grp, nodes, ft, pr, here = GetTime, IsInGroup, N.db.nodes, R.db.flightTimes, R.Print, L.Here
  local now = 20000
  GetTime = function() return now end; IsInGroup = function(c) return c == nil end; R.Print = function() end; L.Here = function() return true end
  local id = L:Id()
  local function hear(m) FIRE("CHAT_MSG_ADDON", "ROZZAui", (m:gsub("ME", id)), "PARTY", "Bob") end
  local function fresh() L.peers, L.queue, L.db.got, N.db.nodes, R.db.flightTimes = {}, {}, {}, {}, {} end
  local V210 = { "S~b0b0b0b0~1~Player-6923-0B0B~Bob Stone~MAGE~32~43~Undercity, Tirisfal~Tarren Mill, Hillsbrad~10~95",
    "T~b0b0b0b0~ME~Undercity, Tirisfal > Tarren Mill, Hillsbrad~95", "N~b0b0b0b0~ME~1429~h~Peacebloom~4200610050005000", "E~b0b0b0b0~ME~1798196428~2" }
  local function check(what)
    local p = L.peers.b0b0b0b0
    assert(p and p.xp == 43 and p.level == 32 and p.flight.known == 95, what .. ": status")
    assert(FL:Known("Undercity, Tirisfal", "Tarren Mill, Hillsbrad") == 95 and #N.db.nodes[1429] == 2, what .. ": shared")
    assert(L.db.got.b0b0b0b0 == 1798196428, what .. ": complete")
  end
  fresh(); for _, m in ipairs(V210) do hear(m) end; check("2.1.0")
  assert(not L.peers.b0b0b0b0.fight, "2.1.0 doesn't say if it's in a fight")
  -- a newer one: more fields at the end, and kinds we've never heard of in between
  fresh(); for i, m in ipairs(V210) do hear(m .. (i == 1 and "~1~new~things" or "~new")); hear("Z~b0b0b0b0~ME~something") end; check("newer")
  -- what we send: the first fields as 2.1.0 reads them
  L.ask = nil; local f = {}; for x in (L:Status() .. "~"):gmatch("(.-)~") do f[#f + 1] = x end
  assert(#f >= 12 and f[1] == "S" and f[2] == id and f[3] == "0" and f[4]:find("^Player%-") and tonumber(f[7]), "our status")
  N.db.nodes = { [1429] = { { x = 0.42, y = 0.61, name = "Peacebloom", kind = "herb" } } }; R.db.flightTimes = { ["A > B"] = { secs = 75, at = 5 } }
  L.queue = {}; hear("R~b0b0b0b0~ME~0")
  assert(L.queue[1] == "T~" .. id .. "~b0b0b0b0~A > B~75" and L.queue[2] == "N~" .. id .. "~b0b0b0b0~1429~h~Peacebloom~42006099" and L.queue[3]:find("^E~%x+~b0b0b0b0~%d+~2$"), table.concat(L.queue, " "))
  L.peers, L.queue, L.tell = {}, {}, nil; L:Draw()
  GetTime, IsInGroup, N.db.nodes, R.db.flightTimes, R.Print, L.Here = gt, grp, nodes, ft, pr, here
end)
step("travel time: pin and quest in the info strip", function()
  local TR, ST = R.modules.travel, R.Strip
  local gt, cmap, sup, ql, vec = GetTime, C_Map, C_SuperTrack, C_QuestLog, CreateVector2D
  local now, me, pin, quest, trackPin, stop, onMap, land = 7000, 0, nil, nil, false, nil, {}, 1
  GetTime = function() return now end
  CreateVector2D = function(x, y) return { x = x, y = y } end
  -- a map 1000 yards across; you walk along x
  C_Map = { GetBestMapForUnit = function() return 10 end,
    GetPlayerMapPosition = function() return { x = me / 1000, y = 0 } end,
    HasUserWaypoint = function() return pin ~= nil end,
    GetUserWaypoint = function() return pin and { uiMapID = 10, position = { x = pin / 1000, y = 0 } } end,
    GetWorldPosFromMapPos = function(m, p) return m == 10 and 1 or land, { x = p.x * 1000, y = p.y * 1000 } end }
  C_SuperTrack = { IsSuperTrackingUserWaypoint = function() return trackPin end, GetSuperTrackedQuestID = function() return quest end }
  C_QuestLog = { GetNextWaypoint = function() if stop then return 11, stop / 1000, 0 end end,
    GetQuestsOnMap = function() return onMap end, GetDistanceSqToQuest = function() return 250000, true end,
    GetTitleForQuestID = function() return "The Missing Diplomat" end }
  local cell, idx
  for i, s in ipairs(ST.slots) do if s.id == "travel" then cell, idx = ST.cells[i], i end end
  assert(cell, "has a slot")
  local function go(secs, speed)
    for _ = 1, secs do now = now + 1; me = me + speed; ST:Update() end
    return cell.shown and (cell.shown:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
  end
  local a = go(2, 7); assert(a == false and not cell:IsShown() and not ST.seps[idx]:IsShown(), "nothing tracked, no slot")
  local thin = ST.frame:GetWidth()
  me, pin, trackPin = 0, 700, true
  a = go(1, 0); print("  pin set:", a); assert(a == "Map pin 700 yds" and cell:IsShown() and ST.seps[idx]:IsShown(), a)
  assert(ST.frame:GetWidth() > thin, "the strip makes room")
  a = go(5, 7); print("  running:", a); assert(a == "Map pin 670 yds   1m 35s", a)
  local wide = cell.w
  ST:Update(true); assert(cell.shown:find("1m 35s"), "asked twice in one second")
  a = go(5, 14); print("  mounted:", a); assert(a == "Map pin 600 yds   43s", a)
  a = go(1, 0); assert(a == "Map pin 600 yds", a); assert(cell.w >= wide, "doesn't shrink while it shows")
  a = go(3, -7); assert(not a:find("%dm") and not a:find("%ds"), "running away: " .. a)
  me = pin - 10; a = go(1, 1); assert(a == "Map pin you're there", a)
  -- a quest: on this map, then with a stop on the way, then only the game's distance
  me, trackPin, quest, onMap = 0, false, 55, { { questID = 54, x = 0.1, y = 0 }, { questID = 55, x = 0.4, y = 0 } }
  a = go(4, 7); print("  quest:", a); assert(a:find("^Quest 370 yds   5%ds$"), a)
  local lines = {}; assert(cell.slot.tooltip(lines) == "Selected quest" and lines[1]:find("Missing Diplomat"))
  stop = 300; me = 0; a = go(6, 0); assert(a == "Quest 300 yds", a)
  land = 2; a = go(6, 0); print("  far off:", a); assert(a == "Quest another continent", a)
  stop, onMap = nil, {}; a = go(6, 0); assert(a == "Quest 500 yds", a)
  SlashCmdList.ROZZAUI("travelcheck")
  C_QuestLog.GetDistanceSqToQuest = function() error("no") end; a = go(1, 0); assert(a == false, "the game won't say")
  quest = nil; a = go(1, 0); assert(a:find("^Map pin"), "a pin that isn't tracked still counts with no quest")
  pin = nil; a = go(1, 0); assert(a == false and ST.frame:GetWidth() == thin, "gone, and the strip closes up")
  assert(TR.Clock(0.2) == "1s" and TR.Clock(59.4) == "59s" and TR.Clock(59.6) == "1m 00s" and TR.Clock(119) == "2m 00s")
  GetTime, C_Map, C_SuperTrack, C_QuestLog, CreateVector2D = gt, cmap, sup, ql, vec
end)
do -- fishing
  local F, OWN, KEYS = R.modules.fishing, nil, {}
  local sb, ss, cb, inv, inst, info, g, s, ic, mt, sw = SetOverrideBinding, SetOverrideBindingSpell, ClearOverrideBindings, GetInventoryItemID, C_Item.GetItemInfoInstant, R.modules.buffs.SpellInfo, GetCVar, SetCVar, InCombatLockdown, IsMounted, IsSwimming
  local DEF = { SoftTargetInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteractRange = "10", SoftTargetInteractOnlyInRange = "0", SoftTargetNameplateInteract = "0",
    SoftTargetIconInteract = "1", SoftTargetIconGameObject = "0", nameplateGameObjectMaxDistance = "20", autoLootDefault = "0",
    Sound_MusicVolume = "0.30000001192093", Sound_AmbienceVolume = "0.6", Sound_DialogVolume = "0.7", Sound_SFXVolume = "0.15", Sound_EnableSFX = "1", Sound_MasterVolume = "0.9", Sound_EnableEmoteSounds = "1", Sound_EnablePetSounds = "1" }
  local CV, hand, fight, mounted, swims = {}, 777, false, false, false
  for k, v in pairs(DEF) do CV[k] = v end
  local function locked() assert(not fight, "a key changed in a fight") end
  SetOverrideBinding = function(o, _, k, c) if o ~= F.owner then return sb(o, _, k, c) end locked(); KEYS[k] = c end
  SetOverrideBindingSpell = function(o, _, k, c) assert(o == F.owner); locked(); KEYS[k] = "SPELL " .. c end
  ClearOverrideBindings = function(o) if o ~= F.owner then return cb(o) end locked(); KEYS = {} end
  GetInventoryItemID = function(u, slot) if slot == 16 then return hand end return inv(u, slot) end
  C_Item.GetItemInfoInstant = function(x) if x == 6256 then return x, "", "", "", 1, 2, 20 elseif x == 777 then return x, "", "", "", 1, 2, 10 end return inst(x) end
  R.modules.buffs.SpellInfo = function(x) if x == 7620 or x == 18248 then return "Fishing" elseif x == 5143 then return "Arcane Missiles" end return info(x) end
  GetCVar = function(k) return CV[k] end
  SetCVar = function(k, v) assert(not fight); CV[k] = v end
  InCombatLockdown = function() return fight end
  IsMounted = function() return mounted end
  IsSwimming = function() return swims end
  local function yours() for k, v in pairs(DEF) do assert(CV[k] == v, k .. " " .. tostring(CV[k])) end return true end
  local function equip(id) hand = id; FIRE("PLAYER_EQUIPMENT_CHANGED", 16) end
  local function chan(id) FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g", id) end
  local function stop() FIRE("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g", 7620) end
  step("fishing: no pole, space is yours", function()
    FIRE("PLAYER_ENTERING_WORLD"); chan(7620); assert(not KEYS.SPACE and yours()); stop()
    FIRE("PLAYER_STARTED_MOVING"); FIRE("PLAYER_STOPPED_MOVING"); assert(not KEYS.SPACE)
  end)
  step("fishing: space casts, reels in, casts again", function()
    equip(6256); assert(KEYS.SPACE == "SPELL Fishing", tostring(KEYS.SPACE))
    assert(CV.SoftTargetInteract == "3" and CV.SoftTargetInteractRange == "30" and CV.autoLootDefault == "1")
    chan(7620); assert(KEYS.SPACE == "INTERACTTARGET"); stop(); assert(KEYS.SPACE == "SPELL Fishing")
    chan(18248); assert(KEYS.SPACE == "INTERACTTARGET", "a higher rank"); stop()
    chan(5143); assert(KEYS.SPACE == "SPELL Fishing", "not the line"); stop()
    SlashCmdList.ROZZAUI("fishcheck")
  end)
  step("fishing: space jumps when you can't fish", function()
    FIRE("PLAYER_STARTED_MOVING"); assert(not KEYS.SPACE); FIRE("PLAYER_STOPPED_MOVING"); assert(KEYS.SPACE)
    mounted = true; FIRE("PLAYER_MOUNT_DISPLAY_CHANGED"); assert(not KEYS.SPACE)
    mounted = false; FIRE("PLAYER_MOUNT_DISPLAY_CHANGED"); assert(KEYS.SPACE)
    FIRE("PLAYER_STARTED_MOVING"); swims = true; FIRE("PLAYER_STOPPED_MOVING"); assert(not KEYS.SPACE)
    FIRE("PLAYER_STARTED_MOVING"); swims = false; FIRE("PLAYER_STOPPED_MOVING"); assert(KEYS.SPACE)
  end)
  step("fishing: a fight in the middle", function()
    chan(7620); FIRE("PLAYER_REGEN_DISABLED"); assert(not KEYS.SPACE, "jumps in the fight")
    fight = true; stop(); FIRE("PLAYER_STARTED_MOVING"); FIRE("PLAYER_STOPPED_MOVING"); equip(777); equip(6256); assert(not KEYS.SPACE)
    fight = false; FIRE("PLAYER_REGEN_ENABLED"); assert(KEYS.SPACE == "SPELL Fishing")
    FIRE("PLAYER_REGEN_DISABLED"); fight = true; equip(777); fight = false; FIRE("PLAYER_REGEN_ENABLED")
    assert(not KEYS.SPACE and yours(), "pole swapped for a weapon in the fight")
  end)
  step("fishing: the splash is loud, the rest quiet", function()
    local function loud() return CV.Sound_SFXVolume == "1" and CV.Sound_MusicVolume == "0" and CV.Sound_AmbienceVolume == "0" and CV.Sound_EnablePetSounds == "0" and CV.Sound_MasterVolume == "0.9" end
    local function mine() return CV.Sound_SFXVolume == "0.15" and CV.Sound_MusicVolume == DEF.Sound_MusicVolume and CV.Sound_EnablePetSounds == "1" end
    equip(6256); assert(mine(), "not before you cast")
    chan(7620); assert(loud()); stop(); assert(loud(), "still loud between casts")
    chan(7620); FLUSH(); assert(loud(), "cast again in time"); stop(); FLUSH(); assert(mine(), "done fishing")
    chan(7620); FIRE("PLAYER_REGEN_DISABLED"); assert(mine(), "a fight"); fight = true; stop(); FLUSH(); fight = false; FIRE("PLAYER_REGEN_ENABLED"); assert(mine())
    chan(7620); assert(loud()); equip(777); assert(yours(), "pole away"); equip(6256); stop()
    chan(7620); F.db.splash = 50; F:Sound(true); assert(CV.Sound_SFXVolume == "0.5"); F.db.splash = 100
    FIRE("PLAYER_LOGOUT"); assert(yours()); FIRE("PLAYER_ENTERING_WORLD"); F:Sound(false); FLUSH(); assert(mine())
    F.db.quiet = false; chan(7620); assert(mine(), "turned off"); stop(); F.db.quiet = true
    equip(777); assert(yours())
  end)
  step("fishing page", function() R.Hub:Open("fishing"); assert(R.Hub.current == "fishing") end)
  step("fishing and sparkle share the game's settings", function()
    local N = R.modules.nodes
    equip(6256); N:Spark().sparkHerbs = true; N:SparkleChanged(); assert(CV.SoftTargetInteractRange == "40")
    equip(777); assert(CV.SoftTargetInteract == "3" and CV.SoftTargetIconGameObject == "1" and CV.autoLootDefault == "0", "the sparkle still has its own")
    equip(6256); N:Spark().sparkHerbs = false; N:SparkleChanged(); assert(CV.SoftTargetInteract == "3" and CV.SoftTargetIconGameObject == "0")
    FIRE("PLAYER_LOGOUT"); assert(yours() and not R.db.gameWas)
    FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); assert(CV.SoftTargetInteract == "3", "back after a reload")
    equip(777); assert(yours() and not R.db.gameWas and not KEYS.SPACE)
  end)
  SetOverrideBinding, SetOverrideBindingSpell, ClearOverrideBindings, GetInventoryItemID, C_Item.GetItemInfoInstant, R.modules.buffs.SpellInfo, GetCVar, SetCVar, InCombatLockdown, IsMounted, IsSwimming = sb, ss, cb, inv, inst, info, g, s, ic, mt, sw
end
step("farm history row with gold", function()
  local F = R.modules.farm
  table.insert(F.db.history, 1, { started = time() - 3600, duration = 3600, zone = "Duskwood", money = 12345, vendor = 50000, best = 80000, items = 42, top = "Linen Cloth" })
  R.Hub.pages.farm = nil; R.Hub:Open("farm"); R.Hub.pages.farm.bar:Select(2)
end)
step("battle shout not thanked", function()
  local SOx = R.modules.social; R.char.lastThank = nil; R.char.thanked = {}; R.char.thankTimes = {}; SOx.db.thankEveryone = false
  EMOTES = {}; T0 = (T0 or 100000) + 1000
  FIRE("UNIT_AURA", "player", { isFullUpdate = false, addedAuras = { { isHelpful = true, auraInstanceID = 5, duration = 120, name = "Battle Shout" } } })
  print("  emotes after Battle Shout:", #EMOTES); assert(#EMOTES == 0)
  FIRE("UNIT_AURA", "player", { isFullUpdate = false, addedAuras = { { isHelpful = true, auraInstanceID = 5, duration = 1800, name = "Arcane Intellect" } } })
  print("  emotes after Arcane Intellect:", #EMOTES)
end)

print("---- SNIPER ----")
local Sx, E = R.Sniper, R.modules.economy.db
E.priceSource = "goldwright"
AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
local BROWSE = {
  { itemKey = { itemID = 50, itemLevel = 1, itemSuffix = 0 }, minPrice = 2, totalQuantity = 40 },      -- linen: vendor 10 -> +8
  { itemKey = { itemID = 60, itemLevel = 18, itemSuffix = 0 }, minPrice = 40, totalQuantity = 1 },     -- bracers: DE ~2s, vendor 40
  { itemKey = { itemID = 72, itemLevel = 1, itemSuffix = 0 }, minPrice = 20, totalQuantity = 9 },      -- light leather: on list <= 22
  { itemKey = { itemID = 81, itemLevel = 1, itemSuffix = 0 }, minPrice = 999, totalQuantity = 2 },     -- elixir: nothing
}
local SENT, BOUGHT = {}, {}
local NEWAH = {
  IsThrottledMessageSystemReady = function() return true end,
  SendBrowseQuery = function(q) table.insert(SENT, "browse") ; C_Timer.After(0, function() FIRE("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end) end,
  GetBrowseResults = function() return BROWSE end,
  HasFullBrowseResults = function() return true end,
  RequestMoreBrowseResults = function() end,
  SendSearchQuery = function(k) table.insert(SENT, "search " .. k.itemID)
    C_Timer.After(0, function()
      if k.itemID == 60 then FIRE("ITEM_SEARCH_RESULTS_UPDATED", k) else FIRE("COMMODITY_SEARCH_RESULTS_UPDATED", k.itemID) end
    end) end,
  GetItemKeyInfo = function(k) return { isCommodity = k.itemID ~= 60 } end,
  GetNumCommoditySearchResults = function(id) return 2 end,
  GetCommoditySearchResultInfo = function(id, i)
    if id == 50 then return ({ { unitPrice = 2, quantity = 15 }, { unitPrice = 9, quantity = 30 } })[i] end
    if id == 72 then return ({ { unitPrice = 20, quantity = 5 }, { unitPrice = 30, quantity = 4 } })[i] end
  end,
  GetNumItemSearchResults = function() return 1 end,
  GetItemSearchResultInfo = function(k, i) return { auctionID = 777, buyoutAmount = 40, quantity = 1 } end,
  StartCommoditiesPurchase = function(id, q) table.insert(BOUGHT, "start " .. id .. "x" .. q); C_Timer.After(0, function() FIRE("COMMODITY_PRICE_UPDATED", 2, 2 * q) end) end,
  ConfirmCommoditiesPurchase = function(id, q) table.insert(BOUGHT, "confirm " .. id .. "x" .. q); C_Timer.After(0, function() FIRE("COMMODITY_PURCHASE_SUCCEEDED") end) end,
  PlaceBid = function(a, b) table.insert(BOUGHT, "bid " .. a .. " " .. b); C_Timer.After(0, function() FIRE("AUCTION_HOUSE_PURCHASE_COMPLETED", a) end) end,
  CancelCommoditiesPurchase = function() end,
}
for k, v in pairs(NEWAH) do C_AuctionHouse[k] = v end
local CLK = 200000
local savedGT = GetTime
GetTime = function() return CLK end
local function flush() for i = 1, 8 do CLK = CLK + 1; FLUSH() end end
step("sniper init (fresh AH api)", function() Sx.inited = false; Sx.Init(); R.SniperUI.BuildPanel() end)
step("snipe list add + parse", function()
  print("  parse:", Sx.ParseMoney("1g 50s"), Sx.ParseMoney("75c"), Sx.ParseMoney("2"), Sx.ParseMoney("1.5"))
  Sx.AddToList(72, Sx.ParseMoney("22c"), nil)
end)
step("open AH + watch", function()
  print("  AH same table:", C_AuctionHouse.SendBrowseQuery ~= nil, "open before", Sx.open)
  FIRE("AUCTION_HOUSE_SHOW"); print("  open after show:", Sx.open, "watching", Sx.watching, "queue", #Sx.queue)
  Sx.SetWatching(true); print("  queue", #Sx.queue, "inPass", Sx.inPass); flush() end)
print("  sent:", table.concat(SENT, ", "))
for _, f in ipairs(Sx.List()) do print("   find", P.Name(f.itemID), f.reason, "price", f.price, "profit", f.profit and math.floor(f.profit), "state", f.state, "qty", f.qty, "buyout", f.buyout) end
step("panel refresh", function() R.SniperUI.Refresh(); for i, r in ipairs(R.SniperUI.panel.rows) do if r:IsShown() then print("   row", r.name:GetText(), "|", (r.info:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", (r.profit:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), r.profitNote:GetText(), "|", r.buy.label and r.buy.label:GetText() or "?") end end end)
step("buy commodity (2 clicks)", function()
  local f; for _, x in ipairs(Sx.List()) do if x.itemID == 72 then f = x end end
  R.SniperUI.OnBuy(f); flush(); print("  after Buy:", f.state, "quote", f.quote)
  R.SniperUI.OnBuy(f); flush(); print("  after Confirm:", f.state)
end)
step("buy gear (1 click)", function()
  local f; for _, x in ipairs(Sx.List()) do if x.itemID == 60 then f = x end end
  R.SniperUI.OnBuy(f); flush(); print("  gear:", f.state)
end)
print("  bought:", table.concat(BOUGHT, ", "))
step("sniper rules", function()
  local gi, avg, gm = C_Item.GetItemInfo, P.AHAvg, GetMoney
  GetMoney = function() return 10000000 end
  -- name, link, quality, ilvl, required level, ..., classID (12th)
  local FACTS = {
    [900] = { "Green Gloves", 2, 25, 22, 4 },   -- uncommon armor, level 22
    [901] = { "Blue Sword", 3, 30, 27, 2 },     -- rare weapon, level 27
    [902] = { "Grey Boots", 0, 20, 22, 4 },     -- poor: never
    [903] = { "Green Hat", 2, 40, 38, 4 },      -- outside the range
  }
  C_Item.GetItemInfo = function(id)
    local f = FACTS[id]; if not f then return gi(id) end
    return f[1], "|Hitem:" .. id .. "|h", f[2], f[3], f[4], nil, nil, 1, nil, 134400, 100, f[5]
  end
  P.AHAvg = function(id) return ({ [900] = 50000, [901] = 200000 })[id] end
  E.snipeRules = nil
  Sx.AddRule({ q = 2, kind = "gear", lo = 20, hi = 30, max = 30000, pct = 0 })
  local r1 = { Sx.Judge(900, 25000) }
  local r2 = { Sx.Judge(900, 35000) }
  local r3 = { Sx.Judge(902, 100) }
  local r4 = { Sx.Judge(903, 100) }
  print("  gloves 2g50:", r1[1], "3g50:", r2[1], "grey:", r3[1], "lvl 38:", r4[1])
  assert(r1[1] == "rule" and r1[5] == 30000 and r2[1] ~= "rule" and r3[1] ~= "rule" and r4[1] ~= "rule")
  -- market share rule: rare weapons at 70% or less of market
  E.snipeRules = nil
  Sx.AddRule({ q = 3, kind = "weapon", lo = 20, hi = 30, max = 0, pct = 70 })
  local s1 = { Sx.Judge(901, 130000) }
  local s2 = { Sx.Judge(901, 150000) }
  local s3 = { Sx.Judge(900, 1000) }
  print("  sword 13g:", s1[1], "limit", s1[5], "15g:", s2[1], "green gloves:", s3[1], "|", (Sx.RuleLabel(E.snipeRules[1]):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  assert(s1[1] == "rule" and s1[5] == 140000 and s2[1] ~= "rule" and s3[1] ~= "rule")
  E.snipeRules[1].on = false
  assert(({ Sx.Judge(901, 130000) })[1] ~= "rule", "switched off")
  R.Hub.pages.economy = nil; R.Hub:Open("economy")
  E.snipeRules = nil
  C_Item.GetItemInfo, P.AHAvg, GetMoney = gi, avg, gm
end)
step("cap trims commodity buy", function()
  E.snipeMaxSpend = 50; Sx.finds, Sx.order = {}, {}; Sx.passes = Sx.passes + 1; Sx.inPass = true; Sx.OnBrowse(); flush()
  for _, f in ipairs(Sx.List()) do print("   capped", P.Name(f.itemID), "qty", f.qty, "cost", f.cost, "state", f.state) end
  E.snipeMaxSpend = 0
end)
step("stop stops", function()
  Sx.SetWatching(false); local n = #SENT
  Sx.inPass = true; FIRE("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); flush()
  print("  requests after stop:", #SENT - n, "queue", #Sx.queue); assert(#SENT - n == 0)
  Sx.SetWatching(true)
end)
step("lookup goes first and holds browse until answered", function()
  Sx.pausedUntil = nil
  local realSearch = C_AuctionHouse.SendSearchQuery
  local held = {}
  C_AuctionHouse.SendSearchQuery = function(k) table.insert(SENT, "search " .. k.itemID); table.insert(held, k) end -- answer later
  Sx.queue, Sx.awaitUntil = {}, 0
  local n = #SENT
  Sx.queue = { { kind = "more", fn = function() table.insert(SENT, "more") end } } -- browse traffic already waiting...
  local f = { key = "t99", itemID = 60, itemKey = { itemID = 60 }, reason = "de", worth = 500, price = 40 }
  Sx.finds.t99 = f; table.insert(Sx.order, f.key)
  Sx.Lookup(f)                                                 -- ...the lookup jumps it
  for i = 1, 2 do CLK = CLK + 1; FLUSH() end                   -- 2s in, no answer yet
  local after = {}; for i = n + 1, #SENT do after[#after + 1] = SENT[i] end
  print("  sent while waiting:", table.concat(after, ", "), "queue", #Sx.queue)
  assert(after[#after] == "search 60" and #Sx.queue >= 1, "browse must wait for the lookup's answer")
  FIRE("ITEM_SEARCH_RESULTS_UPDATED", held[1]); flush()
  print("  after answer:", f.state, "queue", #Sx.queue, "last sent", SENT[#SENT])
  assert(f.state == "ready" and SENT[#SENT] == "more")
  -- no answer at all: asked once more, then dropped
  f.state, f.since = "new", nil; Sx.Lookup(f); flush()
  for i = 1, 12 do CLK = CLK + 1; Sx.Watchdog(); FLUSH() end
  print("  unanswered: tries", f.lookTries, "still listed", Sx.finds.t99 ~= nil)
  assert(Sx.finds.t99 == nil and f.lookTries == 2)
  C_AuctionHouse.SendSearchQuery = realSearch; Sx.awaitUntil = 0
end)
step("closing the AH stops watching; reopening starts stopped", function()
  Sx.SetWatching(true)
  FIRE("AUCTION_HOUSE_CLOSED"); flush()
  print("  after close: watching", Sx.watching, "snipeOn", E.snipeOn)
  assert(not Sx.watching and not E.snipeOn)
  local n = #SENT
  FIRE("AUCTION_HOUSE_SHOW"); flush()
  print("  after reopen: watching", Sx.watching, "requests", #SENT - n)
  assert(not Sx.watching and #SENT - n == 0)
  Sx.SetWatching(true); flush()
end)
step("own search pauses", function() C_AuctionHouse.SendSearchQuery({ itemID = 1 }) ; print("  paused:", Sx.pausedUntil ~= nil) end)
step("sniper tab", function() R.Hub.pages.economy = nil; R.Hub:Open("economy"); R.Hub.pages.economy.bar:Select(4) end)
step("watching sound", function()
  local S2 = R.Sniper
  CVARS = CVARS or {}
  GetCVar = function(k) return CVARS[k] end; SetCVar = function(k, v) CVARS[k] = v end
  S2.SetWatching(false)
  CVARS.Sound_EnableSoundWhenGameIsInBG = "0"; CVARS.Sound_EnableMusic = "1"; CVARS.Sound_EnableSFX = "1"
  S2.SetWatching(true)
  print("  saved:", R.db.snipeSoundSaved and R.db.snipeSoundSaved.Sound_EnableMusic, "watching", S2.watching)
  print("  watching: bg", CVARS.Sound_EnableSoundWhenGameIsInBG, "music", CVARS.Sound_EnableMusic, "sfx", CVARS.Sound_EnableSFX)
  S2.SetWatching(false)
  print("  stopped: bg", CVARS.Sound_EnableSoundWhenGameIsInBG, "music", CVARS.Sound_EnableMusic, "sfx", CVARS.Sound_EnableSFX)
  assert(CVARS.Sound_EnableMusic == "1" and CVARS.Sound_EnableSoundWhenGameIsInBG == "0")
  S2.SetWatching(true); FIRE("AUCTION_HOUSE_CLOSED"); print("  AH closed: music", CVARS.Sound_EnableMusic); FIRE("AUCTION_HOUSE_SHOW")
end)
step("grouped gear auctions: one at full price", function()
  local S2 = R.Sniper
  E.snipeVendor = true; E.snipeVendorMin = 1; E.snipeMinPct = 20
  local savedN, savedI = C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo
  C_AuctionHouse.GetNumItemSearchResults = function() return 1 end
  C_AuctionHouse.GetItemSearchResultInfo = function() return { auctionID = 5, buyoutAmount = 199, quantity = 86 } end
  local f = { key = "lb", itemID = 93, itemKey = { itemID = 93 }, reason = "vendor", worth = 200, price = 150, state = "looking" }
  S2.finds.lb = f; table.insert(S2.order, "lb")
  S2.OnItemResults({ itemID = 93 })
  print("  linen bag (vendor 2s, buyout 1s 99c x86 grouped):", S2.finds.lb and S2.finds.lb.state or "dropped")
  assert(not S2.finds.lb)
  C_AuctionHouse.GetItemSearchResultInfo = function() return { auctionID = 6, buyoutAmount = 120, quantity = 86 } end
  f = { key = "lb", itemID = 93, itemKey = { itemID = 93 }, reason = "vendor", worth = 200, price = 120, state = "looking" }
  S2.finds.lb = f; table.insert(S2.order, "lb"); S2.OnItemResults({ itemID = 93 })
  print("  at 1s 20c:", f.state, "qty", f.qty, "cost", f.cost, "profit", f.profit, "avail", f.avail)
  assert(f.qty == 1 and f.cost == 120)
  S2.Drop("lb")
  C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo = savedN, savedI
end)
step("bought tag on tooltip", function()
  local S2 = R.Sniper
  S2.Tag({ itemID = 60, reason = "vendor", qty = 1, buyout = 40, worth = 80 })
  LOG = {}; TIP_FN(GameTooltip, { id = 60 })
  for _, l in ipairs(LOG) do if l:find("snipe") or l:find("Vendor pays") then print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end
  S2.SweepTags(); print("  tag after sweep (not owned yet, kept):", S2.TagFor(60) ~= nil)
end)
step("buy timeouts", function()
  local S2 = R.Sniper
  local f = { key = "x1", itemID = 72, itemKey = { itemID = 72 }, state = "ready", qty = 2, reason = "list", worth = 30, price = 20, commodity = true }
  S2.finds.x1 = f; table.insert(S2.order, "x1")
  local saved = C_AuctionHouse.StartCommoditiesPurchase
  C_AuctionHouse.StartCommoditiesPurchase = function() end -- server never answers
  S2.Buy(f); print("  state:", f.state)
  CLK = CLK + 9; S2.Watchdog(); print("  after 9s:", S2.finds.x1 and S2.finds.x1.state or "dropped", "fails", f.fails, "pending", S2.pending)
  for i = 1, 2 do f.state = "quoting"; f.since = CLK; CLK = CLK + 9; S2.Watchdog() end
  print("  after 3 fails:", S2.finds.x1 and S2.finds.x1.state or "dropped")
  C_AuctionHouse.StartCommoditiesPurchase = saved
  -- gear sold out from under us: AH error
  local g = { key = "x2", itemID = 60, itemKey = { itemID = 60 }, state = "ready", auctionID = 9, buyout = 40, reason = "de", worth = 200, price = 40, commodity = false }
  S2.finds.x2 = g; table.insert(S2.order, "x2")
  local savedBid = C_AuctionHouse.PlaceBid; C_AuctionHouse.PlaceBid = function() end
  S2.Buy(g); FIRE("AUCTION_HOUSE_SHOW_ERROR", 3); print("  gear after error:", S2.finds.x2 and S2.finds.x2.state or "dropped")
  C_AuctionHouse.PlaceBid = savedBid
end)
step("AH errors from posting aren't a buy failing", function()
  local S2 = R.Sniper
  local f = { since = CLK }
  assert(S2.ErrorIsOurs("item not found", f), "buy error")
  assert(not S2.ErrorIsOurs("not enough items", f), "posting error")
  S2.userActedAt = CLK + 1
  assert(not S2.ErrorIsOurs("database error", f), "you posted after the buy")
  f.since = CLK + 2
  assert(S2.ErrorIsOurs("database error", f), "buy after your post")
  S2.userActedAt = nil
  local g = { key = "x3", itemID = 60, itemKey = { itemID = 60 }, state = "ready", auctionID = 9, buyout = 40, reason = "de", worth = 200, price = 40, commodity = false }
  S2.finds.x3 = g; table.insert(S2.order, "x3")
  local savedBid = C_AuctionHouse.PlaceBid; C_AuctionHouse.PlaceBid = function() end
  S2.Buy(g); S2.OnError("not enough items")
  print("  after a posting error: pending", S2.pending == g, "state", g.state)
  assert(S2.pending == g and g.state == "buying")
  S2.pending = nil; S2.Drop("x3"); C_AuctionHouse.PlaceBid = savedBid
end)
step("your own search mid-pass drops the pass", function()
  local S2 = R.Sniper
  S2.inPass = true; S2.queue = { { kind = "more", fn = function() end }, { kind = "search", fn = function() end } }
  S2.browseOurs = true
  C_AuctionHouse.SendBrowseQuery({ searchString = "linen" })
  print("  inPass", S2.inPass, "queue", #S2.queue, "browseOurs", S2.browseOurs, "busy", S2.YouAreBusy())
  assert(not S2.inPass and #S2.queue == 1 and S2.queue[1].kind == "search" and S2.browseOurs == false and S2.YouAreBusy())
  S2.inPass = true
  local checked = false
  local savedCheck = S2.Check; S2.Check = function() checked = true end
  S2.OnBrowse()
  S2.Check = savedCheck
  assert(not checked, "your results aren't read as a pass")
  S2.inPass, S2.pausedUntil, S2.queue, S2.browseOurs = false, nil, {}, nil
end)
step("minimum return", function()
  E.snipeVendor = true; E.snipeVendorMin = 10; E.snipeMinPct = 20
  local S2 = R.Sniper
  ITEMS[91] = { "Cheap Thing", 2000, 1 }; ITEMS[92] = { "Dear Thing", 100000, 1 }
  print("  20s sell, pay 10s:", S2.Judge(91, 1000)); print("  10g sell, pay 9g90s:", S2.Judge(92, 99000))
  assert(S2.Judge(91, 1000) == "vendor" and S2.Judge(92, 99000) == nil)
end)
step("shift-click and drag into snipe box", function()
  R.SniperUI.Init()
  local b = R.SniperUI.itemBox
  b:SetFocus(); b.HasFocus = function() return true end
  HandleModifiedItemClick("|cff1eff00|Hitem:60::::|h[Woven Bracers]|h|r")
  print("  after shift-click:", b.link)
  b.link = nil; CURSOR_ITEM = 72; b:GetScript("OnReceiveDrag")(b); print("  after drag:", b.link)
end)
step("close AH", function() FIRE("AUCTION_HOUSE_CLOSED"); Sx.SetWatching(false) end)
GetTime = savedGT
E.priceSource = "auctioneer"
print("ERRORS:", #ERRORS)
for _, e in ipairs(ERRORS) do print("  ", e) end

print("---- BAGS ----")
local B = R.Bags
step("open bags", function() B:Open() end)
print("  bag width/height", B.frame:GetWidth(), B.frame:GetHeight(), "cells", #B.cells)
local hs = {}
for _, h in ipairs(B.headers) do if h.__shown then hs[#hs + 1] = h.text.__text .. "(" .. h.count.__text .. ")" end end
print("  sections:", table.concat(hs, " "))
step("search", function() B.search:SetText("linen"); B.search.__scripts.OnTextChanged(B.search) end)
LOG = {}
step("tooltip counts", function() TIP_FN(GameTooltip, { id = 50 }) end)
for _, l in ipairs(LOG) do if l:find("Owned") or l:find("Bags") or l:find("Me") then print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end

print("  before stack:", DUMP({ 0, 1 }))
step("stack bags", function() R.Stacker:StackBags(); TICK(40) end)
print("  after stack: ", DUMP({ 0, 1 }))

step("bank open", function() FIRE("BANKFRAME_OPENED"); FLUSH() end)
print("  bank saved items:", #(R.modules.bags.db.chars.S6925["Me Darklotus"].bank or {}))
print("  bank before:", DUMP({ 6, 7 }))
step("fill bank", function() R.Stacker:FillBank(); TICK(60) end)
print("  bank after: ", DUMP({ 6, 7 }))
print("  bags after: ", DUMP({ 0, 1 }))
local BK = R.BankWin
print("  bank window shown:", BK:IsShown(), "cells", #(BK.cells or {}), "blizzard concealed:", BK.concealed)
print("  bank strip shown:", BK.strip:IsShown(), "slots", #BK.slotButtons)
step("bag strip toggle", function() B.slotsBtn.__scripts.OnClick(B.slotsBtn) end)
print("  bag strip shown:", B.strip:IsShown(), "slots", #B.slotButtons, "height", B.frame:GetHeight())
step("strip hover", function() local s = B.slotButtons[2]; s.__scripts.OnEnter(s); s.__scripts.OnLeave(s) end)
step("strip drop", function() CURSOR = { id = 1 }; local s = B.slotButtons[2]; s.__scripts.OnReceiveDrag(s); CURSOR = nil end)
print("  put into inv:", PUT)
step("strip drag off", function() local s = B.slotButtons[2]; s.__scripts.OnDragStart(s) end)
print("  picked inv:", PICKED)
step("bank chip redirects", function() B.bankChip.__scripts.OnClick(B.bankChip) end)
step("stack bank", function() R.Stacker:StackBank(); TICK(20) end)
step("bank close", function() FIRE("BANKFRAME_CLOSED"); FLUSH() end)
print("  bank window shown after close:", BK:IsShown(), "revealed:", not BK.concealed, "session close called:", BANK_CLOSED_CALLED)
step("esc bank window", function() FIRE("BANKFRAME_OPENED"); FLUSH(); BK.frame:Hide() end)
print("  esc closes session:", BANK_CLOSED_CALLED)
step("bank close 2", function() FIRE("BANKFRAME_CLOSED"); FLUSH() end)
step("bank view cached", function() B:SetView("bank") end)
print("  cached bank cells", #B.cells)
-- alt
R.modules.bags.db.chars.S6925.Alty = { class = "MAGE", money = 12345, bags = { { 50, 9, nil, 1, "Trade Goods" } }, bagCounts = { [50] = 9 }, bagTotal = 16, bagFree = 15, updated = os.time() - 7200 }
step("char menu", function() B:ToggleCharMenu() end)
step("view alt", function() B.char = "Alty"; B:SetView("bags") end)
print("  alt cells", #B.cells, "slots text:", (B.slots.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
step("alt bank (unseen)", function() B:SetView("bank") end)
print("  empty msg:", B.empty.__text)
LOG = {}
step("tooltip alt counts", function() TIP_FN(GameTooltip, { id = 50 }) end)
for _, l in ipairs(LOG) do if l:find("Owned") or l:find("Bags") then print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end
step("hooks toggle", function() ToggleAllBags(); FLUSH(); ToggleAllBags(); FLUSH() end)
step("merchant auto", function() FIRE("MERCHANT_SHOW"); OpenAllBags(1); ToggleBackpack(); FLUSH(); FIRE("MERCHANT_CLOSED") end)
step("bags page", function() R.Hub:Open("bags") end)
step("dock bags click", function() for _, b in ipairs(R.Dock.buttons) do end end)

-- resolutions / header fit
local function needW(win)
  local who = win.who:GetWidth()
  return 40 + who
end
for _, res in ipairs({ {1920,1080}, {1366,768}, {1024,768}, {800,600} }) do
  UIParent.__w, UIParent.__h = res[1], res[2]
  local fs = R:FitScale(912, 700)
  local fits = 912 * fs <= res[1] and 700 * fs <= res[2]
  print(string.format("  %dx%d hub scale %.2f fits=%s", res[1], res[2], fs, tostring(fits)))
  if not fits then table.insert(ERRORS, "hub does not fit " .. res[1] .. "x" .. res[2]) end
end
UIParent.__w, UIParent.__h = 1920, 1080
for _, cols in ipairs({ 4, 6, 8, 10 }) do
  for _, nm in ipairs({ "Nero Wildleaves", "Theodore Thunderhoof-Longname" }) do
    step("header cols=" .. cols .. " " .. nm, function()
      R.modules.bags.db.columns = cols
      R.Bags:Close(); R.Bags:Open(); R.Bags.who.text:SetText(nm); R.Bags:Refresh()
      local f = R.Bags.frame
      local need = 26 + R.Bags.who:GetWidth() + 10 + R.Bags.bagsChip:GetWidth() + R.Bags.bankChip:GetWidth() + R.Bags.mailChip:GetWidth() + 8 + 24+26+2+26+14
      if f:GetWidth() < need - 0.5 then error(string.format("width %d < need %d", f:GetWidth(), need)) end
    end)
  end
end
R.modules.bags.db.columns = 10

print("---- GOLD LEDGER ----")
local GL = R.GoldLedger
MONEY = 100000; GL.Reset()
step("ah spend", function()
  FIRE("AUCTION_HOUSE_SHOW"); MONEY = 90000; FIRE("PLAYER_MONEY"); MONEY = 89700; FIRE("PLAYER_MONEY")
  Enum.AuctionStatus = { Sold = 1 }
  C_AuctionHouse = { GetNumOwnedAuctions = function() return 3 end,
    GetOwnedAuctionInfo = function(i)
      return ({ { status = 1, buyoutAmount = 10000, quantity = 20, itemKey = { itemID = 50 }, itemLink = "|Hitem:50|h[Linen Cloth]|h" },
                { status = 1, buyoutAmount = 8000, quantity = 1, itemKey = { itemID = 60 }, itemLink = "|Hitem:60|h[Woven Bracers]|h" },
                { status = 0, buyoutAmount = 999, quantity = 1, itemKey = { itemID = 60 } } })[i]
    end,
    GetItemKeyInfo = function(k) return { isCommodity = k.itemID == 50 } end }
  FIRE("OWNED_AUCTIONS_UPDATED"); FIRE("AUCTION_HOUSE_CLOSED")
end)
local inc = GL.Incoming(); print("  incoming", inc.sold, inc.soldN, "spent ah", GL.Session().spent.ah)
step("vendor spend", function() FIRE("MERCHANT_SHOW"); MONEY = 89000; FIRE("PLAYER_MONEY"); FIRE("MERCHANT_CLOSED") end)
step("sale message", function() FIRE("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.") end)
print("  pending", GL.Incoming().pending)
-- mailbox with the bracers sale arrived
INBOX = { {} }
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", "Auction successful", 7600 end
function GetInboxInvoiceInfo(i) return "seller", "Woven Bracers" end
step("mail arrives", function() FIRE("MAIL_SHOW") end)
inc = GL.Incoming(); print("  after mail: sold", inc.sold, inc.soldN, "mail", inc.mail, "total", inc.total)
step("collect", function() MONEY = 89000 + 7600; FIRE("PLAYER_MONEY"); INBOX = {}; FIRE("MAIL_INBOX_UPDATE"); FIRE("MAIL_CLOSED") end)
inc = GL.Incoming(); local ses = GL.Session()
print("  after collect: mail", inc.mail, "total", inc.total, "earned ah", ses.earned.ah, "earned mail", ses.earned.mail)
step("strip text + tooltip", function()
  local slot = R.Strip.slots and R.Strip.slots.gold or nil
  local def
  for _, d in pairs(R.Strip.defs or R.Strip.slots or {}) do if d.order == 10 then def = d end end
  def = def or slot
  print("  text:", (def.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  local lines = {}; def.tooltip(lines)
  for _, l in ipairs(lines) do
    if type(l) == "table" then print("   ", ((l[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", ((l[2] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    else print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
  end
end)
step("reload keeps session", function() FIRE("PLAYER_ENTERING_WORLD", false, true); assert(GL.Session().spent.ah == 10300) end)
step("login resets", function() FIRE("PLAYER_ENTERING_WORLD", true, false); assert(GL.SpentTotal() == 0) end)
print("ERRORS:", #ERRORS)
for _, e in ipairs(ERRORS) do print("  ", e) end
print("---- MAIL ----")
step("send to alt", function() SendMail("Alty-Forever", "hi", ""); FIRE("MAIL_SEND_SUCCESS") end)
local alt = R.modules.bags.db.chars.S6925.Alty
print("  alt mail linen:", alt.mailCounts and alt.mailCounts[50])
step("open own mailbox", function() FIRE("MAIL_SHOW"); FLUSH(); FIRE("MAIL_INBOX_UPDATE") end)
print("  my mail spices:", R.modules.bags.db.chars.S6925["Me Darklotus"].mailCounts[2692])
LOG = {}
step("tooltip with mail", function() TIP_FN(GameTooltip, { id = 50 }) end)
for _, l in ipairs(LOG) do if l:find("Owned") or l:find("Bags") or l:find("Mail") then print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end
step("mail view alt", function() local B = R.Bags; B:Open(); B.char = "Alty"; B:SetView("mail") end)
print("  alt mail cells", #R.Bags.cells)
print("---- MAIL: who to send to ----")
do
  SendMailFrame = CreateFrame("Frame", "SendMailFrame")
  local box = CreateFrame("EditBox", "SendMailNameEditBox", SendMailFrame)
  box.HasFocus = function(s) return s.__focus end
  SendMailSubjectEditBox = CreateFrame("EditBox", "SendMailSubjectEditBox", SendMailFrame)
  -- Bob (Battle.net) is on Bobby Strongarm now; Bob was on Bobina Quickfoot before
  local BN = { { battleTag = "Bob#1234", gameAccountInfo = { clientProgram = "WoW", characterName = "Bobby Strongarm",
    playerGuid = "Player-6925-0001", isOnline = true } } }
  BNGetNumFriends = function() return #BN end
  C_BattleNet = { GetFriendAccountInfo = function(i) return BN[i] end }
  C_FriendList = { GetNumFriends = function() return 1 end,
    GetFriendInfoByIndex = function() return { name = "Carla Fenwick", connected = false } end }
  R.db.friendAlts = { ["Bob#1234"] = { ["Bobina Quickfoot"] = { seen = 1, guid = "Player-6925-0002" } },
                      ["Gone#1"] = { ["Old Pal"] = { seen = 1 } } }
  local function rows()
    local out = {}
    local f = R.BagMail.sug
    if not (f and f:IsShown()) then return out end
    for _, r in ipairs(f.rows) do
      if r:IsShown() then out[#out + 1] = ((r.name:GetText() .. " | " .. r.note:GetText()):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    end
    return out
  end
  step("mail show hooks the To box", function() FIRE("MAIL_SHOW") end)
  step("focus, nothing typed", function() box.__focus = true; box.__scripts.OnEditFocusGained(box) end)
  local all = rows()
  for _, t in ipairs(all) do print("   ", t) end
  local text = table.concat(all, "\n")
  assert(text:find("Alty | your alt") and text:find("Bobby Strongarm | Bob") and text:find("Carla Fenwick | friend")
    and text:find("Bobina Quickfoot | Bob's alt"), "own alts, friends and friends' alts")
  assert(not text:find("Old Pal"), "no longer a friend")
  assert(R.db.friendAlts["Bob#1234"]["Bobby Strongarm"], "learned Bob's current character")
  step("type bob", function() box:SetText("bob"); box.__scripts.OnTextChanged(box) end)
  local b = rows(); print("  typed bob:", table.concat(b, " / "))
  assert(#b == 2)
  step("type quick", function() box:SetText("quick"); box.__scripts.OnTextChanged(box) end)
  b = rows(); assert(#b == 1 and b[1]:find("Bobina"), "surname matches")
  step("pick it", function() R.BagMail.sug.rows[1]:GetScript("OnClick")(R.BagMail.sug.rows[1]) end)
  print("  To:", box:GetText(), "list shown", R.BagMail.sug:IsShown())
  assert(box:GetText() == "Bobina Quickfoot" and not R.BagMail.sug:IsShown())
  step("the game's name completion fills in the rest: only what's typed counts", function()
    box.__focus = true
    box:SetText("Bobina Quickfoot"); box.GetCursorPosition = function() return 3 end
    box.__scripts.OnTextChanged(box)
    local b = rows(); print("  typed Bob|ina Quickfoot:", table.concat(b, " / "))
    assert(#b == 2, "Bob* shows both, not hidden as already typed")
    box.GetCursorPosition = nil
  end)
  step("12 alts don't push friends out", function()
    local chars = R.modules.bags.db.chars.S6925
    for i = 1, 12 do chars["Alt" .. string.char(64 + i)] = chars["Alt" .. string.char(64 + i)] or {} end
    box:SetText(""); box.__scripts.OnTextChanged(box)
    local t = table.concat(rows(), "\n")
    print("  first rows:", (t:gsub("\n", " / ")))
    assert(t:find("Bobby Strongarm") and t:find("Carla Fenwick"))
    local more = R.BagMail.sug.more:GetText(); print("  footer:", more)
    assert(more:find("^1.-10 of %d+"), "says there are more")
    local first = rows()[1]
    R.BagMail.sug:GetScript("OnMouseWheel")(R.BagMail.sug, -1)
    local after = rows(); print("  scrolled:", R.BagMail.sug.more:GetText(), "first row", after[1])
    assert(after[1] ~= first and #after == 10 and R.BagMail.sug.more:GetText():find("^2.-11 of"), "wheel scrolls one row")
    for _ = 1, 40 do R.BagMail.sug:GetScript("OnMouseWheel")(R.BagMail.sug, -1) end
    local total = tonumber(R.BagMail.sug.more:GetText():match("of (%d+)"))
    assert(R.BagMail.offset == total - 10, "stops at the end")
    for _ = 1, 40 do R.BagMail.sug:GetScript("OnMouseWheel")(R.BagMail.sug, 1) end
    assert(R.BagMail.offset == 0, "and at the top")
    box:SetText("x"); box.__scripts.OnTextChanged(box); box:SetText(""); box.__scripts.OnTextChanged(box)
    assert(R.BagMail.offset == 0, "typing goes back to the top")
    for i = 1, 12 do chars["Alt" .. string.char(64 + i)] = nil end
  end)
  step("friend on a connected realm (other server number, same realm name)", function()
    BN[1].gameAccountInfo.playerGuid = "Player-7000-0001"
    BN[1].gameAccountInfo.realmName = GetRealmName()
    local t = {}
    for _, p in ipairs(R.BagMail:People()) do t[#t + 1] = p.name end
    assert(table.concat(t, ","):find("Bobby Strongarm"), table.concat(t, ","))
    BN[1].gameAccountInfo.realmName = "Elsewhere"
    for _, p in ipairs(R.BagMail:People()) do assert(not (p.name == "Bobby Strongarm" and p.online), "other realm") end
    -- Forever: other server number, no realm names anywhere
    BN[1].gameAccountInfo.realmName = nil
    local grn = GetRealmName; GetRealmName = function() return "" end
    local found
    for _, p in ipairs(R.BagMail:People()) do if p.name == "Bobby Strongarm" and p.online then found = true end end
    GetRealmName = grn
    assert(found, "no realm names: offered")
  end)
  step("mailcheck", function() SlashCmdList.ROZZAUI("mailcheck") end)
  BNGetNumFriends, C_BattleNet, C_FriendList = nil, nil, nil
end
print("---- THREAT ----")
local TM = R.modules.threat
LOG = {}
step("combat start", function() FIRE("PLAYER_REGEN_DISABLED") end)
print("  meter shown:", TM.frame:IsShown(), "height", TM.frame:GetHeight())
for _, l in ipairs(LOG) do print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
THREAT.party1 = { issecretvalue and nil, nil, nil, nil, nil }
step("protected", function() issecretvalue = function(v) return v == "SECRET" end; THREAT.party1 = { "SECRET", "SECRET", "SECRET", "SECRET", "SECRET" }; TM:Update() end)
issecretvalue = nil
step("combat end", function() FIRE("PLAYER_REGEN_ENABLED") end)
print("  meter shown after:", TM.frame:IsShown())
step("test bars", function() TM:Test() end)
step("threat page", function() R.Hub:Open("threat") end)

-- resolutions / header fit
local function needW(win)
  local who = win.who:GetWidth()
  return 40 + who
end
for _, res in ipairs({ {1920,1080}, {1366,768}, {1024,768}, {800,600} }) do
  UIParent.__w, UIParent.__h = res[1], res[2]
  local fs = R:FitScale(912, 700)
  local fits = 912 * fs <= res[1] and 700 * fs <= res[2]
  print(string.format("  %dx%d hub scale %.2f fits=%s", res[1], res[2], fs, tostring(fits)))
  if not fits then table.insert(ERRORS, "hub does not fit " .. res[1] .. "x" .. res[2]) end
end
UIParent.__w, UIParent.__h = 1920, 1080
for _, cols in ipairs({ 4, 6, 8, 10 }) do
  for _, nm in ipairs({ "Nero Wildleaves", "Theodore Thunderhoof-Longname" }) do
    step("header cols=" .. cols .. " " .. nm, function()
      R.modules.bags.db.columns = cols
      R.Bags:Close(); R.Bags:Open(); R.Bags.who.text:SetText(nm); R.Bags:Refresh()
      local f = R.Bags.frame
      local need = 26 + R.Bags.who:GetWidth() + 10 + R.Bags.bagsChip:GetWidth() + R.Bags.bankChip:GetWidth() + R.Bags.mailChip:GetWidth() + 8 + 24+26+2+26+14
      if f:GetWidth() < need - 0.5 then error(string.format("width %d < need %d", f:GetWidth(), need)) end
    end)
  end
end
R.modules.bags.db.columns = 10

print("---- GOLD LEDGER ----")
local GL = R.GoldLedger
MONEY = 100000; GL.Reset()
step("ah spend", function()
  FIRE("AUCTION_HOUSE_SHOW"); MONEY = 90000; FIRE("PLAYER_MONEY"); MONEY = 89700; FIRE("PLAYER_MONEY")
  Enum.AuctionStatus = { Sold = 1 }
  C_AuctionHouse = { GetNumOwnedAuctions = function() return 3 end,
    GetOwnedAuctionInfo = function(i)
      return ({ { status = 1, buyoutAmount = 10000, quantity = 20, itemKey = { itemID = 50 }, itemLink = "|Hitem:50|h[Linen Cloth]|h" },
                { status = 1, buyoutAmount = 8000, quantity = 1, itemKey = { itemID = 60 }, itemLink = "|Hitem:60|h[Woven Bracers]|h" },
                { status = 0, buyoutAmount = 999, quantity = 1, itemKey = { itemID = 60 } } })[i]
    end,
    GetItemKeyInfo = function(k) return { isCommodity = k.itemID == 50 } end }
  FIRE("OWNED_AUCTIONS_UPDATED"); FIRE("AUCTION_HOUSE_CLOSED")
end)
local inc = GL.Incoming(); print("  incoming", inc.sold, inc.soldN, "spent ah", GL.Session().spent.ah)
step("vendor spend", function() FIRE("MERCHANT_SHOW"); MONEY = 89000; FIRE("PLAYER_MONEY"); FIRE("MERCHANT_CLOSED") end)
step("sale message", function() FIRE("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.") end)
print("  pending", GL.Incoming().pending)
-- mailbox with the bracers sale arrived
INBOX = { {} }
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", "Auction successful", 7600 end
function GetInboxInvoiceInfo(i) return "seller", "Woven Bracers" end
step("mail arrives", function() FIRE("MAIL_SHOW") end)
inc = GL.Incoming(); print("  after mail: sold", inc.sold, inc.soldN, "mail", inc.mail, "total", inc.total)
step("collect", function() MONEY = 89000 + 7600; FIRE("PLAYER_MONEY"); INBOX = {}; FIRE("MAIL_INBOX_UPDATE"); FIRE("MAIL_CLOSED") end)
inc = GL.Incoming(); local ses = GL.Session()
print("  after collect: mail", inc.mail, "total", inc.total, "earned ah", ses.earned.ah, "earned mail", ses.earned.mail)
step("strip text + tooltip", function()
  local slot = R.Strip.slots and R.Strip.slots.gold or nil
  local def
  for _, d in pairs(R.Strip.defs or R.Strip.slots or {}) do if d.order == 10 then def = d end end
  def = def or slot
  print("  text:", (def.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  local lines = {}; def.tooltip(lines)
  for _, l in ipairs(lines) do
    if type(l) == "table" then print("   ", ((l[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", ((l[2] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    else print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
  end
end)
step("reload keeps session", function() FIRE("PLAYER_ENTERING_WORLD", false, true); assert(GL.Session().spent.ah == 10300) end)
step("login resets", function() FIRE("PLAYER_ENTERING_WORLD", true, false); assert(GL.SpentTotal() == 0) end)
print("ERRORS:", #ERRORS)
for _, e in ipairs(ERRORS) do print("  ", e) end
print("---- FARM ----")
local F = R.modules.farm
ProfessionsFrame.__shown = false; BankFrame.__shown = false
GetTime = function() return 99999 end
step("start", function() F:Start() end)
step("loot", function()
  INV[0][10] = { id = 10, count = 6, q = 1 }   -- 6 tangy clam meat
  INV[0][11] = { id = 52, count = 2, q = 0 }   -- junk
  FIRE("BAG_UPDATE_DELAYED")
  MONEY = (MONEY or 60000) + 250; FIRE("PLAYER_MONEY")
end)
step("merchant buy ignored", function()
  MerchantFrame = NEWOBJ("Frame"); FIRE("MERCHANT_SHOW"); INV[0][12] = { id = 2692, count = 5, q = 1 }; FIRE("BAG_UPDATE_DELAYED"); MerchantFrame.__shown = false; FIRE("MERCHANT_CLOSED")
end)
for _, r in ipairs(F:Rows()) do
  local v = r.v
  print("  ", r.name, "x" .. r.n, "vendor", v.vendor, "ah", v.ah, "craftV", v.craft and v.craft.vendor, "craftA", v.craft and v.craft.ah, "best", v.bestRoute, v.best,
    v.craft and v.craft.vendorVia and ("via " .. v.craft.vendorVia.name .. " by " .. v.craft.vendorVia.char) or "")
end
local t = F:Totals()
print("  totals vendor", t.vendor, "safe", t.safe, "best", t.best, "money", t.money)
step("tracker", function() F:UpdateTracker() end)
print("  tracker shown", F.tracker:IsShown())
step("farm values cached ~30 s", function()
  local V = R.FarmValues
  local calls, work = 0, V.Work
  V.Work = function(self, id) calls = calls + 1; return work(self, id) end
  V.cache = {}
  V:Item(10); V:Item(10); F:Totals(); F:Totals()
  local first = calls
  local gt = GetTime; GetTime = function() return gt() + 31 end
  V:Item(10)
  GetTime = gt
  R:Fire("PRICES_CHANGED"); V:Item(10)
  print("  work calls: first", first, "after 31 s and a price change", calls)
  assert(first == 1 and calls == first + 2, tostring(first) .. " " .. tostring(calls))
  V.Work = work
end)
step("farm page", function() R.Hub:Open("farm"); R.Hub.pages.farm.bar:Select(1) end)
step("pause", function() F:TogglePause() end)
step("stop", function() F:Stop() end)
print("  history", #F.db.history, F.db.history[1] and F.db.history[1].best)
step("history tab", function() R.Hub.pages.farm.bar:Select(2) end)
LOG = {}
step("gold tooltip", function() for _, c in ipairs(R.Strip.cells) do if c.slot.id == "gold" then c.__scripts.OnEnter(c) end end end)
for _, l in ipairs(LOG) do print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end

-- resolutions / header fit
local function needW(win)
  local who = win.who:GetWidth()
  return 40 + who
end
for _, res in ipairs({ {1920,1080}, {1366,768}, {1024,768}, {800,600} }) do
  UIParent.__w, UIParent.__h = res[1], res[2]
  local fs = R:FitScale(912, 700)
  local fits = 912 * fs <= res[1] and 700 * fs <= res[2]
  print(string.format("  %dx%d hub scale %.2f fits=%s", res[1], res[2], fs, tostring(fits)))
  if not fits then table.insert(ERRORS, "hub does not fit " .. res[1] .. "x" .. res[2]) end
end
UIParent.__w, UIParent.__h = 1920, 1080
for _, cols in ipairs({ 4, 6, 8, 10 }) do
  for _, nm in ipairs({ "Nero Wildleaves", "Theodore Thunderhoof-Longname" }) do
    step("header cols=" .. cols .. " " .. nm, function()
      R.modules.bags.db.columns = cols
      R.Bags:Close(); R.Bags:Open(); R.Bags.who.text:SetText(nm); R.Bags:Refresh()
      local f = R.Bags.frame
      local need = 26 + R.Bags.who:GetWidth() + 10 + R.Bags.bagsChip:GetWidth() + R.Bags.bankChip:GetWidth() + R.Bags.mailChip:GetWidth() + 8 + 24+26+2+26+14
      if f:GetWidth() < need - 0.5 then error(string.format("width %d < need %d", f:GetWidth(), need)) end
    end)
  end
end
R.modules.bags.db.columns = 10

print("---- GOLD LEDGER ----")
local GL = R.GoldLedger
MONEY = 100000; GL.Reset()
step("ah spend", function()
  FIRE("AUCTION_HOUSE_SHOW"); MONEY = 90000; FIRE("PLAYER_MONEY"); MONEY = 89700; FIRE("PLAYER_MONEY")
  Enum.AuctionStatus = { Sold = 1 }
  C_AuctionHouse = { GetNumOwnedAuctions = function() return 3 end,
    GetOwnedAuctionInfo = function(i)
      return ({ { status = 1, buyoutAmount = 10000, quantity = 20, itemKey = { itemID = 50 }, itemLink = "|Hitem:50|h[Linen Cloth]|h" },
                { status = 1, buyoutAmount = 8000, quantity = 1, itemKey = { itemID = 60 }, itemLink = "|Hitem:60|h[Woven Bracers]|h" },
                { status = 0, buyoutAmount = 999, quantity = 1, itemKey = { itemID = 60 } } })[i]
    end,
    GetItemKeyInfo = function(k) return { isCommodity = k.itemID == 50 } end }
  FIRE("OWNED_AUCTIONS_UPDATED"); FIRE("AUCTION_HOUSE_CLOSED")
end)
local inc = GL.Incoming(); print("  incoming", inc.sold, inc.soldN, "spent ah", GL.Session().spent.ah)
step("vendor spend", function() FIRE("MERCHANT_SHOW"); MONEY = 89000; FIRE("PLAYER_MONEY"); FIRE("MERCHANT_CLOSED") end)
step("sale message", function() FIRE("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.") end)
print("  pending", GL.Incoming().pending)
-- mailbox with the bracers sale arrived
INBOX = { {} }
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", "Auction successful", 7600 end
function GetInboxInvoiceInfo(i) return "seller", "Woven Bracers" end
step("mail arrives", function() FIRE("MAIL_SHOW") end)
inc = GL.Incoming(); print("  after mail: sold", inc.sold, inc.soldN, "mail", inc.mail, "total", inc.total)
step("collect", function() MONEY = 89000 + 7600; FIRE("PLAYER_MONEY"); INBOX = {}; FIRE("MAIL_INBOX_UPDATE"); FIRE("MAIL_CLOSED") end)
inc = GL.Incoming(); local ses = GL.Session()
print("  after collect: mail", inc.mail, "total", inc.total, "earned ah", ses.earned.ah, "earned mail", ses.earned.mail)
step("strip text + tooltip", function()
  local slot = R.Strip.slots and R.Strip.slots.gold or nil
  local def
  for _, d in pairs(R.Strip.defs or R.Strip.slots or {}) do if d.order == 10 then def = d end end
  def = def or slot
  print("  text:", (def.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  local lines = {}; def.tooltip(lines)
  for _, l in ipairs(lines) do
    if type(l) == "table" then print("   ", ((l[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", ((l[2] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    else print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
  end
end)
step("reload keeps session", function() FIRE("PLAYER_ENTERING_WORLD", false, true); assert(GL.Session().spent.ah == 10300) end)
step("login resets", function() FIRE("PLAYER_ENTERING_WORLD", true, false); assert(GL.SpentTotal() == 0) end)
print("ERRORS:", #ERRORS)
for _, e in ipairs(ERRORS) do print("  ", e) end
print("---- DEALS ----")
local E = R.modules.economy.db
E.flagMin = 1
local d = R.Deals.Check(10)
print("  tangy flag:", d and d.route, d and d.profit, d and d.via and d.via.name, "count", d and d.count)
E.flagMin = 10
print("  tangy at 10c min:", R.Deals.Check(10))
E.flagMin = 1
LOG = {}
step("tooltip flag", function() TIP_FN(GameTooltip, { id = 10 }) end)
for _, l in ipairs(LOG) do if l:find("BUY") or l:find("Buy at") or l:find("listed at") then print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end
local list = R.Deals.ScanAll()
print("  scan deals:", #list)
for _, x in ipairs(list) do print("   ", x.name, x.route, x.buy, x.profit, x.count, x.total) end
step("deals tab", function() R.Hub:Open("economy"); R.Hub.pages.economy.bar:Select(2); R.Hub.pages.economy.tabs[2]:Scan() end)
step("options tab", function() R.Hub.pages.economy.bar:Select(6) end)

-- resolutions / header fit
local function needW(win)
  local who = win.who:GetWidth()
  return 40 + who
end
for _, res in ipairs({ {1920,1080}, {1366,768}, {1024,768}, {800,600} }) do
  UIParent.__w, UIParent.__h = res[1], res[2]
  local fs = R:FitScale(912, 700)
  local fits = 912 * fs <= res[1] and 700 * fs <= res[2]
  print(string.format("  %dx%d hub scale %.2f fits=%s", res[1], res[2], fs, tostring(fits)))
  if not fits then table.insert(ERRORS, "hub does not fit " .. res[1] .. "x" .. res[2]) end
end
UIParent.__w, UIParent.__h = 1920, 1080
for _, cols in ipairs({ 4, 6, 8, 10 }) do
  for _, nm in ipairs({ "Nero Wildleaves", "Theodore Thunderhoof-Longname" }) do
    step("header cols=" .. cols .. " " .. nm, function()
      R.modules.bags.db.columns = cols
      R.Bags:Close(); R.Bags:Open(); R.Bags.who.text:SetText(nm); R.Bags:Refresh()
      local f = R.Bags.frame
      local need = 26 + R.Bags.who:GetWidth() + 10 + R.Bags.bagsChip:GetWidth() + R.Bags.bankChip:GetWidth() + R.Bags.mailChip:GetWidth() + 8 + 24+26+2+26+14
      if f:GetWidth() < need - 0.5 then error(string.format("width %d < need %d", f:GetWidth(), need)) end
    end)
  end
end
R.modules.bags.db.columns = 10

print("---- GOLD LEDGER ----")
local GL = R.GoldLedger
MONEY = 100000; GL.Reset()
step("ah spend", function()
  FIRE("AUCTION_HOUSE_SHOW"); MONEY = 90000; FIRE("PLAYER_MONEY"); MONEY = 89700; FIRE("PLAYER_MONEY")
  Enum.AuctionStatus = { Sold = 1 }
  C_AuctionHouse = { GetNumOwnedAuctions = function() return 3 end,
    GetOwnedAuctionInfo = function(i)
      return ({ { status = 1, buyoutAmount = 10000, quantity = 20, itemKey = { itemID = 50 }, itemLink = "|Hitem:50|h[Linen Cloth]|h" },
                { status = 1, buyoutAmount = 8000, quantity = 1, itemKey = { itemID = 60 }, itemLink = "|Hitem:60|h[Woven Bracers]|h" },
                { status = 0, buyoutAmount = 999, quantity = 1, itemKey = { itemID = 60 } } })[i]
    end,
    GetItemKeyInfo = function(k) return { isCommodity = k.itemID == 50 } end }
  FIRE("OWNED_AUCTIONS_UPDATED"); FIRE("AUCTION_HOUSE_CLOSED")
end)
local inc = GL.Incoming(); print("  incoming", inc.sold, inc.soldN, "spent ah", GL.Session().spent.ah)
step("vendor spend", function() FIRE("MERCHANT_SHOW"); MONEY = 89000; FIRE("PLAYER_MONEY"); FIRE("MERCHANT_CLOSED") end)
step("sale message", function() FIRE("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.") end)
print("  pending", GL.Incoming().pending)
-- mailbox with the bracers sale arrived
INBOX = { {} }
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", "Auction successful", 7600 end
function GetInboxInvoiceInfo(i) return "seller", "Woven Bracers" end
step("mail arrives", function() FIRE("MAIL_SHOW") end)
inc = GL.Incoming(); print("  after mail: sold", inc.sold, inc.soldN, "mail", inc.mail, "total", inc.total)
step("collect", function() MONEY = 89000 + 7600; FIRE("PLAYER_MONEY"); INBOX = {}; FIRE("MAIL_INBOX_UPDATE"); FIRE("MAIL_CLOSED") end)
inc = GL.Incoming(); local ses = GL.Session()
print("  after collect: mail", inc.mail, "total", inc.total, "earned ah", ses.earned.ah, "earned mail", ses.earned.mail)
step("strip text + tooltip", function()
  local slot = R.Strip.slots and R.Strip.slots.gold or nil
  local def
  for _, d in pairs(R.Strip.defs or R.Strip.slots or {}) do if d.order == 10 then def = d end end
  def = def or slot
  print("  text:", (def.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  local lines = {}; def.tooltip(lines)
  for _, l in ipairs(lines) do
    if type(l) == "table" then print("   ", ((l[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", ((l[2] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    else print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
  end
end)
step("reload keeps session", function() FIRE("PLAYER_ENTERING_WORLD", false, true); assert(GL.Session().spent.ah == 10300) end)
step("login resets", function() FIRE("PLAYER_ENTERING_WORLD", true, false); assert(GL.SpentTotal() == 0) end)
print("ERRORS:", #ERRORS)
for _, e in ipairs(ERRORS) do print("  ", e) end
print("---- NODES ----")
local N = R.modules.nodes
step("gather herb", function() FIRE("UNIT_SPELLCAST_SENT", "player", "Peacebloom", "g1", 2366); FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g1", 2366) end)
step("gather same herb again", function() POSX = 0.423; FIRE("UNIT_SPELLCAST_SENT", "player", "Peacebloom", "g2", 2366); FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g2", 2366) end)
step("mine copper", function() POSX = 0.5; FIRE("UNIT_SPELLCAST_SENT", "player", "Copper Vein", "g3", 2575); FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g3", 2575) end)
step("other spell ignored", function() FIRE("UNIT_SPELLCAST_SENT", "player", "Boar", "g4", 133); FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "g4", 133) end)
for _, n in ipairs(N.db.nodes[1429] or {}) do print("  ", n.name, n.kind, n.count, string.format("%.4f %.4f", n.x, n.y)) end
step("map layer draw", function() N.layer.__scripts.OnUpdate(N.layer) end)
local shown = 0; for _, p in ipairs(N.pins or {}) do if p:IsShown() then shown = shown + 1 end end
print("  pins shown", shown)
step("pin hover", function() local p = N.pins[1]; p.__scripts.OnEnter(p) end)
step("nodes page", function() R.Hub:Open("nodes"); R.Hub.pages.nodes.bar:Select(2); R.Hub.pages.nodes.bar:Select(1) end)
do -- the sparkle
  local CV, DEF = {}, { SoftTargetInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteractRange = "10", SoftTargetInteractOnlyInRange = "0", SoftTargetNameplateInteract = "0",
    SoftTargetIconInteract = "1", SoftTargetIconGameObject = "0", nameplateGameObjectMaxDistance = "20" }
  for k, v in pairs(DEF) do CV[k] = v end
  local g, s, guid, name, np, ic, on = GetCVar, SetCVar, UnitGUID, UnitName, C_NamePlate, InCombatLockdown, R.AddOnOn
  local GUID, NAME, PLATE, fight
  GetCVar = function(k) return CV[k] end
  SetCVar = function(k, v) if not fight then CV[k] = v end end
  UnitGUID = function(u) if u == "softinteract" then return GUID end return guid(u) end
  UnitName = function(u) if u == "softinteract" then return NAME end return name(u) end
  C_NamePlate = { GetNamePlateForUnit = function(u) if u == "softinteract" or u == "nameplate9" then return PLATE end end }
  InCombatLockdown = function() return fight or false end
  local function yours() for k, v in pairs(DEF) do assert(CV[k] == v, k .. " " .. tostring(CV[k])) end return true end
  local function near(id, n, plate)
    GUID, NAME, PLATE = id and ("GameObject-0-6925-0-11-" .. id .. "-00001") or nil, n, plate
    FIRE("PLAYER_SOFT_INTERACT_CHANGED", nil, GUID)
  end
  local plate, plate2 = CreateFrame("Frame"), CreateFrame("Frame")
  step("sparkle: off, it touches nothing", function() FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); near(1618, "Peacebloom", plate); assert(yours() and not N.sparkOn and not N.spark) end)
  step("sparkle: on a herb", function()
    N:Spark().sparkHerbs = true; N:SparkleChanged()
    assert(CV.SoftTargetIconGameObject == "1" and CV.nameplateGameObjectMaxDistance == "40" and CV.SoftTargetInteract == "3" and CV.SoftTargetNameplateInteract == "1" and R.db.gameWas.SoftTargetInteract == "1")
    assert(N.sparkOn == plate and N.spark:IsShown() and N.spark:GetParent() == plate)
  end)
  step("sparkle: options are per character, starting from the account's", function()
    local mine, old = R.char.sparkle, N.db.sparkHerbs
    N.db.sparkHerbs, N.db.sparkSize = true, 210
    R.char.sparkle = nil -- another character's first time
    assert(N:Spark().sparkHerbs == true and N:Spark().sparkSize == 210, "starts from the account")
    N:Spark().sparkHerbs = false; N:Spark().sparkSize = 100
    assert(not N:SparkleOn() and N.db.sparkHerbs == true, "off for them only")
    local other = R.char.sparkle
    R.char.sparkle = nil; assert(N:SparkleOn() and N:Spark().sparkSize == 210, "a third is not touched")
    R.char.sparkle = other; assert(not N:SparkleOn() and N:Spark().sparkSize == 100, "and it stays off")
    R.char.sparkle = mine; N.db.sparkHerbs, N.db.sparkSize = old, 160
  end)
  step("sparkle: moves on, ignores other things", function()
    near(2041, nil, plate2); assert(N.sparkOn == plate2, "by number, name hidden")
    near(555, "Mailbox", plate); assert(not N.sparkOn and not N.spark:IsShown())
    near(1731, "Copper Vein", plate); assert(not N.sparkOn, "ore is off")
    N:Spark().sparkOre = true; N:SparkleChanged(); assert(N.sparkOn == plate)
    near(99901, "Strange Vein", plate); assert(N.sparkOn == plate, "by name")
    near(nil); assert(not N.sparkOn)
  end)
  step("sparkle: learns what you gather", function()
    near(99902, "Odd Weed", plate); assert(not N.sparkOn)
    FIRE("UNIT_SPELLCAST_SENT", "player", "Odd Weed", "g9", 2366); FIRE("UNIT_SPELLCAST_FAILED", "player")
    near(99902, "Odd Weed", plate); assert(N.sparkOn == plate and N.db.learned[99902] == "herb")
  end)
  step("sparkle: nameplate late, then recycled", function()
    near(1618, "Peacebloom", nil); assert(not N.sparkOn)
    PLATE = plate; FIRE("NAME_PLATE_UNIT_ADDED", "nameplate9"); assert(N.sparkOn == plate)
    FIRE("NAME_PLATE_UNIT_REMOVED", "nameplate9"); assert(not N.sparkOn and N.spark:GetParent() == UIParent)
  end)
  step("sparkle: hidden values", function()
    local was = issecretvalue
    issecretvalue = function(v) return type(v) == "string" and v:find("^GameObject") ~= nil end
    local ok, err = pcall(near, 1618, "Peacebloom", plate)
    issecretvalue = was; assert(ok, err); assert(not N.sparkOn)
  end)
  step("sparkle: size, test, check", function()
    N:Spark().sparkSize = 200; N:SizeSparkle(); assert(N.spark:GetWidth() == 200); N:Spark().sparkSize = 160
    N:TestSparkle(); assert(N.sparkOn == UIParent); near(nil); assert(N.sparkOn, "the test stays"); FLUSH(); assert(not N.sparkOn)
    SlashCmdList.ROZZAUI("sparklecheck")
  end)
  step("sparkle: your settings come back", function()
    FIRE("PLAYER_LOGOUT"); assert(yours() and not R.db.gameWas)
    FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); assert(CV.SoftTargetInteract == "3" and R.db.gameWas.SoftTargetInteractRange == "10")
    fight = true; N:Spark().sparkHerbs, N:Spark().sparkOre = false, false; N:SparkleChanged(); assert(CV.SoftTargetInteract == "3", "not in a fight")
    fight = false; FIRE("PLAYER_REGEN_ENABLED"); assert(yours() and not R.db.gameWas)
  end)
  step("sparkle: lets go near people, in fights and where you rest", function()
    local dead, rest, isDead, resting = UnitIsDead, IsResting, false, false
    UnitIsDead = function(u) if u == "softinteract" then return isDead end return dead(u) end
    IsResting = function() return resting end
    local function held() return CV.SoftTargetInteract == "3" end
    local function npc() GUID, NAME, PLATE = "Creature-0-6925-0-11-843-00001", "Gina MacGregor", plate; FIRE("PLAYER_SOFT_INTERACT_CHANGED", nil, GUID) end
    N:Spark().sparkHerbs = true; N:SparkleChanged(); near(1618, "Peacebloom", plate); assert(held() and N.sparkOn == plate)
    npc(); assert(yours() and not N.sparkOn and not R.db.gameWas, "let go at once")
    near(nil); FLUSH(); assert(yours(), "standing by them: stays off")
    SlashCmdList.ROZZAUI("sparklecheck")
    FIRE("PLAYER_STARTED_MOVING"); assert(yours()); FLUSH(); assert(held(), "moved on: looks again")
    npc(); assert(yours(), "still them"); FIRE("PLAYER_STOPPED_MOVING"); near(nil); FLUSH(); assert(held(), "was walking when they were picked")
    near(1618, "Peacebloom", plate); assert(N.sparkOn == plate)
    isDead = true; npc(); assert(held(), "a corpse is fine"); isDead = false
    near(1618, "Peacebloom", plate)
    FIRE("PLAYER_REGEN_DISABLED"); fight = true; assert(yours() and not N.sparkOn, "off for the fight")
    fight = false; FIRE("PLAYER_REGEN_ENABLED"); assert(held() and N.sparkOn == plate, "back after it")
    resting = true; FIRE("PLAYER_UPDATE_RESTING"); assert(yours() and not N.sparkOn, "resting")
    resting = false; FIRE("PLAYER_UPDATE_RESTING"); assert(held())
    N:Spark().sparkHerbs = false; N:SparkleChanged(); npc(); assert(yours() and not N.sparkAside, "off: not our business")
    near(nil); UnitIsDead, IsResting = dead, rest
  end)
  step("sparkle: a longer distance of yours stays", function()
    CV.nameplateGameObjectMaxDistance = "60"; N:Spark().sparkHerbs = true; N:SparkleChanged()
    assert(CV.nameplateGameObjectMaxDistance == "60" and R.db.gameWas.nameplateGameObjectMaxDistance == nil)
    N:Spark().sparkHerbs = false; N:SparkleChanged(); assert(CV.nameplateGameObjectMaxDistance == "60")
    CV.nameplateGameObjectMaxDistance = "20"; assert(yours())
  end)
  step("sparkle: waits for GatherGlow", function()
    R.AddOnOn = function(n) return n == "GatherGlow" end
    N:Spark().sparkHerbs = true; N:SparkleChanged(); near(1618, "Peacebloom", plate)
    local shown = N.sparkOn; R.AddOnOn = on; N:Spark().sparkHerbs = false
    assert(yours() and not shown)
  end)
  GetCVar, SetCVar, UnitGUID, UnitName, C_NamePlate, InCombatLockdown, R.AddOnOn = g, s, guid, name, np, ic, on
end

-- resolutions / header fit
local function needW(win)
  local who = win.who:GetWidth()
  return 40 + who
end
for _, res in ipairs({ {1920,1080}, {1366,768}, {1024,768}, {800,600} }) do
  UIParent.__w, UIParent.__h = res[1], res[2]
  local fs = R:FitScale(912, 700)
  local fits = 912 * fs <= res[1] and 700 * fs <= res[2]
  print(string.format("  %dx%d hub scale %.2f fits=%s", res[1], res[2], fs, tostring(fits)))
  if not fits then table.insert(ERRORS, "hub does not fit " .. res[1] .. "x" .. res[2]) end
end
UIParent.__w, UIParent.__h = 1920, 1080
for _, cols in ipairs({ 4, 6, 8, 10 }) do
  for _, nm in ipairs({ "Nero Wildleaves", "Theodore Thunderhoof-Longname" }) do
    step("header cols=" .. cols .. " " .. nm, function()
      R.modules.bags.db.columns = cols
      R.Bags:Close(); R.Bags:Open(); R.Bags.who.text:SetText(nm); R.Bags:Refresh()
      local f = R.Bags.frame
      local need = 26 + R.Bags.who:GetWidth() + 10 + R.Bags.bagsChip:GetWidth() + R.Bags.bankChip:GetWidth() + R.Bags.mailChip:GetWidth() + 8 + 24+26+2+26+14
      if f:GetWidth() < need - 0.5 then error(string.format("width %d < need %d", f:GetWidth(), need)) end
    end)
  end
end
R.modules.bags.db.columns = 10

print("---- GOLD LEDGER ----")
local GL = R.GoldLedger
MONEY = 100000; GL.Reset()
step("ah spend", function()
  FIRE("AUCTION_HOUSE_SHOW"); MONEY = 90000; FIRE("PLAYER_MONEY"); MONEY = 89700; FIRE("PLAYER_MONEY")
  Enum.AuctionStatus = { Sold = 1 }
  C_AuctionHouse = { GetNumOwnedAuctions = function() return 3 end,
    GetOwnedAuctionInfo = function(i)
      return ({ { status = 1, buyoutAmount = 10000, quantity = 20, itemKey = { itemID = 50 }, itemLink = "|Hitem:50|h[Linen Cloth]|h" },
                { status = 1, buyoutAmount = 8000, quantity = 1, itemKey = { itemID = 60 }, itemLink = "|Hitem:60|h[Woven Bracers]|h" },
                { status = 0, buyoutAmount = 999, quantity = 1, itemKey = { itemID = 60 } } })[i]
    end,
    GetItemKeyInfo = function(k) return { isCommodity = k.itemID == 50 } end }
  FIRE("OWNED_AUCTIONS_UPDATED"); FIRE("AUCTION_HOUSE_CLOSED")
end)
local inc = GL.Incoming(); print("  incoming", inc.sold, inc.soldN, "spent ah", GL.Session().spent.ah)
step("vendor spend", function() FIRE("MERCHANT_SHOW"); MONEY = 89000; FIRE("PLAYER_MONEY"); FIRE("MERCHANT_CLOSED") end)
step("sale message", function() FIRE("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.") end)
print("  pending", GL.Incoming().pending)
-- mailbox with the bracers sale arrived
INBOX = { {} }
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", "Auction successful", 7600 end
function GetInboxInvoiceInfo(i) return "seller", "Woven Bracers" end
step("mail arrives", function() FIRE("MAIL_SHOW") end)
inc = GL.Incoming(); print("  after mail: sold", inc.sold, inc.soldN, "mail", inc.mail, "total", inc.total)
step("collect", function() MONEY = 89000 + 7600; FIRE("PLAYER_MONEY"); INBOX = {}; FIRE("MAIL_INBOX_UPDATE"); FIRE("MAIL_CLOSED") end)
inc = GL.Incoming(); local ses = GL.Session()
print("  after collect: mail", inc.mail, "total", inc.total, "earned ah", ses.earned.ah, "earned mail", ses.earned.mail)
step("strip text + tooltip", function()
  local slot = R.Strip.slots and R.Strip.slots.gold or nil
  local def
  for _, d in pairs(R.Strip.defs or R.Strip.slots or {}) do if d.order == 10 then def = d end end
  def = def or slot
  print("  text:", (def.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  local lines = {}; def.tooltip(lines)
  for _, l in ipairs(lines) do
    if type(l) == "table" then print("   ", ((l[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", ((l[2] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    else print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
  end
end)
step("reload keeps session", function() FIRE("PLAYER_ENTERING_WORLD", false, true); assert(GL.Session().spent.ah == 10300) end)
step("login resets", function() FIRE("PLAYER_ENTERING_WORLD", true, false); assert(GL.SpentTotal() == 0) end)
print("ERRORS:", #ERRORS)
for _, e in ipairs(ERRORS) do print("  ", e) end
print("---- SOCIAL ----")
local SO = R.modules.social
print("  override binding:", OVERRIDES["`"])
local T0 = 100000
local realTime = time
time = function() return T0 end
local CASTERS = { [5] = "Player-1-A", [6] = "Player-1-B", [7] = "Player-1-A", [8] = "Player-1-B", [9] = "Player-1-C", [10] = "Player-1-C" }
C_UnitAuras.GetAuraCasterGUID = function(_, id) return CASTERS[id] end
UnitNameFromGUID = function(g) return ({ ["Player-1-A"] = "Anna", ["Player-1-B"] = "Bob", ["Player-1-C"] = "Cleric" })[g] end
local function buff(id, dur) FIRE("UNIT_AURA", "player", { isFullUpdate = false, addedAuras = { { isHelpful = true, auraInstanceID = id, duration = dur } } }) end
EMOTES = {}
step("Anna buffs (30 min)", function() buff(5, 1800) end)
step("Bob 10s later: global cooldown", function() T0 = T0 + 10; buff(6, 1800) end)
step("Anna again 35s later: per-person", function() T0 = T0 + 25; buff(7, 1800) end)
step("Bob 40s later: thanked", function() T0 = T0 + 5; buff(8, 1800) end)
step("paladin aura (no duration) 60s later: skipped", function() T0 = T0 + 60; buff(9, 0) end)
step("short proc (20s) : skipped", function() buff(10, 20) end)
print("  emotes:", table.concat(EMOTES, ", "))
step("reload keeps the limit", function() EMOTES = {}; T0 = T0 + 5; buff(8, 1800); buff(5, 1800) end)
print("  after reload-ish:", table.concat(EMOTES, ", "))

print("  -- thank everyone --")
SO.db.thankEveryone = true; R.char.lastThank = nil; R.char.thanked = {}; R.char.thankTimes = {}
CASTERS[11], CASTERS[12], CASTERS[13] = "Player-1-D", "Player-1-E", "Player-1-F"
local nm = UnitNameFromGUID
UnitNameFromGUID = function(g) return ({ ["Player-1-D"] = "Dana", ["Player-1-E"] = "Eli", ["Player-1-F"] = "Fay" })[g] or nm(g) end
EMOTES = {}
step("three people buff at once", function() FIRE("UNIT_AURA", "player", { isFullUpdate = false, addedAuras = {
  { isHelpful = true, auraInstanceID = 5, duration = 1800 }, { isHelpful = true, auraInstanceID = 6, duration = 1800 }, { isHelpful = true, auraInstanceID = 9, duration = 600 } } }) end)
print("  right away:", table.concat(EMOTES, ", "), "queued", #SO.queue)
step("5s later", function() T0 = T0 + 5; SO.drainTimer = nil; SO:Drain() end)
print("  after 5s:", table.concat(EMOTES, ", "), "queued", #SO.queue)
step("10s later", function() T0 = T0 + 5; SO.drainTimer = nil; SO:Drain() end)
print("  after 10s:", table.concat(EMOTES, ", "), "queued", #SO.queue)
step("same people again", function() T0 = T0 + 6; SO.drainTimer = nil; buff(5, 1800); buff(6, 1800) end)
print("  repeats:", table.concat(EMOTES, ", "))
SO.db.perMinute = 4
step("cap per minute", function() T0 = T0 + 6; SO.drainTimer = nil; FIRE("UNIT_AURA", "player", { isFullUpdate = false, addedAuras = {
  { isHelpful = true, auraInstanceID = 11, duration = 1800 }, { isHelpful = true, auraInstanceID = 12, duration = 1800 } } })
  for i = 1, 3 do T0 = T0 + 6; SO.drainTimer = nil; SO:Drain() end end)
print("  with cap 4/min:", table.concat(EMOTES, ", "), "queued", #SO.queue)
SO.db.thankEveryone = false; SO.db.perMinute = 6
time = realTime
print("  emotes:", table.concat(EMOTES, ", "))
EMOTES = {}
step("wheel open", function() ROZZAui_EmoteWheel("down") end)
step("point at top-right (Cheer)", function() CURX, CURY = 500 + 60, 500 + 100; SO.wheel.__scripts.OnUpdate(SO.wheel) end)
print("  selected:", SO.sel and SO.WHEEL[SO.sel].label)
step("release", function() ROZZAui_EmoteWheel("up") end)
step("cancel in centre", function() CURX, CURY = 500, 500; ROZZAui_EmoteWheel("down"); SO.wheel.__scripts.OnUpdate(SO.wheel); ROZZAui_EmoteWheel("up") end)
print("  emotes:", table.concat(EMOTES, ", "))
step("social page", function() R.Hub:Open("social") end)
step("settings scroll", function() R.Hub.pages.settings = nil; R.Hub:Open("settings") end)

-- resolutions / header fit
local function needW(win)
  local who = win.who:GetWidth()
  return 40 + who
end
for _, res in ipairs({ {1920,1080}, {1366,768}, {1024,768}, {800,600} }) do
  UIParent.__w, UIParent.__h = res[1], res[2]
  local fs = R:FitScale(912, 700)
  local fits = 912 * fs <= res[1] and 700 * fs <= res[2]
  print(string.format("  %dx%d hub scale %.2f fits=%s", res[1], res[2], fs, tostring(fits)))
  if not fits then table.insert(ERRORS, "hub does not fit " .. res[1] .. "x" .. res[2]) end
end
UIParent.__w, UIParent.__h = 1920, 1080
for _, cols in ipairs({ 4, 6, 8, 10 }) do
  for _, nm in ipairs({ "Nero Wildleaves", "Theodore Thunderhoof-Longname" }) do
    step("header cols=" .. cols .. " " .. nm, function()
      R.modules.bags.db.columns = cols
      R.Bags:Close(); R.Bags:Open(); R.Bags.who.text:SetText(nm); R.Bags:Refresh()
      local f = R.Bags.frame
      local need = 26 + R.Bags.who:GetWidth() + 10 + R.Bags.bagsChip:GetWidth() + R.Bags.bankChip:GetWidth() + R.Bags.mailChip:GetWidth() + 8 + 24+26+2+26+14
      if f:GetWidth() < need - 0.5 then error(string.format("width %d < need %d", f:GetWidth(), need)) end
    end)
  end
end
R.modules.bags.db.columns = 10

print("---- GOLD LEDGER ----")
local GL = R.GoldLedger
MONEY = 100000; GL.Reset()
step("ah spend", function()
  FIRE("AUCTION_HOUSE_SHOW"); MONEY = 90000; FIRE("PLAYER_MONEY"); MONEY = 89700; FIRE("PLAYER_MONEY")
  Enum.AuctionStatus = { Sold = 1 }
  C_AuctionHouse = { GetNumOwnedAuctions = function() return 3 end,
    GetOwnedAuctionInfo = function(i)
      return ({ { status = 1, buyoutAmount = 10000, quantity = 20, itemKey = { itemID = 50 }, itemLink = "|Hitem:50|h[Linen Cloth]|h" },
                { status = 1, buyoutAmount = 8000, quantity = 1, itemKey = { itemID = 60 }, itemLink = "|Hitem:60|h[Woven Bracers]|h" },
                { status = 0, buyoutAmount = 999, quantity = 1, itemKey = { itemID = 60 } } })[i]
    end,
    GetItemKeyInfo = function(k) return { isCommodity = k.itemID == 50 } end }
  FIRE("OWNED_AUCTIONS_UPDATED"); FIRE("AUCTION_HOUSE_CLOSED")
end)
local inc = GL.Incoming(); print("  incoming", inc.sold, inc.soldN, "spent ah", GL.Session().spent.ah)
step("vendor spend", function() FIRE("MERCHANT_SHOW"); MONEY = 89000; FIRE("PLAYER_MONEY"); FIRE("MERCHANT_CLOSED") end)
step("sale message", function() FIRE("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.") end)
print("  pending", GL.Incoming().pending)
-- mailbox with the bracers sale arrived
INBOX = { {} }
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", "Auction successful", 7600 end
function GetInboxInvoiceInfo(i) return "seller", "Woven Bracers" end
step("mail arrives", function() FIRE("MAIL_SHOW") end)
inc = GL.Incoming(); print("  after mail: sold", inc.sold, inc.soldN, "mail", inc.mail, "total", inc.total)
step("collect", function() MONEY = 89000 + 7600; FIRE("PLAYER_MONEY"); INBOX = {}; FIRE("MAIL_INBOX_UPDATE"); FIRE("MAIL_CLOSED") end)
inc = GL.Incoming(); local ses = GL.Session()
print("  after collect: mail", inc.mail, "total", inc.total, "earned ah", ses.earned.ah, "earned mail", ses.earned.mail)
step("strip text + tooltip", function()
  local slot = R.Strip.slots and R.Strip.slots.gold or nil
  local def
  for _, d in pairs(R.Strip.defs or R.Strip.slots or {}) do if d.order == 10 then def = d end end
  def = def or slot
  print("  text:", (def.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  local lines = {}; def.tooltip(lines)
  for _, l in ipairs(lines) do
    if type(l) == "table" then print("   ", ((l[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", ((l[2] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    else print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
  end
end)
step("reload keeps session", function() FIRE("PLAYER_ENTERING_WORLD", false, true); assert(GL.Session().spent.ah == 10300) end)
step("login resets", function() FIRE("PLAYER_ENTERING_WORLD", true, false); assert(GL.SpentTotal() == 0) end)
print("ERRORS:", #ERRORS)
for _, e in ipairs(ERRORS) do print("  ", e) end
print("---- 0.6.1 ----")
local TH = R.modules.threat
LOG = {}
step("dps update", function() TH:UpdateDps() end)
print("  dps shown", TH.dpsFrame:IsShown(), "h", TH.dpsFrame:GetHeight())
for _, l in ipairs(LOG) do print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
issecretvalue = function(v) return v == 999 end
DM.combatSources[1].amountPerSecond = 999
LOG = {}
step("dps secret value", function() TH:UpdateDps() end)
for _, l in ipairs(LOG) do print("   ", l) end
issecretvalue = nil
step("dps bars: per-second values against a per-second max", function()
  local saved = DM.combatSources
  DM.combatSources = { { name = "Me Darklotus", amountPerSecond = 400, totalAmount = 40000 }, { name = "Tankard Stone", amountPerSecond = 100, totalAmount = 10000 } }
  DM.maxAmount, DM.maxAmountPerSecond = 40000, nil
  local r = TH.dpsFrame.rows[1]
  local val, hi
  local sv, sm = r.SetValue, r.SetMinMaxValues
  r.SetValue = function(s, v) val = v end
  r.SetMinMaxValues = function(s, a, b) hi = b end
  TH:UpdateDps()
  r.SetValue, r.SetMinMaxValues = sv, sm
  print("  top bar", val, "of", hi)
  assert(val == 400 and hi == 400, "full bar for the top dps")
  DM.combatSources, DM.maxAmount = saved, 12345
end)
step("dps test bars", function() TH:TestDps() end)
step("threat page", function() R.Hub.pages.threat = nil; R.Hub:Open("threat") end)
-- junk
INV[1][5] = { id = 52, count = 3, q = 0 }
MerchantFrame = NEWOBJ("Frame")
step("merchant junk", function()
  MerchantFrame.__shown = false
  for _, t in ipairs(TICKERS) do for i = 1, 8 do if not t.dead then pcall(t.fn) end end end  -- let old runs finish
  MerchantFrame.__shown = true
  FIRE("MERCHANT_SHOW"); FLUSH()
  local t = TICKERS[#TICKERS]; for i = 1, 8 do if not t.dead then t.fn() end end
end)
print("  sold:", table.concat(SOLD, ", "))

-- resolutions / header fit
local function needW(win)
  local who = win.who:GetWidth()
  return 40 + who
end
for _, res in ipairs({ {1920,1080}, {1366,768}, {1024,768}, {800,600} }) do
  UIParent.__w, UIParent.__h = res[1], res[2]
  local fs = R:FitScale(912, 700)
  local fits = 912 * fs <= res[1] and 700 * fs <= res[2]
  print(string.format("  %dx%d hub scale %.2f fits=%s", res[1], res[2], fs, tostring(fits)))
  if not fits then table.insert(ERRORS, "hub does not fit " .. res[1] .. "x" .. res[2]) end
end
UIParent.__w, UIParent.__h = 1920, 1080
for _, cols in ipairs({ 4, 6, 8, 10 }) do
  for _, nm in ipairs({ "Nero Wildleaves", "Theodore Thunderhoof-Longname" }) do
    step("header cols=" .. cols .. " " .. nm, function()
      R.modules.bags.db.columns = cols
      R.Bags:Close(); R.Bags:Open(); R.Bags.who.text:SetText(nm); R.Bags:Refresh()
      local f = R.Bags.frame
      local need = 26 + R.Bags.who:GetWidth() + 10 + R.Bags.bagsChip:GetWidth() + R.Bags.bankChip:GetWidth() + R.Bags.mailChip:GetWidth() + 8 + 24+26+2+26+14
      if f:GetWidth() < need - 0.5 then error(string.format("width %d < need %d", f:GetWidth(), need)) end
    end)
  end
end
R.modules.bags.db.columns = 10

print("---- GOLD LEDGER ----")
local GL = R.GoldLedger
MONEY = 100000; GL.Reset()
step("ah spend", function()
  FIRE("AUCTION_HOUSE_SHOW"); MONEY = 90000; FIRE("PLAYER_MONEY"); MONEY = 89700; FIRE("PLAYER_MONEY")
  Enum.AuctionStatus = { Sold = 1 }
  C_AuctionHouse = { GetNumOwnedAuctions = function() return 3 end,
    GetOwnedAuctionInfo = function(i)
      return ({ { status = 1, buyoutAmount = 10000, quantity = 20, itemKey = { itemID = 50 }, itemLink = "|Hitem:50|h[Linen Cloth]|h" },
                { status = 1, buyoutAmount = 8000, quantity = 1, itemKey = { itemID = 60 }, itemLink = "|Hitem:60|h[Woven Bracers]|h" },
                { status = 0, buyoutAmount = 999, quantity = 1, itemKey = { itemID = 60 } } })[i]
    end,
    GetItemKeyInfo = function(k) return { isCommodity = k.itemID == 50 } end }
  FIRE("OWNED_AUCTIONS_UPDATED"); FIRE("AUCTION_HOUSE_CLOSED")
end)
local inc = GL.Incoming(); print("  incoming", inc.sold, inc.soldN, "spent ah", GL.Session().spent.ah)
step("vendor spend", function() FIRE("MERCHANT_SHOW"); MONEY = 89000; FIRE("PLAYER_MONEY"); FIRE("MERCHANT_CLOSED") end)
step("sale message", function() FIRE("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.") end)
print("  pending", GL.Incoming().pending)
-- mailbox with the bracers sale arrived
INBOX = { {} }
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", "Auction successful", 7600 end
function GetInboxInvoiceInfo(i) return "seller", "Woven Bracers" end
step("mail arrives", function() FIRE("MAIL_SHOW") end)
inc = GL.Incoming(); print("  after mail: sold", inc.sold, inc.soldN, "mail", inc.mail, "total", inc.total)
step("collect", function() MONEY = 89000 + 7600; FIRE("PLAYER_MONEY"); INBOX = {}; FIRE("MAIL_INBOX_UPDATE"); FIRE("MAIL_CLOSED") end)
inc = GL.Incoming(); local ses = GL.Session()
print("  after collect: mail", inc.mail, "total", inc.total, "earned ah", ses.earned.ah, "earned mail", ses.earned.mail)
step("strip text + tooltip", function()
  local slot = R.Strip.slots and R.Strip.slots.gold or nil
  local def
  for _, d in pairs(R.Strip.defs or R.Strip.slots or {}) do if d.order == 10 then def = d end end
  def = def or slot
  print("  text:", (def.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  local lines = {}; def.tooltip(lines)
  for _, l in ipairs(lines) do
    if type(l) == "table" then print("   ", ((l[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "|", ((l[2] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    else print("   ", (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
  end
end)
step("reload keeps session", function() FIRE("PLAYER_ENTERING_WORLD", false, true); assert(GL.Session().spent.ah == 10300) end)
step("login resets", function() FIRE("PLAYER_ENTERING_WORLD", true, false); assert(GL.SpentTotal() == 0) end)
print("---- 0.10.13 FIXES ----")
local function plain(t) return ((t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
step("money parsing", function()
  local S2 = R.Sniper
  local cases = { ["1g 50s"] = 15000, ["1g 50"] = 15000, ["2g5"] = 20500, ["3s 20"] = 320, ["1.5"] = 15000, ["75c"] = 75, ["11s"] = 1100 }
  for t, want in pairs(cases) do assert(S2.ParseMoney(t) == want, t .. " = " .. tostring(S2.ParseMoney(t))) end
  for _, t in ipairs({ "5c 3", "1g 2g", "abc", "" }) do assert(S2.ParseMoney(t) == nil, t) end
end)
step("money in a colour", function()
  local t = R.T.Money(15020, "gain")
  assert(plain(t) == "1g 50s 20c", plain(t))
  assert(t:find("|cff" .. R.T.c.gain.hex .. "1|r", 1, true), t)
end)
step("/rozza on a page-less or switched-off module", function()
  R.Hub:Open("economy")
  SlashCmdList.ROZZAUI("infostrip")
  assert(R.Hub.current == "economy", "opened " .. tostring(R.Hub.current))
  R.Hub:Open("infostrip"); assert(R.Hub.current ~= "infostrip")
  R.db.enabled.nodes = false; R.Hub:Open("nodes"); assert(R.Hub.current ~= "nodes"); R.db.enabled.nodes = nil
end)
step("combat-hide applies at once", function()
  R.db.ui.dockTucked = false
  R.db.ui.hideInCombat = true; R.Dock:SetCombat(true); assert(not R.Dock.frame:IsShown())
  R.Dock:SetCombat(false); assert(R.Dock.frame:IsShown())
end)
step("snipe list: reasons, outlook, warning", function()
  local S2 = R.Sniper
  local E = R.modules.economy.db
  E.priceSource = "goldwright"
  GWDATA[10940] = { mv = 25, min = 20, units = 900 }; GWDATA[10938] = { mv = 120, min = 100, units = 30 }
  S2.AddToList(60, 30, 4, "de")
  assert(S2.Why(60) == "de")
  local o = S2.Outlook(60)
  assert(o and o.what == "DE" and o.worth > 0 and o.main, "no outlook")
  print("  DE now", math.floor(o.worth), "main", R.Prices.Name(o.main.id), o.main.price, "was", o.main.was, "under max 30:", o.under)
  local mainID = o.main.id
  GWDATA[mainID] = GWDATA[mainID] or { mv = o.main.price, min = o.main.price, units = 30 }
  GWDATA[mainID].mv = o.main.price + 50; GWDATA[mainID].min = o.main.price + 50 -- the main mat gets dearer
  o = S2.Outlook(60)
  print("  after rise: DE", math.floor(o.worth), "main", R.Prices.Name(o.main.id), o.main.price, "was", o.main.was)
  assert(o.main.was and o.main.price > o.main.was)
  S2.AddToList(60, 99999, nil, "de"); assert(S2.Outlook(60).under, "no warning") -- max above its worth
  S2.AddToList(60, 30, 4, "de")
  local f = { key = "60", itemID = 60, itemKey = { itemID = 60 }, reason = "list", worth = 30, price = 25, buyout = 25, cost = 25, qty = 1, avail = 3, state = "ready" }
  S2.finds["60"] = f; table.insert(S2.order, 1, "60")
  S2.open = true
  R.SniperUI.Refresh()
  local shown
  for _, r in ipairs(R.SniperUI.panel.rows) do
    if r.find == f then
      shown = true
      print("   row:", (plain(r.info:GetText()):gsub("\n", " / ")), "|", plain(r.profit:GetText()), plain(r.profitNote:GetText()))
      r.__scripts.OnEnter(r)
    end
  end
  assert(shown, "find not shown")
  -- mat trend: re-adding just now took fresh prices: steady, not falling
  o = S2.Outlook(60)
  print("  trend just added:", o.trendFrom, "drop", o.drop and math.floor(o.drop * 100), "falling", o.falling)
  assert(o.drop and math.abs(o.drop) < 0.01 and not o.falling and o.trendFrom == "when added")
  -- main mat falls 30% since added: falling
  local mid = o.main.id; local keep = GWDATA[mid].mv
  GWDATA[mid].mv = math.floor(keep * 0.7); GWDATA[mid].min = GWDATA[mid].mv
  o = S2.Outlook(60)
  print("  trend after fall:", o.trendFrom, "drop", math.floor(o.drop * 100 + 0.5), "falling", o.falling)
  assert(o.falling and o.trendFrom == "when added")
  GWDATA[mid].mv = keep; GWDATA[mid].min = keep
  -- Goldwright 7-day average well above today's price: falling
  for _, m in ipairs(o.mats) do if GWDATA[m.id] then GWDATA[m.id].avg7 = (GWDATA[m.id].mv or 1) * 1.5 end end
  o = S2.Outlook(60)
  print("  trend vs 7-day:", o.trendFrom, "drop", math.floor(o.drop * 100 + 0.5), "falling", o.falling, "worst", R.Prices.Name(o.worst.id))
  assert(o.falling and o.trendFrom == "7-day average" and o.drop > 0.3)
  R.SniperUI.Refresh()
  for _, r in ipairs(R.SniperUI.panel.rows) do
    if r.find == f then
      local note = plain(r.profitNote:GetText())
      print("   falling row note:", note)
      assert(note:find("mats falling"), "no falling note")
      r.__scripts.OnEnter(r)
    end
  end
  -- 7-day average at today's price: steady, ordinary note
  for _, m in ipairs(o.mats) do if GWDATA[m.id] then GWDATA[m.id].avg7 = GWDATA[m.id].mv end end
  o = S2.Outlook(60); assert(not o.falling)
  R.SniperUI.Refresh()
  for _, r in ipairs(R.SniperUI.panel.rows) do if r.find == f then print("   steady row note:", plain(r.profitNote:GetText())); assert(plain(r.profitNote:GetText()) == "DE profit each") end end
  for _, m in ipairs(o.mats) do if GWDATA[m.id] then GWDATA[m.id].avg7 = nil end end
  S2.Drop("60")
  S2.SetWhy(60, "vendor"); assert(S2.Why(60) == "vendor" and not (E.snipeAdded or {})[60])
  S2.SetWhy(60, "want"); assert(S2.Why(60) == "want" and E.snipeWhy[60] == nil and S2.Outlook(60) == nil)
end)
step("snipe tab: reason button and remove (x)", function()
  local S2 = R.Sniper
  local E = R.modules.economy.db
  S2.AddToList(60, 30, nil, "de")
  R.Hub.pages.economy = nil; R.Hub:Open("economy"); R.Hub.pages.economy.bar:Select(4)
  local host = R.Hub.pages.economy.tabs[4]
  host:Fill()
  local list
  for k = 1, 10 do local n, v = debug.getupvalue(host.Fill, k); if n == "list" then list = v end end
  assert(list, "no list")
  for i, it in ipairs(list.items) do if it.id == 60 then list.offset = i - 1 end end
  list:Refresh()
  local row
  for _, r in ipairs(list.rows) do local it = rawget(r, "item"); if type(it) == "table" and it.id == 60 then row = r end end
  assert(row, "no row for 60")
  print("   list row:", plain(row.name:GetText()), "|", plain(row.why.label:GetText()))
  row.why.__scripts.OnClick(row.why); assert(S2.Why(60) == "vendor", S2.Why(60))
  row.x.__scripts.OnClick(row.x)
  assert(not (E.snipeList or {})[60], "not removed")
end)
step("gold tooltip: AH net line", function()
  local GL = R.GoldLedger
  local ses = GL.Session(); ses.spent.ah = 58736; ses.earned.ah = 8107
  local c = GL.Char(); c.sold = { { name = "Soul Dust", net = 18592, qty = 1 } }; c.mail, c.mailN = 0, 0
  local def; for _, d in ipairs(R.Strip.slots) do if d.id == "gold" then def = d end end
  local lines = {}; def.tooltip(lines)
  local found
  for _, l in ipairs(lines) do
    local left = type(l) == "table" and plain(l[1]) or plain(l)
    if left:find("Short by") or left:find("Incoming profit") then error("old line still there") end
    if left == "AH net this session" then found = plain(l[2]); print("   AH net:", found) end
    if left:find("spent ") then print("   ", left) end
  end
  assert(found and found:find("3g 20s 37c"), tostring(found))
end)
step("farm: unequipped gear and disenchants aren't loot", function()
  local F = R.modules.farm
  local savedScan, savedGT = R.BagData.Scan, GetTime
  local now = 500000
  GetTime = function() return now end
  local bag = { { id = 500, count = 1 } }
  local wasOpen = {}
  for _, n in ipairs({ "MerchantFrame", "AuctionHouseFrame" }) do if _G[n] and _G[n]:IsShown() then wasOpen[n] = true; _G[n]:Hide() end end
  R.BagData.Scan = function() return bag end
  F:Start()
  now = now + 100
  bag = { { id = 500, count = 1 }, { id = 501, count = 1 } }
  FIRE("PLAYER_EQUIPMENT_CHANGED", 5, true); F:OnBags()
  assert(not R.char.farm.items[501], "gear counted")
  now = now + 100
  FIRE("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 13262)
  bag = { { id = 500, count = 1 }, { id = 501, count = 1 }, { id = 10940, count = 3 } }
  F:OnBags()
  assert(not R.char.farm.items[10940], "disenchant counted")
  now = now + 100
  bag = { { id = 500, count = 1 }, { id = 501, count = 1 }, { id = 10940, count = 3 }, { id = 10, count = 2 } }
  F:OnBags()
  local open = {}
  for _, n in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame", "AuctionFrame", "ProfessionsFrame", "TradeSkillFrame", "CraftFrame", "GuildBankFrame", "BankFrame" }) do
    if _G[n] and _G[n].IsShown and _G[n]:IsShown() then open[#open + 1] = n end
  end
  R.BagData.Scan, GetTime = savedScan, savedGT
  for n in pairs(wasOpen) do _G[n]:Show() end
  assert(R.char.farm.items[10] == 2, "real loot not counted; running " .. tostring(F:Running()) .. " atBank " .. tostring(R.Bags.atBank) .. " open " .. table.concat(open, ","))
  F:Stop()
end)
step("sniper keeps a find you're buying past the cap", function()
  local S2 = R.Sniper
  local CAP = S2.MAX_FINDS
  S2.finds, S2.order = {}, {}
  for i = 1, CAP do local k = "k" .. i; S2.finds[k] = { key = k, itemID = 1000 + i, state = "ready", reason = "de", price = 10, cost = 10, qty = 1 }; table.insert(S2.order, 1, k) end
  S2.finds.k1.state = "buying" -- the oldest
  local k = "k" .. (CAP + 1)
  S2.finds[k] = { key = k, itemID = 2000, state = "ready", reason = "de", price = 10, cost = 10, qty = 1 }; table.insert(S2.order, 1, k)
  S2.Check({})
  assert(S2.finds.k1, "dropped the one being bought"); assert(not S2.finds.k2 and #S2.order == CAP, "#order " .. #S2.order)
  S2.finds, S2.order = {}, {}
end)
step("sniper never drops snipe-list finds for disenchant ones", function()
  local S2 = R.Sniper
  S2.finds, S2.order = {}, {}
  S2.finds.mine = { key = "mine", itemID = 3000, state = "ready", reason = "list", price = 10, worth = 12, profit = 2, qty = 1 }
  table.insert(S2.order, "mine") -- the oldest
  for i = 1, S2.MAX_FINDS + 5 do local k = "d" .. i; S2.finds[k] = { key = k, itemID = 3100 + i, state = "ready", reason = "de", price = 10, profit = 5000, qty = 1 }; table.insert(S2.order, 1, k) end
  S2.Check({})
  local first = S2.List()[1]
  print("  kept mine:", S2.finds.mine ~= nil, "first in list:", first and first.reason, "finds", #S2.order)
  assert(S2.finds.mine and first.reason == "list")
  -- panel: section headers, more finds than fit, wheel scrolls
  R.SniperUI.BuildPanel(); local p = R.SniperUI.panel
  p.offset = 0; R.SniperUI.Refresh()
  local head = p.rows[1].head:GetText()
  p.list.__scripts.OnMouseWheel(p.list, -1)
  print("  first row:", (head or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), " offset after wheel:", p.offset)
  assert(head and head:find("snipe list") and p.offset > 0)
  S2.finds, S2.order = {}, {}
  R.SniperUI.Refresh()
end)
step("bag free cell avoids profession bags", function()
  local saved = C_Container.GetContainerNumFreeSlots
  C_Container.GetContainerNumFreeSlots = function(bag) return 2, bag == 0 and 32 or 0 end -- backpack pretends to be a herb bag
  R.Bags:Open()
  C_Container.GetContainerNumFreeSlots = saved
  R.Bags:Close()
end)
step("alt item shift-click", function()
  local b = R.Bags:Cached(1); b.entry = { id = 10, link = "|Hitem:10|h[x]|h" }
  b.__scripts.OnClick(b)
end)
step("bags: only what you just picked up glows", function()
  local D, Bags, savedInv = R.BagData, R.Bags, INV
  local savedGID = GetInventoryItemID
  INV = {}
  for _, b in ipairs(D.BAGS) do INV[b] = { size = b < 2 and 16 or 0 } end
  local WORN = 51
  GetInventoryItemID = function(_, inv) if inv == 16 then return WORN end end
  INV[0][1] = { id = 50, count = 20, q = 1 }; INV[0][2] = { id = 50, count = 7, q = 1 }; INV[0][3] = { id = 20, count = 4, q = 1 }
  Bags:EnsureButtons(D.BAGS)
  for _, bag in ipairs({ 0, 1 }) do for _, b in pairs(Bags.Pool.secure[bag]) do b.NewItemTexture = NEWOBJ("Texture"); b.rglow = nil end end
  local function btn(bag, slot) return Bags.Pool.secure[bag][slot] end
  local function glowing()
    local n, at = 0, nil
    for _, c in ipairs(Bags.cells) do if c.btn.rglow then n = n + 1; at = c.btn end end
    return n, at
  end
  local ok, err = pcall(function()
    FIRE("PLAYER_ENTERING_WORLD", true, false)
    FIRE("BAG_UPDATE_DELAYED") -- bags filling in during the load
    Bags:Open()
    assert(glowing() == 0, "logged in: nothing is new")
    FLUSH(); Bags:Refresh(); assert(glowing() == 0, "settled: still nothing")
    INV[0][2].count = 9; FIRE("BAG_UPDATE_DELAYED"); FLUSH()
    local n, at = glowing(); assert(n == 1 and at == btn(0, 2), "looted 2 cloth: the smaller stack glows")
    at.__scripts.OnEnter(at); assert(glowing() == 0, "pointed at it: seen")
    INV[0][1], INV[1][4] = nil, INV[0][1]; FIRE("BAG_UPDATE_DELAYED"); FLUSH(); assert(glowing() == 0, "moved a stack: not new")
    INV[1][5] = { id = 51, count = 1, q = 2 }; WORN = 52; FIRE("BAG_UPDATE_DELAYED"); FLUSH()
    assert(glowing() == 0, "took a weapon off: not new")
    INV[1][6] = { id = 10, count = 1, q = 1 }; FIRE("BAG_UPDATE_DELAYED"); FLUSH(); n, at = glowing(); assert(n == 1 and at == btn(1, 6), "new item glows")
    INV[1][6] = nil; FIRE("BAG_UPDATE_DELAYED"); FLUSH(); assert(glowing() == 0 and next(D.fresh) == nil, "gone again")
    INV[1][6] = { id = 10, count = 1, q = 1 }; FIRE("BAG_UPDATE_DELAYED"); FLUSH(); assert(glowing() == 1)
    Bags:Close(); Bags:Open(); assert(glowing() == 1, "closed the bags: still new")
    D.fresh = {}; D.LoadFresh(); Bags:Refresh(); assert(glowing() == 1, "logged out and in: still new")
    FIRE("PLAYER_ENTERING_WORLD", true, false); FLUSH(); Bags:Refresh(); assert(glowing() == 1, "and after the loading screen, nothing else")
    btn(1, 6).__scripts.OnEnter(btn(1, 6)); assert(glowing() == 0, "pointed at it: seen")
    Bags:Close()
    INV[1][8] = { id = 20, count = 1, q = 1 }; FIRE("BAG_UPDATE_DELAYED"); FLUSH()
    INV[1][9] = { id = 31, count = 1, q = 1 }; FIRE("BAG_UPDATE_DELAYED"); FLUSH()
    INV[1][10] = { id = 30, count = 1, q = 1 }; FIRE("BAG_UPDATE_DELAYED"); FLUSH()
    Bags:Open(); FLUSH(); assert(glowing() == 3, "three looted with the bags closed: all three glow, got " .. glowing())
    INV[1][11] = { id = 10, count = 1, q = 1 }; FIRE("BAG_UPDATE_DELAYED"); FLUSH(); assert(glowing() == 4, "a fourth with them open")
    INV[1][8], INV[1][9], INV[1][10], INV[1][11] = nil, nil, nil, nil; FIRE("BAG_UPDATE_DELAYED"); FLUSH()
    for _, at in ipairs({ btn(1, 6), btn(0, 3) }) do at.__scripts.OnEnter(at) end
    assert(glowing() == 0, "pointed at both")
    Bags.atBank = true; INV[1][7] = { id = 2692, count = 5, q = 1 }; FIRE("BAG_UPDATE_DELAYED"); FLUSH(); Bags.atBank = false
    FIRE("BAG_UPDATE_DELAYED"); FLUSH(); assert(glowing() == 0, "out of the bank: not new")
    INV[2] = { size = 8, [1] = { id = 30, count = 2, q = 1 } }; FIRE("BAG_UPDATE_DELAYED"); FLUSH(); assert(glowing() == 0, "a bag filled in late: not new")
  end)
  Bags.atBank = false; Bags:Close()
  INV, GetInventoryItemID = savedInv, savedGID
  FIRE("BAG_UPDATE_DELAYED"); FLUSH()
  assert(ok, err)
end)
step("error log: kept, counted, shown", function()
  local kept = {}
  for i, e in ipairs(R.errors) do kept[i] = e end
  local before = #R.errors
  print("  errors kept during the tests: " .. before)
  for _, e in ipairs(R.errors) do print("    " .. e.where .. " x" .. e.n .. ": " .. e.text) end
  wipe(R.errors)
  assert(R.errors == R.db.errors, "the saved list")
  R:On("TEST_EVENT", function() error("boom") end)
  FIRE("TEST_EVENT"); FIRE("TEST_EVENT")
  assert(#R.errors == 1 and R.errors[1].n == 2 and R.errors[1].where == "TEST_EVENT" and R.errors[1].text:find("boom"), "same error counted")
  R:After(0, function() error("late") end); FLUSH()
  assert(#R.errors == 2 and R.errors[2].where == "timer" and R.errors[2].text:find("late"), "timers too")
  for i = 1, 30 do R:Error("many", "n" .. i) end
  assert(#R.errors == 20 and R.errors[20].text == "n30", "the last 20")
  SlashCmdList.ROZZAUI("errors")
  assert(R.errorBox:IsShown() and R.errorBox.box:GetText():find("n30") and R.errorBox.box:GetText():find("n30") < R.errorBox.box:GetText():find("n29"), "newest first")
  SlashCmdList.ROZZAUI("errors clear"); assert(#R.errors == 0 and not R.errorBox:IsShown())
  assert(before == 0, before .. " errors were kept while the tests ran (listed above)")
end)
step("prices are kept until they change", function()
  local P, gw, auc = R.Prices, Goldwright, AucAdvanced
  local keepSource = R.modules.economy.db.priceSource
  local ok, err = pcall(function()
    Goldwright = nil
    local asked, at, price = 0, 1000, 50
    AucAdvanced = { Const = {}, API = {
      QueryImage = function(q) if q.itemId == 777 then asked = asked + 1 end return { { [17] = price, [11] = 1, [20] = "X" } } end,
      GetMarketValue = function() return 53 end,
      GetScanStats = function() return { ImageUpdated = at } end } }
    for _ = 1, 50 do assert(P.AHMin(777) == 50) end
    assert(asked == 1, "asked the addon once, not " .. asked)
    price = 40; R:Fire("PRICES_CHANGED"); assert(P.AHMin(777) == 40 and asked == 2, "a setting changed")
    price = 30; at = 2000
    local g = GetTime; GetTime = function() return g() + 5 end
    local m = P.AHMin(777); GetTime = g
    assert(m == 30, "new scan data is noticed")
  end)
  Goldwright, AucAdvanced = gw, auc
  R.modules.economy.db.priceSource = keepSource
  P.Forget()
  assert(ok, err)
end)
step("sniper looks at each result once a pass", function()
  local S2 = R.Sniper
  local judged, savedJudge = 0, S2.Judge
  local AH
  for i = 1, 20 do local k, v = debug.getupvalue(S2.OnBrowse, i); if k == "AH" then AH = v end end
  local savedGet, savedFull, savedSend = AH.GetBrowseResults, AH.HasFullBrowseResults, S2.Send
  local n, full = 0, false
  AH.GetBrowseResults = function() local l = {}; for i = 1, n do l[i] = { itemKey = { itemID = 50000 + i }, minPrice = 100, totalQuantity = 1 } end return l end
  AH.HasFullBrowseResults = function() return full end
  S2.Send = function() end
  S2.Judge = function() judged = judged + 1 end
  local w, o = S2.watching, S2.browseOurs
  S2.watching, S2.browseOurs = true, true
  local ok, err = pcall(function()
    for pass = 1, 2 do
      S2.inPass = true; full = false; judged = 0
      for page = 1, 16 do n = page * 500; full = page == 16; S2.OnBrowse() end
      assert(judged == 8000, "pass " .. pass .. " judged " .. judged)
      S2.inPass = true
    end
    -- the events come twice for a page: the second has nothing new
    judged, full, n = 0, false, 500; S2.OnBrowse(); S2.OnBrowse(); assert(judged == 500, "same page twice: " .. judged)
  end)
  AH.GetBrowseResults, AH.HasFullBrowseResults, S2.Send, S2.Judge = savedGet, savedFull, savedSend, savedJudge
  S2.watching, S2.browseOurs, S2.inPass = w, o, false
  assert(ok, err)
end)
step("shopping: tooltips use a list made in the background", function()
  local SH = R.Shopping
  SH.Build(true)
  local id = next(SH.byID)
  R:Fire("RECIPES_UPDATED")
  local calls, saved = 0, R.Disenchant.Value
  R.Disenchant.Value = function(...) calls = calls + 1; return saved(...) end
  local e = SH.For(id or 50)
  assert(calls == 0, "nothing worked out while the tooltip is drawn")
  assert(id == nil or (e and e.id == id), "the last answer meanwhile")
  FLUSH(); for _ = 1, 40 do FLUSH() end
  R.Disenchant.Value = saved
  assert(SH.cache and not SH.job and SH.gen == R.Prices.gen, "ready again")
end)
step("info strip only touches what changed", function()
  local st = R.Strip
  st:Apply()
  local reads, sets, places = 0, 0, 0
  local savedDur = GetInventoryItemDurability
  GetInventoryItemDurability = function(...) reads = reads + 1; return savedDur(...) end
  local undo = {}
  for _, c in ipairs(st.cells) do
    local c0 = c
    c.text.SetText = function(s, t) sets = sets + 1; s.__text = t or "" end
    c.SetPoint = function() places = places + 1 end
    undo[#undo + 1] = function() c0.text.SetText = nil; c0.SetPoint = nil end
  end
  st.ticks = 0
  for _ = 1, 10 do st:Update() end
  print("  ten quiet seconds: durability reads", reads, "texts set", sets, "moves", places)
  local quiet = reads == 0 and sets <= 2 and places == 0
  FIRE("UPDATE_INVENTORY_DURABILITY"); st:Update()
  local after = reads
  for _, u in ipairs(undo) do u() end
  GetInventoryItemDurability = savedDur
  assert(quiet, "touched something with nothing new")
  assert(after == 18, "damaged gear is read once: " .. after)
end)
step("bags are scanned once for bags and farming", function()
  local F = R.modules.farm
  F:Start()
  local n, saved = 0, R.BagData.Scan
  R.BagData.Scan = function(...) n = n + 1; return saved(...) end
  FIRE("BAG_UPDATE_DELAYED")
  R.BagData.Scan = saved
  F:Stop()
  assert(n == 1, "scans: " .. n)
end)
step("other people's buffs don't reach us", function()
  local n, saved = 0, R.modules.procs.ScanAuras
  R.modules.procs.ScanAuras = function(...) n = n + 1; return saved(...) end
  FIRE("UNIT_AURA", "nameplate4", {}); local other = n
  FIRE("UNIT_AURA", "player", {})
  R.modules.procs.ScanAuras = saved
  assert(other == 0 and n >= 1, other .. " " .. n)
end)
step("procs rest when nothing is up", function()
  local P2 = R.modules.procs
  local asks = 0
  local undo = {}
  for _, k in ipairs({ "GetSpellInfo", "GetSpellPowerCost" }) do
    local f = C_Spell[k]
    if f then C_Spell[k] = function(...) asks = asks + 1; return f(...) end; undo[#undo + 1] = function() C_Spell[k] = f end end
  end
  local gt, now = GetTime, 900000
  GetTime = function() return now end
  local savedActive, savedTrace = P2.active, P2.trace
  P2.active, P2.trace, P2.holding, P2.holdingC, P2.holdingM, P2.nextCost = {}, nil, false, false, false, 0
  local combat = InCombatLockdown
  local ok, err = pcall(function()
    local scans, sc = 0, P2.ScanCosts
    P2.ScanCosts = function(...) scans = scans + 1; return sc(...) end
    undo[#undo + 1] = function() P2.ScanCosts = sc end
    local function run(sec) for _ = 1, sec * 60 do now = now + 1 / 60; P2.holder.__scripts.OnUpdate(P2.holder, 1 / 60) end end
    run(10); local calm = scans
    InCombatLockdown = function() return true end
    FIRE("PLAYER_REGEN_DISABLED"); scans = 0
    run(10); local fight = scans
    InCombatLockdown = combat
    print("  looks in 10 s: resting", calm, "in a fight", fight, "| spell calls", asks)
    assert(calm <= 6 and fight >= 38, "resting " .. calm .. " fight " .. fight)
    -- a burst of the same event in one frame: once now, once next frame
    FLUSH(); scans = 0
    for _ = 1, 20 do FIRE("SPELL_UPDATE_USABLE") end
    assert(scans == 1, "burst scans " .. scans)
    FLUSH(); assert(scans == 2, "and the frame after")
  end)
  InCombatLockdown = combat
  GetTime = gt; P2.active, P2.trace, P2.nextCost = savedActive, savedTrace, 0
  for _, u in ipairs(undo) do u() end
  assert(ok, err)
end)
do
  local MV = R.Move
  -- a frame that knows where it is: SetPoint is worked out against the screen (1920x1080)
  local function real(f, w, h, scale)
    f.__w, f.__h, f.GetScale = w, h, function() return scale or 1 end
    f.GetEffectiveScale = f.GetScale
    f.SetPoint = function(s, p, rel, rp, x, y)
      s.at = { p, rp, x, y }
      local sw, sh = 1920 / (scale or 1), 1080 / (scale or 1)
      local function edge(name, W_, H_) return name:find("LEFT") and 0 or name:find("RIGHT") and W_ or W_ / 2, name:find("BOTTOM") and 0 or name:find("TOP") and H_ or H_ / 2 end
      local sx, sy = edge(rp, sw, sh)
      local fx, fy = edge(p, w, h)
      s.l, s.b = sx + x - fx, sy + y - fy
    end
    f.GetLeft = function(s) return s.l end
    f.GetRight = function(s) return s.l + s.__w end
    f.GetBottom = function(s) return s.b end
    f.GetTop = function(s) return s.b + s.__h end
    f.GetCenter = function(s) return s.l + s.__w / 2, s.b + s.__h / 2 end
  end
  local function undo(f) for _, k in ipairs({ "GetScale", "GetEffectiveScale", "SetPoint", "GetLeft", "GetRight", "GetBottom", "GetTop", "GetCenter" }) do f[k] = nil end end

  step("every movable piece is registered with what it needs", function()
    local want = { "hub", "dock", "strip", "breath", "buffs", "finder", "flight", "skull", "procs", "brackets", "pips", "threat", "dps", "farm", "bags", "bank" }
    for _, id in ipairs(want) do local d = MV.byId[id]; assert(d and d.label and (d.at or d.get), id) end
    assert(#MV.list == #want, "count " .. #MV.list)
    for _, id in ipairs({ "dock", "strip", "buffs", "procs", "brackets", "pips", "threat", "dps" }) do assert(MV.byId[id].frame, id .. " attached") end
  end)
  step("dragging saves from the nearest corner, at any scale", function()
    local d, f = MV.byId.threat, R.modules.threat.frame
    local saved = R.modules.threat.db.pos
    R.modules.threat.db.pos = {}
    for _, scale in ipairs({ 1, 0.8, 1.25 }) do
      real(f, 230, 100, scale)
      MV.Reset("threat"); assert(f.at[1] == "BOTTOMRIGHT" and f.at[3] == -330 and f.at[4] == 240)
      f.__scripts.OnDragStart(f)
      f.l, f.b = 30, 1080 / scale - 100 - 40 -- dropped 30 in and 40 down from the top left
      f.__scripts.OnDragStop(f)
      local p = R.modules.threat.db.pos
      assert(p[1] == "TOPLEFT" and p[2] == "TOPLEFT" and p[3] == 30 and p[4] == -40, scale .. ": " .. table.concat(p, " "))
      assert(f.l == 30 and f.b == 1080 / scale - 140, "stays where it was dropped")
    end
    undo(f); R.modules.threat.db.pos = saved
  end)
  step("spots saved the old way still count", function()
    local f, T2 = R.modules.threat.frame, R.modules.threat
    local saved = T2.db.pos
    real(f, 230, 100)
    T2.db.pos = { point = "LEFT", relPoint = "LEFT", x = 55, y = 7 }; MV.Place("threat")
    assert(f.at[1] == "LEFT" and f.at[3] == 55 and f.at[4] == 7)
    MV.Reset("threat"); assert(f.at[1] == "BOTTOMRIGHT")
    undo(f); T2.db.pos = saved
  end)
  step("dock slides up and down only; strip keeps its top anchor", function()
    local f, g = R.Dock.frame, R.Strip.frame
    local ui = R.db.ui
    local a, b, c = ui.dockY, ui.stripX, ui.stripY
    real(f, 44, 400); real(g, 300, 26)
    MV.Place("dock"); MV.Place("strip")
    SHIFT = false; f.__scripts.OnDragStart(f); f.l = 500; f.__scripts.OnDragStop(f); assert(ui.dockY == a, "needs Shift")
    MV.Place("dock")
    SHIFT = true
    f.__scripts.OnDragStart(f); f.l, f.b = 700, 1080 - 400 - 300; f.__scripts.OnDragStop(f)
    assert(ui.dockY == -300 and f.at[1] == "TOPRIGHT" and f.at[3] == -10, "dock " .. ui.dockY)
    g.__scripts.OnDragStart(g); g.l, g.b = 960 - 150 + 80, 1080 - 26 - 50; g.__scripts.OnDragStop(g)
    assert(ui.stripX == 80 and ui.stripY == -50, ui.stripX .. " " .. ui.stripY)
    SHIFT = nil
    MV.Reset("dock"); MV.Reset("strip"); assert(ui.dockY == -196 and ui.stripX == 0 and ui.stripY == -12)
    undo(f); undo(g); ui.dockY, ui.stripX, ui.stripY = a, b, c
  end)
  step("move mode: a box over each piece, dragging one moves it", function()
    SlashCmdList.ROZZAUI("move")
    assert(MV.active and MV.panel:IsShown() and not (R.Hub.frame and R.Hub.frame:IsShown()))
    local shown = {}
    for _, d in ipairs(MV.list) do if d.box and d.box.used then shown[#shown + 1] = d.id end end
    print("  boxes:", table.concat(shown, " "))
    assert(not (MV.byId.bags.box or MV.byId.hub.box), "windows have a title bar")
    assert(not (MV.byId.skull.box and MV.byId.skull.box.used), "skull is for priests")
    for _, id in ipairs({ "dock", "strip", "buffs", "breath", "procs", "brackets", "pips", "threat", "dps", "flight", "farm" }) do
      assert(MV.byId[id].box and MV.byId[id].box.used, "no box for " .. id)
    end
    local PM = R.modules.procs
    local d, f = MV.byId.brackets, PM.holder
    real(f, 440, 322); MV.Reset("brackets")
    real(d.box, 150, 30); MV.Sync()
    d.box.l, d.box.b = 960 - 75, 580 - 15 -- over the middle of the brackets
    d.box.__scripts.OnDragStart(d.box)
    d.box.l, d.box.b = d.box.l + 25, d.box.b - 60
    d.box.__scripts.OnDragStop(d.box)
    local p = PM.db.bracketPos
    assert(p[1] == "CENTER" and p[3] == 25 and p[4] == -20, table.concat(p, " "))
    d.box.__scripts.OnMouseUp(d.box, "RightButton")
    assert(#PM.db.bracketPos == 0 and f.at[4] == 40, "right-click puts it back")
    undo(f); undo(d.box)
    MV.panel:Hide()
    assert(not MV.active and not d.box:IsShown(), "closing the panel ends it")
  end)
  step("move mode ends when a fight starts, and won't start in one", function()
    MV.Start(); assert(MV.active)
    FIRE("PLAYER_REGEN_DISABLED"); assert(not MV.active and not MV.panel:IsShown())
    FIRE("PLAYER_REGEN_ENABLED")
    local c = InCombatLockdown; InCombatLockdown = function() return true end
    MV.Start(); local on = MV.active
    local pos = R.modules.finder.db.pos; R.modules.finder.db.pos = { "LEFT", "LEFT", 9, 9 }
    SlashCmdList.ROZZAUI("reset"); local kept = R.modules.finder.db.pos[3] == 9
    InCombatLockdown = c; R.modules.finder.db.pos = pos
    assert(not on and kept)
  end)
  step("reset puts everything back, built or not", function()
    local FL, HU = R.modules.flight, R.db.ui
    FL.db.pos = { "LEFT", "LEFT", 9, 9 }; HU.hub = { point = "TOP", relPoint = "TOP", x = 1, y = 1 }
    R.modules.bags.db.bankPos = { point = "TOP", relPoint = "TOP", x = 1, y = 1 }; HU.dockY = -20
    SlashCmdList.ROZZAUI("reset")
    assert(not FL.db.pos[1] and not HU.hub.point and not R.modules.bags.db.bankPos.point and HU.dockY == -196)
  end)
end
do
  local PO = R.modules.procs
  local cls = PO:MyClass()
  local n0 = #cls.procs
  local st = PO.OwnStore()
  st.mine, st.recent = {}, {}
  step("own procs: short buffs you get are remembered, others aren't", function()
    FIRE("UNIT_AURA", "player", { addedAuras = {
      { name = "Berserker's Boon", spellId = 991001, duration = 12, icon = 77, sourceUnit = "player", auraInstanceID = 9001 },
      { name = "Arcane Intellect", spellId = 991002, duration = 1800, sourceUnit = "player" },
      { name = "Renew", spellId = 991003, duration = 15, sourceUnit = "party1" },
      { name = "Drink", spellId = 991004, duration = 30, sourceUnit = "player" },
      { name = "Endless", spellId = 991005, duration = 0, sourceUnit = "player" },
      { name = "Sapped", spellId = 991006, duration = 20, isHarmful = true } } })
    assert(#st.recent == 1 and st.recent[1].name == "Berserker's Boon" and st.recent[1].dur == 12)
    for i = 1, 20 do FIRE("UNIT_AURA", "player", { addedAuras = { { name = "Buff " .. i, spellId = 992000 + i, duration = 5 } } }) end
    assert(#st.recent == 12 and st.recent[1].name == "Buff 20", "keeps the last 12")
  end)
  step("own procs: hidden buffs in a fight are left alone", function()
    local s = issecretvalue
    local hid = setmetatable({}, { __eq = function() error("compared a secret") end, __lt = function() error("compared a secret") end })
    issecretvalue = function(v) return v == nil and false or rawequal(v, hid) end
    local ok, err = pcall(PO.NoticeAdded, PO, { addedAuras = { { name = hid, spellId = hid, duration = hid, sourceUnit = hid } } })
    PO:NoticeAdded({ addedAuras = hid }); PO:NoticeAdded(hid)
    issecretvalue = s
    assert(ok, err); assert(#st.recent == 12)
  end)
  step("own procs: added from the list, shows on its bracket", function()
    st.recent = { { name = "Berserker's Boon", id = 991001, icon = 77, dur = 12, at = time() } }
    local p = assert(PO:AddOwn("Berserker's Boon", 991001, 77, 12))
    assert(#cls.procs == n0 + 1 and #st.mine == 1 and p.art == "arcane" and p.side == "left")
    local again, why = PO:AddOwn("Berserker's Boon", 991001); assert(not again and why:find("already"))
    local built, why2 = PO:AddOwn("Clearcasting", 1); assert(not built and why2:find("Clearcasting"))
    local by = C_UnitAuras.GetPlayerAuraBySpellID
    C_UnitAuras.GetPlayerAuraBySpellID = function(id) if id == 991001 then return { name = p.label, spellId = id, duration = 12, expirationTime = GetTime() + 12, icon = 77, auraInstanceID = 9001 } end end
    PO:ScanAuras()
    local a = PO.active["p:" .. p.key]
    C_UnitAuras.GetPlayerAuraBySpellID = by
    assert(a and a.art == "arcane" and a.icon == 77 and a.dur == 12)
    PO:ScanAuras(); assert(not PO.active["p:" .. p.key], "and goes when it goes")
  end)
  step("own procs: by name or ID typed in", function()
    assert(not PO:AddTyped("  ")); assert(not PO:AddTyped("99999999"), "unknown ID")
    local p = assert(PO:AddTyped(" Shiny Trinket ")); assert(p.label == "Shiny Trinket" and p.side == "right", "the other side")
    PO:RemoveOwn(p); assert(#st.mine == 1 and #cls.procs == n0 + 1)
  end)
  step("own procs: the page's rows", function()
    local outer = CreateFrame("Frame"); outer.__w = 690
    PO:BuildPage(outer); outer.OnShow()
    local h = PO.ownHost
    assert(h.mine[1]:IsShown() and h.none:IsShown(), "it's on the list, so not offered again")
    local r = h.mine[1]
    r.art.__scripts.OnClick(r.art, "LeftButton"); assert(st.mine[1].art == "clearcast" and r.art.label:GetText() == "Clearcasting")
    assert(PO.active["test:" .. st.mine[1].key].art == "clearcast", "shown for a moment")
    r.art.__scripts.OnClick(r.art, "RightButton"); r.art.__scripts.OnClick(r.art, "RightButton")
    assert(st.mine[1].art == false and not r.side:IsShown(), "an icon has no side")
    assert(PO.active["test:" .. st.mine[1].key].art == nil)
    r.art.__scripts.OnClick(r.art, "LeftButton"); r.side.__scripts.OnClick(r.side, "LeftButton"); assert(st.mine[1].side == "right")
    r.on.__scripts.OnClick(r.on); assert(PO:Off()[st.mine[1].key] == true, "off"); r.on.__scripts.OnClick(r.on)
    FLUSH()
    r.x.__scripts.OnClick(r.x)
    assert(#st.mine == 0 and #cls.procs == n0 and not r:IsShown() and h.recent[1]:IsShown(), "back among the recent ones")
    h.recent[1].add.__scripts.OnClick(h.recent[1].add); assert(#st.mine == 1)
    FLUSH(); assert(not next(PO.active) or not PO.active["test:" .. st.mine[1].key])
  end)
  step("own procs: still there after a reload", function()
    local keep = st.mine[1]
    for i = #cls.procs, 1, -1 do if cls.procs[i].mine then table.remove(cls.procs, i) end end
    assert(#cls.procs == n0); PO:EnableOwn(); assert(cls.procs[#cls.procs] == keep)
    PO:RemoveOwn(keep); assert(#cls.procs == n0)
    st.recent = {}
  end)
end
step("snipe list: max follows the disenchant value", function()
  local S2, E, U = R.Sniper, R.modules.economy.db, R.SniperUI
  E.priceSource = "goldwright"
  GWDATA[10940] = { mv = 100, min = 90, units = 900 }; GWDATA[10938] = { mv = 400, min = 300, units = 30 }
  R.Prices.Forget()
  S2.AddToList(60, 0, nil, "want", 80)
  assert(S2.Why(60) == "de" and S2.DEPct(60) == 80)
  local net = R.Disenchant.Value(60) * (1 - R.Prices.Cut())
  local max = S2.ListMax(60); assert(max == math.floor(net * 0.8) and max > 0, "max " .. max)
  assert(S2.Judge(60, max, 1e9) == "list" and select(3, S2.Judge(60, max, 1e9)) == max)
  assert(S2.Judge(60, max + 1, 1e9) ~= "list", "a copper over")
  -- mats halve: so does your max, and a find waiting to be bought is held to it
  local LimitOf
  for i = 1, 20 do local n, v = debug.getupvalue(S2.OnQuote, i); if n == "Limit" then LimitOf = v end end
  local f = { key = "60", itemID = 60, itemKey = { itemID = 60 }, reason = "list", worth = max, price = max, state = "ready" }
  assert(LimitOf(f) == max)
  GWDATA[10940].mv, GWDATA[10938].mv = 50, 200; R.Prices.Forget()
  local low = S2.ListMax(60); assert(low < max and low == math.floor(R.Disenchant.Value(60) * (1 - R.Prices.Cut()) * 0.8), low .. " of " .. max)
  assert(LimitOf(f) == low, "the buy step uses today's max")
  -- a find already listed keeps up as the max rises again
  GWDATA[10940].mv, GWDATA[10938].mv = 100, 400; R.Prices.Forget()
  f.price, f.worth, f.profit = 5, low, low - 5
  S2.finds["60"] = f; table.insert(S2.order, 1, "60")
  S2.Check({ { itemKey = { itemID = 60 }, minPrice = 5, totalQuantity = 1 } })
  assert(f.worth == max and f.profit == max - 5); S2.Drop("60")
  -- no price for the mats: never found, never bought
  local value = R.Disenchant.Value
  R.Disenchant.Value = function() return nil, { complete = false } end
  R.Prices.Forget()
  assert(S2.ListMax(60) == 0 and S2.Judge(60, 1, 1e9) ~= "list" and LimitOf(f) == 0, "no price")
  R.Disenchant.Value = value; R.Prices.Forget()
  assert(S2.ListMax(60) == max)
  -- cycling: no fixed price of its own, so shares only; then with one
  assert(U.NextPct(60, 1) == 85 and U.NextPct(60, -1) == 75)
  S2.SetDEPct(60, 100); assert(U.NextPct(60, 1) == 50); S2.SetDEPct(60, 82); assert(U.NextPct(60, 1) == 85 and U.NextPct(60, -1) == 80)
  -- off to another reason: keeps the price it had; and back
  S2.SetDEPct(60, 80); S2.SetWhy(60, "vendor"); assert(S2.DEPct(60) == nil and S2.ListMax(60) == max, "kept " .. S2.ListMax(60))
  S2.SetWhy(60, "de"); assert(S2.DEPct(60) == 80)
  S2.SetDEPct(60, 100); assert(U.NextPct(60, 1) == nil, "your fixed price"); S2.SetDEPct(60, nil); assert(S2.ListMax(60) == max and U.NextPct(60, 1) == 50)
  S2.RemoveFromList(60); assert(S2.ListMax(60) == nil and E.snipeDEPct[60] == nil)
  -- a plain price still works as ever
  S2.AddToList(60, 30, nil, "de"); assert(S2.ListMax(60) == 30); S2.RemoveFromList(60)
end)
step("mage scrolls: right-click to comprehend, Alt to find", function()
  local CT, B = R.modules.combat, R.Bags
  local gii, inst, icl, alt = C_Container.GetContainerItemInfo, C_Item.GetItemInfoInstant, InCombatLockdown, IsAltKeyDown
  local fight, held = false, false
  InCombatLockdown = function() return fight end
  IsAltKeyDown = function() return held end
  local at = { [1] = 211780, [2] = 60, [3] = 999001 }
  C_Container.GetContainerItemInfo = function(bag, slot) if bag == 0 then return at[slot] and { itemID = at[slot], stackCount = 1 } end return gii(bag, slot) end
  C_Item.GetItemInfoInstant = function(id) if id == 999001 then return id, "", "", "", 237446, 0, 4 end return inst(id) end
  assert(CT.IsScroll(211780) and CT.IsScroll(999001) and not CT.IsScroll(60) and not CT.IsScroll(nil), "which items")
  local btn = assert(CT.scrollBtn, "made for a mage")
  local windows = {}
  for _, n in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame", "BankFrame" }) do windows[n] = _G[n]; _G[n] = nil end
  local wasBank = B.atBank; B.atBank = false
  local cur
  local bag = NEWOBJ("Frame"); bag.GetID = function() return 0 end
  local cell = NEWOBJ("Button", nil, bag); cell.GetParent = function() return bag end; cell.IsVisible = function() return true end; cell.GetID = function() return cur end
  local did = {}
  for _, s in ipairs({ "OnClick", "OnDragStart", "OnReceiveDrag", "OnEnter", "OnLeave" }) do cell:SetScript(s, function(_, x) did[#did + 1] = s .. (type(x) == "string" and ":" .. x or "") end) end
  local function point(slot) if btn.over then CT:HideScroll() end cur = slot; CT:OverItem(cell); return btn:IsShown() and btn.over == cell end
  local function run(s, ...) local fn = btn:GetScript(s); if fn then fn(btn, ...) end end
  local strata; btn.SetFrameStrata = function(_, s) strata = s end
  assert(point(1), "over the scroll")
  assert(strata == "DIALOG", "a layer above the bags: the game raises the bag window over its own layer")
  assert(btn:GetAttribute("*type2") == "spell" and btn:GetAttribute("*spell2") == 1296017 and btn:GetAttribute("target-bag") == 0 and btn:GetAttribute("target-slot") == 1)
  -- everything but the right button goes to the item
  run("OnEnter"); run("OnDragStart"); run("OnReceiveDrag"); run("PreClick", "LeftButton"); run("PostClick", "LeftButton")
  assert(table.concat(did, " ") == "OnEnter OnDragStart:LeftButton OnReceiveDrag OnClick:LeftButton", table.concat(did, " "))
  did = {}; run("OnLeave"); assert(did[1] == "OnLeave" and not btn:IsShown(), "gone when you point elsewhere")
  -- a click that works, one the game answers at once, and one that does nothing
  point(1); run("PreClick", "RightButton"); run("PostClick", "RightButton"); assert(#did == 1, "the item doesn't hear a right click")
  FIRE("UNIT_SPELLCAST_START", "player"); FLUSH(); assert(CT.scrollLast == "direct: casting" and not CT.scrollMacro, CT.scrollLast)
  point(1); run("PreClick", "RightButton"); FIRE("UI_ERROR_MESSAGE", 1, "Not enough mana"); run("PostClick", "RightButton"); FLUSH()
  assert(CT.scrollLast == "direct: the game said: Not enough mana" and not CT.scrollMacro, CT.scrollLast)
  point(1); run("PreClick", "RightButton"); run("PostClick", "RightButton"); FLUSH()
  assert(CT.scrollMacro and CT.scrollLast:find("nothing happened"), CT.scrollLast)
  point(1); assert(btn:GetAttribute("*type2") == "macro" and btn:GetAttribute("*macrotext2") == "/cast Comprehend Scroll\n/use 0 1", "the other way")
  CT.scrollMacro = nil
  point(1); at[1] = nil; FIRE("BAG_UPDATE_DELAYED"); assert(not btn:IsShown(), "used up"); at[1] = 211780
  assert(point(1)); FIRE("PLAYER_REGEN_DISABLED"); assert(not btn:IsShown(), "gone before a fight")
  fight = true; assert(not point(1), "not in a fight"); fight = false; FIRE("PLAYER_REGEN_ENABLED")
  assert(not point(2), "another item")
  assert(point(3), "a scroll added later"); CT:HideScroll()
  B.atBank = true; assert(not point(1), "at the bank"); B.atBank = false
  MerchantFrame = { IsShown = function() return true end }
  assert(not point(1), "at a vendor: right-click sells"); MerchantFrame = nil
  CT.db.scrollClick = false; assert(not point(1), "off"); CT.db.scrollClick = true
  -- Alt
  local cells, shown = B.cells, B.IsShown
  local a, b = NEWOBJ("Button"), NEWOBJ("Button")
  B.cells = { { btn = a, e = { id = 211780, name = "Scroll" } }, { btn = b, e = { id = 60, name = "Other" } } }
  B.IsShown = function() return true end
  local typed = B.search:GetText(); B.search:SetText("")
  held = true; FIRE("MODIFIER_STATE_CHANGED", "LALT", 1); assert(a:GetAlpha() == 1 and b:GetAlpha() < 0.5, "others fade")
  held = false; FIRE("MODIFIER_STATE_CHANGED", "LALT", 0); assert(not B.only, "let go"); assert(b:GetAlpha() == 1, "back; search: " .. tostring(typed))
  held = true; B.cells = { B.cells[2] }; FIRE("MODIFIER_STATE_CHANGED", "LALT", 1); assert(b:GetAlpha() == 1, "no scrolls: nothing fades")
  held = false; B.search:SetText(typed); B.cells, B.IsShown = cells, shown
  assert(#CT:ScrollWhy() >= 6); SlashCmdList.ROZZAUI("scrollcheck")
  for _, c in ipairs({ "WARRIOR", "PRIEST", "MAGE" }) do PCLASS = c; R.Hub.pages.combat = nil; R.Hub:Open("combat") end
  C_Container.GetContainerItemInfo, C_Item.GetItemInfoInstant, InCombatLockdown, IsAltKeyDown = gii, inst, icl, alt
  B.atBank = wasBank
  for n, f in pairs(windows) do _G[n] = f end
end)
step("snipe tab: a share typed in, and the row's button", function()
  local S2 = R.Sniper
  R.Hub.pages.economy = nil; R.Hub:Open("economy"); R.Hub.pages.economy.bar:Select(4)
  local host = R.Hub.pages.economy.tabs[4]
  S2.AddToList(60, 0, nil, "de", 80); host:Fill()
  local list
  for k = 1, 10 do local n, v = debug.getupvalue(host.Fill, k); if n == "list" then list = v end end
  for i, it in ipairs(list.items) do if it.id == 60 then list.offset = i - 1 end end
  list:Refresh()
  local row
  for _, r in ipairs(list.rows) do local it = rawget(r, "item"); if type(it) == "table" and it.id == 60 then row = r end end
  local text = plain(row.max.label:GetText()); print("   max:", text); assert(text:find("^80%%: "))
  row.max.__scripts.OnClick(row.max, "LeftButton"); assert(S2.DEPct(60) == 85)
  row.max.__scripts.OnClick(row.max, "RightButton"); assert(S2.DEPct(60) == 80)
  S2.RemoveFromList(60)
end)
step("snipe list: gear over today's max isn't bought", function()
  local S2 = R.Sniper
  local AHx -- the auction house table the sniper picked up (the mock swaps the global)
  for i = 1, 20 do local n, v = debug.getupvalue(S2.Buy, i); if n == "AH" then AHx = v end end
  local bids, bid, isC = 0, AHx.PlaceBid, S2.IsCommodity
  AHx.PlaceBid = function() bids = bids + 1 end
  S2.IsCommodity = function() return false end
  local function find(price)
    local f = { key = "60", itemID = 60, itemKey = { itemID = 60 }, reason = "list", worth = 200, price = price, buyout = price, auctionID = 5, qty = 1, state = "ready" }
    S2.finds["60"] = f; table.insert(S2.order, 1, "60")
    return f
  end
  S2.AddToList(60, 100, nil, "de")
  S2.Buy(find(150)); assert(bids == 0 and not S2.finds["60"], "bought over the max")
  S2.Buy(find(100)); assert(bids == 1, "at the max is fine")
  S2.pending = nil; S2.Drop("60"); S2.RemoveFromList(60)
  AHx.PlaceBid, S2.IsCommodity = bid, isC
end)
do -- graphics (last: from here on its handlers are live)
  local G, ST = R.modules.graphics, R.Strip
  local g, s, ic, ii, on, fr = GetCVar, SetCVar, InCombatLockdown, IsInInstance, R.AddOnOn, GetFramerate
  local DEF = { groundEffectDensity = "40", groundEffectDist = "160", groundEffectFade = "120", terrainLodDist = "450", horizonStart = "2000", lodObjectFadeScale = "110",
    lodObjectCullSize = "16", wmoLodDist = "350", sunshafts = "1", weatherDensity = "2", rippleDetail = "1", useTargetFPS = "0", targetFPS = "60" }
  local CV, fight, inside, rival, fps, sets = {}, false, nil, false, 53.4, 0
  for k, v in pairs(DEF) do CV[k] = v end
  local cap = {}
  GetCVar = function(k) return CV[k] end
  SetCVar = function(k, v) assert(not fight, "set in a fight"); sets = sets + 1; if cap[k] and tonumber(v) > cap[k] then v = tostring(cap[k]) end CV[k] = v; FIRE("CVAR_UPDATE", k, v) end
  InCombatLockdown = function() return fight end
  IsInInstance = function() return inside ~= nil, inside or "none" end
  R.AddOnOn = function(n) if n == "ForeverGraphicsEnhanced" then return rival end return on(n) end
  GetFramerate = function() return fps end
  local function yours() for k, v in pairs(DEF) do assert(CV[k] == v, k .. " " .. tostring(CV[k])) end return true end
  local function far() assert(CV.groundEffectDensity == "160" and CV.groundEffectDist == "320" and CV.groundEffectFade == "250" and CV.terrainLodDist == "700" and CV.horizonStart == "8000"
    and CV.lodObjectFadeScale == "200" and CV.lodObjectCullSize == "14" and CV.wmoLodDist == "400" and CV.sunshafts == "2" and CV.weatherDensity == "3" and CV.rippleDetail == "2"); return true end
  local function slot() for _, c in ipairs(ST.cells) do if c.slot and c.slot.id == "fps" then return c end end end
  R.db.gameWas = nil
  step("graphics: off until you turn it on, and touches nothing", function()
    assert(R.db.enabled.graphics == nil and not R:IsEnabled("graphics") and not G.live and not slot())
    FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); assert(yours() and #R.planned == 0)
    R.Hub:Open("graphics"); assert(R.Hub.current ~= "graphics"); SlashCmdList.ROZZAUI("gfxcheck")
  end)
  step("graphics: on, and back at logout", function()
    R.db.enabled.graphics = true; R.db.enabled.infostrip = true; G:OnEnable(); FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); assert(far())
    FIRE("PLAYER_LOGOUT"); assert(yours() and not R.db.gameWas)
    FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); assert(far() and R.db.gameWas.terrainLodDist == "450")
    SlashCmdList.ROZZAUI("gfxcheck")
  end)
  step("graphics: rests in a dungeon and beside the other addon", function()
    inside = "party"; FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); assert(yours() and G:Resting() == "instance")
    G.db.rest = false; G:Apply(); assert(far()); G.db.rest = true
    inside = "neighborhood"; G:Apply(); assert(far()); inside = nil
    rival = true; G:Apply(); assert(yours()); local c, w = G:State(); assert(c == "warn" and w:find("Enhancer")); rival = false; G:Apply(); assert(far())
  end)
  step("graphics: a pick in a fight waits", function()
    fight = true; G.db.grass = 200; G:Changed(); FLUSH(); assert(CV.groundEffectDensity == "160")
    fight = false; FIRE("PLAYER_REGEN_ENABLED"); assert(CV.groundEffectDensity == "200"); G.db.grass = 160; G:Changed(); FLUSH(); assert(far())
  end)
  step("graphics: a slider moved many times is set once", function()
    sets = 0; for v = 210, 300, 10 do G.db.reach = v; G:Changed() end; FLUSH(); assert(sets == 2 and CV.groundEffectDist == "300", sets)
    G.db.reach = 320; G:Changed(); FLUSH(); assert(far())
  end)
  step("graphics: the game's own slider moved: ours on top, that one is yours", function()
    CV.terrainLodDist = "650"; FIRE("CVAR_UPDATE", "terrainLodDist", "650"); FLUSH(); assert(far())
    FIRE("PLAYER_LOGOUT"); assert(CV.terrainLodDist == "650"); CV.terrainLodDist = "450"; assert(yours())
    FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); assert(far())
  end)
  step("graphics: a value the game caps doesn't go round in circles", function()
    cap.wmoLodDist = 380; CV.wmoLodDist = "350"; FIRE("CVAR_UPDATE", "wmoLodDist", "350"); FLUSH(); assert(CV.wmoLodDist == "380")
    sets = 0; for _ = 1, 5 do FIRE("CVAR_UPDATE", "wmoLodDist", "380"); FLUSH() end; assert(sets == 0, sets)
    FIRE("PLAYER_LOGOUT"); assert(yours(), "a capped one still goes back"); cap = {}; FIRE("PLAYER_ENTERING_WORLD"); FLUSH(); assert(far())
  end)
  step("graphics: page, presets, sliders", function()
    R.Hub:Open("graphics"); assert(R.Hub.current == "graphics")
    local function lit() local n = {}; for _, b in ipairs(G.pageButtons) do if b.tick:IsShown() then n[#n + 1] = b.preset.name end end return table.concat(n, ",") end
    assert(lit() == "Far", lit())
    for _, b in ipairs(G.pageButtons) do b.__scripts.OnClick(b); FLUSH(); assert(lit() == b.preset.name, lit()) end
    assert(CV.groundEffectDensity == "256" and CV.lodObjectCullSize == "5" and CV.wmoLodDist == "1200")
    for _, sl in ipairs(G.pageSliders) do -- every preset sits on a step of its slider
      for _, p in ipairs(G.PRESETS) do assert(p[sl.key], sl.key) end
    end
    G.pageButtons[3].__scripts.OnClick(G.pageButtons[3]); FLUSH(); assert(far())
    G.db.sun = 0; G:Changed(); FLUSH(); assert(CV.sunshafts == "0"); G.db.sun = 2; G:Changed(); FLUSH()
    assert(G.nowCard.big:GetText():find("53")); G.nowCard.__scripts.OnUpdate(G.nowCard, 1)
  end)
  step("graphics: Target FPS warning", function()
    CV.useTargetFPS = "1"; local c, w = G:State(); assert(c == "warn" and w:find("60")); fps = 61; assert(G:State() == "muted"); fps = 53.4; CV.useTargetFPS = "0"; assert(G:State() == "muted")
  end)
  step("graphics: FPS in the top bar", function()
    ST:Update(true); local c = slot()
    assert(c, "no slot: infostrip " .. tostring(R:IsEnabled("infostrip")) .. ", frame " .. tostring(ST.frame and ST.frame:IsShown()))
    assert(c.shown and c.shown:find("53") and c:IsShown(), "shows " .. tostring(c.shown) .. ", strip " .. tostring(ST.frame:IsShown()) .. " combat " .. tostring(ST.combatHidden))
    c.__scripts.OnEnter(c); c.__scripts.OnClick(c); assert(R.Hub.current == "graphics")
    fps = 20; ST:Update(true); assert(c.shown:find("20")); G.db.fps = false; ST:Update(true); assert(c.shown == false); G.db.fps = true; fps = 53.4
  end)
  R.Game:Release("graphics"); R.db.enabled.graphics = nil
  step("graphics: all back at the end", function() assert(yours()) end)
  GetCVar, SetCVar, InCombatLockdown, IsInInstance, R.AddOnOn, GetFramerate = g, s, ic, ii, on, fr
end
print("ERRORS:", #ERRORS)
for _, e in ipairs(ERRORS) do print("  ", e) end
