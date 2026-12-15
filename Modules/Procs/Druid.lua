-- Procs: druid. Names are the usual ones plus Forever's reworked talents
-- from guides; not checked in game yet. /rozza proccheck lists your buffs.
local _, R = ...
local M = R.modules.procs

M:Class("DRUID", {
  name = "Druid",
  procs = {
    { key = "clearcasting", label = "Clearcasting",
      desc = "Omen of Clarity: your next spell or ability costs nothing.",
      auras = { "Clearcasting" }, ids = { 16870 }, art = "clearcast", side = "right",
      free = { "Wrath", "Starfire", "Healing Touch" }, freeAll = true },
    -- Forever: Wrath speeds up your next Starfires, up to 4 charges
    { key = "eclipse", label = "Eclipse",
      desc = "Your next Starfires cast faster.",
      auras = { "Eclipse", "Eclipse (Lunar)", "Eclipse (Solar)" }, glow = { "Starfire" },
      art = "arcane", side = "left", charges = 4 },
  },
  minis = {
    { key = "naturesgrace", label = "Nature's Grace", spot = "left",
      desc = "A spell crit: your next spell casts faster.",
      auras = { "Nature's Grace" } },
  },
})
