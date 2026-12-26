-- Buffs: the cleanse grid. A small frame for everyone in your party or raid; a
-- click on one casts the spell that removes a debuff, on them, in combat too.
-- Classes with two such spells have one on the left button, one on the right.
--
-- In combat the game doesn't tell addons who has which debuff. So the frames
-- always cast when clicked, and the debuffs on them are drawn by the game itself
-- (its AuraContainer, told beforehand to show only kinds you can remove): we
-- never learn whether one is up. For the same reason nothing here can pick the
-- spell for you. Everything secure (who, what, where) is set up out of combat;
-- people who join mid-fight are fitted in when it ends.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.buffs

-- Per class, per mouse button: spell IDs (the first one you know is used, best
-- first; cast by name, so at your highest rank) and the debuffs it removes.
M.CLEANSE = {
  DRUID   = { { { 2782, "Curse" } }, { { 2893, "Poison" }, { 8946, "Poison" } } },
  MAGE    = { { { 475, "Curse" } } },
  PALADIN = { { { 4987, "Magic", "Poison", "Disease" }, { 1152, "Poison", "Disease" } } },
  PRIEST  = { { { 527, "Magic" } }, { { 552, "Disease" }, { 528, "Disease" } } },
  SHAMAN  = { { { 526, "Poison" } }, { { 2870, "Disease" } } },
}
-- Not drawn: removing it hurts the group (Mutating Injection goes off)
local LEAVE = { [28169] = true }

local CW, CH, GAP, ICON = 96, 26, 3, 18
local PARTY = { "player", "party1", "party2", "party3", "party4" }
local COLORS = { Magic = { 0.2, 0.6, 1 }, Curse = { 0.65, 0.2, 1 }, Poison = { 0.1, 0.75, 0.1 }, Disease = { 1, 0.5, 0 } }

local function Class() return select(2, UnitClass("player")) end

-- What each button does for you now: { [1] = { spell, icon, kinds = {...} }, [2] = ... }
function M:CleansePlan()
  local plan = {}
  for button, choices in ipairs(M.CLEANSE[Class()] or {}) do
    for _, c in ipairs(choices) do
      local name = M.SpellInfo(c[1])
      local known, icon
      if name then known, icon = M.Known(name) end
      if known then
        local kinds = {}
        for i = 2, #c do kinds[i - 1] = c[i] end
        plan[button] = { spell = name, icon = icon, kinds = kinds }
        break
      end
    end
  end
  return plan
end

local function On() return M:Mine().cleanse == true end

---------------------------------------------------------------------------
-- Where everyone goes: five to a column, a raid group each. Every raid number
-- gets a place of its own, also those not in use, so someone joining mid-fight
-- can't land on top of another. Returns { [raid number] = place }, columns in use
---------------------------------------------------------------------------
function M.RaidPlaces()
  local sub, used = {}, {}
  for i = 1, 40 do
    local _, _, g = GetRaidRosterInfo(i)
    if UnitExists("raid" .. i) and type(g) == "number" and not IsSecret(g) and g >= 1 and g <= 8 then
      sub[i] = g; used[g] = true
    end
  end
  local col, n = {}, 0
  for g = 1, 8 do if used[g] then col[g] = n; n = n + 1 end end
  local at, taken, rows = {}, {}, {}
  for i = 1, 40 do
    local g = sub[i]
    local r = g and (rows[g] or 0) + 1
    if r and r <= 5 then rows[g] = r; at[i] = col[g] * 5 + r; taken[at[i]] = true end
  end
  local free = 1
  for i = 1, 40 do
    if not at[i] then
      while taken[free] do free = free + 1 end
      at[i] = free; taken[free] = true
    end
  end
  return at, math.max(1, n)
end

---------------------------------------------------------------------------
-- The debuffs, drawn by the game
---------------------------------------------------------------------------
local function Letter(plan, button) return plan[2] and plan[1] and (button == 1 and "L" or "R") or "" end

