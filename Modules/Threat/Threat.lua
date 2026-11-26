-- Threat module: a small meter that shows in combat — who has how much threat
-- on your current target. Forever can hide threat values from addons; those
-- rows say "protected" instead of breaking.
local _, R = ...
local T, W = R.T, R.W

local M = R:NewModule("threat", {
  name = "Threat",
  icon = "threat",
  order = 30,
  desc = "Small threat meter in combat: who has how much threat on your target.",
  replaces = "ForeverThreat",
  defaults = { showSolo = false, rows = 6, width = 230, pos = {} },
})

local ROW_H, HEAD_H = 18, 24
local IsSecret = R.IsSecret

local function Safe(v) return v ~= nil and not IsSecret(v) end

local function Call(fn, ...)
  local ok, a, b, c, d, e = pcall(fn, ...)
  if not ok then return nil end
  return a, b, c, d, e
end

local function Truthy(v) return Safe(v) and v and true or false end

---------------------------------------------------------------------------
-- Reading threat
---------------------------------------------------------------------------
local function Units()
  local list = { "player" }
  if Truthy(Call(UnitExists, "pet")) then table.insert(list, "pet") end
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do table.insert(list, "raid" .. i) end
  elseif IsInGroup() then
    for i = 1, GetNumSubgroupMembers() do
      table.insert(list, "party" .. i)
      table.insert(list, "partypet" .. i)
    end
  end
  return list
end

local function ValidTarget()
  if not Truthy(Call(UnitExists, "target")) then return false end
  if Truthy(Call(UnitIsDead, "target")) then return false end
  return Truthy(Call(UnitCanAttack, "player", "target"))
end

local function Read(unit)
  if not Truthy(Call(UnitExists, unit)) then return nil end
  if unit ~= "player" and unit ~= "pet" and Truthy(Call(UnitIsUnit, unit, "player")) then return nil end
  local name = Call(UnitName, unit)
  if not Safe(name) or not name then return nil end
  local _, class = Call(UnitClass, unit)
  local e = { unit = unit, name = name, class = Safe(class) and class or nil,
    isMe = unit == "player", isPet = unit:find("pet") ~= nil }
  local tanking, status, scaled, _, value = Call(UnitDetailedThreatSituation, unit, "target")
  if Safe(tanking) then e.tanking = tanking and true or false elseif tanking ~= nil then e.protected = true end
  if Safe(scaled) then e.pct = scaled elseif scaled ~= nil then e.protected = true end
  if Safe(value) then e.value = value elseif value ~= nil then e.protected = true end
  if Safe(status) then e.status = status end
  if e.pct == nil and not e.tanking and not e.protected and e.status == nil then return nil end
  return e
end

local function Gather()
  local list = {}
  for _, u in ipairs(Units()) do
    local e = Read(u)
    if e then table.insert(list, e) end
  end
  table.sort(list, function(a, b)
    if (a.tanking or false) ~= (b.tanking or false) then return a.tanking == true end
    return (a.pct or -1) > (b.pct or -1)
  end)
  return list
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local function ShortNumber(v)
  v = v / 100 -- the game reports threat x100
  if v >= 1000000 then return string.format("%.1fm", v / 1000000) end
  if v >= 1000 then return string.format("%.1fk", v / 1000) end
  return tostring(math.floor(v + 0.5))
end

function M:Build()
  if self.frame then return end
  local db = self.db
  local f = CreateFrame("Frame", "ROZZAuiThreat", UIParent, "BackdropTemplate")
  self.frame = f
  W.Skin(f, "bg", "line", 0.88)
  f:SetWidth(db.width)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    db.pos.point, db.pos.relPoint, db.pos.x, db.pos.y = p, rp, x, y
  end)
  if db.pos.point then f:SetPoint(db.pos.point, UIParent, db.pos.relPoint, db.pos.x, db.pos.y)
  else f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -330, 240) end
  f:SetScale(R.db.ui.scale)
  f:Hide()

  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", 1, -1); head:SetPoint("TOPRIGHT", -1, -1); head:SetHeight(HEAD_H)
  W.Fill(head, "bar"):SetAllPoints()
  self.title = W.Caps(head, "Threat")
  T.SetColor(self.title, "gold")
  self.title:SetPoint("LEFT", 8, 0)
  self.target = W.Text(head, "", 11, "soft")
  self.target:SetPoint("LEFT", self.title, "RIGHT", 8, 0)
  self.target:SetPoint("RIGHT", -8, 0)

  self.rows = {}
  self.note = W.Text(f, "", 11, "muted")
  self.note:SetPoint("TOPLEFT", 8, -HEAD_H - 6)
end

function M:Row(i)
  local r = self.rows[i]
  if r then return r end
  local f = self.frame
  r = CreateFrame("Frame", nil, f)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", 4, -HEAD_H - 3 - (i - 1) * (ROW_H + 2))
  r:SetPoint("TOPRIGHT", -4, -HEAD_H - 3 - (i - 1) * (ROW_H + 2))
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  T.SetColor(r.bg, "raised2")
  r.bar = r:CreateTexture(nil, "BORDER")
  r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT")
  r.name = W.Text(r, "", 11, "text")
  r.name:SetPoint("LEFT", 6, 0)
  r.val = W.Text(r, "", 11, "text", "bold", "RIGHT")
  r.val:SetPoint("RIGHT", -6, 0)
  r.name:SetPoint("RIGHT", r.val, "LEFT", -6, 0)
  self.rows[i] = r
  return r
end

local function BarColor(e)
  if e.tanking then return "loss" end
  local p = e.pct or 0
  if p >= 90 then return "loss" end
  if p >= 70 then return "warn" end
  return "gain"
end

