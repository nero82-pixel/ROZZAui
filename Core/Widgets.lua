-- ROZZAui widgets: the building blocks every module uses.
local _, R = ...
local T = R.T
local W = R.W -- made by Art.lua, which draws the frames

function W.Frame(parent, w, h, bg, border, alpha)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if w then f:SetSize(w, h) end
  if bg then W.Skin(f, bg, border, alpha) end
  return f
end

function W.Fill(parent, colorName, alpha, layer)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  T.SetColor(t, colorName, alpha)
  return t
end

function W.Line(parent, horizontal, colorName)
  local t = parent:CreateTexture(nil, "ARTWORK")
  T.SetColor(t, colorName or "lineSoft")
  if horizontal then t:SetHeight(1) else t:SetWidth(1) end
  return t
end

-- Text: W.Text(parent, "hello", 12, "soft", "bold")
function W.Text(parent, text, size, color, kind, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFontObject(T.Font(kind or "regular", size or 12))
  T.SetColor(fs, color or "text")
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  if text then fs:SetText(text) end
  return fs
end

-- Small bold label: column heads, sections of a list
function W.Caps(parent, text)
  return W.Text(parent, text, 11, "muted", "bold")
end

-- Icon texture tinted with a theme colour
function W.Icon(parent, name, size, color)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetTexture(T.Icon(name))
  t:SetSize(size or 16, size or 16)
  local c = T.c[color or "soft"]
  t:SetVertexColor(c[1], c[2], c[3], 1)
  return t
end

---------------------------------------------------------------------------
-- Buttons: style = "primary" (crimson) | "secondary" (leather) | "ghost" (words only)
---------------------------------------------------------------------------
local CUT = 11 -- a button's corners, in units (the art has 14): fits buttons from 22 high

function W.Button(parent, text, style, onClick, width)
  style = style or "secondary"
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(26)
  local art = style == "primary" and "btn_main" or style == "secondary" and "btn_plain"
  if art then
    b.nine = W.Nine(b, art, { k = CUT / 14 })
    W.Nine(b, art, { k = CUT / 14, layer = "HIGHLIGHT", blend = "ADD" }):Alpha(0.35)
  else
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(); hl:SetColorTexture(1, 0.85, 0.55, 0.08)
  end
  local ink = style == "primary" and "goldText" or "text"
  b.label = W.Text(b, text, 12, ink, style == "primary" and "bold" or "regular", "CENTER")
  b.label:SetPoint("CENTER")
  b:SetWidth(width or math.max(60, b.label:GetStringWidth() + 30))
  if onClick then b:SetScript("OnClick", onClick) end
  function b:SetLabel(t) self.label:SetText(t) end
  b:SetScript("OnDisable", function(s) T.SetColor(s.label, "dim"); if s.nine then s.nine:Color(0.5, 0.5, 0.5) end end)
  b:SetScript("OnEnable", function(s) T.SetColor(s.label, ink); if s.nine then s.nine:Color(1, 1, 1) end end)
  return b
end

function W.IconButton(parent, icon, size, onClick, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size or 28, size or 28)
  b.icon = W.Icon(b, icon, math.floor((size or 28) * 0.6), "muted")
  b.icon:SetPoint("CENTER")
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 0.85, 0.55, 0.08)
  b:SetScript("OnEnter", function(self)
    self.icon:SetVertexColor(T.c.text[1], T.c.text[2], T.c.text[3])
    if tip then W.Tip(self, tip) end
  end)
  b:SetScript("OnLeave", function(self)
    local c = T.c.muted
    self.icon:SetVertexColor(c[1], c[2], c[3])
    GameTooltip:Hide()
  end)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

