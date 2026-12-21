-- /rozza errors: what went wrong lately, in a box you can copy from (chat
-- can't be copied). The log itself is R:Error in Init.lua.
local _, R = ...
local T, W = R.T, R.W

function R:ErrorText()
  local out = {}
  for i = #self.errors, 1, -1 do
    local e = self.errors[i]
    out[#out + 1] = (e.at or "") .. "  v" .. tostring(e.version) .. "  " .. tostring(e.where)
      .. ((e.n or 1) > 1 and ("  (" .. e.n .. " times)") or "") .. "\n" .. tostring(e.text)
  end
  return table.concat(out, "\n\n")
end

function R:ClearErrors()
  wipe(self.errors)
  if self.errorBox then self.errorBox:Hide() end
end

function R:ShowErrors()
  if #self.errors == 0 then self:Print("no errors kept.") return end
  local f = self.errorBox
  if not f then
    f = CreateFrame("Frame", "ROZZAuiErrors", UIParent, "BackdropTemplate")
    self.errorBox = f
    f:SetSize(620, 380); f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true)
    W.Skin(f, "bg", "line")
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
    table.insert(UISpecialFrames, "ROZZAuiErrors")
    W.Text(f, "Errors", 14, "text", "bold"):SetPoint("TOPLEFT", 14, -12)
    W.Text(f, "Newest first. Click in the box, Ctrl+A then Ctrl+C to copy.", 11, "muted"):SetPoint("TOPLEFT", 14, -32)
    W.IconButton(f, "close", 26, function() f:Hide() end, "Close"):SetPoint("TOPRIGHT", -6, -6)
    W.Button(f, "Clear", "secondary", function() R:ClearErrors() end):SetPoint("BOTTOMRIGHT", -12, 10)
    local back = W.Frame(f, 10, 10, "field", "lineSoft")
    back:SetPoint("TOPLEFT", 12, -52); back:SetPoint("BOTTOMRIGHT", -12, 44)
    local scroll, page = W.Scroll(back)
    scroll:SetPoint("TOPLEFT", 6, -6); scroll:SetPoint("BOTTOMRIGHT", -6, 6)
    page:SetWidth(580)
    local box = CreateFrame("EditBox", nil, page)
    box:SetMultiLine(true); box:SetAutoFocus(false)
    box:SetFontObject(T.Font("regular", 11))
    box:SetPoint("TOPLEFT"); box:SetWidth(576)
    box:SetScript("OnEscapePressed", function(s) s:ClearFocus(); f:Hide() end)
    box:SetScript("OnTextChanged", function(s, user)
      if user then s:SetText(R:ErrorText()) end -- to read and copy, not to type in
      scroll:SetContentHeight((s:GetHeight() or 0) + 10)
    end)
    f.box = box
  end
  f.box:SetText(self:ErrorText())
  f:Show()
end
