-- ROZZAui boot: loaded last. Wires saved data, modules, dock, strip, slash.
local ADDON, R = ...

function R:ApplyAppearance()
  if self.Hub then self.Hub:ApplyAppearance() end
  if self.Dock then self.Dock:Apply() end
  if self.Strip then self.Strip:Apply() end
  self:Fire("APPEARANCE_CHANGED")
end

R:On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  R:InitDB()
end)

R:On("PLAYER_LOGIN", function()
  for _, m in ipairs(R.moduleList) do
    if R:IsEnabled(m.id) and m.OnEnable then
      local ok, err = pcall(m.OnEnable, m, m.db)
      if not ok then R:Print("module " .. m.name .. " failed to start: " .. tostring(err)) end
    end
  end
  R.Dock:Build()
  R.Strip:Build()

  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if isLoaded and isLoaded("VendorValue") then
    R:Print("VendorValue is still enabled. ROZZAui's Economy module replaces it, so disable VendorValue to avoid double tooltip lines.")
  end
end)

R:On("PLAYER_REGEN_DISABLED", function()
  R.Dock:SetCombat(true); R.Strip:SetCombat(true)
end)
R:On("PLAYER_REGEN_ENABLED", function()
  R.Dock:SetCombat(false); R.Strip:SetCombat(false)
end)

SLASH_ROZZAUI1 = "/rozza"
SLASH_ROZZAUI2 = "/rui"
SlashCmdList.ROZZAUI = function(msg)
  msg = (msg or ""):lower():match("^%s*(%S*)") or ""
  if msg == "" then
    R.Hub:Toggle()
  elseif msg == "settings" or msg == "config" then
    R.Hub:Open("settings")
  elseif msg == "debug" then
    R.db.debug = not R.db.debug
    R:Print("debug " .. (R.db.debug and "on" or "off"))
  elseif msg == "reset" then
    R.db.ui.dockY, R.db.ui.stripX, R.db.ui.stripY, R.db.ui.hub = -196, 0, -12, {}
    R:Print("positions reset. /reload to apply.")
  elseif R.modules[msg] then
    R.Hub:Open(msg)
  else
    R:Print("/rozza  open  |  /rozza settings  |  /rozza economy  |  /rozza reset (positions)  |  /rozza debug")
  end
end
