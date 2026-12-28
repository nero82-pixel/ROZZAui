-- Economy module: wires prices, tooltip, craft panel and hub page together.
local _, R = ...
local T, P = R.T, R.Prices

local M = R:NewModule("economy", {
  name = "Economy",
  icon = "economy",
  order = 10,
  desc = "Vendor and AH prices on tooltips, craft profit panel, vendor buy prices learned as you shop.",
  replaces = "VendorValue, Craft Flip Forever",
  dockHint = "Click to open Craft profit",
  defaults = {
    tooltip = true,
    craftPanel = true,
    useBuy = true,
    ahCut = 5,
    panelOffset = 64,   -- gap from the professions window (clears its profession tabs)
    profitOnly = false,
    showOwn = false,
    flagTooltip = true,
    flagMin = 10,       -- copper profit per item before an item gets a buy flag
    priceSource = "auctioneer", -- "auctioneer" | "goldwright"
    disenchant = true,  -- disenchant estimates on tooltips and in crafting
    snipeOn = false, snipeInterval = 5, snipeVendor = true, snipeVendorMin = 10,
    snipeDE = true, snipeDEMin = 100, snipeSound = true, snipePanel = true, snipeMaxSpend = 0, snipeMinPct = 20, snipeBG = true, snipeQuiet = true, snipeList = {}, snipeListQty = {}, snipeWhy = {}, snipeAdded = {}, snipeDEPct = {},
    shopMargin = 10,    -- % taken off disenchant value for the shopping list
    deMatPrice = "market", -- "market" | "lowest": how disenchant mats are valued
    buy = {},
  },
})

function M:BuildPage(page)
  R.EconPage:Build(page)
end

function M:DockTooltip(lines)
  if P.HasAuc() then table.insert(lines, P.SourceName() .. " prices " .. P.ScanAgeText()) end
end

local function ImportVendorValue(db)
  local old = _G.VendorValueDB
  if type(old) ~= "table" or type(old.buy) ~= "table" or db.importedVV then return end
  local n = 0
  for id, price in pairs(old.buy) do
    if not db.buy[id] or price < db.buy[id] then db.buy[id] = price; n = n + 1 end
  end
  if old.ahCut then db.ahCut = old.ahCut end
  db.importedVV = true
  if n > 0 then R:Print("imported " .. n .. " vendor buy prices from VendorValue.") end
end

function M:OnEnable(db)
  if R.SniperUI then R.SniperUI.Init() end
  if db.panelOffset == 44 then db.panelOffset = 64 end -- 0.1 sat on the profession tabs
  ImportVendorValue(db)
  -- 0.3 kept recipes per character only; move them to the shared store
  if R.char.recipes then
    local mine = R.Recipes.Store()
    for prof, list in pairs(R.char.recipes) do if not mine[prof] then mine[prof] = list end end
    R.char.recipes = nil
  end
  R.EconTooltip:Enable()
  R:After(15, function() if R.Shopping then R.Shopping.Later() end end) -- ready before your first cloth tooltip

  -- learn vendor buy prices
  R:On("MERCHANT_SHOW", function() P.ScanMerchant() end)
  R:On("MERCHANT_UPDATE", function() P.ScanMerchant() end)

  -- professions window
  local function hook()
    R.CraftPanel:Hook()
  end
  if ProfessionsFrame then hook() end
  R:On("ADDON_LOADED", function(name) if name == "Blizzard_Professions" then hook() end end)
  R:On("TRADE_SKILL_SHOW", function()
    hook()
    if R.CraftPanel.Update then R.CraftPanel.Update() end
    R:After(1, function() R.Recipes:Capture() end)
  end)
  R:On("TRADE_SKILL_LIST_UPDATE", function()
    if R.CraftPanel.Update then R.CraftPanel.Update() end
    R:After(0.5, function() R.Recipes:Capture() end)
  end)
  -- a skill-up can change the recipe's colour
  R:On("SKILL_LINES_CHANGED", function()
    if R.CraftPanel.frame and R.CraftPanel.frame:IsShown() then R.CraftPanel.Update() end
  end)
  R:On("GET_ITEM_INFO_RECEIVED", function()
    if R.CraftPanel.frame and R.CraftPanel.frame:IsShown() and not M.queued then
      M.queued = true
      R:After(0.2, function() M.queued = false; R.CraftPanel:Refresh() end)
    end
  end)
  R:Listen("PRICES_CHANGED", function() if R.CraftPanel.frame and R.CraftPanel.frame:IsShown() then R.CraftPanel:Refresh() end end)

  -- Shift shows a full-stack column: refresh the tooltip when it changes.
  -- Items only: redrawn by an addon, a unit's tooltip fails on its hidden name
  -- colour, and pcall doesn't catch that (the game reports it itself).
  local function ItemShown()
    local data = GameTooltip:GetPrimaryTooltipData()
    local kind = data and data.type
    return kind ~= nil and not R.IsSecret(kind) and kind == Enum.TooltipDataType.Item
  end
  R:On("MODIFIER_STATE_CHANGED", function(key)
    if (key == "LSHIFT" or key == "RSHIFT") and GameTooltip:IsShown() and GameTooltip.RefreshData then
      local ok, item = pcall(ItemShown)
      if ok and item then pcall(GameTooltip.RefreshData, GameTooltip) end
    end
  end)

  -- info strip slot
  R:Listen("PRICES_CHANGED", function() R.Strip:Dirty("ahscan") end)
  R.Strip:AddSlot("ahscan", {
    order = 40, every = 10,
    text = function() return T.Hex("muted", (P.Source() == "goldwright" and "AH data " or "AH scan ")) .. P.ScanAgeText(true) end,
    onClick = function() R.Hub:Open("economy") end,
    tooltip = function(lines)
      table.insert(lines, (P.SourceName() or "No AH addon") .. (P.HasAH() and (" data " .. P.ScanAgeText()) or ""))
      table.insert(lines, "Click to open Craft profit")
      return "Auction prices"
    end,
  })
end

-- /rcut toggles 5% / 15% AH cut
SLASH_ROZZAECON1 = "/rcut"
SlashCmdList.ROZZAECON = function()
  local db = M.db
  db.ahCut = (db.ahCut == 15) and 5 or 15
  R:Print("AH cut set to " .. db.ahCut .. "%")
  R:Fire("PRICES_CHANGED")
end
