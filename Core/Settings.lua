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
  local head = W.Text(page, "Modules", 16, "text", "bold")
  head:SetPoint("TOPLEFT", pad, -20)
  local sub = W.Text(page, "Each module can be switched off on its own. A module that's off loads nothing.", 12, "muted")
  sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)

  -- cards: real modules then planned ones
  local cols, gap = 3, 10
  local width = page:GetWidth()
  local cw = math.floor((width - pad * 2 - gap * (cols - 1)) / cols)
  local ch = 104
  local items = {}
  for _, m in ipairs(R.moduleList) do table.insert(items, { mod = m }) end
  for _, p in ipairs(R.planned) do table.insert(items, { plan = p }) end

  local lastY
  for i, it in ipairs(items) do
    local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
    local c = Card(page, cw, ch)
    local y = -70 - row * (ch + gap)
    c:SetPoint("TOPLEFT", pad + col * (cw + gap), y)
    lastY = y - ch
    local m, p = it.mod, it.plan
    local info = m or p
    local icon = W.Icon(c, info.icon or "settings", 14, m and "gold" or "dim")
    icon:SetPoint("TOPLEFT", 12, -12)
    local name = W.Text(c, info.name, 13, m and "text" or "soft", "bold")
    name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    local desc = W.Text(c, info.desc or "", 11, m and "soft" or "muted")
    desc:SetPoint("TOPLEFT", 12, -34)
    desc:SetPoint("TOPRIGHT", -12, -34)
    desc:SetWordWrap(true)
    desc:SetJustifyV("TOP")
    desc:SetHeight(44)
    local rep = W.Text(c, info.replaces and ("Replaces: " .. info.replaces) or "", 10, "muted")
    rep:SetPoint("BOTTOMLEFT", 12, 10)
    rep:SetPoint("BOTTOMRIGHT", -12, 10)
    if m then
      local tg = W.Toggle(c, function() return R:IsEnabled(m.id) end, function(v) R:SetEnabled(m.id, v) end)
      tg:SetPoint("TOPRIGHT", -12, -11)
    else
      local tag = W.Tag(c, "planned")
      tag:SetPoint("TOPRIGHT", -12, -12)
    end
  end

  -- appearance
  local ay = (lastY or -70) - 22
  local ah = W.Text(page, "Appearance", 13, "text", "bold")
  ah:SetPoint("TOPLEFT", pad, ay)
  local aw = math.floor((width - pad * 2 - gap * 3) / 4)

  local function box(i, label)
    local b = Card(page, aw, 58)
    b:SetPoint("TOPLEFT", pad + (i - 1) * (aw + gap), ay - 22)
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
    tg:SetPoint("BOTTOMLEFT", 10, 12)
    local state = W.Text(b, "", 12, "text")
    state:SetPoint("LEFT", tg, "RIGHT", 8, 0)
    local function refresh() state:SetText(R.db.ui[key] and "On" or "Off") end
    tg:HookScript("OnClick", refresh)
    refresh()
  end
  toggleBox(3, "Hide dock + strip in combat", "hideInCombat", function()
    -- apply now, not at the next fight
    local inCombat = InCombatLockdown() and true or false
    if R.Dock.frame then R.Dock:SetCombat(inCombat) end
    if R.Strip.frame then R.Strip:SetCombat(inCombat) end
  end)
  toggleBox(4, "Tuck dock to a thin tab", "dockTucked", function() R.Dock:Apply() end)

  -- keep separate
  local ky = ay - 22 - 58 - 22
  local kh = W.Text(page, "Keep as separate addons", 13, "text", "bold")
  kh:SetPoint("TOPLEFT", pad, ky)
  local x = pad
  for _, name in ipairs(KEEP) do
    local chip = W.Chip(page, name)
    chip:SetPoint("TOPLEFT", x, ky - 22)
    chip:EnableMouse(false)
    x = x + chip:GetWidth() + 8
  end

  local move = W.Button(page, "Move everything", "primary", function() R.Move.Start() end)
  move:SetPoint("TOPRIGHT", page, "TOPLEFT", width - pad, ay + 6)
  move:SetScript("OnEnter", function(s) W.Tip(s, "Move everything", { "Shows a box for each alert, meter and bar, so you can drag them all in one go." }) end)
  move:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local foot = W.Text(page, "/rozza opens this window, /rozza move moves things.  Shift-drag also moves the dock and the info strip.  v" .. R.version, 10, "muted")
  foot:SetPoint("TOPLEFT", pad, ky - 22 - 22 - 26)
  scroll:SetContentHeight(-(ky - 22 - 22 - 26) + 30)
end

-- Roadmap cards (not loaded, shown in Settings)
R:Planned("Fishing", "fishing", "Double-click to cast, auto lure, catch log per zone.", "ForeverFishing")
R:Planned("Graphics", "graphics", "Extra graphics settings and presets in one panel.", "Forever Graphics Enhancer")
