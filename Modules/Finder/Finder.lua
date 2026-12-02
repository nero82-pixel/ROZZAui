-- Target finder: type a mob's name (or several, separated by commas).
--
-- On Forever, addon buttons can't target by name, but your own macros can. So
-- the finder keeps a character macro, ROZZAfind, up to date: put it on an
-- action bar (the Find button hands it to you) and press that. Each press marks
-- the match you're on with the next marker, then moves to the next match.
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
-- On Forever the secure buttons run their macro on the release of a click
-- (tested in game: listening only for the press ran nothing). Listening for
-- just the release means each click is exactly one action, and one record.
local function ClickPhase() return "AnyUp" end

-- A unit, as stable as possible: its GUID, or its unit token if that is hidden
local function Key(u)
  local g = UnitGUID(u)
  if g and not IsSecret(g) then return g end
  return u
end

local function MarkIcon(i) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i end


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
    if s:GetText() ~= M.db.names then M:ResetMarks() end
    M.db.names = s:GetText()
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
    local slot = M:MacroSlot()
    W.Tip(s, "Find", {
      "Press the ROZZAfind macro on your action bar: each press marks the match you're on, then targets the next one.",
      "It targets whatever you're hovering, or the nearest match by name. To mark several friendly NPCs, hover each one and press.",
      slot and T.Hex("gain", "It's on your bars (slot " .. slot .. ").") or T.Hex("warn", "Click here to pick it up, then drop it on an action bar."),
      T.Hex("muted", "Give that bar slot a key in Key Bindings for one-key finding."),
    })
  end)
  find:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.find = find

  -- found row
  f.status = W.Text(f, "", 11, "muted"); f.status:SetPoint("TOPLEFT", 10, -44)
  self.btns = {}
  for i = 1, MAXBTN do
    local b = CreateFrame("Button", "ROZZAuiFindMatch" .. i, f, "SecureActionButtonTemplate, BackdropTemplate")
    b:SetSize(30, 30)
    b:RegisterForClicks(ClickPhase())
    W.Skin(b, "raised", "lineSoft")
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 4, -4); b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b:SetAttribute("type", "target") -- plain unit targeting, like unit frames
    b:HookScript("PostClick", function(self)
      if not InCombatLockdown() then M:Scan() end
    end)
    b:SetPoint("TOPLEFT", 8 + (i - 1) * 34, -40)
    b:SetScript("OnEnter", function(s)
      if not s.unit then return end
      local hp = UnitHealth(s.unit); local mx = UnitHealthMax(s.unit)
      local pct = (not IsSecret(hp) and not IsSecret(mx) and mx and mx > 0) and (math.floor(hp / mx * 100) .. "% health") or ""
      W.Tip(s, s.name or "?", { pct, T.Hex("muted", "Click to target this one; ROZZAfind marks it.") })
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

-- The Find button runs a real character macro, "ROZZAfind", that the finder
-- keeps up to date (out of combat). If it can't be made (macro slots full),
-- the button runs the same text directly.
local MACRO = "ROZZAfind"
M.MACRO = MACRO
function M:SetFindMacro(text)
  self.findText = text
  if InCombatLockdown() then return end
  local ok, idx = pcall(GetMacroIndexByName, MACRO)
  idx = ok and idx or 0
  if text == "" then text = "/run print('ROZZAui finder: type a name first')" end
  if idx and idx > 0 then
    pcall(EditMacro, idx, MACRO, nil, text)
  elseif CreateMacro then
    local made, newIdx = pcall(CreateMacro, MACRO, "INV_MISC_SPYGLASS_03", text, true)
    idx = made and newIdx or 0
  end
  self.macroOK = idx and idx > 0
end

-- Which action bar slot holds ROZZAfind, if any.
function M:MacroSlot()
  local idx = GetMacroIndexByName and GetMacroIndexByName(MACRO) or 0
  if not idx or idx == 0 or not GetActionInfo then return nil end
  for slot = 1, 180 do
    local kind, id = GetActionInfo(slot)
    if kind == "macro" and (id == idx or (GetMacroInfo and id and GetMacroInfo(id) == MACRO)) then return slot end
  end
  return nil
end

function M:HandOver()
  if InCombatLockdown() then R:Print("finder: after combat.") return end
  self:Scan()
  local idx = GetMacroIndexByName and GetMacroIndexByName(MACRO) or 0
  if not idx or idx == 0 then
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

-- ROZZAfind was just pressed (from any action bar, by click or key).
function M:Used()
  local n = self.findNext or {}
  if R.db.debug then
    C_Timer.After(0.2, function()
      local t = UnitExists("target") and UnitName("target") or nil
      R:Print("finder used: " .. ((M.findText or ""):gsub("\n", " | ")) .. " -> target: "
        .. (t == nil and "none" or (IsSecret(t) and "HIDDEN name" or tostring(t))))
    end)
  end
  self:Clicked(n.key, n.mark)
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
  -- plain /target by name picks the nearest match (the game won't step through
  -- them), so a mob under your mouse wins: hover one and press to take it.
  local lines = {}
  for i = #self:Names(), 1, -1 do table.insert(lines, "/target " .. self:Names()[i]) end
  table.insert(lines, "/target [@mouseover,exists,nodead]")
  return lines
end

---------------------------------------------------------------------------
-- Marking and scanning nameplates
--
-- Forever hides which marker a unit has, and lets only one marker be placed
-- per click, so the finder keeps its own record of the markers it has given
-- out (by unit) and each click places at most one.
---------------------------------------------------------------------------
M.assigned = {} -- key -> marker index



function M:FreeMark()
  local used = {}
  for _, i in pairs(self.assigned) do used[i] = true end
  for _, i in ipairs(ORDER) do if not used[i] then return i end end
  return nil
end

function M:ResetMarks() self.assigned = {} end

-- A click just happened: record the marker it placed.
function M:Clicked(key, mark)
  if key and mark then self.assigned[key] = mark end
  if not InCombatLockdown() then self:Scan() end
end

-- Find every match with a nameplate and set up the buttons.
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
  -- markers on mobs that have gone (dead, out of range) are free again
  local here = {}
  for _, u in ipairs(found) do here[Key(u)] = true end
  if #found > 0 then
    for k in pairs(self.assigned) do if not here[k] then self.assigned[k] = nil end end
  end

  -- alert on new matches
  local guids = {}
  for _, u in ipairs(found) do
    local g = Key(u)
    guids[g] = true
    if self.db.alert and self.seen and not self.seen[g] then
      PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
      if self.bar and UIFrameFlash then UIFrameFlash(self.bar, 0.2, 0.4, 1.2, true, 0, 0.2) end
    end
  end
  self.seen = guids

  if InCombatLockdown() then
    self.dirty = true
    self.bar.status:SetText(#found .. " in view (list updates after combat)")
    return
  end

  local marking = self.db.mark and CanMark()
  -- planned markers for unmarked ones, in order
  local plan, used = {}, {}
  for _, i in pairs(self.assigned) do used[i] = true end
  for _, u in ipairs(found) do
    if marking and not self.assigned[Key(u)] then
      for _, i in ipairs(ORDER) do
        if not used[i] then plan[u] = i; used[i] = true; break end
      end
    end
  end

  for i, b in ipairs(self.btns) do
    local u = found[i]
    if u then
      local key = Key(u)
      local have = self.assigned[key]
      b.unit, b.name, b.planMark, b.key = u, NameOf(u), plan[u], key
      b:SetAttribute("unit", u)
      local m = have or plan[u]
      if m then
        b.icon:SetTexture(MarkIcon(m)); b.icon:SetTexCoord(0, 1, 0, 1)
        b.icon:SetAlpha(have and 1 or 0.45) -- faded: the marker it gets when clicked
      else
        SetPortraitTexture(b.icon, u); b.icon:SetTexCoord(0.15, 0.85, 0.15, 0.85); b.icon:SetAlpha(1)
      end
      b:Show()
    else
      b.unit, b.planMark, b.key = nil, nil, nil
      b:SetAttribute("unit", nil)
      b:Hide()
    end
  end

  -- Find: the next unmarked match in view gets targeted and marked. Once all
  -- in view are marked, it steps through them. With none in view, it targets
  -- by name (marking that one once).
  local text, nextKey, nextMark = "", nil, nil
  if #self:Names() > 0 then
    local first
    for _, u in ipairs(found) do if plan[u] then first = u break end end
    if first then
      text = "/target " .. first .. "\n/tm " .. plan[first]
      nextKey, nextMark = Key(first), plan[first]
    elseif #found > 0 then
      self.cycle = ((self.cycle or 0) % #found) + 1
      text = "/target " .. found[self.cycle]
    else
      -- by name: mark the match you're on (if it hasn't one from us yet),
      -- then /target moves to the next one with that name
      local lines = {}
      if marking and UnitExists("target") and not UnitIsDead("target") then
        local tk = Key("target")
        local tn = NameOf("target")
        local ours = tn == nil or self:Matches(tn) -- name hidden: assume it's what we found
        local free = ours and tk ~= "target" and not self.assigned[tk] and self:FreeMark()
        if free then table.insert(lines, "/tm " .. free); nextKey, nextMark = tk, free end
      end
      for _, l in ipairs(self:TargetLines()) do table.insert(lines, l) end
      text = table.concat(lines, "\n")
      while #text > 255 and #lines > 1 do table.remove(lines); text = table.concat(lines, "\n") end
    end
  end
  self:SetFindMacro(text)
  self.findNext = { key = nextKey, mark = nextMark }

  local names = self:Names()
  if #names == 0 then
    self.bar.status:SetText(T.Hex("dim", "Type a name, then Enter."))
  elseif not self:MacroSlot() then
    self.bar.status:SetText(T.Hex("warn", "Click Find, then drop ROZZAfind on an action bar."))
  elseif #found == 0 then
    self.bar.status:SetText(T.Hex("dim", "Press ROZZAfind on your bar to find and mark."))
  end
  self.bar.status:SetShown(#found == 0 or not self:MacroSlot())
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(page)
  local PAD, y = 22, -20
  W.Text(page, "Target finder", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "Type a name in the finder bar, put the ROZZAfind macro on an action bar (click Find to pick it up), and press it: each press marks the match you're on, then targets the next one: whatever you're hovering, or the nearest by name.", 12, "muted")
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
  local note = W.Text(page, "Matches in an area need enemy nameplates on (V). Forever doesn't show friendly NPC nameplates to addons, so for friendly NPCs use Find, which targets by name. Part of a name works: \"murloc\" finds every Murloc. Also: /rfind Name, and /rfind test to check what it can see.", 11, "muted")
  note:SetPoint("TOPLEFT", PAD, y - 6); note:SetPoint("RIGHT", page, "RIGHT", -PAD, 0); note:SetWordWrap(true)
end

-- /rfind test: what the finder can see, to work out what Forever allows.
function M:Diagnose()
  local P = function(...) R:Print(...) end
  local function show(v) if v == nil then return "nil" elseif IsSecret(v) then return "HIDDEN" else return tostring(v) end end
  P("finder test. Click phase:", ClickPhase(), "| key-down setting:", show(GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")))
  local n, shown = 0, 0
  for i = 1, 40 do
    local u = "nameplate" .. i
    if UnitExists(u) then
      n = n + 1
      if shown < 5 then
        shown = shown + 1
        P(" ", u, "name:", show(UnitName(u)), "guid:", IsSecret(UnitGUID(u)) and "HIDDEN" or "ok",
          "friend:", show(UnitIsFriend("player", u)), "mark:", show(GetRaidTargetIndex(u)))
      end
    end
  end
  P(" nameplates found:", n, n == 0 and "(friendly NPC nameplates aren't visible to addons on Forever; try near enemies)" or "")
  P(" current target:", UnitExists("target") and show(UnitName("target")) or "none")
  P(" ROZZAfind:", ((self.findText or ""):gsub("\n", " | ")), self:MacroSlot() and ("[on bar slot " .. self:MacroSlot() .. "]") or "[not on a bar]")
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
  -- notice ROZZAfind being pressed, from any bar (Bartender too), click or key
  hooksecurefunc("UseAction", function(slot)
    local kind, id = GetActionInfo(slot)
    if kind == "macro" and id then
      local idx = GetMacroIndexByName(MACRO)
      if id == idx or (GetMacroInfo and GetMacroInfo(id) == MACRO) then M:Used() end
    end
  end)
  R:On("PLAYER_TARGET_CHANGED", soon)
  R:On("ACTIONBAR_SLOT_CHANGED", soon)
  R:On("CVAR_UPDATE", function()
    if InCombatLockdown() or not M.find then return end
    for _, b in ipairs(M.btns) do b:RegisterForClicks(ClickPhase()) end
  end)
  R:On("PLAYER_REGEN_ENABLED", function()
    if M.dirty then M.dirty = false; M:Apply() end
  end)
  SLASH_ROZZAUIFIND1 = "/rfind"
  SlashCmdList.ROZZAUIFIND = function(msg)
    msg = msg and msg:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if msg == "test" then M:Diagnose() return end
    if msg ~= "" then
      if msg ~= M.db.names then M:ResetMarks() end
      M.db.names = msg
      if M.box then M.box:SetText(msg) end
    end
    M:SetShown(true)
  end
end
