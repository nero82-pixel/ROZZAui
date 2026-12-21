-- ROZZAui widgets: the building blocks every module uses.
local _, R = ...
local T = R.T
local W = {}
R.W = W

local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Flat panel with a 1px border.
function W.Skin(frame, bg, border, alpha)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  local b = T.c[bg or "bg"]
  local l = T.c[border or "line"]
  frame:SetBackdropColor(b[1], b[2], b[3], alpha or 1)
  frame:SetBackdropBorderColor(l[1], l[2], l[3], 1)
  return frame
end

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

function W.Caps(parent, text)
  local fs = W.Text(parent, text and text:upper(), 10, "muted", "bold")
  if fs.SetSpacing then fs:SetSpacing(0) end
  return fs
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
-- Buttons: style = "primary" | "secondary" | "ghost"
---------------------------------------------------------------------------
function W.Button(parent, text, style, onClick, width)
  style = style or "secondary"
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetHeight(26)
  local bg = style == "primary" and "gold" or (style == "secondary" and "raised2" or "bg")
  W.Skin(b, bg, style == "secondary" and "line" or bg, style == "ghost" and 0 or 1)
  b.label = W.Text(b, text, 12, style == "primary" and "bg" or "text", style == "primary" and "bold" or "regular", "CENTER")
  b.label:SetPoint("CENTER")
  b:SetWidth(width or math.max(60, b.label:GetStringWidth() + 26))
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.06)
  if onClick then b:SetScript("OnClick", onClick) end
  function b:SetLabel(t) self.label:SetText(t) end
  return b
end

function W.IconButton(parent, icon, size, onClick, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size or 28, size or 28)
  b.icon = W.Icon(b, icon, math.floor((size or 28) * 0.5), "muted")
  b.icon:SetPoint("CENTER")
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.06)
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
  GameTooltip:AddLine(title, 1, 1, 1)
  for _, l in ipairs(lines or {}) do
    if type(l) == "table" then
      GameTooltip:AddDoubleLine(l[1], l[2], 0.79, 0.8, 0.83, 1, 1, 1)
    else
      GameTooltip:AddLine(l, 0.79, 0.8, 0.83, true)
    end
  end
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Toggle switch
---------------------------------------------------------------------------
function W.Toggle(parent, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(28, 16)
  b.track = b:CreateTexture(nil, "BACKGROUND")
  b.track:SetAllPoints()
  b.knob = b:CreateTexture(nil, "ARTWORK")
  b.knob:SetSize(12, 12)
  T.SetColor(b.knob, "bg")
  function b:Refresh()
    local on = get()
    T.SetColor(self.track, on and "gold" or "line")
    self.knob:ClearAllPoints()
    if on then self.knob:SetPoint("RIGHT", -2, 0) else self.knob:SetPoint("LEFT", 2, 0) end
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
  best    = { "gold", "bg", "BEST" },
  skip    = { "lossBg", "loss", "SKIP" },
  built   = { "gainBg", "gain", "ON" },
  planned = { "raised2", "muted", "IN 2.0" },
}
W.TAGS = TAGS

function W.Tag(parent, kind)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(15)
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetAllPoints()
  f.text = W.Text(f, "", 9, "text", "bold", "CENTER")
  f.text:SetPoint("CENTER", 0, 0)
  function f:Set(k)
    local d = TAGS[k] or TAGS.none
    T.SetColor(self.bg, d[1])
    T.SetColor(self.text, d[2])
    self.text:SetText(d[3])
    self:SetWidth(self.text:GetStringWidth() + 10)
  end
  f:Set(kind or "none")
  return f
end

function W.Chip(parent, text, onClick)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetHeight(22)
  b.label = W.Text(b, text, 11, "soft", "regular", "CENTER")
  b.label:SetPoint("CENTER")
  b:SetWidth(b.label:GetStringWidth() + 22)
  function b:SetActive(on)
    self.active = on
    W.Skin(self, on and "goldBg" or "bg", on and "gold" or "line", on and 1 or 0)
    if on then self:SetBackdropBorderColor(0.35, 0.29, 0.15, 1) end
    T.SetColor(self.label, on and "goldSoft" or "soft")
  end
  b:SetActive(false)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

---------------------------------------------------------------------------
-- Tabs: underline style
---------------------------------------------------------------------------
function W.Tabs(parent, labels, onSelect)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetHeight(36)
  local line = W.Line(bar, true, "lineSoft")
  line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
  bar.tabs = {}
  local x = 18
  for i, label in ipairs(labels) do
    local b = CreateFrame("Button", nil, bar)
    b.label = W.Text(b, label, 12, "muted", "regular")
    b.label:SetPoint("BOTTOMLEFT", 0, 11)
    b:SetSize(b.label:GetStringWidth() + 2, 36)
    b:SetPoint("BOTTOMLEFT", x, 0)
    b.under = b:CreateTexture(nil, "OVERLAY")
    b.under:SetHeight(2)
    b.under:SetPoint("BOTTOMLEFT"); b.under:SetPoint("BOTTOMRIGHT")
    T.SetColor(b.under, "gold")
    b:SetScript("OnClick", function() bar:Select(i) end)
    x = x + b:GetWidth() + 20
    bar.tabs[i] = b
  end
  function bar:Select(i)
    for j, b in ipairs(self.tabs) do
      local on = (i == j)
      T.SetColor(b.label, on and "goldText" or "muted")
      b.under:SetShown(on)
    end
    self.selected = i
    if onSelect then onSelect(i) end
  end
  return bar
