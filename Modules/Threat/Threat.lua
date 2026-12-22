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
  defaults = { showSolo = false, rows = 6, width = 230, pos = {}, dps = true, dpsPos = {} },
})

local ROW_H, HEAD_H, SIDE, END = 20, 34, 9, 7 -- SIDE, END: inside the frame, left and right, and below
local BAR = T.media .. "Skin\\bar"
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

R:Movable("threat", { label = "Threat meter", module = "threat", at = { "BOTTOMRIGHT", -330, 240 },
  db = function() return M.db, "pos" end,
  build = function() if not M.frame:IsShown() then M.frame:SetHeight(HEAD_H + END + M.db.rows * (ROW_H + 2)) end end })

function M:Build()
  if self.frame then return end
  local db = self.db
  local f = CreateFrame("Frame", "ROZZAuiThreat", UIParent, "BackdropTemplate")
  self.frame = f
  W.Skin(f, "bg", "line", 0.92)
  f:SetWidth(db.width)
  f:SetFrameStrata("MEDIUM")
  f:EnableMouse(true)
  f:SetScale(R.db.ui.scale)
  R.Move.Attach("threat", f)
  f:Hide()

  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", SIDE, -5); head:SetPoint("TOPRIGHT", -SIDE, -5); head:SetHeight(HEAD_H - 7)
  local em = W.Emblem(head, self, 22); em:SetPoint("LEFT", 2, 0)
  self.title = W.Text(head, "Threat", 16, "goldSoft", "title")
  self.title:SetPoint("LEFT", em, "RIGHT", 6, 0)
  self.target = W.Text(head, "", 11, "soft")
  self.target:SetPoint("LEFT", self.title, "RIGHT", 8, 0)
  self.target:SetPoint("RIGHT", -4, 0)

  self.rows = {}
  self.note = W.Text(f, "", 11, "muted")
  self.note:SetPoint("TOPLEFT", SIDE + 3, -HEAD_H - 3)
end

function M:Row(i)
  local r = self.rows[i]
  if r then return r end
  local f = self.frame
  r = CreateFrame("Frame", nil, f)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", SIDE, -HEAD_H - (i - 1) * (ROW_H + 2))
  r:SetPoint("TOPRIGHT", -SIDE, -HEAD_H - (i - 1) * (ROW_H + 2))
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  T.SetColor(r.bg, "field")
  r.bar = r:CreateTexture(nil, "BORDER"); r.bar:SetTexture(BAR)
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
  local p = e.pct or 0
  if e.tanking or p >= 90 then return 0.72, 0.20, 0.15 end
  if p >= 70 then return 0.78, 0.46, 0.12 end
  return 0.27, 0.50, 0.20
end

