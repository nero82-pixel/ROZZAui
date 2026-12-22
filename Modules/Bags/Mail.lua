-- Bags: mailbox tracking.
-- Sending to one of your characters adds the items to their mail straight away.
-- When a character opens their mailbox, its real contents replace that record,
-- so anything taken out moves to their bag/bank counts.
local _, R = ...
local D = R.BagData
local Mail = {}
R.BagMail = Mail

local MAX_SEND = ATTACHMENTS_MAX_SEND or 12
local MAX_RECEIVE = ATTACHMENTS_MAX_RECEIVE or 16
local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function Add(rec, id, count, link, q)
  rec.mail = rec.mail or {}
  rec.mailCounts = rec.mailCounts or {}
  table.insert(rec.mail, { id, count, link, q, D.Category(id, q, false) })
  rec.mailCounts[id] = (rec.mailCounts[id] or 0) + count
end

-- What's attached right now in the Send Mail window
local function Attachments()
  local list = {}
  for i = 1, MAX_SEND do
    local name, itemID, _, count, quality = GetSendMailItem(i)
    if name and itemID then
      local link = GetSendMailItemLink and GetSendMailItemLink(i) or select(2, GetInfo(itemID))
      table.insert(list, { id = itemID, count = count or 1, q = quality, link = link })
    end
  end
  return list
end

function Mail:OnSend(recipient)
  local known = D.Match(recipient)
  if not known or known == D.Me() then self.pending = nil; return end
  local items = Attachments()
  if #items == 0 then self.pending = nil; return end
  self.pending = { to = known, items = items }
end

function Mail:OnSent()
  local p = self.pending
  self.pending = nil
  if not p then return end
  local rec = D.CharRecord(p.to)
  for _, it in ipairs(p.items) do Add(rec, it.id, it.count, it.link, it.q) end
  rec.mailUpdated = rec.mailUpdated or time()
  R:Fire("MAIL_RECORD_CHANGED")
end

-- Read the open mailbox and make it this character's mail record
function Mail:ScanInbox()
  if not self.open then return end
  local rec = D.CharRecord()
  rec.mail, rec.mailCounts = {}, {}
  for i = 1, (GetInboxNumItems() or 0) do
    for a = 1, MAX_RECEIVE do
      local name, itemID, _, count, quality = GetInboxItem(i, a)
      if name and itemID then
        local link = GetInboxItemLink and GetInboxItemLink(i, a)
        Add(rec, itemID, count or 1, link, quality)
      end
    end
  end
  rec.mailUpdated = time()
  R:Fire("MAIL_RECORD_CHANGED")
end

---------------------------------------------------------------------------
-- Who to send to: a list beside the mail window while you type in To:.
-- Your own characters, your friends (character and Battle.net), and your
-- Battle.net friends' other characters. Battle.net only ever shows the one
-- character a friend is playing, so ROZZAui remembers every character it
-- sees them on (account-wide, in R.db.friendAlts[battleTag]).
---------------------------------------------------------------------------
local T, W = R.T, R.W
local MAX_ROWS = 10

local function Plain(v) return type(v) == "string" and v ~= "" and not R.IsSecret(v) and v or nil end
local function Server(guid)
  guid = Plain(guid)
  return guid and guid:match("^Player%-(%d+)%-")
end
local function SameServer(guid)
  local s = Server(guid)
  return not s or ("S" .. s) == D.GroupKey()
end
-- A Battle.net friend's character you can mail: same server, or (connected
-- realms have their own server number) the same realm name as yours. Forever
-- gives no realm names at all and puts friends in the same world on other
-- server numbers (Myles 6797, his friend 6923), so with no names to compare
-- they're offered; the mailbox says so if one can't be sent to.
local function MailableServer(g)
  if SameServer(g.playerGuid) then return true end
  local theirs, mine = Plain(g.realmName), Plain(GetRealmName and GetRealmName())
  if not (theirs and mine) then return true end
  return theirs == mine
end
local function SameGame(info)
  local p = info and info.wowProjectID
  return not (p and WOW_PROJECT_ID and not R.IsSecret(p) and p ~= WOW_PROJECT_ID)
end

local function FriendAlts()
  R.db.friendAlts = R.db.friendAlts or {}
  return R.db.friendAlts
end

