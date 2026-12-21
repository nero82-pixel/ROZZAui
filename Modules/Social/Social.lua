-- Social: thank people who buff you, and an emote wheel on a key.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret

local M = R:NewModule("social", {
  name = "Social",
  icon = "social",
  order = 40,
  desc = "Thanks people who buff you (rate-limited) and an emote wheel on the ` key.",
  replaces = "TFTB, EmoteForever",
  defaults = { thank = true, skipGroup = false, cooldown = 30, perPerson = 600, minDuration = 60, thankEveryone = false, gap = 5, perMinute = 6, thankEmotes = { THANK = true, SALUTE = true, CHEER = true, APPLAUD = true }, wheelKey = "`", bindWheel = true },
})

-- The wheel, clockwise from the top
M.WHEEL = {
  { token = "THANK", label = "Thank you" },
  { token = "CHEER", label = "Cheer" },
  { token = "CHARGE", label = "Charge" },
  { token = "OPENFIRE", label = "Fire" },
  { token = "APPLAUD", label = "Applaud" },
  { token = "CRY", label = "Cry" },
  { token = "BEG", label = "Beg" },
  { token = "WAVE", label = "Wave" },
  { token = "DANCE", label = "Dance" },
  { token = "POINT", label = "Point" },
  { token = "FLEX", label = "Flex" },
}

local function Plain(v) return v ~= nil and not IsSecret(v) end

local function Emote(token, target)
  if C_ChatInfo and C_ChatInfo.PerformEmote then
    if target == nil then return pcall(C_ChatInfo.PerformEmote, token) end
    return pcall(C_ChatInfo.PerformEmote, token, target)
  elseif DoEmote then
    return pcall(DoEmote, token, target)
  end
end

---------------------------------------------------------------------------
-- Thank for buffs
---------------------------------------------------------------------------
local function AurasSecret()
  return C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() or false
end

-- casting or channeling: an emote would cancel it (a secret answer counts as busy)
local function Busy()
  local c = UnitCastingInfo and UnitCastingInfo("player")
  local ch = UnitChannelInfo and UnitChannelInfo("player")
  return (c ~= nil) or (ch ~= nil)
end

local function IsPlayerGUID(g) return type(g) == "string" and g:sub(1, 7) == "Player-" end

-- Who cast this aura on you: unit token (if we have one) and a name
local function Caster(aura)
  local unit = aura.sourceUnit
  local guid
  if unit then
    if not Plain(unit) then return nil end
    guid = UnitGUID(unit)
  elseif aura.auraInstanceID and Plain(aura.auraInstanceID) and C_UnitAuras and C_UnitAuras.GetAuraCasterGUID then
    local ok, g = pcall(C_UnitAuras.GetAuraCasterGUID, "player", aura.auraInstanceID)
    if ok then guid = g end
  end
  if not Plain(guid) or not IsPlayerGUID(guid) then return nil end
  if guid == UnitGUID("player") then return nil end
  local name
  if unit then
    name = GetUnitName and GetUnitName(unit, true) or UnitName(unit)
  elseif UnitNameFromGUID then
    name = UnitNameFromGUID(guid)
  end
  if not Plain(name) then name = nil end
  return unit, name, guid
end

