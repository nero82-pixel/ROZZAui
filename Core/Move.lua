-- Everything you can move: one place for dragging, saving and resetting, and the
-- "Move everything" mode (/rozza move, or the button in Settings).
--
-- A module says what it has when it loads:
--   R:Movable("threat", {
--     label  = "Threat meter",
--     module = "threat",                              -- skipped while that module is off
--     db     = function() return M.db, "pos" end,     -- where its spot is saved: table, key
--     at     = { "BOTTOMRIGHT", -330, 240 },          -- where it starts (point, x, y), or function(frame)
--     build  = function() M:Build() end,              -- optional: makes the frame, for move mode
--     on     = function() return M.db.on end,         -- optional: left out of move mode when false
--   })
-- and when it makes the frame: R.Move.Attach("threat", frame [, handles])
-- Also: shift (only moves with Shift held), window (dragged by its title bar, no
-- box in move mode), fix (always saved from this point), free (may hang off the
-- screen), quiet (an alert: takes no clicks, except while its test turns the mouse
-- on), size (w, h of its box, when the frame is no guide), extent (function: w, h of
-- a faint outline), after (called once placed), and get/set/clear in place of db.
local _, R = ...
local T, W = R.T, R.W
local Move = { list = {}, byId = {} }
R.Move = Move

function R:Movable(id, def)
  def.id = id
  Move.byId[id] = def
  table.insert(Move.list, def)
  return def
end

---------------------------------------------------------------------------
-- Saved spots: { point, relative point, x, y }. Before 1.13.0 some were saved
-- as { point =, relPoint =, x =, y = }; those still work.
---------------------------------------------------------------------------
local function Saved(d)
  if d.get then return d.get() end
  local t, k = d.db()
  local p = t and t[k]
  if type(p) ~= "table" then return nil end
  if p[1] then return p[1], p[2], p[3], p[4] end
  if p.point then return p.point, p.relPoint, p.x, p.y end
end

function Move.Place(id)
  local d = Move.byId[id]
  local f = d and d.frame
  if not f then return end
  f:ClearAllPoints()
  local p, rp, x, y = Saved(d)
  if p then f:SetPoint(p, UIParent, rp or p, x or 0, y or 0)
  elseif type(d.at) == "function" then d.at(f)
  else f:SetPoint(d.at[1], UIParent, d.at[1], d.at[2], d.at[3]) end
  if d.after then d.after() end
end

local function Locked(f) return InCombatLockdown() and f:IsProtected() end

-- Its size against the screen's (frames have their own scale)
local function ScaleOf(f) return f:GetEffectiveScale() / UIParent:GetEffectiveScale() end

-- Save where the frame is now, or that plus dx, dy (in screen units)
local function Keep(d, dx, dy)
  local f = d.frame
  local s = ScaleOf(f)
  local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
  if not (l and r and t and b) then return end
  local sl, sr, st, sb = UIParent:GetLeft() / s, UIParent:GetRight() / s, UIParent:GetTop() / s, UIParent:GetBottom() / s
  local cx, cy = (l + r) / 2 + (dx or 0) / s, (t + b) / 2 + (dy or 0) / s
  local w, h = r - l, t - b
  -- from the nearest edge or corner, so it stays put when the screen size changes
  local point = d.fix
  if not point then
    local across, up = (cx - sl) / (sr - sl), (cy - sb) / (st - sb)
    point = (up > 2 / 3 and "TOP" or up < 1 / 3 and "BOTTOM" or "") .. (across < 1 / 3 and "LEFT" or across > 2 / 3 and "RIGHT" or "")
    if point == "" then point = "CENTER" end
  end
  local x = point:find("LEFT") and cx - w / 2 - sl or point:find("RIGHT") and cx + w / 2 - sr or cx - (sl + sr) / 2
  local y = point:find("TOP") and cy + h / 2 - st or point:find("BOTTOM") and cy - h / 2 - sb or cy - (st + sb) / 2
  x, y = math.floor(x + 0.5), math.floor(y + 0.5)
  if d.set then d.set(x, y)
  else
    local db, k = d.db()
    db[k] = { point, point, x, y }
  end
  Move.Place(d.id)
end

-- Give a frame its spot and let it be dragged (by handles, if it isn't dragged itself)
function Move.Attach(id, f, ...)
  local d = Move.byId[id]
  d.frame = f
  f:SetMovable(true)
  if not d.free then f:SetClampedToScreen(true) end
  for _, handle in ipairs(select("#", ...) > 0 and { ... } or { f }) do
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
      if (d.shift and not IsShiftKeyDown()) or Locked(f) then return end
      d.dragging = true
      f:StartMoving()
    end)
    handle:SetScript("OnDragStop", function()
      if not d.dragging then return end
      d.dragging = nil
      f:StopMovingOrSizing()
      if Locked(f) then return end
      Keep(d)
    end)
    -- last, so nothing above turns it back on: an alert that takes the mouse is
    -- an invisible box that swallows clicks and camera turning
    handle:EnableMouse(not d.quiet)
  end
  Move.Place(id)
end

function Move.Reset(id)
  local d = Move.byId[id]
  if d.clear then d.clear()
  else
    local db, k = d.db()
    if db then db[k] = {} end
  end
  Move.Place(id)
end

function Move.ResetAll()
  if InCombatLockdown() then R:Print("positions can be reset after combat.") return false end
  for _, d in ipairs(Move.list) do R:Try("reset " .. d.label, Move.Reset, d.id) end
  Move.Sync()
  return true
