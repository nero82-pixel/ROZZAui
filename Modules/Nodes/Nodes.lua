-- Map nodes: records where you gather herbs and ore, and pins them on the world map.
local _, R = ...
local T, W = R.T, R.W

local M = R:NewModule("nodes", {
  name = "Map nodes",
  icon = "gathering",
  order = 27,
  desc = "Herb and ore spots you've gathered, pinned on the world map, and a sparkle on the one you're near.",
  replaces = "Playfulls Nodes",
  defaults = { nodes = {}, showHerbs = true, showOre = true, pinSize = 12,
    sparkHerbs = false, sparkOre = false, sparkSize = 160, sparkBright = 100, sparkHeight = -30, learned = {} },
})

local MERGE = 0.008 -- same node if within this distance (map units, ~ a few yards)
local KIND_COLOR = { herb = "gain", ore = "warn" }
local GATHER = {
  ["Herb Gathering"] = "herb", ["Herbalism"] = "herb",
  ["Mining"] = "ore",
}
local GATHER_IDS = { [2366] = "herb", [2368] = "herb", [3570] = "herb", [11993] = "herb",
  [2575] = "ore", [2576] = "ore", [3564] = "ore", [10248] = "ore" }

local IsSecret = R.IsSecret

local function SpellKind(spellID)
  if not spellID or IsSecret(spellID) then return nil end
  if GATHER_IDS[spellID] then return GATHER_IDS[spellID] end
  local name
  if C_Spell and C_Spell.GetSpellInfo then
    local info = C_Spell.GetSpellInfo(spellID)
    name = info and info.name
  elseif GetSpellInfo then
    name = GetSpellInfo(spellID)
  end
  return name and GATHER[name]
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
local function PlayerPos()
  local mapID = C_Map.GetBestMapForUnit("player")
  if not mapID or IsSecret(mapID) then return nil end
  local pos = C_Map.GetPlayerMapPosition(mapID, "player")
  if not pos then return nil end
  local x, y = pos:GetXY()
  if not x or IsSecret(x) or (x == 0 and y == 0) then return nil end
  return mapID, x, y
end

function M:Record(kind, name)
  local mapID, x, y = PlayerPos()
  if not mapID then return end
  self.db.nodes[mapID] = self.db.nodes[mapID] or {}
  local list = self.db.nodes[mapID]
  for _, n in ipairs(list) do
    if n.name == name and math.abs(n.x - x) < MERGE and math.abs(n.y - y) < MERGE then
      -- same node: count it and nudge it toward the average spot
      n.count = (n.count or 1) + 1
      n.x = n.x + (x - n.x) / n.count
      n.y = n.y + (y - n.y) / n.count
      n.last, n.shared = time(), nil
      self:Refresh()
      return
    end
  end
  local n = { x = x, y = y, name = name, kind = kind, count = 1, last = time(), added = time() }
  table.insert(list, n)
  self:Refresh()
  R:Fire("NODE_FOUND", mapID, n)
end

-- A spot a friend found (Link). True if it's new to us; call Refresh after the last one
function M:AddShared(mapID, kind, name, x, y, from)
  local list = self.db.nodes[mapID] or {}
  for _, n in ipairs(list) do
    if n.name == name and math.abs(n.x - x) < MERGE and math.abs(n.y - y) < MERGE then return false end
  end
  self.db.nodes[mapID] = list
  table.insert(list, { x = x, y = y, name = name, kind = kind, count = 0, last = time(), added = time(), shared = from })
  return true
end

function M:Forget(mapID, node)
  local list = self.db.nodes[mapID]
  if not list then return end
  for i, n in ipairs(list) do
    if n == node then table.remove(list, i); break end
  end
  if #list == 0 then self.db.nodes[mapID] = nil end
  self:Refresh()
end

---------------------------------------------------------------------------
-- World map pins (a layer on the map canvas; no Blizzard methods hooked)
---------------------------------------------------------------------------
function M:BuildLayer()
  if self.layer or not WorldMapFrame or not WorldMapFrame.ScrollContainer then return end
  local canvas = WorldMapFrame.ScrollContainer.Child
  if not canvas then return end
  local layer = CreateFrame("Frame", nil, canvas)
  layer:SetAllPoints(canvas)
  layer:SetFrameLevel((canvas:GetFrameLevel() or 0) + 2000)
  self.layer, self.pins = layer, {}

  -- watch for a new map or zoom while the map is open
  local lastMap, lastScale
  layer:SetScript("OnUpdate", R:Guard("map nodes", function()
    if not WorldMapFrame:IsShown() then return end
    local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    local sc = WorldMapFrame.ScrollContainer
    local scale = sc.GetCanvasScale and sc:GetCanvasScale() or 1
    if mapID ~= lastMap then lastMap = mapID; M:Draw(mapID) end
    if scale ~= lastScale then lastScale = scale; M:ScalePins(scale) end
  end))
