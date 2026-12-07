-- Target finder: type a name (or several, separated by commas) and press Find
-- (or its key). Each press targets the nearest match and gives it a marker:
-- the first name gets a skull, the second a cross, and so on. With several
-- names, each press moves on to the next name.
--
-- How (worked out the hard way on Forever): a secure button made by an addon
-- can't run a name-targeting macro there, but a macro you press from your own
-- action bar can. So the finder keeps a character macro, ROZZAfind, up to date
-- (the Find button hands it to you to put on a bar). Its lines:
--   /targetexact, then /target   nearest match by name
--   /cleartarget [dead]          let go of a dead one
--   /tm [exists,nodead] !N       set marker N, never toggling it off
-- After each press (seen through UseAction), it moves on to the next name.
-- It can't be rewritten in combat, so it stays on its current name there.
-- Mark Your Target (GPL-3.0) showed the macro approach; this is ROZZAui's own code.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local function Flag(v) -- a yes/no the game may hide: hidden counts as no
  return v and not IsSecret(v)
end

local M = R:NewModule("finder", {
  name = "Target finder",
  icon = "search",
  order = 45,
  desc = "Type a name, press ROZZAfind on your bar: it targets the nearest one and marks it. Several names step through skull, cross, square...",
  defaults = { names = "", mark = true, alert = true, shown = false, pos = {} },
})

local MARKS = { 8, 7, 6, 5, 4, 3, 2, 1 } -- skull, cross, square, moon, triangle, diamond, circle, star
local MAXNAMES = #MARKS
local function MarkIcon(i) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i end


function M:Names()
  local out = {}
  for part in (self.db.names or ""):gmatch("[^,]+") do
    local n = part:gsub("^%s+", ""):gsub("%s+$", "")
    if n ~= "" and #out < MAXNAMES then table.insert(out, n) end
  end
  return out
end

-- The macro for one name: target the nearest match, let go if it's dead,
-- mark it (without toggling).
function M:MacroFor(name, mark)
  local lines = { "/cleartarget", "/targetexact " .. name, "/target [noexists] " .. name, "/cleartarget [dead]" }
  if self.db.mark and mark then table.insert(lines, "/tm [exists,nodead] !" .. mark) end
  local text = table.concat(lines, "\n")
  if #text > 255 then text = text:sub(1, 255) end
  return text
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
function M:Build()
  if self.bar then return end
  local f = W.Frame(UIParent, 330, 66, "bg", "line")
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

  local box = CreateFrame("EditBox", nil, f, "BackdropTemplate")
  W.Skin(box, "field", "lineSoft")
  box:SetHeight(26)
  box:SetPoint("TOPLEFT", 8, -8); box:SetPoint("TOPRIGHT", -112, -8)
  box:SetAutoFocus(false)
  box:SetFontObject(T.Font("regular", 12))
  box:SetTextInsets(26, 8, 0, 0)
  W.Icon(box, "search", 12, "muted"):SetPoint("LEFT", 9, 0)
  box.hint = W.Text(box, "Name, or several: Name, Name", 12, "dim"); box.hint:SetPoint("LEFT", 26, 0)
  box:SetText(self.db.names or "")
  box.hint:SetShown(box:GetText() == "")
  box:SetScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == "") end)
  local function commit(s)
    s:ClearFocus()
    M.db.names = s:GetText()
    M.next = 1
    M:Apply()
  end
  box:SetScript("OnEnterPressed", commit)
  box:SetScript("OnEditFocusLost", function(s) if s:GetText() ~= (M.db.names or "") then commit(s) end end)
  box:SetScript("OnEscapePressed", function(s) s:SetText(M.db.names or ""); s:ClearFocus() end)
  self.box = box

  -- Find: hands you the ROZZAfind macro to put on an action bar
  local find = CreateFrame("Button", nil, f, "BackdropTemplate")
  find:SetSize(76, 26)
  find:SetPoint("LEFT", box, "RIGHT", 6, 0)
  W.Skin(find, "raised", "gold")
  local ft = W.Text(find, "Find", 12, "gold", "bold", "CENTER"); ft:SetPoint("CENTER")
  find:SetScript("OnClick", function() M:HandOver() end)
  find:SetScript("OnEnter", function(s)
    local names = M:Names()
    local slot = M:MacroSlot()
    local lines = { "Press ROZZAfind on your action bar: it targets the nearest match and marks it." }
    for i, n in ipairs(names) do table.insert(lines, "|T" .. MarkIcon(MARKS[i]) .. ":14:14:0:0|t " .. n) end
    if #names > 1 then table.insert(lines, T.Hex("muted", "Each press moves on to the next name.")) end
    table.insert(lines, slot and T.Hex("gain", "ROZZAfind is on your bars (slot " .. slot .. ").")
      or T.Hex("warn", "Click to pick it up, then drop it on an action bar."))
    table.insert(lines, T.Hex("muted", "Give that bar slot a key in Key Bindings for one-key finding."))
    W.Tip(s, "Find", lines)
  end)
  find:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.find = find

  f.status = W.Text(f, "", 11, "muted"); f.status:SetPoint("TOPLEFT", 10, -42); f.status:SetPoint("RIGHT", -10, 0)
  self.bar = f
  f:SetShown(self.db.shown)