function W.Tip(owner, title, lines, anchor)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
  GameTooltip:AddLine(title, 0.953, 0.831, 0.561)
  for _, l in ipairs(lines or {}) do
    if type(l) == "table" then
      GameTooltip:AddDoubleLine(l[1], l[2], 0.86, 0.79, 0.65, 0.96, 0.91, 0.81)
    else
      GameTooltip:AddLine(l, 0.86, 0.79, 0.65, true)
    end
  end
  W.DressTip()
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Toggle switch
---------------------------------------------------------------------------
function W.Toggle(parent, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(42, 22)
  b.off = W.Art(b, "toggle_off", 42); b.off:SetPoint("CENTER")
  b.on = W.Art(b, "toggle_on", 42); b.on:SetPoint("CENTER")
  function b:Refresh()
    local on = get() and true or false
    self.on:SetShown(on); self.off:SetShown(not on)
    if self.disabled then self:SetAlpha(0.4) else self:SetAlpha(1) end
  end
  b:SetScript("OnClick", function(self)
    if self.disabled then return end
    set(not get()); self:Refresh()
  end)
  b:Refresh()
  return b
end

---------------------------------------------------------------------------
-- Tag (AH / VENDOR / BEST …) and chip (filter pill)
---------------------------------------------------------------------------
local TAGS = {
  ah      = { "gainBg", "gain", "AH" },
  avg     = { "goldBg", "goldSoft", "AH AVG" },
  vendor  = { "vendorBg", "vendor", "VENDOR" },
  vendorE = { "vendorBg", "vendor", "VENDOR ~EST" },
  craft   = { "goldBg", "gold", "CRAFT" },
  de      = { "deBg", "de", "DE" },
  none    = { "lossBg", "loss", "NO PRICE" },
  best    = { "crimson", "goldText", "BEST" },
  skip    = { "lossBg", "loss", "SKIP" },
  built   = { "gainBg", "gain", "ON" },
  planned = { "raised2", "muted", "IN 2.0" },
}
W.TAGS = TAGS

function W.Tag(parent, kind)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(16)
  f.edge = f:CreateTexture(nil, "BACKGROUND", nil, -1)
  f.edge:SetAllPoints()
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetPoint("TOPLEFT", 1, -1); f.bg:SetPoint("BOTTOMRIGHT", -1, 1)
  f.text = W.Text(f, "", 9, "text", "bold", "CENTER")
  f.text:SetPoint("CENTER", 0, 0)
  function f:Set(k)
    local d = TAGS[k] or TAGS.none
    local e = T.c[d[2]]
    self.edge:SetColorTexture(e[1] * 0.65, e[2] * 0.65, e[3] * 0.65, 1)
    T.SetColor(self.bg, d[1])
    T.SetColor(self.text, d[2])
    self.text:SetText(d[3])
    self:SetWidth(self.text:GetStringWidth() + 12)
  end
  f:Set(kind or "none")
  return f
end

-- tab: drawn as a tab standing on a rail
function W.Chip(parent, text, onClick, tab)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(tab and 30 or 22)
  b.nine = tab and W.Nine(b, "tab_off") or W.Nine(b, "btn_plain", { k = CUT / 14 })
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3); hl:SetColorTexture(1, 0.85, 0.55, 0.08)
  b.label = W.Text(b, text, tab and 12 or 11, "soft", tab and "bold" or "regular", "CENTER")
  b.label:SetPoint("CENTER", 0, tab and -2 or 0)
  b:SetWidth(b.label:GetStringWidth() + 26)
  function b:SetActive(on)
    self.active = on
    self.nine:Set(tab and (on and "tab_on" or "tab_off") or on and "btn_main" or "btn_plain")
    T.SetColor(self.label, on and "goldText" or "soft")
  end
  b:SetActive(false)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

