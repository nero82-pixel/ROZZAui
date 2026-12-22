-- On top of wow_mock.lua: remembers anchors, textures and text, works out where
-- everything lands, and hands a drawing list to draw.py. Not the game: close
-- enough to spot words that collide, get cut off or sit on a frame.
local Methods
do
  local mt = getmetatable(NEWOBJ("Frame"))
  for i = 1, 20 do
    local n, v = debug.getupvalue(mt.__index, i)
    if n == "Methods" then Methods = v end
  end
end
local newObj = NEWOBJ
local SERIAL = 0
local SW, SH = 1920, 1080
UIParent.__w, UIParent.__h = SW, SH

local function born(o, parent)
  SERIAL = SERIAL + 1
  o.__n, o.__points = SERIAL, {}
  if parent then parent.__kids = parent.__kids or {}; table.insert(parent.__kids, o) end
  return o
end
local oldCF = CreateFrame
function CreateFrame(kind, name, parent, template)
  local o = born(oldCF(kind, name, parent, template), parent)
  o.__level = parent and (parent.__level or 0) + 1 or 1
  if template and template:find("ItemButton") then o.__w, o.__h = 37, 37 end
  if kind == "EditBox" then o.__edit = true end
  return o
end
function Methods.CreateTexture(s, name, layer, tpl, sub)
  local o = born(newObj("Texture", nil, s), s); o.__layer, o.__sub = layer or "ARTWORK", sub or 0
  o.SetTextColor = false
  return o
end
function Methods.CreateFontString(s, name, layer)
  local o = born(newObj("FontString", nil, s), s); o.__layer, o.__sub = layer or "ARTWORK", 0; o.__wrap = true
  return o
end
function Methods.CreateMaskTexture(s) return born(newObj("MaskTexture", nil, s), nil) end
function Methods.SetParent(s, p)
  if s.__parent and s.__parent.__kids then for i, k in ipairs(s.__parent.__kids) do if k == s then table.remove(s.__parent.__kids, i) break end end end
  s.__parent = p
  if p then p.__kids = p.__kids or {}; table.insert(p.__kids, s) end
end
function Methods.SetFrameLevel(s, l)
  local d = l - (s.__level or 1)
  local function shift(o) o.__level = (o.__level or 1) + d; for _, k in ipairs(o.__kids or {}) do if k.__level then shift(k) end end end
  shift(s)
end
function Methods.GetFrameLevel(s) return s.__level or 1 end
function Methods.SetFrameStrata(s, v) s.__strata = v end
function Methods.SetDrawLayer(s, l, sub) s.__layer, s.__sub = l, sub or 0 end
function Methods.SetScale(s, v) s.__scale = v end
function Methods.GetScale(s) return s.__scale or 1 end
function Methods.SetClipsChildren(s, v) s.__clip = v end

-- anchors
function Methods.ClearAllPoints(s) s.__points = {} end
function Methods.SetPoint(s, p, a, b, c, d)
  local rel, rp, x, y = s.__parent, p, 0, 0
  if type(a) == "number" then x, y = a, b or 0
  elseif a ~= nil then
    rel = type(a) == "string" and _G[a] or a
    if type(b) == "number" then x, y = b, c or 0 else rp, x, y = b or p, c or 0, d or 0 end
  elseif type(b) == "string" then rel, rp, x, y = UIParent, b, c or 0, d or 0 end
  s.__points = s.__points or {}
  for _, q in ipairs(s.__points) do if q[1] == p then q[2], q[3], q[4], q[5] = rel, rp, x, y; return end end
  table.insert(s.__points, { p, rel, rp, x, y })
end
function Methods.SetAllPoints(s, rel)
  rel = type(rel) == "table" and rel or s.__parent
  s.__points = { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } }
end
function Methods.GetNumPoints(s) return #(s.__points or {}) end
function Methods.GetPoint(s, i) local q = (s.__points or {})[i or 1]; if q then return q[1], q[2], q[3], q[4], q[5] end end

