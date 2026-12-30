-- Map nodes: a golden sparkle on the herb or ore you're near.
--
-- Addons can't see the objects around you. What the game does offer is its
-- "interact target": it picks the one nearest thing you could use, says which it
-- is (the unit "softinteract") and can give it a nameplate, which is a spot in the
-- world to hang art on. So one node sparkles at a time, the one the game picked.
--
-- That takes a few game settings. Yours are kept and put back when the sparkle is
-- turned off and every time you log out, so removing the addon leaves nothing.
-- The game does the looking and the animating: nothing here runs every frame.
--
-- The catch, a fault of the game's: while it has a person as its interact target
-- and you have no target, your heals and buffs go to them instead of you (and
-- show as out of range). So we let go of the settings as soon as it picks
-- anyone, in every fight, and where you rest. After someone was picked we look
-- again once you've moved on.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.nodes

-- (the game's own limits still apply to the range)
local GAME = {
  SoftTargetInteract = "3",            -- always, not only with a gamepad
  SoftTargetInteractArc = "2",         -- all around, not only straight ahead
  SoftTargetInteractRange = "40",
  SoftTargetInteractOnlyInRange = "0", -- also before you're close enough to pick it
  SoftTargetNameplateInteract = "1",
  SoftTargetIconInteract = "1",
  SoftTargetIconGameObject = "1",      -- without its icon, a herb or vein gets no nameplate at all
  nameplateGameObjectMaxDistance = "40",
}
local ATLEAST = { nameplateGameObjectMaxDistance = true } -- yours stays if it's more
local RIVALS = { "GatherGlow" } -- change the same settings: we'd fight over them

-- What's a herb and what's ore: by the object's number, else by its name, else
-- because you've gathered one (M.db.learned)
local HERBS = {
  Peacebloom = 1618, Silverleaf = 1617, Earthroot = 1619, Mageroyal = 1620, Briarthorn = 1621,
  Bruiseweed = 1622, ["Wild Steelbloom"] = 1623, Kingsblood = 1624, ["Grave Moss"] = 1628,
  Liferoot = 2041, Fadeleaf = 2042, ["Khadgar's Whisker"] = 2043, Wintersbite = 2044,
  Stranglekelp = 2045, Goldthorn = 2046, Firebloom = 2866, ["Purple Lotus"] = 142140,
  ["Arthas' Tears"] = 142141, Sungrass = 142142, Blindweed = 142143, ["Ghost Mushroom"] = 142144,
  Gromsblood = 142145, ["Golden Sansam"] = 176583, Dreamfoil = 176584, ["Mountain Silversage"] = 176586,
  Plaguebloom = 176587, Icecap = 176588, ["Black Lotus"] = 176589,
}
local KIND = { [1731] = "ore", [1732] = "ore", [1733] = "ore", [1734] = "ore", [1735] = "ore",
  [2040] = "ore", [2047] = "ore", [324] = "ore", [175404] = "ore" }
for _, id in pairs(HERBS) do KIND[id] = "herb" end

-- Its options are per character (one gathers, another doesn't), in
-- ROZZAuiCharDB. A character starts from the old account-wide ones. What has
-- been learned about nodes (M.db.learned) stays shared.
local OPTIONS = { "sparkHerbs", "sparkOre", "sparkSize", "sparkBright", "sparkHeight" }
function M:Spark()
  local c = R.char
  if type(c) ~= "table" then return self.db end
  if type(c.sparkle) ~= "table" then c.sparkle = {} end
  for _, k in ipairs(OPTIONS) do if c.sparkle[k] == nil then c.sparkle[k] = self.db[k] end end
  return c.sparkle
end

local function Plain(v) return type(v) == "string" and v ~= "" and not IsSecret(v) and v or nil end
local function ObjectID(guid)
  return tonumber(guid and guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") or nil)
end
local lastGUID -- from the event, for when the unit doesn't say

-- The interact target now: its kind (nil: not a node), object number, name
function M:Near()
  local guid = Plain(UnitGUID("softinteract")) or lastGUID
  local id = ObjectID(guid)
  if not id then return nil end
  local name = Plain(UnitName("softinteract"))
  local kind = KIND[id] or self.db.learned[id]
  if not kind and name then
    kind = HERBS[name] and "herb" or (name:find(" Vein$") or name:find(" Deposit$")) and "ore" or nil
  end
  return kind, id, name
end

-- You just started gathering something: remember what it was
function M:Learn(kind, name)
  local _, id, now = self:Near()
  if id and now == name and not KIND[id] then self.db.learned[id] = kind end
end

---------------------------------------------------------------------------
-- The art
---------------------------------------------------------------------------
local GOLD, PALE = { 1, 0.76, 0.22 }, { 1, 0.95, 0.72 }
-- where each glint sits (half the sparkle's width = 1), its size and when it starts
local GLINTS = { { -0.55, 0.10, 0.34, 0 }, { 0.50, 0.32, 0.42, 0.45 }, { 0.12, -0.42, 0.30, 0.9 },
  { -0.28, 0.55, 0.38, 1.25 }, { 0.62, -0.18, 0.28, 1.6 }, { -0.12, 0.05, 0.46, 1.95 } }

local function Loop(tex, how)
  local ag = tex:CreateAnimationGroup()
  ag:SetLooping(how)
  return ag
end
local function Anim(ag, kind, secs, order, wait)
  local a = ag:CreateAnimation(kind)
  a:SetDuration(secs); a:SetOrder(order or 1)
  if wait then a:SetStartDelay(wait) end
  return a
end

local function Tex(f, layer, file, blend, c, alpha)
  local t = f:CreateTexture(nil, layer)
  t:SetTexture(T.media .. file)
  t:SetBlendMode(blend)
  t:SetVertexColor(c[1], c[2], c[3], alpha or 1)
  t:SetPoint("CENTER")
  return t
end

function M:BuildSparkle()
  if self.spark then return self.spark end
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetFrameStrata("LOW")
  f:EnableMouse(false)
  f.anims = {}
  -- laid over the ground, so it also shows on bright grass and snow
  f.halo = Tex(f, "BACKGROUND", "Procs\\ember", "BLEND", GOLD, 0.55)
  f.rays = Tex(f, "BORDER", "Nodes\\rays", "ADD", GOLD)
  f.core = Tex(f, "ARTWORK", "Procs\\spark", "ADD", PALE)
  local turn = Loop(f.rays, "REPEAT")
  Anim(turn, "Rotation", 16):SetDegrees(-360)
  local beat = Loop(f.core, "BOUNCE")
  local a = Anim(beat, "Alpha", 0.8); a:SetFromAlpha(0.55); a:SetToAlpha(1)
  Anim(beat, "Scale", 0.8):SetScale(1.25, 1.25)
  local breathe = Loop(f.halo, "BOUNCE")
  a = Anim(breathe, "Alpha", 1.1); a:SetFromAlpha(0.5); a:SetToAlpha(1)
  f.anims = { turn, beat, breathe }
  f.glints = {}
  for i, g in ipairs(GLINTS) do
    local t = Tex(f, "OVERLAY", "Procs\\spark", "ADD", PALE)
    t:SetAlpha(0)
    local ag = Loop(t, "REPEAT")
    a = Anim(ag, "Alpha", 0.35, 1, g[4]); a:SetFromAlpha(0); a:SetToAlpha(1)
    a = Anim(ag, "Alpha", 0.75, 2); a:SetFromAlpha(1); a:SetToAlpha(0)
    Anim(ag, "Alpha", 2.4 - g[4], 3):SetToAlpha(0) -- dark until the next round, so they never line up
    t.drift = Anim(ag, "Translation", 0.75, 2)
    f.glints[i] = t
    f.anims[#f.anims + 1] = ag
  end
  f:SetScript("OnShow", function(s) for _, ag in ipairs(s.anims) do ag:Play() end end)
  f:SetScript("OnHide", function(s) for _, ag in ipairs(s.anims) do ag:Stop() end end)
  f:Hide()
  self.spark = f
  self:SizeSparkle()
  return f
end

function M:SizeSparkle()
  local f = self.spark
  if not f then return end
  local s = self:Spark().sparkSize
  f:SetSize(s, s)
  f:SetAlpha(self:Spark().sparkBright / 100)
  f.halo:SetSize(s, s); f.rays:SetSize(s * 1.25, s * 1.25); f.core:SetSize(s * 0.62, s * 0.62)
  for i, g in ipairs(GLINTS) do
    local t = f.glints[i]
    t:SetSize(s * g[3], s * g[3])
    t:ClearAllPoints(); t:SetPoint("CENTER", g[1] * s / 2, g[2] * s / 2)
    t.drift:SetOffset(0, s * 0.12)
  end
  if self.sparkOn then self:HangSparkle(self.sparkOn) end
end

---------------------------------------------------------------------------
-- Showing it
---------------------------------------------------------------------------
function M:HangSparkle(on) -- on: a nameplate, or UIParent for the test
  local f = self:BuildSparkle()
  if f:GetParent() ~= on then f:SetParent(on) end
  f:ClearAllPoints()
  f:SetPoint("CENTER", on, "CENTER", 0, on == UIParent and 0 or self:Spark().sparkHeight)
  self.sparkOn = on
  f:Show()
end
function M:DropSparkle()
  if not self.sparkOn then return end
  self.sparkOn = nil
  -- off the nameplate: the game hands those on to other things
  self.spark:Hide(); self.spark:SetParent(UIParent); self.spark:ClearAllPoints()
end

local function Plate(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
  local ok, p = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  return ok and p or nil
end

function M:SparkleOn()
  if not (self:Spark().sparkHerbs or self:Spark().sparkOre) then return false end
  for _, n in ipairs(RIVALS) do if R.AddOnOn(n) then return false, n end end
  return true
end

-- Did the game pick a person (or something it won't name)? A corpse can't be buffed.
local function Someone(picked)
  local guid = UnitGUID("softinteract")
  if IsSecret(guid) then return true end
  if guid == nil then guid = picked end
  if IsSecret(guid) then return true end
  if type(guid) ~= "string" or guid == "" or guid:find("^GameObject") then return false end
  local dead = UnitIsDead("softinteract")
  return IsSecret(dead) or not dead
end

-- May the game look for nodes now? If not, why not
function M:Looking()
  if self.sparkFight then return false, "you're in a fight" end
  if self.sparkAside then return false, "someone was near" end
  local rest = IsResting and IsResting()
  if not IsSecret(rest) and rest then return false, "you're resting" end
  return true
end

local LOOK_AGAIN = 5 -- seconds, and only once you've moved
function M:StepAside()
  self.sparkAside = (self.sparkAsides or 0) + 1
  self.sparkAsides = self.sparkAside
  self.sparkMoved, self.sparkOnMove = self.sparkMoving, nil
  lastGUID = nil
  self:ApplySparkle()
  self:AgainSoon()
end
function M:AgainSoon()
  local n = self.sparkAside
  R:After(LOOK_AGAIN, function()
    if not n or n ~= M.sparkAside then return end
    if not M.sparkMoved then M.sparkOnMove = true; return end -- standing by them: wait until you walk
    M.sparkAside = nil
    M:ApplySparkle()
  end)
end

function M:LookNear()
  if self.sparkTest then return end
  self.sparkWait = nil
  local kind = self:SparkleOn() and self:Looking() and self:Near()
  if not (kind and self:Spark()[kind == "herb" and "sparkHerbs" or "sparkOre"]) then return self:DropSparkle() end
  local plate = Plate("softinteract")
  if plate then self:HangSparkle(plate) else self:DropSparkle(); self.sparkWait = true end -- its nameplate is on the way
end

---------------------------------------------------------------------------
-- The game settings: ours while it's on, yours otherwise (Core/Game.lua)
---------------------------------------------------------------------------
function M:ApplySparkle()
  if self:SparkleOn() and self:Looking() then R.Game:Hold("sparkle", GAME, ATLEAST) else R.Game:Release("sparkle") end
  if not InCombatLockdown() then self:LookNear() end
end

function M:SparkleChanged()
  self:ApplySparkle()
  local _, rival = self:SparkleOn()
  if rival then R:Print("the sparkle waits while " .. rival .. " is on: both change the same game settings. Turn " .. rival .. " off in the game's AddOns list, then reload.")
  elseif InCombatLockdown() then R:Print("the sparkle changes when this fight ends.") end
end

function M:TestSparkle()
  self.sparkTest = true
  self:HangSparkle(UIParent)
  self.sparkTests = (self.sparkTests or 0) + 1
  local n = self.sparkTests
  R:After(15, function()
    if n ~= M.sparkTests then return end
    M.sparkTest = nil; M:DropSparkle(); M:LookNear()
  end)
end

-- /rozza sparklecheck: stand by a node
function M:WhySparkle()
  local on, rival = self:SparkleOn()
  R:Print("sparkle: " .. (on and "on" or rival and "waiting, " .. rival .. " is on" or "off")
    .. "  |  herbs " .. (self:Spark().sparkHerbs and "yes" or "no") .. ", ore " .. (self:Spark().sparkOre and "yes" or "no"))
  local looking, why = self:Looking()
  if on and not looking then R:Print("paused, because " .. why .. ": it starts again by itself") end
  local own = R.db.gameWas and R.db.gameWas.SoftTargetInteract or (not (on and looking) and R.Game.Read("SoftTargetInteract"))
  if own == "3" or own == "2" then R:Print("your own Enable Interact Key is on (Options > Controls): with it, heals and buffs can go to people near you") end
  local kind, id, name = self:Near()
  R:Print("the game's pick: " .. (id and ((name or "name hidden") .. ", object " .. id .. ", " .. (kind or "not a herb or ore I know")) or "nothing, or not an object"))
  local ok, locked = pcall(function() return C_NamePlate.GetNamePlateForUnit("softinteract", true) end)
  R:Print("nameplate: " .. (Plate("softinteract") and "yes" or ok and locked and "there, but closed to addons" or "none") .. "  |  showing: " .. (self.sparkOn and "yes" or "no"))
  local s = {}
  for k, v in pairs(GAME) do
    local now = R.Game.Read(k)
    if not (now and R.Game.Enough(now, v, ATLEAST[k])) then s[#s + 1] = k .. " " .. (now or "missing") .. " (want " .. v .. ")" end
  end
  table.sort(s)
  R:Print("game settings: " .. (#s == 0 and "all set" or table.concat(s, ", ")))
  local o = {}
  for _, k in ipairs({ "nameplateShowAll", "nameplateMaxDistance", "nameplateGameObjectMaxDistance", "SoftTargetNameplateSize" }) do o[#o + 1] = k .. " " .. (R.Game.Read(k) or "missing") end
  R:Print("yours: " .. table.concat(o, ", "))
end

---------------------------------------------------------------------------
-- Options and enabling
---------------------------------------------------------------------------
function M:BuildSparkleOptions(outer)
  local scroll, page = W.Page(outer)
  local L = W.Cards(page, { db = function() return M:Spark() end })
  L.head("Sparkle", "A golden sparkle on the herb or ore you're near, one at a time and only when you're fairly close. These options are for this character only.")
  L.toggle(L.card("Herbs", "Sparkle on herbs."), "sparkHerbs", function() M:SparkleChanged() end)
  L.toggle(L.card("Ore", "Sparkle on ore veins and deposits."), "sparkOre", function() M:SparkleChanged() end)
  L.caps("Look")
  local function slider(label, text, key, min, max, step, unit)
    W.Slider(L.card(label, text, 240), function() return M:Spark()[key] end, function(v) M:Spark()[key] = v; M:SizeSparkle() end,
      min, max, step, function(v) return v .. unit end):SetPoint("RIGHT", -12, 0)
  end
  slider("Size", "How big it is on screen.", "sparkSize", 60, 320, 10, "")
  slider("Brightness", "Turn it down if it's too much.", "sparkBright", 20, 100, 5, "%")
  slider("Height", "Move it up or down if it isn't on the plant.", "sparkHeight", -200, 100, 5, "")
  W.Button(L.card("Test", "Shows it in the middle of the screen for 15 seconds."), "Test", "primary", function() M:TestSparkle() end, 80):SetPoint("RIGHT", -12, 0)
  L.caps("Good to know")
  L.card("Game settings", "This turns on the game's Interact Key targeting. Your own settings come back when you turn it off or log out.", 12)
  L.card("Pauses by itself", "Near people, in fights and where you rest. Otherwise the game can give them your heals and buffs.", 12)
  scroll:SetContentHeight(-L.y + 40)
end

function M:EnableSparkle()
  R:On("PLAYER_SOFT_INTERACT_CHANGED", function(...)
    -- (old, new); the new one is nothing when you walk away
    local picked = select(select("#", ...) >= 2 and 2 or 1, ...)
    lastGUID = Plain(picked)
    if M:SparkleOn() and M:Looking() and Someone(picked) then M:StepAside() else M:LookNear() end
  end)
  R:On("PLAYER_STARTED_MOVING", function()
    M.sparkMoving, M.sparkMoved = true, true
    if M.sparkOnMove then M.sparkOnMove = nil; M:AgainSoon() end
  end)
  R:On("PLAYER_STOPPED_MOVING", function() M.sparkMoving = false end)
  R:On("PLAYER_UPDATE_RESTING", function() M:ApplySparkle() end)
  -- (this comes just before the game locks its settings for the fight)
  R:On("PLAYER_REGEN_DISABLED", function() M.sparkFight = true; M:ApplySparkle(); M:LookNear() end)
  R:On("NAME_PLATE_UNIT_ADDED", function() if M.sparkWait then M:LookNear() end end)
  R:On("NAME_PLATE_UNIT_REMOVED", function(unit)
    if M.sparkOn and not M.sparkTest and Plate(unit) == M.sparkOn then M:DropSparkle(); M.sparkWait = true end
  end)
  R:On("PLAYER_REGEN_ENABLED", function() M.sparkFight = false; M:ApplySparkle() end)
  R:On("PLAYER_ENTERING_WORLD", function() lastGUID, M.sparkAside, M.sparkOnMove, M.sparkMoving = nil, nil, nil, false; M.sparkFight = InCombatLockdown() and true or false; R:After(1, function() M:ApplySparkle() end) end)
  local on, rival = self:SparkleOn()
  if not on and rival then self:SparkleChanged() end
end