function M:Render(list, targetName)
  local f = self.frame
  local db = self.db
  self.target:SetText(targetName or "")
  local n = math.min(#list, db.rows)
  local barMax = db.width - SIDE * 2
  for i = 1, n do
    local e = list[i]
    local r = self:Row(i)
    r.name:SetText(e.name) -- (class colours can't be read on the coloured bars)
    r.name:SetFontObject(T.Font(e.isMe and "bold" or "regular", 11))
    if e.protected and e.pct == nil then
      r.val:SetText(T.Hex("muted", "protected"))
      r.bar:SetWidth(0.01)
      r.bar:Hide()
    else
      local pct = math.max(0, math.min(100, e.pct or (e.tanking and 100 or 0)))
      local txt = math.floor(pct + 0.5) .. "%"
      if e.value and db.width >= 200 then txt = T.Hex("soft", ShortNumber(e.value) .. "  ") .. txt end
      r.val:SetText(txt)
      r.bar:SetWidth(math.max(0.01, barMax * pct / 100))
      r.bar:SetVertexColor(BarColor(e)); r.bar:SetAlpha(e.isMe and 1 or 0.75)
      r.bar:Show()
    end
    r:Show()
  end
  for i = n + 1, #self.rows do self.rows[i]:Hide() end
  if n == 0 then
    self.note:SetText("No threat yet")
    self.note:Show()
    f:SetHeight(HEAD_H + 30)
  else
    self.note:Hide()
    f:SetHeight(HEAD_H + END + n * (ROW_H + 2))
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
  self.ticker = R:Every(0.25, function() M:Update() end)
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
  R:After(20, function() if M.testing then M.testing = false; if not InCombatLockdown() then M.frame:Hide() end end end)
end

---------------------------------------------------------------------------
-- DPS meter: reads the game's own damage meter (C_DamageMeter). In combat
-- Forever hands addons those numbers as protected values: they can be shown
-- but not added up or compared, so the game's own order and totals are used.
---------------------------------------------------------------------------
local DPS_W, DPS_ROW, DPS_MAX, DPS_TOP = 186, 18, 5, 32
local function DpsHeight(n) return DPS_TOP + n * (DPS_ROW + 1) + END end
-- class colours, darker so the white words on them read
local function DpsColor(r, cc)
  if cc then r:SetStatusBarColor((cc.r or 1) * 0.75, (cc.g or 1) * 0.75, (cc.b or 1) * 0.75) else r:SetStatusBarColor(0.20, 0.46, 0.72) end
end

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

R:Movable("dps", { label = "DPS meter", module = "threat", at = { "TOPLEFT", 12, -12 },
  db = function() return M.db, "dpsPos" end, on = function() return M.db.dps end,
  build = function() if not M.dpsFrame:IsShown() then M.dpsFrame:SetHeight(DpsHeight(DPS_MAX)) end end })

function M:BuildDps()
  if self.dpsFrame then return end
  local f = CreateFrame("Frame", "ROZZAuiDps", UIParent, "BackdropTemplate")
  self.dpsFrame = f
  W.Skin(f, "bg", "line", 0.92)
  f:SetWidth(DPS_W)
  f:SetFrameStrata("MEDIUM")
  f:EnableMouse(true)
  f:SetScale(R.db.ui.scale)
  R.Move.Attach("dps", f)
  local em = W.Emblem(f, { id = "combat" }, 20); em:SetPoint("LEFT", f, "TOPLEFT", SIDE + 2, -19)
  f.title = W.Text(f, "Damage", 15, "goldSoft", "title")
  f.title:SetPoint("LEFT", em, "RIGHT", 6, 0)
  f.rows = {}
  for i = 1, DPS_MAX do
    local r = CreateFrame("StatusBar", nil, f)
    r:SetHeight(DPS_ROW)
    r:SetPoint("TOPLEFT", SIDE, -DPS_TOP - (i - 1) * (DPS_ROW + 1))
    r:SetPoint("TOPRIGHT", -SIDE, -DPS_TOP - (i - 1) * (DPS_ROW + 1))
    r:SetStatusBarTexture(BAR)
    r:SetMinMaxValues(0, 1)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); T.SetColor(r.bg, "field")
    r.name = W.Text(r, "", 10, "text"); r.name:SetPoint("LEFT", 4, 0)
    r.val = W.Text(r, "", 10, "text", "bold", "RIGHT"); r.val:SetPoint("RIGHT", -4, 0)
    r.name:SetPoint("RIGHT", r.val, "LEFT", -4, 0)
    r:Hide()
    f.rows[i] = r
  end
  f.empty = W.Text(f, "", 10, "muted"); f.empty:SetPoint("TOPLEFT", SIDE + 3, -DPS_TOP - 2)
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
  -- Bars are filled with damage per second when the game gives it, else total
  -- damage, so the bar's full length must be the same kind: the session's max
  -- of that kind, else the top source's (they come biggest first).
  local perSec = sources[1] and sources[1].amountPerSecond ~= nil
  local maxV
  if s then
    if perSec then maxV = s.maxAmountPerSecond else maxV = s.maxAmount end
  end
  for i = 1, math.min(#sources, DPS_MAX) do
    local src = sources[i]
    local r = f.rows[i]
    local v
    if perSec then v = src.amountPerSecond else v = src.totalAmount end
    local name = src.name
    local class = src.classFilename or src.classFileName
    local cc = Safe(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if Safe(name) and name then
      local short = name:match("^(%S+)") or name -- first name only, it's a tiny meter
      r.name:SetText(short)
    elseif not pcall(r.name.SetText, r.name, name) then
      r.name:SetText("?")
    end
    DpsColor(r, cc)
    local top = maxV
    if top == nil and sources[1] then
      if perSec then top = sources[1].amountPerSecond else top = sources[1].totalAmount end
    end
    if not pcall(r.SetMinMaxValues, r, 0, top or 1) then r:SetMinMaxValues(0, 1) end
    if not pcall(r.SetValue, r, v or 0) then r:SetValue(0) end
    ShowNumber(r.val, v)
    r:Show()
    n = i
  end
  for i = n + 1, DPS_MAX do f.rows[i]:Hide() end
  f.empty:SetShown(n == 0)
  f.empty:SetText("No damage yet")
  f:SetHeight(DpsHeight(math.max(1, n)))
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
    DpsColor(r, cc)
    r:SetMinMaxValues(0, demo[1][3]); r:SetValue(d[3])
    r.name:SetText(d[1]); ShowNumber(r.val, d[3]); r:Show()
  end
  for i = #demo + 1, DPS_MAX do f.rows[i]:Hide() end
  f.empty:Hide()
  f:SetHeight(DpsHeight(#demo))
  f:Show()
  R:After(20, function() M.dpsTesting = false; M:UpdateDps() end)
end

---------------------------------------------------------------------------
-- Hub page
---------------------------------------------------------------------------
function M:BuildPage(page)
  local L = W.Cards(page, { db = function() return M.db end })
  local card, toggle = L.card, L.toggle
  L.head("Threat", "Shows in combat with an enemy targeted. Drag it to move it.", 56)
  toggle(card("Show when solo", "Off: only when you're in a group or have a pet out."), "showSolo")
  W.Stepper(card("Rows", "How many players to list."), function() return M.db.rows end, function(v) M.db.rows = v end, 1, 3, 15, tostring):SetPoint("RIGHT", -12, 0)
  local r3 = card("Position it", "Shows test bars for 20 seconds so you can drag the meters where you want them.", 220)
  local tb = W.Button(r3, "Threat test", "primary", function() M:Test() end)
  tb:SetPoint("RIGHT", -12, 0)
  W.Button(r3, "DPS test", "secondary", function() M:TestDps() end):SetPoint("RIGHT", tb, "LEFT", -6, 0)
  toggle(card("DPS meter", "Tiny meter for you and your party, top left by default. Each fight starts fresh; the last one stays up after combat."), "dps", function() M:UpdateDps() end)

  local info = W.Text(page, "Bars: green is safe, orange is getting close, red means you have or are about to pull aggro. "
    .. "\"protected\" means Forever is hiding that unit's threat from addons right now.", 11, "muted")
  info:SetPoint("TOPLEFT", 22, L.y - 6); info:SetPoint("RIGHT", page, "RIGHT", -22, 0)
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
  -- (no threat events: they come dozens a second in a big pull, and it's
  -- already read four times a second)
  R:Listen("APPEARANCE_CHANGED", function()
    if M.frame then M.frame:SetScale(R.db.ui.scale) end
    if M.dpsFrame then M.dpsFrame:SetScale(R.db.ui.scale) end
  end)

  self:BuildDps()
  -- one redraw for however many of these come at once; in combat the half-second
  -- timer below does it
  local queued = false
  for _, ev in ipairs({ "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_RESET" }) do
    R:On(ev, function()
      if queued or InCombatLockdown() then return end
      queued = true
      R:After(0.1, function() queued = false; M:UpdateDps() end)
    end)
  end
  R:On("GROUP_ROSTER_UPDATE", function() M:UpdateDps() end)
  R:Every(0.5, function() if InCombatLockdown() then M:UpdateDps() end end)
  self:UpdateDps()

  R:Overlaps({ "ForeverThreat" }, "ROZZAui Threat replaces it; disable it to avoid two meters.")
end
