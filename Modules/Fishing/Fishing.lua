-- Fishing: with a fishing pole in hand, the space bar casts, and once the line
-- is out it reels in.
--
-- Both are the game's own actions on a key press of yours: space is bound to the
-- Fishing spell, and while the bobber is out to the game's Interact key, which
-- picks the bobber. Addons can't see a bite, so when to press is up to you.
-- Space is only taken while you could fish: moving, mounted, swimming or in a
-- fight it jumps as ever, and putting the pole away gives it back.
local _, R = ...
local IsSecret = R.IsSecret

local M = R:NewModule("fishing", {
  name = "Fishing",
  icon = "fishing",
  order = 47,
  desc = "With a fishing pole equipped, space casts and space reels in. Your catch goes straight to your bags.",
  replaces = "ForeverFishing (casting)",
})

local KEY = "SPACE"
local SPELLS = { 7620, 131474, 131476 } -- the skill, and what the game calls casting it
local WEAPON, POLE = 2, 20
-- while the pole is out: the Interact key works without a gamepad and finds the
-- bobber where it lands, and the catch is looted for you
local GAME = { SoftTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "30", autoLootDefault = "1" }
local ATLEAST = { SoftTargetInteractArc = true, SoftTargetInteractRange = true }

function M.PoleEquipped()
  local id = GetInventoryItemID("player", 16)
  if not id or IsSecret(id) then return false end
  local _, _, _, _, _, class, sub = (C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant)(id)
  return class == WEAPON and sub == POLE
end

function M:Spell()
  for _, id in ipairs(SPELLS) do
    local name = R.modules.buffs.SpellInfo(id)
    if type(name) == "string" and not IsSecret(name) then return name end
  end
end

local function Is(fn, ...)
  if not fn then return false end
  local v = fn(...)
  return not IsSecret(v) and v and true or false
end

-- What space should do now: "cast", "reel", or nil for its normal job
function M:Want()
  if self.fight or not self.pole or self.moving then return nil end
  if Is(IsMounted) or Is(IsSwimming) or Is(UnitOnTaxi, "player") or Is(UnitIsDeadOrGhost, "player") then return nil end
  return self.out and "reel" or "cast"
end

function M:Update()
  if InCombatLockdown() then return end -- keys can't change in a fight: again when it ends
  local want = self:Want()
  local spell = want == "cast" and self:Spell()
  if want == "cast" and not spell then want = nil end
  if want == self.bound then return end
  ClearOverrideBindings(self.owner)
  if want == "cast" then SetOverrideBindingSpell(self.owner, true, KEY, spell)
  elseif want == "reel" then SetOverrideBinding(self.owner, true, KEY, "INTERACTTARGET") end
  self.bound = want
end

function M:LookPole()
  local pole = self.PoleEquipped()
  if pole ~= self.pole then
    self.pole = pole
    if pole then
      R.Game:Hold("fishing", GAME, ATLEAST)
      if not self.told then self.told = true; R:Print("fishing pole out: space casts, space again reels in. It still jumps while you're moving.") end
    else
      self.out = false
      R.Game:Release("fishing")
    end
  end
  self:Update()
end

-- Is this channel the fishing line? One the game hides counts while the pole is out
function M:IsFishing(id)
  if id == nil or IsSecret(id) then return true end
  for _, s in ipairs(SPELLS) do if id == s then return true end end
  local name = R.modules.buffs.SpellInfo(id) -- the higher ranks have their own numbers
  return name ~= nil and not IsSecret(name) and name == self:Spell()
end

-- /rozza fishcheck
function M:Why()
  R:Print("fishing: pole " .. (self.PoleEquipped() and "yes" or "no") .. ", spell " .. tostring(self:Spell() or "not found")
    .. ", line out " .. (self.out and "yes" or "no") .. ", space is " .. (self.bound == "cast" and "casting" or self.bound == "reel" and "reeling in" or "normal"))
  local what = GetBindingAction and GetBindingAction(KEY, true)
  R:Print("the game says space does: " .. tostring(what ~= "" and what or "nothing"))
  local guid = UnitGUID("softinteract")
  R:Print("the game's Interact pick: " .. (guid and (IsSecret(guid) and "hidden" or tostring(guid)) or "nothing"))
  local s = {}
  for k, v in pairs(GAME) do s[#s + 1] = k .. " " .. (R.Game.Read(k) or "missing") .. " (want " .. v .. ")" end
  table.sort(s)
  R:Print(table.concat(s, ", "))
end

function M:OnEnable()
  self.owner = CreateFrame("Frame")
  local function look() M:LookPole() end
  local function update() M:Update() end
  R:On("PLAYER_ENTERING_WORLD", function() M.out, M.moving = false, false; look() end)
  R:On("PLAYER_EQUIPMENT_CHANGED", look)
  R:On("PLAYER_MOUNT_DISPLAY_CHANGED", update)
  R:On("PLAYER_DEAD", update); R:On("PLAYER_ALIVE", update); R:On("PLAYER_UNGHOST", update)
  R:On("PLAYER_STARTED_MOVING", function() M.moving = true; if M.pole then update() end end)
  R:On("PLAYER_STOPPED_MOVING", function() M.moving = false; if M.pole then update() end end)
  R:OnUnit("player", "UNIT_SPELLCAST_CHANNEL_START", function(_, _, id)
    if M.pole and M:IsFishing(id) then M.out = true; update() end
  end)
  R:OnUnit("player", "UNIT_SPELLCAST_CHANNEL_STOP", function() if M.out then M.out = false; update() end end)
  -- this comes just before the game locks keys for the fight: space must jump in it
  R:On("PLAYER_REGEN_DISABLED", function() M.fight = true; update() end)
  R:On("PLAYER_REGEN_ENABLED", function() M.fight = false; look() end)
  look()
  R:Overlaps({ "ForeverFishing" }, "ROZZAui's Fishing module also takes the space bar with a pole out. Turn one of them off.")
end