function M:Render(list, targetName)
  local f = self.frame
  local db = self.db
  self.target:SetText(targetName or "")
  local n = math.min(#list, db.rows)
  local barMax = (db.width - 8)
  for i = 1, n do
    local e = list[i]
    local r = self:Row(i)
    local cc = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
    local name = e.name
    if cc and not e.isPet then name = "|c" .. cc.colorStr .. name .. "|r" end
    if e.tanking then name = name .. T.Hex("muted", "  tank") end
    r.name:SetText(name)
    r.name:SetFontObject(T.Font(e.isMe and "bold" or "regular", 11))
    if e.protected and e.pct == nil then
      r.val:SetText(T.Hex("muted", "protected"))
      r.bar:SetWidth(0.01)
      r.bar:Hide()
    else
      local pct = math.max(0, math.min(100, e.pct or (e.tanking and 100 or 0)))
      local txt = math.floor(pct + 0.5) .. "%"
      if e.value and db.width >= 200 then txt = T.Hex("muted", ShortNumber(e.value) .. "  ") .. txt end
      r.val:SetText(txt)
      r.bar:SetWidth(math.max(0.01, barMax * pct / 100))
      local c = T.c[BarColor(e)]
      r.bar:SetColorTexture(c[1], c[2], c[3], e.isMe and 0.55 or 0.35)
      r.bar:Show()
    end
    r:Show()
  end
  for i = n + 1, #self.rows do self.rows[i]:Hide() end
  if n == 0 then
    self.note:SetText("No threat yet")
    self.note:Show()
    f:SetHeight(HEAD_H + 26)
  else
    self.note:Hide()
    f:SetHeight(HEAD_H + 6 + n * (ROW_H + 2))
  end
end

---------------------------------------------------------------------------
-- Update loop (only runs in combat)
---------------------------------------------------------------------------
function M:Update()
  if self.testing then return end
  local f = self.frame
  local inCombat = Truthy(Call(UnitAffectingCombat, "player")) or InCombatLockdown()
  if not inCombat or not ValidTarget() then f:Hide(); return end
  local grouped = IsInGroup() or Truthy(Call(UnitExists, "pet"))
  if not grouped and not self.db.showSolo then f:Hide(); return end
  local list = Gather()
  local tname = Call(UnitName, "target")
  self:Render(list, Safe(tname) and tname or "")
  f:Show()
end

function M:Start()
  if self.ticker then return end
  self.ticker = C_Timer.NewTicker(0.25, function() M:Update() end)
  self:Update()
end

function M:Stop()
  if self.ticker then self.ticker:Cancel(); self.ticker = nil end
  if not self.testing and self.frame then self.frame:Hide() end
end

function M:Test()
  self:Build()
  if self.testing then
    self.testing = false
    self.frame:Hide()
    return
  end
  self.testing = true
  local me = UnitName("player") or "You"
  local _, myClass = UnitClass("player")
  self:Render({
    { name = "Tankard", class = "WARRIOR", tanking = true, pct = 100, value = 452000 },
    { name = me, class = myClass, isMe = true, pct = 84, value = 380000 },
    { name = "Shadowfang", class = "ROGUE", pct = 61, value = 276000 },
    { name = "Leafy", class = "DRUID", pct = 22, value = 99000 },
    { name = "Wolf", isPet = true, protected = true },
  }, "Test target")
  self.frame:Show()
  C_Timer.After(20, function() if M.testing then M.testing = false; if not InCombatLockdown() then M.frame:Hide() end end end)
end

---------------------------------------------------------------------------
-- Hub page
---------------------------------------------------------------------------
function M:BuildPage(page)
  local PAD, y = 22, -20
  W.Text(page, "Threat", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "Shows in combat with an enemy targeted. Drag it to move it.", 12, "muted")
  sub:SetPoint("TOPLEFT", PAD, y - 24)
  y = y - 56

  local function card(label, desc)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    W.Text(row, desc, 11, "muted"):SetPoint("TOPLEFT", 12, -28)
    y = y - 60
    return row
  end

  local r1 = card("Show when solo", "Off: only when you're in a group or have a pet out.")
  W.Toggle(r1, function() return M.db.showSolo end, function(v) M.db.showSolo = v end):SetPoint("RIGHT", -12, 0)

  local r2 = card("Rows", "How many players to list.")
  local st = W.Stepper(r2, function() return M.db.rows end, function(v) M.db.rows = v end, 1, 3, 15, function(v) return tostring(v) end)
  st:SetPoint("RIGHT", -12, 0)

  local r3 = card("Position it", "Shows test bars for 20 seconds so you can drag the meter where you want it.")
  W.Button(r3, "Show test bars", "primary", function() M:Test() end):SetPoint("RIGHT", -12, 0)

  local info = W.Text(page, "Bars: green is safe, orange is getting close, red means you have or are about to pull aggro. "
    .. "\"protected\" means Forever is hiding that unit's threat from addons right now.", 11, "muted")
  info:SetPoint("TOPLEFT", PAD, y - 6); info:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
  info:SetWordWrap(true)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self:Build()
  R:On("PLAYER_REGEN_DISABLED", function() M:Start() end)
  R:On("PLAYER_REGEN_ENABLED", function() M:Stop() end)
  R:On("PLAYER_TARGET_CHANGED", function() if M.ticker then M:Update() end end)
  R:On("UNIT_THREAT_LIST_UPDATE", function() if M.ticker then M:Update() end end)
  R:Listen("APPEARANCE_CHANGED", function() if M.frame then M.frame:SetScale(R.db.ui.scale) end end)

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if isLoaded and isLoaded("ForeverThreat") then
    R:Print("ForeverThreat is still enabled. ROZZAui Threat replaces it; disable it to avoid two meters.")
  end
end