end

function M:SetShown(v)
  self.db.shown = v and true or false
  if self.bar then self.bar:SetShown(self.db.shown) end
end

---------------------------------------------------------------------------
-- The ROZZAfind macro
---------------------------------------------------------------------------
local MACRO = "ROZZAfind"
M.next = 1

local function MacroIndex()
  local ok, idx = pcall(GetMacroIndexByName, MACRO)
  return ok and idx and idx > 0 and idx or nil
end

-- Which action bar slot holds ROZZAfind, if any.
function M:MacroSlot()
  local idx = MacroIndex()
  if not idx or not GetActionInfo then return nil end
  for slot = 1, 180 do
    local kind, id = GetActionInfo(slot)
    if kind == "macro" and (id == idx or (GetMacroInfo and id and GetMacroInfo(id) == MACRO)) then return slot end
  end
  return nil
end

-- Write the current name's macro into ROZZAfind (out of combat).
function M:Apply()
  if InCombatLockdown() then self.dirty = true return end
  local names = self:Names()
  if self.next > #names then self.next = 1 end
  local body = names[self.next] and self:MacroFor(names[self.next], MARKS[self.next])
    or "/run print('ROZZAui finder: type a name in the finder bar first')"
  local idx = MacroIndex()
  if idx then
    pcall(EditMacro, idx, MACRO, nil, body)
  elseif CreateMacro then
    pcall(CreateMacro, MACRO, "INV_MISC_SPYGLASS_03", body, true)
  end
  self.body = body
  self:ShowNext()
end

function M:HandOver()
  if InCombatLockdown() then R:Print("finder: after combat.") return end
  self:Apply()
  local idx = MacroIndex()
  if not idx then
    R:Print("finder: couldn't make the ROZZAfind macro. Your character macro slots may be full: free one, then /reload.")
    return
  end
  local slot = self:MacroSlot()
  if slot then
    R:Print("finder: ROZZAfind is on your action bar (slot " .. slot .. "). Press it there to find and mark.")
  else
    PickupMacro(idx)
    R:Print("finder: drop ROZZAfind on an action bar slot, then press it to find and mark.")
  end
end

-- ROZZAfind was just pressed (any bar, click or key): move on to the next name.
function M:Used()
  -- whatever it targeted, you've found: no chime for it later
  C_Timer.After(0.2, function() if Flag(UnitExists("target")) then M:Remember(UnitGUID("target")) end end)
  if R.db.debug then
    local body = self.body or ""
    C_Timer.After(0.2, function()
      local t = UnitExists("target") and UnitName("target") or nil
      R:Print("finder used: " .. (body:gsub("\n", " | ")) .. " -> target: "
        .. (t == nil and "none" or (IsSecret(t) and "HIDDEN name" or tostring(t))))
    end)
  end
  local n = #self:Names()
  if n > 1 then
    self.next = self.next % n + 1
    self:Apply()
  end
end

