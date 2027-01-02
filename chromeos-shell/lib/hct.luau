--!nonstrict
-- Pure Luau implementation of Google Material Color Utilities HCT / CAM16
-- and ChromeOS GM3 (Jelly) tonal palette generation.
-- Mirrors Chromium ui/color/dynamic_color/palette_factory.cc,
-- ash/style/harmonized_colors.cc, and ash/style/sparkle_colors.cc.

local M = {}

local atan2 = math.atan2 or math.atan

local SRGB_TO_XYZ = {
  { 0.41233895, 0.35762064, 0.18051042 },
  { 0.2126, 0.7152, 0.0722 },
  { 0.01932141, 0.11916382, 0.95034478 },
}

local XYZ_TO_SRGB = {
  { 3.2413774792388685, -1.5376652402851851, -0.49885366846268053 },
  { -0.9691452513005321, 1.8758853451067872, 0.04156585616912061 },
  { 0.05562093689691305, -0.20395524564742123, 1.0571799111220335 },
}

local WHITE_POINT_D65 = { 95.047, 100.0, 108.883 }

local XYZ_TO_CAM16RGB = {
  { 0.401288, 0.650173, -0.051461 },
  { -0.250268, 1.204414, 0.045854 },
  { -0.002079, 0.048952, 0.953127 },
}

local CAM16RGB_TO_XYZ = {
  { 1.8620678, -1.0112547, 0.14918678 },
  { 0.38752654, 0.62144744, -0.00897398 },
  { -0.0158415, -0.03412294, 1.0499644 },
}

local function matrixMul(v, m)
  return {
    v[1] * m[1][1] + v[2] * m[1][2] + v[3] * m[1][3],
    v[1] * m[2][1] + v[2] * m[2][2] + v[3] * m[2][3],
    v[1] * m[3][1] + v[2] * m[3][2] + v[3] * m[3][3],
  }
end

local function sign(x)
  if x > 0 then
    return 1
  elseif x < 0 then
    return -1
  end
  return 0
end

local function cbrt(x)
  if x < 0 then
    return -((-x) ^ (1 / 3))
  end
  return x ^ (1 / 3)
end

local function round(x)
  return math.floor(x + 0.5)
end

local function linearized(rgbComponent)
  local normalized = rgbComponent / 255.0
  if normalized <= 0.040449936 then
    return (normalized / 12.92) * 100.0
  end
  return (((normalized + 0.055) / 1.055) ^ 2.4) * 100.0
end

local function delinearized(rgbComponent)
  local normalized = rgbComponent / 100.0
  local delin
  if normalized <= 0.0031308 then
    delin = normalized * 12.92
  else
    delin = 1.055 * (normalized ^ (1.0 / 2.4)) - 0.055
  end
  return math.max(0, math.min(255, round(delin * 255.0)))
end

local function labF(t)
  local e = 216.0 / 24389.0
  local kappa = 24389.0 / 27.0
  if t > e then
    return cbrt(t)
  end
  return (kappa * t + 16.0) / 116.0
end

local function labInvF(ft)
  local e = 216.0 / 24389.0
  local kappa = 24389.0 / 27.0
  local ft3 = ft * ft * ft
  if ft3 > e then
    return ft3
  end
  return (116.0 * ft - 16.0) / kappa
end

local function yFromLstar(lstar)
  return 100.0 * labInvF((lstar + 16.0) / 116.0)
end

local function lstarFromY(y)
  return labF(y / 100.0) * 116.0 - 16.0
end

local function lerp(a, b, t)
  return (1.0 - t) * a + t * b
end

function M.sanitizeDegrees(deg)
  local d = deg % 360.0
  if d < 0 then
    d = d + 360.0
  end
  return d
end

