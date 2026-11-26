-- ROZZAui info strip: a slim pill at the top of the screen.
-- Modules add slots with R.Strip:AddSlot(id, { order, text = fn, onClick = fn, tooltip = fn(lines) })
local _, R = ...
local T, W = R.T, R.W
local Strip = { slots = {} }
R.Strip = Strip

function Strip:AddSlot(id, def)
  def.id = id
  def.order = def.order or 100
  table.insert(self.slots, def)
  table.sort(self.slots, function(a, b) return a.order < b.order end)
  if self.frame then self:Layout() end
end

function Strip:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "ROZZAuiStrip", UIParent, "BackdropTemplate")
  self.frame = f
  f:SetHeight(26)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  W.Skin(f, "bg", "line", 0.82)
  f:SetPoint("TOP", UIParent, "TOP", R.db.ui.stripX, R.db.ui.stripY)
  f:SetScale(R.db.ui.scale)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local cx = (self:GetLeft() + self:GetRight()) / 2 - UIParent:GetWidth() / 2 / self:GetScale()
    local top = self:GetTop() - UIParent:GetTop() / self:GetScale()
    R.db.ui.stripX, R.db.ui.stripY = math.floor(cx), math.floor(top)
    self:ClearAllPoints()
    self:SetPoint("TOP", UIParent, "TOP", R.db.ui.stripX, R.db.ui.stripY)
  end)

  self.cells, self.seps = {}, {}
  self:Layout()
  C_Timer.NewTicker(1, function() Strip:Update() end)
  self:Apply()
end

function Strip:Layout()
  local f = self.frame
  for _, c in ipairs(self.cells) do c:Hide() end
  for _, s in ipairs(self.seps) do s:Hide() end
  local x = 4
  for i, slot in ipairs(self.slots) do
    local cell = self.cells[i]
    if not cell then
      cell = CreateFrame("Button", nil, f)
      cell:SetHeight(26)
      cell.text = W.Text(cell, "", 11, "soft")
      cell.text:SetPoint("LEFT", 10, 0)
      local hl = cell:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.04)
      cell:RegisterForDrag("LeftButton")
      cell:SetScript("OnDragStart", function() f:GetScript("OnDragStart")(f) end)
      cell:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
      self.cells[i] = cell
    end
    cell.slot = slot
    cell:SetScript("OnClick", function() if cell.slot.onClick then cell.slot.onClick() end end)
    cell:SetScript("OnEnter", function(self)
      if self.slot.tooltip then
        local lines = {}
        local ok, title = pcall(self.slot.tooltip, lines)
        if ok then W.Tip(self, title or self.slot.id, lines, "ANCHOR_BOTTOM") end
      end
    end)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if i > 1 then
      local sep = self.seps[i]
      if not sep then
        sep = f:CreateTexture(nil, "ARTWORK")
        sep:SetSize(1, 12)
        T.SetColor(sep, "line")
        self.seps[i] = sep
      end
      sep:ClearAllPoints()
      sep:SetPoint("LEFT", f, "LEFT", x, 0)
      sep:Show()
      x = x + 1
    end
    cell:ClearAllPoints()
    cell:SetPoint("LEFT", f, "LEFT", x, 0)
    cell:Show()
    cell.x = x
  end
  self:Update()
end

function Strip:Update()
  if not self.frame or not self.frame:IsShown() then return end
  local x = 4
  for i, slot in ipairs(self.slots) do
    local cell = self.cells[i]
    if cell then
      local ok, txt = pcall(slot.text)
      cell.text:SetText(ok and txt or "?")
      local w = cell.text:GetStringWidth() + 20
      cell:SetWidth(w)
      if i > 1 then
        self.seps[i]:ClearAllPoints()
        self.seps[i]:SetPoint("LEFT", self.frame, "LEFT", x, 0)
        x = x + 1
      end
      cell:ClearAllPoints()
      cell:SetPoint("LEFT", self.frame, "LEFT", x, 0)
      x = x + w
    end
  end
  self.frame:SetWidth(math.max(40, x + 4))
end

function Strip:Apply()
  if not self.frame then return end
  local show = R.db.ui.showStrip and #self.slots > 0 and not self.combatHidden
  self.frame:SetShown(show)
  self.frame:SetScale(R.db.ui.scale)
  if show then self:Update() end
end

function Strip:SetCombat(inCombat)
  self.combatHidden = inCombat and R.db.ui.hideInCombat
  self:Apply()
end
