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
  D.counts = nil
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
  D.counts = nil
  R:Fire("MAIL_RECORD_CHANGED")
end

function Mail:Enable()
  if type(SendMail) == "function" then
    hooksecurefunc("SendMail", function(recipient) pcall(Mail.OnSend, Mail, recipient) end)
  end
  if C_Mail and type(C_Mail.SendMail) == "function" then
    hooksecurefunc(C_Mail, "SendMail", function(recipient) pcall(Mail.OnSend, Mail, recipient) end)
  end
  R:On("MAIL_SEND_SUCCESS", function() Mail:OnSent() end)
  R:On("MAIL_FAILED", function() Mail.pending = nil end)
  R:On("MAIL_SHOW", function() Mail.open = true; C_Timer.After(0.5, function() Mail:ScanInbox() end) end)
  R:On("MAIL_INBOX_UPDATE", function() Mail:ScanInbox() end)
  R:On("MAIL_CLOSED", function() Mail:ScanInbox(); Mail.open = false end)
end
