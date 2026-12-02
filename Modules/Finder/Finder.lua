-- Target finder: type a mob's name (or several, separated by commas).
--   Find    a secure macro button: targets the nearest match (works past
--           nameplate range) and puts a raid marker on it.
--   Matches every match with a nameplate in view gets its own marker and its
--           own small button: click one to target exactly that one.
--   Alert   optional chime and flash when a match comes into view.
-- Targeting and marking both happen inside your click (macro lines): the game
-- doesn't let addons place markers on their own. Markers work solo, or when you
-- lead or assist a group. Nameplates must be turned on to see matches in an
-- area. In combat the buttons can't be rebuilt, so the list freezes until it ends.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret

local M = R:NewModule("finder", {
  name = "Target finder",
  icon = "search",
  order = 45,
  desc = "Type a name (mob, NPC or player): one button targets and marks it, and every one in view gets its own marker and target button.",
  defaults = { names = "", mark = true, alert = true, shown = false, pos = {}, maxMarks = 8 },
})

-- skull first, then cross, square, moon, triangle, diamond, circle, star
local ORDER = { 8, 7, 6, 5, 4, 3, 2, 1 }
local MAXBTN = 8
local function MarkIcon(i) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i end

_G["BINDING_NAME_CLICK ROZZAuiFindButton:LeftButton"] = "Find target"

function M:Names()
  local out = {}
  for part in (self.db.names or ""):gmatch("[^,]+") do
    local n = part:gsub("^%s+", ""):gsub("%s+$", "")
    if n ~= "" then table.insert(out, n) end
  end
  return out
end

local function NameOf(unit)
  local n = UnitName(unit)
  if not n or IsSecret(n) then return nil end
  return n
end

function M:Matches(name)
  if not name then return false end
  local lname = name:lower()
  -- whole name or part of it: "murloc" finds every Murloc
  for _, n in ipairs(self:Names()) do
    if lname:find(n:lower(), 1, true) then return true end
  end
  return false
end

