-- Procs: rogue. Names are the usual ones plus Forever's reworked talents
-- from guides; not checked in game yet. /rozza proccheck lists your buffs.
-- Riposte and Cutthroat's Ambush show from the game's spell glow.
local _, R = ...
local M = R.modules.procs

M:Class("ROGUE", {
  name = "Rogue",
  procs = {
    { key = "cutthroat", label = "Cutthroat",
      desc = "Ambush usable out of stealth.",
      auras = { "Cutthroat" }, glow = { "Ambush" }, art = "shadow", side = "right" },
    { key = "remorseless", label = "Remorseless",
      desc = "You got a kill: your next attack is more likely to crit.",
      auras = { "Remorseless", "Remorseless Attacks" }, art = "steel", side = "left" },
    { key = "riposte", label = "Riposte",
      desc = "You parried: Riposte is usable.",
      glow = { "Riposte" }, art = "steel", side = "left" },
  },
  minis = {
    { key = "venom", label = "Venom", spot = "right",
      desc = "Stronger poisons for a few seconds after Shank.",
      auras = { "Venom" } },
    { key = "poised", label = "Poised", spot = "left", startOff = true,
      desc = "Full energy out of combat: your opener costs less.",
      auras = { "Poised" } },
  },
})