local function makeDefaultViewingConditions()
  local whitePoint = WHITE_POINT_D65
  local adaptingLuminance = ((200.0 / math.pi) * yFromLstar(50.0)) / 100.0
  local backgroundLstar = 50.0
  local surround = 2.0
  local f = 0.8 + surround / 10.0
  local c = lerp(0.59, 0.69, (f - 0.9) * 10.0)
  local nc = f
  local rgbW = matrixMul(whitePoint, XYZ_TO_CAM16RGB)
  local d = f * (1.0 - (1.0 / 3.6) * math.exp((-adaptingLuminance - 42.0) / 92.0))
  d = math.max(0.0, math.min(1.0, d))
  local rgbD = {
    d * (100.0 / rgbW[1]) + 1.0 - d,
    d * (100.0 / rgbW[2]) + 1.0 - d,
    d * (100.0 / rgbW[3]) + 1.0 - d,
  }
  local k = 1.0 / (5.0 * adaptingLuminance + 1.0)
  local k4 = k * k * k * k
  local k4f = 1.0 - k4
  local fl = k4 * adaptingLuminance + 0.1 * k4f * k4f * cbrt(5.0 * adaptingLuminance)
  local n = yFromLstar(backgroundLstar) / whitePoint[2]
  local z = 1.48 + math.sqrt(n)
  local nbb = 0.725 / (n ^ 0.2)
  local ncb = nbb
  local rgbA = {}
  for i = 1, 3 do
    local af = ((fl * rgbD[i] * rgbW[i]) / 100.0) ^ 0.42
    rgbA[i] = (400.0 * af) / (af + 27.13)
  end
  local aw = (2.0 * rgbA[1] + rgbA[2] + 0.05 * rgbA[3]) * nbb
  return {
    n = n,
    aw = aw,
    nbb = nbb,
    ncb = ncb,
    c = c,
    nc = nc,
    rgbD = rgbD,
    fl = fl,
    z = z,
  }
end

local VC = makeDefaultViewingConditions()

