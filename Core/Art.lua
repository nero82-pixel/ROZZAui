-- ROZZAui's look: dark leather, aged bronze, crimson enamel, blue gems. The
-- pictures are ours (dev/art/make_skin.py), two pixels to a UI unit.
--   W.Nine(parent, file, o)       a picture whose corners stay put while the middle stretches
--   W.Skin(frame, bg, border, a)  what a frame is made of, by the name of its background:
--       "bg"      a panel: leather in a bronze frame          (alpha: W.Alpha)
--       "plate"   a slim bar: leather in a thin bronze line
--       "raised"  a card: a dark tray in a thin bronze line
--       others    a flat fill in the theme's colour with a 1px line
--   W.IconFrame(frame)            leather and a small bronze frame round a spell or item icon
--   W.Window(frame, o)            a big window: rope frame, nameplate, crest, close button
local _, R = ...
local T = R.T
local W = {}
R.W = W

local SKIN = T.media .. "Skin\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"

-- texture size, picture size inside it (from the top left), corner sizes: left, right, top, bottom. Pixels
local ART = {
  small     = { 256, 256, 192, 192, 56, 56, 56, 56 },
  card      = { 128, 128, 96, 96, 32, 32, 32, 32 },
  btn_main  = { 128, 64, 120, 60, 28, 28, 28, 28 },
  btn_plain = { 128, 64, 120, 60, 28, 28, 28, 28 },
  tab_on    = { 128, 128, 120, 68, 28, 28, 28, 0 },
  tab_off   = { 128, 128, 120, 68, 28, 28, 28, 0 },
  slot      = { 128, 128, 88, 88, 12, 12, 12, 12 },
  plaque    = { 512, 128, 440, 92, 140, 140, 0, 0 },
  ribbon    = { 256, 128, 160, 72, 24, 48, 0, 0 },
  toggle_on  = { 128, 64, 92, 48 },
  toggle_off = { 128, 64, 92, 48 },
  socket_plain = { 128, 128, 104, 104 },
  socket_lit   = { 128, 128, 104, 104 },
  crest = { 256, 256, 152, 152 },
  close = { 64, 64, 60, 60 },
}

-- A whole picture. size: how wide, in units (its own size if left out)
function W.Art(parent, file, size, layer, sub)
  local a = ART[file]
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
  t:SetTexture(SKIN .. file)
  t:SetTexCoord(0, a[3] / a[1], 0, a[4] / a[2])
  local w = size or a[3] / 2
  t:SetSize(w, w * a[4] / a[3])
  return t
end

-- One page's emblem (by module id); its plain icon if it has none
local EMBLEM = { economy = 1, bags = 1, farm = 1, nodes = 1, threat = 1, buffs = 1, procs = 1, combat = 1, finder = 1, fishing = 1, flight = 1, graphics = 1, social = 1, settings = 1 }
function W.Emblem(parent, m, size)
  if not EMBLEM[m.id] then return W.Icon(parent, m.icon or "settings", size * 0.7, "gold") end
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetTexture(SKIN .. "ic_" .. m.id)
  t:SetSize(size, size)
  return t
end

