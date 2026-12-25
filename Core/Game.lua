-- The game's own settings, borrowed. A module that needs some says which with
-- R.Game:Hold(id, { name = "value" }, { name = true }) (the second list: the
-- player's stays if it's already higher) and lets go with R.Game:Release(id).
--
-- What the player had is kept in one place (R.db.gameWas) and put back when
-- nobody needs the setting any more, and at every logout, so two modules that
-- want the same one can't undo each other and removing the addon leaves nothing.
local _, R = ...
local G = { wants = {}, put = {} } -- put: what each of ours read as once set (the game may cap it)
R.Game = G

local Get, Set = (C_CVar and C_CVar.GetCVar) or GetCVar, (C_CVar and C_CVar.SetCVar) or SetCVar
local function Same(a, b) return a == b or (tonumber(a) ~= nil and tonumber(a) == tonumber(b)) end

function G.Read(k)
  local ok, v = pcall(Get or GetCVar, k)
  if ok and v ~= nil and not R.IsSecret(v) then return tostring(v) end
end
function G.Enough(now, v, least)
  return Same(now, v) or (least and (tonumber(now) or 0) >= tonumber(v)) or false
end
local function Put(k, v)
  if not Same(G.Read(k), v) then pcall(Set or SetCVar, k, v) end
  return Same(G.Read(k), v)
end

function G:Hold(id, values, least)
  self.wants[id] = { values = values, least = least or {} }
  self:Apply()
end
function G:Release(id)
  self.wants[id] = nil
  self:Apply()
end

function G:Apply()
  if InCombatLockdown() then return end -- these can't change in a fight: done when it ends
  -- what everyone together needs: the highest asked for
  local need, least = {}, {}
  for _, w in pairs(self.wants) do
    for k, v in pairs(w.values) do
      if need[k] == nil then need[k], least[k] = v, w.least[k]
      else
        if tonumber(v) > tonumber(need[k]) then need[k] = v end
        least[k] = least[k] and w.least[k]
      end
    end
  end
  local was = R.db.gameWas or {}
  for k, v in pairs(was) do
    if need[k] == nil and Put(k, v) then was[k], self.put[k] = nil, nil end -- (one that wouldn't go back is tried again)
  end
  for k, v in pairs(need) do
    local now = self.Read(k)
    if now and not self.Enough(now, v, least[k]) then
      -- changed since we set it: by the player, so that's theirs now
      if was[k] == nil or (self.put[k] and not Same(now, self.put[k])) then was[k] = now end
      Put(k, v)
      self.put[k] = self.Read(k)
    end
  end
  R.db.gameWas = next(was) and was or nil
end

-- Has someone else changed any of these since we set them?
function G:Moved(values)
  for k in pairs(values) do
    if self.put[k] and not Same(self.Read(k), self.put[k]) then return true end
  end
  return false
end

function G:GiveBack()
  local was = R.db.gameWas
  if not was then return end
  for k, v in pairs(was) do if Put(k, v) then was[k], self.put[k] = nil, nil end end
  if not next(was) then R.db.gameWas = nil end
end

R:On("PLAYER_LOGIN", function()
  -- until 1.18 the sparkle kept its own list
  local n = R.db.modules.nodes
  if n and n.gameWas then R.db.gameWas = R.Merge(R.db.gameWas or {}, n.gameWas); n.gameWas = nil end
end)
R:On("PLAYER_ENTERING_WORLD", function() R:After(1, function() G:Apply() end) end) -- also after a crash left some changed
R:On("PLAYER_REGEN_ENABLED", function() G:Apply() end)
R:On("PLAYER_LOGOUT", function() G:GiveBack() end)
