-- Procs: mage. Buff names and spell IDs are the usual ones; if one doesn't
-- show on Forever, /rozza proccheck with the proc up lists your buffs so the
-- right name can go in here.
-- art/side: which bracket texture (Media/Procs) and which side it lives on.
-- Each spec's main proc is on the left, Clearcasting / Brain Freeze on the right.
local _, R = ...
local M = R.modules.procs

M:Class("MAGE", {
  name = "Mage",
  procs = {
    { key = "clearcasting", label = "Clearcasting",
      desc = "Arcane Concentration: your next spell costs no mana.",
      auras = { "Clearcasting" }, ids = { 12536 }, art = "clearcast", side = "right",
      -- in combat buffs are hidden: seen by these turning free instead
      -- dur: 15s on Forever (Wowhead, as noted by MageProcs), for the timer when the buff can't be read
      free = { "Arcane Blast", "Fireball", "Frostbolt" }, freeAll = true, dur = 15 },
    -- Forever's version is Heating Up: up to 3 stacks, each makes Pyroblast faster
    { key = "hotstreak", label = "Heating Up",
      desc = "Fire crits: your next Pyroblast casts faster, up to 3 stacks (Hot Streak elsewhere).",
      auras = { "Heating Up", "Hot Streak" }, ids = { 48108 }, glow = { "Pyroblast" }, art = "fire", side = "left", charges = 3,
      -- in combat: Pyroblast casting faster than usual next to Fireball, a quarter per stack
      fast = { "Pyroblast", "Fireball", 0.25 } },
    -- no glow link: Ice Lance also lights up on anything frozen by Frost Nova
    { key = "fof", label = "Fingers of Frost",
      desc = "Your next spells treat the target as frozen (Ice Lance, Deep Freeze).",
      auras = { "Fingers of Frost" }, ids = { 44544, 74396 }, art = "frost", side = "left", charges = 2 },
    { key = "brainfreeze", label = "Brain Freeze",
      desc = "Your next Fireball or Frostfire Bolt is instant and costs no mana.",
      auras = { "Fireball!", "Brain Freeze" }, ids = { 57761 }, glow = { "Frostfire Bolt" }, art = "brainfreeze", side = "right",
      free = { "Frostfire Bolt" }, freeUnless = "clearcasting" },
    -- 400589 is Forever's Missile Barrage (proccheck 2026-12-15); the others are the usual ones
    { key = "barrage", label = "Missile Barrage",
      desc = "Your next Arcane Missiles is instant and fires faster.",
      auras = { "Missile Barrage", "Arcane Missiles!" }, ids = { 400589, 44401, 79683 }, glow = { "Arcane Missiles" }, art = "arcane", side = "left",
      free = { "Arcane Missiles" }, freeUnless = "clearcasting", dur = 15 },
  },
  -- small reminders above a bracket. The Quickening buff name is a guess
  -- (not "Imbue Quickening": that may be the weapon imbue itself, up all
  -- the time); /rozza proccheck with it up lists the real name to put here.
  minis = {
    { key = "quickening", label = "Quickening", spot = "right",
      desc = "The proc from Scroll of Imbue Quickening: a small icon above the right bracket while it lasts.",
      auras = { "Quickening", "Quickened" } },
  },
  -- pips over your head; Arcane Blast is a debuff on you that stacks per cast
  counters = {
    { key = "abstacks", label = "Arcane Blast",
      desc = "Pips over your head for your Arcane Blast stacks. All four lit: it pulses.",
      auras = { "Arcane Blast" }, ids = { 400573, 36032 }, -- 400573: Forever's (proctrace 2026-12-15)
      max = 4, color = { 0.37, 0.9, 1 },
      -- in combat the stacks are hidden: count casts instead (corrected by the next real read)
      cast = "Arcane Blast", resetOn = { "Arcane Missiles", "Arcane Barrage" },
      -- better: each stack adds Arcane Blast's base cost (190/285/380 in Myles's trace), readable in combat;
      -- the debuff lasts 18s from the first stack on Forever
      costStacks = { "Arcane Blast", "Frostbolt", 1 }, dur = 18, timeFrom = "first" },
  },
})
