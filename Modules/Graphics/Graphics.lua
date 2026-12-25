-- Graphics: more grass, further away, and a longer view than the game's own
-- sliders give. Off until you turn it on.
--
-- Everything here is one of the game's own settings, borrowed through R.Game:
-- what you had is saved first and comes back at logout, when the module is turned
-- off, and while it rests (dungeons, or while Forever Graphics Enhancer is on).
-- Nothing changes in a fight; what you pick then is done when it ends.
local _, R = ...
local T, W = R.T, R.W

local M = R:NewModule("graphics", {
  name = "Graphics",
  icon = "graphics",
  order = 95,
  defaultOff = true,
  desc = "More grass, longer views and fuller weather than the game's own sliders go. Costs frame rate.",
  replaces = "Forever Graphics Enhancer",
  defaults = { grass = 160, reach = 320, ground = 700, hills = 8000, objects = 200, small = 86, buildings = 400,
    sun = 2, weather = 3, ripples = 2, rest = true, fps = true },
})

local RIVAL = "ForeverGraphicsEnhanced"
local INSTANCES = { party = true, raid = true, pvp = true, arena = true, scenario = true }

-- From light to heavy. "Far" is the mix the module starts with.
M.PRESETS = {
  { name = "Light", grass = 64, reach = 120, ground = 400, hills = 1500, objects = 100, small = 85, buildings = 300, sun = 1, weather = 1, ripples = 1 },
  { name = "Balanced", grass = 112, reach = 200, ground = 550, hills = 4000, objects = 150, small = 85, buildings = 350, sun = 1, weather = 2, ripples = 2 },
  { name = "Far", grass = 160, reach = 320, ground = 700, hills = 8000, objects = 200, small = 86, buildings = 400, sun = 2, weather = 3, ripples = 2 },
  { name = "Everything", grass = 256, reach = 500, ground = 1000, hills = 8000, objects = 400, small = 95, buildings = 1200, sun = 2, weather = 3, ripples = 2 },
}

-- The game's settings for what's picked
function M:Values()
  local d = self.db
  local v = {
    groundEffectDensity = d.grass,
    groundEffectDist = d.reach,
    groundEffectFade = math.floor(d.reach * 0.78 + 0.5), -- grass thins out over the last fifth
    terrainLodDist = d.ground,
    horizonStart = d.hills,
    lodObjectFadeScale = d.objects,
    lodObjectCullSize = 100 - d.small, -- hides what's smaller than this
    wmoLodDist = d.buildings,
    sunshafts = d.sun, weatherDensity = d.weather, rippleDetail = d.ripples,
  }
  for k, x in pairs(v) do v[k] = string.format("%d", x) end
  return v
end

-- Why it's resting, or nil
function M:Resting()
  if R.AddOnOn(RIVAL) then return "addon" end
  if self.db.rest then
    local inside, kind = IsInInstance()
    if inside and INSTANCES[kind] then return "instance" end
  end
end

function M:Apply()
  if self:Resting() then R.Game:Release("graphics") else R.Game:Hold("graphics", self:Values()) end
end
-- Dragging a slider: once, when it has settled (the ground is drawn anew each time)
function M:Changed()
  self.run = (self.run or 0) + 1
  local n = self.run
  R:After(0.4, function() if n == M.run then M:Apply() end end)
end

function M:Preset(p)
  for k, v in pairs(p) do if k ~= "name" then self.db[k] = v end end
  self:Changed()
end
function M:IsPreset(p)
  for k, v in pairs(p) do if k ~= "name" and self.db[k] ~= v then return false end end
  return true
end

---------------------------------------------------------------------------
-- Frame rate
---------------------------------------------------------------------------
function M.FPS()
  local f = GetFramerate and GetFramerate()
  if type(f) ~= "number" or R.IsSecret(f) then return nil end
  return math.floor(f + 0.5)
end
local function Colour(f) return f >= 50 and "gain" or f >= 30 and "text" or "warn" end
function M:StripText()
  local f = self.db.fps and self.FPS()
  return f and (T.Hex(Colour(f), f) .. T.Hex("muted", " fps")) or false
end

-- The game's "Target FPS" lowers the graphics by itself while you're under it
function M:Target()
  if R.Game.Read("useTargetFPS") ~= "1" then return end
  local want, f = tonumber(R.Game.Read("targetFPS")), self.FPS()
  if want and f and f < want then return want end
end

