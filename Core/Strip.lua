-- ROZZAui info strip: a slim pill at the top of the screen.
-- Modules add slots with R.Strip:AddSlot(id, { order, text = fn, onClick = fn, tooltip = fn(lines) })
-- text is asked for every second; every = n asks every n seconds instead, and
-- R.Strip:Dirty(id) at the next second (for something an event tells you about).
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

function Strip:Dirty(id)
  for _, s in ipairs(self.slots) do if s.id == id then s.wait = nil end end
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
  R:Every(1, function() Strip:Update() end)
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
    cell.slot, cell.shown = slot, nil
    slot.wait = nil
    cell:SetScript("OnClick", function() if cell.slot.onClick then cell.slot.onClick() end end)
    cell:SetScript("OnEnter", function(self)
      if self.slot.tooltip then
        local lines = {}
        local ok, title = R:Try("info strip " .. self.slot.id .. " tooltip", self.slot.tooltip, lines)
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
  self:Update(true)
end

-- Only what changed is touched; all = everything afresh
function Strip:Update(all)
  if not self.frame or not self.frame:IsShown() then return end
  -- now and then measure it all again: a font can finish loading late
  self.ticks = (self.ticks or 0) + 1
  if self.ticks >= 30 then self.ticks, all = 0, true end
  local moved = all
  for i, slot in ipairs(self.slots) do
    local cell = self.cells[i]
    if cell then
      slot.wait = (slot.wait or 1) - 1
      if all or slot.wait <= 0 then
        slot.wait = slot.every or 1
        local ok, txt = R:Try("info strip " .. slot.id, slot.text)
        txt = ok and txt or "?"
        if all or cell.shown ~= txt then
          cell.shown = txt
          cell.text:SetText(txt)
          local w = cell.text:GetStringWidth() + 20
          if w ~= cell.w then cell.w = w; cell:SetWidth(w); moved = true end
        end
      end
    end
  end
  if not moved then return end
  local x = 4
  for i in ipairs(self.slots) do
    local cell = self.cells[i]
    if cell then
      local w = cell.w or 20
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
  if show then self:Update(true) end
end

function Strip:SetCombat(inCombat)
  self.combatHidden = inCombat and R.db.ui.hideInCombat
  self:Apply()
end