-- Each Battle.net friend's game accounts, as (index, info) pairs
local function GameAccounts(i)
  local out = {}
  if not C_BattleNet then return out end
  local n = C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendNumGameAccounts(i) or 0
  if n and not R.IsSecret(n) and n > 0 and C_BattleNet.GetFriendGameAccountInfo then
    for j = 1, n do out[#out + 1] = C_BattleNet.GetFriendGameAccountInfo(i, j) end
  else
    local acc = C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(i)
    if acc and acc.gameAccountInfo then out[1] = acc.gameAccountInfo end
  end
  return out
end

local function IsWoW(g)
  local c = g and Plain(g.clientProgram)
  return c == nil or c == (BNET_CLIENT_WOW or "WoW")
end

-- Note which characters Battle.net friends are on right now
function Mail:LearnFriends()
  if not (BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo) then return end
  local total = BNGetNumFriends()
  if type(total) ~= "number" or R.IsSecret(total) then return end
  local db, now = FriendAlts(), time()
  for i = 1, total do
    local acc = C_BattleNet.GetFriendAccountInfo(i)
    local tag = acc and Plain(acc.battleTag)
    if tag then
      for _, g in ipairs(GameAccounts(i)) do
        local name = Plain(g.characterName)
        if name and IsWoW(g) and SameGame(g) then
          db[tag] = db[tag] or {}
          db[tag][name] = { seen = now, guid = Plain(g.playerGuid), realm = Plain(g.realmName) }
        end
      end
    end
  end
end

-- Everyone worth suggesting: { name, note, online, label }
function Mail:People()
  local list, seen, me = {}, {}, D.Me()
  local function add(name, note, online, label)
    name = Plain(name)
    if not name or name == me or name == UnitName("player") or seen[name:lower()] then return end
    seen[name:lower()] = #list + 1
    list[#list + 1] = { name = name, note = note, online = online, label = label }
  end
  -- Friends come before your alts: with 10+ alts they'd otherwise fill
  -- every row and no friend would ever show until you typed.
  -- Battle.net friends on a character now
  local online, tags = {}, {}
  if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
    local total = BNGetNumFriends()
    if type(total) == "number" and not R.IsSecret(total) then
      for i = 1, total do
        local acc = C_BattleNet.GetFriendAccountInfo(i)
        local tag = acc and Plain(acc.battleTag)
        if tag then
          tags[tag] = true
          for _, g in ipairs(GameAccounts(i)) do
            local name = Plain(g.characterName)
            if name and IsWoW(g) and SameGame(g) and MailableServer(g) and g.isOnline ~= false then
              online[name] = true
              add(name, tag:match("^[^#]+"), true, tag:match("^[^#]+"))
            end
          end
        end
      end
    end
  end
  -- character friends
  if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
    local n = C_FriendList.GetNumFriends()
    if type(n) == "number" and not R.IsSecret(n) then
      for i = 1, n do
        local f = C_FriendList.GetFriendInfoByIndex(i)
        if f then add(f.name, "friend", f.connected == true and not R.IsSecret(f.connected)) end
      end
    end
  end
  -- your own characters
  for _, c in ipairs(D.Characters()) do add(c.name, "your alt") end
  -- Battle.net friends' other characters (only friends still on your list)
  for tag, chars in pairs(FriendAlts()) do
    if tags[tag] or not next(tags) then
      local who = tag:match("^[^#]+")
      local names = {}
      for name, c in pairs(chars) do
        if not online[name] and MailableServer({ playerGuid = c.guid, realmName = c.realm }) then names[#names + 1] = name end
      end
      table.sort(names)
      for _, name in ipairs(names) do add(name, who .. "'s alt", false, who) end
    end
  end
  return list
end

-- /rozza mailcheck: what the game gives us for friends, and why each is or isn't offered
function Mail:Why()
  local say = function(s) R:Print(s) end
  local function show(v) if R.IsSecret(v) then return "(hidden)" end return tostring(v) end
  say("Mail suggestions: you are " .. show(D.Me()) .. ", server " .. show(D.GroupKey()) .. ", realm " .. show(GetRealmName and GetRealmName()))
  if C_FriendList and C_FriendList.GetNumFriends then
    local n = C_FriendList.GetNumFriends()
    say("Character friends: " .. show(n))
    if type(n) == "number" and not R.IsSecret(n) then
      for i = 1, math.min(n, 15) do
        local f = C_FriendList.GetFriendInfoByIndex(i)
        say("  " .. i .. ": " .. (f and (show(f.name) .. (f.connected and " online" or " offline")) or "no info"))
      end
    end
  else
    say("Character friends: the game has no friend list API here")
  end
  if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
    local total = BNGetNumFriends()
    say("Battle.net friends: " .. show(total))
    if type(total) == "number" and not R.IsSecret(total) then
      for i = 1, math.min(total, 15) do
        local acc = C_BattleNet.GetFriendAccountInfo(i)
        local who = acc and (Plain(acc.accountName) and "a friend" or "?") or "no info"
        local tag = acc and Plain(acc.battleTag)
        local games = GameAccounts(i)
        if #games == 0 then say("  " .. i .. ": " .. (tag and tag:match("^[^#]+") or who) .. ": not in a game") end
        for _, g in ipairs(games) do
          local name = Plain(g.characterName)
          local why = not name and "no character name"
            or not IsWoW(g) and ("playing " .. show(g.clientProgram))
            or not SameGame(g) and ("other WoW version (" .. show(g.wowProjectID) .. " vs " .. show(WOW_PROJECT_ID) .. ")")
            or not MailableServer(g) and ("other server " .. show(Server(g.playerGuid)) .. ", realm " .. show(g.realmName))
            or g.isOnline == false and "offline" or "offered"
          say("  " .. i .. ": " .. (tag and tag:match("^[^#]+") or who) .. " on " .. show(name) .. ": " .. why)
        end
      end
    end
  else
    say("Battle.net friends: not available")
  end
  local p = self:People()
  local alts, friends = 0, 0
  for _, x in ipairs(p) do if x.note == "your alt" then alts = alts + 1 else friends = friends + 1 end end
  say("Offered: " .. friends .. " friends, " .. alts .. " of your characters.")
end

-- What you've typed in the To box. The game's own name completion fills in
-- the rest of a name, selected, after the cursor: only what's before it counts.
function Mail:Typed()
  local box = SendMailNameEditBox
  local text = box and box:GetText() or ""
  if type(text) ~= "string" or R.IsSecret(text) then return "" end
  local ok, cur = pcall(function() return box:GetCursorPosition() end)
  if ok and type(cur) == "number" and not R.IsSecret(cur) and cur >= 0 and cur < #text then text = text:sub(1, cur) end
  return text
end

-- People whose name (any word of it) or friend's name starts with what's typed
-- (all of them; the list shows MAX_ROWS at a time and scrolls)
function Mail:Matches(typed)
  typed = (typed or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local out, total = {}, 0
  for _, p in ipairs(self:People()) do
    local name = p.name:lower()
    if name == typed then return {} end -- already typed in full
    local hit = typed == ""
    if not hit then
      for word in (name .. " " .. (p.label or "")):lower():gmatch("%S+") do
        if word:sub(1, #typed) == typed then hit = true; break end
      end
      if not hit and name:sub(1, #typed) == typed then hit = true end
    end
    if hit then
      total = total + 1
      out[#out + 1] = p
    end
  end
  return out, total
end

-- a green dot (the fonts have none)
local ONLINE = "|T" .. T.Icon("dot") .. ":8:8:0:0:16:16:0:16:0:16:143:214:114|t "

function Mail:BuildSuggest()
  if self.sug then return self.sug end
  local f = W.Frame(UIParent, 250, 30, "bg", "line")
  f:SetFrameStrata("DIALOG")
  f:SetPoint("TOPLEFT", MailFrame or SendMailNameEditBox, "TOPRIGHT", 4, -24)
  f.head = W.Text(f, "Send to", 11, "muted", "bold"); f.head:SetPoint("TOPLEFT", 15, -12)
  f.rows = {}
  for i = 1, MAX_ROWS do
    local r = CreateFrame("Button", nil, f)
    r:SetHeight(20)
    r:SetPoint("TOPLEFT", 9, -30 - (i - 1) * 20); r:SetPoint("RIGHT", -17, 0)
    r.hl = W.Fill(r, "raised2", nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:Hide()
    r.name = W.Text(r, "", 12, "text"); r.name:SetPoint("LEFT", 6, 0); r.name:SetPoint("RIGHT", -90, 0)
    r.name:SetWordWrap(false)
    r.note = W.Text(r, "", 10, "muted", nil, "RIGHT"); r.note:SetPoint("RIGHT", -6, 0); r.note:SetWidth(86)
    r.note:SetWordWrap(false)
    r:SetScript("OnEnter", function(s) s.hl:Show() end)
    r:SetScript("OnLeave", function(s) s.hl:Hide() end)
    r:SetScript("OnClick", function(s) Mail:Pick(s.person) end)
    f.rows[i] = r
  end
  f.more = W.Text(f, "", 10, "muted"); f.more:SetPoint("BOTTOMLEFT", 15, 10)
  -- scroll with the mouse wheel; a thin bar on the right shows where you are
  f.track = W.Fill(f, "raised2", nil, "ARTWORK"); f.track:SetWidth(3)
  f.track:SetPoint("TOPRIGHT", -10, -30)
  f.thumb = W.Fill(f, "gold", nil, "OVERLAY"); f.thumb:SetWidth(3)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta) Mail:Scroll(-delta) end)
  f:Hide()
  self.sug = f
  return f
end

function Mail:Pick(p)
  local box = SendMailNameEditBox
  if not (p and box) then return end
  box:SetText(p.name)
  if self.sug then self.sug:Hide() end
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetFocus() end
end

function Mail:Suggest()
  local box = SendMailNameEditBox
  if not box then return end
  local f = self:BuildSuggest()
  local visible = (not SendMailFrame or SendMailFrame:IsVisible()) and box:HasFocus()
  local list = {}
  local typed = visible and self:Typed() or nil
  if visible then list = self:Matches(typed) end
  if typed ~= self.lastTyped then self.offset = 0; self.lastTyped = typed end
  self.list = list
  if #list == 0 then f:Hide(); return end
  self:Draw()
end

-- Move the list by n rows (the mouse wheel)
function Mail:Scroll(n)
  local list = self.list or {}
  local top = math.max(0, #list - MAX_ROWS)
  local o = math.max(0, math.min(top, (self.offset or 0) + n))
  if o ~= self.offset then self.offset = o; self:Draw() end
end

function Mail:Draw()
  local f, list = self.sug, self.list or {}
  if not f then return end
  local top = math.max(0, #list - MAX_ROWS)
  local off = math.max(0, math.min(top, self.offset or 0))
  self.offset = off
  local shown = math.min(MAX_ROWS, #list)
  for i, r in ipairs(f.rows) do
    local p = list[off + i]
    r.person = p
    if p then
      r.name:SetText((p.online and ONLINE or "") .. p.name)
      r.note:SetText(p.note or "")
      r:Show()
    else
      r:Hide()
    end
  end
  local scrolls = #list > MAX_ROWS
  f.more:SetText(scrolls and ((off + 1) .. "\226\128\147" .. (off + shown) .. " of " .. #list .. " \194\183 scroll or type") or "")
  f:SetHeight(42 + shown * 20 + (scrolls and 16 or 0))
  f.track:SetShown(scrolls); f.thumb:SetShown(scrolls)
  if scrolls then
    local h = shown * 20
    f.track:SetHeight(h)
    local th = math.max(12, h * MAX_ROWS / #list)
    f.thumb:SetHeight(th)
    f.thumb:ClearAllPoints()
    f.thumb:SetPoint("TOPRIGHT", -10, -30 - (h - th) * off / top)
  end
  f:Show()
end

function Mail:HookSuggest()
  local box = SendMailNameEditBox
  if self.hooked or not box then return end
  self.hooked = true
  box:HookScript("OnTextChanged", function() Mail:Suggest() end)
  box:HookScript("OnEditFocusGained", function() Mail:LearnFriends(); Mail:Suggest() end)
  -- wait a moment so a click on the list lands before it hides
  box:HookScript("OnEditFocusLost", function() R:After(0.2, function() Mail:Suggest() end) end)
  if SendMailFrame then SendMailFrame:HookScript("OnHide", function() if Mail.sug then Mail.sug:Hide() end end) end
  -- The game may replace the box's own change script (its name completion), which
  -- drops our hook: also watch the text ourselves while you're typing in it.
  -- Losing focus is left to the hook above (it waits so a click on the list lands).
  local w = CreateFrame("Frame", nil, SendMailFrame or MailFrame or UIParent)
  w:SetScript("OnUpdate", function(s, el)
    s.t = (s.t or 0) + el
    if s.t < 0.1 then return end
    s.t = 0
    local b = SendMailNameEditBox
    if not (b and b:HasFocus()) then s.last = nil; return end
    local now = Mail:Typed()
    if now ~= s.last then
      s.last = now
      local ok, err = pcall(Mail.Suggest, Mail)
      if not ok then R:Error("mail suggest", err) end
    end
  end)
end

function Mail:Enable()
  local learn = function() pcall(Mail.LearnFriends, Mail) end
  R:On("BN_FRIEND_INFO_CHANGED", learn)
  R:On("BN_FRIEND_ACCOUNT_ONLINE", learn)
  R:On("FRIENDLIST_UPDATE", learn)
  R:On("PLAYER_ENTERING_WORLD", function() R:After(5, learn) end)
  R:On("MAIL_SHOW", function() learn(); Mail:HookSuggest() end)
  R:On("MAIL_CLOSED", function() if Mail.sug then Mail.sug:Hide() end end)
  if type(SendMail) == "function" then
    hooksecurefunc("SendMail", function(recipient) pcall(Mail.OnSend, Mail, recipient) end)
  end
  if C_Mail and type(C_Mail.SendMail) == "function" then
    hooksecurefunc(C_Mail, "SendMail", function(recipient) pcall(Mail.OnSend, Mail, recipient) end)
  end
  R:On("MAIL_SEND_SUCCESS", function() Mail:OnSent() end)
  R:On("MAIL_FAILED", function() Mail.pending = nil end)
  R:On("MAIL_SHOW", function() Mail.open = true; R:After(0.5, function() Mail:ScanInbox() end) end)
  R:On("MAIL_INBOX_UPDATE", function() Mail:ScanInbox() end)
  R:On("MAIL_CLOSED", function() Mail:ScanInbox(); Mail.open = false end)
end