end

---------------------------------------------------------------------------
-- Virtual list: fixed row height, mouse-wheel scrolling, no templates.
-- list = W.List(parent, rowHeight, buildRow(row), fillRow(row, item, index))
-- list:SetItems(items)
---------------------------------------------------------------------------
function W.List(parent, rowHeight, buildRow, fillRow)
  local list = CreateFrame("Frame", nil, parent)
  list.rows, list.items, list.offset = {}, {}, 0
  list:EnableMouseWheel(true)

  local thumb = list:CreateTexture(nil, "OVERLAY")
  thumb:SetWidth(3)
  T.SetColor(thumb, "line")

  local function visibleCount()
    return math.max(1, math.floor((list:GetHeight() or rowHeight) / rowHeight))
  end

  function list:Refresh()
    local n = visibleCount()
    local maxOff = math.max(0, #self.items - n)
    if self.offset > maxOff then self.offset = maxOff end
    for i = 1, n do
      local row = self.rows[i]
      if not row then
        row = CreateFrame("Button", nil, self)
        row:SetHeight(rowHeight)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
        row:SetPoint("TOPRIGHT", -6, -(i - 1) * rowHeight)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.035)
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
    -- scrollbar thumb
    if #self.items > n then
      local h = self:GetHeight()
      local th = math.max(20, h * n / #self.items)
      thumb:SetHeight(th)
      thumb:ClearAllPoints()
      thumb:SetPoint("TOPRIGHT", 0, -((h - th) * (self.offset / maxOff)))
      thumb:Show()
    else
      thumb:Hide()
    end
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

-- Slider: thin track, gold fill up to a square thumb, value text on the left.
-- W.Slider(parent, get, set, min, max, step, fmt, width)
function W.Slider(parent, get, set, min, max, step, fmt, width)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize((width or 140) + 70, 24)
  local val = W.Text(f, "", 12, "text", "bold", "RIGHT")
  val:SetPoint("LEFT"); val:SetWidth(64)
  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL")
  s:SetSize(width or 140, 14)
  s:SetPoint("RIGHT")
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  local track = s:CreateTexture(nil, "BACKGROUND")
  T.SetColor(track, "line")
  track:SetHeight(4); track:SetPoint("LEFT"); track:SetPoint("RIGHT")
  local thumb = s:CreateTexture(nil, "OVERLAY")
  T.SetColor(thumb, "gold")
  thumb:SetSize(10, 14)
  s:SetThumbTexture(thumb)
  local fill = s:CreateTexture(nil, "ARTWORK")
  T.SetColor(fill, "gold", 0.6)
  fill:SetHeight(4); fill:SetPoint("LEFT")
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
  s:SetScript("OnMouseWheel", function(self, d)
    local v = math.max(min, math.min(max, get() + d * step))
    if v ~= get() then set(v) end
    self:SetValue(v)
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
  local thumb = sf:CreateTexture(nil, "OVERLAY")
  thumb:SetWidth(3)
  T.SetColor(thumb, "line")
  local function update()
    local view = sf:GetHeight() or 0
    local total = child:GetHeight() or 0
    local max = math.max(0, total - view)
    local cur = math.min(sf:GetVerticalScroll() or 0, max)
    sf:SetVerticalScroll(cur)
    if max > 0 and view > 0 then
      local th = math.max(24, view * view / total)
      thumb:SetHeight(th)
      thumb:ClearAllPoints()
      thumb:SetPoint("TOPRIGHT", sf, "TOPRIGHT", -2, -((view - th) * cur / max))
      thumb:Show()
    else
      thumb:Hide()
    end
  end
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
  W.Skin(b, "field", "lineSoft"); b:SetSize(width, 26); b:SetAutoFocus(false)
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
  local w = outer:GetWidth() or 0
  page:SetWidth(w > 0 and w or (860 - 168 - 2))
  return scroll, page
end

---------------------------------------------------------------------------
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
    W.Text(page, title, 16, "text", "bold"):SetPoint("TOPLEFT", PAD, L.y)
    if text then
      local sub = W.Text(page, text, 12, "muted")
      sub:SetPoint("TOPLEFT", PAD, L.y - 24); sub:SetPoint("RIGHT", page, "RIGHT", -PAD, 0); sub:SetWordWrap(true)
    end
    L.y = L.y - (room or 66)
  end

  function L.caps(label)
    L.y = L.y - 6
    W.Caps(page, label):SetPoint("TOPLEFT", PAD, L.y)
    L.y = L.y - 20
  end

  function L.card(label, text, room)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, L.y); row:SetPoint("TOPRIGHT", -PAD, L.y)
    if label then W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10) end
    if text then
      row.desc = W.Text(row, text, 11, "muted")
      row.desc:SetPoint("TOPLEFT", 12, -28); row.desc:SetPoint("RIGHT", -(room or 170), 0)
    end
    L.y = L.y - 60
    return row
  end

  local function switch(row, get, set, after)
    if row.desc then row.desc:SetPoint("RIGHT", -52, 0) end -- a switch is small: let the text run on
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
