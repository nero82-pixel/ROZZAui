-- Procs: your own. Any short buff can be an alert: pick one you've had lately
-- (or type its name or spell ID), then choose its art and side. Per character.
--
-- One of yours is an ordinary proc table (see Procs.lua) kept in
-- R.char.procs.mine and put on the end of your class's list, so it's seen, held
-- and drawn exactly like the built-in ones.
local _, R = ...
local T, W = R.T, R.W
local IsSecret = R.IsSecret
local M = R.modules.procs

local SHORT, KEEP = 60, 12 -- seconds a buff may last to be offered; how many are remembered
local ARTS = {
  { false, "Icon only" }, { "arcane", "Arcane" }, { "clearcast", "Clearcasting" }, { "brainfreeze", "Brain Freeze" }, { "fire", "Fire" },
  { "frost", "Frost" }, { "holy", "Holy" }, { "nature", "Nature" }, { "shadow", "Shadow" }, { "rage", "Rage" }, { "steel", "Steel" },
}
local SIDES = { { "left", "Left" }, { "right", "Right" }, { "top", "Top" } }
local CLASS_ART = { MAGE = "arcane", WARRIOR = "rage", PRIEST = "holy", PALADIN = "holy", HUNTER = "nature", DRUID = "nature",
  ROGUE = "steel", SHAMAN = "nature", WARLOCK = "shadow" }
local SKIP = { Food = true, Drink = true, ["Food & Drink"] = true, Refreshment = true }

local function Num(v) return type(v) == "number" and not IsSecret(v) and v or nil end
local function Str(v) return type(v) == "string" and not IsSecret(v) and v ~= "" and v or nil end

local function Store()
  M:Off() -- makes R.char.procs
  local s = type(R.char) == "table" and R.char.procs or M.db
  s.mine, s.recent = s.mine or {}, s.recent or {}
  return s
end
M.OwnStore = Store

-- Already an alert? Returns its label
local function Covered(name, id)
  local cls = M:MyClass()
  for _, list in ipairs({ cls.procs or {}, cls.minis or {}, cls.counters or {} }) do
    for _, p in ipairs(list) do
      for _, n in ipairs(p.auras or {}) do if n == name then return p.label end end
      for _, l in ipairs({ p.ids or {}, M.db.learned[p.key] or {} }) do
        for _, i in ipairs(l) do if i == id then return p.label end end
      end
    end
  end
end

---------------------------------------------------------------------------
-- Short buffs you've had
---------------------------------------------------------------------------
local function Notice(a)
  if type(a) ~= "table" or IsSecret(a) then return end
  local name, dur = Str(a.name), Num(a.duration)
  if not (name and dur) or dur <= 0 or dur > SHORT or SKIP[name] then return end
  if IsSecret(a.isHarmful) or a.isHarmful then return end
  local from = a.sourceUnit
  if from ~= nil and (IsSecret(from) or (from ~= "player" and from ~= "pet")) then return end -- someone else's heal over time
  local recent = Store().recent
  for i, r in ipairs(recent) do if r.name == name then table.remove(recent, i); break end end
  table.insert(recent, 1, { name = name, id = Num(a.spellId), icon = Num(a.icon), dur = math.floor(dur + 0.5), at = time() })
  while #recent > KEEP do table.remove(recent) end
  return true
end

function M:NoticeAdded(info)
  if type(info) ~= "table" or IsSecret(info) or type(info.addedAuras) ~= "table" or IsSecret(info.addedAuras) then return end
  local new
  for _, a in ipairs(info.addedAuras) do new = Notice(a) or new end
  if new then R:Fire("OWN_PROCS") end
end

function M:NoticeAll()
  if M.AurasHidden() or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
  local new
  for i = 1, 40 do
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
    if not ok or not a then break end
    new = Notice(a) or new
  end
  if new then R:Fire("OWN_PROCS") end
end

---------------------------------------------------------------------------
-- Adding and removing
---------------------------------------------------------------------------
-- Returns the new proc, or nil and why not
function M:AddOwn(name, id, icon, dur)
  local on = Covered(name, id)
  if on then return nil, on .. " is already on your list." end
  local mine = Store().mine
  local used = { left = 0, right = 0 }
  for _, p in ipairs(mine) do if used[p.side] then used[p.side] = used[p.side] + 1 end end
  local p = { key = "my:" .. name:lower(), label = name, mine = true, auras = { name }, ids = id and { id } or {}, icon = icon, dur = dur,
    art = CLASS_ART[select(2, UnitClass("player"))] or "arcane", side = used.right < used.left and "right" or "left" }
  table.insert(mine, p)
  table.insert(self:MyClass().procs, p)
  self:ScanAuras()
  R:Fire("OWN_PROCS")
  return p