---------------------------------------------------------------------------
-- Pictures that stretch in the middle only.
-- o: k (corner scale), out (how far past the parent's edges), layer, sub, blend
---------------------------------------------------------------------------
local Nine = {}
Nine.__index = Nine

function W.Nine(parent, file, o)
  o = o or {}
  local a, k, out = ART[file], (o.k or 1) / 2, o.out or 0
  local n = setmetatable({ tex = {}, file = file }, Nine)
  local xs, ys = { 0, a[5], a[3] - a[6], a[3] }, { 0, a[7], a[4] - a[8], a[4] }
  local L, Rt, U, D = a[5] * k, a[6] * k, a[7] * k, a[8] * k
  local x1, x2, y1, y2 = L - out, out - Rt, out - U, D - out -- the middle's edges, from the parent's
  for row = 1, 3 do
    for col = 1, 3 do
      if xs[col + 1] > xs[col] and ys[row + 1] > ys[row] then
        local t = parent:CreateTexture(nil, o.layer or "BACKGROUND", nil, o.sub)
        t:SetTexture(SKIN .. file)
        t:SetTexCoord(xs[col] / a[1], xs[col + 1] / a[1], ys[row] / a[2], ys[row + 1] / a[2])
        if o.blend then t:SetBlendMode(o.blend) end
        local v = row == 1 and "TOP" or row == 3 and "BOTTOM"
        local h = col == 1 and "LEFT" or col == 3 and "RIGHT"
        local vy = row == 1 and out or -out
        local hx = col == 1 and -out or out
        if v and h then
          t:SetPoint(v .. h, parent, v .. h, hx, vy)
          t:SetSize(col == 1 and L or Rt, row == 1 and U or D)
        elseif v then
          t:SetPoint(v .. "LEFT", parent, v .. "LEFT", x1, vy)
          t:SetPoint(v .. "RIGHT", parent, v .. "RIGHT", x2, vy)
          t:SetHeight(row == 1 and U or D)
        elseif h then
          t:SetPoint("TOP" .. h, parent, "TOP" .. h, hx, y1)
          t:SetPoint("BOTTOM" .. h, parent, "BOTTOM" .. h, hx, y2)
          t:SetWidth(col == 1 and L or Rt)
        else
          t:SetPoint("TOPLEFT", parent, "TOPLEFT", x1, y1)
          t:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", x2, y2)
        end
        n.tex[#n.tex + 1] = t
      end
    end
  end
  return n
end

-- Another picture with the same corners (btn_main for btn_plain, tab_on for tab_off)
function Nine:Set(file)
  if self.file == file then return end
  self.file = file
  for _, t in ipairs(self.tex) do t:SetTexture(SKIN .. file) end
end
function Nine:Color(r, g, b) for _, t in ipairs(self.tex) do t:SetVertexColor(r, g, b) end end
function Nine:Alpha(a) for _, t in ipairs(self.tex) do t:SetAlpha(a) end end
function Nine:SetShown(on) for _, t in ipairs(self.tex) do t:SetShown(on) end end

---------------------------------------------------------------------------
-- Leather, and the frames round it. The frames are a child on top, which also
-- hears about size changes (so the frame's own OnSizeChanged stays free).
---------------------------------------------------------------------------
local TILE = 256 -- units of leather in one texture

local function Leather(f, inset)
  local t = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  t:SetTexture(SKIN .. "panel", "REPEAT", "REPEAT")
  t:SetPoint("TOPLEFT", inset, -inset); t:SetPoint("BOTTOMRIGHT", -inset, inset)
  return t
end

-- fn(w, h) now and whenever f changes size
local function OnSize(over, f, fn)
  local function run(_, w, h)
    if R.IsSecret(w) or R.IsSecret(h) then return end
    if w and h and w > 1 and h > 1 then fn(w, h) end
  end
  over:SetScript("OnSizeChanged", run)
  run(nil, f:GetWidth(), f:GetHeight())
end

local function Over(f, up)
  local o = CreateFrame("Frame", nil, f)
  o:SetAllPoints(f)
  o:SetFrameLevel(f:GetFrameLevel() + up)
  o:EnableMouse(false)
  return o
end

local function Pane(f, k, slim)
  k = k or 1
  local p = { leather = Leather(f, slim and 4 or 3 * k) }
  p.over = Over(f, slim and 0 or 6)
  if slim then p.nine = W.Nine(f, "card", { sub = -7 })
  else p.nine = W.Nine(p.over, "small", { k = k, out = 7 * k, layer = "OVERLAY" }) end
  OnSize(p.over, f, function(w, h) p.leather:SetTexCoord(0, w / TILE, 0, h / TILE) end)
  function p:SetShown(on) self.leather:SetShown(on); self.over:SetShown(on); self.nine:SetShown(on) end
  return p
end

local ROLE = { bg = "pane", plate = "pane", raised = "card" }

function W.Skin(f, bg, border, alpha)
  bg, border = bg or "bg", border or "line"
  local role = ROLE[bg] or "flat"
  local s = f.rozSkin
  if not s then s = {}; f.rozSkin = s end
  if s.role and s.role ~= role then
    if s[s.role] then s[s.role]:SetShown(false) elseif f.SetBackdrop then f:SetBackdrop(nil) end
  end
  s.role = role
  if role == "pane" then
    s.pane = s.pane or Pane(f, 1, bg == "plate")
    s.pane:SetShown(true)
  elseif role == "card" then
    s.card = s.card or W.Nine(f, "card", { sub = -7 })
    s.card:SetShown(true)
  else
    if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    local b, l = T.c[bg], T.c[border]
    f:SetBackdropColor(b[1], b[2], b[3], alpha or 1)
    f:SetBackdropBorderColor(l[1], l[2], l[3], 1)
    return f
  end
  W.Alpha(f, alpha or 1)
  return f
end

-- How see-through a panel's or window's leather is (its frame stays solid)
function W.Alpha(f, a)
  local s = f.rozSkin
  if not s then return end
  if s.leather then s.leather:SetAlpha(a) end
  if s.pane then s.pane.leather:SetAlpha(a) end
  if s.card then s.card:Alpha(a) end
end

-- Tint a card's (or panel's) bronze: a theme colour's name, or nil for plain
function W.Tint(f, name)
  local s = f.rozSkin
  local n = s and (s.card or s.icon)
  if not n then return end
  local c = name and T.c[name]
  if c then n:Color(c[1], c[2], c[3]) else n:Color(1, 1, 1) end
end

-- Round a spell or item icon. k: how big the frame is (1 = as on the panels)
function W.IconFrame(f, k)
  local s = f.rozSkin
  if s then return s.icon end
  k = k or 0.7
  local fill = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  fill:SetAllPoints(); fill:SetColorTexture(0.04, 0.03, 0.02, 1)
  local over = Over(f, 4)
  f.rozSkin = { icon = W.Nine(over, "small", { k = k, out = 7 * k, layer = "OVERLAY" }), over = over }
  return f.rozSkin.icon
end

---------------------------------------------------------------------------
-- Big windows. o: title, close (function), crest (false: none), alpha,
-- k (how big the frame's corners are), plate (scale of the nameplate)
-- Gives the frame :SetTitle(text), .crown (above everything), .closeBtn
---------------------------------------------------------------------------
local OUT, CORNER, TWIST, TURN = 10, 64, 8, 64 -- units: past the edge; a corner; one twist of rope; rope in one texture

function W.Window(f, o)
  o = o or {}
  local k = o.k or 1
  local out, cs = OUT * k, CORNER * k
  local s = { role = "window", leather = Leather(f, 3 * k) }
  f.rozSkin = s
  s.shade = f:CreateTexture(nil, "BACKGROUND", nil, -7)
  s.shade:SetTexture(SKIN .. "shade"); s.shade:SetAllPoints(s.leather)
  local over = Over(f, 20)
  f.crown = over

  local rails = {}
  local function rail(file, p1, p2, x1, y1, x2, y2, side)
    local t = over:CreateTexture(nil, "ARTWORK")
    t:SetTexture(SKIN .. "frame_" .. file, "REPEAT", "REPEAT")
    t:SetPoint(p1, x1, y1); t:SetPoint(p2, x2, y2)
    if side then t:SetWidth(32 * k) else t:SetHeight(32 * k) end
    rails[file] = t
  end
  rail("t", "TOPLEFT", "TOPRIGHT", cs - out, out, out - cs, out)
  rail("b", "BOTTOMLEFT", "BOTTOMRIGHT", cs - out, -out, out - cs, -out)
  rail("l", "TOPLEFT", "BOTTOMLEFT", -out, out - cs, -out, cs - out, true)
  rail("r", "TOPRIGHT", "BOTTOMRIGHT", out, out - cs, out, cs - out, true)
  for i, p in ipairs({ "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT" }) do
    local right, low = i > 2 and 0.5 or 0, i % 2 == 0 and 0.5 or 0
    local t = over:CreateTexture(nil, "ARTWORK", nil, 1)
    t:SetTexture(SKIN .. "frame")
    t:SetTexCoord(right, right + 0.5, low, low + 0.5)
    t:SetSize(cs, cs)
    t:SetPoint(p, i > 2 and out or -out, low > 0 and -out or out)
  end
  OnSize(over, f, function(w, h)
    s.leather:SetTexCoord(0, w / TILE, 0, h / TILE)
    -- whole twists of rope, so it meets the corners cleanly
    local function turns(len) return math.max(1, math.floor((len / k + OUT * 2 - CORNER * 2) / TWIST + 0.5)) * TWIST / TURN end
    local tw, th = turns(w), turns(h)
    rails.t:SetTexCoord(0, tw, 0, 1); rails.b:SetTexCoord(0, tw, 0, 1)
    rails.l:SetTexCoord(0, 1, 0, th); rails.r:SetTexCoord(0, 1, 0, th)
  end)

  -- nameplate over the top edge
  if o.title then
    local pk = o.plate or 1
    local p = CreateFrame("Frame", nil, over)
    p:SetPoint("CENTER", f, "TOP", 0, 1)
    p:SetHeight(46 * pk); p:EnableMouse(false)
    p.nine = W.Nine(p, "plaque", { k = pk })
    p.text = W.Text(p, "", 17 * pk, "goldText", "title", "CENTER")
    p.text:SetPoint("CENTER", 0, 0)
    f.plate = p
    function f:SetTitle(text)
      p.text:SetText(text)
      p:SetWidth(math.max(150 * pk, (p.text:GetStringWidth() or 0) + 84 * pk))
    end
    f:SetTitle(o.title)
  end
  if o.crest ~= false then
    s.crest = W.Art(over, "crest", 76 * k, "OVERLAY")
    s.crest:SetPoint("CENTER", f, "TOPLEFT", 6 * k, -5 * k)
  end
  if o.close then
    local b = CreateFrame("Button", nil, over)
    b:SetSize(30, 30); b:SetPoint("CENTER", f, "TOPRIGHT", -6 * k, -6 * k)
    b:SetFrameLevel(over:GetFrameLevel() + 2)
    W.Art(b, "close", 30, "OVERLAY"):SetPoint("CENTER")
    local hl = W.Art(b, "close", 30, "HIGHLIGHT"); hl:SetPoint("CENTER"); hl:SetBlendMode("ADD"); hl:SetAlpha(0.45)
    b:SetScript("OnClick", o.close)
    b:SetScript("OnEnter", function(x) W.Tip(x, "Close") end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.closeBtn = b
  end
  -- keep the ornaments on the screen too
  if f.SetClampRectInsets then f:SetClampRectInsets(-14 * k, 10 * k, 24 * k, -10 * k) end
  W.Alpha(f, o.alpha or 1)
  return f
end

---------------------------------------------------------------------------
-- The game's tooltip in our clothes, only while it shows one of ours
---------------------------------------------------------------------------
local tip
local function Undress()
  if not (tip and tip.on) then return end
  tip.on = false
  tip.pane:SetShown(false)
  if GameTooltip.NineSlice then GameTooltip.NineSlice:SetAlpha(1) end
end
function W.DressTip()
  if tip == false then return end
  if not tip then
    local ok, p = pcall(Pane, GameTooltip, 0.8)
    if not ok then tip = false; R:Debug("tooltip look", p); return end
    tip = { pane = p }
    p.leather:SetAlpha(0.97)
    GameTooltip:HookScript("OnHide", Undress)
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipCleared", Undress)
  end
  tip.on = true
  if GameTooltip.NineSlice then GameTooltip.NineSlice:SetAlpha(0) end
  tip.pane:SetShown(true)
end
