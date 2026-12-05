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
  bg       = rgb("111318"), -- window
  bar      = rgb("13161B"), -- title bars
  rail     = rgb("0F1115"),
  raised   = rgb("15181E"), -- cards
  raised2  = rgb("1C2028"),
  field    = rgb("0D0F13"),
  line     = rgb("2A2F38"),
  lineSoft = rgb("1E2229"),
  text     = rgb("E8E6E1"),
  soft     = rgb("C9CDD3"),
  muted    = rgb("8A919B"),
  dim      = rgb("5C636D"),
  gold     = rgb("E0B25A"),
  goldText = rgb("F2E3C2"),
  goldSoft = rgb("F2CC80"),
  goldBg   = rgb("2A2416"),
  selBg    = rgb("1E1A12"),
  vendor   = rgb("6CB6FF"),
  vendorBg = rgb("14263A"),
  vendorLn = rgb("1F3A57"),
  gain     = rgb("5FD39A"),
  gainBg   = rgb("16301F"),
  gainLn   = rgb("275A39"),
  loss     = rgb("FF8A7A"),
  lossBg   = rgb("2A1C1A"),
  lossLn   = rgb("5A2C27"),
  de       = rgb("B794FF"),
  deBg     = rgb("231A33"),
  warn     = rgb("FFB066"),
  copper   = rgb("D08A55"),
  silver   = rgb("C9CDD3"),
}

function T.Hex(name, text)
  return "|cff" .. T.c[name].hex .. text .. "|r"
end

---------------------------------------------------------------------------
-- Fonts (bundled Inter + Marcellus, falling back to the game font)
---------------------------------------------------------------------------
T.fonts = {
  regular = MEDIA .. "Inter-Regular.ttf",
  bold    = MEDIA .. "Inter-SemiBold.ttf",
  title   = MEDIA .. "Marcellus.ttf",
}

local fontCache = {}
-- T.Font("regular", 12) -> a FontObject
function T.Font(kind, size)
  kind, size = kind or "regular", size or 12
  local key = kind .. size
  if fontCache[key] then return fontCache[key] end
  local fo = CreateFont("ROZZAuiFont_" .. key)
  if not fo:SetFont(T.fonts[kind] or T.fonts.regular, size, "") then
    fo:SetFont(STANDARD_TEXT_FONT, size, "")
  end
  fo:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
  fo:SetShadowOffset(0, 0)
  fontCache[key] = fo
  return fo
end

---------------------------------------------------------------------------
-- Money: 6g 25s 34c with coloured letters
---------------------------------------------------------------------------
local G, S, C = "|cffE0B25Ag|r", "|cffC9CDD3s|r", "|cffD08A55c|r"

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
    return "|cff" .. T.c.gain.hex .. "+" .. pre .. "|r" .. T.Money(copper)
  elseif copper < -0.5 then
    return "|cff" .. T.c.loss.hex .. "\226\136\146" .. pre .. "|r" .. T.Money(-copper)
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
