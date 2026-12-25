-- ROZZAui settings page: modules on/off, appearance, roadmap.
local _, R = ...
local T, W = R.T, R.W

local Settings = { id = "settings", name = "Settings", icon = "settings", order = 1000 }
R.Settings = Settings

local KEEP = { "Auctioneer or Goldwright (prices)", "Bartender4 (action bars)", "VuhDo (raid frames)", "Clique (click casting)", "Spoken (voice-over)" }

local function Card(parent, w, h)
  local c = W.Frame(parent, w, h, "raised", "lineSoft")
  return c
end

function Settings:BuildPage(outer)
  local scroll, page = W.Page(outer)
  local pad = 22
  local head = W.Text(page, "Modules", 24, "goldSoft", "title")
  head:SetPoint("TOPLEFT", pad, -16)
  local sub = W.Text(page, "Each module can be switched off on its own. A module that's off loads nothing.", 12, "muted")
  sub:SetPoint("TOPLEFT", pad, -47)

  -- cards: real modules then planned ones
  local cols, gap = 3, 10
  local width = page:GetWidth()
  local cw = math.floor((width - pad * 2 - gap * (cols - 1)) / cols)
  local items = {}
  for _, m in ipairs(R.moduleList) do table.insert(items, { mod = m }) end
  for _, p in ipairs(R.planned) do table.insert(items, { plan = p }) end

  local cards = {}
  for i, it in ipairs(items) do
    local c = Card(page, cw, 118)
    cards[i] = c
    local m, p = it.mod, it.plan
    local info = m or p
    local icon = m and W.Emblem(c, m, 22) or W.Icon(c, info.icon or "settings", 14, "dim")
    icon:SetPoint("CENTER", c, "TOPLEFT", 23, -20)
    local name = W.Text(c, info.name, 13, m and "text" or "soft", "bold")
    name:SetPoint("LEFT", c, "TOPLEFT", 40, -20); name:SetPoint("RIGHT", c, "TOPRIGHT", -56, -20)
    local desc = W.Text(c, info.desc or "", 11, m and "soft" or "muted")
    desc:SetPoint("TOPLEFT", 12, -37)
    desc:SetWidth(cw - 24)
    desc:SetWordWrap(true)
    desc:SetJustifyV("TOP")
    local rep = W.Text(c, info.replaces and ("Replaces: " .. info.replaces) or "", 10, "muted")
    rep:SetPoint("BOTTOMLEFT", 12, 10)
    rep:SetWidth(cw - 24)
    rep:SetWordWrap(true)
    c.desc, c.rep = desc, info.replaces and rep
    if m then
      local tg = W.Toggle(c, function() return R:IsEnabled(m.id) end, function(v) R:SetEnabled(m.id, v) end)
      tg:SetPoint("TOPRIGHT", -9, -9)
    else
      local tag = W.Tag(c, "planned")
      tag:SetPoint("TOPRIGHT", -12, -12)
    end
  end

  -- appearance
  local low = CreateFrame("Frame", nil, page)
  low:SetSize(width, 10)
  local ay = 0
  local ah = W.Text(low, "Appearance", 17, "goldSoft", "title")
  ah:SetPoint("TOPLEFT", pad, ay)
  local aw = math.floor((width - pad * 2 - gap * 3) / 4)

  local function box(i, label)
    local b = Card(low, aw, 58)
    b:SetPoint("TOPLEFT", pad + (i - 1) * (aw + gap), ay - 28)
    local l = W.Text(b, label, 11, "muted")
    l:SetPoint("TOPLEFT", 10, -9)
    return b
  end

  local b1 = box(1, "UI scale")
  local s1 = W.Stepper(b1, function() return R.db.ui.scale end, function(v)
    R.db.ui.scale = math.floor(v * 100 + 0.5) / 100; R:ApplyAppearance()
  end, 0.05, 0.6, 1.6, function(v) return math.floor(v * 100 + 0.5) .. "%" end)
  s1:SetPoint("BOTTOMLEFT", 10, 8)

  local b2 = box(2, "Window opacity")
  local s2 = W.Stepper(b2, function() return R.db.ui.alpha end, function(v)
    R.db.ui.alpha = math.floor(v * 100 + 0.5) / 100; R:ApplyAppearance()
  end, 0.04, 0.5, 1, function(v) return math.floor(v * 100 + 0.5) .. "%" end)
  s2:SetPoint("BOTTOMLEFT", 10, 8)

  local function toggleBox(i, label, key, after)
    local b = box(i, label)
    local tg = W.Toggle(b, function() return R.db.ui[key] end, function(v) R.db.ui[key] = v; if after then after() end end)
    tg:SetPoint("BOTTOMLEFT", 8, 8)
    local state = W.Text(b, "", 12, "text")
    state:SetPoint("LEFT", tg, "RIGHT", 8, 0)
    local function refresh() state:SetText(R.db.ui[key] and "On" or "Off") end
    tg:HookScript("OnClick", refresh)
    refresh()
  end
  toggleBox(3, "Hide bars in combat", "hideInCombat", function()
    -- apply now, not at the next fight
    local inCombat = InCombatLockdown() and true or false
    if R.Dock.frame then R.Dock:SetCombat(inCombat) end
    if R.Strip.frame then R.Strip:SetCombat(inCombat) end
  end)
  toggleBox(4, "Tuck the side bar away", "dockTucked", function() R.Dock:Apply() end)

  -- keep separate
  local ky = ay - 28 - 58 - 22
  local kh = W.Text(low, "Keep as separate addons", 17, "goldSoft", "title")
  kh:SetPoint("TOPLEFT", pad, ky)
  local x, cy = pad, ky - 28
  for _, name in ipairs(KEEP) do
    local chip = W.Chip(low, name)
    if x > pad and x + chip:GetWidth() > width - pad then x, cy = pad, cy - 28 end
    chip:SetPoint("TOPLEFT", x, cy)
    chip:EnableMouse(false)
    x = x + chip:GetWidth() + 8
  end

  local move = W.Button(low, "Move everything", "primary", function() R.Move.Start() end)
  move:SetPoint("TOPRIGHT", low, "TOPLEFT", width - pad, ay + 6)
  move:SetScript("OnEnter", function(s) W.Tip(s, "Move everything", { "Shows a box for each alert, meter and bar, so you can drag them all in one go." }) end)
  move:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local foot = W.Text(low, "/rozza opens this window, /rozza move moves things.  Shift-drag also moves the dock and the info strip.  v" .. R.version, 10, "muted")
  foot:SetPoint("TOPLEFT", pad, cy - 36)

  -- A row is as tall as its longest text needs. Measured again whenever the page
  -- shows: a font can finish loading late, and then the lines break elsewhere
  local function lay()
    local y = -74
    for first = 1, #cards, cols do
      local tall = 0
      for i = first, math.min(first + cols - 1, #cards) do
        local c = cards[i]
        tall = math.max(tall, 37 + c.desc:GetStringHeight() + (c.rep and c.rep:GetStringHeight() + 9 or 0) + 13)
      end
      tall = math.ceil(tall)
      for i = first, math.min(first + cols - 1, #cards) do
        cards[i]:SetHeight(tall)
        cards[i]:ClearAllPoints()
        cards[i]:SetPoint("TOPLEFT", pad + (i - first) * (cw + gap), y)
      end
      y = y - tall - gap
    end
    y = y + gap - 20
    low:ClearAllPoints()
    low:SetPoint("TOPLEFT", 0, y)
    scroll:SetContentHeight(-y - (cy - 36) + 30)
  end
  self.cards = cards
  lay()
  R:After(0, lay)
  outer:HookScript("OnShow", function() lay(); R:After(0, lay) end)
end