---------------------------------------------------------------------------
-- Tabs standing on a bronze rail
---------------------------------------------------------------------------
function W.Tabs(parent, labels, onSelect)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetHeight(40)
  local line = W.Line(bar, true, "line")
  line:SetPoint("BOTTOMLEFT", 18, 0); line:SetPoint("BOTTOMRIGHT", -18, 0)
  bar.tabs = {}
  local x = 22
  for i, label in ipairs(labels) do
    local b = CreateFrame("Button", nil, bar)
    b.nine = W.Nine(b, "tab_off")
    b.label = W.Text(b, label, 12, "soft", "bold", "CENTER")
    b.label:SetPoint("CENTER", 0, -2)
    b:SetSize(b.label:GetStringWidth() + 34, 32)
    b:SetPoint("BOTTOMLEFT", x, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 4, -7); hl:SetPoint("BOTTOMRIGHT", -4, 0); hl:SetColorTexture(1, 0.85, 0.55, 0.07)
    b:SetScript("OnClick", function() bar:Select(i) end)
    x = x + b:GetWidth() + 3
    bar.tabs[i] = b
  end
  function bar:Select(i)
    for j, b in ipairs(self.tabs) do
      local on = (i == j)
      T.SetColor(b.label, on and "goldText" or "soft")
      b.nine:Set(on and "tab_on" or "tab_off")
    end
    self.selected = i
    if onSelect then onSelect(i) end
  end
  return bar
end

---------------------------------------------------------------------------
-- Scroll bar: a groove with a bronze grip, down the host's right edge. Drag the
-- grip, or click the groove to go there. It takes clicks a little wider than it
-- looks (over: how far past the host's edge).
--   bar = W.ScrollBar(host, over, function(at) ... end)  -- at: 0 top, 1 bottom
--   bar:Update(view, total, at)                          -- hides when all fits
---------------------------------------------------------------------------
function W.ScrollBar(host, over, onDrag)
  local b = CreateFrame("Frame", nil, host)
  b:SetWidth(14)
  b:SetPoint("TOPRIGHT", over, 0); b:SetPoint("BOTTOMRIGHT", over, 0)
  b:SetFrameLevel(host:GetFrameLevel() + 20)
  b:EnableMouse(true)
  b.groove = b:CreateTexture(nil, "BACKGROUND")
  b.groove:SetWidth(5); b.groove:SetPoint("TOP"); b.groove:SetPoint("BOTTOM")
  T.SetColor(b.groove, "field")
  b.thumb = b:CreateTexture(nil, "OVERLAY")
  b.thumb:SetWidth(7)
  local function tint(on)
    if on then b.thumb:SetColorTexture(0.89, 0.71, 0.36, 1) else b.thumb:SetColorTexture(0.60, 0.42, 0.20, 1) end
  end
  tint(false)
  b.h, b.th, b.at, b.cut = 0, 0, 0, 0
  -- shorter than the host, to stay clear of a window's corners
  function b:Inset(top, bottom)
    self.cut = top + bottom
    self:ClearAllPoints()
    self:SetPoint("TOPRIGHT", over, -top); self:SetPoint("BOTTOMRIGHT", over, bottom)
  end

  function b:Update(view, total, at)
    if not (view > 0 and total > view) then self:Stop(); self:Hide(); return end
    local h = math.max(30, view - self.cut)
    self.h, self.at = h, at
    self.th = math.max(24, h * view / total)
    self.thumb:SetHeight(self.th)
    self.thumb:ClearAllPoints()
    self.thumb:SetPoint("TOP", 0, -(h - self.th) * at)
    self:Show()
  end

  -- how far down the bar the mouse is
  local function mouse()
    local _, y = GetCursorPosition()
    return (b:GetTop() or 0) - y / b:GetEffectiveScale()
  end
  local function follow()
    local room = b.h - b.th
    if room <= 0 then return end
    local at = math.max(0, math.min(1, (mouse() - b.grab) / room))
    if at ~= b.at then b.at = at; onDrag(at) end
  end
  function b:Stop()
    if not self.grab then return end
    self.grab = nil
    self:SetScript("OnUpdate", nil)
    tint(self:IsMouseOver())
  end
  b:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    local top, m = (self.h - self.th) * self.at, mouse()
    -- on the grip: hold it where you took it; on the groove: bring its middle here
    self.grab = (m >= top and m <= top + self.th) and m - top or self.th / 2
    tint(true)
    follow()
    self:SetScript("OnUpdate", function(s)
      if IsMouseButtonDown("LeftButton") then follow() else s:Stop() end
    end)
  end)
  b:SetScript("OnMouseUp", function(self) self:Stop() end)
  b:SetScript("OnHide", function(self) self:Stop() end)
  b:SetScript("OnEnter", function() tint(true) end)
  b:SetScript("OnLeave", function(self) if not self.grab then tint(false) end end)
  b:Hide()
  return b
