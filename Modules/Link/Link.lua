-- ROZZAlink (module id "link"): two ROZZAuis in the same group find each other and talk.
--
-- Nothing to press. Joining a group (or loading in while in one) says hello on
-- the group's hidden addon channel; a ROZZAui that hears it answers, and from
-- then on each knows the other's XP, flight and whether they're in a fight, shown on
-- a small bar of its own under the info strip while you're linked. They also
-- fill in what the other is missing: flight times and herb and ore spots. What
-- was shared stays when the group ends.
--
-- Messages are short plain texts, fields split by "~", the first two always the
-- kind and the sender's id:
--   S id ask guid name class level xp from to gone known fight   how you're doing
--   R id to since          send me what you've learned since then (your clock)
--   T id to key secs ...   flight times
--   N id to map kind name spots   nodes, eight digits a spot
--   E id to stamp n        that was all of it, n messages
-- to is one ROZZAui's id, or * for all.
--
-- The two of them are often on different versions, and must still link. So:
--   * never change what a field or kind means, their order, or PREFIX
--   * new field: at the end of its message, and do without it when it's missing
--   * something new to share: a new kind (older ones skip kinds they don't know),
--     not counted in E's n, which is T and N only
-- The "link: other versions" test holds the 2.1.0 messages. Never edit those.
local _, R = ...
local T, W = R.T, R.W

local NAME = "ROZZAlink\226\132\162" -- with a trademark sign

local M = R:NewModule("link", {
  name = NAME,
  icon = "social",
  order = 47,
  desc = "Links by itself with a friend who has ROZZAui when you group up: their XP and flight on a bar under the info strip, flight times and map nodes shared.",
  defaults = { got = {} }, -- got[id] = how far we have their flight times and nodes
})

local PREFIX = "ROZZAui"
local GROUP = { PARTY = true, RAID = true, INSTANCE_CHAT = true } -- never listen to a stranger's whisper
local PACE = 1.1    -- seconds between messages; the game allows about one a second
local BEAT = 30     -- say how you're doing at least this often
local QUIET = 100   -- not heard for this long: no longer linked
local LONGEST = 240 -- letters in a message (the game's limit is 255)
local TRIES = 3     -- ask again when some of it went missing
local PATIENCE = 45 -- ...or when nothing came for this long

M.peers = {} -- id -> { name, class, level, xp, guid, heard, flight = { from, to, start, known } }
M.queue = {}
M.linked = {} -- ids announced in chat this session

---------------------------------------------------------------------------
-- Small things
---------------------------------------------------------------------------
-- What the game says; nil for an error or anything hidden from addons
local function Ask(fn, ...)
  if not fn then return end
  local ok, a = pcall(fn, ...)
  if ok and not R.IsSecret(a) then return a end
end

-- Safe to send, and safe to show when it came from someone else
local function Clean(s) return (tostring(s or ""):gsub("[~|%c]", ""):sub(1, 60)) end

local function Split(s)
  local out = {}
  for f in (s .. "~"):gmatch("(.-)~") do out[#out + 1] = f end
  return out
end

-- Tells this copy of ROZZAui from the others, the same on all your characters
function M:Id()
  if not self.db.id then self.db.id = string.format("%04x%04x", math.random(0, 65535), math.random(0, 65535)) end
  return self.db.id
end

function M:Channel()
  if LE_PARTY_CATEGORY_INSTANCE and Ask(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
  if Ask(IsInRaid) then return "RAID" end
  if Ask(IsInGroup) then return "PARTY" end
end

---------------------------------------------------------------------------
-- Sending: one message at a time, so the game never drops any
---------------------------------------------------------------------------
function M:Send(first, ...)
  local msg = table.concat({ ... }, "~")
  if first then table.insert(self.queue, 1, msg) else table.insert(self.queue, msg) end
end

-- Was it taken? "wait" = not now, try the same one later
local function Post(msg, channel)
  local C = C_ChatInfo
  if not (C and C.SendAddonMessage) then return "no" end
  if Ask(C.InChatMessagingLockdown) then return "wait", "messages are blocked right now" end
  local ok, res = pcall(C.SendAddonMessage, PREFIX, msg, channel)
  if not ok then return "no", tostring(res) end
  if R.IsSecret(res) or res == nil or res == true or res == 0 then return "sent" end
  if res == 3 or res == 8 or res == 11 then return "wait", "result " .. res end -- too fast, or blocked in a fight
  return "no", "result " .. tostring(res)
end

function M:Pump()
  local channel = self:Channel()
  if not channel then return end
  local now = GetTime()
  if next(self.peers) then
    self:Tidy(now)
    if now - (self.said or 0) >= BEAT then self.tell = true end
  end
  if not (self.tell or self.queue[1]) then return end
  local status = self.tell
  local how, why = Post(status and self:Status() or self.queue[1], channel)
  self.sent = now
  self.last = how .. (why and (" (" .. why .. ")") or "")
  if how == "wait" then return end
  if status then self.tell, self.ask, self.said = nil, nil, now else table.remove(self.queue, 1) end
end

---------------------------------------------------------------------------
-- How you're doing
---------------------------------------------------------------------------
function M:Status()
  local xp, max = Ask(UnitXP, "player"), Ask(UnitXPMax, "player")
  local done = Ask(IsPlayerAtEffectiveMaxLevel)
  local pct = not done and xp and max and max > 0 and math.floor(100 * xp / max) or ""
  local who = R.BagData and R.BagData.Me and R.BagData.Me()
  local _, class = UnitClass("player")
  local FL, f = R.modules.flight, R.char.flight
  local from, to, gone, known = "", "", "", ""
  if f and f.start and f.to then
    from, to = Clean(f.from), Clean(f.to)
    gone = string.format("%d", math.max(0, FL.Now() - f.start))
    known = f.from and FL:Known(f.from, f.to)
    known = known and string.format("%d", known) or ""
  end
  return table.concat({ "S", self:Id(), self.ask and "1" or "0", Clean(Ask(UnitGUID, "player")),
    Clean(type(who) == "string" and who or Ask(UnitName, "player")), Clean(class), Ask(UnitLevel, "player") or "", pct,
    from, to, gone, known, self.fight and "1" or "0" }, "~")
end

function M:Hello() self.tell, self.ask = true, true end
-- now = don't wait for the next turn, if the last message is long enough ago
function M:Tell(now)
  if not next(self.peers) then return end
  self.tell = true
  if now and GetTime() - (self.sent or 0) >= PACE then self:Pump() end
end

---------------------------------------------------------------------------
-- Who's there
---------------------------------------------------------------------------
-- That character's unit in your group; second result: the game won't say who's who
function M:Unit(guid)
  if guid == "" then return nil, true end
  local raid = Ask(IsInRaid)
  for i = 1, raid and 40 or 4 do
    local unit = (raid and "raid" or "party") .. i
    if Ask(UnitExists, unit) then
      local g = Ask(UnitGUID, unit)
      if not g then return nil, true end
      if g == guid then return unit end
    end
  end
end

-- Still in your group and online? Yes when the game won't say
function M:Here(guid)
  local unit, unsure = self:Unit(guid)
  if not unit then return unsure or false end
  return Ask(UnitIsConnected, unit) ~= false
end

-- Fighting? They tell us, and near you the game knows it too
function M:Fighting(p)
  if p.fight then return true end
  local unit = self:Unit(p.guid)
  return unit and Ask(UnitAffectingCombat, unit) and true or false
end

function M:Drop(id)
  self.peers[id] = nil
  self:Unqueue(id)
end

-- Take back what's waiting to go to one of them; data = only the flight times and nodes
function M:Unqueue(id, data)
  for i = #self.queue, 1, -1 do
    local f = Split(self.queue[i])
    if f[3] == id and not (data and f[1] == "R") then table.remove(self.queue, i) end
  end
end

function M:Tidy(now)
  for id, p in pairs(self.peers) do
    if now - p.heard > QUIET or not self:Here(p.guid) then self:Drop(id)
    elseif p.wait and now - p.wait > PATIENCE then self:Want(id) end
  end
end

-- The group changed. Only someone new is worth a hello
function M:Roster()
  if not self:Channel() then
    self.peers, self.queue, self.tell, self.ask, self.size = {}, {}, nil, nil, 0
    return
  end
  self:Tidy(GetTime())
  local size = Ask(GetNumGroupMembers) or 0
  if size > (self.size or 0) then self:Hello() end
  self.size = size
end

---------------------------------------------------------------------------
-- Flight times and nodes
---------------------------------------------------------------------------
-- Spots of one kind in one zone, as many to a message as fit
local function Pack(target, map, kind, name, spots, out)
  local head = table.concat({ "N", M:Id(), target, map, kind == "herb" and "h" or "o", Clean(name) }, "~") .. "~"
  local line = head
  for _, n in ipairs(spots) do
    if #line + 8 > LONGEST then out[#out + 1] = line; line = head end
    line = line .. string.format("%04d%04d", math.floor(n.x * 9999 + 0.5), math.floor(n.y * 9999 + 0.5))
  end
  if line ~= head then out[#out + 1] = line end
end

-- Everything of our own since then (what a friend gave us isn't passed on)
function M:SendAll(target, since)
  self:Unqueue(target, true) -- asked again: start over
  local out, stamp = {}, time()
  local head = table.concat({ "T", self:Id(), target }, "~")
  local line = head
  for key, t in pairs(R.db.flightTimes or {}) do
    if not t.shared and (t.at or 0) >= since then
      local add = string.format("~%s~%d", tostring(key):gsub("[~|%c]", ""), t.secs)
      if #line + #add > LONGEST and line ~= head then out[#out + 1] = line; line = head end
      if #head + #add <= LONGEST then line = line .. add end
    end
  end
  if line ~= head then out[#out + 1] = line end
  for map, list in pairs(R.modules.nodes.db.nodes) do
    local by = {}
    for _, n in ipairs(list) do
      if not n.shared and (n.added or 0) >= since then
        local k = n.kind .. n.name
        by[k] = by[k] or { kind = n.kind, name = n.name }
        table.insert(by[k], n)
      end
    end
    for _, b in pairs(by) do Pack(target, map, b.kind, b.name, b, out) end
  end
  for _, l in ipairs(out) do table.insert(self.queue, l) end
  self:Send(false, "E", self:Id(), target, string.format("%d", stamp), #out)
end

function M:Want(id)
  local p = self.peers[id]
  p.tries, p.wait = (p.tries or 0) + 1, nil
  if p.tries > TRIES then return end
  p.count, p.wait = 0, GetTime()
  self:Send(true, "R", self:Id(), id, string.format("%d", self.db.got[id] or 0))
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local On = {}

function On.S(id, f)
  local p = M.peers[id]
  local new = not p
  p = p or { flights = 0, nodes = 0 }
  p.heard, p.guid, p.name, p.class = GetTime(), f[4] or "", Clean(f[5]), f[6]
  p.level, p.xp = tonumber(f[7]), tonumber(f[8])
  p.fight = f[13] == "1"
  local gone = tonumber(f[11])
  if gone and Clean(f[10]) ~= "" then
    p.flight = { from = Clean(f[9]), to = Clean(f[10]), start = GetTime() - gone, known = tonumber(f[12]) }
  else
    p.flight = nil
  end
  M.peers[id] = p
  if f[3] == "1" or new then M:Tell() end
  if new then
    if not M.linked[id] then
      M.linked[id] = true
      R:Print(NAME .. " connected with " .. M.Name(p) .. ".")
    end
    M:Want(id)
  end
  M:Draw()
end

function On.R(_, f, id) M:SendAll(id, tonumber(f[4]) or 0) end

function On.T(p, f)
  R.db.flightTimes = R.db.flightTimes or {}
  for i = 4, #f - 1, 2 do
    local key, secs = f[i]:gsub("[|%c]", ""), tonumber(f[i + 1])
    if key:find(" > ", 1, true) and secs and secs >= 5 and secs <= 3600 and not R.db.flightTimes[key] then
      R.db.flightTimes[key] = { secs = secs, at = time(), shared = p.name }
      p.flights = p.flights + 1
    end
  end
end

function On.N(p, f)
  local map, kind, name = tonumber(f[4]), f[5] == "h" and "herb" or f[5] == "o" and "ore", Clean(f[6])
  if not (map and kind and name ~= "") then return end
  local N, any = R.modules.nodes, false
  for x, y in (f[7] or ""):gmatch("(%d%d%d%d)(%d%d%d%d)") do
    if N:AddShared(map, kind, name, tonumber(x) / 9999, tonumber(y) / 9999, p.name) then
      p.nodes, any = p.nodes + 1, true
    end
  end
  if any then N:Refresh() end
end

function On.E(p, f, id)
  local stamp, n = tonumber(f[4]), tonumber(f[5])
  if not (stamp and n) then return end
  if p.count ~= n then M:Want(id) return end -- some went missing
  M.db.got[id], p.wait = stamp, nil
  if p.flights + p.nodes > 0 then
    R:Print(string.format("%s got %d flight %s and %d herb and ore %s from %s.", NAME, p.flights, p.flights == 1 and "time" or "times",
      p.nodes, p.nodes == 1 and "spot" or "spots", M.Name(p)))
  end
  p.flights, p.nodes = 0, 0
end

function M:Hear(text)
  local f = Split(text)
  local kind, id = f[1], f[2]
  if not (On[kind] and id and id:find("^%x+$")) or id == self:Id() then return end -- our own come back too
  if kind == "S" then On.S(id, f) return end
  local p = self.peers[id]
  if not p or (f[3] ~= "*" and f[3] ~= self:Id()) then return end
  p.heard = GetTime()
  if f[3] ~= "*" and (kind == "T" or kind == "N") then p.count, p.wait = (p.count or 0) + 1, p.heard end
  On[kind](p, f, id)
end

---------------------------------------------------------------------------
-- The bar under the info strip
---------------------------------------------------------------------------
local FIGHT = "|cffff4a3c"
-- First name in class colour; full = all of it
function M.Name(p, full)
  local name = full and p.name or p.name:match("^%S+") or "?"
  local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.class or ""]
  return cc and cc.colorStr and ("|c" .. cc.colorStr .. name .. "|r") or T.Hex("text", name)
end

local function Clock(s) return string.format("%d:%02d", math.floor(s / 60), s % 60) end
local function Town(s) return s:match("^([^,]+)") or s end -- "Southshore, Hillsbrad"

-- Their flight's time left, or that it isn't known; ours will do if they have none
function M.ETA(fl)
  local known = fl.known or (fl.from ~= "" and R.modules.flight:Known(fl.from, fl.to))
  if not known then return T.Hex("dim", "unknown") end
  local left = math.floor(known - (GetTime() - fl.start) + 0.5)
  return left > 0 and T.Hex("goldText", Clock(left)) or T.Hex("gain", "landing")
end

function M.Doing(p)
  local xp = p.xp and (p.xp .. "%") or p.level and ("level " .. p.level) or ""
  local s = M.Name(p) .. " " .. (M:Fighting(p) and (FIGHT .. xp .. "|r") or T.Hex("text", xp))
  local fl = p.flight
  if fl then
    s = s .. T.Hex("muted", "   flying ") .. T.Hex("text", (fl.from ~= "" and (Town(fl.from) .. " to ") or "to ") .. Town(fl.to))
      .. T.Hex("muted", "  ETA: ") .. M.ETA(fl)
  end
  return s
end

local function Sorted()
  local l = {}
  for _, p in pairs(M.peers) do l[#l + 1] = p end
  table.sort(l, function(a, b) return a.name < b.name end)
  return l
end

-- What it says, and what it's about: while that stays the same the bar only gets
-- wider, so a countdown doesn't jiggle it
function M:Text()
  local s, about = {}, ""
  for _, p in ipairs(Sorted()) do
    s[#s + 1] = M.Doing(p)
    about = about .. p.name .. (p.flight and p.flight.to or "") .. "~"
  end
  return s[1] and table.concat(s, "      ") or false, about
end

local HEIGHT, EDGE, GAP = 27, 16, 2

-- A child of the info strip: moves, scales and hides with it
function M:BuildBar()
  local strip = R.Strip.frame
  if self.bar or not strip then return end
  local b = W.Frame(strip, 100, HEIGHT, "plate", "line")
  b:EnableMouse(true)
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function() strip:GetScript("OnDragStart")(strip) end)
  b:SetScript("OnDragStop", function() strip:GetScript("OnDragStop")(strip) end)
  b:SetScript("OnEnter", function(s)
    local lines = {}
    W.Tip(s, M:Tooltip(lines), lines, "ANCHOR_BOTTOM")
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b.text = W.Text(b, "", 12, "soft", nil, "CENTER"); b.text:SetPoint("CENTER")
  b:Hide()
  self.bar = b
end

function M:Draw()
  local text, about = self:Text()
  if not text then if self.bar then self.bar:Hide() end return end
  self:BuildBar()
  local b = self.bar
  if not b then return end
  b.text:SetText(text)
  local w = b.text:GetStringWidth() + EDGE * 2
  if b.about == about and b:IsShown() then w = math.max(w, b.wide or 0) end
  b.about = about
  if w ~= b.wide then b.wide = w; b:SetWidth(w) end
  -- above it instead when the strip has been dragged to the bottom of the screen
  local low = (R.Strip.frame:GetBottom() or 999) < HEIGHT + GAP
  if b.low ~= low then
    b.low = low
    b:ClearAllPoints()
    if low then b:SetPoint("BOTTOM", R.Strip.frame, "TOP", 0, GAP) else b:SetPoint("TOP", R.Strip.frame, "BOTTOM", 0, -GAP) end
  end
  b:Show()
end

function M:Tooltip(lines)
  for _, p in ipairs(Sorted()) do
    table.insert(lines, M.Name(p, true) .. T.Hex("text", (p.level and ("  level " .. p.level) or "") .. (p.xp and (", " .. p.xp .. "% to the next") or "")))
    if p.flight then table.insert(lines, (p.flight.from ~= "" and (p.flight.from .. " to ") or "To ") .. p.flight.to) end
  end
  table.insert(lines, T.Hex("dim", "Flight times and herb and ore spots are shared while you're grouped."))
  return NAME
end

-- /rozza linkcheck
function M:Why()
  local C = C_ChatInfo or {}
  R:Print(NAME .. ": group channel " .. (self:Channel() or "none (not in a group)") .. ", messages blocked now: " .. tostring(Ask(C.InChatMessagingLockdown) or false)
    .. ", listening: " .. tostring(Ask(C.IsAddonMessagePrefixRegistered, PREFIX) or false))
  R:Print("last send: " .. (self.last or "nothing sent yet") .. ", waiting to send: " .. #self.queue .. ", last heard: "
    .. (self.heard and string.format("%d seconds ago", GetTime() - self.heard) or "nothing"))
  local any
  for _, p in pairs(self.peers) do any = true; R:Print("linked: " .. M.Doing(p)) end
  if not any then R:Print("not linked with anyone.") end
end

---------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------
function M:OnEnable()
  local C = C_ChatInfo
  if not (C and C.RegisterAddonMessagePrefix) then return end
  pcall(C.RegisterAddonMessagePrefix, PREFIX)
  self:Id()
  R:On("CHAT_MSG_ADDON", function(prefix, text, channel)
    if R.IsSecret(prefix) or R.IsSecret(text) or R.IsSecret(channel) then return end
    if prefix ~= PREFIX or type(text) ~= "string" or not GROUP[channel] then return end
    local f2 = text:match("^%a~(%x+)")
    if f2 and f2 ~= M:Id() then M.heard = GetTime() end
    M:Hear(text)
  end)
  R:On("GROUP_ROSTER_UPDATE", function() M:Roster() end)
  R:On("PLAYER_ENTERING_WORLD", function() R:After(2, function() if M:Channel() then M:Hello() end end) end)
  self.fight = Ask(UnitAffectingCombat, "player") and true or false
  R:On("PLAYER_REGEN_DISABLED", function() M.fight = true; M:Tell(true) end)
  R:On("PLAYER_REGEN_ENABLED", function() M.fight = false; M:Tell(true) end)
  R:On("PLAYER_XP_UPDATE", function() M:Tell() end)
  R:On("PLAYER_LEVEL_UP", function() R:After(1, function() M:Tell() end) end)
  R:Listen("FLIGHT_CHANGED", function() M:Tell() end)
  -- found while linked: over straight away
  R:Listen("FLIGHT_LEARNED", function(key, secs)
    if next(M.peers) then M:Send(true, "T", M:Id(), "*", (key:gsub("[~|%c]", "")), string.format("%d", secs)) end
  end)
  R:Listen("NODE_FOUND", function(map, n)
    if not next(M.peers) then return end
    local out = {}
    Pack("*", map, n.kind, n.name, { n }, out)
    if out[1] then table.insert(M.queue, 1, out[1]) end
  end)
  R:Every(PACE, function() M:Pump() end)
  R:Every(1, function() M:Draw() end)
end