end

function M:Pin(i)
  local p = self.pins[i]
  if p then return p end
  p = CreateFrame("Button", nil, self.layer)
  p.tex = p:CreateTexture(nil, "OVERLAY")
  p.tex:SetAllPoints()
  p.tex:SetTexture(T.Icon("dot"))
  p:RegisterForClicks("RightButtonUp")
  p:SetScript("OnEnter", function(s)
    local n = s.node
    if not n then return end
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:AddLine(n.name, 1, 1, 1)
    GameTooltip:AddLine(n.kind == "herb" and "Herb" or "Ore", 0.6, 0.6, 0.6)
    local mins = math.floor((time() - (n.last or time())) / 60)
    local age = mins < 60 and (mins .. "m") or (mins < 1440 and (math.floor(mins / 60) .. "h") or (math.floor(mins / 1440) .. "d"))
    if n.shared then GameTooltip:AddLine("Found by " .. n.shared .. ", shared " .. age .. " ago", 0.79, 0.8, 0.83)
    else GameTooltip:AddLine("Gathered " .. (n.count or 1) .. (n.count == 1 and " time" or " times") .. ", last " .. age .. " ago", 0.79, 0.8, 0.83) end
    GameTooltip:AddLine("Shift-right-click to remove", 0.5, 0.5, 0.5)
    GameTooltip:Show()
  end)
  p:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p:SetScript("OnClick", function(s)
    if IsShiftKeyDown() and s.node then M:Forget(s.mapID, s.node); GameTooltip:Hide() end
  end)
  self.pins[i] = p
  return p
end

function M:Draw(mapID)
  if not self.layer then return end
  for _, p in ipairs(self.pins) do p:Hide() end
  local list = mapID and self.db.nodes[mapID]
  if not list then return end
  local w, h = self:Size()
  if not w or w == 0 then return end
  local i = 0
  for _, n in ipairs(list) do
    if (n.kind == "herb" and self.db.showHerbs) or (n.kind == "ore" and self.db.showOre) then
      i = i + 1
      local p = self:Pin(i)
      p.node, p.mapID = n, mapID
      local c = T.c[KIND_COLOR[n.kind] or "soft"]
      p.tex:SetVertexColor(c[1], c[2], c[3], 1)
      p:SetSize(self.db.pinSize, self.db.pinSize)
      p:ClearAllPoints()
      p:SetPoint("CENTER", self.layer, "TOPLEFT", n.x * w, -n.y * h)
      p:Show()
    end
  end
  self:ScalePins(WorldMapFrame.ScrollContainer.GetCanvasScale and WorldMapFrame.ScrollContainer:GetCanvasScale() or 1)
end

function M:Size()
  local w, h = self.layer:GetWidth(), self.layer:GetHeight()
  if not w or w == 0 then
    local c = self.layer:GetParent()
    w, h = c:GetWidth(), c:GetHeight()
  end
  return w, h
end

-- keep pins the same size on screen whatever the map zoom
function M:ScalePins(scale)
  if not scale or scale <= 0 then return end
  for _, p in ipairs(self.pins or {}) do
    if p:IsShown() then
      local x, y = p.node.x, p.node.y
      p:SetScale(1 / scale)
      p:ClearAllPoints()
      local w, h = self:Size()
      p:SetPoint("CENTER", self.layer, "TOPLEFT", x * w * scale, -y * h * scale)
    end
  end
end

function M:Refresh()
  if self.layer and WorldMapFrame and WorldMapFrame:IsShown() then
    self:Draw(WorldMapFrame:GetMapID())
  end
  R:Fire("NODES_CHANGED")
end

---------------------------------------------------------------------------
-- Hub page
---------------------------------------------------------------------------
local function ZoneName(mapID)
  local info = C_Map.GetMapInfo(mapID)
  return info and info.name or ("Map " .. mapID)
end

