-- ROZZAui theme: colours, fonts, money formatting.
local _, R = ...
local T = {}
R.T = T

local MEDIA = "Interface\\AddOns\\ROZZAui\\Media\\"
T.media = MEDIA

local function rgb(hex)
  return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, hex = hex }
end

T.c = {
  bg       = rgb("17100B"), -- the leather, where a plain colour is needed
  raised   = rgb("140D08"), -- cards
  raised2  = rgb("1F150D"),
  field    = rgb("0B0705"),
  line     = rgb("6F5029"),
  lineSoft = rgb("4A3620"),
  text     = rgb("F4E8CF"),
  soft     = rgb("DCC9A6"),
  muted    = rgb("B8A27F"),
  dim      = rgb("8A7656"),
  gold     = rgb("E3B45C"),
  goldText = rgb("FFE9B8"),
  goldSoft = rgb("F3D48F"), -- titles
  goldBg   = rgb("3A2712"),
  crimson  = rgb("7A1822"),
  vendor   = rgb("8CC4FF"),
  vendorBg = rgb("14283C"),
  gain     = rgb("8FD672"),
  gainBg   = rgb("16260F"),
  gainLn   = rgb("4F7A38"),
  loss     = rgb("FF9580"),
  lossBg   = rgb("2E1210"),
  lossLn   = rgb("8A3A2C"),
  de       = rgb("CBAAFF"),
  deBg     = rgb("271A3A"),
  warn     = rgb("FFC061"),
}

function T.Hex(name, text)
  return "|cff" .. T.c[name].hex .. text .. "|r"
end

---------------------------------------------------------------------------
-- Fonts (bundled Cabin + Almendra, falling back to the game font). Almendra is
-- for titles only: its numbers are old-style and it has no minus sign.
---------------------------------------------------------------------------
T.fonts = {
  regular = MEDIA .. "Cabin-Regular.ttf",
  bold    = MEDIA .. "Cabin-SemiBold.ttf",
  title   = MEDIA .. "Almendra-Bold.ttf",
}

local fontCache = {}
-- T.Font("regular", 12) -> a FontObject
function T.Font(kind, size)
  kind, size = kind or "regular", size or 12
  if kind ~= "title" then size = size + 1 end -- Cabin draws small for its size
  local key = kind .. size
  if fontCache[key] then return fontCache[key] end
  local fo = CreateFont("ROZZAuiFont_" .. key)
  -- a font object's SetFont gives no answer (only a text's does): ask what it has
  fo:SetFont(T.fonts[kind] or T.fonts.regular, size, "")
  if not fo:GetFont() then fo:SetFont(STANDARD_TEXT_FONT, size, "") end
  fo:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
  fo:SetShadowOffset(1, -1); fo:SetShadowColor(0, 0, 0, 0.75)
  fontCache[key] = fo
  return fo
end

---------------------------------------------------------------------------
-- Money: 6g 25s 34c with coloured letters
---------------------------------------------------------------------------
local G, S, C = "|cffF0C050g|r", "|cffD5DDE6s|r", "|cffE39A63c|r"

-- color (optional): a theme colour name for the numbers, e.g. T.Money(v, "gain")
function T.Money(copper, color)
  if copper == nil then return T.Hex("dim", "—") end
  copper = math.floor(math.abs(copper) + 0.5)
  local g = math.floor(copper / 10000)
  local s = math.floor(copper / 100) % 100
  local c = copper % 100
  local function n(v) return (color and T.c[color]) and T.Hex(color, tostring(v)) or tostring(v) end
  if g > 0 then
    return n(g) .. G .. (s > 0 and (" " .. n(s) .. S) or "") .. (c > 0 and (" " .. n(c) .. C) or "")
  elseif s > 0 then
    return n(s) .. S .. (c > 0 and (" " .. n(c) .. C) or "")
  end
  return n(c) .. C
end

-- "+14c" in green, "−9c" in red. approx adds "~".
function T.Signed(copper, approx)
  if copper == nil then return T.Hex("dim", "—") end
  local pre = approx and "~" or ""
  if copper > 0.5 then
    return "|cff" .. T.c.gain.hex .. "+" .. pre .. "|r" .. T.Money(copper, "gain")
  elseif copper < -0.5 then
    return "|cff" .. T.c.loss.hex .. "\226\136\146" .. pre .. "|r" .. T.Money(-copper, "loss")
  end
  return T.Hex("muted", "0")
end

function T.SetColor(region, name, alpha)
  local c = T.c[name]
  if region.SetTextColor then
    region:SetTextColor(c[1], c[2], c[3], alpha or 1)
  else
    region:SetColorTexture(c[1], c[2], c[3], alpha or 1)
  end
end

function T.Icon(name)
  return MEDIA .. "Icons\\" .. name
end
