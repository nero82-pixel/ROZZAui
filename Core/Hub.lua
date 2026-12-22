-- ROZZAui hub: the main window. Left rail of modules, a page per module.
local _, R = ...
local T, W = R.T, R.W
local Hub = {}
R.Hub = Hub

local WIDTH, HEIGHT = 912, 676
local EDGE, TOP, RAIL_W = 14, 40, 190 -- inside the frame; the strip under the nameplate; the list of pages
Hub.PAGE_W = WIDTH - EDGE * 2 - RAIL_W - 2
R:Movable("hub", { label = "ROZZAui window", window = true, at = { "CENTER", 0, 30 }, db = function() return R.db.ui, "hub" end })

function Hub:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "ROZZAuiHub", UIParent)
  self.frame = f
  f:SetSize(WIDTH, HEIGHT)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:Hide()
  table.insert(UISpecialFrames, "ROZZAuiHub") -- Esc closes it
  W.Window(f, { title = "ROZZAui", alpha = R.db.ui.alpha, close = function() f:Hide() end })

  -- drag it by the nameplate or the strip under it
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(TOP)
  R.Move.Attach("hub", f, bar, f.plate)

  self.reloadBtn = W.Button(bar, "Reload to apply", "primary", function() ReloadUI() end)
  self.reloadBtn:SetPoint("TOPRIGHT", -48, -13)
  self.reloadBtn:SetShown(R.needsReload == true)
  R:Listen("RELOAD_NEEDED", function() self.reloadBtn:Show() end)

  -- the pages, down the left
  local rail = CreateFrame("Frame", nil, f)
  rail:SetPoint("TOPLEFT", EDGE, -TOP)
  rail:SetPoint("BOTTOMLEFT", EDGE, EDGE)
  rail:SetWidth(RAIL_W)
  local rsep = W.Line(rail, false, "line")
  rsep:SetPoint("TOPRIGHT", 0, 24); rsep:SetPoint("BOTTOMRIGHT", 0, -2)
  self.rail = rail
  self.railButtons = {}

  self.railFoot = W.Text(rail, "", 10, "muted")
  self.railFoot:SetPoint("BOTTOMLEFT", 34, 12) -- clear of the frame's corner
  self.railFoot:SetPoint("BOTTOMRIGHT", -8, 12)
  self.railFoot:SetWordWrap(true)
  self.railFoot:SetJustifyV("BOTTOM")

  -- content area
  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", EDGE + RAIL_W + 2, -TOP)
  content:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
  self.content = content
  self.pages = {}

  self:BuildRail()
  f:SetScale(R:FitScale(WIDTH, HEIGHT + 24))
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
  local y = -8
  for i, m in ipairs(self:Entries()) do
    local b = CreateFrame("Button", nil, self.rail)
    b:SetHeight(36)
    b:SetPoint("TOPLEFT", -2, y)
    b:SetPoint("TOPRIGHT", 7, y)
    b.ribbon = W.Nine(b, "ribbon"); b.ribbon:SetShown(false)
    b.icon = W.Emblem(b, m, 28)
    b.icon:SetPoint("LEFT", 14, 0)
    b.label = W.Text(b, m.name, 14, "soft")
    b.label:SetPoint("LEFT", b.icon, "RIGHT", 11, 0)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -14, 4); hl:SetColorTexture(1, 0.85, 0.55, 0.07)
    b:SetScript("OnClick", function() Hub:Open(m.id) end)
    b.id = m.id
    self.railButtons[i] = b
    y = y - 43
  end
end

function Hub:Select(id)
  for _, b in ipairs(self.railButtons) do
    local on = b.id == id
    b.ribbon:SetShown(on)
    T.SetColor(b.label, on and "goldText" or "soft")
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
  self.frame:SetScale(R:FitScale(WIDTH, HEIGHT + 24))
  W.Alpha(self.frame, R.db.ui.alpha)
end
