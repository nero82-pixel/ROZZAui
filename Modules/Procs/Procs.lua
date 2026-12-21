-- Procs: big alerts when something procs, with a section per class.
--
-- Two ways a proc is seen:
--  * a buff on you (Clearcasting, Hot Streak, Missile Barrage...), read from
--    your auras; some procs only ever show this way;
--  * the game's own spell glow (SPELL_ACTIVATION_OVERLAY_GLOW_SHOW), which
--    works in combat even when buffs can't be read.
--  * the game's own proc overlay (SPELL_ACTIVATION_OVERLAY_SHOW, the art the
--    game draws round you), matched by the proc's spell IDs.
-- A proc shows while any says it's up. Glows that belong to no listed proc
-- still show (the "Other spell glows" setting).
--
-- Buffs can't be read in combat on Forever: a read that finds nothing then
-- means "can't tell", not "gone". A proc already showing is held until its
-- buff is gone by instance ID, its time runs out, or 20s pass; leaving combat
-- rescans and puts it right. (Dropping it on every hidden read made procs
-- flicker: Myles, 2026-12-15.)
--
-- Each class file (Mage.lua, Priest.lua...) calls M:Class(file, def):
--   def.name     shown as the section header
--   def.procs    { key, label, desc, auras = {names}, ids = {spellIDs}, glow = {spell names},
--                  art = texture name in Media/Procs (shows as flank brackets),
--                  side = "left"|"right"|"top" (its home; top = the arc over both, for a
--                  class's rarest third proc), charges = max charges, topArt = art for the top arc }
--   def.counters { key, label, auras = {names}, ids = {spellIDs}, max, color = {r,g,b},
--                  cast = spell that adds a stack, resetOn = {spells that use them} (combat count),
--                  costStacks = { spell, ref, step } (stacks read from cost in combat),
--                  dur = fixed seconds, timeFrom = "first" (time runs from the first stack) }
--                  stack counters shown as pips over your head (Arcane Blast)
--   def.minis    { key, label, desc, auras = {names}, ids = {spellIDs}, spot = "left"|"right" }
--                  small icon reminders above that side's bracket (Imbue Quickening)
--   any of them: startOff = true to start turned off (busy ones like Flurry)
--   procs: free = { spells } seen as up while any is free (combat; see ScanCosts),
--          freeAll = true: up only while every known one is free (Clearcasting)
--          freeUnless = key of a proc that also makes them free
--          fast = { spell, reference spell, step }: up while spell casts faster (Heating Up)
--   def.Options  optional: function(M, card, caps, toggle) for extra settings
--   def.Enable   optional: function(M) at login
-- The page only shows the class you're playing.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret

local M = R:NewModule("procs", {
  name = "Procs",
  icon = "combat",
  order = 35,
  desc = "Big alerts when your spells proc, set up per class. Priests: the Shadow Word: Death kill icon.",
  replaces = "MageProcs, Shadow Word: Death indicator",
  defaults = {
    on = true, sound = true, glows = true, pos = {}, off = {},
    learned = {}, -- proc key -> spell IDs seen on Forever (see SeekAura)
    pdur = {},    -- proc key -> how long it lasted when last read (timer when it can't be read)
    costly = {},  -- spells seen costing mana (a 0 cost then means a free-spell proc)
    castBase = {}, -- spell -> its usual cast time next to its reference spell (see SpellFaster)
    brackets = true, bracketSize = 460, bracketGap = 220, bracketNames = true, bracketPos = {}, counters = true, counterPos = {},
    swd = true, swdMode = "kill", swdRisk = 0, swdSound = true, swdPos = {}, swdSize = 160, swdAlpha = 0.5,
    -- warlock health and mana globes (Vitals.lua); on/off is per character
    vitalsSize = 56, vitalsLowHP = 30, vitalsTap = true,
  },
})

M.classes = {}
function M:Class(file, def) def.file = file; self.classes[file] = def; return def end
function M:MyClass() return self.classes[select(2, UnitClass("player"))] end

local function GetSpellInfo(s) return R.modules.buffs.SpellInfo(s) end
-- Spells you know, remembered (it's asked many times a second) until your spells
-- change. "Don't know it" is only kept a few seconds: spell data can load late.
local known = {}
M.Known = function(name)
  local k = known[name]
  if k and (k.n or GetTime() < k.till) then return k.n, k.icon end
  local n, icon = R.modules.buffs.Known(name)
  known[name] = { n = n, icon = icon, till = GetTime() + 5 }
  return n, icon
end
function M.ForgetKnown() known = {} end

---------------------------------------------------------------------------
-- Settings that used to live in Combat cues (and before that, Buffs)
---------------------------------------------------------------------------
local MOVE = { procs = "on", procSound = "sound", procPos = "pos",
  swd = "swd", swdMode = "swdMode", swdRisk = "swdRisk", swdSound = "swdSound", swdPos = "swdPos" }
function M:Migrate()
  -- 1.2.1: brackets moved out wide and up (Myles's screenshot); first layout was too close and low
  if (self.db.bracketLayout or 1) < 2 then
    self.db.bracketSize, self.db.bracketGap, self.db.bracketPos = 320, 220, {}
    self.db.bracketLayout = 2
  end
  -- 1.3.0: Myles's new art fills less of its frame, so the frame grows to keep the art the same size
  if self.db.bracketLayout < 3 then
    self.db.bracketSize = math.min(700, math.floor((self.db.bracketSize or 320) * 1.45 / 10 + 0.5) * 10)
    self.db.bracketLayout = 3
  end
  -- 1.6.0: SW:D became a 160px skull above your head; a spot saved for the old 52px icon would sit wrong
  if (self.db.swdLayout or 1) < 2 then
    self.db.swdPos = {}
    self.db.swdLayout = 2
  end
  if self.db.migrated then return end
  for _, from in ipairs({ "buffs", "combat" }) do
    local old = R.db.modules[from]
    if type(old) == "table" then
      for k, to in pairs(MOVE) do
        if old[k] ~= nil then self.db[to] = old[k]; old[k] = nil end
      end
    end
  end
  self.db.migrated = true
end

-- off[key]: true = turned off, false = turned on (for ones that start off), nil = its default.
-- Per character (two characters of a class in different specs), in ROZZAuiCharDB.
-- The first time a character loads this it starts from the old account-wide
-- settings, so nothing changes until you change it on that character.
function M:Off()
  local c = R.char
  if type(c) ~= "table" then return self.db.off end
  if type(c.procs) ~= "table" then
    local off = {}
    for k, v in pairs(self.db.off or {}) do off[k] = v end
    c.procs = { off = off }
  end
  c.procs.off = c.procs.off or {}
  return c.procs.off
end

local function ProcOn(p)
  local o = M:Off()[p.key]
  if o == nil then return not p.startOff end
  return not o
end
local function SetOn(p, v)
  local off = M:Off()
  if v == (not p.startOff) then off[p.key] = nil else off[p.key] = not v end
end
M.ProcOn = ProcOn
local function Num(v) return type(v) == "number" and not IsSecret(v) and v or nil end

---------------------------------------------------------------------------
-- The alert row
---------------------------------------------------------------------------
function M:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "ROZZAuiProcs", UIParent)
  f:SetSize(220, 64)
  f:SetMovable(true); f:SetClampedToScreen(true)
  f:EnableMouse(false)
  local p = self.db.pos
  if p and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end
  f.icons = {}
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local a, _, rp, x, y = s:GetPoint()
    M.db.pos = { a, rp, x, y }
  end)
  self.frame = f
  self.active = {}   -- key -> { t, icon, name, aura, glow, exp, dur }
end

function M:Icon(i)
  local f = self.frame
  if f.icons[i] then return f.icons[i] end
  local c = CreateFrame("Frame", nil, f, "BackdropTemplate")
  c:SetSize(56, 56)
  W.Skin(c, "raised", "gold")
  c.tex = c:CreateTexture(nil, "ARTWORK")
  c.tex:SetPoint("TOPLEFT", 3, -3); c.tex:SetPoint("BOTTOMRIGHT", -3, 3)
  c.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.cd = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
  c.cd:SetAllPoints(c.tex)
  if c.cd.SetReverse then c.cd:SetReverse(true) end
  c.name = W.Text(c, "", 11, "text", "bold", "CENTER")
  c.name:SetPoint("TOP", c, "BOTTOM", 0, -3)
  local ag = c:CreateAnimationGroup()
  local a1 = ag:CreateAnimation("Scale"); a1:SetScale(1.18, 1.18); a1:SetDuration(0.12); a1:SetOrder(1)
  local a2 = ag:CreateAnimation("Scale"); a2:SetScale(1 / 1.18, 1 / 1.18); a2:SetDuration(0.18); a2:SetOrder(2)
  c.pop = ag
  f.icons[i] = c
  return c
end

function M:Layout()
  local f = self.frame
  if not f then return end
  -- nothing up and nothing to take down
  local any = next(self.active) ~= nil
  if not any and not self.laidOut then return end
  self.laidOut = any
  local list = {}
  for key, a in pairs(self.active) do list[#list + 1] = { key = key, a = a } end
  table.sort(list, function(x, y) return x.a.t < y.a.t end)
  -- procs with art go to the brackets if a side is free; the rest are icons
  local ok, placed = pcall(self.PlaceOnBrackets, self, list)
  if ok then list = placed
  elseif not self.saidError then
    self.saidError = true
    R:Error("proc brackets", placed)
    R:Print("proc brackets hit an error, showing icons instead: " .. tostring(placed))
  end
  local n = #list
  for i, e in ipairs(list) do
    local c = self:Icon(i)
    c.tex:SetTexture(e.a.icon)
    c.name:SetText(e.a.name or "")
    c:ClearAllPoints()
    c:SetPoint("CENTER", f, "CENTER", (i - (n + 1) / 2) * 66, 6)
    if not c:IsShown() or c.key ~= e.key then c.pop:Play() end
    c.key = e.key
    if e.a.exp and e.a.dur and e.a.dur > 0 then c.cd:SetCooldown(e.a.exp - e.a.dur, e.a.dur); c.cd:Show()
    else c.cd:Hide() end
    c:Show()
  end
  for i = n + 1, #f.icons do f.icons[i]:Hide(); f.icons[i].key = nil end
end

---------------------------------------------------------------------------
-- Flank brackets: Myles's art either side of you, for procs that have art.
-- Each proc has a home side; if that's taken it uses the other, and if both
-- are taken it falls back to an icon.
--
-- How it moves (all in TickBrackets):
--  * arrives sweeping up from the bottom with a flash
--  * burns away from the top behind a ragged edge (a mask slid down the art
--    and swayed sideways, so the edge licks); a faint ghost shows what's gone
--  * a spark rides the burn line along the art's own curve (spines traced
--    into Art.lua) and sheds embers: fire rises, frost falls, arcane crackles
--  * a glow copy breathes, faster in the last 3 seconds
--  * losing a charge throws a burst; leaving flares and fades out
-- Textures are 512x1024, art bowing left with its tips ~75% across; the right
-- side is the same texture flipped.
--
-- A third bracket, "top", arcs over the other two for a class's rarest third
-- proc: the same texture turned a quarter clockwise (bowing up, tips down,
-- the art's top at the right), burning from right to left. In there, art
-- point (x, y) shows at (1 - y, x). A proc can name topArt for its own piece.
---------------------------------------------------------------------------
local ART = "Interface\\AddOns\\ROZZAui\\Media\\Procs\\"
local TIPS = 0.75
local EMBERS = 10
-- tint: spark and embers. ember: which way embers go. every: seconds between
-- embers. breathe: seconds per pulse and how bright the glow gets. lick: how
-- fast the burn edge sways. crackle: random flicker on the art itself.
local STYLE = {
  arcane      = { tint = { 0.55, 0.85, 1 },  ember = "burst", every = 0.12, breathe = { 0.5, 0.45 }, lick = 7,   crackle = 0.18 },
  clearcast   = { tint = { 0.92, 0.95, 1 },  ember = "burst", every = 0.14, breathe = { 0.6, 0.45 }, lick = 6,   crackle = 0.14 },
  brainfreeze = { tint = { 0.8, 0.55, 1 },   ember = "burst", every = 0.14, breathe = { 0.6, 0.45 }, lick = 6,   crackle = 0.14 },
  fire        = { tint = { 1, 0.62, 0.22 },  ember = "rise",  every = 0.07, breathe = { 0.35, 0.4 }, lick = 9,   crackle = 0.1 },
  frost       = { tint = { 0.72, 0.9, 1 },   ember = "fall",  every = 0.22, breathe = { 2.6, 0.4 },  lick = 1.5 },
  holy        = { tint = { 1, 0.88, 0.55 },  ember = "rise",  every = 0.18, breathe = { 2.0, 0.5 },  lick = 2 },
  nature      = { tint = { 0.6, 1, 0.45 },   ember = "fall",  every = 0.25, breathe = { 2.4, 0.4 },  lick = 2 },
  shadow      = { tint = { 0.72, 0.45, 1 },  ember = "drift", every = 0.16, breathe = { 1.8, 0.55 }, lick = 3 },
  rage        = { tint = { 1, 0.3, 0.2 },    ember = "rise",  every = 0.09, breathe = { 0.5, 0.45 }, lick = 8,   crackle = 0.08 },
  steel       = { tint = { 0.85, 0.9, 1 },   ember = "burst", every = 0.2,  breathe = { 1.4, 0.35 }, lick = 2 },
}
local function Style(art) return STYLE[art] or STYLE.arcane end
local function Span(art)
  local a = R.ProcArt and R.ProcArt[art]
  return a and a.top or 0.05, a and a.bottom or 0.95, a and a.spine
end
-- How far across the art's middle is at a point down the texture (0-1).
local function SpineX(spine, e)
  if not spine then return 0.4 end
  local p = math.max(0, math.min(1, e)) * (#spine - 1) + 1
  local i = math.floor(p)
  local j = math.min(#spine, i + 1)
  return spine[i] + (spine[j] - spine[i]) * (p - i)
end

function M:BuildBrackets()
  if self.holder then return end
  local h = CreateFrame("Frame", "ROZZAuiProcBrackets", UIParent)
  h:SetSize(40, 40)
  h:SetFrameStrata("LOW") -- under every window; the holder itself never takes the mouse
  h:SetMovable(true); h:EnableMouse(false)
  local p = self.db.bracketPos
  if p and p[1] then h:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else h:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
  -- a small grip between the brackets, only while testing, to drag them
  local grip = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  grip:SetSize(150, 30); grip:SetPoint("CENTER", h, "CENTER", 0, 0)
  grip:SetFrameStrata("MEDIUM")
  W.Skin(grip, "raised", "gold")
  local gt = W.Text(grip, "Drag to move", 12, "goldText", "bold", "CENTER"); gt:SetPoint("CENTER")
  grip:EnableMouse(true); grip:RegisterForDrag("LeftButton")
  grip:SetScript("OnDragStart", function() h:StartMoving() end)
  grip:SetScript("OnDragStop", function()
    h:StopMovingOrSizing()
    local a, _, rp, x, y = h:GetPoint()
    M.db.bracketPos = { a, rp, x, y }
  end)
  grip:Hide()
  self.grip = grip
  h.sides = {}
  for _, side in ipairs({ "left", "right", "top" }) do
    local b = CreateFrame("Frame", nil, h)
    b.side = side
    b.ghost = b:CreateTexture(nil, "BACKGROUND")
    b.ghost:SetAllPoints(); b.ghost:SetAlpha(0.14)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.glow = b:CreateTexture(nil, "ARTWORK", nil, 2)
    b.glow:SetAllPoints(); b.glow:SetBlendMode("ADD")
    if b.CreateMaskTexture then
      b.mask = b:CreateMaskTexture()
      b.mask:SetTexture(ART .. (side == "top" and "burnmask_h" or "burnmask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      b.tex:AddMaskTexture(b.mask); b.glow:AddMaskTexture(b.mask)
    end
    b.spark = b:CreateTexture(nil, "OVERLAY")
    b.spark:SetTexture(ART .. "spark"); b.spark:SetBlendMode("ADD")
    b.embers = {}
    for i = 1, EMBERS do
      local e = b:CreateTexture(nil, "OVERLAY")
      e:SetTexture(ART .. "ember"); e:SetBlendMode("ADD"); e:Hide()
      e.ag = e:CreateAnimationGroup()
      e.move = e.ag:CreateAnimation("Translation")
      e.fade = e.ag:CreateAnimation("Alpha"); e.fade:SetFromAlpha(1); e.fade:SetToAlpha(0)
      e.ag:SetScript("OnFinished", function() e:Hide() end)
      b.embers[i] = e
    end
    b.name = W.Text(h, "", 13, "goldText", "bold", "CENTER")
    b.time = W.Text(h, "", 11, "muted", nil, "CENTER")
    b.name:SetShadowOffset(1, -1); b.time:SetShadowOffset(1, -1)
    b:Hide(); b.name:Hide(); b.time:Hide()
    h.sides[side] = b
  end
  h.elapsed = 0
  local function Frame()
    local now = GetTime()
    if h.sides.left:IsShown() or h.sides.right:IsShown() or h.sides.top:IsShown() then M:TickBrackets() end
    M:TickMinis(); M:TickCounter() -- (both do nothing unless something shows)
    -- free spells: look four times a second (no event says a cost changed). Out of
    -- combat with nothing up, buffs can be read and their events tell us: every two.
    if now >= (M.nextCost or 0) then
      local hidden = M.AurasHidden()
      local calm = not next(M.active) and not hidden and not InCombatLockdown()
      M.nextCost = now + (calm and 2 or 0.25)
      M:ScanCosts(); M:ScanCDM()
      if hidden then M:ScanCounters() end -- stacks read from costs change without an event
    end
    -- a held proc has no event to end it: look again twice a second
    if (M.holding or M.holdingC or M.holdingM) and now >= (M.nextHold or 0) then
      M.nextHold = now + 0.5; M:ScanAuras(); M:ScanCounters(); M:ScanMinis()
    end
  end
  h:SetScript("OnUpdate", function(s, el)
    s.elapsed = s.elapsed + el
    if s.elapsed < 0.016 then return end
    s.elapsed = 0
    -- an error here would repeat every frame: stop the animation and say why, once
    local ok, err = pcall(Frame)
    if not ok then
      s:SetScript("OnUpdate", nil)
      R:Error("proc brackets", err)
      R:Print("proc brackets stopped after an error (please send this to Myles's helper): " .. tostring(err))
    end
  end)
  self.holder = h
  self:PlaceBrackets()
end

function M:PlaceBrackets()
  local h = self.holder
  if not h then return end
  local hgt = self.db.bracketSize or 460
  local w = hgt / 2
  local gap = self.db.bracketGap or 220 -- centre of the screen to the art's tips
  h:SetSize(math.max(40, gap * 2), hgt * 0.7)
  for side, b in pairs(h.sides) do
    b:ClearAllPoints()
    if side == "top" then
      -- same size art, lying down: tips level with the side brackets' tops
      b:SetSize(hgt, w)
      b:SetPoint("CENTER", h, "CENTER", 0, hgt * 0.3 + (TIPS - 0.5) * w)
      if b.mask then b.mask:SetSize(hgt * 2, w * 1.6) end
    else
      local dir = side == "left" and -1 or 1
      b:SetSize(w, hgt)
      b:SetPoint("CENTER", h, "CENTER", dir * (gap + (TIPS - 0.5) * w), 0)
      if b.mask then b.mask:SetSize(w * 1.6, hgt * 2) end
    end
    local thick = math.min(b:GetWidth(), b:GetHeight())
    b.spark:SetSize(thick * 0.42, thick * 0.42)
    b.time:ClearAllPoints()
    b.time:SetPoint("TOP", b.name, "BOTTOM", 0, -1)
    b.placed = nil -- name moves with the art; set on next show
  end
end

local function Mirror(b, x) return b.side == "right" and (1 - x) or x end
-- Where art point (x, y) (0-1 of the texture) lands in bracket b, in pixels from its top left.
local function ArtPoint(b, x, y)
  if b.side == "top" then return (1 - y) * b:GetWidth(), x * b:GetHeight() end
  return Mirror(b, x) * b:GetWidth(), y * b:GetHeight()
end
M.ArtPoint = ArtPoint
-- Texture coords showing art rows y0..1 the right way round for b.
local function SetArtCoords(b, tex, y0)
  y0 = y0 or 0
  if b.side == "top" then tex:SetTexCoord(0, 1, 1, 1, 0, y0, 1, y0)
  elseif b.side == "right" then tex:SetTexCoord(1, 0, y0, 1)
  else tex:SetTexCoord(0, 1, y0, 1) end
end

function M:ShowOnSide(b, e)
  local a = e.a
  local art = (b.side == "top" and a.topArt) or a.art
  local file = ART .. art
  b.tex:SetTexture(file); b.ghost:SetTexture(file); b.glow:SetTexture(file)
  b.tex:ClearAllPoints(); b.tex:SetAllPoints()
  SetArtCoords(b, b.tex); SetArtCoords(b, b.ghost); SetArtCoords(b, b.glow)
  local st = Style(a.art)
  b.spark:SetVertexColor(st.tint[1], st.tint[2], st.tint[3])
  for _, em in ipairs(b.embers) do em:SetVertexColor(st.tint[1], st.tint[2], st.tint[3]) end
  local _, bottom, spine = Span(art)
  b.name:ClearAllPoints()
  if b.side == "top" then
    -- under the middle of the arc, inside it
    local x, y = ArtPoint(b, SpineX(spine, 0.5), 0.5)
    b.name:SetPoint("TOP", b, "TOPLEFT", x, -y - b:GetHeight() * 0.14)
  else
    local x, y = ArtPoint(b, SpineX(spine, bottom), bottom)
    b.name:SetPoint("TOP", b, "TOPLEFT", x, -y - 2)
  end
  b.label = nil
  b.art, b.style, b.born, b.leaving, b.lastF, b.nextEmber = art, a.art, GetTime(), nil, nil, 0
  b:SetAlpha(1)
  b:Show()
end

-- Takes the sorted active list, puts what fits on the brackets, returns the rest.
function M:PlaceOnBrackets(list)
  local h = self.holder
  if not h then return list end
  local taken, rest = {}, {}
  if self.db.brackets then
    -- what's already showing stays put, so nothing jumps sides
    for _, e in ipairs(list) do
      for s, b in pairs(h.sides) do
        if e.a.art and b.key == e.key and not b.leaving and not taken[s] then taken[s] = e; e.onBracket = true end
      end
    end
    -- then new ones, newest first: home, else the other side, else the top arc
    for i = #list, 1, -1 do
      local e = list[i]
      if e.a.art and not e.onBracket then
        local home = (e.a.side == "right" or e.a.side == "top") and e.a.side or "left"
        local side
        for _, s in ipairs({ home, "left", "right", "top" }) do
          if not taken[s] then side = s; break end
        end
        if side then taken[side] = e; e.onBracket = true end
      end
    end
  end
  for _, e in ipairs(list) do if not e.onBracket then rest[#rest + 1] = e end end
  for side, b in pairs(h.sides) do
    local e = taken[side]
    if e then
      if b.key ~= e.key or not b:IsShown() or b.leaving then self:ShowOnSide(b, e) end
      b.key, b.a = e.key, e.a
      local names = self.db.bracketNames
      b.name:SetText(names and (e.a.name or "") or "")
      b.name:SetShown(names); b.time:SetShown(names)
    elseif b.a then
      -- flare and fade out (TickBrackets finishes it)
      b.leaving = GetTime(); b.key, b.a = nil, nil
      b.name:Hide(); b.time:Hide()
      self:Embers(b, 8)
    end
  end
  self:TickBrackets()
  return rest
end

-- How much of the bracket is left: charges, else time, else full.
function M.BracketFill(a, now)
  if a.max and a.max > 1 and a.stacks and a.stacks > 0 then
    return math.min(1, a.stacks / a.max), a.stacks .. " of " .. a.max
  end
  if a.exp and a.dur and a.dur > 0 then
    local left = math.max(0, a.exp - now)
    return math.min(1, left / a.dur), (left >= 1 and math.floor(left + 0.5) .. "s" or ""), left
  end
  return 1, ""
end

-- Throw n embers off the spark, the way this art's embers go.
function M:Embers(b, n)
  local st = Style(b.style or b.art)
  local w = math.min(b:GetWidth(), b:GetHeight())
  local x, y = b.sparkX or b:GetWidth() * 0.5, b.sparkY or 0
  local out = b.side == "left" and -1 or b.side == "right" and 1 or (math.random() < 0.5 and -1 or 1)
  for _ = 1, n do
    local em
    for _, c in ipairs(b.embers) do if not c:IsShown() then em = c; break end end
    if not em then return end
    local dx, dy
    local s = w * 0.004
    if st.ember == "rise" then dx, dy = (math.random() - 0.5) * 30 * s, (40 + math.random() * 60) * s
    elseif st.ember == "fall" then dx, dy = (math.random() - 0.5) * 24 * s, -(30 + math.random() * 50) * s
    elseif st.ember == "drift" then dx, dy = out * (15 + math.random() * 35) * s, (15 + math.random() * 35) * s
    else local ang = math.random() * 6.283; local d = (20 + math.random() * 40) * s; dx, dy = math.cos(ang) * d, math.sin(ang) * d end
    local size = w * (0.05 + math.random() * 0.06)
    em:SetSize(size, size)
    em:ClearAllPoints()
    em:SetPoint("CENTER", b, "TOPLEFT", x + (math.random() - 0.5) * w * 0.12, -y + (math.random() - 0.5) * w * 0.08)
    em.move:SetOffset(dx, dy)
    local dur = 0.6 + math.random() * 0.6
    em.move:SetDuration(dur); em.fade:SetDuration(dur)
    em:Show(); em.ag:Stop(); em.ag:Play()
  end
end

local function Ease(t) t = math.max(0, math.min(1, t)); return 1 - (1 - t) * (1 - t) end

function M:TickBrackets()
  local h = self.holder
  if not h then return end
  local now = GetTime()
  for side, b in pairs(h.sides) do
    if b:IsShown() and b.art then
      local st = Style(b.style or b.art)
      local w, hgt = b:GetWidth(), b:GetHeight()
      local thick = math.min(w, hgt) -- the art's width, whichever way it lies
      local top, bottom, spine = Span(b.art)
      local f, label, left = 1, "", nil
      if b.a then f, label, left = M.BracketFill(b.a, now); b.f = f else f = b.f or 1 end
      -- arriving: sweep up from the bottom
      local born = now - (b.born or now)
      local shown = f * Ease(born / 0.35)
      -- leaving: flare and fade
      local fade = 1
      if b.leaving then
        fade = 1 - (now - b.leaving) / 0.4
        if fade <= 0 then
          b:Hide(); b.art, b.leaving = nil, nil
          for _, em in ipairs(b.embers) do em:Hide() end
        end
      end
      if b.art then
        b:SetAlpha(math.max(0, fade))
        -- burn edge: where it sits down the art, swaying sideways
        local band = 0.06
        local e = (top - band) + (1 - shown) * (bottom - top + band)
        if b.mask then
          local sway = (math.sin(now * st.lick * 0.7) * 0.10 + math.sin(now * st.lick * 1.31 + 1) * 0.05) * thick
          b.mask:ClearAllPoints()
          if side == "top" then
            -- the edge runs up and down, moving right to left; visible to its left
            b.mask:SetPoint("LEFT", b, "LEFT", (1 - e) * w - w, sway)
          else
            b.mask:SetPoint("TOP", b, "TOP", sway, hgt - e * hgt)
          end
          b.tex:Show()
        else
          -- no masks in this client: a straight cut
          local cut = math.max(0, e)
          b.tex:ClearAllPoints()
          if side == "top" then
            b.tex:SetPoint("TOPLEFT"); b.tex:SetPoint("BOTTOMLEFT"); b.tex:SetWidth(math.max(1, w * (1 - cut)))
          else
            b.tex:SetPoint("BOTTOMLEFT"); b.tex:SetPoint("BOTTOMRIGHT"); b.tex:SetHeight(math.max(1, hgt * (1 - cut)))
          end
          SetArtCoords(b, b.tex, cut)
        end
        if shown <= 0.01 then b.tex:Hide(); b.glow:Hide() else b.glow:Show() end
        -- spark on the burn line, on the art's own curve
        local se = math.max(top + 0.02, math.min(bottom - 0.02, e + band * 0.6))
        b.sparkX, b.sparkY = ArtPoint(b, SpineX(spine, se), se)
        b.spark:ClearAllPoints()
        b.spark:SetPoint("CENTER", b, "TOPLEFT", b.sparkX, -b.sparkY)
        local urgent = left and left < 3
        local per = st.breathe[1] * (urgent and 0.4 or 1)
        local pulse = 0.5 + 0.5 * math.sin(now * 6.283 / per)
        b.spark:SetAlpha((b.leaving and 1 or 0.55 + 0.45 * pulse) * (shown > 0.01 and 1 or 0))
        local sz = thick * (0.36 + 0.1 * pulse)
        b.spark:SetSize(sz, sz)
        -- glow breathes; flashes on arrival and when leaving
        local flash = math.max(0, 1 - born / 0.5)
        if b.leaving then flash = 1 end
        b.glow:SetAlpha(math.min(1, st.breathe[2] * (0.35 + 0.65 * pulse) + flash * 0.8))
        if st.crackle then b.tex:SetAlpha(1 - math.random() * st.crackle) else b.tex:SetAlpha(1) end
        -- embers while burning; a burst when a charge goes
        if not b.leaving and shown > 0.01 then
          if b.lastF and f < b.lastF - 0.05 then self:Embers(b, 8) end
          if now >= (b.nextEmber or 0) then
            self:Embers(b, 1)
            b.nextEmber = now + st.every * (urgent and 0.6 or 1) * (0.6 + math.random() * 0.8)
          end
        end
        b.lastF = f
        if b.label ~= label then b.label = label; b.time:SetText(label) end
      end
    end
  end
end

---------------------------------------------------------------------------
-- Stack counters: pips over your head for a stacking buff or debuff on you
-- (Arcane Blast). Lit pips = stacks; all lit pulses.
---------------------------------------------------------------------------
local PIP = 22
function M:BuildCounter()
  local h = self.holder
  if not h or self.counter then return end
  local c = CreateFrame("Frame", nil, h)
  c:SetSize(PIP * 5, PIP)
  c.pips = {}
  c.pulse = c:CreateAnimationGroup(); c.pulse:SetLooping("BOUNCE")
  local pa = c.pulse:CreateAnimation("Alpha"); pa:SetFromAlpha(1); pa:SetToAlpha(0.55); pa:SetDuration(0.35)
  c.fade = c:CreateAnimationGroup()
  local fa = c.fade:CreateAnimation("Alpha"); fa:SetFromAlpha(0); fa:SetToAlpha(1); fa:SetDuration(0.15)
  -- movable on its own: while testing it takes the mouse and says so
  c:SetMovable(true); c:SetClampedToScreen(true); c:EnableMouse(false)
  c:SetScript("OnDragStart", function(s) s:StartMoving() end)
  c:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local a, _, rp, x, y = s:GetPoint()
    M.db.counterPos = { a, rp, x, y }
  end)
  -- how long until the stacks wear off: seconds beside the pips, a thin bar under them
  c.time = W.Text(c, "", 13, "goldText", "bold", "LEFT")
  c.time:SetPoint("LEFT", c, "RIGHT", 8, 0); c.time:SetShadowOffset(1, -1)
  c.barBg = c:CreateTexture(nil, "BACKGROUND")
  c.barBg:SetColorTexture(0, 0, 0, 0.5); c.barBg:SetHeight(3)
  c.barBg:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 0, -4); c.barBg:SetPoint("TOPRIGHT", c, "BOTTOMRIGHT", 0, -4)
  c.bar = c:CreateTexture(nil, "ARTWORK")
  c.bar:SetColorTexture(1, 1, 1, 0.85); c.bar:SetHeight(3)
  c.bar:SetPoint("TOPLEFT", c.barBg, "TOPLEFT")
  c.hint = W.Text(c, "Drag the pips", 11, "goldText", "bold", "CENTER")
  c.hint:SetPoint("BOTTOM", c, "TOP", 0, 6); c.hint:SetShadowOffset(1, -1); c.hint:Hide()
  c:Hide()
  self.counter = c
  self:PlaceCounter()
end

function M:PlaceCounter()
  local h = self.holder
  local c = self.counter
  if not c then return end
  c:ClearAllPoints()
  local p = self.db.counterPos
  if p and p[1] then c:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else c:SetPoint("CENTER", h, "CENTER", 0, (self.db.bracketSize or 460) * 0.31 - 10) end -- just under the tops of the art
end

function M:Pip(i)
  local c = self.counter
  if c.pips[i] then return c.pips[i] end
  local p = CreateFrame("Frame", nil, c)
  p:SetSize(PIP, PIP)
  p.empty = p:CreateTexture(nil, "ARTWORK"); p.empty:SetAllPoints(); p.empty:SetTexture(ART .. "pip_empty")
  p.lit = p:CreateTexture(nil, "OVERLAY"); p.lit:SetAllPoints(); p.lit:SetTexture(ART .. "pip")
  p.glow = p:CreateTexture(nil, "OVERLAY"); p.glow:SetPoint("CENTER"); p.glow:SetSize(PIP * 1.8, PIP * 1.8)
  p.glow:SetTexture(ART .. "pip"); p.glow:SetBlendMode("ADD"); p.glow:SetAlpha(0.45)
  c.pips[i] = p
  return p
end

-- The stacking aura for a counter, or nil. Debuffs (Arcane Blast) and buffs both.
-- Find the buff (or debuff) for a proc, pip counter or reminder on you.
-- In combat only a lookup by spell ID works (names are hidden), and Forever's
-- IDs aren't always the usual ones. So whenever it's found by name, its real
-- ID is remembered (db.learned, kept between sessions) and tried first from
-- then on. (Missile Barrage only showed out of combat: Myles, 2026-12-15.)
local NONE = {}
M.learnRev = 0 -- goes up when an ID is learned (see CDMMatches)
local function ByID(list)
  for _, id in ipairs(list) do
    local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    if ok and a then return a end
  end
end
local function Has(list, x)
  for _, y in ipairs(list) do if x == y then return true end end
  return false
end
local function SeekAura(p, filters)
  local U = C_UnitAuras
  if not U then return nil end
  local learned = M.db.learned[p.key]
  if U.GetPlayerAuraBySpellID then
    local a = ByID(learned or NONE) or ByID(p.ids or NONE)
    if a then return a end
  end
  for _, n in ipairs(p.auras or NONE) do
    for _, filter in ipairs(filters) do
      if U.GetAuraDataBySpellName then
        local ok, a = pcall(U.GetAuraDataBySpellName, "player", n, filter)
        if ok and a then
          local id = Num(a.spellId)
          if id and not Has(learned or NONE, id) and not Has(p.ids or NONE, id) then
            M.db.learned[p.key] = learned or {}
            table.insert(M.db.learned[p.key], 1, id)
            learned = M.db.learned[p.key]
            while #learned > 6 do table.remove(learned) end
            M.learnRev = M.learnRev + 1
          end
          return a
        end
      end
    end
  end
  return nil
end
M.SeekAura = SeekAura

local EITHER, HELPFUL = { "HARMFUL", "HELPFUL" }, { "HELPFUL" }
local function FindCounter(k) return SeekAura(k, EITHER) end

-- Stacks read from a spell's mana cost (counter field costStacks = { spell,
-- ref, step }): Arcane Blast's debuff raises Arcane Blast's own cost by its
-- base cost per stack, and costs are readable in combat (Myles's trace:
-- 190/285/380). Cost next to ref, a spell the stacks don't touch, so things
-- that raise every cost (Arcane Power) cancel out. The usual ratio is the
-- lowest seen, set from real reads out of combat, and learned again when your
-- spells or level change.
local function CostRatio(kk)
  local d = kk.costStacks
  if not d or not M.Known(d[1]) then return nil end
  local c = M.ManaCost(d[1])
  if not c or c <= 0 then return nil end -- 0: Clearcasting, can't tell
  if d[2] and M.Known(d[2]) then
    local r = M.ManaCost(d[2])
    if not r or r <= 0 then return nil end
    return c / r
  end
  return c
end

function M:StacksFromCost(kk)
  local ratio = CostRatio(kk)
  if not ratio then return nil end
  self.costBase = self.costBase or {}
  local base = self.costBase[kk.key]
  if not base or ratio < base * 0.999 then base = ratio; self.costBase[kk.key] = base end
  local n = math.floor((ratio / base - 1) / (kk.costStacks[3] or 1) + 0.5)
  return math.max(0, math.min(kk.max or 4, n))
end

-- A real read out of combat showed n stacks: the usual cost follows from it
function M:CalibrateCost(kk, n)
  local ratio = kk.costStacks and CostRatio(kk)
  if not ratio then return end
  self.costBase = self.costBase or {}
  -- none seen: only ever lowers it (a missed read mustn't make stacks look usual)
  if n == 0 and self.costBase[kk.key] and ratio > self.costBase[kk.key] then return end
  self.costBase[kk.key] = ratio / (1 + n * (kk.costStacks[3] or 1))
end

-- In combat the stacks can't be read: count your own casts instead (counter
-- fields cast = spell that adds a stack, resetOn = spells that use them up).
-- The next real read corrects it.
function M:CountCast(name)
  local cls = self:MyClass()
  if not (cls and name) or IsSecret(name) or not M.AurasHidden() then return end
  self.cstate = self.cstate or {}
  local now = GetTime()
  for _, kk in ipairs(cls.counters or {}) do
    local s = self.cstate[kk.key]
    if s and s.exp and s.exp <= now then s = nil end
    if kk.costStacks and self:StacksFromCost(kk) ~= nil then
      -- its cost tells the stacks: no counting needed (ScanCounters reads it)
    elseif kk.cast == name then
      s = s or { n = 0 }
      s.n = math.min(kk.max or 4, s.n + 1)
      s.dur = kk.dur or s.dur or (self.cdur and self.cdur[kk.key]) or 8
      -- timeFrom "first": the time runs from the first stack (Arcane Blast); else each cast renews it
      if s.n == 1 or not s.exp or kk.timeFrom ~= "first" then s.exp = now + s.dur end
      self.cstate[kk.key] = s
    else
      for _, r in ipairs(kk.resetOn or {}) do if r == name then self.cstate[kk.key] = nil end end
    end
  end
  self:ScanCounters()
end

function M:ScanCounters()
  local h = self.holder
  local c = self.counter
  if not c then return end
  local cls = self:MyClass()
  local show, k, stacks
  local now = GetTime()
  local hidden = M.AurasHidden()
  self.cstate = self.cstate or {}
  self.holdingC = false
  if self.db.on and self.db.counters and cls then
    for _, kk in ipairs(cls.counters or {}) do
      if ProcOn(kk) then
        local s = self.cstate[kk.key]
        local a = FindCounter(kk)
        local n = a and Num(a.applications)
        if n then
          -- a real read: remember it (and how long it lasts, for combat)
          local dur = a and Num(a.duration)
          self.cdur = self.cdur or {}
          if dur and dur > 0 then self.cdur[kk.key] = dur end
          -- a fixed length (kk.dur) beats the buff's own duration field, which the game re-stamps
          s = { n = n, exp = a and Num(a.expirationTime), dur = kk.dur or dur or self.cdur[kk.key] }
          self:CalibrateCost(kk, n)
          if n <= 0 then s = nil end
        elseif hidden then
          local cn = self:StacksFromCost(kk)
          if cn then
            -- read from its cost
            if cn == 0 then
              s = nil
            else
              local dur = kk.dur or (self.cdur and self.cdur[kk.key]) or 8
              if not s or cn < s.n then
                s = { n = cn, exp = now + dur, dur = dur } -- new stacks
              elseif cn > s.n and kk.timeFrom ~= "first" then
                s.exp = now + dur
              end
              s.n, s.dur = cn, dur
            end
          else
            -- no cost to read: keep the count from casts (see CountCast) until it runs out
            if s and s.exp and s.exp <= now then s = nil end
            if s then self.holdingC = true end
          end
        else
          s = nil
          if not a then self:CalibrateCost(kk, 0) end
        end
        self.cstate[kk.key] = s
        if s and s.n > 0 and not show then show, k, stacks, c.exp, c.dur = true, kk, s.n, s.exp, s.dur end
      end
    end
  end
  if self.counterTest then
    show, k, stacks = true, self.counterTest.k, self.counterTest.n
    c.exp, c.dur = self.counterTest.exp, self.counterTest.dur
  end
  if not show then
    if c:IsShown() then c.pulse:Stop(); c:Hide() end
    c.last = nil
    return
  end
  local max = k.max or 4
  local col = k.color or { 0.37, 0.9, 1 }
  c:SetSize(PIP * max + 6 * (max - 1), PIP)
  for i = 1, max do
    local p = self:Pip(i)
    p:ClearAllPoints()
    p:SetPoint("LEFT", c, "LEFT", (i - 1) * (PIP + 6), 0)
    local on = i <= stacks
    p.lit:SetShown(on); p.glow:SetShown(on)
    p.lit:SetVertexColor(col[1], col[2], col[3]); p.glow:SetVertexColor(col[1], col[2], col[3])
    p.empty:SetVertexColor(col[1], col[2], col[3])
    p:Show()
  end
  for i = max + 1, #c.pips do c.pips[i]:Hide() end
  if not c:IsShown() then c:Show(); c.fade:Play() end
  if stacks >= max then if not c.pulse:IsPlaying() then c.pulse:Play() end else c.pulse:Stop() end
  c.last = stacks
  c.bar:SetVertexColor(col[1], col[2], col[3])
  self:TickCounter()
end

-- Seconds left on the stacks and the bar under the pips (every frame)
function M:TickCounter()
  local c = self.counter
  if not (c and c:IsShown()) then return end
  local left = c.exp and (c.exp - GetTime())
  if not left or left <= 0 then
    c.said = nil
    c.time:SetText(""); c.bar:Hide(); c.barBg:Hide()
    return
  end
  local say = left < 3 and math.floor(left * 10) / 10 or math.floor(left + 0.5)
  if c.said ~= say then c.said = say; c.time:SetText(left < 3 and string.format("%.1f", say) or tostring(say)) end
  if c.dur and c.dur > 0 then
    c.bar:SetWidth(math.max(1, c:GetWidth() * math.min(1, left / c.dur)))
    c.bar:Show(); c.barBg:Show()
  else
    c.bar:Hide(); c.barBg:Hide()
  end
end

---------------------------------------------------------------------------
-- Small reminders: a little icon with its name and time above a bracket, for
-- buffs worth knowing about but not worth a whole bracket (mage: the proc
-- from Scroll of Imbue Quickening). Several stack upwards.
---------------------------------------------------------------------------
local MINI = 30
function M:Mini(i)
  self.minis = self.minis or {}
  if self.minis[i] then return self.minis[i] end
  local m = CreateFrame("Frame", nil, self.holder, "BackdropTemplate")
  m:SetSize(MINI, MINI)
  W.Skin(m, "raised", "gold")
  m.tex = m:CreateTexture(nil, "ARTWORK")
  m.tex:SetPoint("TOPLEFT", 2, -2); m.tex:SetPoint("BOTTOMRIGHT", -2, 2)
  m.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  m.cd = CreateFrame("Cooldown", nil, m, "CooldownFrameTemplate")
  m.cd:SetAllPoints(m.tex)
  if m.cd.SetReverse then m.cd:SetReverse(true) end
  if m.cd.SetHideCountdownNumbers then m.cd:SetHideCountdownNumbers(true) end
  m.name = W.Text(m, "", 12, "goldText", "bold"); m.name:SetShadowOffset(1, -1)
  m.time = W.Text(m, "", 10, "muted"); m.time:SetShadowOffset(1, -1)
  local ag = m:CreateAnimationGroup()
  local a1 = ag:CreateAnimation("Scale"); a1:SetScale(1.25, 1.25); a1:SetDuration(0.1); a1:SetOrder(1)
  local a2 = ag:CreateAnimation("Scale"); a2:SetScale(1 / 1.25, 1 / 1.25); a2:SetDuration(0.16); a2:SetOrder(2)
  m.pop = ag
  m:Hide()
  self.minis[i] = m
  return m
end

function M:ScanMinis()
  local h = self.holder
  if not h then return end
  local cls = self:MyClass()
  local up = {}
  local now = GetTime()
  local hidden = M.AurasHidden()
  self.mstate = self.mstate or {}
  self.holdingM = false
  if self.db.on and cls then
    for _, k in ipairs(cls.minis or {}) do
      -- FindAura and ProcIcon are defined further down: reach them through M
      local a = M.ProcOn(k) and M.FindAura(k)
      local s = self.mstate[k.key]
      if a then
        local exp = Num(a.expirationTime)
        local same = s and s.auraID and s.auraID == Num(a.auraInstanceID)
        s = { k = k, auraID = Num(a.auraInstanceID), exp = exp or (same and s.exp) or nil, dur = Num(a.duration) or (same and s.dur) or nil,
          icon = M.ProcIcon(k, a), seen = now }
      elseif M.ProcOn(k) and self.cdmState and self.cdmState["m:" .. k.key] == true then
        -- the Cooldown Manager sees it (in combat)
        s = s or { k = k, icon = M.ProcIcon(k), seen = now }
      elseif M.ProcOn(k) and hidden and s and M:StillThere(s, now)
        and not (self.cdmState and self.cdmState["m:" .. k.key] == false) then
        self.holdingM = true -- can't see it in combat, but it was there
      else
        s = nil
      end
      self.mstate[k.key] = s
      if s then up[#up + 1] = s end
    end
  end
  for _, t in ipairs(self.miniTest or {}) do up[#up + 1] = t end
  local n = { left = 0, right = 0 }
  for i, u in ipairs(up) do
    local m = self:Mini(i)
    local spot = u.k.spot == "left" and "left" or "right"
    local b = h.sides[spot]
    local top, _, spine = Span(b.art or "arcane")
    n[spot] = n[spot] + 1
    local x = Mirror(b, SpineX(spine, top)) * b:GetWidth()
    m:ClearAllPoints()
    m:SetPoint("BOTTOM", b, "TOPLEFT", x, -top * b:GetHeight() + 12 + (n[spot] - 1) * (MINI + 8))
    m.name:ClearAllPoints(); m.time:ClearAllPoints()
    if spot == "right" then
      m.name:SetPoint("TOPLEFT", m, "TOPRIGHT", 6, -1); m.name:SetJustifyH("LEFT")
      m.time:SetPoint("TOPLEFT", m.name, "BOTTOMLEFT", 0, -1); m.time:SetJustifyH("LEFT")
    else
      m.name:SetPoint("TOPRIGHT", m, "TOPLEFT", -6, -1); m.name:SetJustifyH("RIGHT")
      m.time:SetPoint("TOPRIGHT", m.name, "BOTTOMRIGHT", 0, -1); m.time:SetJustifyH("RIGHT")
    end
    m.name:SetText(u.k.label)
    m.said = nil
    m.tex:SetTexture(u.icon)
    m.exp = u.exp
    if u.exp and u.dur and u.dur > 0 then m.cd:SetCooldown(u.exp - u.dur, u.dur); m.cd:Show() else m.cd:Hide() end
    if not m:IsShown() or m.key ~= u.k.key then m:Show(); m.pop:Play() end
    m.key = u.k.key
  end
  for i = #up + 1, #(self.minis or {}) do self.minis[i]:Hide(); self.minis[i].key = nil end
  self:TickMinis()
end

function M:TickMinis()
  local now = GetTime()
  for _, m in ipairs(self.minis or {}) do
    if m:IsShown() then
      local left = m.exp and (m.exp - now)
      local say = left and left >= 1 and math.floor(left + 0.5) or 0
      if m.said ~= say then m.said = say; m.time:SetText(say > 0 and (say .. "s") or "") end
    end
  end
end

-- source is "aura" or "glow"; up true/false
function M:Set(key, source, up, info)
  local a = self.active[key]
  if up then
    if not a then
      a = { t = GetTime() }
      self.active[key] = a
      if self.db.sound then PlaySound(SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3 or 12889, "SFX") end
    end
    a[source] = true
    if info then
      a.name = info.name or a.name
      a.icon = info.icon or a.icon
      a.art, a.side, a.max, a.topArt = info.art or a.art, info.side or a.side, info.max or a.max, info.topArt or a.topArt
      if source == "aura" then
        a.seen = GetTime()
        -- hidden details keep what we last knew of the same buff
        local same = info.auraID and a.auraID == info.auraID
        -- a different buff only when its ID can be read and differs (a hidden ID keeps what we had)
        local other = info.auraID and a.auraID and not same
        a.auraID = info.auraID or a.auraID
        if info.exp or other then a.exp, a.dur = info.exp, info.dur end
        if info.stacks or other then a.stacks = info.stacks end
        -- remember how long it lasts, for when only costs or the Cooldown Manager can see it
        if info.dur and info.dur > 0 and key:sub(1, 2) == "p:" then
          self.db.pdur = self.db.pdur or {}
          self.db.pdur[key] = info.dur
        end
      end
    end
    -- no time known (seen by cost, Cooldown Manager or the game's alert): count down from
    -- when it appeared, as long as it lasted when last read, else its usual length
    if not a.exp and source ~= "test" then
      local d = (self.db.pdur and self.db.pdur[key]) or (info and info.guess)
      if d and d > 0 then a.exp, a.dur = a.t + d, d end
    end
  elseif a then
    a[source] = nil
    if not (a.aura or a.glow or a.overlay or a.cost or a.cdm or a.test) then self.active[key] = nil end
  end
end

---------------------------------------------------------------------------
-- Seeing procs
---------------------------------------------------------------------------

-- The buff for this proc on you, or nil. A buff whose details are hidden
-- (secret) still counts as there.
local function FindAura(p)
  return SeekAura(p, HELPFUL)
end
M.FindAura = FindAura

local function ProcIcon(p, a)
  local icon = a and Num(a.icon)
  if not icon and a and type(a.icon) == "string" and not IsSecret(a.icon) then icon = a.icon end
  if icon then return icon end
  for _, id in ipairs(p.ids or {}) do local _, i = GetSpellInfo(id); if i and not IsSecret(i) then return i end end
  for _, s in ipairs(p.glow or {}) do local _, i = GetSpellInfo(s); if i and not IsSecret(i) then return i end end
  return 134400
end
M.ProcIcon = ProcIcon

local function AurasHidden()
  return C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() or false
end
M.AurasHidden = AurasHidden

-- A proc we saw but can't read now: still there?
function M:StillThere(cur, now)
  if cur.gone then return false end
  local U = C_UnitAuras
  if cur.auraID and U and U.GetAuraDataByAuraInstanceID then
    local ok, d = pcall(U.GetAuraDataByAuraInstanceID, "player", cur.auraID)
    if ok then return d ~= nil end
  end
  if cur.exp then return cur.exp > now end
  return now - (cur.seen or now) < 20
end

-- Does this aura (from the game's update info) belong to proc p?
local function Matches(p, a)
  local id = Num(a.spellId)
  if id then
    if Has(M.db.learned[p.key] or NONE, id) or Has(p.ids or NONE, id) then return true end
  end
  local name = a.name
  if type(name) == "string" and not IsSecret(name) then
    for _, n in ipairs(p.auras or {}) do if n == name then return true end end
  end
  return false
end

-- Buffs the game says were just added (UNIT_AURA's update info). In combat
-- they may say what they are even when looking a buff up doesn't work.
-- Returns proc key -> aura data.
function M:FromAdded(info)
  if type(info) ~= "table" or IsSecret(info) or type(info.addedAuras) ~= "table" or IsSecret(info.addedAuras) then return nil end
  local cls = self:MyClass()
  if not cls then return nil end
  local out
  for _, a in ipairs(info.addedAuras) do
    if type(a) == "table" and not IsSecret(a) then
      for _, p in ipairs(cls.procs or {}) do
        if Matches(p, a) then out = out or {}; out[p.key] = a end
      end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- Procs that make a spell free (Clearcasting, Missile Barrage): in combat
-- Forever hides every buff, so watch the spell's mana cost instead. A cost
-- of 0 counts only for a spell we've seen cost mana before (db.costly).
-- proc field free = { spells }: up while any of them is free;
-- freeUnless = another proc's key that also makes them free (can't tell apart).
---------------------------------------------------------------------------
-- Mana cost of a spell now: a number, or nil and why not
function M.ManaCost(spell)
  if not (C_Spell and C_Spell.GetSpellPowerCost) then return nil, "no api" end
  local ok, costs = pcall(C_Spell.GetSpellPowerCost, spell)
  if not ok then return nil, "error" end
  if costs == nil then return nil, "none" end
  if IsSecret(costs) or type(costs) ~= "table" then return nil, "hidden" end
  local total, any = 0, false
  for _, c in ipairs(costs) do
    if IsSecret(c) or IsSecret(c.cost) or IsSecret(c.type) then return nil, "hidden" end
    if c.type == 0 or c.name == "MANA" then total = total + (c.cost or 0); any = true end
  end
  if not any and #costs > 0 then return nil, "not mana" end
  return total
end

-- Cast time of a spell in ms now, or nil and why not
function M.CastTime(spell)
  if not (C_Spell and C_Spell.GetSpellInfo) then return nil, "no api" end
  local ok, i = pcall(C_Spell.GetSpellInfo, spell)
  if not ok then return nil, "error" end
  if type(i) ~= "table" or IsSecret(i) then return nil, "none" end
  if IsSecret(i.castTime) then return nil, "hidden" end
  return type(i.castTime) == "number" and i.castTime or nil, "none"
end

-- Proc field fast = { spell, ref, step }: spell casts faster than usual next to
-- ref (a spell haste speeds up the same, so haste doesn't count), each stack
-- step quicker (Heating Up: 0.25 per stack; instant = all of them).
-- Returns up (true/false/nil) and stacks.
function M:SpellFaster(p)
  local spell, ref, step = p.fast[1], p.fast[2], p.fast[3] or 0.25
  if not (M.Known(spell) and M.Known(ref)) then return nil end
  local a, b = M.CastTime(spell), M.CastTime(ref)
  if not (a and b) or b <= 0 then return nil end
  local ratio = a / b
  local base = self.db.castBase[spell]
  if not base or ratio > base then self.db.castBase[spell] = ratio; base = ratio end
  if ratio >= base * 0.95 then return false end
  local max = p.charges or 1
  local stacks = a <= 0 and max or math.max(1, math.min(max, math.floor((1 - ratio / base) / step + 0.5)))
  return true, stacks
end

-- true: free now; false: costs mana; nil: can't tell
function M:SpellFree(spell)
  if not M.Known(spell) then return nil end
  local cost = M.ManaCost(spell)
  if not cost then return nil end
  if cost > 0 then self.db.costly[spell] = true; return false end
  if self.db.costly[spell] then return true end
  return nil
end

local asked = {} -- spell -> free, for one scan (several procs watch the same spells)
function M:ScanCosts()
  wipe(asked)
  local cls = self:MyClass()
  if not (cls and self.db.on) then return end
  self.costState = self.costState or {}
  local changed = false
  for _, p in ipairs(cls.procs or {}) do
    if (p.free or p.fast) and ProcOn(p) then
      local st, stacks
      if p.free then
        -- freeAll: every one of them must be free (Clearcasting frees everything;
        -- a proc that frees one spell mustn't look like it). Otherwise any.
        local seenFree, seenCost = false, false
        for _, s in ipairs(p.free) do
          local f = asked[s]
          if f == nil then f = self:SpellFree(s); asked[s] = f == nil and "?" or f end
          if f == "?" then f = nil end
          if f then seenFree = true elseif f == false then seenCost = true end
        end
        if p.freeAll then
          if seenCost then st = false elseif seenFree then st = true end
        else
          if seenFree then st = true elseif seenCost then st = false end
        end
        if st and p.freeUnless and self.costState[p.freeUnless] then st = nil end
      else
        st, stacks = self:SpellFaster(p)
      end
      local key = "p:" .. p.key
      local cur = self.active[key]
      local was = cur and cur.cost
      if st == true and (not was or (stacks and cur.costStacks ~= stacks)) then
        self:Set(key, "cost", true, { name = p.label, icon = ProcIcon(p), art = p.art, topArt = p.topArt, side = p.side, max = p.charges, guess = p.dur })
        self.active[key].costStacks = stacks
        -- the bracket fills by these when the buff itself can't be read
        if stacks and not (self.active[key].aura and not AurasHidden()) then self.active[key].stacks = stacks end
        changed = true
      elseif st == false and was then
        self:Set(key, "cost", false); changed = true
      end
      self.costState[p.key] = st
    end
  end
  if changed then self:Layout() end
end

---------------------------------------------------------------------------
-- The game's Cooldown Manager (Options > Gameplay Enhancements). Its Tracked
-- Buffs rows keep seeing your buffs in combat. Each icon says which spell it's
-- for (readable) and holds the buff's instance ID while it's up: the ID is
-- hidden in combat, but whether there is one isn't. So a proc it tracks can be
-- seen mid-fight, even ones with no cost or cast-time tell (Fingers of Frost).
-- Only rows on screen (or set to show in combat) are used: a hidden row stops
-- following your buffs. (Approach learned from reading how MageProcs works;
-- none of its code is used.)
---------------------------------------------------------------------------
local VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }

-- A game setting that's on or off: true, false, or nil if it can't be read
function M.SettingOn(name)
  local get = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not get then return nil end
  local ok, v = pcall(get, name)
  if not ok or v == nil or IsSecret(v) then return nil end
  return v == "1" or v == 1 or v == true
end
-- Turn the Cooldown Manager on (your click; not in combat). true if it's on now
function M.CDMTurnOn()
  local set = (C_CVar and C_CVar.SetCVar) or SetCVar
  if not set or InCombatLockdown() then return false end
  pcall(set, "cooldownViewerEnabled", "1")
  return M.SettingOn("cooldownViewerEnabled") == true
end

local function RowOn(v)
  if type(v) ~= "table" or type(v.IsVisible) ~= "function" then return false end
  local ok, vis = pcall(v.IsVisible, v)
  if ok and not IsSecret(vis) and vis then return true end
  local set = rawget(v, "visibleSetting")
  local E = Enum and Enum.CooldownViewerVisibleSetting
  return type(set) == "number" and type(E) == "table" and set == E.InCombat and InCombatLockdown() or false
end

-- Every buff icon the Cooldown Manager has now: { item = frame, ids = { spell IDs } }
-- and how many rows exist / are on. The list is reused by the next call, and so
-- is what was worked out for an icon while it's for the same spell.
local cdmList = {}
local cdmKnown = setmetatable({}, { __mode = "k" }) -- icon frame -> its entry
local function Kids(v) return { v:GetChildren() } end
local function CDMEntry(it, info)
  local a, b, c, d = Num(info.spellID), Num(info.overrideSpellID), Num(info.overrideTooltipSpellID), Num(info.linkedSpellID)
  local linked = info.linkedSpellIDs
  if type(linked) ~= "table" or IsSecret(linked) then linked = nil end
  local n = linked and #linked or 0
  local e = cdmKnown[it]
  if e and e.info == info and e.a == a and e.b == b and e.c == c and e.d == d and e.linked == linked and e.n == n then return e end
  local ids = {}
  for i = 1, 4 do local x = select(i, a, b, c, d); if x then ids[#ids + 1] = x end end
  for i = 1, n do local x = Num(linked[i]); if x then ids[#ids + 1] = x end end
  e = { item = it, ids = ids, info = info, a = a, b = b, c = c, d = d, linked = linked, n = n, hit = {} }
  cdmKnown[it] = e
  return e
end
function M:CDMItems()
  local out, n, rows, on = cdmList, 0, 0, 0
  for _, name in ipairs(VIEWERS) do
    local v = _G[name]
    if type(v) == "table" then
      rows = rows + 1
      if RowOn(v) then
        on = on + 1
        local ok, kids = pcall(Kids, v)
        for _, it in ipairs(ok and kids or NONE) do
          local info = type(it) == "table" and rawget(it, "cooldownInfo")
          if type(info) == "table" and not IsSecret(info) then
            n = n + 1
            out[n] = CDMEntry(it, info)
          end
        end
      end
    end
  end
  for i = #out, n + 1, -1 do out[i] = nil end
  return out, rows, on
end

local cdmNames = {}
local function CDMName(id)
  if not cdmNames[id] then
    local nm = GetSpellInfo(id)
    if type(nm) == "string" and not IsSecret(nm) then cdmNames[id] = nm end
  end
  return cdmNames[id]
end

-- Is icon e for p: by spell ID (learned or listed), or by its spell's name
local function CDMMatches(p, e)
  local learned = M.db.learned
  if e.rev ~= M.learnRev or e.learned ~= learned then e.rev, e.learned, e.hit = M.learnRev, learned, {} end
  if e.hit[p] ~= nil then return e.hit[p] end
  local hit, sure = false, true
  for _, x in ipairs(e.ids) do
    if Has(learned[p.key] or NONE, x) or Has(p.ids or NONE, x) then hit = true; break end
    local nm = CDMName(x)
    if not nm then sure = false -- its name isn't loaded yet: ask again
    elseif Has(p.auras or NONE, nm) then hit = true; break end
  end
  if hit or sure then e.hit[p] = hit end
  return hit
end

-- Does the icon hold a buff right now (never compares the hidden ID itself)
local function HasAura(it) return type(rawget(it, "auraInstanceID")) ~= "nil" end
local function CDMHolds(it)
  local ok, has = pcall(HasAura, it)
  return ok and has == true
end
local function CDMState(items, p)
  local st
  for _, e in ipairs(items) do
    if CDMMatches(p, e) then
      if CDMHolds(e.item) then return true end
      st = false
    end
  end
  return st
end

-- What the Cooldown Manager says of each proc and reminder: true up, false
-- tracked and not up, nil not tracked there. Called four times a second.
function M:ScanCDM()
  local cls = self:MyClass()
  if not (cls and self.db.on) then return end
  self.cdmState = self.cdmState or {}
  local items, rows, on = self:CDMItems()
  local ci = self.cdmInfo or {}
  self.cdmInfo = ci
  ci.rows, ci.on, ci.icons = rows, on, #items
  local changed, minis = false, false
  for _, p in ipairs(cls.procs or {}) do
    if ProcOn(p) then
      local st = CDMState(items, p)
      local key = "p:" .. p.key
      local was = self.active[key] and self.active[key].cdm
      if st and not was then
        self:Set(key, "cdm", true, { name = p.label, icon = ProcIcon(p), art = p.art, topArt = p.topArt, side = p.side, max = p.charges, guess = p.dur })
        changed = true
      elseif not st and was then
        self:Set(key, "cdm", false); changed = true
      end
      self.cdmState[p.key] = st
    end
  end
  for _, k in ipairs(cls.minis or {}) do
    local st = nil
    if ProcOn(k) then st = CDMState(items, k) end
    if self.cdmState["m:" .. k.key] ~= st then minis = true end
    self.cdmState["m:" .. k.key] = st
  end
  if changed then self:Layout() end
  if minis then self:ScanMinis() end
end

-- Buffs changed (the event still comes in combat, with its details hidden):
-- read costs and the Cooldown Manager now, and once more next frame in case
-- the Cooldown Manager updates after us. The four-times-a-second check stays
-- as a backstop. The game sends some of these events several times in one frame:
-- repeats wait for that next-frame look. now = never wait.
local function Again()
  M.quickPending = nil
  M:ScanCosts(); M:ScanCDM()
  if M.AurasHidden() then M:ScanCounters() end
end
function M:Quick(now)
  local t = GetTime() -- the same all through a frame
  if now or not self.quickPending or self.quickAt ~= t then
    self.quickAt = t
    self:ScanCosts(); self:ScanCDM()
  end
  if self.quickPending then return end
  self.quickPending = true
  R:After(0, Again)
end

-- A buff event that only updates buffs you already had (a timer refreshed, a
-- stack on something else) while nothing of ours is up: nothing to look for
local function Empty(t) return t == nil or (type(t) == "table" and not IsSecret(t) and next(t) == nil) end
function M:NothingNew(info)
  if type(info) ~= "table" or IsSecret(info) or IsSecret(info.isFullUpdate) or info.isFullUpdate then return false end
  if not (Empty(info.addedAuras) and Empty(info.removedAuraInstanceIDs)) or Empty(info.updatedAuraInstanceIDs) then return false end
  return not next(self.active) and not next(self.cstate or NONE) and not next(self.mstate or NONE)
end

-- /rozza proctrace: in combat, say what the game lets us read, when it changes
function M:Trace(info)
  if not self.trace then return end
  local cls = self:MyClass()
  if not cls then return end
  local U = C_UnitAuras
  local parts = { AurasHidden() and "buffs hidden" or "buffs readable" }
  if type(info) == "table" and not IsSecret(info) and type(info.addedAuras) == "table" and not IsSecret(info.addedAuras) then
    for _, a in ipairs(info.addedAuras) do
      local id, name = a.spellId, a.name
      parts[#parts + 1] = "added " .. (IsSecret(id) and "id?" or tostring(id)) .. "/" .. (IsSecret(name) and "name?" or tostring(name))
    end
  elseif type(info) == "table" and info.addedAuras then
    parts[#parts + 1] = "added: hidden"
  end
  for _, p in ipairs(cls.procs or {}) do
    local byID, byName = "-", "-"
    for _, l in ipairs({ self.db.learned[p.key] or {}, p.ids or {} }) do
      for _, id in ipairs(l) do
        if U and U.GetPlayerAuraBySpellID then
          local ok, a = pcall(U.GetPlayerAuraBySpellID, id)
          if not ok then byID = "error" elseif a and byID ~= "yes" then byID = "yes" end
        end
      end
    end
    for _, nm in ipairs(p.auras or {}) do
      if U and U.GetAuraDataBySpellName then
        local ok, a = pcall(U.GetAuraDataBySpellName, "player", nm, "HELPFUL")
        if not ok then byName = "error" elseif a then byName = "yes" end
      end
    end
    if byID ~= "-" or byName ~= "-" or self.active["p:" .. p.key] then
      parts[#parts + 1] = p.label .. ": id " .. byID .. ", name " .. byName .. (self.active["p:" .. p.key] and ", showing" or "")
    end
  end
  -- mana costs and cast times the free / faster procs are watched by
  local seen = {}
  for _, p in ipairs(cls.procs or {}) do
    for _, s in ipairs(p.free or {}) do
      if not seen[s] then
        seen[s] = true
        local c, why = M.ManaCost(s)
        parts[#parts + 1] = s .. " costs " .. (c and tostring(c) or why)
      end
    end
    for i = 1, 2 do
      local s = p.fast and p.fast[i]
      if s and not seen["ct:" .. s] then
        seen["ct:" .. s] = true
        local c, why = M.CastTime(s)
        parts[#parts + 1] = s .. " casts " .. (c and (c .. "ms") or why)
      end
    end
  end
  local line = table.concat(parts, "; ")
  if line ~= self.lastTrace then self.lastTrace = line; R:Print("trace: " .. line) end
end

-- removed: aura instance IDs the game says went away; added: proc key -> aura
-- the game just said was added (both from UNIT_AURA's update info)
function M:ScanAuras(removed, added)
  local cls = self:MyClass()
  if not (cls and self.db.on) then return end
  local hidden = AurasHidden()
  local now = GetTime()
  self.holding = false
  for _, p in ipairs(cls.procs or {}) do
    local key = "p:" .. p.key
    local cur = self.active[key]
    if cur and cur.auraID and removed and removed[cur.auraID] then cur.gone = true end
    local a = ProcOn(p) and (FindAura(p) or (added and added[p.key]))
    if a then
      if cur then cur.gone = nil end
      self:Set(key, "aura", true, { name = p.label, icon = ProcIcon(p, a), auraID = Num(a.auraInstanceID),
        exp = Num(a.expirationTime), dur = Num(a.duration), stacks = Num(a.applications),
        art = p.art, topArt = p.topArt, side = p.side, max = p.charges, guess = p.dur })
    elseif ProcOn(p) and hidden and cur and cur.aura and self:StillThere(cur, now)
      and not (self.costState and self.costState[p.key] == false)
      and not (self.cdmState and self.cdmState[p.key] == false) then
      self.holding = true -- can't see it, but it was there: keep it
    else
      self:Set(key, "aura", false)
    end
  end
  self:Layout()
end

-- The game's own proc overlay, by spell ID (nil on hide = all of them)
function M:OnOverlay(show, id)
  if not self.db.on then return end
  local cls = self:MyClass()
  if not cls or IsSecret(id) then return end
  for _, p in ipairs(cls.procs or {}) do
    local match = false
    for _, pid in ipairs(p.ids or {}) do if pid == id then match = true end end
    if (match or (not show and id == nil)) and ProcOn(p) then
      self:Set("p:" .. p.key, "overlay", show, show and { name = p.label, icon = ProcIcon(p), art = p.art, topArt = p.topArt, side = p.side, max = p.charges, guess = p.dur } or nil)
    end
  end
  self:Layout()
end

-- Which listed proc does a glowing spell belong to?
function M:ProcForGlow(id)
  local cls = self:MyClass()
  if not cls then return nil end
  local name = GetSpellInfo(id)
  if not name or IsSecret(name) then return nil end
  for _, p in ipairs(cls.procs or {}) do
    for _, g in ipairs(p.glow or {}) do if g == name then return p end end
  end
end

function M:OnGlow(show, id)
  if not self.db.on or not id or IsSecret(id) then return end
  local p = self:ProcForGlow(id)
  if p then
    if not ProcOn(p) then return end
    self:Set("p:" .. p.key, "glow", show, { name = p.label, icon = ProcIcon(p), art = p.art, topArt = p.topArt, side = p.side, max = p.charges, guess = p.dur })
  else
    if show and not self.db.glows then return end
    local name, icon = GetSpellInfo(id)
    self:Set("g:" .. id, "glow", show, { name = (not IsSecret(name)) and name or "", icon = icon })
  end
  self:Layout()
end

function M:Test()
  local cls = self:MyClass()
  local now = GetTime()
  local keys = {}
  -- one bracket proc per side (burning down over the test), plus an icon
  local used = {}
  for _, p in ipairs(cls and cls.procs or {}) do
    if self.db.brackets and p.art and not used[p.side or "left"] then
      used[p.side or "left"] = true
      local key = "test:" .. p.key
      self.active[key] = { t = now, test = true, name = p.label, icon = ProcIcon(p), art = p.art, side = p.side,
        exp = now + 15, dur = 15 }
      keys[#keys + 1] = key
    end
  end
  -- show the top arc too: the class's top proc, or failing that another proc with art
  if self.db.brackets and not used.top then
    for _, p in ipairs(cls and cls.procs or {}) do
      if p.art and not self.active["test:" .. p.key] then
        local key = "test:" .. p.key
        self.active[key] = { t = now - 1, test = true, name = p.label, icon = ProcIcon(p), art = p.art, topArt = p.topArt,
          side = "top", exp = now + 15, dur = 15 }
        keys[#keys + 1] = key
        break
      end
    end
  end
  local p = cls and cls.procs and cls.procs[1]
  self.active.test = { t = now, test = true, name = (#keys > 0) and "Other glows" or (p and p.label or "Proc"), icon = p and ProcIcon(p) or 135808 }
  keys[#keys + 1] = "test"
  self:Layout()
  local ck = cls and cls.counters and cls.counters[1]
  if ck and self.db.counters then
    self.counterTest = { k = ck, n = (ck.max or 4) - 1, exp = now + 15, dur = 15 }; self:ScanCounters()
    if self.counter then self.counter:EnableMouse(true); self.counter:RegisterForDrag("LeftButton"); self.counter.hint:Show() end
  end
  self.miniTest = {}
  for _, k in ipairs(cls and cls.minis or {}) do
    self.miniTest[#self.miniTest + 1] = { k = k, exp = now + 15, dur = 15, icon = ProcIcon(k) }
  end
  self:ScanMinis()
  self.frame:EnableMouse(true); self.frame:RegisterForDrag("LeftButton")
  if self.grip and self.db.brackets then self.grip:Show() end
  R:Print("proc alert test: drag the icon, or the 'Drag to move' grip between the brackets. Gone in 15 seconds.")
  R:After(15, function()
    -- always hand the mouse back, even if tidying up fails
    M.frame:EnableMouse(false)
    if M.grip then M.grip:Hide() end
    if M.counter then M.counter:EnableMouse(false); M.counter.hint:Hide() end
    for _, k in ipairs(keys) do M.active[k] = nil end
    M.counterTest = nil; M.miniTest = nil
    local ok, err = pcall(function() M:Layout(); M:ScanCounters(); M:ScanMinis() end)
    if not ok then R:Error("proc test", err) end
  end)
end

---------------------------------------------------------------------------
-- /rozza proccheck: what the addon can see right now
---------------------------------------------------------------------------
function M:Why()
  local out = {}
  local function say(s) out[#out + 1] = s end
  local cls = self:MyClass()
  say("procs: " .. (self.db.on and "on" or "OFF") .. ", class: " .. (cls and cls.name or (select(2, UnitClass("player")) .. " (none listed yet)")))
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then say("buffs are hidden by the game right now (glows still work)") end
  -- the Cooldown Manager: how procs are seen in combat
  local alerts = M.SettingOn("displaySpellActivationOverlays")
  if alerts == false then say("the game's own spell alerts are off (Options > Combat), so its proc overlays never come") end
  local items, rows, on = self:CDMItems()
  if rows == 0 then
    say("Cooldown Manager: not found in this client")
  elseif on == 0 then
    say("Cooldown Manager: off or hidden. Turn it on (Options > Gameplay Enhancements) so procs show in combat.")
  else
    local tracked = {}
    for _, list in ipairs({ cls and cls.procs or {}, cls and cls.minis or {} }) do
      for _, p in ipairs(list) do
        for _, e in ipairs(items) do if CDMMatches(p, e) then tracked[#tracked + 1] = p.label; break end end
      end
    end
    say("Cooldown Manager: on, " .. #items .. " buff icons; tracks " .. (#tracked > 0 and table.concat(tracked, ", ") or "none of your procs"))
  end
  for _, p in ipairs(cls and cls.procs or {}) do
    local a = self.active["p:" .. p.key]
    say("  " .. p.label .. ": " .. (not ProcOn(p) and "off" or FindAura(p) and "buff found" or "no buff")
      .. (a and a.glow and ", spell glowing" or "") .. (a and a.overlay and ", game overlay" or "")
      .. (self.db.learned[p.key] and (", ID " .. table.concat(self.db.learned[p.key], "/")) or ""))
  end
  for _, k in ipairs(cls and cls.counters or {}) do
    local a = FindCounter(k)
    local n = a and a.applications
    say("  " .. k.label .. " stacks: " .. (not ProcOn(k) and "off" or not a and "none" or IsSecret(n) and "hidden by the game" or tostring(n)))
  end
  for _, k in ipairs(cls and cls.minis or {}) do
    say("  " .. k.label .. " (small): " .. (not ProcOn(k) and "off" or FindAura(k) and "buff found" or "no buff"))
  end
  -- your buffs, so a missing proc's real name can be found
  local list = {}
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 40 do
      local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
      if not ok or not a then break end
      local n, id = a.name, a.spellId
      list[#list + 1] = ((n and not IsSecret(n)) and n or "?") .. ((id and not IsSecret(id)) and (" (" .. id .. ")") or "")
    end
  end
  say("your buffs: " .. (#list > 0 and table.concat(list, ", ") or "none readable"))
  for _, s in ipairs(out) do R:Print(s) end
  return out
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------
function M:BuildPage(outer)
  local scroll, page = W.Scroll(outer)
  scroll:SetAllPoints()
  page:SetWidth((outer:GetWidth() and outer:GetWidth() > 0) and outer:GetWidth() or (860 - 168 - 2))
  local PAD, y = 22, -20
  local cls = self:MyClass()
  W.Text(page, "Procs", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  local sub = W.Text(page, "When one of your spells procs, glowing brackets light up either side of you (or a big icon) until you use it or it runs out.", 12, "muted")
  sub:SetPoint("TOPLEFT", PAD, y - 24); sub:SetPoint("RIGHT", page, "RIGHT", -PAD, 0); sub:SetWordWrap(true)
  y = y - 66

  local function card(label, desc)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    local d = W.Text(row, desc, 11, "muted"); d:SetPoint("TOPLEFT", 12, -28); d:SetPoint("RIGHT", -170, 0)
    y = y - 60
    return row
  end
  local function toggle(row, key, after)
    W.Toggle(row, function() return M.db[key] end, function(v) M.db[key] = v; if after then after() end end):SetPoint("RIGHT", -12, 0)
  end
  local function caps(label) y = y - 6; W.Caps(page, label):SetPoint("TOPLEFT", PAD, y); y = y - 20 end
  local function refresh() M:ScanAuras() end

  caps("Alerts")
  toggle(card("Proc alerts", "Brackets or big icons for your procs."), "on", function() if not M.db.on then M.active = {}; M:Layout() else refresh() end end)
  toggle(card("Sound", "A short chime when a proc starts."), "sound")
  toggle(card("Other spell glows", "Also show any spell the game lights up that isn't listed below."), "glows")
  local tr = card("Position", "Shows a test alert for 15 seconds so you can drag it.")
  W.Button(tr, "Test alert", "primary", function() M:Test() end):SetPoint("RIGHT", -12, 0)
  -- in combat the game hides your buffs; its Cooldown Manager still sees them
  local cdmOn = M.SettingOn("cooldownViewerEnabled")
  local cr = card("Procs in combat", cdmOn == false
    and "Forever hides your buffs in fights. Turn on the game's Cooldown Manager and procs it tracks show in combat too."
    or "Forever hides your buffs in fights; the game's Cooldown Manager (on) still sees them, so procs it tracks show in combat.")
  if cdmOn == false then
    local btn
    btn = W.Button(cr, "Turn on", "primary", function()
      if M.CDMTurnOn() then R:Print("Cooldown Manager on: procs it tracks now show in combat."); btn:Hide()
      else R:Print("Couldn't turn the Cooldown Manager on (not in combat). It's in Options > Gameplay Enhancements.") end
    end)
    btn:SetPoint("RIGHT", -12, 0)
  end

  caps("Flank brackets")
  toggle(card("Flank brackets", "Procs with art show as glowing brackets either side of you instead of icons."), "brackets", function() M:Layout() end)
  toggle(card("Names under them", "The proc's name and time left under each bracket."), "bracketNames", function() M:Layout() end)
  local sr = card("Size", "How tall the brackets are.")
  W.Slider(sr, function() return M.db.bracketSize or 460 end, function(v) M.db.bracketSize = v; M:PlaceBrackets(); M:PlaceCounter(); M:TickBrackets() end,
    260, 700, 10, function(v) return v .. " px" end, 140):SetPoint("RIGHT", -12, 0)
  local gr = card("Distance", "How far from the middle of the screen they sit.")
  W.Slider(gr, function() return M.db.bracketGap or 220 end, function(v) M.db.bracketGap = v; M:PlaceBrackets() end,
    20, 400, 5, function(v) return v .. " px" end, 140):SetPoint("RIGHT", -12, 0)
  toggle(card("Stack counters", "Pips over your head for stacking spells (mage: Arcane Blast)."), "counters", function() M:ScanCounters() end)
  local cr = card("Stack counter position", "Test alert lets you drag the pips anywhere. Reset puts them back above you.")
  W.Button(cr, "Reset", "secondary", function() M.db.counterPos = {}; M:PlaceCounter() end):SetPoint("RIGHT", -12, 0)

  if cls then
    if cls.procs and #cls.procs > 0 then
      caps(cls.name .. " procs (this character)")
      for _, p in ipairs(cls.procs) do
        local row = card(p.label, p.desc or "")
        W.Toggle(row, function() return ProcOn(p) end, function(v) SetOn(p, v); refresh() end):SetPoint("RIGHT", -12, 0)
      end
      for _, k in ipairs(cls.counters or {}) do
        local row = card(k.label .. " stacks", k.desc or "")
        W.Toggle(row, function() return ProcOn(k) end, function(v) SetOn(k, v); M:ScanCounters() end):SetPoint("RIGHT", -12, 0)
      end
      for _, k in ipairs(cls.minis or {}) do
        local row = card(k.label .. " (small reminder)", k.desc or "")
        W.Toggle(row, function() return ProcOn(k) end, function(v) SetOn(k, v); M:ScanMinis() end):SetPoint("RIGHT", -12, 0)
      end
    end
    if cls.Options then cls.Options(M, card, caps, toggle) end
  else
    caps("Your class")
    card("Nothing listed yet", "Spell glows still show. Type /rozza proccheck with a proc up to see its buff name.")
  end

  scroll:SetContentHeight(-y + 40)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  self:Migrate()
  self:Build()
  self:BuildBrackets()
  self:BuildCounter()
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(id)
    if M.trace then
      local nm = (not IsSecret(id)) and GetSpellInfo(id)
      R:Print("trace: spell glow " .. (IsSecret(id) and "id?" or tostring(id)) .. " " .. tostring(nm))
    end
    M:OnGlow(true, id)
  end)
  R:On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", function(id) M:OnGlow(false, id) end)
  R:On("SPELL_ACTIVATION_OVERLAY_SHOW", function(id)
    if M.trace then R:Print("trace: game proc overlay " .. (IsSecret(id) and "id?" or tostring(id))) end
    M:OnOverlay(true, id)
  end)
  R:On("SPELL_ACTIVATION_OVERLAY_HIDE", function(id) M:OnOverlay(false, id) end)
  R:OnUnit("player", "UNIT_AURA", function(_, info)
    if not M.trace and M:NothingNew(info) then M:Quick(true); return end
    local removed
    if type(info) == "table" and not IsSecret(info) and type(info.removedAuraInstanceIDs) == "table" and not IsSecret(info.removedAuraInstanceIDs) then
      removed = {}
      for _, id in ipairs(info.removedAuraInstanceIDs) do if not IsSecret(id) then removed[id] = true end end
    end
    M:Trace(info)
    M:ScanAuras(removed, M:FromAdded(info)); M:ScanCounters(); M:ScanMinis()
    M:Quick(true)
  end)
  -- a fight starts: back to looking four times a second at once
  R:On("PLAYER_REGEN_DISABLED", function() M.nextCost = 0 end)
  -- buffs readable again: put anything held right
  R:On("PLAYER_REGEN_ENABLED", function() M:ScanAuras(); M:ScanCounters(); M:ScanMinis() end)
  -- new ranks or a level change what spells cost: learn the usual cost again
  R:On("PLAYER_LEVEL_UP", function() M.costBase = {}; M.ForgetKnown() end)
  R:On("SPELLS_CHANGED", function() M.costBase = {}; M.ForgetKnown() end)
  R:OnUnit("player", "UNIT_SPELLCAST_SUCCEEDED", function(_, _, id)
    if not id or IsSecret(id) then return end
    M:CountCast((GetSpellInfo(id)))
    M:Quick(true) -- a proc just used: its spell costs mana again
  end)
  -- costs change with these too (no buff event for some)
  R:On("SPELL_UPDATE_USABLE", function() M:Quick() end)
  R:OnUnit("player", "UNIT_POWER_UPDATE", function() M:ScanCosts() end)
  R:On("PLAYER_ENTERING_WORLD", function() M.ForgetKnown(); M:ScanAuras(); M:ScanCounters(); M:ScanMinis() end)
  local cls = self:MyClass()
  if cls and cls.Enable then cls.Enable(self) end
  self:ScanAuras()

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if isLoaded and isLoaded("MageProcs") then
    R:Print("MageProcs is still enabled. ROZZAui Procs covers it; disable it if you see doubles.")
  end
end
