-- ROZZAui info strip: a slim leather plate at the top of the screen.
-- Modules add slots with R.Strip:AddSlot(id, { order, text = fn, onClick = fn, tooltip = fn(lines) })
-- text is asked for every second; every = n asks every n seconds instead, and
-- R.Strip:Dirty(id) at the next second (for something an event tells you about).
-- A text of false hides the slot. hold = true: it only gets wider while it shows,
-- so a number changing every second doesn't jiggle the whole strip. Any other value
-- does the same until it changes: then the slot may shrink once.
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

R:Movable("strip", { label = "Info strip", shift = true, fix = "TOP",
  on = function() return R.db.ui.showStrip and #Strip.slots > 0 end,
  get = function() return "TOP", "TOP", R.db.ui.stripX, R.db.ui.stripY end,
  set = function(x, y) R.db.ui.stripX, R.db.ui.stripY = x, y end,
  clear = function() R.db.ui.stripX, R.db.ui.stripY = R.defaults.ui.stripX, R.defaults.ui.stripY end })

local HEIGHT, ENDS = 34, 10 -- ENDS: clear of the corners (and the warlock's globes, which sit over them)

function Strip:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "ROZZAuiStrip", UIParent)
  self.frame = f
  f:SetHeight(HEIGHT)
  f:SetFrameStrata("MEDIUM")
  W.Skin(f, "plate", "line", 0.94)
  f:SetScale(R.db.ui.scale)
  f:EnableMouse(true)
  R.Move.Attach("strip", f)

  self.cells, self.seps = {}, {}
  self:Layout()
  R:Every(1, function() Strip:Update() end)
  self:Apply()
end

function Strip:Layout()
  local f = self.frame
  for _, c in ipairs(self.cells) do c:Hide() end
  for _, s in ipairs(self.seps) do s:Hide() end
  local x = ENDS
  for i, slot in ipairs(self.slots) do
    local cell = self.cells[i]
    if not cell then
      cell = CreateFrame("Button", nil, f)
      cell:SetHeight(HEIGHT - 6)
      cell.text = W.Text(cell, "", 12, "soft")
      cell.text:SetPoint("LEFT", 10, 0)
      local hl = cell:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(); hl:SetColorTexture(1, 0.85, 0.55, 0.07)
      cell:RegisterForDrag("LeftButton")
      cell:SetScript("OnDragStart", function() f:GetScript("OnDragStart")(f) end)
      cell:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
      self.cells[i] = cell
    end
    cell.slot, cell.shown, cell.w = slot, nil, nil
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
        sep:SetSize(1, 16)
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
        if not (ok and txt == false) then txt = ok and txt or "?" end
        if all or cell.shown ~= txt then
          cell.shown = txt
          cell:SetShown(txt and true or false)
          cell.text:SetText(txt or "")
          local w = txt and cell.text:GetStringWidth() + 20 or 0
          if slot.hold and txt and cell.held == slot.hold then w = math.max(w, cell.w or 0) end
          cell.held = txt and slot.hold
          if w ~= cell.w then cell.w = w; cell:SetWidth(w); moved = true end
        end
      end
    end
  end
  if not moved then return end
  local x, any = ENDS, false
  for i in ipairs(self.slots) do
    local cell = self.cells[i]
    local on = cell and cell.shown ~= false
    if i > 1 then self.seps[i]:SetShown(on and any) end
    if on then
      local w = cell.w or 20
      if any then
        self.seps[i]:ClearAllPoints()
        self.seps[i]:SetPoint("LEFT", self.frame, "LEFT", x, 0)
        x = x + 1
      end
      cell:ClearAllPoints()
      cell:SetPoint("LEFT", self.frame, "LEFT", x, 0)
      x, any = x + w, true
    end
  end
  self.frame:SetWidth(math.max(60, x + ENDS))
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
