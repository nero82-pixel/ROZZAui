-- Procs: shaman. Names are the usual ones plus Forever's reworked talents
-- from guides; not checked in game yet. /rozza proccheck lists your buffs.
local _, R = ...
local M = R.modules.procs

M:Class("SHAMAN", {
  name = "Shaman",
  procs = {
    { key = "clearcasting", label = "Clearcasting",
      desc = "Elemental Focus: your next damage spells cost less mana.",
      auras = { "Clearcasting" }, ids = { 16246 }, art = "clearcast", side = "right" },
    { key = "stormstrike", label = "Stormstrike",
      desc = "Your next Lightning Bolt, Chain Lightning or Earth Shock hits harder.",
      auras = { "Stormstrike" }, art = "nature", side = "left" },
    { key = "maelstrom5", label = "Maelstrom Weapon",
      desc = "Five stacks: Lightning Bolt is instant. Fewer stacks show as pips.",
      glow = { "Lightning Bolt" }, art = "arcane", side = "left" },
  },
  minis = {
    { key = "flurry", label = "Flurry", spot = "right", startOff = true,
      desc = "Faster swings after a crit. Up most of the time, so it starts off.",
      auras = { "Flurry" } },
  },
  counters = {
    { key = "maelstrom", label = "Maelstrom Weapon",
      desc = "Pips for Maelstrom Weapon stacks; each makes Lightning Bolt faster and cheaper.",
      auras = { "Maelstrom Weapon" }, max = 5, color = { 0.45, 0.8, 1 } },
  },
})