-- ab: the game's button for one debuff. Only its looks are ours.
local function Dress(cell, ab, button)
  local look = cell.looks[button]
  if not look then
    look = {}
    cell.looks[button] = look
    ab:EnableMouse(false) -- clicks belong to the frame under it
    if ab.SetCancelAuraButtons then ab:SetCancelAuraButtons(nil) end
    ab:ClearAllPoints()
    ab:SetSize(ICON, ICON)
    ab:SetPoint("RIGHT", cell, "RIGHT", -4 - (button - 1) * (ICON + 2), 0)
    ab:SetFrameLevel(cell:GetFrameLevel() + 10)
    local icon = ab:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ab:SetIcon(icon)
    -- a line round the whole frame, in the colour of the debuff's kind
    local colors = {}
    for kind, c in pairs(COLORS) do colors[kind] = CreateColor(c[1], c[2], c[3], 1) end
    local style = Enum.CustomAuraButtonDispelTypeTextureStyle
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
      local t = ab:CreateTexture(nil, "OVERLAY")
      t:SetPoint(e[1], cell, e[1]); t:SetPoint(e[2], cell, e[2])
      if e[1]:sub(1, 3) == e[2]:sub(1, 3) then t:SetHeight(2) else t:SetWidth(2) end
      t:SetColorTexture(1, 1, 1, 1)
      ab:AddDispelTypeTexture(t, { showWhenHarmful = true, style = style and style.PreserveAsset, customDispelColorMap = colors })
    end
    look.letter = W.Text(ab, "", 11, "text", "bold", "CENTER")
    look.letter:SetPoint("BOTTOMRIGHT", 1, -2)
    look.letter:SetShadowColor(0, 0, 0, 1); look.letter:SetShadowOffset(1, -1)
  end
  look.letter:SetText(Letter(M.cleansePlan, button))
end

local function Key(button) return "ROZZA_CLEANSE_" .. button end

local function Watch(cell, plan)
  local c = cell.auras
  if not c then
    c = CreateFrame("AuraContainer", nil, cell, "CustomAuraContainerTemplate")
    c:SetAllPoints(cell)
    c:EnableMouse(false)
    cell.auras, cell.slots, cell.looks = c, {}, {}
  end
  for button = 1, 2 do
    local p = plan[button]
    if p then
      local kinds = {}
      for _, k in ipairs(p.kinds) do kinds[k] = true end
      local filters = { includeDispelTypes = kinds, excludeSpellIDs = LEAVE }
      if not cell.slots[button] then
        cell.slots[button] = true
        c:AddAuraSlot(Key(button), "HARMFUL", { sortMethod = 0, sortDirection = 0, candidateFilters = filters,
          initializeFrame = function(ab)
            if InCombatLockdown() then M.cleanseLate = true; return end
            Dress(cell, ab, button)
          end })
      else
        c:SetAuraSlotCandidateFilters(Key(button), filters)
        local ab = c:GetAuraSlotFrame(Key(button))
        if ab then Dress(cell, ab, button) end
      end
    end
    if cell.slots[button] then c:SetAuraSlotEnabled(Key(button), p ~= nil) end
  end
  c:SetUnit(cell.unit)
  c:SetEnabled(true)
  c:Show()
end

---------------------------------------------------------------------------
-- The frames
---------------------------------------------------------------------------
R:Movable("cleanse", { quiet = true, label = "Cleanse grid", module = "buffs", at = { "CENTER", -340, -40 },
  db = function() return M.db, "cleansePos" end, on = On, build = function() M:CleanseSync() end })

M.cells = {} -- [unit] = cell

local function Cell(root, unit)
  local b = M.cells[unit]
  if b then return b end
  b = CreateFrame("Button", nil, root, "SecureActionButtonTemplate")
  b.unit = unit
  b:SetSize(CW, CH)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetAttribute("useOnKeyDown", false)
  b:SetAttribute("unit", unit)
  for _, k in ipairs({ "checkselfcast", "checkfocuscast", "checkmouseovercast" }) do b:SetAttribute(k, false) end
  b:HookScript("PostClick", function(_, button) M.cleanseClick = tostring(button) .. " on " .. unit end)
  -- the looks sit on a child that takes no clicks
  local v = CreateFrame("Frame", nil, b, "BackdropTemplate")
  v:SetAllPoints(b); v:EnableMouse(false)
  W.Skin(v, "field", "line", 0.8)
  v.name = W.Text(v, "", 12, "text", "bold")
  v.name:SetPoint("LEFT", 7, 0); v.name:SetPoint("RIGHT", -6, 0)
  v.name:SetWordWrap(false)
  b.v = v
  local h = b:CreateTexture(nil, "HIGHLIGHT")
  h:SetAllPoints(); h:SetColorTexture(1, 1, 1, 0.12)
  M.cells[unit] = b
  return b
end

local function Raid() return IsInRaid and IsInRaid() and true or false end

-- Names and class colours. Not secure: fine in a fight, and a hidden name can be shown
function M:CleanseNames()
  if self.cleanseTest then return end
  for unit, cell in pairs(self.cells) do
    if UnitExists(unit) then
      cell.v.name:SetText(UnitName(unit))
      local _, class = UnitClass(unit)
      local c = not IsSecret(class) and class and RAID_CLASS_COLORS[class]
      if c and c.r then cell.v.name:SetTextColor(c.r, c.g, c.b) else T.SetColor(cell.v.name, "text") end
    end
  end
end