function M:ShowNext()
  if not self.bar then return end
  local names = self:Names()
  if #names == 0 then
    self.bar.status:SetText(T.Hex("dim", "Type a name, then Enter."))
    return
  end
  if not self:MacroSlot() then
    self.bar.status:SetText(T.Hex("warn", "Click Find, then drop ROZZAfind on an action bar."))
    return
  end
  local i = self.next
  if i > #names then i = 1 end
  local mark = self.db.mark and ("|T" .. MarkIcon(MARKS[i]) .. ":12:12:0:0|t ") or ""
  self.bar.status:SetText(T.Hex("muted", "Next: ") .. mark .. names[i]
    .. (#names > 1 and T.Hex("dim", "   (" .. i .. " of " .. #names .. ")") or ""))
end

---------------------------------------------------------------------------
-- Alert: a match comes into view (only where the game shows its nameplate
-- to addons; friendly NPCs on Forever don't count)
---------------------------------------------------------------------------
function M:Matches(name)
  if not name or IsSecret(name) then return false end
  local lname = name:lower()
  for _, n in ipairs(self:Names()) do
    if lname:find(n:lower(), 1, true) then return true end
  end
  return false
end

-- Each match chimes once: not again when its nameplate comes and goes, and
-- not at all if you've already targeted it (you found it yourself).
local REMEMBER = 300 -- seconds
M.alerted = {}

function M:Remember(guid)
  if guid and not IsSecret(guid) then self.alerted[guid] = GetTime() end
end

function M:CheckPlates()
  if not self.db.alert or #self:Names() == 0 then return end
  local now = GetTime()
  for g, t in pairs(self.alerted) do if now - t > REMEMBER then self.alerted[g] = nil end end
  for i = 1, 40 do
    local u = "nameplate" .. i
    if Flag(UnitExists(u)) and not Flag(UnitIsDead(u)) and self:Matches(UnitName(u)) then
      local g = UnitGUID(u)
      if g and not IsSecret(g) and not self.alerted[g] then
        self.alerted[g] = now
        if not Flag(UnitIsUnit(u, "target")) then
          PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
          if self.bar and self.bar:IsShown() and UIFrameFlash then UIFrameFlash(self.bar, 0.2, 0.4, 1.2, true, 0, 0.2) end
        end
      end
    end
  end
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(page)
  local PAD, y = 22, -20
  W.Text(page, "Target finder", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "Type a name in the finder bar, put the ROZZAfind macro on an action bar (click Find to pick it up) and press it. Each press targets the nearest match and marks it. With several names, each press moves on to the next: skull, cross, square and on down.", 12, "muted")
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
  local r2 = card("Mark what it finds", "Solo, or when you lead or assist a group. Never toggles a marker off.")
  W.Toggle(r2, function() return M.db.mark end, function(v) M.db.mark = v; M:Apply() end):SetPoint("RIGHT", -12, 0)
  local r3 = card("Alert when one comes into view", "A chime and a flash of the bar. Enemies only: Forever hides friendly NPC nameplates from addons.")
  W.Toggle(r3, function() return M.db.alert end, function(v) M.db.alert = v end):SetPoint("RIGHT", -12, 0)
  local note = W.Text(page, "Give ROZZAfind's action bar slot a key in Key Bindings for one-key finding. Also: /rfind Name", 11, "muted")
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
    C_Timer.After(0.3, function() M.pending = false; M:CheckPlates() end)
  end
  R:On("NAME_PLATE_UNIT_ADDED", soon)
  R:On("NAME_PLATE_UNIT_REMOVED", soon)
  hooksecurefunc("UseAction", function(slot)
    local kind, id = GetActionInfo(slot)
    if kind == "macro" and id and (id == MacroIndex() or (GetMacroInfo and GetMacroInfo(id) == MACRO)) then
      M:Used()
    end
  end)
  R:On("ACTIONBAR_SLOT_CHANGED", function() M:ShowNext() end)
  R:On("PLAYER_REGEN_ENABLED", function()
    if M.dirty then M.dirty = false; M:Apply() end
  end)
  SLASH_ROZZAUIFIND1 = "/rfind"
  SlashCmdList.ROZZAUIFIND = function(msg)
    msg = msg and msg:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if msg ~= "" then
      M.db.names = msg
      M.next = 1
      if M.box then M.box:SetText(msg) end
      M:Apply()
    end
    M:SetShown(true)
  end
end
