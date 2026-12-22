-- ROZZAui dock: a leather strap of module emblems on the right screen edge.
-- Tucked mode leaves only half the crest showing; it slides out on mouse over.
local _, R = ...
local T, W = R.T, R.W
local Dock = {}
R.Dock = Dock

local BTN, STEP, WIDTH, HEAD = 46, 43, 50, 31 -- a socket, socket to socket, the strap, room under the crest

R:Movable("dock", { label = "Dock", shift = true, fix = "TOPRIGHT", note = "Drag it up or down the edge.",
  get = function() return "TOPRIGHT", "TOPRIGHT", -10, R.db.ui.dockY end,
  set = function(_, y) R.db.ui.dockY = y end,
  clear = function() R.db.ui.dockY = R.defaults.ui.dockY end,
  after = function() Dock:PlaceTab() end })

function Dock:PlaceTab()
  if not self.tab then return end
  self.tab:ClearAllPoints()
  self.tab:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, R.db.ui.dockY - 20)
end

function Dock:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "ROZZAuiDock", UIParent)
  self.frame = f
  -- above action bars and the info strip, so nothing invisible sits over the
  -- icons and takes their clicks
  f:SetFrameStrata("HIGH")
  f:SetFrameLevel(20)
  f:SetToplevel(true)
  W.Skin(f, "bg", "line", 0.94)
  f:SetScale(R.db.ui.scale)

  local cap = CreateFrame("Frame", nil, f) -- over the strap's frame
  cap:SetAllPoints(); cap:EnableMouse(false); cap:SetFrameLevel(f:GetFrameLevel() + 8)
  W.Art(cap, "crest", 62):SetPoint("CENTER", f, "TOP", 0, -1)

  self.buttons = {}
  local y = -HEAD
  local entries = R.Hub:Entries()
  for _, m in ipairs(entries) do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(BTN, BTN)
    b:SetFrameLevel(f:GetFrameLevel() + 8)
    b:SetPoint("TOP", 0, y)
    b.plain = W.Art(b, "socket_plain", BTN, "BACKGROUND"); b.plain:SetPoint("CENTER")
    b.lit = W.Art(b, "socket_lit", BTN, "BACKGROUND"); b.lit:SetPoint("CENTER"); b.lit:Hide()
    b.icon = W.Emblem(b, m, 23)
    b.icon:SetPoint("CENTER")
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function(_, button)
      if button == "RightButton" and m.OnDockRightClick then m:OnDockRightClick()
      elseif m.OnDockClick then m:OnDockClick()
      else R.Hub:Toggle(m.id) end
    end)
    b:SetScript("OnEnter", function(self)
      self.plain:Hide(); self.lit:Show()
      local lines = { m.dockHint or "Click to open" }
      if m.DockTooltip then R:Try(m.name .. " tooltip", m.DockTooltip, m, lines) end
      W.Tip(self, m.name, lines, "ANCHOR_LEFT")
      Dock:Wake()
    end)
    b:SetScript("OnLeave", function(self)
      self.lit:Hide(); self.plain:Show()
      GameTooltip:Hide()
      Dock:Sleep()
    end)
    table.insert(self.buttons, b)
    y = y - STEP
  end
  f:SetSize(WIDTH, -y + 11)
  f:SetClampRectInsets(-7, 7, 30, -7)
  f:SetScale(R:FitScale(nil, f:GetHeight() + 40))

  -- move with Shift + drag (vertical only)
  f:EnableMouse(true)
  R.Move.Attach("dock", f)
  f:SetScript("OnEnter", function() Dock:Wake() end)
  f:SetScript("OnLeave", function() Dock:Sleep() end)

  -- tucked tab
  local tab = CreateFrame("Button", nil, UIParent)
  self.tab = tab
  tab:SetSize(32, 60)
  tab:SetFrameStrata("HIGH")
  W.Art(tab, "crest", 62):SetPoint("CENTER", tab, "RIGHT", 2, 0)
  tab:SetScript("OnEnter", function() Dock:Wake() end)
  tab:SetScript("OnClick", function() R.db.ui.dockTucked = false; Dock:Apply() end)

  self:Apply()
end

function Dock:Apply()
  if not self.frame then return end
  local tucked = R.db.ui.dockTucked
  self.frame:SetShown(not tucked and not self.combatHidden)
  self.tab:SetShown(tucked and not self.combatHidden)
  self.frame:SetScale(R:FitScale(nil, self.frame:GetHeight() + 40))
  self:PlaceTab()
end

-- Tucked mode: show while the mouse is near, hide shortly after it leaves.
function Dock:Wake()
  if not R.db.ui.dockTucked or self.combatHidden then return end
  if self.sleepTimer then self.sleepTimer:Cancel(); self.sleepTimer = nil end
  self.frame:Show()
end

function Dock:Sleep()
  if not R.db.ui.dockTucked then return end
  if self.sleepTimer then self.sleepTimer:Cancel() end
  self.sleepTimer = C_Timer.NewTimer(0.6, function()
    self.sleepTimer = nil
    if not self.frame:IsMouseOver() then self.frame:Hide() end
  end)
end

function Dock:SetCombat(inCombat)
  self.combatHidden = inCombat and R.db.ui.hideInCombat
  self:Apply()
end
