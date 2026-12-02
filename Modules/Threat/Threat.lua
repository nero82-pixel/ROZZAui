-- Threat module: a small meter that shows in combat — who has how much threat
-- on your current target. Forever can hide threat values from addons; those
-- rows say "protected" instead of breaking.
local _, R = ...
local T, W = R.T, R.W

local M = R:NewModule("threat", {
  name = "Threat",
  icon = "threat",
  order = 30,
  desc = "Threat meter in combat for your target, plus a tiny DPS meter for you and your party.",
  replaces = "ForeverThreat",
  defaults = { showSolo = false, rows = 6, width = 230, pos = {}, dps = true, dpsPos = {}, wandVolume = 100 },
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
-- DPS meter: reads the game's own damage meter (C_DamageMeter). In combat
-- Forever hands addons those numbers as protected values: they can be shown
-- but not added up or compared, so the game's own order and totals are used.
---------------------------------------------------------------------------
local DPS_W, DPS_ROW, DPS_MAX = 170, 16, 5

local function DMAvailable()
  if not C_DamageMeter or not C_DamageMeter.GetCombatSessionFromType then return false end
  if C_DamageMeter.IsDamageMeterAvailable then
    local ok, v = pcall(C_DamageMeter.IsDamageMeterAvailable)
    if ok and Safe(v) and not v then return false end
  end
  return true
end

local function Session()
  local ST = Enum and Enum.DamageMeterSessionType or {}
  local MT = Enum and Enum.DamageMeterType or {}
  local current = ST.Current or 1
  local kind = MT.Dps or MT.DamageDone or 0
  local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, current, kind)
  if ok and type(s) == "table" then return s end
end

-- a number for display: works for plain and protected values
local function ShowNumber(fs, v)
  if v == nil then fs:SetText(T.Hex("dim", "—")); return end
  if Safe(v) then
    if v >= 1000000 then fs:SetText(string.format("%.2fm", v / 1000000))
    elseif v >= 10000 then fs:SetText(string.format("%.2fk", v / 1000))
    else fs:SetText(string.format("%.2f", v)) end
    return
  end
  -- protected number: format it to 2 decimals (formatting keeps it protected, but it still displays)
  local ok, txt = pcall(string.format, "%.2f", v)
  if ok and pcall(fs.SetText, fs, txt) then return end
  if AbbreviateNumbers then
    ok, txt = pcall(AbbreviateNumbers, v)
    if ok and pcall(fs.SetText, fs, txt) then return end
  end
  if not pcall(fs.SetText, fs, v) then fs:SetText(T.Hex("muted", "protected")) end
end

function M:BuildDps()
  if self.dpsFrame then return end
  local db = self.db
  local f = CreateFrame("Frame", "ROZZAuiDps", UIParent, "BackdropTemplate")
  self.dpsFrame = f
  W.Skin(f, "bg", "line", 0.8)
  f:SetWidth(DPS_W)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    db.dpsPos.point, db.dpsPos.relPoint, db.dpsPos.x, db.dpsPos.y = p, rp, x, y
  end)
  if db.dpsPos.point then f:SetPoint(db.dpsPos.point, UIParent, db.dpsPos.relPoint, db.dpsPos.x, db.dpsPos.y)
  else f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 12, -12) end
  f:SetScale(R.db.ui.scale)
  f.title = W.Caps(f, "DPS"); T.SetColor(f.title, "gold")
  f.title:SetPoint("TOPLEFT", 6, -5)
  f.rows = {}
  for i = 1, DPS_MAX do
    local r = CreateFrame("StatusBar", nil, f)
    r:SetHeight(DPS_ROW)
    r:SetPoint("TOPLEFT", 3, -18 - (i - 1) * (DPS_ROW + 1))
    r:SetPoint("TOPRIGHT", -3, -18 - (i - 1) * (DPS_ROW + 1))
    r:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    r:SetMinMaxValues(0, 1)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); T.SetColor(r.bg, "raised2")
    r.name = W.Text(r, "", 10, "text"); r.name:SetPoint("LEFT", 4, 0)
    r.val = W.Text(r, "", 10, "text", "bold", "RIGHT"); r.val:SetPoint("RIGHT", -4, 0)
    r.name:SetPoint("RIGHT", r.val, "LEFT", -4, 0)
    r:Hide()
    f.rows[i] = r
  end
  f.empty = W.Text(f, "", 10, "muted"); f.empty:SetPoint("TOPLEFT", 6, -20)
  f:Hide()
