-- Fishing: with a fishing pole in hand, the space bar casts, and once the line
-- is out it reels in.
--
-- Both are the game's own actions on a key press of yours: space is bound to the
-- Fishing spell, and while the bobber is out to the game's Interact key, which
-- picks the bobber. Addons can't see a bite, so when to press is up to you.
-- Space is only taken while you could fish: moving, mounted, swimming or in a
-- fight it jumps as ever, and putting the pole away gives it back.
--
-- Sound: from your first cast the rest goes quiet and the splash gets loud, until
-- you stop fishing. The game has no volume for the splash alone: it's a sound
-- effect, so other effects nearby get louder with it.
local _, R = ...
local W = R.W
local IsSecret = R.IsSecret

local M = R:NewModule("fishing", {
  name = "Fishing",
  icon = "fishing",
  order = 47,
  desc = "With a fishing pole equipped, space casts and space reels in. Your catch goes straight to your bags.",
  replaces = "ForeverFishing (casting)",
  defaults = { quiet = true, splash = 100 },
})

local KEY = "SPACE"
local SPELLS = { 7620, 131474, 131476 } -- the skill, and what the game calls casting it
local WEAPON, POLE = 2, 20
-- while the pole is out: the Interact key works without a gamepad and finds the
-- bobber where it lands, and the catch is looted for you
local GAME = { SoftTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "30", autoLootDefault = "1" }
local ATLEAST = { SoftTargetInteractArc = true, SoftTargetInteractRange = true }

-- off while you fish. Volumes, not the on/off switches: music picks up where it was
local HUSH = { Sound_MusicVolume = "0", Sound_AmbienceVolume = "0", Sound_DialogVolume = "0",
  Sound_EnableEmoteSounds = "0", Sound_EnablePetSounds = "0", FootstepSounds = "0" }
local LINGER = 10 -- seconds after the line comes in before it's over: time for the next cast

-- Turn the sound for fishing on or off
function M:Sound(on)
  self.soundRun = (self.soundRun or 0) + 1 -- (an "off" still waiting is out of date)
  on = on and self.db.quiet and not self.fight or false
  if not on and not self.loud then return end
  self.loud = on
  if not on then return R.Game:Release("fishing sound") end
  local v = { Sound_EnableSFX = "1", Sound_SFXVolume = string.format("%g", self.db.splash / 100) }
  for k, x in pairs(HUSH) do v[k] = x end
  R.Game:Hold("fishing sound", v)
end

function M:SoundSoon() -- the line is in: off, unless you cast again
  if not self.loud then return end
  self.soundRun = (self.soundRun or 0) + 1
  local n = self.soundRun
  R:After(LINGER, function() if n == M.soundRun and not M.out then M:Sound(false) end end)
end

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
      self:Sound(false)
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
  R:Print("sound: " .. (self.loud and "set for fishing" or "yours") .. ", effects " .. (R.Game.Read("Sound_SFXVolume") or "?") .. ", main volume " .. (R.Game.Read("Sound_MasterVolume") or "?"))
end

function M:BuildPage(outer)
  local scroll, page = W.Page(outer)
  local L = W.Cards(page, { db = function() return M.db end })
  local function again() if M.loud then M:Sound(true) end end -- hear it straight away
  L.head("Fishing", "With a fishing pole equipped, space casts, and space again reels in. Space still jumps while you're moving, mounted, swimming or in a fight.")
  L.caps("Sound")
  L.toggle(L.card("Hear the splash", "While you fish, music, ambience and voices go quiet and the splash gets louder."), "quiet", function()
    if M.db.quiet then M:Sound(M.out) else M:Sound(false) end
  end)
  W.Slider(L.card("Splash volume", "How loud sound effects go while you fish. Your main volume still counts.", 240),
    function() return M.db.splash end, function(v) M.db.splash = v; again() end, 10, 100, 5, function(v) return v .. "%" end):SetPoint("RIGHT", -12, 0)
  L.caps("Good to know")
  L.card("Other sound effects", "The game has no volume for the splash alone, so fights and spells near you get louder too.", 12)
  L.card("Your settings", "Your own volumes come back 10 seconds after you last reel in, when a fight starts, or when the pole goes away.", 12)
  scroll:SetContentHeight(-L.y + 40)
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
    if M.pole and M:IsFishing(id) then M.out = true; update(); M:Sound(true) end
  end)
  R:OnUnit("player", "UNIT_SPELLCAST_CHANNEL_STOP", function() if M.out then M.out = false; update(); M:SoundSoon() end end)
  -- this comes just before the game locks keys for the fight: space must jump in it
  -- and you want to hear it
  R:On("PLAYER_REGEN_DISABLED", function() M.fight = true; update(); M:Sound(false) end)
  R:On("PLAYER_REGEN_ENABLED", function() M.fight = false; look() end)
  look()
  R:Overlaps({ "ForeverFishing" }, "ROZZAui's Fishing module also takes the space bar with a pole out. Turn one of them off.")
end