-- Out of reach: dimmed. No clear answer from the game: left as it is
function M:CleanseRange()
  local root, plan = self.cleanseRoot, self.cleansePlan
  if not (root and root:IsVisible() and plan) or self.cleanseTest then return end
  local p = plan[1] or plan[2]
  local check = p and C_Spell and C_Spell.IsSpellInRange
  if not check then return end
  for unit, cell in pairs(self.cells) do
    if cell:IsShown() then
      local ok, r = pcall(check, p.spell, unit)
      local far = ok and not IsSecret(r) and r == false
      cell.v:SetAlpha(far and 0.4 or 1)
    end
  end
end

-- When the game shows each piece (it does this itself, so it works in a fight)
local function Drive(root)
  RegisterStateDriver(root, "visibility", M:Mine().cleanseAlways and "[group] show; hide" or "[group,combat] show; hide")
  for unit, cell in pairs(M.cells) do
    RegisterStateDriver(cell, "visibility", unit == "player" and "[group:raid] hide; show"
      or unit:find("^party") and "[group:raid] hide; [@" .. unit .. ",exists] show; hide"
      or "[@" .. unit .. ",exists] show; hide")
  end
end

-- Set everything up for the spells you know and the group you're in
function M:CleanseSync()
  if InCombatLockdown() or self.cleanseTest then return end
  local plan = self:CleansePlan()
  local root = self.cleanseRoot
  if not (On() and next(plan)) then
    self.cleansePlan = plan
    if root then
      UnregisterStateDriver(root, "visibility"); root:Hide()
      for _, cell in pairs(self.cells) do if cell.auras then cell.auras:SetEnabled(false) end end
      self.cleanseSig = nil
    end
    return
  end
  if not root then
    root = CreateFrame("Frame", "ROZZAuiCleanse", UIParent, "SecureFrameTemplate")
    root:SetSize(CW, 5 * (CH + GAP) - GAP)
    root:SetFrameStrata("MEDIUM")
    root:Hide()
    self.cleanseRoot = root
    R.Move.Attach("cleanse", root)
  end
  local raid = Raid()
  local at, cols = nil, 1
  if raid then at, cols = M.RaidPlaces() end
  -- nothing changed since last time: leave it alone
  local sig = { raid and table.concat(at, ",") or "party", self.db.cleanseSize or 100, tostring(self:Mine().cleanseAlways) }
  for button = 1, 2 do sig[#sig + 1] = plan[button] and plan[button].spell or "-" end
  sig = table.concat(sig, "|")
  if sig == self.cleanseSig and not self.cleanseLate then return self:CleanseNames() end
  self.cleanseLate = nil
  self.cleansePlan = plan

  for i, unit in ipairs(PARTY) do Cell(root, unit).place = i end
  if raid then for i = 1, 40 do Cell(root, "raid" .. i).place = at[i] end end
  for unit, cell in pairs(self.cells) do
    cell:ClearAllPoints()
    cell:SetPoint("TOPLEFT", root, "TOPLEFT", math.floor((cell.place - 1) / 5) * (CW + GAP), -((cell.place - 1) % 5) * (CH + GAP))
    for button = 1, 2 do
      cell:SetAttribute("*type" .. button, plan[button] and "spell" or nil)
      cell:SetAttribute("*spell" .. button, plan[button] and plan[button].spell or nil)
    end
    -- without the game's drawing the frames still cleanse, so carry on
    if not self.cleanseBlind then
      local ok, err = R:Try("cleanse grid", Watch, cell, plan)
      if not ok then
        self.cleanseBlind = IsSecret(err) and "hidden error" or tostring(err)
        if cell.auras then pcall(cell.auras.Hide, cell.auras) end
      end
    end
  end
  root:SetSize(cols * (CW + GAP) - GAP, 5 * (CH + GAP) - GAP)
  root:SetScale((self.db.cleanseSize or 100) / 100)
  R.Move.Place("cleanse")
  Drive(root)
  self.cleanseSig = sig
  self:CleanseNames()
end

---------------------------------------------------------------------------
-- Test: a made-up party for 15 seconds, or until a fight starts
---------------------------------------------------------------------------
function M:EndCleanseTest()
  if not self.cleanseTest then return end
  self.cleanseTest = nil
  for _, cell in pairs(self.cells) do if cell.fake then cell.fake:Hide() end end
  self.cleanseSig = nil
  self:CleanseSync()
end

function M:TestCleanse()
  if InCombatLockdown() then R:Print("you can test the cleanse grid after combat.") return end
  if self.cleanseTest then return self:EndCleanseTest() end
  if not next(self:CleansePlan()) then R:Print("this character has no spell that removes debuffs yet.") return end
  if not On() then R:Print("turn the cleanse grid on first.") return end
  self:CleanseSync()
  local root, plan = self.cleanseRoot, self.cleansePlan
  self.cleanseTest = {}
  local id = self.cleanseTest
  UnregisterStateDriver(root, "visibility"); root:Show()
  local names = { "You", "Tank", "Healer", "Rogue", "Hunter" }
  for unit, cell in pairs(self.cells) do
    UnregisterStateDriver(cell, "visibility")
    local party = unit == "player" or unit:find("^party")
    cell:SetShown(party and true or false)
    if party then
      cell.v:SetAlpha(1)
      cell.v.name:SetText(names[cell.place]); T.SetColor(cell.v.name, "text")
      -- a debuff on the second (left button) and the fourth (right button)
      local button = cell.place == 2 and 1 or cell.place == 4 and 2
      local p = button and (plan[button] or (button == 1 and plan[2]))
      if p then
        local f = cell.fake
        if not f then
          f = CreateFrame("Frame", nil, cell.v, "BackdropTemplate")
          f:SetAllPoints(cell.v); f:EnableMouse(false)
          f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(ICON, ICON)
          f.icon:SetPoint("RIGHT", -4, 0); f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
          f.letter = W.Text(f, "", 11, "text", "bold", "CENTER")
          f.letter:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 1, -2)
          cell.fake = f
        end
        local c = COLORS[p.kinds[1]]
        f:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
        f:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        f.icon:SetTexture(p.icon); f.letter:SetText(Letter(plan, button))
        f:Show()
      end
    end
  end
  R:Print("cleanse grid test, for 15 seconds. To move it: /rozza move.")
  R:After(15, function() if M.cleanseTest == id then M:EndCleanseTest() end end)
