-- What draw.py opens: SCENES = { { name, function() ... return { frames } end } }
issecretvalue = nil
function UnitHealth() return 60 end; UnitPower = UnitHealth; function UnitHealthMax() return 100 end; UnitPowerMax = UnitHealthMax
RAID_CLASS_COLORS = { MAGE = { r = .25, g = .78, b = .92, colorStr = "ff3fc7eb" }, WARRIOR = { r = .78, g = .61, b = .43, colorStr = "ffc79c6e" },
  ROGUE = { r = 1, g = .96, b = .41, colorStr = "fffff569" }, DRUID = { r = 1, g = .49, b = .04, colorStr = "ffff7d0a" } }
SPELLS = setmetatable(SPELLS, { __index = function(_, k) if type(k) == "string" then return { 1, 135932 + #k } end end })
ITEMS[60] = { "Woven Bracers", 40, 1, 2, 18, 4 }
ITEMS[61] = { "Green Woolen Vest of the Long Item Name", 440, 1, 2, 18, 4 }
ITEMS[10940] = { "Strange Dust", 0, 20, 1 }; ITEMS[10939] = { "Greater Magic Essence", 0, 20, 2 }
ITEMS[10938] = { "Lesser Magic Essence", 0, 20, 2 }; ITEMS[10978] = { "Small Glimmering Shard", 0, 20, 3 }
ITEMS[70] = { "Bolt of Linen Cloth", 40, 10 }; ITEMS[71] = { "Coarse Thread", 3, 20 }; ITEMS[72] = { "Light Leather", 15, 20 }
CLASS[60] = { 4, 1, "INVTYPE_WRIST" }; CLASS[61] = { 4, 1, "INVTYPE_CHEST" }; CLASS[70] = { 7, 5, "" }; CLASS[71] = { 7, 5, "" }; CLASS[72] = { 7, 6, "" }
for i = 1, 30 do ITEMS[800 + i] = { "Loot number " .. i, i * 7, 20, i % 4 + 1 }; CLASS[800 + i] = { ({ 0, 2, 4, 7, 12, 15 })[i % 6 + 1], 0, "" } end
C_Item.GetItemIconByID = function(id) return 130000 + (tonumber(id) or 0) end
local gii = C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo = function(b, s) local i = gii(b, s); if i then i.iconFileID = 130000 + i.itemID; i.quality = ITEMS[i.itemID][4] or i.quality end return i end
for i = 1, 14 do INV[i <= 9 and 0 or 1][i <= 9 and i + 6 or i - 6] = { id = 800 + i, count = i % 5 == 0 and 1 or i, q = 1 } end
GWDATA = { [10] = { mv = 70, min = 50, units = 140, boughtPerDay = 32 }, [20] = { mv = 300, min = 280, units = 8 }, [50] = { mv = 8, min = 6, units = 500 }, [72] = { mv = 30, min = 25, units = 60 },
  [60] = { mv = 120, min = 95, units = 6 }, [61] = { mv = 900, min = 700, units = 6 }, [2692] = { mv = 45, min = 45, units = 80 },
  [10940] = { mv = 25, min = 20, units = 900 }, [10939] = { mv = 400, min = 380, units = 40 }, [10938] = { mv = 120, min = 100, units = 30 }, [10978] = { mv = 900, min = 850, units = 12 } }
Goldwright = { house = { side = "A" }, pack = { snapshotAt = time() - 7200, items = {} } }
for id in pairs(GWDATA) do Goldwright.pack.items[id] = "x" end
function Goldwright.House() return Goldwright.house end
function Goldwright.ItemData(id) local d = GWDATA[id]; return d and { A = d } end
RECIPES[3] = { name = "Woven Bracers", out = 60, mats = { { 70, 3 }, { 71, 1 } } }
RECIPES[4] = { name = ITEMS[61][1], out = 61, mats = { { 70, 4 }, { 71, 1 }, { 72, 2 } } }

local old = "Theodore Thunderhoof"
GetFramerate = function() return 53.2 end
ROZZAuiDB = { debug = true, enabled = { graphics = true }, modules = { bags = { chars = { [""] = { [old] = { class = "DRUID", bagCounts = { [50] = 4 } }, ["Nero Wildleaves"] = { class = "ROGUE", bagCounts = { [50] = 4 } } } } } } }
local R = {}
for line in io.open(ROOT .. "/ROZZAui.toc"):read("a"):gmatch("[^\r\n]+") do
  if not line:match("^#") and line:match("%.lua$") then assert(loadfile(ROOT .. "/" .. line:gsub("\\", "/")))("ROZZAui", R) end
end
ROZZAui = R
FIRE("ADDON_LOADED", "ROZZAui"); FIRE("PLAYER_LOGIN"); FLUSH()
for _, e in ipairs(ERRORS) do print("ERROR", e) end; ERRORS = {}
ProfessionsFrame = CreateFrame("Frame", "ProfessionsFrame", UIParent); ProfessionsFrame:SetSize(700, 600); ProfessionsFrame:SetPoint("CENTER")
AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame", UIParent); AuctionHouseFrame:SetSize(800, 538); AuctionHouseFrame:SetPoint("LEFT", 200, 0)
R.modules.economy.db.priceSource = "goldwright"
R.modules.economy.db.buy[71] = 10; R.modules.economy.db.flagMin = 1
local all = R.Recipes.All()
local me = R.BagData.Me()
all[me] = { Tailoring = { [101] = { n = "Bolt of Linen Cloth", o = 70, a = 1, b = 1, m = { { 50, 2 } } }, [3] = { n = "Woven Bracers", o = 60, a = 1, b = 1, m = { { 70, 3 }, { 71, 1 } } },
  [4] = { n = ITEMS[61][1], o = 61, a = 1, b = 1, m = { { 70, 4 }, { 71, 1 }, { 72, 2 } } } }, Cooking = { [1] = { n = "Goblin Deviled Clams", o = 20, a = 1, b = 1, m = { { 10, 1 }, { 2692, 1 } } } } }
all[old] = { Leatherworking = { [901] = { n = "Light Leather Bracers", o = 60, a = 1, b = 1, m = { { 72, 2 } } } } }
R.modules.economy.db.profession = "Tailoring"

SCENES = {}
local function scene(name, fn) SCENES[#SCENES + 1] = { name, fn } end
local M = R.modules

local function page(id, tab, scroll)
  R.Hub:Open(id); SETTLE()
  local p = R.Hub.pages[id]
  if tab and p.bar then p.bar:Select(tab) end
  SETTLE()
  if scroll then for _, f in ipairs(ALLFRAMES) do if f.__kind == "ScrollFrame" and f:IsVisible() and f.ScrollTo then f:ScrollTo(99999) end end end
  return { R.Hub.frame }
end
for _, m in ipairs(R.Hub:Entries()) do
  scene("hub_" .. m.id, function() return page(m.id) end)
  scene("hub_" .. m.id .. "_end", function() return page(m.id, nil, true) end)
end
for i = 2, 6 do scene("hub_economy_" .. i, function() return page("economy", i) end) end
for i = 2, 3 do scene("hub_farm_" .. i, function() return page("farm", i) end) end
scene("hub_nodes_2", function() return page("nodes", 2) end)
scene("sparkle", function() R.Hub.frame:Hide(); M.nodes:TestSparkle(); for _, t in ipairs(M.nodes.spark.glints) do t:SetAlpha(0.8) end return { M.nodes.spark } end)
scene("dock", function() if R.Hub.frame then R.Hub.frame:Hide() end; local b = R.Dock.buttons[3]; b.lit:Show(); b.plain:Hide(); return { R.Dock.frame } end)
scene("dock_tucked", function() R.db.ui.dockTucked = true; R.Dock:Apply(); local t = R.Dock.tab; R.db.ui.dockTucked = false; return { t } end)
scene("strip", function() R.Dock:Apply(); if TICKER then pcall(TICKER) end; R.Strip:Update(true); return { R.Strip.frame } end)
scene("strip_warlock", function() local c = M.combat or M.procs; pcall(function() M.procs:BuildVitals() end); pcall(function() M.procs:TestVitals() end); return { R.Strip.frame, M.procs.vit } end)
scene("strip_cry", function() M.infostrip.CryLeft = function() return 6421 end; R.Dock:Apply(); R.Strip:Update(true); return { R.Strip.frame } end)
scene("strip_travel", function() M.travel.Text = function() return R.T.Hex("muted", "Map pin ") .. R.T.Hex("text", "670 yds") .. "   " .. R.T.Hex("goldText", "1m 35s") end; R.Dock:Apply(); R.Strip:Update(true); return { R.Strip.frame } end)
scene("strip_link", function() local L = M.link; IsInGroup = function() return true end; L:Hear("S~b0b0~0~~Bob Stone~MAGE~32~43~Tarren Mill, Hillsbrad~Southshore, Hillsbrad~10~75~1"); R.Dock:Apply(); R.Strip:Update(true); L:Draw(); return { R.Strip.frame, L.bar } end)
scene("craft", function() R.SkillUps[4] = 170210; DIFF = 1; R.CraftPanel:Show(4, ProfessionsFrame); return { R.CraftPanel.frame } end)
scene("craft_plain", function() R.CraftPanel:Show(1, ProfessionsFrame); return { R.CraftPanel.frame } end)
scene("craft_levels", function()
  local a, g = AucAdvanced, Goldwright; AucAdvanced, Goldwright = nil, nil
  R.SkillUps[1] = 170210; R.CraftPanel:Show(1, ProfessionsFrame); AucAdvanced, Goldwright = a, g
  return { R.CraftPanel.frame }
end)
scene("bags", function() ProfessionsFrame:Hide(); M.bags.db.columns = 10; R.Bags:Open(); R.Bags:Refresh(); FLUSH(); return { R.Bags.frame } end)
scene("bags_4", function() M.bags.db.columns = 4; R.Bags:Refresh(); return { R.Bags.frame } end)
scene("bags_mail", function() M.bags.db.columns = 10; R.Bags:SetView("mail"); return { R.Bags.frame } end)
scene("bags_who", function() R.Bags:SetView("bags"); R.Bags:ToggleCharMenu(); return { R.Bags.frame, R.Bags.charMenu or R.Bags.menu } end)
scene("bank", function() R.Bags:Close(); R.Bags.atBank = true; R.BankWin:Open(); R.BankWin:Refresh(); return { R.BankWin.frame } end)
scene("sniper", function()
  local S = R.Sniper
  R.BankWin:Close(); S.finds, S.order = {}, {}
  local function add(k, t) t.key, t.state, t.qty = k, t.state or "ready", t.qty or 1; S.finds[k] = t; S.order[#S.order + 1] = k end
  add("a", { itemID = 61, reason = "list", price = 70, worth = 120, profit = 50, max = 90 })
  add("b", { itemID = 72, reason = "list", price = 20, worth = 32, profit = 240, qty = 20 })
  for i = 1, 9 do add("d" .. i, { itemID = i % 2 == 0 and 60 or 800 + i, reason = i % 3 == 0 and "vendor" or "de", price = 310, cost = 310, profit = 210 * i, worth = 520, falling = i == 2 and 0.14 or nil, state = i == 4 and "buying" or "ready" }) end
  R.SniperUI.BuildPanel(); local p = R.SniperUI.panel; p:Show(); SETTLE(); p.offset = 0; R.SniperUI.Refresh(); return { p }
end)
scene("threat", function() AuctionHouseFrame:Hide(); M.threat:Test(); return { M.threat.frame } end)
scene("dps", function() M.threat:TestDps(); return { M.threat.dpsFrame } end)
scene("farm", function() M.farm:Start(); R.char.farm.items = { [50] = 40, [72] = 12, [805] = 3 }; R.char.farm.money = 12345; R.char.farm.elapsed = 1900; M.farm:BuildTracker(); M.farm:UpdateTracker(); local f = M.farm.tracker; f:Show(); return { f } end)
scene("farm_page", function() return page("farm", 1) end)
scene("finder", function() if R.Hub.frame then R.Hub.frame:Hide() end; M.finder:SetShown(true); local f = M.finder.bar or M.finder.frame; return { f } end)
scene("flight", function() R.char.flight = { from = "Stormwind, Elwynn", to = "Booty Bay, Stranglethorn", start = time() - 80 }; R.db.flightTimes = { [M.flight.Key("Stormwind, Elwynn", "Booty Bay, Stranglethorn")] = { secs = 214 } }; M.flight:Show(); return { M.flight.bar } end)
scene("flight_first", function() R.db.flightTimes = {}; M.flight:Show(); return { M.flight.bar } end)
scene("consumables", function() M.buffs:Picker(UIParent, M.buffs.CONS[1], function() end); return { M.buffs.picker } end)
scene("cleanse", function() -- stand-ins for the game's party frame and a raid-style one
  PCLASS = "PRIEST"; for n, id in pairs({ ["Dispel Magic"] = 527, ["Cure Disease"] = 528 }) do SPELLS[n] = { id, 135900 }; KNOWN[id] = true end
  if R.Hub.frame then R.Hub.frame:Hide() end
  local box = CreateFrame("Frame", nil, UIParent); box:SetSize(240, 70); box:SetPoint("CENTER")
  local function host(w, h, x) local f = CreateFrame("Button", nil, box); f:SetSize(w, h); f:SetPoint("LEFT", x, 0); f.GetObjectType = function() return "Button" end
    local t = f:CreateTexture(nil, "BACKGROUND"); t:SetAllPoints(); t:SetColorTexture(0.15, 0.3, 0.15, 1); return f end
  local a = host(120, 53, 5); a.Portrait = a:CreateTexture(nil, "ARTWORK"); a.Portrait:SetSize(37, 37); a.Portrait:SetPoint("TOPLEFT", 7, -6); a.Portrait:SetColorTexture(0.5, 0.4, 0.3, 1)
  PartyFrame = { MemberFrame1 = a }; CompactPartyFrameMember1 = host(72, 36, 145); CompactPartyFrameMember1.unit = "party1"
  M.buffs:TestCure(); PCLASS = "MAGE"
  return { box }
end)
scene("suggest", function() local B = R.BagMail; local f = B:BuildSuggest(); f:ClearAllPoints(); f:SetPoint("CENTER"); B.list = {}; for i = 1, 30 do B.list[i] = { name = "Friendly Person" .. i, note = i % 3 == 0 and "your character" or "friend", online = i % 2 == 0 } end; B:Draw(); return { f } end)
scene("procs", function() M.procs:Test(); return { M.procs.frame, M.procs.holder } end)
scene("wheel", function() M.social:BuildWheel(); M.social:OpenWheel(); return { M.social.wheel } end)
scene("errors", function() R:Error("test", "a made-up error, to look at the box"); R:ShowErrors(); return { R.errorBox } end)
scene("move", function() R.Move.Start(); local o = { R.Move.panel }; for _, d in ipairs(R.Move.list) do if d.box and d.box.used then o[#o + 1] = d.box end end return o end)