end

-- Virtual list: fixed row height, mouse-wheel scrolling, no templates.
-- list = W.List(parent, rowHeight, buildRow(row), fillRow(row, item, index))
-- list:SetItems(items)
---------------------------------------------------------------------------
function W.List(parent, rowHeight, buildRow, fillRow)
  local list = CreateFrame("Frame", nil, parent)
  list.rows, list.items, list.offset = {}, {}, 0
  list:EnableMouseWheel(true)

  local bar = W.ScrollBar(list, 8, function(at)
    local off = math.floor(at * (list.maxOff or 0) + 0.5)
    if off ~= list.offset then list.offset = off; list:Refresh() end
  end)
  list.bar = bar

  local function visibleCount()
    return math.max(1, math.floor((list:GetHeight() or rowHeight) / rowHeight))
  end

  function list:Refresh()
    local n = visibleCount()
    local maxOff = math.max(0, #self.items - n)
    self.maxOff = maxOff
    if self.offset > maxOff then self.offset = maxOff end
    for i = 1, n do
      local row = self.rows[i]
      if not row then
        row = CreateFrame("Button", nil, self)
        row:SetHeight(rowHeight)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
        row:SetPoint("TOPRIGHT", -8, -(i - 1) * rowHeight)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(); hl:SetColorTexture(1, 0.85, 0.55, 0.06)
        local sep = W.Line(row, true, "lineSoft")
        sep:SetPoint("BOTTOMLEFT"); sep:SetPoint("BOTTOMRIGHT")
        buildRow(row)
        self.rows[i] = row
      end
      local item = self.items[i + self.offset]
      if item then
        row.item = item
        fillRow(row, item, i + self.offset)
        row:Show()
      else
        row.item = nil
        row:Hide()
      end
    end
    for i = n + 1, #self.rows do self.rows[i]:Hide() end
    -- (while it's dragged, the grip stays under the mouse, between rows too)
    local h = self:GetHeight() or 0
    bar:Update(h, h * #self.items / n, bar.grab and bar.at or maxOff > 0 and self.offset / maxOff or 0)
  end

  function list:SetItems(items)
    self.items = items or {}
    self:Refresh()
  end

  list:SetScript("OnMouseWheel", function(self, delta)
    self.offset = math.max(0, self.offset - delta * 3)
    self:Refresh()
  end)
  list:SetScript("OnSizeChanged", function(self) self:Refresh() end)
  return list
end

-- Small number stepper: [-] 100% [+]
function W.Stepper(parent, get, set, step, min, max, fmt)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(110, 24)
  local minus = W.Button(f, "\226\136\146", "secondary", nil, 24)
  minus:SetPoint("LEFT")
  local plus = W.Button(f, "+", "secondary", nil, 24)
  plus:SetPoint("RIGHT")
  local val = W.Text(f, "", 12, "text", "bold", "CENTER")
  val:SetPoint("CENTER")
  local function refresh() val:SetText(fmt(get())) end
  minus:SetScript("OnClick", function() set(math.max(min, get() - step)); refresh() end)
  plus:SetScript("OnClick", function() set(math.min(max, get() + step)); refresh() end)
  refresh()
  f.Refresh = refresh
  return f
end

-- Slider: thin track, blue fill up to a gem, value text on the left.
-- W.Slider(parent, get, set, min, max, step, fmt, width)
function W.Slider(parent, get, set, min, max, step, fmt, width)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize((width or 140) + 70, 24)
  local val = W.Text(f, "", 12, "text", "bold", "RIGHT")
  val:SetPoint("LEFT"); val:SetWidth(64)
  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL")
  s:SetSize(width or 140, 20)
  s:SetPoint("RIGHT")
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  -- no mouse wheel: rolling down a page would change whatever slider passes under it
  local track = s:CreateTexture(nil, "BACKGROUND")
  T.SetColor(track, "line")
  track:SetHeight(6); track:SetPoint("LEFT"); track:SetPoint("RIGHT")
  local bed = s:CreateTexture(nil, "BORDER")
  T.SetColor(bed, "field")
  bed:SetPoint("TOPLEFT", track, 1, -1); bed:SetPoint("BOTTOMRIGHT", track, -1, 1)
  local thumb = s:CreateTexture(nil, "OVERLAY")
  thumb:SetTexture(T.media .. "Skin\\toggle_on") -- the switch's gem on its own
  thumb:SetTexCoord(48 / 128, 88 / 128, 4 / 64, 44 / 64)
  thumb:SetSize(20, 20)
  s:SetThumbTexture(thumb)
  local fill = s:CreateTexture(nil, "ARTWORK")
  fill:SetColorTexture(0.12, 0.56, 0.75, 1)
  fill:SetHeight(4); fill:SetPoint("LEFT", 1, 0)
  local function show(v)
    val:SetText(fmt(v))
    local w = s:GetWidth() * (v - min) / (max - min)
    fill:SetWidth(math.max(1, w))
  end
  s:SetScript("OnValueChanged", function(_, v, user)
    v = math.floor(v / step + 0.5) * step
    show(v)
    if user ~= false and v ~= get() then set(v) end
  end)
  function f.Refresh() s:SetValue(get()); show(get()) end
  f.Refresh()
  f.slider = s
  return f
end

-- Scroll area: returns the scroll frame and its content child.
-- Build into child, then call scroll:SetContentHeight(h).
function W.Scroll(parent)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(10, 10)
  sf:SetScrollChild(child)
  sf:EnableMouseWheel(true)
  local bar
  local function update()
    local view = sf:GetHeight() or 0
    local total = child:GetHeight() or 0
    local max = math.max(0, total - view)
    local cur = math.min(sf:GetVerticalScroll() or 0, max)
    sf:SetVerticalScroll(cur)
    bar:Update(view, total, max > 0 and cur / max or 0)
  end
  bar = W.ScrollBar(sf, 0, function(at)
    sf:SetVerticalScroll(at * math.max(0, (child:GetHeight() or 0) - (sf:GetHeight() or 0)))
    update()
  end)
  sf.bar = bar
  sf:SetScript("OnMouseWheel", function(self, delta)
    local max = math.max(0, (child:GetHeight() or 0) - (self:GetHeight() or 0))
    self:SetVerticalScroll(math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - delta * 40)))
    update()
  end)
  sf:SetScript("OnSizeChanged", function(self, w) child:SetWidth(w or self:GetWidth()); update() end)
  function sf:SetContentHeight(h) child:SetHeight(h); update() end
  function sf:ScrollTo(y) -- y: how far down the page
    self:SetVerticalScroll(math.max(0, math.min(y, (child:GetHeight() or 0) - (self:GetHeight() or 0))))
    update()
  end
  sf.child = child
  return sf, child
end

-- One-line text box with a hint while it's empty. Esc or Enter leaves it.
function W.Edit(parent, width, hint)
  local b = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  W.Skin(b, "field", "line", 0.85); b:SetSize(width, 26); b:SetAutoFocus(false)
  b:SetFontObject(T.Font("regular", 12)); b:SetTextInsets(8, 8, 0, 0)
  b.hint = W.Text(b, hint, 12, "dim"); b.hint:SetPoint("LEFT", 8, 0)
  b:SetScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == "") end)
  b:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  b:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
  return b
