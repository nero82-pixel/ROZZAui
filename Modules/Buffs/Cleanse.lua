-- Buffs: the cure warning. A warning sign pulses on the game's own unit frames
-- (you, your party, raid frames) while someone has a debuff you can remove, in
-- the colour of its kind. It takes no clicks and casts nothing: you cure with
-- whatever you normally use.
--
-- In combat the game doesn't tell addons who has which debuff. So the sign is
-- shown by the game itself: its AuraContainer is told beforehand to show only
-- kinds you can remove, and we never learn whether one is up. That is all set up
-- out of combat; the pulse runs all the time on a (mostly empty) frame of ours.
-- What the game refuses (its Blizzard_AuraContainer): scripts on its container,
-- and touching its aura buttons later, while auras are secret. So the container
-- sits in our own frame, which pulses, and the buttons are pinned once to spots
-- of ours, which we move instead.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.buffs

-- Per class, each cure: spell IDs, best first (the first one you know counts),
-- and the debuffs it removes. Two cures: two signs, so both can show at once.
M.CLEANSE = {
  DRUID   = { { { 2782, "Curse" } }, { { 2893, "Poison" }, { 8946, "Poison" } } },
  MAGE    = { { { 475, "Curse" } } },
  PALADIN = { { { 4987, "Magic", "Poison", "Disease" }, { 1152, "Poison", "Disease" } } },
  PRIEST  = { { { 527, "Magic" } }, { { 552, "Disease" }, { 528, "Disease" } } },
  SHAMAN  = { { { 526, "Poison" } }, { { 2870, "Disease" } } },
}
-- Better not removed (Mutating Injection goes off). The game ignores this for
-- debuffs on friendly players unless the spell is one it never hides, so the
-- sign most likely shows for it anyway
local LEAVE = { [28169] = true }
local COLORS = { Magic = { 0.2, 0.6, 1 }, Curse = { 0.75, 0.3, 1 }, Poison = { 0.2, 0.9, 0.2 }, Disease = { 1, 0.5, 0 } }

local function Class() return select(2, UnitClass("player")) end
local function On() return M:Mine().cureWarn ~= false end

-- The cures you know: { [1] = { spell, kinds = {...} }, [2] = ... }
function M:Cures()
  local cures = {}
  for i, choices in ipairs(M.CLEANSE[Class()] or {}) do
    for _, c in ipairs(choices) do
      local name = M.SpellInfo(c[1])
      if name and M.Known(name) then
        local kinds = {}
        for k = 2, #c do kinds[k - 1] = c[k] end
        cures[i] = { spell = name, kinds = kinds }
        break
      end
    end
  end
  return cures
end

---------------------------------------------------------------------------
-- The game's frames that are there now: { { frame, unit, portrait }, ... }
---------------------------------------------------------------------------
local function Usable(f)
  if type(f) ~= "table" or not f.GetObjectType then return false end
  return not (f.IsForbidden and f:IsForbidden())
end
local function Member(unit)
  if type(unit) ~= "string" or IsSecret(unit) then return nil end
  return (unit == "player" or unit:find("^party%d$") or unit:find("^raid%d+$")) and unit or nil
end

