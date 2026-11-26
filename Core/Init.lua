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
  print("|cffE0B25AROZZA|rui:", ...)
end

function R:Debug(...)
  if self.db and self.db.debug then self:Print("|cffff8040debug|r", ...) end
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
    if not ok then R:Debug(event, err) end
  end
end)

-- Simple internal messages between modules
local callbacks = {}
function R:Listen(msg, fn)
  callbacks[msg] = callbacks[msg] or {}
  table.insert(callbacks[msg], fn)
end
function R:Fire(msg, ...)
  for _, fn in ipairs(callbacks[msg] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then R:Debug(msg, err) end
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
  for _, m in ipairs(self.moduleList) do
    self.db.modules[m.id] = self.db.modules[m.id] or {}
    if m.defaults then merge(self.db.modules[m.id], m.defaults) end
    m.db = self.db.modules[m.id]
  end
end
