-- Procs: paladin. Names from guides to Forever's reworked talents; not
-- checked in game yet. /rozza proccheck with a proc up lists your buffs.
-- (The Righteous Fury reminder is in Buffs, not here.)
local _, R = ...
local M = R.modules.procs

M:Class("PALADIN", {
  name = "Paladin",
  procs = {
    { key = "vigil", label = "Light's Vigil",
      desc = "Your next Holy Shock has no cooldown and heals your party.",
      auras = { "Light's Vigil" }, glow = { "Holy Shock" }, art = "holy", side = "right" },
    { key = "exorcism", label = "Exorcism",
      desc = "The game lit up Exorcism (Art of War style procs, if Forever has one).",
      glow = { "Exorcism" }, art = "holy", side = "left" },
  },
  minis = {
    { key = "ironcreed", label = "Iron Creed", spot = "left", startOff = true,
      desc = "The short damage cut from Iron Creed (Protection, with Righteous Fury).",
      auras = { "Iron Creed" } },
  },
  counters = {
    { key = "unsealed", label = "Unsealed Wrath",
      desc = "Pips for stored seal stacks; switch seals at three.",
      auras = { "Unsealed Wrath" }, max = 3, color = { 1, 0.85, 0.4 } },
    { key = "vengeance", label = "Vengeance",
      desc = "Pips for your Vengeance stacks.",
      auras = { "Vengeance" }, max = 5, color = { 1, 0.75, 0.3 } },
  },
})