function M.Hosts()
  local out = {}
  local function add(f, unit, portrait)
    if Usable(f) then out[#out + 1] = { frame = f, unit = Member(unit), portrait = portrait } end
  end
  local p = PlayerFrame
  if Usable(p) then add(p, "player", p.portrait or (p.PlayerFrameContainer and p.PlayerFrameContainer.PlayerPortrait)) end
  for i = 1, 4 do
    local f = PartyFrame and PartyFrame["MemberFrame" .. i]
    if Usable(f) then add(f, f.unitToken or "party" .. i, f.Portrait or f.portrait) end
  end
  -- raid-style frames, for a party or a raid
  local function compact(name) local f = _G[name]; if Usable(f) then add(f, f.unit) end end
  for i = 1, 5 do compact("CompactPartyFrameMember" .. i) end
  for g = 1, 8 do for i = 1, 5 do compact("CompactRaidGroup" .. g .. "Member" .. i) end end
  for i = 1, 40 do compact("CompactRaidFrame" .. i) end
  return out
end

---------------------------------------------------------------------------
-- The signs. M.signs[game frame] = our frame on it; .box = the game's container in that
---------------------------------------------------------------------------
M.signs = {}
local SIZE, SMALL = 28, 16 -- on a portrait; in the corner of a raid-style frame

local function Sign(parent)
  local t = parent:CreateTexture(nil, "OVERLAY")
  t:SetTexture(T.media .. "Procs\\warning")
  t:SetAllPoints()
  return t
end

-- Where sign i goes: one cure sits in the middle, two side by side
local function Spot(c, f, i)
  f:ClearAllPoints()
  if c.portrait then
    f:SetSize(SIZE, SIZE)
    f:SetPoint("CENTER", c.portrait, "CENTER", M.cures[1] and M.cures[2] and (i == 1 and -9 or 9) or 0, 0)
  else
    f:SetSize(SMALL, SMALL)
    f:SetPoint("TOPRIGHT", c, "TOPRIGHT", (i == 1 or not M.cures[1]) and -2 or -SMALL - 3, -2)
  end
end

-- ab: the game's button for one debuff, just made. Only its looks are ours, and
-- this is the one moment we touch it.
local function Dress(ab, spot)
  ab:EnableMouse(false) -- clicks belong to the unit frame
  if ab.SetCancelAuraButtons then ab:SetCancelAuraButtons(nil) end
  ab:SetAllPoints(spot)
  local colors = {}
  for kind, k in pairs(COLORS) do colors[kind] = CreateColor(k[1], k[2], k[3], 1) end
  local style = Enum.CustomAuraButtonDispelTypeTextureStyle
  ab:AddDispelTypeTexture(Sign(ab), { showWhenHarmful = true, style = style and style.PreserveAsset, customDispelColorMap = colors })
end

local function Key(i) return "ROZZA_CURE_" .. i end

local function Container(host)
  local f = host.frame
  local s = CreateFrame("Frame", nil, f)
  s:Hide()
  s.slots, s.spots, s.portrait = {}, {}, host.portrait
  s:SetAllPoints(f)
  s:SetFrameLevel(f:GetFrameLevel() + 20)
  s:EnableMouse(false)
  local pulse = s:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local a = pulse:CreateAnimation("Alpha")
  a:SetDuration(0.45); a:SetFromAlpha(1); a:SetToAlpha(0.3)
  s.pulse = pulse
  s:SetScript("OnShow", function() pulse:Play() end) -- it stops while the unit frame is hidden
  s.box = CreateFrame("AuraContainer", nil, s, "CustomAuraContainerTemplate")
  s.box:SetAllPoints(s)
  s.box:EnableMouse(false)
  return s
end

local function Watch(s, unit)
  local box = s.box
  for i = 1, 2 do
    local cure = M.cures[i]
    if cure then
      if not s.spots[i] then s.spots[i] = CreateFrame("Frame", nil, s); s.spots[i]:EnableMouse(false) end
      Spot(s, s.spots[i], i)
      local kinds = {}
      for _, k in ipairs(cure.kinds) do kinds[k] = true end
      local filters = { includeDispelTypes = kinds, excludeSpellIDs = LEAVE }
      if not s.slots[i] then
        -- the game swallows errors in here, so carry them out ourselves
        local ok, err = false, "the game made no debuff button"
        box:AddAuraSlot(Key(i), "HARMFUL", { sortMethod = 0, sortDirection = 0, candidateFilters = filters,
          initializeFrame = function(ab) ok, err = pcall(Dress, ab, s.spots[i]) end })
        if not ok then error(err, 0) end
        s.slots[i] = true
      else
        box:SetAuraSlotCandidateFilters(Key(i), filters)
      end
    end
    if s.slots[i] then box:SetAuraSlotEnabled(Key(i), cure ~= nil) end
  end
  s.unit = unit
  box:SetUnit(unit)
  box:SetEnabled(true)
  s:Show()
  s.pulse:Play()
end
-- Put a sign on every unit frame there is, for the cures you know now
function M:CureSync()
  if InCombatLockdown() or self.cureBroken then return end
  self.cures = self:Cures()
  local seen = {}
  if On() and next(self.cures) then
    for _, host in ipairs(M.Hosts()) do
      if host.unit then
        local ok, err = R:Try("cure warning", function()
          local c = self.signs[host.frame]
          if not c then c = Container(host); self.signs[host.frame] = c end
          Watch(c, host.unit)
        end)
        if not ok then
          -- the game won't do it: say so once, and leave its frames alone
          self.cureBroken = IsSecret(err) and "hidden error" or tostring(err)
          seen = {}
          break
        end
        seen[host.frame] = true
      end
    end
  end
  for f, c in pairs(self.signs) do
    if not seen[f] then c:Hide(); pcall(c.box.SetEnabled, c.box, false) end
  end
end

-- A raid-style frame was given someone else, maybe mid-fight: the sign follows
function M:CureMoved(f)
  local c = self.signs[f]
  if not c or not c:IsShown() then return end
  local unit = Member(f.unit)
  if unit == c.unit then return end
  c.unit = unit
  if unit then c.box:SetUnit(unit) end
  c.box:SetEnabled(unit ~= nil)
end

---------------------------------------------------------------------------
-- Test: the sign on your own frames for 10 seconds
---------------------------------------------------------------------------
function M:TestCure()
  if InCombatLockdown() then R:Print("you can test the warning sign after combat.") return end
  self:CureSync()
  if self.cureBroken then R:Print("the game wouldn't set up the warning sign. /rozza cleansecheck says why.") return end
  local n = 0
  for _, c in pairs(self.signs) do
    if c:IsShown() then
      c.fake = c.fake or {}
      for i = 1, 2 do
        local cure = self.cures[i]
        if cure then
          local f = c.fake[i]
          if not f then
            f = CreateFrame("Frame", nil, c); f:EnableMouse(false)
            f.sign = Sign(f); c.fake[i] = f
          end
          local k = COLORS[cure.kinds[1]]
          f.sign:SetVertexColor(k[1], k[2], k[3])
          Spot(c, f, i); f:Show()
        elseif c.fake[i] then c.fake[i]:Hide() end
      end
      n = n + 1
    end
  end
  if n == 0 then R:Print("no sign to show: the warning is off, or this character has no cure yet.") return end
  R:Print("warning sign test on " .. n .. " unit frame" .. (n == 1 and "" or "s") .. ", for 10 seconds.")
  local id = {}
  self.cureTest = id
  R:After(10, function() if M.cureTest == id then M:EndCureTest() end end)
end

function M:EndCureTest()
  if not self.cureTest then return end
  self.cureTest = nil
  for _, c in pairs(self.signs) do for _, f in pairs(c.fake or {}) do f:Hide() end end
end

---------------------------------------------------------------------------
-- /rozza cleansecheck
---------------------------------------------------------------------------
function M:WhyCure()
  local out = {}
  local function say(s) out[#out + 1] = s end
  local cures = self:Cures()
  say("cure warning: " .. (On() and "on" or "OFF (Buffs page > Cure warning)"))
  for i = 1, 2 do if cures[i] then say("  " .. cures[i].spell .. ": " .. table.concat(cures[i].kinds, ", ")) end end
  if not next(cures) then say("  no spell that removes debuffs on this character") end
  local units = {}
  for _, c in pairs(self.signs) do if c:IsShown() then units[#units + 1] = tostring(c.unit) .. (c:IsVisible() and "" or " (frame hidden)") end end
  table.sort(units)
  say("unit frames found: " .. #M.Hosts() .. ", with a sign ready: " .. (#units > 0 and table.concat(units, ", ") or "none"))
  if self.cureBroken then say("the game refused: " .. self.cureBroken) end
  for _, s in ipairs(out) do R:Print(s) end
  return out
end

---------------------------------------------------------------------------
function M:EnableCure()
  local function sync() M:CureSync() end
  for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED" }) do R:On(e, sync) end
  -- the game makes and hands out its frames around these: look now and a moment later
  for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "EDIT_MODE_LAYOUTS_UPDATED" }) do
    R:On(e, function()
      sync()
      if M.cureSoon then return end
      M.cureSoon = true
      R:After(1, function() M.cureSoon = nil; M:CureSync() end)
    end)
  end
  R:On("PLAYER_REGEN_DISABLED", function() M:EndCureTest() end)
  if CompactUnitFrame_SetUnit then
    hooksecurefunc("CompactUnitFrame_SetUnit", R:Guard("cure warning", function(f) if M.signs[f] then M:CureMoved(f) end end))
  end
  sync()
end

function M:BuildCureOptions(L)
  if not M.CLEANSE[Class()] then return end
  local cures, names = self:Cures(), {}
  for i = 1, 2 do if cures[i] then names[#names + 1] = cures[i].spell end end
  L.caps("Cure warning (this character)")
  L.switch("Warn on the unit frames", "A sign pulses on the game's own frames, yours and your group's, while someone has a debuff you can remove. "
    .. (#names > 0 and ("You have " .. table.concat(names, " and ") .. ".") or "You haven't learned a cure yet."),
    On, function(v) M:Mine().cureWarn = v; M:EndCureTest(); M:CureSync() end)
  W.Button(L.card("Try it", "Blue is magic, purple curse, green poison, orange disease. Shows the sign for 10 seconds."), "Test", "primary", function() M:TestCure() end):SetPoint("RIGHT", -12, 0)
end
