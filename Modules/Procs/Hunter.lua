-- Procs: hunter. Names are the usual ones plus Forever's reworked talents
-- from guides; not checked in game yet. /rozza proccheck lists your buffs.
local _, R = ...
local M = R.modules.procs

M:Class("HUNTER", {
  name = "Hunter",
  procs = {
    { key = "rapidkill", label = "Rapid Killing",
      desc = "You got a kill: your next shot hits harder.",
      auras = { "Rapid Killing" }, art = "steel", side = "left" },
    { key = "quickshots", label = "Quick Shots",
      desc = "Faster ranged attacks from Aspect of the Hawk (Deadly Aspects on Forever).",
      auras = { "Quick Shots", "Deadly Aspects" }, art = "nature", side = "right" },
  },
  counters = {
    { key = "sniper", label = "Sniper Shot",
      desc = "Pips for the longer-range shots left from Sniper Shot.",
      auras = { "Sniper Shot" }, max = 3, color = { 0.55, 1, 0.45 } },
  },
})