end

---------------------------------------------------------------------------
-- Move everything: a labelled box over each piece, shown or not
---------------------------------------------------------------------------
local function Box(d)
  if d.box then return d.box end
  local b = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  b:SetFrameStrata("DIALOG")
  W.Skin(b, "goldBg", "gold", 0.75)
  b:SetMovable(true); b:SetClampedToScreen(true)
  b:EnableMouse(true); b:RegisterForDrag("LeftButton")
  b.label = W.Text(b, d.label, 12, "goldText", "bold", "CENTER")
  b.label:SetShadowOffset(1, -1)
  if d.extent then
    b.outline = CreateFrame("Frame", nil, b, "BackdropTemplate")
    W.Skin(b.outline, "goldBg", "gold", 0)
    b.outline:SetPoint("CENTER"); b.outline:SetAlpha(0.45); b.outline:EnableMouse(false)
  end
  b:SetScript("OnDragStart", function(s)
    s.fromX, s.fromY = s:GetCenter()
    GameTooltip:Hide()
    s:StartMoving()
  end)
  b:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local x, y = s:GetCenter()
    if x and s.fromX and not Locked(d.frame) then Keep(d, x - s.fromX, y - s.fromY) end
    Move.Sync()
  end)
  b:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" and not Locked(d.frame) then Move.Reset(d.id); Move.Sync() end
  end)
  b:SetScript("OnEnter", function(s) W.Tip(s, d.label, { d.note or "Drag to move it.", "Right-click to put it back where it started." }, "ANCHOR_TOP") end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:Hide()
  d.box = b
  return b
end

-- Put a box over its piece. False when the piece has no place on screen yet
local function Cover(d)
  local f, b = d.frame, d.box
  local s = ScaleOf(f)
  local l, r, t, bt = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
  if not (l and r and t and bt) then return false end
  local w = d.size and d.size[1] or math.max(36, (r - l) * s)
  local h = d.size and d.size[2] or math.max(22, (t - bt) * s)
  b:SetSize(w, h)
  b:SetFrameLevel(math.max(2, 200 - math.floor(w * h / 400))) -- small ones on top
  b:ClearAllPoints()
  b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (l + r) / 2 * s - UIParent:GetLeft(), (t + bt) / 2 * s - UIParent:GetBottom())
  b.label:ClearAllPoints()
  if b.label:GetStringWidth() + 8 <= w then b.label:SetPoint("CENTER") else b.label:SetPoint("TOP", b, "BOTTOM", 0, -3) end
  if b.outline then b.outline:SetSize(d.extent()) end
  return true
end

-- Boxes back over their pieces (moving one can take others along)
function Move.Sync()
  if not Move.active then return end
  for _, d in ipairs(Move.list) do
    if d.box and d.box.used then d.box:SetShown(Cover(d)) end
  end
end

local function Panel()
  if Move.panel then return Move.panel end
  local p = CreateFrame("Frame", "ROZZAuiMove", UIParent, "BackdropTemplate")
  Move.panel = p
  W.Skin(p, "bg", "gold", 0.96)
  p:SetSize(410, 112)
  p:SetPoint("CENTER", UIParent, "CENTER", 0, -290)
  p:SetFrameStrata("FULLSCREEN_DIALOG")
  p:SetMovable(true); p:SetClampedToScreen(true)
  p:EnableMouse(true); p:RegisterForDrag("LeftButton")
  p:SetScript("OnDragStart", function(s) s:StartMoving() end)
  p:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  W.Text(p, "Move everything", 18, "goldSoft", "title"):SetPoint("TOPLEFT", 18, -14)
  W.Text(p, "Drag a box to move it. Right-click one to put it back.", 12, "muted"):SetPoint("TOPLEFT", 18, -40)
  local done = W.Button(p, "Done", "primary", function() p:Hide() end, 80)
  done:SetPoint("BOTTOMRIGHT", -16, 15)
  W.Button(p, "Reset everything", "secondary", function()
    if Move.ResetAll() then R:Print("everything is back where it started.") end
  end, 130):SetPoint("RIGHT", done, "LEFT", -8, 0)
  p:Hide()
  p:SetScript("OnHide", function() Move.Stop() end) -- Done, Esc or combat
  table.insert(UISpecialFrames, "ROZZAuiMove")
  return p
end

function Move.Start()
  if InCombatLockdown() then R:Print("you can move things after combat.") return end
  if Move.active then return end
  Move.active = true
  if R.Hub.frame then R.Hub.frame:Hide() end -- it would cover half of them
  for _, d in ipairs(Move.list) do
    local use = not d.window and (not d.module or R:IsEnabled(d.module))
    if use and d.on then
      local ok, on = R:Try("move " .. d.label, d.on)
      use = ok and on
    end
    if use and d.build then R:Try("move " .. d.label, d.build) end
    use = use and d.frame ~= nil
    if use then Box(d) end
    if d.box then d.box.used = use and true or false end
  end
  Move.Sync()
  Panel():Show()
end

function Move.Stop()
  if not Move.active then return end
  Move.active = nil
  for _, d in ipairs(Move.list) do if d.box then d.box:Hide() end end
  GameTooltip:Hide()
  if Move.panel:IsShown() then Move.panel:Hide() end
end

R:On("PLAYER_REGEN_DISABLED", function()
  if Move.active then Move.Stop(); R:Print("combat started, so moving is off. /rozza move to carry on after.") end
end)
