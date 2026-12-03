-- Target finder: type a name (or several, separated by commas) and press Find
-- (or its key). Each press targets the nearest match and gives it a marker:
-- the first name gets a skull, the second a cross, and so on. With several
-- names, each press moves on to the next name.
--
-- How (worked out the hard way on Forever):
--   * the Find button is a secure macro button that acts on the release of a
--     click, whatever the "cast on key down" setting is; set up otherwise,
--     Forever quietly skips the macro
--   * "/tm !N" sets marker N without toggling it off if it's already there
--   * "/cleartarget [dead]" drops a match that's already dead
--   * a small secure snippet swaps in the next name's macro on every press,
--     so stepping through names works in combat too
-- Mark Your Target (GPL-3.0) showed that this combination works on Forever;
-- this is ROZZAui's own code.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret

local M = R:NewModule("finder", {
  name = "Target finder",
  icon = "search",
  order = 45,
  desc = "Type a name: one button (or key) targets the nearest one and marks it. Several names step through skull, cross, square...",
  defaults = { names = "", mark = true, alert = true, shown = false, pos = {} },
})

local MARKS = { 8, 7, 6, 5, 4, 3, 2, 1 } -- skull, cross, square, moon, triangle, diamond, circle, star
local MAXNAMES = #MARKS
local function MarkIcon(i) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i end

_G["BINDING_NAME_CLICK ROZZAuiFindButton:LeftButton"] = "Find target"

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
    M:Apply()
  end
  box:SetScript("OnEnterPressed", commit)
  box:SetScript("OnEditFocusLost", function(s) if s:GetText() ~= (M.db.names or "") then commit(s) end end)
  box:SetScript("OnEscapePressed", function(s) s:SetText(M.db.names or ""); s:ClearFocus() end)
  self.box = box

  -- Find: secure macro button, acting on the release of the click
  local find = CreateFrame("Button", "ROZZAuiFindButton", f, "SecureActionButtonTemplate, BackdropTemplate")
  find:SetSize(76, 26)
  find:SetPoint("LEFT", box, "RIGHT", 6, 0)
  -- both halves of the click, like the Find setup that targeted in testing;
  -- the game runs the macro on whichever half your key-down setting picks
  find:RegisterForClicks("AnyDown", "AnyUp")
  find:SetAttribute("type", "macro")
  W.Skin(find, "raised", "gold")
  local ft = W.Text(find, "Find", 12, "gold", "bold", "CENTER"); ft:SetPoint("CENTER")
  -- each press: use the next name's macro (works in combat: it's a secure snippet)
  -- On the press, load the next name's macro (a secure snippet, so it works in
  -- combat); the release uses the same one, so each click moves on once.
  SecureHandlerWrapScript(find, "OnClick", find, [[
    local count = self:GetAttribute("count") or 0
    if count == 0 or not down then return end
    local i = self:GetAttribute("next") or 1
    if i > count then i = 1 end
    self:SetAttribute("macrotext", self:GetAttribute("macro" .. i))
    self:SetAttribute("next", i % count + 1)
  ]])
  find:HookScript("PostClick", function(self, button, down)
    if R.db.debug then
      R:Print("finder " .. (down and "press" or "release") .. ": " .. ((self:GetAttribute("macrotext") or "(nothing)"):gsub("\n", " | ")))
      if not down then
        C_Timer.After(0.2, function()
          local t = UnitExists("target") and UnitName("target") or nil
          R:Print("  target now:", t == nil and "none" or (IsSecret(t) and "HIDDEN name" or tostring(t)))
        end)
      end
    end
    C_Timer.After(0.1, function() M:ShowNext() end)
  end)
  find:SetScript("OnEnter", function(s)
    local names = M:Names()
    local lines = { "Targets the nearest match and marks it." }
    for i, n in ipairs(names) do
      table.insert(lines, "|T" .. MarkIcon(MARKS[i]) .. ":14:14:0:0|t " .. n)
    end
    if #names > 1 then table.insert(lines, T.Hex("muted", "Each press moves on to the next name.")) end
    table.insert(lines, T.Hex("muted", "Key: Key Bindings > AddOns > ROZZAui > Find target."))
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

-- Load the names into the Find button (out of combat).
function M:Apply()
  if not self.find then return end
  if InCombatLockdown() then self.dirty = true return end
  local names = self:Names()
  local old = self.find:GetAttribute("count") or 0
  for i = 1, math.max(old, #names) do
    self.find:SetAttribute("macro" .. i, names[i] and self:MacroFor(names[i], MARKS[i]) or nil)
  end
  self.find:SetAttribute("count", #names)
  self.find:SetAttribute("next", 1)
  self.find:SetAttribute("macrotext", names[1] and self:MacroFor(names[1], MARKS[1]) or nil)
  self:ShowNext()
end

function M:ShowNext()
  if not self.bar then return end
  local names = self:Names()
  if #names == 0 then
    self.bar.status:SetText(T.Hex("dim", "Type a name, then Enter."))
    return
  end
  local i = self.find:GetAttribute("next") or 1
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

function M:CheckPlates()
  if not self.db.alert or #self:Names() == 0 then self.seen = nil return end
  local now = {}
  for i = 1, 40 do
    local u = "nameplate" .. i
    if UnitExists(u) and not UnitIsDead(u) and self:Matches(UnitName(u)) then
      local g = UnitGUID(u)
      if g and not IsSecret(g) then
        now[g] = true
        if self.seen and not self.seen[g] then
          PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
          if self.bar and self.bar:IsShown() and UIFrameFlash then UIFrameFlash(self.bar, 0.2, 0.4, 1.2, true, 0, 0.2) end
        end
      end
    end
  end
  self.seen = now
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(page)
  local PAD, y = 22, -20
  W.Text(page, "Target finder", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "Type a name in the finder bar and press Find (or its key). Each press targets the nearest match and marks it. With several names, each press moves on to the next: skull, cross, square and on down.", 12, "muted")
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
  local note = W.Text(page, "Key binding: Key Bindings > AddOns > ROZZAui > Find target. Also: /rfind Name", 11, "muted")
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
  R:On("PLAYER_REGEN_ENABLED", function()
    if M.dirty then M.dirty = false; M:Apply() end
  end)
  SLASH_ROZZAUIFIND1 = "/rfind"
  SlashCmdList.ROZZAUIFIND = function(msg)
    msg = msg and msg:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if msg ~= "" then
      M.db.names = msg
      if M.box then M.box:SetText(msg) end
      M:Apply()
    end
    M:SetShown(true)
  end
end