-- Rate limits, saved so a /reload doesn't reset them (wall-clock seconds):
--   cooldown   one thank at most every N seconds, whoever it's for
--   perPerson  the same player is thanked at most once per N seconds
--   minDuration buffs shorter than this aren't thanked. Paladin auras, totems and
--              other buffs with no duration re-apply every time you step back in
--              range, so without this they'd look like a fresh buff each time.
-- A random one of the emotes picked on the Social page (Thank if none are).
M.THANK_EMOTES = { { "THANK", "Thank" }, { "SALUTE", "Salute" }, { "CHEER", "Cheer" }, { "APPLAUD", "Applaud" }, { "BOW", "Bow" }, { "WAVE", "Wave" } }
local function ThankEmote()
  local pool = {}
  for _, e in ipairs(M.THANK_EMOTES) do if M.db.thankEmotes and M.db.thankEmotes[e[1]] then table.insert(pool, e[1]) end end
  if #pool == 0 then return "THANK" end
  return pool[math.random(#pool)]
end

-- Buffs that get recast all the time, on everyone nearby: never thanked.
M.IGNORE = {
  ["Battle Shout"] = true, ["Commanding Shout"] = true, ["Demoralizing Shout"] = true,
  ["Rallying Cry"] = true, ["Trueshot Aura"] = true,
}

local function Thanked()
  R.char.thanked = R.char.thanked or {}
  return R.char.thanked
end

function M:CanThank(guid, now)
  local db = self.db
  if R.char.lastThank and now - R.char.lastThank < (db.cooldown or 30) then return false end
  local t = guid and Thanked()[guid]
  if t and now - t < (db.perPerson or 600) then return false end
  return true
end

-- "Thank everyone" mode: each person once (per-person limit), spaced out by a
-- short gap and capped per minute. People who buff you during the gap wait in a
-- small queue; anyone still waiting after 20 seconds is let go.
local QUEUE_MAX, QUEUE_TTL = 5, 20
M.queue = {}

local function RecentCount(now)
  local list = R.char.thankTimes or {}
  local keep = {}
  for _, t in ipairs(list) do if now - t < 60 then table.insert(keep, t) end end
  R.char.thankTimes = keep
  return #keep
end

local function Record(guid, now)
  R.char.lastThank = now
  R.char.thankTimes = R.char.thankTimes or {}
  table.insert(R.char.thankTimes, now)
  if guid then
    local list = Thanked()
    list[guid] = now
    for g, t in pairs(list) do if now - t > 86400 then list[g] = nil end end
  end
end

function M:Drain()
  if self.drainTimer then return end
  local db = self.db
  while #self.queue > 0 do
    local now = time()
    local q = self.queue[1]
    local t = Thanked()[q.guid]
    if now - q.at > QUEUE_TTL or (q.guid and t and now - t < (db.perPerson or 600)) then
      table.remove(self.queue, 1) -- too old, or thanked meanwhile
    else
      local wait = 0
      if R.char.lastThank then wait = math.max(wait, (db.gap or 5) - (now - R.char.lastThank)) end
      if RecentCount(now) >= (db.perMinute or 6) then
        wait = math.max(wait, 60 - (now - R.char.thankTimes[1]))
      end
      if InCombatLockdown() or Busy() then wait = math.max(wait, 2) end
      if wait > 0 then
        self.drainTimer = C_Timer.NewTimer(wait + 0.1, function() M.drainTimer = nil; M:Drain() end)
        return
      end
      table.remove(self.queue, 1)
      local target = q.name
      if q.unit and UnitGUID(q.unit) == q.guid then target = q.unit end
      Record(q.guid, now)
      Emote(ThankEmote(), target or q.unit)
    end
  end
end

function M:OnAura(unit, info)
  if unit ~= "player" or not self.db.thank then return end
  if InCombatLockdown() or AurasSecret() then return end
  if not info or not Plain(info.isFullUpdate) or info.isFullUpdate then return end
  local added = info.addedAuras
  if not added or not Plain(added) then return end
  local now = time()
  local everyone = self.db.thankEveryone
  if not everyone and R.char.lastThank and now - R.char.lastThank < (self.db.cooldown or 30) then return end
  local minDur = self.db.minDuration or 60
  for _, aura in ipairs(added) do
    local dur = aura.duration
    if Plain(aura.isHelpful) and aura.isHelpful and Plain(dur) and type(dur) == "number" and dur >= minDur
       and not M.IGNORE[Plain(aura.name) and aura.name or ""] then
      local u, name, guid = Caster(aura)
      local skip = self.db.skipGroup and u and (UnitInParty(u) or UnitInRaid(u))
      if (name or u) and not skip then
        if everyone then
          local t = guid and Thanked()[guid]
          local queued = false
          for _, q in ipairs(self.queue) do if q.guid == guid then queued = true end end
          if not queued and not (t and now - t < (self.db.perPerson or 600)) and #self.queue < QUEUE_MAX then
            table.insert(self.queue, { unit = u, name = name, guid = guid, at = now })
          end
        elseif self:CanThank(guid, now) then
          if Busy() then return end
          Record(guid, now)
          Emote(ThankEmote(), u or name)
          return
        end
      end
    end
  end
  if everyone and #self.queue > 0 then self:Drain() end
end

---------------------------------------------------------------------------
-- Emote wheel: hold the key, point at an emote, let go
---------------------------------------------------------------------------
local RADIUS, DEAD = 118, 34

function M:BuildWheel()
  if self.wheel then return end
  local f = CreateFrame("Frame", "ROZZAuiEmoteWheel", UIParent)
  self.wheel = f
  f:SetSize(RADIUS * 2 + 120, RADIUS * 2 + 60)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:Hide()

  -- faint backing ring
  f.disc = f:CreateTexture(nil, "BACKGROUND")
  f.disc:SetTexture(T.Icon("dot"))
  f.disc:SetSize(RADIUS * 2 + 70, RADIUS * 2 + 70)
  f.disc:SetPoint("CENTER")
  f.disc:SetVertexColor(T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.82)

  -- centre label
  f.center = W.Text(f, "", 14, "goldText", "bold", "CENTER")
  f.center:SetPoint("CENTER")
  f.hint = W.Text(f, "", 10, "muted", "regular", "CENTER")
  f.hint:SetPoint("TOP", f.center, "BOTTOM", 0, -4)

  f.slots = {}
  local n = #self.WHEEL
  for i, e in ipairs(self.WHEEL) do
    local a = math.rad(90 - (i - 1) * 360 / n) -- clockwise from the top
    local s = CreateFrame("Frame", nil, f, "BackdropTemplate")
    W.Skin(s, "raised", "line", 0.95)
    s.text = W.Text(s, e.label, 12, "soft", "bold", "CENTER")
    s.text:SetPoint("CENTER")
    s:SetSize(s.text:GetStringWidth() + 22, 28)
    s:SetPoint("CENTER", f, "CENTER", math.cos(a) * RADIUS, math.sin(a) * RADIUS)
    s.angle = (90 - (i - 1) * 360 / n) % 360
    s.entry = e
    f.slots[i] = s
  end

  f:SetScript("OnUpdate", R:Guard("emote wheel", function() M:TrackWheel() end))
end

function M:Select(i)
  local f = self.wheel
  if self.sel == i and self.selInit then return end
  self.sel, self.selInit = i, true
  for j, s in ipairs(f.slots) do
    local on = j == i
    local bg, ln = T.c[on and "goldBg" or "raised"], T.c[on and "gold" or "line"]
    s:SetBackdropColor(bg[1], bg[2], bg[3], 0.95)
    s:SetBackdropBorderColor(ln[1], ln[2], ln[3], 1)
    T.SetColor(s.text, on and "goldSoft" or "soft")
  end
  f.center:SetText(i and f.slots[i].entry.label or "")
  f.hint:SetText(i and "release to emote" or "point at an emote")
end

function M:TrackWheel()
  local f = self.wheel
  local scale = f:GetEffectiveScale()
  local x, y = GetCursorPosition()
  x, y = x / scale - f.cx, y / scale - f.cy
  if (x * x + y * y) < DEAD * DEAD then self:Select(nil); return end
  local ang = math.deg((math.atan2 or math.atan)(y, x)) % 360
  local best, bestD
  for i, s in ipairs(f.slots) do
    local d = math.abs(((ang - s.angle) + 180) % 360 - 180)
    if not bestD or d < bestD then best, bestD = i, d end
  end
  self:Select(best)
end

function M:OpenWheel()
  self:BuildWheel()
  local f = self.wheel
  local scale = f:GetEffectiveScale()
  local x, y = GetCursorPosition()
  f.cx, f.cy = x / scale, y / scale
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", f.cx, f.cy)
  self.selInit = false
  self:Select(nil)
  f:Show()
end

function M:CloseWheel(perform)
  local f = self.wheel
  if not f or not f:IsShown() then return end
  f:Hide()
  local i = self.sel
  self.sel = nil
  if perform and i then
    -- no target given: the game uses your current target (players, NPCs and pets)
    Emote(f.slots[i].entry.token)
  end
end

-- Key binding (Bindings.xml): runs on press and release
function ROZZAui_EmoteWheel(keystate)
  if not R:IsEnabled("social") then return end
  if keystate == "down" then M:OpenWheel() else M:CloseWheel(true) end
end
BINDING_HEADER_ROZZAUI = "ROZZAui"
BINDING_NAME_ROZZAUI_EMOTEWHEEL = "Emote wheel (hold)"

function M:ApplyBinding()
  if InCombatLockdown() then self.bindPending = true; return end
  self.bindOwner = self.bindOwner or CreateFrame("Frame")
  ClearOverrideBindings(self.bindOwner)
  if self.db.bindWheel and self.db.wheelKey then
    SetOverrideBinding(self.bindOwner, false, self.db.wheelKey, "ROZZAUI_EMOTEWHEEL")
  end
end

---------------------------------------------------------------------------
-- Hub page
---------------------------------------------------------------------------
function M:BuildPage(outer)
  local scroll, page = W.Scroll(outer)
  scroll:SetAllPoints()
  page:SetWidth((outer:GetWidth() and outer:GetWidth() > 0) and outer:GetWidth() or (860 - 168 - 2))
  local PAD, y = 22, -20
  W.Text(page, "Social", 16, "text", "bold"):SetPoint("TOPLEFT", PAD, y)
  y = y - 40
  local function card(label, desc, get, set)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    W.Text(row, desc, 11, "muted"):SetPoint("TOPLEFT", 12, -28)
    W.Toggle(row, get, set):SetPoint("RIGHT", -12, 0)
    y = y - 60
  end
  card("Thank people who buff you", "A /thank emote at whoever buffed you. Never in combat or mid-cast, and only for buffs of a minute or more.",
    function() return M.db.thank end, function(v) M.db.thank = v end)
  local function stepper(label, desc, key, steps, unit)
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, label, 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    W.Text(row, desc, 11, "muted"):SetPoint("TOPLEFT", 12, -28)
    local function idx()
      for i, v in ipairs(steps) do if v >= (M.db[key] or steps[1]) then return i end end
      return #steps
    end
    local function fmt(i)
      local v = steps[i]
      if unit then return v .. " " .. unit end
      return v < 60 and (v .. " sec") or (v % 60 == 0 and (math.floor(v / 60) .. " min") or (string.format("%.1f min", v / 60)))
    end
    local st = W.Stepper(row, idx, function(i) M.db[key] = steps[i] end, 1, 1, #steps, fmt)
    st:SetWidth(120); st:SetPoint("RIGHT", -12, 0)
    y = y - 60
  end
  do
    local row = W.Frame(page, 10, 52, "raised", "lineSoft")
    row:SetPoint("TOPLEFT", PAD, y); row:SetPoint("TOPRIGHT", -PAD, y)
    W.Text(row, "Thank with", 12, "text", "bold"):SetPoint("TOPLEFT", 12, -10)
    W.Text(row, "A random one of these each time.", 11, "muted"):SetPoint("TOPLEFT", 12, -28)
    local prev
    for i = #M.THANK_EMOTES, 1, -1 do
      local id, label = M.THANK_EMOTES[i][1], M.THANK_EMOTES[i][2]
      local c
      c = W.Chip(row, label, function()
        M.db.thankEmotes = M.db.thankEmotes or {}
        M.db.thankEmotes[id] = not M.db.thankEmotes[id] or nil
        c:SetActive(M.db.thankEmotes[id] and true or false)
      end)
      c:SetActive(M.db.thankEmotes and M.db.thankEmotes[id] and true or false)
      if prev then c:SetPoint("RIGHT", prev, "LEFT", -4, 0) else c:SetPoint("RIGHT", -12, 0) end
      prev = c
    end
    y = y - 60
  end
  card("Thank everyone", "On: each person who buffs you gets their own thank, a few seconds apart, never more than the limit below. Off: one thank at a time.",
    function() return M.db.thankEveryone end, function(v) M.db.thankEveryone = v end)
  stepper("When thanking everyone, at most", "Thanks in any one minute. They're always at least 5 seconds apart.", "perMinute", { 2, 3, 4, 6, 8, 10 }, "a minute")
  stepper("Otherwise, one thank every", "With Thank everyone off, however many people buff you.", "cooldown", { 30, 60, 120, 300, 600 })
  stepper("Same person again after", "Someone who keeps buffing you is thanked once, not every time.", "perPerson", { 300, 600, 1800, 3600 })
  card("Skip your group", "Don't thank party or raid members for their buffs.",
    function() return M.db.skipGroup end, function(v) M.db.skipGroup = v end)
  card("Emote wheel on the ` key", "Hold ` , point at an emote and let go. It plays at your target if you have one.",
    function() return M.db.bindWheel end, function(v) M.db.bindWheel = v; M:ApplyBinding() end)

  local lh = W.Text(page, "On the wheel", 13, "text", "bold"); lh:SetPoint("TOPLEFT", PAD, y - 6)
  local x, row = PAD, 0
  for _, e in ipairs(M.WHEEL) do
    local chip = W.Chip(page, e.label)
    chip:EnableMouse(false)
    if x + chip:GetWidth() > 640 then x = PAD; row = row + 1 end
    chip:SetPoint("TOPLEFT", x, y - 30 - row * 28)
    x = x + chip:GetWidth() + 6
  end
  local note = W.Text(page, "You can also bind it to another key in Options > Key Bindings > AddOns > ROZZAui.", 11, "muted")
  note:SetPoint("TOPLEFT", PAD, y - 30 - (row + 1) * 28 - 8)
  scroll:SetContentHeight(-(y - 30 - (row + 1) * 28 - 8) + 40)
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  R:OnUnit("player", "UNIT_AURA", function(unit, info) M:OnAura(unit, info) end)
  R:On("PLAYER_REGEN_ENABLED", function() if M.bindPending then M.bindPending = false; M:ApplyBinding() end end)
  R:On("PLAYER_REGEN_DISABLED", function() M:CloseWheel(false) end)
  self:ApplyBinding()

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  for _, other in ipairs({ "TFTB", "EmoteForever" }) do
    if isLoaded and isLoaded(other) then
      R:Print(other .. " is still enabled. ROZZAui Social replaces it; disable it to avoid double emotes.")
    end
  end
end
