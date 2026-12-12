-- Procs: mage. Buff names and spell IDs are the usual ones; if one doesn't
-- show on Forever, /rozza proccheck with the proc up lists your buffs so the
-- right name can go in here.
local _, R = ...
local M = R.modules.procs

M:Class("MAGE", {
  name = "Mage",
  procs = {
    { key = "clearcasting", label = "Clearcasting",
      desc = "Arcane Concentration: your next spell costs no mana.",
      auras = { "Clearcasting" }, ids = { 12536 } },
    { key = "hotstreak", label = "Hot Streak",
      desc = "Two fire crits in a row: your next Pyroblast is instant.",
      auras = { "Hot Streak" }, ids = { 48108 }, glow = { "Pyroblast" } },
    -- no glow link: Ice Lance also lights up on anything frozen by Frost Nova
    { key = "fof", label = "Fingers of Frost",
      desc = "Your next spells treat the target as frozen (Ice Lance, Deep Freeze).",
      auras = { "Fingers of Frost" }, ids = { 44544, 74396 } },
    { key = "brainfreeze", label = "Brain Freeze",
      desc = "Your next Fireball or Frostfire Bolt is instant and costs no mana.",
      auras = { "Fireball!", "Brain Freeze" }, ids = { 57761 }, glow = { "Frostfire Bolt" } },
    { key = "barrage", label = "Missile Barrage",
      desc = "Your next Arcane Missiles is instant and fires faster.",
      auras = { "Missile Barrage", "Arcane Missiles!" }, ids = { 44401, 79683 }, glow = { "Arcane Missiles" } },
  },
})
