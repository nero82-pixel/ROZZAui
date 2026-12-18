-- Procs: warlock. Names are the usual ones plus Forever's reworked talents
-- from guides; not checked in game yet. /rozza proccheck lists your buffs.
local _, R = ...
local M = R.modules.procs

M:Class("WARLOCK", {
  name = "Warlock",
  procs = {
    { key = "nightfall", label = "Shadow Trance",
      desc = "Nightfall: your next Shadow Bolt is instant.",
      auras = { "Shadow Trance" }, ids = { 17941 }, glow = { "Shadow Bolt" }, art = "shadow", side = "left" },
    { key = "decimation", label = "Decimation",
      desc = "Target under 35%: Soul Fire is faster and needs no Soul Shard.",
      auras = { "Decimation" }, glow = { "Soul Fire" }, art = "fire", side = "right" },
    { key = "backlash", label = "Backlash",
      desc = "You were hit: your next Shadow Bolt or Incinerate is instant.",
      auras = { "Backlash" }, art = "fire", side = "top" },
  },
  -- health and mana globes (Vitals.lua)
  Options = function(m, card, caps, toggle) m:BuildVitalsOptions(card, caps, toggle) end,
  Enable = function(m) m:EnableVitals() end,
})
