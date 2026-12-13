-- Procs: warrior. Names are the usual ones (plus Forever's reworked talents
-- from guides); not checked in game yet. /rozza proccheck with a proc up lists
-- your buffs so the right name can go in here.
-- Overpower and Revenge have no buff: they show from the game's spell glow.
local _, R = ...
local M = R.modules.procs

M:Class("WARRIOR", {
  name = "Warrior",
  procs = {
    { key = "overpower", label = "Overpower",
      desc = "Your target dodged: Overpower is usable.",
      glow = { "Overpower" }, art = "rage", side = "left" },
    { key = "revenge", label = "Revenge",
      desc = "You blocked, dodged or parried: Revenge is usable.",
      glow = { "Revenge" }, art = "steel", side = "right" },
    { key = "victory", label = "Victory Rush",
      desc = "You got a killing blow: Victory Rush is usable.",
      auras = { "Victorious" }, glow = { "Victory Rush" }, art = "rage", side = "right" },
  },
  minis = {
    { key = "enrage", label = "Enrage", spot = "left",
      desc = "More physical damage after you take a hit.",
      auras = { "Enrage", "Enraged" } },
    { key = "flurry", label = "Flurry", spot = "right", startOff = true,
      desc = "Faster swings after a crit. Up most of the time for Fury, so it starts off.",
      auras = { "Flurry" } },
  },
  counters = {
    { key = "reckless", label = "Reckless Swings",
      desc = "Pips for the swings left on Reckless Swings.",
      auras = { "Reckless Swings" }, max = 4, color = { 1, 0.35, 0.25 } },
  },
})
