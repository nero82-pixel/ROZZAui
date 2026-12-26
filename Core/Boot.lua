-- ROZZAui boot: loaded last. Wires saved data, modules, dock, strip, slash.
local ADDON, R = ...

-- UI scale for a window of w x h (unscaled units): the chosen scale, shrunk
-- only as far as needed so the window still fits on a small or low-res screen.
function R:FitScale(w, h)
  local s = (self.db and self.db.ui and self.db.ui.scale) or 1
  local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
  if w and uw and uw > 0 and w * s > uw - 16 then s = (uw - 16) / w end
  if h and uh and uh > 0 and h * s > uh - 40 then s = (uh - 40) / h end
  return math.max(0.5, s)
end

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
  -- sound settings the sniper changed while watching, left changed by a crash:
  -- put back at every login, whether or not Economy is on
  if R.Sniper and R.Sniper.SoundBack then R:Try("sound back", R.Sniper.SoundBack) end
  for _, m in ipairs(R.moduleList) do
    if R:IsEnabled(m.id) and m.OnEnable then
      local ok, err = pcall(m.OnEnable, m, m.db)
      if not ok then R:Print("module " .. m.name .. " failed to start: " .. tostring(err)); R:Error(m.name .. " start", err) end
    end
  end
  R.Dock:Build()
  R.Strip:Build()

  R:Overlaps({ "VendorValue" }, "ROZZAui's Economy module replaces it, so disable VendorValue to avoid double tooltip lines.")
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
  local arg
  msg, arg = (msg or ""):lower():match("^%s*(%S*)%s*(%S*)")
  if msg == "" then
    R.Hub:Toggle()
  elseif msg == "settings" or msg == "config" then
    R.Hub:Open("settings")
  elseif msg == "debug" then
    R.db.debug = not R.db.debug
    R:Print("debug " .. (R.db.debug and "on" or "off"))
  elseif msg == "errors" then
    if arg == "clear" then R:ClearErrors(); R:Print("error list cleared.") else R:ShowErrors() end
  elseif msg == "proccheck" and R.modules.procs and R.modules.procs.Why then
    R.modules.procs:Why()
  elseif msg == "proctrace" and R.modules.procs then
    local m = R.modules.procs
    m.trace = not m.trace; m.lastTrace = nil
    R:Print("proc trace " .. (m.trace and "on: fight something and watch for lines starting trace. /rozza proctrace again to stop." or "off"))
  elseif msg == "buffcheck" and R.modules.buffs and R.modules.buffs.Why then
    R.modules.buffs:Why()
  elseif msg == "cleansecheck" and R.modules.buffs and R.modules.buffs.db then
    R.modules.buffs:WhyCleanse()
  elseif msg == "mailcheck" and R.BagMail and R.BagMail.Why then
    R.BagMail:Why()
  elseif msg == "sparklecheck" and R.modules.nodes and R.modules.nodes.db then
    R.modules.nodes:WhySparkle()
  elseif msg == "travelcheck" and R.modules.travel then
    R.modules.travel:Why()
  elseif msg == "linkcheck" and R.modules.link and R.modules.link.db then
    R.modules.link:Why()
  elseif msg == "scrollcheck" and R.modules.combat and R.modules.combat.ScrollWhy then
    R.modules.combat:ScrollWhy()
  elseif msg == "fishcheck" and R.modules.fishing and R.modules.fishing.owner then
    R.modules.fishing:Why()
  elseif msg == "gfxcheck" and R.modules.graphics and R.modules.graphics.live then
    R.modules.graphics:Why()
  elseif msg == "reset" then
    if R.Move.ResetAll() then R:Print("everything is back where it started.") end
  elseif msg == "move" then
    if R.Move.active then R.Move.Stop() else R.Move.Start() end
  elseif R.modules[msg] then
    local m = R.modules[msg]
    if not m.BuildPage then
      R:Print(m.name .. " has no page of its own. Its settings are in /rozza settings.")
    elseif not R:IsEnabled(msg) then
      R:Print(m.name .. " is turned off. Turn it on in /rozza settings, then reload.")
    else
      R.Hub:Open(msg)
    end
  else
    R:Print("/rozza  open  |  /rozza settings  |  /rozza economy (or any page)  |  /rozza move  |  /rozza reset (positions)  |  /rozza errors")
    R:Print("to look into a problem: /rozza buffcheck  |  cleansecheck  |  proccheck  |  proctrace  |  mailcheck  |  sparklecheck  |  travelcheck  |  linkcheck  |  fishcheck  |  scrollcheck  |  gfxcheck  |  debug")
  end
end