-- looks
function Methods.SetTexture(s, t, w1) s.__tex, s.__solid, s.__rep = t, nil, w1 == "REPEAT" end
function Methods.GetTexture(s) return s.__tex end
function Methods.SetColorTexture(s, r, g, b, a) s.__solid = { r, g, b, a or 1 }; s.__tex = nil end
function Methods.SetVertexColor(s, r, g, b, a) s.__vc = { r, g, b, a or 1 } end
function Methods.SetTexCoord(s, ...) s.__tc = { ... } end
function Methods.SetBlendMode(s, m) s.__blend = m end
function Methods.SetDesaturated(s, v) s.__grey = v end
function Methods.SetRotation(s, a) s.__rot = a end
function Methods.SetFont(s, path, size) s.__font, s.__size = path, size; return true end
function Methods.SetFontObject(s, fo) if type(fo) == "table" then s.__font, s.__size, s.__tcol = fo.__font, fo.__size, fo.__tcol end end
function Methods.SetTextColor(s, r, g, b, a) s.__tcol = { r, g, b, a or 1 } end
function Methods.SetJustifyH(s, j) s.__jh = j end
function Methods.SetJustifyV(s, j) s.__jv = j end
function Methods.SetWordWrap(s, v) s.__wrap = v end
function Methods.SetMaxLines(s, n) s.__maxl = n end
function Methods.SetSpacing(s, n) s.__gap = n end
function Methods.SetTextInsets(s, l, r) s.__ins = { l, r } end
function Methods.SetText(s, t)
  t = t and tostring(t) or ""
  local was = s.__text; s.__text = t
  if s.__edit and was ~= t and s.__scripts.OnTextChanged then s.__scripts.OnTextChanged(s, false) end