end

---------------------------------------------------------------------------
-- /rozza cleansecheck
---------------------------------------------------------------------------
function M:WhyCleanse()
  local out = {}
  local function say(s) out[#out + 1] = s end
  local plan = self:CleansePlan()
  say("cleanse grid: " .. (On() and "on" or "OFF (Buffs page > Cleanse grid)") .. ", " .. (self:Mine().cleanseAlways and "whenever you're in a group" or "in combat only"))
  for button = 1, 2 do
    if plan[button] then say("  " .. (button == 1 and "left" or "right") .. " click: " .. plan[button].spell .. " (" .. table.concat(plan[button].kinds, ", ") .. ")") end
  end
  if not next(plan) then say("  no spell that removes debuffs on this character") end
  local n = 0
  for _ in pairs(self.cells) do n = n + 1 end
  local root = self.cleanseRoot
  say("frames ready: " .. n .. ", showing: " .. tostring(root and root:IsShown() or false) .. ", group: " .. (Raid() and "raid" or IsInGroup() and "party" or "none"))
  say("debuffs drawn by the game: " .. (self.cleanseBlind and ("NO, " .. self.cleanseBlind) or n == 0 and "not set up yet" or self.cleanseLate and "partly, the rest after combat" or "yes"))
  if self.cleanseClick then say("last click: " .. self.cleanseClick) end
  for _, s in ipairs(out) do R:Print(s) end
  return out
end

---------------------------------------------------------------------------
function M:EnableCleanse()
  local function sync() M:CleanseSync() end
  for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED" }) do R:On(e, sync) end
  R:On("GROUP_ROSTER_UPDATE", function() M:CleanseSync(); M:CleanseNames() end)
  R:On("UNIT_NAME_UPDATE", function() M:CleanseNames() end)
  R:On("PLAYER_REGEN_DISABLED", function() M:EndCleanseTest() end) -- comes just before frames lock
  R:Every(0.5, function() M:CleanseRange() end)
  sync()
end

function M:BuildCleanseOptions(L)
  if not M.CLEANSE[Class()] then return end
  local plan, does = self:CleansePlan(), {}
  for button = 1, 2 do
    if plan[button] then does[#does + 1] = (button == 1 and "Left" or "Right") .. " click: " .. plan[button].spell end
  end
  L.caps("Cleanse grid (this character)")
  L.switch("Cleanse from a grid", "A small frame for everyone in your party or raid. Click one in combat to remove their debuff. "
    .. (#does > 0 and table.concat(does, ". ") .. "." or "You haven't learned a spell for it yet."),
    function() return M:Mine().cleanse == true end, function(v) M:Mine().cleanse = v; if not v then M:EndCleanseTest() end M:CleanseSync() end)
  L.switch("Show it out of combat too", "Whenever you're in a group. Otherwise only during a fight.",
    function() return M:Mine().cleanseAlways == true end, function(v) M:Mine().cleanseAlways = v; M:CleanseSync() end)
  L.stepper(L.card("Grid size", "How big the frames are."), { 80, 90, 100, 110, 120, 135, 150 },
    function() return M.db.cleanseSize or 100 end, function(v) M.db.cleanseSize = v; M:CleanseSync() end, function(v) return v .. "%" end)
  W.Button(L.card("Try it", "Shows a made-up party for 15 seconds. Move it with /rozza move."), "Test", "primary", function() M:TestCleanse() end):SetPoint("RIGHT", -12, 0)
end
