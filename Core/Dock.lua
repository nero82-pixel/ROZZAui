-- ROZZAui dock: a slim strip of module icons on the right screen edge.
-- Tucked mode shrinks it to a thin gold tab that slides out on mouse over.
local _, R = ...
local T, W = R.T, R.W
local Dock = {}
R.Dock = Dock

local BTN, PAD = 34, 5

R:Movable("dock", { label = "Dock", shift = true, fix = "TOPRIGHT", note = "Drag it up or down the edge.",
  get = function() return "TOPRIGHT", "TOPRIGHT", 1, R.db.ui.dockY end,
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
  local f = CreateFrame("Frame", "ROZZAuiDock", UIParent, "BackdropTemplate")
  self.frame = f
  -- above action bars and the info strip, so nothing invisible sits over the
  -- icons and takes their clicks
  f:SetFrameStrata("HIGH")
  f:SetFrameLevel(20)
  f:SetToplevel(true)
  W.Skin(f, "bg", "line", 0.82)
  f:SetScale(R.db.ui.scale)

  local grip = f:CreateTexture(nil, "ARTWORK")
  grip:SetSize(22, 3)
  grip:SetPoint("TOP", 0, -7)
  T.SetColor(grip, "gold")

  self.buttons = {}
  local y = -16
  local entries = R.Hub:Entries()
  for _, m in ipairs(entries) do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(BTN, BTN)
    b:SetFrameLevel(f:GetFrameLevel() + 2)
    b:SetPoint("TOP", 0, y)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0, 0, 0, 0)
    b.icon = W.Icon(b, m.icon or "settings", 18, "muted")
    b.icon:SetPoint("CENTER")
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function(_, button)
      if button == "RightButton" and m.OnDockRightClick then m:OnDockRightClick()
      elseif m.OnDockClick then m:OnDockClick()
      else R.Hub:Toggle(m.id) end
    end)
    b:SetScript("OnEnter", function(self)
      self.bg:SetColorTexture(T.c.goldBg[1], T.c.goldBg[2], T.c.goldBg[3], 1)
      self.icon:SetVertexColor(T.c.goldSoft[1], T.c.goldSoft[2], T.c.goldSoft[3])
      local lines = { m.dockHint or "Click to open" }
      if m.DockTooltip then R:Try(m.name .. " tooltip", m.DockTooltip, m, lines) end
      W.Tip(self, m.name, lines, "ANCHOR_LEFT")
      Dock:Wake()
    end)
    b:SetScript("OnLeave", function(self)
      self.bg:SetColorTexture(0, 0, 0, 0)
      local c = T.c.muted
      self.icon:SetVertexColor(c[1], c[2], c[3])
      GameTooltip:Hide()
      Dock:Sleep()
    end)
    table.insert(self.buttons, b)
    y = y - BTN - 2
  end
  f:SetSize(BTN + PAD * 2, -y + PAD)
  f:SetScale(R:FitScale(nil, -y + PAD))

  -- move with Shift + drag (vertical only)
  f:EnableMouse(true)
  R.Move.Attach("dock", f)
  f:SetScript("OnEnter", function() Dock:Wake() end)
  f:SetScript("OnLeave", function() Dock:Sleep() end)

  -- tucked tab
  local tab = CreateFrame("Button", nil, UIParent)
  self.tab = tab
  tab:SetSize(8, 64)
  tab:SetFrameStrata("HIGH")
  local tt = tab:CreateTexture(nil, "ARTWORK")
  tt:SetPoint("TOPRIGHT"); tt:SetPoint("BOTTOMRIGHT")
  tt:SetWidth(5)
  T.SetColor(tt, "gold")
  tab:SetScript("OnEnter", function() Dock:Wake() end)
  tab:SetScript("OnClick", function() R.db.ui.dockTucked = false; Dock:Apply() end)

  self:Apply()
end

function Dock:Apply()
  if not self.frame then return end
  local tucked = R.db.ui.dockTucked
  self.frame:SetShown(not tucked and not self.combatHidden)
  self.tab:SetShown(tucked and not self.combatHidden)
  self.frame:SetScale(R:FitScale(nil, self.frame:GetHeight()))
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