end

-- What's typed in the box: a spell ID, or a buff's name
function M:AddTyped(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return nil, "type a buff's name or its spell ID." end
  local SpellInfo = R.modules.buffs.SpellInfo
  local id = tonumber(text)
  if id then
    local name, icon = SpellInfo(id)
    if not Str(name) then return nil, "the game knows no spell " .. text .. "." end
    return self:AddOwn(name, id, Num(icon))
  end
  local _, icon = SpellInfo(text)
  return self:AddOwn(text, nil, Num(icon))
end

function M:RemoveOwn(p)
  for _, list in ipairs({ Store().mine, self:MyClass().procs }) do
    for i = #list, 1, -1 do if list[i].key == p.key then table.remove(list, i) end end
  end
  self:Off()[p.key] = nil
  self.db.learned[p.key], self.db.pdur["p:" .. p.key] = nil, nil
  self.active["p:" .. p.key], self.active["test:" .. p.key] = nil, nil
  self.laidOut = true
  self:Layout()
  R:Fire("OWN_PROCS")
end

-- Show one for 5 seconds, to see how it looks
function M:PreviewOwn(p)
  local key, now = "test:" .. p.key, GetTime()
  local a = { t = now, test = true, name = p.label, icon = self.ProcIcon(p), art = p.art or nil, side = p.side, exp = now + 5, dur = 5 }
  self.active["p:" .. p.key] = nil -- (comes straight back if it's really up)
  self.active[key] = nil; self.laidOut = true; self:Layout()
  self.active[key] = a
  self:Layout()
  R:After(5, function()
    if M.active[key] ~= a then return end
    M.active[key] = nil; M:Layout(); M:ScanAuras()
  end)
end

---------------------------------------------------------------------------
-- Settings: the last section of the Procs page
---------------------------------------------------------------------------
local function NextOf(list, cur, step)
  for i, o in ipairs(list) do if o[1] == (cur or false) then return list[(i - 1 + step) % #list + 1][1] end end
  return list[1][1]
end
local function LabelOf(list, cur)
  for _, o in ipairs(list) do if o[1] == (cur or false) then return o[2] end end
  return list[1][2]
end
local function Ago(at)
  local s = math.max(0, time() - (at or 0))
  if s < 60 then return "just now" end
  if s < 3600 then return math.floor(s / 60) .. " min ago" end
  if s < 86400 then return math.floor(s / 3600) .. " h ago" end
  return math.floor(s / 86400) .. " days ago"
end

local function Row(parent, h)
  local r = W.Frame(parent, 10, h, "raised", "lineSoft")
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(h - 16, h - 16); r.icon:SetPoint("LEFT", 10, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.name = W.Text(r, "", 12, "text", "bold")
  return r
end

-- L: the page's cards; resize(h): tells the page how tall this section is
function M:BuildOwnOptions(page, L, resize)
  L.caps("Your own procs (this character)")
  local add = L.card("Add one by name", "Spelled as on the buff, or its spell ID. Or pick from your recent buffs below.", 290)
  local box
  local function commit()
    local p, why = M:AddTyped(box:GetText())
    if p then box:SetText(""); box:ClearFocus(); M:PreviewOwn(p) else R:Print("procs: " .. why) end
  end
  local btn = W.Button(add, "Add", "primary", commit, 60)
  btn:SetPoint("RIGHT", -12, 0)
  box = W.Edit(add, 200, "Buff name or ID")
  box:SetPoint("RIGHT", btn, "LEFT", -6, 0)
  box:SetScript("OnEnterPressed", commit)

  local host = CreateFrame("Frame", nil, page)
  host:SetPoint("TOPLEFT", 22, L.y); host:SetPoint("TOPRIGHT", -22, L.y); host:SetHeight(10)
  host.mine, host.recent = {}, {}
  host.caps = W.Caps(host, "Recent short buffs")
  host.none = W.Text(host, "None yet. Buffs of a minute or less show up here as you get them. In fights the game hides them; any still up when the fight ends are caught then.", 11, "muted")
  host.none:SetWordWrap(true)

  local function mineRow(i)
    local r = host.mine[i]
    if r then return r end
    r = Row(host, 52)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0); r.name:SetPoint("RIGHT", -366, 0)
    r.x = W.IconButton(r, "close", 18, function() M:RemoveOwn(r.p) end, "Remove")
    r.x:SetPoint("RIGHT", -10, 0)
    r.on = W.Toggle(r, function() return r.p ~= nil and M.ProcOn(r.p) end, function(v) M.SetProcOn(r.p, v); M:ScanAuras() end)
    r.on:SetPoint("RIGHT", r.x, "LEFT", -10, 0)
    local function cycler(w, list, field, tip)
      local b
      b = W.Button(r, "", "secondary", function(_, button)
        r.p[field] = NextOf(list, r.p[field], button == "RightButton" and -1 or 1)
        host:Fill(); M:PreviewOwn(r.p)
      end, w)
      b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      b:SetScript("OnEnter", function(s) W.Tip(s, tip, { "Click for the next, right-click for the one before.", "Shows it for 5 seconds." }) end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      return b
    end
    r.side = cycler(76, SIDES, "side", "Which side it lives on")
    r.side:SetPoint("RIGHT", r.on, "LEFT", -12, 0)
    r.art = cycler(116, ARTS, "art", "Its art")
    r.art:SetPoint("RIGHT", r.side, "LEFT", -6, 0)
    host.mine[i] = r
    return r
  end
  local function recentRow(i)
    local r = host.recent[i]
    if r then return r end
    r = Row(host, 36)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    r.note = W.Text(r, "", 11, "muted"); r.note:SetPoint("LEFT", r.name, "RIGHT", 10, 0)
    r.add = W.Button(r, "Add", "secondary", function()
      local p, why = M:AddOwn(r.b.name, r.b.id, r.b.icon, r.b.dur)
      if p then M:PreviewOwn(p) else R:Print("procs: " .. why) end
    end, 60)
    r.add:SetHeight(22); r.add:SetPoint("RIGHT", -10, 0)
    host.recent[i] = r
    return r
  end

  function host:Fill()
    local y, s = 0, Store()
    local function place(r, h) r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("TOPRIGHT", 0, y); r:Show(); y = y - h end
    for i, p in ipairs(s.mine) do
      local r = mineRow(i)
      r.p = p
      r.icon:SetTexture(M.ProcIcon(p)); r.name:SetText(p.label)
      r.art:SetLabel(LabelOf(ARTS, p.art)); r.side:SetLabel(LabelOf(SIDES, p.side)); r.side:SetShown(p.art and true or false)
      r.on:Refresh()
      place(r, 60)
    end
    for i = #s.mine + 1, #self.mine do self.mine[i]:Hide() end
    y = y - 6
    self.caps:ClearAllPoints(); self.caps:SetPoint("TOPLEFT", 0, y); y = y - 20
    local n = 0
    for _, b in ipairs(s.recent) do
      if not Covered(b.name, b.id) then
        n = n + 1
        local r = recentRow(n)
        r.b = b
        r.icon:SetTexture(b.icon or 134400); r.name:SetText(b.name)
        r.note:SetText(b.dur .. " sec" .. T.Hex("dim", "  \194\183  ") .. Ago(b.at))
        place(r, 42)
      end
    end
    for i = n + 1, #self.recent do self.recent[i]:Hide() end
    self.none:SetShown(n == 0)
    if n == 0 then
      self.none:ClearAllPoints(); self.none:SetPoint("TOPLEFT", 0, y); self.none:SetPoint("RIGHT", self, "RIGHT", 0, 0)
      y = y - 34
    end
    self:SetHeight(-y)
    resize(-y)
  end
  R:Listen("OWN_PROCS", function() if host:IsVisible() then host:Fill() end end)
  M.ownHost = host
  host:Fill()
  return host
end

---------------------------------------------------------------------------
-- At login
---------------------------------------------------------------------------
function M:EnableOwn()
  local procs = self:MyClass().procs
  for _, p in ipairs(Store().mine) do p.mine = true; table.insert(procs, p) end
  R:OnUnit("player", "UNIT_AURA", function(_, info) M:NoticeAdded(info) end)
  R:On("PLAYER_REGEN_ENABLED", function() M:NoticeAll() end)
end