-- Can we put markers on things? Solo, or as group leader / assistant.
local function CanMark()
  if not IsInGroup() then return true end
  return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") or false
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
function M:Build()
  if self.bar then return end
  local f = W.Frame(UIParent, 320, 74, "bg", "line")
  f:SetFrameStrata("MEDIUM")
  f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    M.db.pos = { p, rp, x, y }
  end)
  local p = self.db.pos
  if p and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOP", UIParent, "TOP", 0, -120) end

  local close = W.IconButton(f, "close", 22, function() M:SetShown(false) end, "Hide (the dock button brings it back)")
  close:SetPoint("TOPRIGHT", -4, -4)

  -- name box
  local box = CreateFrame("EditBox", nil, f, "BackdropTemplate")
  W.Skin(box, "field", "lineSoft")
  box:SetHeight(26)
  box:SetPoint("TOPLEFT", 8, -8); box:SetPoint("TOPRIGHT", -112, -8)
  box:SetAutoFocus(false)
  box:SetFontObject(T.Font("regular", 12))
  box:SetTextInsets(26, 8, 0, 0)
  W.Icon(box, "search", 12, "muted"):SetPoint("LEFT", 9, 0)
  box.hint = W.Text(box, "Mob, NPC or player (part of a name works)", 12, "dim"); box.hint:SetPoint("LEFT", 26, 0)
  box:SetText(self.db.names or "")
  box.hint:SetShown(box:GetText() == "")
  box:SetScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == "") end)
  local function commit(s)
    s:ClearFocus()
    M.db.names = s:GetText()
    M:Apply()
  end
  box:SetScript("OnEnterPressed", commit)
  box:SetScript("OnEditFocusLost", function(s) if s:GetText() ~= (M.db.names or "") then commit(s) end end)
  box:SetScript("OnEscapePressed", function(s) s:SetText(M.db.names or ""); s:ClearFocus() end)
  self.box = box

  -- Find: secure macro
  local find = CreateFrame("Button", "ROZZAuiFindButton", f, "SecureActionButtonTemplate, BackdropTemplate")
  find:SetSize(76, 26)
  find:SetPoint("LEFT", box, "RIGHT", 6, 0)
  find:RegisterForClicks("AnyUp", "AnyDown")
  W.Skin(find, "raised", "gold")
  local ft = W.Text(find, "Find", 12, "gold", "bold", "CENTER"); ft:SetPoint("CENTER")
  find:SetAttribute("type", "macro")
  find:HookScript("PostClick", function() C_Timer.After(0.3, function() M:Scan() end) end)
  find:SetScript("OnEnter", function(s)
    W.Tip(s, "Find", { "Marks every match in view, then targets the nearest one.", T.Hex("muted", "Key binding: Key Bindings > AddOns > ROZZAui > Find target.") })
  end)
  find:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.find = find

  -- found row
  f.status = W.Text(f, "", 11, "muted"); f.status:SetPoint("TOPLEFT", 10, -44)
  self.btns = {}
  for i = 1, MAXBTN do
    local b = CreateFrame("Button", "ROZZAuiFindMatch" .. i, f, "SecureActionButtonTemplate, BackdropTemplate")
    b:SetSize(30, 30)
    b:RegisterForClicks("AnyUp", "AnyDown")
    W.Skin(b, "raised", "lineSoft")
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 4, -4); b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b:SetAttribute("type", "macro")
    b:SetPoint("TOPLEFT", 8 + (i - 1) * 34, -40)
    b:SetScript("OnEnter", function(s)
      if not s.unit then return end
      local hp = UnitHealth(s.unit); local mx = UnitHealthMax(s.unit)
      local pct = (not IsSecret(hp) and not IsSecret(mx) and mx and mx > 0) and (math.floor(hp / mx * 100) .. "% health") or ""
      W.Tip(s, s.name or "?", { pct, T.Hex("muted", s.planMark and "Click to target and mark this one." or "Click to target this one.") })
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    self.btns[i] = b
  end
  self.bar = f
  f:SetShown(self.db.shown)
end

function M:SetShown(v)
  self.db.shown = v and true or false
  if self.bar then self.bar:SetShown(self.db.shown) end
  if v then self:Apply() end
end

-- Settings changed: rebuild everything (out of combat only).
function M:Apply()
  if not self.find then return end
  if InCombatLockdown() then self.dirty = true return end
  self:Scan()
end

-- Macro lines that target the nearest match by name: exact first, then any
-- partial match (friendly NPCs and players too).
function M:TargetLines()
  local names, lines = self:Names(), {}
  for i, n in ipairs(names) do
    table.insert(lines, (i == 1 and "/targetexact " or "/targetexact [noexists] ") .. n)
  end
  for _, n in ipairs(names) do table.insert(lines, "/target [noexists] " .. n) end
  return lines
end

---------------------------------------------------------------------------
-- Marking and scanning nameplates
---------------------------------------------------------------------------
function M:FreeMark(taken)
  for _, i in ipairs(ORDER) do
    if not taken[i] then return i end
  end
end

local function TakenMarks()
  local taken = {}
  for i = 1, 40 do
    local u = "nameplate" .. i
    if UnitExists(u) then
      local m = GetRaidTargetIndex(u)
      if m and not IsSecret(m) then taken[m] = true end
    end
  end
  if UnitExists("target") then
    local m = GetRaidTargetIndex("target")
    if m and not IsSecret(m) then taken[m] = true end
  end
  return taken
end

-- Find every match with a nameplate, mark it, and point a button at it.
function M:Scan()
  if not self.bar then return end
  local found = {}
  if #self:Names() > 0 then
    for i = 1, 40 do
      local u = "nameplate" .. i
      if UnitExists(u) and not UnitIsDead(u) and self:Matches(NameOf(u)) then
        table.insert(found, u)
      end
    end
  end
  -- markers each one will get when clicked (kept if it already has one)
  local plan = {}
  if self.db.mark and CanMark() then
    local taken, n = TakenMarks(), 0
    for _, u in ipairs(found) do
      local m = GetRaidTargetIndex(u)
      if not m or IsSecret(m) then
        n = n + 1
        local free = n <= (self.db.maxMarks or 8) and self:FreeMark(taken)
        if free then plan[u] = free; taken[free] = true end
      end
    end
  end

  -- alert on new matches
  local guids = {}
  for _, u in ipairs(found) do
    local g = UnitGUID(u)
    if g and not IsSecret(g) then
      guids[g] = true
      if self.db.alert and self.seen and not self.seen[g] then
        PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
        if self.bar and UIFrameFlash then UIFrameFlash(self.bar, 0.2, 0.4, 1.2, true, 0, 0.2) end
      end
    end
  end
  self.seen = guids

  -- buttons (secure: only out of combat)
  if InCombatLockdown() then
    self.dirty = true
    self.bar.status:SetText(#found .. " in view (list updates after combat)")
    return
  end
  for i, b in ipairs(self.btns) do
    local u = found[i]
    if u then
      b.unit, b.name, b.planMark = u, NameOf(u), plan[u]
      b:SetAttribute("macrotext", "/target " .. u .. (plan[u] and ("\n/tm " .. plan[u]) or ""))
      local m = GetRaidTargetIndex(u)
      if m and not IsSecret(m) then m = m else m = plan[u] end
      if m then
        b.icon:SetTexture(MarkIcon(m)); b.icon:SetTexCoord(0, 1, 0, 1)
        b.icon:SetAlpha(plan[u] and 0.45 or 1) -- faded: the marker it gets when clicked
      else
        SetPortraitTexture(b.icon, u); b.icon:SetTexCoord(0.15, 0.85, 0.15, 0.85); b.icon:SetAlpha(1)
      end
      b:Show()
    else
      b.unit, b.planMark = nil, nil
      b:SetAttribute("macrotext", nil)
      b:Hide()
    end
  end

  -- Find: mark every match in view, then target the nearest by name. With none
  -- in view, mark whatever it targets. Macros are capped at 255 characters.
  local lines = { }
  for _, u in ipairs(found) do
    if plan[u] then
      local add = { "/target " .. u, "/tm " .. plan[u] }
      local len = #table.concat(lines, "\n") + #table.concat(add, "\n") + 60
      if len < 200 then for _, l in ipairs(add) do table.insert(lines, l) end end
    end
  end
  table.insert(lines, "/cleartarget")
  for _, l in ipairs(self:TargetLines()) do table.insert(lines, l) end
  if self.db.mark and CanMark() and not next(plan) and #found == 0 then
    local free = self:FreeMark(TakenMarks())
    if free then table.insert(lines, "/tm [exists] " .. free) end
  end
  local text = #self:Names() > 0 and table.concat(lines, "\n") or ""
  while #text > 255 do -- drop target-by-name fallbacks from the end until it fits
    lines[#lines] = nil
    text = table.concat(lines, "\n")
  end
  self.find:SetAttribute("macrotext", text)
  local names = self:Names()
  if #names == 0 then
    self.bar.status:SetText(T.Hex("dim", "Type a name, then Enter."))
  elseif #found == 0 then
    self.bar.status:SetText(T.Hex("dim", "None in view. Find still reaches further."))
  end
  self.bar.status:SetShown(#found == 0)
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(page)
  local PAD, y = 22, -20
  W.Text(page, "Target finder", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "Type a mob's name in the finder bar. Find targets the nearest one and marks it; every one with a nameplate in view gets its own marker and target button.", 12, "muted")
  sub:SetPoint("TOPLEFT", PAD, y - 24); sub:SetPoint("RIGHT", page, "RIGHT", -PAD, 0); sub:SetWordWrap(true)
  y = y - 76
  local function card(label, desc)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    local d = W.Text(row, desc, 11, "muted"); d:SetPoint("TOPLEFT", 12, -28); d:SetPoint("RIGHT", -170, 0)
    y = y - 60
    return row
  end
  local r1 = card("Show the finder bar", "Drag it anywhere. The dock button shows and hides it too.")
  W.Toggle(r1, function() return M.db.shown end, function(v) M:SetShown(v) end):SetPoint("RIGHT", -12, 0)
  local r2 = card("Mark what it finds", "Skull, cross, square and on down, when you click Find or a match. Solo, or when you lead or assist.")
  W.Toggle(r2, function() return M.db.mark end, function(v) M.db.mark = v end):SetPoint("RIGHT", -12, 0)
  local r3 = card("Alert when one comes into view", "A chime and a flash of the bar.")
  W.Toggle(r3, function() return M.db.alert end, function(v) M.db.alert = v end):SetPoint("RIGHT", -12, 0)
  local note = W.Text(page, "Matches in an area need nameplates on: V for enemies, Shift-V for friendly NPCs and players. Find works without them. Part of a name works: \"murloc\" finds every Murloc. Also: /rfind Name", 11, "muted")
  note:SetPoint("TOPLEFT", PAD, y - 6); note:SetPoint("RIGHT", page, "RIGHT", -PAD, 0); note:SetWordWrap(true)
end

function M:OnDockClick() self:SetShown(not self.db.shown) end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self:Build()
  self:Apply()
  local function soon()
    if M.pending then return end
    M.pending = true
    C_Timer.After(0.25, function() M.pending = false; if M.db.shown then M:Scan() end end)
  end
  R:On("NAME_PLATE_UNIT_ADDED", soon)
  R:On("NAME_PLATE_UNIT_REMOVED", soon)
  R:On("RAID_TARGET_UPDATE", soon)
  R:On("UNIT_HEALTH", function(u) if u and type(u) == "string" and u:find("^nameplate") then soon() end end)
  R:On("PLAYER_REGEN_ENABLED", function()
    if M.dirty then M.dirty = false; M:Apply() end
  end)
  SLASH_ROZZAUIFIND1 = "/rfind"
  SlashCmdList.ROZZAUIFIND = function(msg)
    msg = msg and msg:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if msg ~= "" then
      M.db.names = msg
      if M.box then M.box:SetText(msg) end
    end
    M:SetShown(true)
  end
end