end

function M:UpdateDps()
  local f = self.dpsFrame
  if not f then return end
  if not self.db.dps or self.dpsTesting then if not self.dpsTesting then f:Hide() end return end
  if not DMAvailable() then f:Hide(); return end
  local s = Session()
  local sources = s and (s.combatSources or s.sources) or {}
  local n = 0
  local maxV = s and (s.maxAmount or s.maxAmountPerSecond)
  for i = 1, math.min(#sources, DPS_MAX) do
    local src = sources[i]
    local r = f.rows[i]
    local v = src.amountPerSecond or src.totalAmount
    local name = src.name
    local class = src.classFilename or src.classFileName
    local cc = Safe(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if Safe(name) and name then
      local short = name:match("^(%S+)") or name -- first name only, it's a tiny meter
      r.name:SetText(short)
    elseif not pcall(r.name.SetText, r.name, name) then
      r.name:SetText("?")
    end
    if cc then r:SetStatusBarColor(cc.r, cc.g, cc.b, 0.55) else
      local c = T.c.vendor; r:SetStatusBarColor(c[1], c[2], c[3], 0.45)
    end
    local top = maxV or (sources[1] and (sources[1].amountPerSecond or sources[1].totalAmount))
    if not pcall(r.SetMinMaxValues, r, 0, top or 1) then r:SetMinMaxValues(0, 1) end
    if not pcall(r.SetValue, r, v or 0) then r:SetValue(0) end
    ShowNumber(r.val, v)
    r:Show()
    n = i
  end
  for i = n + 1, DPS_MAX do f.rows[i]:Hide() end
  f.empty:SetShown(n == 0)
  f.empty:SetText("No damage yet")
  f:SetHeight(20 + math.max(1, n) * (DPS_ROW + 1) + 2)
  f:Show()
end

function M:TestDps()
  self:BuildDps()
  local f = self.dpsFrame
  self.dpsTesting = true
  local me = UnitName("player") or "You"
  local _, myClass = UnitClass("player")
  local demo = { { me, myClass, 412 }, { "Tankard", "WARRIOR", 305 }, { "Shadowfang", "ROGUE", 288 }, { "Leafy", "DRUID", 97 } }
  for i, d in ipairs(demo) do
    local r = f.rows[i]
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[d[2]]
    if cc then r:SetStatusBarColor(cc.r, cc.g, cc.b, 0.55) end
    r:SetMinMaxValues(0, demo[1][3]); r:SetValue(d[3])
    r.name:SetText(d[1]); ShowNumber(r.val, d[3]); r:Show()
  end
  for i = #demo + 1, DPS_MAX do f.rows[i]:Hide() end
  f.empty:Hide()
  f:SetHeight(20 + #demo * (DPS_ROW + 1) + 2)
  f:Show()
  C_Timer.After(20, function() M.dpsTesting = false; M:UpdateDps() end)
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

  local r3 = card("Position it", "Shows test bars for 20 seconds so you can drag the meters where you want them.")
  local tb = W.Button(r3, "Threat test", "primary", function() M:Test() end)
  tb:SetPoint("RIGHT", -12, 0)
  W.Button(r3, "DPS test", "secondary", function() M:TestDps() end):SetPoint("RIGHT", tb, "LEFT", -6, 0)

  local r4 = card("DPS meter", "Tiny meter for you and your party, top left by default. Each fight starts fresh; the last one stays up after combat.")
  W.Toggle(r4, function() return M.db.dps end, function(v) M.db.dps = v; M:UpdateDps() end):SetPoint("RIGHT", -12, 0)

  local VOL = { 0, 10, 25, 50, 75, 100 }
  local r5 = card("Wand sound", "Turns sound effects down while you're shooting a wand, back up when you stop.")
  local function vi() for i, v in ipairs(VOL) do if v >= (M.db.wandVolume or 100) then return i end end return #VOL end
  local vs = W.Stepper(r5, vi, function(i) M.db.wandVolume = VOL[i] end, 1, 1, #VOL,
    function(i) return VOL[i] == 0 and "Muted" or VOL[i] == 100 and "Normal" or (VOL[i] .. "%") end)
  vs:SetWidth(110); vs:SetPoint("RIGHT", -12, 0)

  local info = W.Text(page, "Bars: green is safe, orange is getting close, red means you have or are about to pull aggro. "
    .. "\"protected\" means Forever is hiding that unit's threat from addons right now.", 11, "muted")
  info:SetPoint("TOPLEFT", PAD, y - 6); info:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
  info:SetWordWrap(true)
end

---------------------------------------------------------------------------
-- Wand volume: the game can't turn one sound down, so while you're shooting
-- a wand the sound-effects volume is lowered, and put back when you stop.
-- The volume to put back is saved, so a crash or /reload mid-shot restores it.
---------------------------------------------------------------------------
local function WandEquipped()
  for _, slot in ipairs({ 18, 16 }) do
    local id = GetInventoryItemID("player", slot)
    if id and not R.IsSecret(id) then
      local _, _, _, _, _, classID, subclassID = (C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant)(id)
      if classID == 2 and subclassID == 19 then return true end
    end
  end
  return false
end

function M:WandStart()
  local pct = self.db.wandVolume or 100
  if pct >= 100 or not WandEquipped() or R.db.wandRestore then return end
  local cur = tonumber(GetCVar("Sound_SFXVolume"))
  if not cur then return end
  R.db.wandRestore = cur
  SetCVar("Sound_SFXVolume", tostring(cur * pct / 100))
end

function M:WandStop()
  local v = R.db.wandRestore
  if v then
    SetCVar("Sound_SFXVolume", tostring(v))
    R.db.wandRestore = nil
  end
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self:WandStop() -- left lowered by a crash or reload mid-shot
  R:On("START_AUTOREPEAT_SPELL", function() M:WandStart() end)
  R:On("STOP_AUTOREPEAT_SPELL", function() M:WandStop() end)
  R:On("PLAYER_LOGOUT", function() M:WandStop() end)
  self:Build()
  R:On("PLAYER_REGEN_DISABLED", function() M:Start() end)
  R:On("PLAYER_REGEN_ENABLED", function() M:Stop() end)
  R:On("PLAYER_TARGET_CHANGED", function() if M.ticker then M:Update() end end)
  R:On("UNIT_THREAT_LIST_UPDATE", function() if M.ticker then M:Update() end end)
  R:Listen("APPEARANCE_CHANGED", function()
    if M.frame then M.frame:SetScale(R.db.ui.scale) end
    if M.dpsFrame then M.dpsFrame:SetScale(R.db.ui.scale) end
  end)

  self:BuildDps()
  for _, ev in ipairs({ "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_RESET" }) do
    R:On(ev, function() M:UpdateDps() end)
  end
  R:On("GROUP_ROSTER_UPDATE", function() M:UpdateDps() end)
  C_Timer.NewTicker(0.5, function() if InCombatLockdown() then M:UpdateDps() end end)
  self:UpdateDps()

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if isLoaded and isLoaded("ForeverThreat") then
    R:Print("ForeverThreat is still enabled. ROZZAui Threat replaces it; disable it to avoid two meters.")
  end
end