function M:BuildPage(page)
  local tabs = {}
  local bar = W.Tabs(page, { "Map pins", "Sparkle" }, function(i)
    for j, t in ipairs(tabs) do t:SetShown(i == j) end
    if tabs[i] and tabs[i].Fill then tabs[i].Fill() end
  end)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT")
  for i, build in ipairs({ "BuildPins", "BuildSparkleOptions" }) do
    local t = CreateFrame("Frame", nil, page)
    t:SetPoint("TOPLEFT", bar, "BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT")
    M[build](M, t)
    tabs[i] = t
  end
  bar:Select(1)
  page.tabs, page.bar = tabs, bar
  page.OnShow = function() tabs[1].Fill() end
end

function M:BuildPins(page)
  local L = W.Cards(page, { db = function() return M.db end, after = function() M:Refresh() end })
  L.head("Map nodes", "Every herb and ore node you gather is pinned on your world map. Hover a pin for details.", 56)
  L.toggle(L.card("Herbs", "Green pins."), "showHerbs")
  L.toggle(L.card("Ore", "Orange pins."), "showOre")
  local PAD, y = 22, L.y

  local lh = W.Text(page, "Saved zones", 17, "goldSoft", "title"); lh:SetPoint("TOPLEFT", PAD, y - 4)
  local list = W.List(page, 34, function(row)
    row.name = W.Text(row, "", 12, "text"); row.name:SetPoint("LEFT", 8, 0)
    row.info = W.Text(row, "", 11, "muted"); row.info:SetPoint("LEFT", 230, 0)
    row.forget = W.Button(row, "Forget", "ghost", nil, 64); row.forget:SetPoint("RIGHT", -4, 0)
  end, function(row, z)
    row.name:SetText(z.name)
    row.info:SetText(T.Hex("gain", z.herb .. " herbs") .. T.Hex("muted", "  \194\183  ") .. T.Hex("warn", z.ore .. " ore"))
    row.forget:SetScript("OnClick", function() M.db.nodes[z.mapID] = nil; M:Refresh() end)
  end)
  list:SetPoint("TOPLEFT", PAD, y - 26)
  list:SetPoint("BOTTOMRIGHT", -PAD, 14)
  local empty = W.Text(page, "Nothing yet. Gather a herb or mine a node and it shows up here.", 12, "muted", "regular", "CENTER")
  empty:SetPoint("TOP", list, "TOP", 0, -30)

  local function fill()
    local zones = {}
    for mapID, nodes in pairs(M.db.nodes) do
      local z = { mapID = mapID, name = ZoneName(mapID), herb = 0, ore = 0 }
      for _, n in ipairs(nodes) do z[n.kind] = (z[n.kind] or 0) + 1 end
      table.insert(zones, z)
    end
    table.sort(zones, function(a, b) return a.name < b.name end)
    list:SetItems(zones)
    empty:SetShown(#zones == 0)
  end
  page.Fill = fill
  R:Listen("NODES_CHANGED", function() if page:IsVisible() then fill() end end)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  local pending
  R:OnUnit("player", "UNIT_SPELLCAST_SENT", function(_, target, castGUID, spellID)
    local kind = SpellKind(spellID)
    if kind and type(target) == "string" and not IsSecret(target) and target ~= "" then
      pending = { kind = kind, name = target, guid = castGUID }
      M:Learn(kind, target)
    else
      pending = nil
    end
  end)
  R:OnUnit("player", "UNIT_SPELLCAST_SUCCEEDED", function(_, castGUID, spellID)
    if not pending then return end
    if pending.guid and castGUID and not IsSecret(castGUID) and castGUID ~= pending.guid then return end
    local p = pending
    pending = nil
    M:Record(p.kind, p.name)
  end)
  R:OnUnit("player", "UNIT_SPELLCAST_FAILED", function() pending = nil end)
  R:OnUnit("player", "UNIT_SPELLCAST_INTERRUPTED", function() pending = nil end)

  self:EnableSparkle()
  self:BuildLayer()
  if not self.layer then
    R:On("ADDON_LOADED", function() if not M.layer then M:BuildLayer() end end)
    R:On("PLAYER_ENTERING_WORLD", function() if not M.layer then M:BuildLayer() end end)
  end

  R:Overlaps({ "Playfulls_Nodes" }, "ROZZAui Map nodes replaces it; disable it to avoid double pins.")
end