function M.hexToRgb(hex)
  local clean = tostring(hex or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^#", "")
  if #clean == 8 then
    clean = clean:sub(1, 6)
  elseif #clean == 3 then
    clean = clean:sub(1, 1):rep(2) .. clean:sub(2, 2):rep(2) .. clean:sub(3, 3):rep(2)
  end
  if #clean ~= 6 or not clean:match("^[0-9a-fA-F]+$") then
    return { 102, 157, 246 }
  end
  return {
    tonumber(clean:sub(1, 2), 16) or 0,
    tonumber(clean:sub(3, 4), 16) or 0,
    tonumber(clean:sub(5, 6), 16) or 0,
  }
end

function M.rgbToHex(rgb)
  local r = math.max(0, math.min(255, round(rgb[1])))
  local g = math.max(0, math.min(255, round(rgb[2])))
  local b = math.max(0, math.min(255, round(rgb[3])))
  return string.format("#%02x%02x%02x", r, g, b)
end

function M.rgbToHexAlpha(rgb, alpha)
  local a = math.max(0, math.min(255, round(alpha * 255)))
  return string.format("%s%02x", M.rgbToHex(rgb), a)
end

function M.alphaBlend(fg, alpha, bg)
  local a = math.max(0, math.min(1, alpha))
  local inv = 1.0 - a
  return {
    math.max(0, math.min(255, round(fg[1] * a + bg[1] * inv))),
    math.max(0, math.min(255, round(fg[2] * a + bg[2] * inv))),
    math.max(0, math.min(255, round(fg[3] * a + bg[3] * inv))),
  }
end

-- Chromium crbug.com/1457314: substitute #010101 for #000000 so libmonet produces
-- neutral blue instead of pink.
function M.normalizeSeedColor(hex)
  local rgb = M.hexToRgb(hex)
  if rgb[1] == 0 and rgb[2] == 0 and rgb[3] == 0 then
    return "#010101"
  end
  return M.rgbToHex(rgb)
end

function M.rgbToHsvHue(rgb)
  local r = rgb[1] / 255.0
  local g = rgb[2] / 255.0
  local b = rgb[3] / 255.0
  local maxV = math.max(r, g, b)
  local minV = math.min(r, g, b)
  local delta = maxV - minV
  if delta == 0 then
    return 0
  end
  local h
  if maxV == r then
    h = ((g - b) / delta) % 6
  elseif maxV == g then
    h = (b - r) / delta + 2
  else
    h = (r - g) / delta + 4
  end
  return M.sanitizeDegrees(h * 60)
end

function M.rgbToHct(rgb)
  local rl = linearized(rgb[1])
  local gl = linearized(rgb[2])
  local bl = linearized(rgb[3])
  local xyz = matrixMul({ rl, gl, bl }, SRGB_TO_XYZ)
  local cam = matrixMul(xyz, XYZ_TO_CAM16RGB)
  local rD = VC.rgbD[1] * cam[1]
  local gD = VC.rgbD[2] * cam[2]
  local bD = VC.rgbD[3] * cam[3]
  local rAf = ((VC.fl * math.abs(rD)) / 100.0) ^ 0.42
  local gAf = ((VC.fl * math.abs(gD)) / 100.0) ^ 0.42
  local bAf = ((VC.fl * math.abs(bD)) / 100.0) ^ 0.42
  local rA = sign(rD) * ((400.0 * rAf) / (rAf + 27.13))
  local gA = sign(gD) * ((400.0 * gAf) / (gAf + 27.13))
  local bA = sign(bD) * ((400.0 * bAf) / (bAf + 27.13))
  local a = (11.0 * rA - 12.0 * gA + bA) / 11.0
  local bC = (rA + gA - 2.0 * bA) / 9.0
  local u = (20.0 * rA + 20.0 * gA + 21.0 * bA) / 20.0
  local p2 = (40.0 * rA + 20.0 * gA + bA) / 20.0
  local hue = M.sanitizeDegrees((atan2(bC, a) * 180.0) / math.pi)
  local ac = p2 * VC.nbb
  local j = ac <= 0 and 0 or (100.0 * ((ac / VC.aw) ^ (VC.c * VC.z)))
  local huePrime = hue < 20.14 and (hue + 360.0) or hue
  local eHue = 0.25 * (math.cos((huePrime * math.pi) / 180.0 + 2.0) + 3.8)
  local p1 = (50000.0 / 13.0) * eHue * VC.nc * VC.ncb
  local t = (p1 * math.sqrt(a * a + bC * bC)) / (u + 0.305)
  local alpha = t <= 0 and 0 or ((t ^ 0.9) * ((1.64 - (0.29 ^ VC.n)) ^ 0.73))
  local chroma = alpha * math.sqrt(j / 100.0)
  local tone = lstarFromY(xyz[2])
  return { hue = hue, chroma = chroma, tone = tone }
end

local C2X_11, C2X_12, C2X_13 = CAM16RGB_TO_XYZ[1][1], CAM16RGB_TO_XYZ[1][2], CAM16RGB_TO_XYZ[1][3]
local C2X_21, C2X_22, C2X_23 = CAM16RGB_TO_XYZ[2][1], CAM16RGB_TO_XYZ[2][2], CAM16RGB_TO_XYZ[2][3]
local C2X_31, C2X_32, C2X_33 = CAM16RGB_TO_XYZ[3][1], CAM16RGB_TO_XYZ[3][2], CAM16RGB_TO_XYZ[3][3]

local X2S_11, X2S_12, X2S_13 = XYZ_TO_SRGB[1][1], XYZ_TO_SRGB[1][2], XYZ_TO_SRGB[1][3]
local X2S_21, X2S_22, X2S_23 = XYZ_TO_SRGB[2][1], XYZ_TO_SRGB[2][2], XYZ_TO_SRGB[2][3]
local X2S_31, X2S_32, X2S_33 = XYZ_TO_SRGB[3][1], XYZ_TO_SRGB[3][2], XYZ_TO_SRGB[3][3]

local ALPHA_DENOM = (1.64 - (0.29 ^ VC.n)) ^ 0.73
local INV_C_Z = 1.0 / VC.c / VC.z
local INV_09 = 1.0 / 0.9
local INV_FL_100 = 100.0 / VC.fl
local INV_042 = 1.0 / 0.42
local INV_RGBD1, INV_RGBD2, INV_RGBD3 = 1.0 / VC.rgbD[1], 1.0 / VC.rgbD[2], 1.0 / VC.rgbD[3]

function M.hctToRgb(hue, chroma, tone)
  if tone <= 0.0001 then
    return { 0, 0, 0 }
  end
  if tone >= 99.9999 then
    return { 255, 255, 255 }
  end

  local targetY = yFromLstar(tone)
  if chroma <= 1e-4 then
    local v = delinearized(targetY)
    return { v, v, v }
  end

  local hRad = (hue * math.pi) / 180.0
  local eHue = 0.25 * (math.cos(hRad + 2.0) + 3.8)
  local p1 = eHue * (50000.0 / 13.0) * VC.nc * VC.ncb
  local hSin = math.sin(hRad)
  local hCos = math.cos(hRad)
  local aw = VC.aw
  local nbb = VC.nbb
  local eps = -1e-4
  local maxEps = 100.0 + 1e-4
  local jHint = tone

  -- Warm-started bracketed secant/bisection solver: converges in ~5 iterations
  -- (instead of 26 fixed bisections) with zero inner-loop calls/allocations so
  -- worst-case Vibrant + Spec 2026 compiles well inside Noctalia's Luau callback budget.
  local function findJForChroma(c)
    local low, high = 0.0, 100.0
    local yLow, yHigh = 0.0, nil
    local bestR, bestG, bestB, bestY, bestJ = nil, nil, nil, nil, nil
    local mid = jHint
    if mid <= 0.5 or mid >= 99.5 then
      mid = 50.0
    end
    for iter = 1, 20 do
      if iter > 1 then
        if yLow ~= nil and yHigh ~= nil and (yHigh - yLow) > 1e-9 and (iter % 4) ~= 0 then
          local frac = (targetY - yLow) / (yHigh - yLow)
          if frac < 0.05 then
            frac = 0.05
          elseif frac > 0.95 then
            frac = 0.95
          end
          mid = low + (high - low) * frac
        else
          mid = (low + high) * 0.5
        end
      end

      local m01 = mid * 0.01
      local alpha = c / math.sqrt(m01)
      local t = (alpha / ALPHA_DENOM) ^ INV_09
      local p2 = (aw * (m01 ^ INV_C_Z)) / nbb
      local gamma = (23.0 * (p2 + 0.305) * t) / (23.0 * p1 + 11.0 * t * hCos + 108.0 * t * hSin)
      local a = gamma * hCos
      local b = gamma * hSin
      local rA = (460.0 * p2 + 451.0 * a + 288.0 * b) / 1403.0
      local gA = (460.0 * p2 - 891.0 * a - 261.0 * b) / 1403.0
      local bA = (460.0 * p2 - 220.0 * a - 6300.0 * b) / 1403.0

      local rAbs = rA < 0 and -rA or rA
      local gAbs = gA < 0 and -gA or gA
      local bAbs = bA < 0 and -bA or bA
      if rAbs >= 399.999 or gAbs >= 399.999 or bAbs >= 399.999 then
        high = mid
        yHigh = nil
      else
        local rMag = INV_FL_100 * (((27.13 * rAbs) / (400.0 - rAbs)) ^ INV_042)
        local gMag = INV_FL_100 * (((27.13 * gAbs) / (400.0 - gAbs)) ^ INV_042)
        local bMag = INV_FL_100 * (((27.13 * bAbs) / (400.0 - bAbs)) ^ INV_042)
        local rF = (rA < 0 and -rMag or (rA > 0 and rMag or 0)) * INV_RGBD1
        local gF = (gA < 0 and -gMag or (gA > 0 and gMag or 0)) * INV_RGBD2
        local bF = (bA < 0 and -bMag or (bA > 0 and bMag or 0)) * INV_RGBD3
        local y = rF * C2X_21 + gF * C2X_22 + bF * C2X_23
        local dy = y - targetY
        if dy < 0 then
          low = mid
          yLow = y
        else
          high = mid
          yHigh = y
        end
        bestY = y
        bestJ = mid
        if (dy < 0 and -dy or dy) < 0.0005 or (high - low) < 1e-4 or iter == 20 then
          local x = rF * C2X_11 + gF * C2X_12 + bF * C2X_13
          local z = rF * C2X_31 + gF * C2X_32 + bF * C2X_33
          bestR = x * X2S_11 + y * X2S_12 + z * X2S_13
          bestG = x * X2S_21 + y * X2S_22 + z * X2S_23
          bestB = x * X2S_31 + y * X2S_32 + z * X2S_33
          break
        end
      end
    end
    if bestY == nil or math.abs(bestY - targetY) > 0.05 then
      return nil, nil, nil
    end
    if bestJ ~= nil then
      jHint = bestJ
    end
    return bestR, bestG, bestB
  end

  local cCap = chroma > 125.0 and 125.0 or chroma
  local r, g, b = findJForChroma(cCap)
  local inGamut = r ~= nil
    and r >= eps and r <= maxEps
    and g >= eps and g <= maxEps
    and b >= eps and b <= maxEps

  if not inGamut then
    local cLow = 0.0
    local cHigh = cCap
    r, g, b = targetY, targetY, targetY
    for _ = 1, 14 do
      local cMid = (cLow + cHigh) * 0.5
      local r2, g2, b2 = findJForChroma(cMid)
      if r2 ~= nil
        and r2 >= eps and r2 <= maxEps
        and g2 >= eps and g2 <= maxEps
        and b2 >= eps and b2 <= maxEps
      then
        cLow = cMid
        r, g, b = r2, g2, b2
      else
        cHigh = cMid
      end
      if (cHigh - cLow) < 0.015 then
        break
      end
    end
  end

  if r == nil then
    return { 128, 128, 128 }
  end
  return { delinearized(r), delinearized(g), delinearized(b) }
end

local TonalPalette = {}
TonalPalette.__index = TonalPalette

function TonalPalette.new(hue, chroma)
  return setmetatable({
    hue = M.sanitizeDegrees(hue),
    chroma = math.max(0, chroma),
    _cache = {},
  }, TonalPalette)
end

function TonalPalette:toneRgb(tone)
  local cached = self._cache[tone]
  if cached ~= nil then
    return cached
  end
  local rgb = M.hctToRgb(self.hue, self.chroma, tone)
  self._cache[tone] = rgb
  return rgb
end

function TonalPalette:toneHex(tone)
  return M.rgbToHex(self:toneRgb(tone))
end

M.TonalPalette = TonalPalette

local function getRotatedHue(sourceHue, tbl)
  for _, pair in ipairs(tbl) do
    if pair[1] >= sourceHue then
      return M.sanitizeDegrees(sourceHue + pair[2])
    end
  end
  return sourceHue
end

local function getAdjustedChroma(sourceHue, tbl)
  for _, pair in ipairs(tbl) do
    if pair[1] >= sourceHue then
      return pair[2]
    end
  end
  return tbl[1][2]
end

local VIBRANT_SECONDARY_ROTATIONS = {
  { 0, 18 }, { 41, 15 }, { 61, 10 }, { 101, 12 }, { 131, 15 },
  { 181, 18 }, { 251, 15 }, { 301, 12 }, { 360, 12 },
}

local VIBRANT_TERTIARY_ROTATIONS = {
  { 0, 35 }, { 41, 30 }, { 61, 20 }, { 101, 25 }, { 131, 30 },
  { 181, 35 }, { 251, 30 }, { 301, 25 }, { 360, 25 },
}

local NEUTRAL_PRIMARY_CHROMA = {
  { 0, 12.0 }, { 260, 12.0 }, { 315, 20.0 }, { 360, 12.0 },
}

local EXPRESSIVE_SECONDARY_ROTATIONS = {
  { 0, 45 }, { 21, 95 }, { 51, 45 }, { 121, 20 }, { 151, 45 },
  { 191, 90 }, { 271, 45 }, { 321, 45 }, { 360, 45 },
}

local EXPRESSIVE_TERTIARY_ROTATIONS = {
  { 0, 120 }, { 21, 120 }, { 51, 20 }, { 121, 45 }, { 151, 20 },
  { 191, 15 }, { 271, 20 }, { 321, 120 }, { 360, 120 },
}

local function getCmfErrorHue(primaryHue, tertiaryHue)
  if primaryHue <= 8 then
    return tertiaryHue <= 24 and 28 or (tertiaryHue <= 32 and 16 or 20)
  elseif primaryHue <= 16 then
    return tertiaryHue <= 24 and 32 or (tertiaryHue <= 32 and 20 or 24)
  elseif primaryHue <= 20 then
    return tertiaryHue <= 28 and 32 or (tertiaryHue <= 32 and 24 or 28)
  elseif primaryHue <= 28 then
    return tertiaryHue <= 24 and 32 or 16
  elseif primaryHue <= 32 then
    return tertiaryHue <= 20 and 24 or (tertiaryHue <= 28 and 16 or 20)
  elseif primaryHue <= 40 then
    return (tertiaryHue > 20 and tertiaryHue <= 28) and 16 or 24
  elseif primaryHue <= 152 then
    return (tertiaryHue > 24 and tertiaryHue <= 36) and 20 or 32
  elseif primaryHue <= 272 then
    return (tertiaryHue > 20 and tertiaryHue <= 28) and 16 or 24
  end
  return (tertiaryHue > 12 and tertiaryHue <= 28) and 32 or 16
end

function M.generateCorePalettes(seedHex, scheme, specVersion)
  local effectiveSeed = M.normalizeSeedColor(seedHex)
  local hct = M.rgbToHct(M.hexToRgb(effectiveSeed))
  local hue = hct.hue
  local seedChroma = hct.chroma
  local errPal = TonalPalette.new(25.0, 84.0)

  if specVersion == "2026" then
    local errChroma = math.max(seedChroma, 50.0)
    if scheme == "vibrant" then
      local secondaryHue = getRotatedHue(hue, VIBRANT_SECONDARY_ROTATIONS)
      local tertiaryHue = getRotatedHue(hue, VIBRANT_TERTIARY_ROTATIONS)
      return {
        primary = TonalPalette.new(hue, 200.0),
        secondary = TonalPalette.new(secondaryHue, math.max(36.0, seedChroma * 0.65)),
        tertiary = TonalPalette.new(tertiaryHue, math.max(44.0, seedChroma * 0.85)),
        neutral = TonalPalette.new(hue, math.min(18.0, math.max(10.0, seedChroma * 0.22))),
        neutralvariant = TonalPalette.new(hue, math.min(28.0, math.max(16.0, seedChroma * 0.34))),
        error = TonalPalette.new(getCmfErrorHue(hue, tertiaryHue), errChroma),
      }
    elseif scheme == "neutral" or scheme == "static" then
      local baseNeutralChroma = getAdjustedChroma(hue, NEUTRAL_PRIMARY_CHROMA)
      return {
        primary = TonalPalette.new(hue, math.max(baseNeutralChroma + 4.0, seedChroma * 0.35)),
        secondary = TonalPalette.new(hue, math.max(10.0, seedChroma * 0.22)),
        tertiary = TonalPalette.new(hue, math.max(20.0, seedChroma * 0.35)),
        neutral = TonalPalette.new(hue, math.min(8.0, math.max(4.0, seedChroma * 0.1))),
        neutralvariant = TonalPalette.new(hue, math.min(12.0, math.max(6.0, seedChroma * 0.17))),
        error = TonalPalette.new(getCmfErrorHue(hue, hue), errChroma),
      }
    elseif scheme == "expressive" then
      local primaryHue = M.sanitizeDegrees(hue - 90.0)
      local secondaryHue = getRotatedHue(hue, EXPRESSIVE_SECONDARY_ROTATIONS)
      local tertiaryHue = getRotatedHue(hue, EXPRESSIVE_TERTIARY_ROTATIONS)
      return {
        primary = TonalPalette.new(primaryHue, math.max(52.0, seedChroma)),
        secondary = TonalPalette.new(secondaryHue, math.max(36.0, seedChroma * 0.65)),
        tertiary = TonalPalette.new(tertiaryHue, math.max(44.0, seedChroma * 0.85)),
        neutral = TonalPalette.new(hue, math.min(18.0, math.max(10.0, seedChroma * 0.22))),
        neutralvariant = TonalPalette.new(hue, math.min(28.0, math.max(16.0, seedChroma * 0.34))),
        error = TonalPalette.new(getCmfErrorHue(primaryHue, tertiaryHue), errChroma),
      }
    end

    -- Default: tonal_spot (2026 CMF)
    local tertiaryHue = M.sanitizeDegrees(hue + 60.0)
    return {
      primary = TonalPalette.new(hue, seedChroma),
      secondary = TonalPalette.new(hue, seedChroma * 0.5),
      tertiary = TonalPalette.new(tertiaryHue, seedChroma * 0.75),
      neutral = TonalPalette.new(hue, seedChroma * 0.2),
      neutralvariant = TonalPalette.new(hue, seedChroma * 0.34),
      error = TonalPalette.new(getCmfErrorHue(hue, tertiaryHue), errChroma),
    }
  end

  local expressive2025 = specVersion == "2025"

  if scheme == "vibrant" then
    return {
      primary = TonalPalette.new(hue, 200.0),
      secondary = TonalPalette.new(getRotatedHue(hue, VIBRANT_SECONDARY_ROTATIONS), expressive2025 and 32.0 or 24.0),
      tertiary = TonalPalette.new(getRotatedHue(hue, VIBRANT_TERTIARY_ROTATIONS), expressive2025 and 40.0 or 32.0),
      neutral = TonalPalette.new(hue, expressive2025 and 12.0 or 8.0),
      neutralvariant = TonalPalette.new(hue, expressive2025 and 16.0 or 12.0),
      error = errPal,
    }
  elseif scheme == "neutral" or scheme == "static" then
    local baseNeutralChroma = getAdjustedChroma(hue, NEUTRAL_PRIMARY_CHROMA)
    return {
      primary = TonalPalette.new(hue, expressive2025 and (baseNeutralChroma + 4.0) or baseNeutralChroma),
      secondary = TonalPalette.new(hue, expressive2025 and 10.0 or 8.0),
      tertiary = TonalPalette.new(hue, expressive2025 and 20.0 or 16.0),
      neutral = TonalPalette.new(hue, expressive2025 and 4.0 or 2.0),
      neutralvariant = TonalPalette.new(hue, expressive2025 and 4.0 or 2.0),
      error = errPal,
    }
  elseif scheme == "expressive" then
    return {
      primary = TonalPalette.new(M.sanitizeDegrees(hue - 90.0), expressive2025 and 48.0 or 40.0),
      secondary = TonalPalette.new(getRotatedHue(hue, EXPRESSIVE_SECONDARY_ROTATIONS), expressive2025 and 32.0 or 24.0),
      tertiary = TonalPalette.new(getRotatedHue(hue, EXPRESSIVE_TERTIARY_ROTATIONS), expressive2025 and 40.0 or 32.0),
      neutral = TonalPalette.new(hue, expressive2025 and 12.0 or 8.0),
      neutralvariant = TonalPalette.new(hue, expressive2025 and 16.0 or 12.0),
      error = errPal,
    }
  end

  -- Default: tonal_spot
  return {
    primary = TonalPalette.new(hue, expressive2025 and 48.0 or 40.0),
    secondary = TonalPalette.new(hue, expressive2025 and 20.0 or 16.0),
    tertiary = TonalPalette.new(M.sanitizeDegrees(hue + 60.0), expressive2025 and 30.0 or 24.0),
    neutral = TonalPalette.new(hue, expressive2025 and 8.0 or 6.0),
    neutralvariant = TonalPalette.new(hue, expressive2025 and 12.0 or 8.0),
    error = errPal,
  }
end

local HARMONIZED_SECTORS = {
  { maxAngle = 49, red = "#f95c45", green = "#5ba22f", yellow = "#ef9800", blue = "#3f5aa9" },
  { maxAngle = 159, red = "#ea7135", green = "#4fa834", yellow = "#fbbc04", blue = "#00829d" },
  { maxAngle = 219, red = "#ea6235", green = "#34a866", yellow = "#fbc104", blue = "#00829d" },
  { maxAngle = 360, red = "#ea3553", green = "#34a87a", yellow = "#fba904", blue = "#3f5aa9" },
}

function M.generateHarmonizedPalettes(seedHex, harmonizeStatus)
  local effectiveSeed = M.normalizeSeedColor(seedHex)
  local hsvDeg = round(M.rgbToHsvHue(M.hexToRgb(effectiveSeed)))
  local sector = HARMONIZED_SECTORS[3]
  if harmonizeStatus ~= false then
    sector = HARMONIZED_SECTORS[4]
    for _, s in ipairs(HARMONIZED_SECTORS) do
      if hsvDeg <= s.maxAngle then
        sector = s
        break
      end
    end
  end

  local function makeFromHex(hx)
    local hct = M.rgbToHct(M.hexToRgb(hx))
    return TonalPalette.new(hct.hue, hct.chroma)
  end

  return {
    red = makeFromHex(sector.red),
    green = makeFromHex(sector.green),
    yellow = makeFromHex(sector.yellow),
    blue = makeFromHex(sector.blue),
  }
end

function M.generateSparklePalettes(seedHex)
  local effectiveSeed = M.normalizeSeedColor(seedHex)
  local hct = M.rgbToHct(M.hexToRgb(effectiveSeed))
  if hct.hue > 49.0 and hct.hue < 121.0 then
    return {
      analog = TonalPalette.new(283.0, 60.0),
      muted = TonalPalette.new(273.0, 35.0),
      complement = TonalPalette.new(170.0, 30.0),
    }
  end
  return {
    analog = TonalPalette.new(303.0, 60.0),
    muted = TonalPalette.new(293.0, 35.0),
    complement = TonalPalette.new(138.0, 30.0),
  }
end

return M
