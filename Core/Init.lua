-- ROZZAui core: namespace, saved data, events, module registry.
local ADDON, R = ...
_G.ROZZAui = R

R.name = ADDON
R.modules = {}      -- id -> module
R.moduleList = {}   -- ordered
R.planned = {}      -- roadmap cards shown in Settings (not loaded)

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
R.version = (GetMeta and GetMeta(ADDON, "Version")) or "dev"

---------------------------------------------------------------------------
-- Utilities
---------------------------------------------------------------------------
function R.IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

function R:Print(...)
  print("|cffE3B45CROZZA|rui:", ...)
end

function R:Debug(...)
  if self.db and self.db.debug then self:Print("|cffff8040debug|r", ...) end
end

---------------------------------------------------------------------------
-- Error log. Handlers, timers and pages are protected so one fault can't take
-- the rest down with it; what went wrong is kept here (the last 20, saved) and
-- mentioned once a session. /rozza errors shows it (Errors.lua).
---------------------------------------------------------------------------
local MAX_ERRORS = 20
R.errors = {} -- newest last: { where, text, n, at, version }; the saved list from InitDB on
local told = false

function R:Error(where, err)
  local text = "(hidden by the game)"
  if not self.IsSecret(err) then
    local ok, s = pcall(tostring, err)
    if ok and not self.IsSecret(s) then text = s:gsub("^.-AddOns.ROZZAui.", ""):sub(1, 400) end
  end
  where = tostring(where)
  local e
  for i, x in ipairs(self.errors) do
    if x.where == where and x.text == text and x.version == self.version then e = table.remove(self.errors, i); break end
  end
  e = e or { where = where, text = text, n = 0, version = self.version }
  e.n, e.at = e.n + 1, date and date("%d %b %H:%M") or ""
  table.insert(self.errors, e)
  while #self.errors > MAX_ERRORS do table.remove(self.errors, 1) end
  if not told then
    told = true
    self:Print("something in ROZZAui hit an error (" .. where .. "). It carries on without it. /rozza errors shows what, to send on.")
  end
  self:Debug(where, text)
end

-- Run fn(...); an error goes to the log. Returns whether it worked, then its results
function R:Try(where, fn, ...)
  local ok, a, b = pcall(fn, ...)
  if not ok then self:Error(where, a) end
  return ok, a, b
end
-- The same as a function to hand to a script or timer
function R:Guard(where, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then R:Error(where, err) end
  end
end
function R:After(sec, fn) C_Timer.After(sec, self:Guard("timer", fn)) end
function R:Every(sec, fn) return C_Timer.NewTicker(sec, self:Guard("repeating timer", fn)) end

-- Is another addon on? Overlaps says so in chat for each of these that is
local IsLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
function R.AddOnOn(name) return IsLoaded and IsLoaded(name) and true or false end
function R:Overlaps(names, advice)
  for _, name in ipairs(names) do
    if self.AddOnOn(name) then self:Print(name .. " is still enabled. " .. advice) end
  end
end

local function merge(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      merge(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
  return dst
end
R.Merge = merge

---------------------------------------------------------------------------
-- Events: many handlers per event, each protected
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

function R:On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
    if not ok then self:Debug("unknown event", event) end
  end
  table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then R:Error(event, err) end
  end
end)

-- The same for a unit event, only for one unit ("player", "target"...): the game
-- then never wakes us for the other forty people around. fn(unit, ...)
local unitFrames = {}
function R:OnUnit(unit, event, fn)
  local f = unitFrames[unit]
  if not f then
    f = CreateFrame("Frame")
    f.list = {}
    unitFrames[unit] = f
    f:SetScript("OnEvent", function(s, ev, ...)
      local list = s.list[ev]
      for i = 1, list and #list or 0 do
        local ok, err = pcall(list[i], ...)
        if not ok then R:Error(ev, err) end
      end
    end)
  end
  if not f.list[event] then
    f.list[event] = {}
    local ok = pcall(f.RegisterUnitEvent, f, event, unit)
    if not ok then self:Debug("unknown event", event) end
  end
  table.insert(f.list[event], fn)
end

-- Simple internal messages between modules
local callbacks = {}
function R:Listen(msg, fn)
  callbacks[msg] = callbacks[msg] or {}
  table.insert(callbacks[msg], fn)
end
function R:Fire(msg, ...)
  for _, fn in ipairs(callbacks[msg] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then R:Error(msg, err) end
  end
end

---------------------------------------------------------------------------
-- Modules
-- R:NewModule(id, {
--   name, icon, desc, replaces, order,
--   defaults = {...},              -- per-module saved settings
--   OnEnable = function(self, db), -- called at login if enabled
--   BuildPage = function(self, parent) -- optional: hub page
-- })
---------------------------------------------------------------------------
function R:NewModule(id, def)
  def.id = id
  def.order = def.order or 100
  self.modules[id] = def
  table.insert(self.moduleList, def)
  table.sort(self.moduleList, function(a, b) return a.order < b.order end)
  return def
end

function R:Planned(name, icon, desc, replaces)
  table.insert(self.planned, { name = name, icon = icon, desc = desc, replaces = replaces })
end

function R:IsEnabled(id)
  local m = self.modules[id]
  if not m then return false end
  local v = self.db.enabled[id]
  if v == nil then return m.defaultOff ~= true end
  return v
end

function R:SetEnabled(id, on)
  self.db.enabled[id] = on and true or false
  self.needsReload = true
  self:Fire("RELOAD_NEEDED")
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
R.defaults = {
  enabled = {},
  modules = {},
  ui = {
    scale = 1.0,
    alpha = 0.94,
    hideInCombat = true,
    dockTucked = false,
    dockY = -196,
    showStrip = true,
    stripX = 0, stripY = -12,
    hub = {},
  },
  debug = false,
}

function R:InitDB()
  ROZZAuiDB = ROZZAuiDB or {}
  ROZZAuiCharDB = ROZZAuiCharDB or {}
  self.db = merge(ROZZAuiDB, self.defaults)
  self.char = ROZZAuiCharDB
  -- errors from before the saved data was there go on the end of the saved list
  if type(self.db.errors) ~= "table" then self.db.errors = {} end
  if self.errors ~= self.db.errors then
    for _, e in ipairs(self.errors) do table.insert(self.db.errors, e) end
    self.errors = self.db.errors
    while #self.errors > MAX_ERRORS do table.remove(self.errors, 1) end
  end
  for _, m in ipairs(self.moduleList) do
    self.db.modules[m.id] = self.db.modules[m.id] or {}
    if m.defaults then merge(self.db.modules[m.id], m.defaults) end
    m.db = self.db.modules[m.id]
  end
end
