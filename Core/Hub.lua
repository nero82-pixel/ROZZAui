-- ROZZAui hub: the main window. Left rail of modules, a page per module.
local _, R = ...
local T, W = R.T, R.W
local Hub = {}
R.Hub = Hub

local RAIL_W, TITLE_H = 168, 44

function Hub:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "ROZZAuiHub", UIParent, "BackdropTemplate")
  self.frame = f
  f:SetSize(860, 660)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  W.Skin(f, "bg", "line", R.db.ui.alpha)
  local pos = R.db.ui.hub
  if pos.point then
    f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
  else
    f:SetPoint("CENTER", 0, 40)
  end
  f:SetMovable(true)
  f:EnableMouse(true)
  f:Hide()
  table.insert(UISpecialFrames, "ROZZAuiHub") -- Esc closes it

  -- title bar
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1)
  bar:SetHeight(TITLE_H)
  W.Fill(bar, "bar"):SetAllPoints()
  local sep = W.Line(bar, true, "lineSoft")
  sep:SetPoint("BOTTOMLEFT"); sep:SetPoint("BOTTOMRIGHT")
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() f:StartMoving() end)
  bar:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    local p, _, rp, x, y = f:GetPoint()
    pos.point, pos.relPoint, pos.x, pos.y = p, rp, x, y
  end)

  local logo = W.Frame(bar, 22, 22, "bar", "gold")
  logo:SetPoint("LEFT", 14, 0)
  local lt = W.Text(logo, "R", 13, "gold", "title", "CENTER")
  lt:SetPoint("CENTER", 0, 0)

  local word = W.Text(bar, "ROZZA" .. T.Hex("muted", "ui"), 15, "goldText", "title")
  word:SetPoint("LEFT", logo, "RIGHT", 10, 0)
  local slash = W.Text(bar, "/", 13, "dim")
  slash:SetPoint("LEFT", word, "RIGHT", 10, 0)
  self.title = W.Text(bar, "", 13, "text", "bold")
  self.title:SetPoint("LEFT", slash, "RIGHT", 10, 0)

  local close = W.IconButton(bar, "close", 28, function() f:Hide() end, "Close")
  close:SetPoint("RIGHT", -8, 0)

  self.reloadBtn = W.Button(bar, "Reload to apply", "primary", function() ReloadUI() end)
  self.reloadBtn:SetPoint("RIGHT", close, "LEFT", -8, 0)
  self.reloadBtn:SetShown(R.needsReload == true)
  R:Listen("RELOAD_NEEDED", function() self.reloadBtn:Show() end)

  -- rail
  local rail = CreateFrame("Frame", nil, f)
  rail:SetPoint("TOPLEFT", 1, -TITLE_H - 1)
  rail:SetPoint("BOTTOMLEFT", 1, 1)
  rail:SetWidth(RAIL_W)
  W.Fill(rail, "rail"):SetAllPoints()
  local rsep = W.Line(rail, false, "lineSoft")
  rsep:SetPoint("TOPRIGHT"); rsep:SetPoint("BOTTOMRIGHT")
  self.rail = rail
  self.railButtons = {}

  self.railFoot = W.Text(rail, "", 10, "muted")
  self.railFoot:SetPoint("BOTTOMLEFT", 12, 12)
  self.railFoot:SetPoint("BOTTOMRIGHT", -12, 12)
  self.railFoot:SetWordWrap(true)
  self.railFoot:SetJustifyV("BOTTOM")

  -- content area
  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", rail, "TOPRIGHT", 0, 0)
  content:SetPoint("BOTTOMRIGHT", -1, 1)
  self.content = content
  self.pages = {}

  self:BuildRail()
  f:SetScale(R:FitScale(860, 660))
end

function Hub:Entries()
  local list = {}
  for _, m in ipairs(R.moduleList) do
    if m.BuildPage and R:IsEnabled(m.id) then table.insert(list, m) end
  end
  table.insert(list, R.Settings)
  return list
end

function Hub:BuildRail()
  local y = -10
  for i, m in ipairs(self:Entries()) do
    local b = CreateFrame("Button", nil, self.rail)
    b:SetHeight(32)
    b:SetPoint("TOPLEFT", 8, y)
    b:SetPoint("TOPRIGHT", -8, y)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.icon = W.Icon(b, m.icon or "settings", 14, "muted")
    b.icon:SetPoint("LEFT", 10, 0)
    b.label = W.Text(b, m.name, 12, "soft")
    b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.04)
    b:SetScript("OnClick", function() Hub:Open(m.id) end)
    b.id = m.id
    self.railButtons[i] = b
    y = y - 34
  end
end

function Hub:Select(id)
  for _, b in ipairs(self.railButtons) do
    local on = b.id == id
    b.bg:SetColorTexture(T.c.selBg[1], T.c.selBg[2], T.c.selBg[3], on and 1 or 0)
    T.SetColor(b.label, on and "goldText" or "soft")
    local c = on and T.c.gold or T.c.muted
    b.icon:SetVertexColor(c[1], c[2], c[3])
  end
end

function Hub:Open(id)
  self:Build()
  local entries = self:Entries()
  local m = id and (R.modules[id] or (id == "settings" and R.Settings))
  -- a module with no page, or one that's switched off, has nothing to show
  if m and m ~= R.Settings and not (m.BuildPage and R:IsEnabled(m.id)) then m = nil end
  m = m or entries[1]
  if not m then return end
  for pid, page in pairs(self.pages) do page:SetShown(pid == m.id) end
  local page = self.pages[m.id]
  if not page then
    page = CreateFrame("Frame", nil, self.content)
    page:SetAllPoints()
    self.pages[m.id] = page
    local ok, err = pcall(m.BuildPage, m, page)
    if not ok then
      R:Error(m.name .. " page", err)
      local e = W.Text(page, "This page hit an error: " .. tostring(err), 12, "loss")
      e:SetPoint("TOPLEFT", 18, -18); e:SetWidth(560); e:SetWordWrap(true)
    end
  end
  page:Show()
  self:SetFooter("")
  if page.OnShow then R:Try(m.name .. " page", page.OnShow, page) end
  self.current = m.id
  self.title:SetText(m.name)
  self:Select(m.id)
  self.frame:Show()
  self.frame:Raise()
end

function Hub:Toggle(id)
  self:Build()
  if self.frame:IsShown() and (not id or self.current == id) then
    self.frame:Hide()
  else
    self:Open(id or self.current)
  end
end

function Hub:SetFooter(text)
  if self.railFoot then self.railFoot:SetText(text or "") end
end

function Hub:ApplyAppearance()
  if not self.frame then return end
  self.frame:SetScale(R:FitScale(860, 660))
  self.frame:SetBackdropColor(T.c.bg[1], T.c.bg[2], T.c.bg[3], R.db.ui.alpha)
end