end

-- A scrolling settings page inside a hub page: returns the scroll frame and the
-- page to build on. Finish with scroll:SetContentHeight(h).
function W.Page(outer)
  local scroll, page = W.Scroll(outer)
  scroll:SetAllPoints()
  scroll.bar:Inset(14, 34)
  local w = outer:GetWidth() or 0
  page:SetWidth(w > 0 and w or R.Hub.PAGE_W)
  return scroll, page
end

---------------------------------------------------------------------------
-- A section's name in the title face, with a line running off to the right
function W.Section(page, label, pad, y)
  local t = W.Text(page, label, 17, "goldSoft", "title")
  t:SetPoint("TOPLEFT", pad, y)
  local l = W.Line(page, true, "lineSoft")
  l:SetPoint("LEFT", t, "RIGHT", 12, -1); l:SetPoint("RIGHT", page, "RIGHT", -pad, 0)
  return t
end

-- Settings cards down a page. L = W.Cards(page, { db = function() return M.db end,
-- after = function() end (run after any toggle), pad = 22, y = -20 })
--   L.head(title, text [, room])       the page's heading; room: how much height it takes
--   L.caps(label)                      a section heading
--   L.card(label, text [, room])       a full-width row (row.desc: its text); room: kept free on the right
--   L.toggle(card, key [, after])      an on/off switch for db[key] on a card
--   L.switch(label, text, get, set)    a card with an on/off switch, in one
--   L.stepper(card, steps, get, set, fmt [, width, x])  a [-] value [+] through a list of values
-- L.y is where the next thing goes. They're plain functions (no self), so they
-- can be handed on: local card, toggle, caps = L.card, L.toggle, L.caps
---------------------------------------------------------------------------
function W.Cards(page, o)
  o = o or {}
  local PAD = o.pad or 22
  local L = { y = o.y or -20 }

  function L.head(title, text, room)
    W.Text(page, title, 24, "goldSoft", "title"):SetPoint("TOPLEFT", PAD, L.y + 4)
    if text then
      local sub = W.Text(page, text, 12, "muted")
      sub:SetPoint("TOPLEFT", PAD, L.y - 27); sub:SetPoint("RIGHT", page, "RIGHT", -PAD, 0); sub:SetWordWrap(true)
    end
    L.y = L.y - (room or 66) - 2
  end

  function L.caps(label)
    W.Section(page, label, PAD, L.y - 8)
    L.y = L.y - 36
  end

  -- text too long for one line gets two, and the card some more height. Only
  -- the newest card can still change (the ones under it would have to move).
  local newest
  local function fit(row, room)
    if not row.desc or newest ~= row then return end
    row.desc:SetPoint("RIGHT", -room, 0)
    local tall = row.desc:GetStringWidth() > R.Hub.PAGE_W - PAD * 2 - 12 - room
    if tall == (row.tall or false) then return end
    row.tall = tall
    row.desc:SetWordWrap(tall); row:SetHeight(tall and 66 or 52)
    L.y = L.y + (tall and -14 or 14)
  end

  function L.card(label, text, room)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, L.y); row:SetPoint("TOPRIGHT", -PAD, L.y)
    if label then W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10) end
    if text then
      row.desc = W.Text(row, text, 11, "muted")
      row.desc:SetPoint("TOPLEFT", 12, -28)
    end
    L.y = L.y - 60
    newest = row; fit(row, room or 170)
    return row
  end

  local function switch(row, get, set, after)
    fit(row, 66) -- a switch is small: let the text run on
    local tg = W.Toggle(row, get, function(v)
      set(v)
      if after then after() end
      if o.after then o.after() end
    end)
    tg:SetPoint("RIGHT", -12, 0)
    return tg
  end
  function L.toggle(row, key, after)
    return switch(row, function() return o.db()[key] end, function(v) o.db()[key] = v end, after)
  end
  function L.switch(label, text, get, set) return switch(L.card(label, text), get, set) end

  function L.stepper(row, steps, get, set, fmt, width, x)
    local function idx()
      local v = get()
      for i, s in ipairs(steps) do if s >= v then return i end end
      return #steps
    end
    local st = W.Stepper(row, idx, function(i) set(steps[i]) end, 1, 1, #steps, function(i) return fmt(steps[i]) end)
    st:SetWidth(width or 110); st:SetPoint("RIGHT", x or -12, 0)
    return st
  end
  return L
end