end
function Methods.SetBackdrop(s, b)
  if not b then if s.__bd then for _, t in ipairs(s.__bd) do t:Hide() end end return end
  if s.__bd then for _, t in ipairs(s.__bd) do t:Show() end return end
  local d = {}
  local bg = s:CreateTexture(nil, "BACKGROUND", nil, -8); bg:SetAllPoints(); d[1] = bg
  for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local e = s:CreateTexture(nil, "BORDER", nil, -8); e:SetPoint(p[1]); e:SetPoint(p[2])
    if i < 3 then e:SetHeight(1) else e:SetWidth(1) end
    d[#d + 1] = e
  end
  s.__bd = d
end
function Methods.SetBackdropColor(s, ...) if s.__bd then s.__bd[1]:SetColorTexture(...) end end
function Methods.SetBackdropBorderColor(s, ...) if s.__bd then for i = 2, 5 do s.__bd[i]:SetColorTexture(...) end end end

-- bars, sliders, scrolling
function Methods.SetMinMaxValues(s, a, b) s.__min, s.__max = a, b end
function Methods.SetValue(s, v) s.__val = v; if s.__scripts.OnValueChanged then s.__scripts.OnValueChanged(s, v, false) end end
function Methods.GetValue(s) return s.__val or 0 end
function Methods.SetStatusBarTexture(s, t)
  s.__fill = s.__fill or s:CreateTexture(nil, "BORDER")
  s.__fill:SetTexture(t)
end
function Methods.GetStatusBarTexture(s) return s.__fill end
function Methods.SetStatusBarColor(s, ...) if s.__fill then s.__fill:SetVertexColor(...) end end
function Methods.SetThumbTexture(s, t) s.__thumb = t end
function Methods.SetScrollChild(s, c) s.__child = c; c.__scrollOf = s; s.__clip = true end
function Methods.SetVerticalScroll(s, v) s.__scroll = v end
function Methods.GetVerticalScroll(s) return s.__scroll or 0 end
function SetItemButtonTexture(b, icon)
  if not b.__icon then b.__icon = b:CreateTexture(nil, "BORDER"); b.__icon:SetAllPoints() end
  b.__icon:SetTexture(icon); b.__icon:SetShown(icon ~= nil)
end
function SetItemButtonCount(b, n)
  if not b.__count then b.__count = b:CreateFontString(nil, "OVERLAY"); b.__count:SetFont(ROZZAui and ROZZAui.T.fonts.bold, 13); b.__count:SetPoint("BOTTOMRIGHT", -3, 2) end
  b.__count:SetText(n and n > 1 and tostring(n) or "")
end
local QUAL = { [0] = { .62, .62, .62 }, { 1, 1, 1 }, { .12, 1, 0 }, { 0, .44, .87 }, { .64, .21, .93 } }
C_Item.GetItemQualityColor = function(q) local c = QUAL[q or 1] or QUAL[1]; return c[1], c[2], c[3], "ffffffff" end

---------------------------------------------------------------------------
-- Where things are
---------------------------------------------------------------------------
local RECT, BUSY = {}, {}
local function forget() RECT = {} end
for _, k in ipairs({ "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight", "SetText", "SetScale", "SetFontObject", "SetFont", "SetVerticalScroll", "SetParent", "SetWordWrap" }) do
  local old = Methods[k]
  Methods[k] = function(...) RECT = {}; return old(...) end
end
local function scale(o) local s = 1; while o do s = s * (o.__scale or 1); o = o.__parent end return s end
local HX = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local VY = { TOP = 1, TOPLEFT = 1, TOPRIGHT = 1, BOTTOM = 0, BOTTOMLEFT = 0, BOTTOMRIGHT = 0 }

local rect
local function textW(o) return MEASURE(o.__font or "", o.__size or 12, o.__text or "") end
local function textH(o, w) return LINES(o.__font or "", o.__size or 12, o.__text or "", (o.__wrap and w) or 0, o.__maxl or 0) * ((o.__size or 12) + (o.__gap or 0)) end
function rect(o)
  if o == UIParent or o == WorldFrame or not o then return 0, 0, SW, SH end
  local m = RECT[o]; if m then return m[1], m[2], m[3], m[4] end
  if BUSY[o] then return nil end
  BUSY[o] = true
  local s = scale(o)
  local L, Rt, C, B, T, M
  if o.__scrollOf then
    local l, b, r, t = rect(o.__scrollOf)
    if l then L, T = l, t + (o.__scrollOf.__scroll or 0) * s end
  end
  for _, q in ipairs(o.__points or {}) do
    local l, b, r, t = rect(q[2])
    if l then
      local x = l + (HX[q[3]] or 0.5) * (r - l) + q[4] * s
      local y = b + (VY[q[3]] or 0.5) * (t - b) + q[5] * s
      local h, v = HX[q[1]], VY[q[1]]
      if h == 0 then L = x elseif h == 1 then Rt = x else C = C or x end
      if v == 0 then B = y elseif v == 1 then T = y else M = M or y end
    end
  end
  BUSY[o] = nil
  if not (L or Rt or C) or not (B or T or M) then return nil end
  local w, h
  if L and Rt then w = Rt - L else
    w = (o.__w or 0) * s
    if o.__kind == "FontString" and w == 0 then w = textW(o) * s end
    if not L then L = Rt and Rt - w or C - w / 2 end
    Rt = L + w
  end
  if B and T then h = T - B else
    h = (o.__h or 0) * s
    if o.__kind == "FontString" and h == 0 then h = textH(o, ((o.__w or 0) > 0 or #o.__points > 1) and w / s or 0) * s end
    if not B then B = T and T - h or M - h / 2 end
    T = B + h
  end
  RECT[o] = { L, B, Rt, T }
  return L, B, Rt, T
end
local function side(i) return function(s) local r = { rect(s) }; return r[i] and r[i] / scale(s) end end
Methods.GetLeft, Methods.GetBottom, Methods.GetRight, Methods.GetTop = side(1), side(2), side(3), side(4)
function Methods.GetCenter(s) local l, b, r, t = rect(s); if l then return (l + r) / 2 / scale(s), (b + t) / 2 / scale(s) end end
function Methods.GetEffectiveScale(s) return scale(s) end
function Methods.GetWidth(s) if s == UIParent then return SW end local l, _, r = rect(s); if l and r - l > 0 then return (r - l) / scale(s) end return s.__w end
function Methods.GetHeight(s) if s == UIParent then return SH end local l, b, r, t = rect(s); if l and t - b > 0 then return (t - b) / scale(s) end return s.__h end
function Methods.GetStringWidth(s) return textW(s) end
function Methods.GetUnboundedStringWidth(s) return textW(s) end
function Methods.GetStringHeight(s) local w = (s.__w or 0) > 0 or #(s.__points or {}) > 1; return textH(s, w and s:GetWidth() or 0) end

local function shown(o) while o do if o.__shown == false then return false end o = o.__parent end return true end
Methods.IsVisible = shown

-- sizes settle: tell every frame whose size changed, a few times over
function SETTLE()
  for _ = 1, 6 do
    local any = false
    for i = 1, #ALLFRAMES do
      local f = ALLFRAMES[i]
      if f.__scripts.OnSizeChanged and shown(f) then
        local l, b, r, t = rect(f)
        if l then
          local w, h = (r - l) / scale(f), (t - b) / scale(f)
          if w > 0 and h > 0 and (math.abs((f.__sw or 0) - w) > 0.01 or math.abs((f.__sh or 0) - h) > 0.01) then
            f.__sw, f.__sh, any = w, h, true
            f.__scripts.OnSizeChanged(f, w, h)
          end
        end
      end
    end
    if not any then break end
  end
end

---------------------------------------------------------------------------
-- The drawing list
---------------------------------------------------------------------------
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }

function DRAWLIST(roots)
  SETTLE()
  local out = {}
  local function walk(f, strata, alpha, clip)
    if f.__shown == false then return end
    strata = STRATA[f.__strata] or strata
    alpha = alpha * (f.__alpha or 1)
    local l, b, r, t = rect(f)
    if f.__clip and l then clip = clip and { math.max(clip[1], l), math.max(clip[2], b), math.min(clip[3], r), math.min(clip[4], t) } or { l, b, r, t } end
    local function put(o, d)
      d.strata, d.level, d.frame, d.layer, d.sub, d.n = strata, f.__level or 1, f.__n or 0, LAYER[o.__layer] or 3, o.__sub or 0, o.__n or 0
      d.alpha, d.clip = alpha * (o.__alpha or 1), clip; d.s = scale(o)
      out[#out + 1] = d
    end
    if f.__fill and f.__fill.__n and l then
      local p = ((f.__val or 0) - (f.__min or 0)) / math.max(0.0001, (f.__max or 1) - (f.__min or 0))
      f.__fill.__points = { { "TOPLEFT", f, "TOPLEFT", 0, 0 }, { "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0 } }; f.__fill.__w = math.max(0.01, p * (r - l) / scale(f)); RECT[f.__fill] = nil
    end
    if f.__thumb and l then
      local tw = f.__thumb.__w or 10
      local p = ((f.__val or 0) - (f.__min or 0)) / math.max(0.0001, (f.__max or 1) - (f.__min or 0))
      f.__thumb.__points = { { "LEFT", f, "LEFT", p * ((r - l) / scale(f) - tw), 0 } }; RECT[f.__thumb] = nil
    end
    for _, o in ipairs(f.__kids or {}) do
      if o.__level then walk(o, strata, alpha, clip)
      elseif o.__shown ~= false and o.__layer ~= "HIGHLIGHT" then
        local x1, y1, x2, y2 = rect(o)
        if x1 and (o.__kind == "FontString" or x2 > x1 and y2 > y1) then
          if o.__kind == "FontString" then
            if (o.__text or "") ~= "" then
              put(o, { kind = "text", text = o.__text, font = o.__font or "", size = o.__size or 12, col = o.__tcol or { 1, 1, 1, 1 }, jh = o.__jh or "CENTER", jv = o.__jv or "MIDDLE",
                wrap = o.__wrap and ((o.__w or 0) > 0 or #o.__points > 1) or false, maxl = o.__maxl or 0, gap = o.__gap or 0, bound = (o.__w or 0) > 0 or #o.__points > 1, l = x1, b = y1, r = x2, t = y2 })
            end
          elseif o.__solid or o.__tex then
            put(o, { kind = "tex", tex = o.__tex, solid = o.__solid, vc = o.__vc, tc = o.__tc, rep = o.__rep, blend = o.__blend, grey = o.__grey, l = x1, b = y1, r = x2, t = y2 })
          end
        end
      end
    end
    if f.__edit and (f.__text or "") ~= "" and l then
      local i = f.__ins or { 0, 0 }; local s = scale(f)
      put(f, { kind = "text", text = f.__text, font = f.__font or "", size = f.__size or 12, col = f.__tcol or { 1, 1, 1, 1 }, jh = f.__jh or "LEFT", jv = "MIDDLE", wrap = false, maxl = 0, gap = 0, bound = true, l = l + i[1] * s, r = r - i[2] * s, b = b, t = t })
    end
  end
  for _, f in ipairs(roots) do walk(f, 3, 1, nil) end
  table.sort(out, function(a, b)
    for _, k in ipairs({ "strata", "level", "frame", "layer", "sub", "n" }) do if a[k] ~= b[k] then return a[k] < b[k] end end
    return false
  end)
  return out
end
RECTOF = rect