function M:State()
  local why = self:Resting()
  if why == "addon" then return "warn", "Resting: Forever Graphics Enhancer is still on. Turn that addon off and /reload, and these settings take over." end
  if InCombatLockdown() then return "muted", "In a fight: anything you change here is done when it ends." end
  local want = self:Target()
  if want then return "warn", "The game's Target FPS is " .. string.format("%d", want) .. " and you're under it, so the game is lowering graphics by itself. Turn it off in Options > Graphics." end
  if why == "instance" then return "muted", "Resting: you're in a dungeon, raid or battleground, so the game's own settings are in use." end
  return "muted", "Your frame rate right now. Look the same way before and after a change to see what it costs."
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
function M:BuildPage(outer)
  local scroll, page = W.Page(outer)
  local L = W.Cards(page, { db = function() return M.db end })
  local sliders, buttons, all = {}, {}, nil
  L.head("Graphics", "The game's own settings, past where its sliders stop. Yours come back when you turn this module off.")

  local now = L.card("Frame rate", string.rep("Your frame rate right now. ", 9), 100)
  now.big = W.Text(now, "", 22, "text", "bold", "RIGHT"); now.big:SetPoint("RIGHT", -16, 0)
  local function tell()
    local f = M.FPS()
    now.big:SetText(f and T.Hex(Colour(f), f) or "-")
    local colour, words = M:State()
    now.desc:SetText(T.Hex(colour, words))
  end
  now:SetScript("OnUpdate", function(s, dt)
    s.wait = (s.wait or 0) - dt
    if s.wait <= 0 then s.wait = 0.5; tell() end
  end)
  tell()
  self.nowCard = now

  local pr = L.card("Start from", "Sets every slider below.", 420)
  local x = -12
  for i = #M.PRESETS, 1, -1 do
    local p = M.PRESETS[i]
    local b = W.Button(pr, p.name, "ghost", function() M:Preset(p); all() end, 94)
    b:SetPoint("RIGHT", x, 0); x = x - 100
    b.tick = W.Line(b, true, "gold"); b.tick:SetPoint("BOTTOMLEFT", 14, 4); b.tick:SetPoint("BOTTOMRIGHT", -14, 4)
    b.preset = p; buttons[i] = b
  end
  local function marks() for _, b in ipairs(buttons) do b.tick:SetShown(M:IsPreset(b.preset)) end end
  function all() for _, s in ipairs(sliders) do s.Refresh() end; marks() end
  self.pageButtons, self.pageSliders = buttons, sliders

  local function slide(label, text, key, min, max, step, fmt)
    local s = W.Slider(L.card(label, text, 240), function() return M.db[key] end, function(v) M.db[key] = v; marks(); M:Changed() end,
      min, max, step, fmt or function(v) return string.format("%d", v) end)
    s:SetPoint("RIGHT", -12, 0); s.key = key
    sliders[#sliders + 1] = s
  end
  local function names(...) local n = { ... }; return function(v) return n[math.floor(v + 0.5) + 1] or "?" end end

  L.caps("Grass")
  slide("How much", "Grass, flowers and stones on the ground.", "grass", 16, 256, 8)
  slide("How far", "How far from you it's still drawn.", "reach", 40, 500, 10)
  L.caps("View")
  slide("Ground detail", "How far the ground keeps its full shape. Often costs the most frames.", "ground", 0, 1000, 50)
  slide("Far hills", "Where the simple, distant version of the land begins.", "hills", 0, 8000, 500)
  slide("Objects", "How far trees, fences and rocks stay before they fade.", "objects", 50, 400, 10)
  slide("Small objects", "Higher keeps smaller things in sight far away.", "small", 0, 99, 1)
  slide("Buildings", "How far buildings keep their full detail.", "buildings", 0, 1200, 50)
  L.caps("Light and weather")
  slide("Sun shafts", "Rays of light through trees and mist.", "sun", 0, 2, 1, names("Off", "Low", "High"))
  slide("Rain and snow", "How thick it falls.", "weather", 0, 3, 1, names("Off", "Light", "Normal", "Heavy"))
  slide("Ripples", "Rings on the water as you move through it.", "ripples", 0, 2, 1, names("Off", "Low", "High"))
  L.caps("Options")
  L.toggle(L.card("Rest in dungeons, raids and battlegrounds", "The game's own settings there, for the frame rate."), "rest", function() M:Apply() end)
  L.toggle(L.card("Frame rate in the top bar", "Shows your FPS in the info strip while this module is on."), "fps", function() R.Strip:Update(true) end)
  marks()
  scroll:SetContentHeight(-L.y + 40)
end

-- /rozza gfxcheck
function M:Why()
  local why = self:Resting()
  R:Print("graphics: " .. (why == "addon" and "resting, Forever Graphics Enhancer is on" or why and "resting in here" or "in use") .. ", " .. tostring(self.FPS() or "?") .. " fps")
  local s, was = {}, R.db.gameWas or {}
  for k, v in pairs(self:Values()) do
    s[#s + 1] = k .. " " .. (R.Game.Read(k) or "missing") .. " (want " .. v .. (was[k] and (", yours " .. was[k]) or "") .. ")"
  end
  table.sort(s)
  for _, l in ipairs(s) do R:Print("  " .. l) end
end

function M:OnEnable()
  self.live = true
  R:On("PLAYER_ENTERING_WORLD", function() M:Apply() end)
  -- the game's own graphics sliders change these too: ours go back on top, and
  -- R.Game takes the new ones for yours
  local ours = self:Values()
  R:On("CVAR_UPDATE", function(name)
    if not ours[name] or M.looking then return end
    M.looking = true
    R:After(1, function()
      M.looking = false
      if R.Game:Moved(ours) then M:Apply() end
    end)
  end)
  if R:IsEnabled("infostrip") then
    R.Strip:AddSlot("fps", { order = 60, hold = true,
      text = function() return M:StripText() end,
      onClick = function() R.Hub:Open("graphics") end,
      tooltip = function(lines)
        table.insert(lines, "Frames a second. Click for the Graphics page.")
        return "Frame rate"
      end })
  end
  R:Overlaps({ RIVAL }, "ROZZAui's Graphics module rests until you turn it off.")
end
