--!nonstrict
-- Pure Luau ChromeOS GM3 (Jelly) palette & token compiler and live Noctalia applier.
-- Compiles Noctalia Palette Format 2 (ChromeOS.json) with WCAG AA terminal colors
-- and chromeos-tokens.json directly inside the plugin with zero external dependencies.

local Hct = require("./hct.luau")

local M = {}

local BLACK = { 0, 0, 0 }

local function clampAlpha(value)
  local n = tonumber(value) or 0
  if n < 0 then
    return 0
  elseif n > 1 then
    return 1
  end
  return n
end

local function resolveActiveMode(mode)
  if mode == "light" then
    return "light"
  end
  return "dark"
end

local function resolveEffectiveBlur(cfg)
  local mat = type(cfg.material) == "table" and cfg.material or {}
  local enabled = mat.blurEnabled ~= false
  local opacity = tonumber(mat.surfaceOpacity) or 0.90
  local sigma = tonumber(mat.blurSigma) or 30
  return enabled and opacity < 1.0 and sigma > 0
end

local function resolveNoctaliaCornerRadiusScale(radiusScale)
  local raw = 2.0 * (tonumber(radiusScale) or 1.0)
  local rounded = math.floor(raw * 100 + 0.5) / 100
  return math.max(0.0, math.min(2.0, rounded))
end

local function formatTomlFloat(value)
  local rounded = math.floor(value * 100 + 0.5) / 100
  if math.floor(rounded) == rounded then
    return string.format("%.1f", rounded)
  end
  return tostring(rounded)
end

local function clonePlain(t)
  if type(t) ~= "table" then
    return t
  end
  local copy = {}
  for k, v in pairs(t) do
    copy[k] = clonePlain(v)
  end
  return copy
end

function M.compile(config, seedOverride)
  local colorCfg = type(config.color) == "table" and config.color or {}
  local matCfg = type(config.material) == "table" and config.material or {}
  local hbCfg = type(matCfg.highlightBorder) == "table" and matCfg.highlightBorder or {}

  local inputSeed = (type(seedOverride) == "string" and seedOverride ~= "")
    and seedOverride
    or (colorCfg.seedColor or "#669df6")
  local effectiveSeed = Hct.normalizeSeedColor(inputSeed)
  local scheme = colorCfg.scheme or "tonal_spot"
  local specVersion = colorCfg.specVersion or "2021"
  local harmonizeStatus = colorCfg.harmonizeStatus ~= false

  local core = Hct.generateCorePalettes(effectiveSeed, scheme, specVersion)
  local harm = Hct.generateHarmonizedPalettes(effectiveSeed, harmonizeStatus)
  local sparkle = Hct.generateSparklePalettes(effectiveSeed)

  local p = core.primary
  local s = core.secondary
  local t = core.tertiary
  local n = core.neutral
  local nv = core.neutralvariant
  local g = harm.green
  local y = harm.yellow
  local r = harm.red
  local b = harm.blue

  local effectiveBlur = resolveEffectiveBlur(config)
  local surfaceOpacity = effectiveBlur and (tonumber(matCfg.surfaceOpacity) or 0.90) or 1.0
  local toastOpacity = effectiveBlur and (tonumber(matCfg.toastOpacity) or 0.80) or 1.0
  local hbEnabled = hbCfg.enabled ~= false
  local hbScale = hbEnabled and (tonumber(hbCfg.innerOpacityScale) or 1.0) or 0
  local is2025 = specVersion == "2025"
  local is2026 = specVersion == "2026"

  local function buildMode(mode)
    local isLight = mode == "light"

    local surfBase
    if is2026 then
      surfBase = isLight and n:toneRgb(98) or n:toneRgb(4)
    elseif is2025 then
      surfBase = isLight and n:toneRgb(96) or n:toneRgb(6)
    else
      surfBase = isLight and n:toneRgb(99) or n:toneRgb(10)
    end
    local tintSrc = isLight and p:toneRgb(40) or p:toneRgb(80)
    local surface1
    local surface2
    local surface3
    local surface4
    local surface5
    if is2026 then
      surface1 = Hct.alphaBlend(nv:toneRgb(isLight and 96 or 6), 0.36, n:toneRgb(isLight and 96 or 6))
      surface2 = Hct.alphaBlend(nv:toneRgb(isLight and 94 or 9), 0.57, n:toneRgb(isLight and 94 or 9))
      surface3 = Hct.alphaBlend(nv:toneRgb(isLight and 92 or 12), 0.71, n:toneRgb(isLight and 92 or 12))
      surface4 = nv:toneRgb(isLight and 90 or 15)
      surface5 = nv:toneRgb(isLight and 87 or 18)
    else
      surface1 = Hct.alphaBlend(tintSrc, is2025 and (isLight and 0.09 or 0.07) or 0.05, surfBase)
      surface2 = Hct.alphaBlend(tintSrc, is2025 and (isLight and 0.14 or 0.11) or 0.08, surfBase)
      surface3 = Hct.alphaBlend(tintSrc, is2025 and (isLight and 0.20 or 0.16) or 0.11, surfBase)
      surface4 = Hct.alphaBlend(tintSrc, is2025 and (isLight and 0.23 or 0.19) or 0.12, surfBase)
      surface5 = Hct.alphaBlend(tintSrc, is2025 and (isLight and 0.26 or 0.22) or 0.14, surfBase)
    end

    local primaryContainer
    if is2026 then
      primaryContainer = isLight and p:toneRgb(82) or p:toneRgb(35)
    elseif is2025 then
      primaryContainer = isLight and p:toneRgb(80) or p:toneRgb(30)
    else
      primaryContainer = isLight and p:toneRgb(90) or Hct.alphaBlend(p:toneRgb(30), 0.08, s:toneRgb(30))
    end

    local baseElevated = isLight
      and nv:toneRgb(100)
      or Hct.alphaBlend(p:toneRgb(80), 0.11, Hct.alphaBlend(n:toneRgb(80), 0.02, n:toneRgb(10)))

    local header = isLight and s:toneRgb(90) or s:toneRgb(12)
    local headerUnfocused = isLight
      and Hct.alphaBlend(s:toneRgb(90), 0.28, nv:toneRgb(90))
      or Hct.alphaBlend(s:toneRgb(12), 0.6, n:toneRgb(25))

    local onSurface
    if is2026 then
      onSurface = isLight and nv:toneRgb(12) or nv:toneRgb(95)
    else
      onSurface = isLight and n:toneRgb(10) or n:toneRgb(90)
    end
    local onSurfaceVariant = isLight and nv:toneRgb(30) or nv:toneRgb(80)
    local shadowBase = isLight and n:toneRgb(30) or n:toneRgb(0)

    local successContainer = isLight and g:toneRgb(95) or Hct.alphaBlend(g:toneRgb(95), 0.2, BLACK)
    local warningContainer = isLight and y:toneRgb(90) or Hct.alphaBlend(y:toneRgb(90), 0.2, BLACK)
    local errorContainer = isLight and r:toneRgb(90) or Hct.alphaBlend(r:toneRgb(80), 0.2, BLACK)
    local progressContainer = isLight and b:toneRgb(90) or Hct.alphaBlend(b:toneRgb(80), 0.2, BLACK)

    local sysHighlightAlpha = clampAlpha((isLight and 0.16 or 0.06) * hbScale)
    local sysBorderAlpha = hbEnabled and 0.08 or 0
    local sysBorder1Alpha = hbEnabled and (isLight and 0.06 or 0.08) or 0

    local systemOnBaseRgb
    if is2026 then
      systemOnBaseRgb = isLight and nv:toneRgb(94) or nv:toneRgb(20)
    elseif is2025 then
      systemOnBaseRgb = isLight and nv:toneRgb(92) or nv:toneRgb(24)
    else
      systemOnBaseRgb = isLight and nv:toneRgb(99) or nv:toneRgb(40)
    end
    local systemOnBaseAlpha = effectiveBlur
      and (isLight
        and (is2026 and 0.7 or (is2025 and 0.65 or 0.6))
        or (is2026 and 0.65 or (is2025 and 0.6 or 0.5)))
      or 1.0
    local systemOnBaseOpaqueHex = Hct.rgbToHex(
      is2026
        and (isLight and nv:toneRgb(90) or nv:toneRgb(18))
        or (is2025
          and (isLight and nv:toneRgb(88) or nv:toneRgb(22))
          or (isLight and nv:toneRgb(95) or nv:toneRgb(30)))
    )
    local surface3Hex = Hct.rgbToHex(surface3)

    local sysColors = {
      primary = Hct.rgbToHex(isLight and p:toneRgb(40) or p:toneRgb(80)),
      onPrimary = Hct.rgbToHex(isLight and p:toneRgb(100) or p:toneRgb(is2026 and 15 or 20)),
      primaryContainer = Hct.rgbToHex(primaryContainer),
      onPrimaryContainer = Hct.rgbToHex(isLight and p:toneRgb(10) or p:toneRgb(is2026 and 95 or 90)),
      systemPrimaryContainer = Hct.rgbToHex(p:toneRgb(is2026 and (isLight and 72 or 82) or ((is2025 and isLight) and 70 or 80))),
      systemOnPrimaryContainer = Hct.rgbToHex(p:toneRgb(10)),
      secondary = Hct.rgbToHex(isLight and s:toneRgb(40) or s:toneRgb(80)),
      onSecondary = Hct.rgbToHex(isLight and s:toneRgb(100) or s:toneRgb(20)),
      secondaryContainer = Hct.rgbToHex(isLight and s:toneRgb(90) or s:toneRgb(30)),
      onSecondaryContainer = Hct.rgbToHex(isLight and s:toneRgb(10) or s:toneRgb(90)),
      tertiary = Hct.rgbToHex(isLight and t:toneRgb(40) or t:toneRgb(80)),
      onTertiary = Hct.rgbToHex(isLight and t:toneRgb(100) or t:toneRgb(20)),
      tertiaryContainer = Hct.rgbToHex(isLight and t:toneRgb(90) or t:toneRgb(30)),
      onTertiaryContainer = Hct.rgbToHex(isLight and t:toneRgb(10) or t:toneRgb(90)),

      surface = Hct.rgbToHex(surfBase),
      surface1 = Hct.rgbToHex(surface1),
      surface2 = Hct.rgbToHex(surface2),
      surface3 = surface3Hex,
      surface4 = Hct.rgbToHex(surface4),
      surface5 = Hct.rgbToHex(surface5),

      systemBase = Hct.rgbToHex(isLight and nv:toneRgb(90) or nv:toneRgb(0)),
      systemBaseElevated = effectiveBlur and Hct.rgbToHexAlpha(surface3, surfaceOpacity) or surface3Hex,
      systemBaseElevatedOpaque = surface3Hex,
      toastShield80 = effectiveBlur and Hct.rgbToHexAlpha(surface3, toastOpacity) or surface3Hex,
      systemOnBase = effectiveBlur and Hct.rgbToHexAlpha(systemOnBaseRgb, systemOnBaseAlpha) or systemOnBaseOpaqueHex,
      systemOnBaseOpaque = systemOnBaseOpaqueHex,
      systemOnBase1 = Hct.rgbToHexAlpha(isLight and n:toneRgb(10) or n:toneRgb(99), isLight and 0.06 or 0.1),

      appBase = Hct.rgbToHex(is2026 and (isLight and n:toneRgb(98) or n:toneRgb(4)) or (isLight and n:toneRgb(99) or n:toneRgb(8))),
      appBaseShaded = Hct.rgbToHex(isLight and nv:toneRgb(95) or nv:toneRgb(0)),
      baseElevated = Hct.rgbToHex(baseElevated),
      header = Hct.rgbToHex(header),
      headerUnfocused = Hct.rgbToHex(headerUnfocused),

      onSurface = Hct.rgbToHex(onSurface),
      onSurfaceVariant = Hct.rgbToHex(onSurfaceVariant),
      outline = Hct.rgbToHex(isLight and nv:toneRgb(50) or nv:toneRgb(60)),
      separator = Hct.rgbToHexAlpha(isLight and n:toneRgb(10) or n:toneRgb(90), 0.14),
      disabled = Hct.rgbToHexAlpha(onSurface, 0.38),
      disabledOpaque = Hct.rgbToHex(isLight and nv:toneRgb(80) or nv:toneRgb(30)),
      disabledContainer = Hct.rgbToHexAlpha(onSurface, 0.12),
      scrim = Hct.rgbToHexAlpha(isLight and nv:toneRgb(60) or nv:toneRgb(0), 0.6),
      scrim2 = Hct.rgbToHexAlpha(isLight and s:toneRgb(90) or s:toneRgb(30), isLight and 0.6 or 0.48),

      systemHighlight = Hct.rgbToHexAlpha(n:toneRgb(100), sysHighlightAlpha),
      systemBorder = Hct.rgbToHexAlpha(n:toneRgb(0), sysBorderAlpha),
      systemBorder1 = Hct.rgbToHexAlpha(n:toneRgb(0), sysBorder1Alpha),
      shadow = Hct.rgbToHex(shadowBase),
      shadowKey = Hct.rgbToHexAlpha(shadowBase, 0.2),
      shadowAmbient = Hct.rgbToHexAlpha(shadowBase, 0.1),

      hoverOnProminent = Hct.rgbToHexAlpha(isLight and n:toneRgb(99) or n:toneRgb(10), isLight and 0.1 or 0.06),
      hoverOnSubtle = Hct.rgbToHexAlpha(isLight and n:toneRgb(10) or n:toneRgb(99), isLight and 0.06 or 0.1),
      ripplePrimary = Hct.rgbToHexAlpha(isLight and p:toneRgb(70) or p:toneRgb(60), 0.32),
      rippleNeutralOnProminent = Hct.rgbToHexAlpha(isLight and n:toneRgb(99) or n:toneRgb(10), isLight and 0.16 or 0.08),
      rippleNeutralOnSubtle = Hct.rgbToHexAlpha(isLight and n:toneRgb(10) or n:toneRgb(90), isLight and 0.12 or 0.16),
      focusRing = Hct.rgbToHex(isLight and p:toneRgb(40) or p:toneRgb(80)),
      focusRingOnPrimaryContainer = Hct.rgbToHex(p:toneRgb(40)),
      highlightShape = Hct.rgbToHexAlpha(p:toneRgb(70), 0.3),
      highlightText = Hct.rgbToHexAlpha(p:toneRgb(70), 0.6),

      success = Hct.rgbToHex(isLight and g:toneRgb(50) or g:toneRgb(80)),
      successContainer = Hct.rgbToHex(successContainer),
      onSuccessContainer = Hct.rgbToHex(isLight and g:toneRgb(30) or g:toneRgb(90)),
      warning = Hct.rgbToHex(isLight and y:toneRgb(50) or y:toneRgb(80)),
      warningContainer = Hct.rgbToHex(warningContainer),
      onWarningContainer = Hct.rgbToHex(isLight and y:toneRgb(30) or y:toneRgb(80)),
      systemWarningContainer = Hct.rgbToHex(y:toneRgb(80)),
      systemOnWarningContainer = Hct.rgbToHex(y:toneRgb(10)),
      error = Hct.rgbToHex(isLight and r:toneRgb(50) or r:toneRgb(80)),
      errorContainer = Hct.rgbToHex(errorContainer),
      onErrorContainer = Hct.rgbToHex(isLight and r:toneRgb(30) or r:toneRgb(80)),
      systemErrorContainer = Hct.rgbToHex(r:toneRgb(80)),
      systemOnErrorContainer = Hct.rgbToHex(r:toneRgb(10)),
      progress = Hct.rgbToHex(isLight and b:toneRgb(50) or b:toneRgb(80)),
      progressContainer = Hct.rgbToHex(progressContainer),
      onProgressContainer = Hct.rgbToHex(isLight and b:toneRgb(30) or b:toneRgb(80)),
      privacyIndicator = isLight and "#146c2e" or "#37be5f",

      sparkleAnalog = Hct.rgbToHex(isLight and sparkle.analog:toneRgb(40) or sparkle.analog:toneRgb(80)),
      sparkleMuted = Hct.rgbToHex(isLight and sparkle.muted:toneRgb(40) or sparkle.muted:toneRgb(80)),
      sparkleComplement = Hct.rgbToHex(isLight and sparkle.complement:toneRgb(40) or sparkle.complement:toneRgb(80)),
    }

    local terminal
    if isLight then
      terminal = {
        background = sysColors.appBase,
        foreground = sysColors.onSurface,
        cursor = sysColors.primary,
        cursor_text = sysColors.appBase,
        selection_bg = sysColors.primaryContainer,
        selection_fg = sysColors.onPrimaryContainer,
        normal = {
          black = n:toneHex(15),
          red = r:toneHex(40),
          green = g:toneHex(40),
          yellow = y:toneHex(40),
          blue = b:toneHex(40),
          magenta = sparkle.analog:toneHex(40),
          cyan = t:toneHex(40),
          white = n:toneHex(35),
        },
        bright = {
          black = n:toneHex(40),
          red = r:toneHex(30),
          green = g:toneHex(30),
          yellow = y:toneHex(30),
          blue = b:toneHex(30),
          magenta = sparkle.analog:toneHex(30),
          cyan = t:toneHex(30),
          white = n:toneHex(20),
        },
      }
    else
      terminal = {
        background = sysColors.appBase,
        foreground = sysColors.onSurface,
        cursor = sysColors.primary,
        cursor_text = sysColors.appBase,
        selection_bg = sysColors.primaryContainer,
        selection_fg = sysColors.onPrimaryContainer,
        normal = {
          black = n:toneHex(55),
          red = r:toneHex(80),
          green = g:toneHex(80),
          yellow = y:toneHex(80),
          blue = b:toneHex(80),
          magenta = sparkle.analog:toneHex(80),
          cyan = t:toneHex(80),
          white = nv:toneHex(80),
        },
        bright = {
          black = nv:toneHex(70),
          red = r:toneHex(90),
          green = g:toneHex(90),
          yellow = y:toneHex(90),
          blue = b:toneHex(90),
          magenta = sparkle.analog:toneHex(90),
          cyan = t:toneHex(90),
          white = n:toneHex(99),
        },
      }
    end

    local paletteMode = {
      primary = sysColors.primary,
      on_primary = sysColors.onPrimary,
      secondary = sysColors.secondary,
      on_secondary = sysColors.onSecondary,
      tertiary = sysColors.tertiary,
      on_tertiary = sysColors.onTertiary,
      error = sysColors.error,
      on_error = isLight and "#ffffff" or sysColors.systemOnErrorContainer,
      surface = sysColors.surface,
      on_surface = sysColors.onSurface,
      surface_container = sysColors.surface3,
      on_surface_variant = sysColors.onSurfaceVariant,
      outline_variant = isLight and nv:toneHex(80) or nv:toneHex(30),
      hover = isLight and sysColors.systemBase or n:toneHex(25),
      on_hover = sysColors.onSurface,
      terminal = terminal,
    }

    return {
      sys = sysColors,
      paletteMode = paletteMode,
    }
  end

  local dark = buildMode("dark")
  local light = buildMode("light")
  local activeMode = resolveActiveMode(colorCfg.mode)

  local palette = {
    version = 2,
    base = "ChromeOS",
    dark = dark.paletteMode,
    light = light.paletteMode,
  }

  local tokens = {
    schemaVersion = 1,
    preset = config.preset or "custom",
    seed = {
      input = inputSeed,
      effective = effectiveSeed,
      source = colorCfg.source or "static",
      scheme = scheme,
      specVersion = specVersion,
    },
    chromeos = {
      dark = { sys = dark.sys },
      light = { sys = light.sys },
    },
    noctaliaPaletteV2 = palette,
  }

  local resolvedTheme = clonePlain(config)
  resolvedTheme.resolvedTokens = {
    activeMode = activeMode,
    colors = activeMode == "light" and light.sys or dark.sys,
  }

  return {
    palette = palette,
    tokens = tokens,
    resolvedTheme = resolvedTheme,
  }
end

local function runQueue(commands, index, onDone)
  if index > #commands then
    if onDone then
      onDone(true, "")
    end
    return
  end
  local started = noctalia.runAsync(commands[index], function()
    runQueue(commands, index + 1, onDone)
  end)
  if started == false then
    if onDone then
      onDone(false, "Failed to run " .. table.concat(commands[index], " "))
    end
  end
end

local FAVORITE_THEME_KEYS = {
  palette_source = true,
  wallpaper_scheme = true,
  builtin_palette = true,
  community_palette = true,
  custom_palette = true,
  theme_mode = true,
}

local function trimStr(s)
  if type(s) ~= "string" then
    return ""
  end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function parseTomlPathValue(line)
  local val = line:match('^%s*path%s*=%s*"([^"]+)"')
  if val ~= nil then
    return val
  end
  return line:match("^%s*path%s*=%s*'([^']+)'")
end

-- Mirrors Noctalia's "Use global theme" action for the currently active wallpaper:
-- keeps the [[wallpaper.favorite]] bookmark (`path = ...`) intact while stripping
-- pinned per-favorite theme overrides that otherwise block `color-scheme-set` / `theme-mode-set`.
local function clearActiveWallpaperFavoriteTheme(stateDir)
  if type(stateDir) ~= "string" or stateDir == "" then
    return false
  end
  local settingsPath = stateDir .. "/settings.toml"
  local raw = noctalia.readFile(settingsPath)
  if type(raw) ~= "string" or raw == "" then
    return false
  end

  local lines = {}
  for line in (raw .. "\n"):gmatch("([^\n]*)\n") do
    table.insert(lines, line)
  end
  if #lines > 0 and lines[#lines] == "" and raw:sub(-1) == "\n" then
    table.remove(lines)
  end

  local activePaths = {}
  local section = ""
  for _, line in ipairs(lines) do
    local t = trimStr(line)
    if t:sub(1, 1) == "[" then
      section = t
    elseif section == "[wallpaper.default]"
      or section == "[wallpaper.last]"
      or section:match("^%[wallpaper%.monitors?%..+%]$") ~= nil
    then
      local p = parseTomlPathValue(line)
      if p ~= nil and p ~= "" then
        activePaths[p] = true
      end
    end
  end

  if next(activePaths) == nil then
    return false
  end

  -- Split file into top-level preamble + TOML section blocks
  local blocks = {}
  local current = { header = "", lines = {} }
  for _, line in ipairs(lines) do
    local t = trimStr(line)
    if t:sub(1, 1) == "[" then
      table.insert(blocks, current)
      current = { header = t, lines = { line } }
    else
      table.insert(current.lines, line)
    end
  end
  table.insert(blocks, current)

  local changed = false
  local outLines = {}
  for _, blk in ipairs(blocks) do
    local stripTheme = false
    if blk.header == "[[wallpaper.favorite]]" then
      for _, line in ipairs(blk.lines) do
        local p = parseTomlPathValue(line)
        if p ~= nil and activePaths[p] then
          stripTheme = true
          break
        end
      end
    end

    if stripTheme then
      for _, line in ipairs(blk.lines) do
        local key = line:match("^%s*([%w_]+)%s*=")
        if key ~= nil and FAVORITE_THEME_KEYS[key] then
          changed = true
        else
          table.insert(outLines, line)
        end
      end
    else
      for _, line in ipairs(blk.lines) do
        table.insert(outLines, line)
      end
    end
  end

  if not changed then
    return false
  end

  local ok = noctalia.writeFile(settingsPath, table.concat(outLines, "\n") .. "\n")
  return ok == true
end

local function resolveStateDir(explicitStateDir)
  if type(explicitStateDir) == "string" and explicitStateDir ~= "" then
    return explicitStateDir
  end
  if noctalia.getenv ~= nil and noctalia.expandPath ~= nil then
    local noc = noctalia.getenv("NOCTALIA_STATE_HOME")
    if noc ~= nil and noc ~= "" then
      return noctalia.expandPath(noc) .. "/noctalia"
    end
    local xdg = noctalia.getenv("XDG_STATE_HOME")
    if xdg ~= nil and xdg ~= "" then
      return noctalia.expandPath(xdg) .. "/noctalia"
    end
    return noctalia.expandPath("~/.local/state/noctalia")
  end
  return nil
end

local function extractWallpaperSeed(onResult)
  local started = noctalia.runAsync({ "noctalia", "msg", "wallpaper-get" }, function(res)
    if type(res) ~= "table" or res.exitCode ~= 0 then
      onResult(nil)
      return
    end
    local wpPath = trimStr((res.stdout or ""):match("^([^\r\n]+)") or "")
    if wpPath == "" then
      onResult(nil)
      return
    end
    local started2 = noctalia.runAsync({
      "noctalia", "theme", wpPath, "--scheme", "m3-tonal-spot", "--dark",
    }, function(res2)
      if type(res2) ~= "table" or res2.exitCode ~= 0 then
        onResult(nil)
        return
      end
      local parsed = noctalia.json.decode(res2.stdout or "")
      if type(parsed) == "table" and type(parsed.source_color) == "string" then
        local hex = trimStr(parsed.source_color)
        if hex:match("^#%x%x%x%x%x%x$") then
          onResult(hex)
          return
        end
      end
      onResult(nil)
    end)
    if started2 == false then
      onResult(nil)
    end
  end)
  if started == false then
    onResult(nil)
  end
end

-- Writes ChromeOS.json, chromeos-tokens.json, and chromeos-theme.json into
-- Noctalia's config directory, then syncs palette, theme mode, visual settings,
-- and app templates via `noctalia msg` without modifying the user's bar layout.
function M.applyLive(themeCfg, configDir, onDone, stateDir)
  local colorCfg = type(themeCfg.color) == "table" and themeCfg.color or {}
  local specVersion = colorCfg.specVersion or "2021"
  local needsWallpaperSeed = colorCfg.source == "wallpaper"
    and (specVersion == "2025" or specVersion == "2026")

  local function finishApply(extractedWallpaperSeed)
    local compiled = M.compile(themeCfg, extractedWallpaperSeed)
    local usedCompiledWallpaper = needsWallpaperSeed and extractedWallpaperSeed ~= nil
    if needsWallpaperSeed and not usedCompiledWallpaper then
      compiled.tokens.seed.wallpaperNativeFallback = true
    end

    local palettesDir = configDir .. "/palettes"
    if not noctalia.mkdirAll(palettesDir) then
      if onDone then
        onDone(false, "Could not create " .. palettesDir)
      end
      return
    end

    local files = {
      { path = palettesDir .. "/ChromeOS.json", data = compiled.palette },
      { path = configDir .. "/chromeos-tokens.json", data = compiled.tokens },
      { path = configDir .. "/chromeos-theme.json", data = compiled.resolvedTheme },
    }

    for _, item in ipairs(files) do
      local encoded, encErr = noctalia.json.encode(item.data, true)
      if encoded == nil then
        if onDone then
          onDone(false, tostring(encErr or "JSON encode failed"))
        end
        return
      end
      local ok, writeErr = noctalia.writeFile(item.path, encoded .. "\n")
      if not ok then
        if onDone then
          onDone(false, tostring(writeErr or ("Failed to write " .. item.path)))
        end
        return
      end
    end

    local matCfg = type(themeCfg.material) == "table" and themeCfg.material or {}
    local hbCfg = type(matCfg.highlightBorder) == "table" and matCfg.highlightBorder or {}
    local geomCfg = type(themeCfg.geometry) == "table" and themeCfg.geometry or {}

    local activeMode = resolveActiveMode(colorCfg.mode)
    local blurEnabled = resolveEffectiveBlur(themeCfg)
    local cornerScale = resolveNoctaliaCornerRadiusScale(geomCfg.radiusScale)
    local hbEnabled = hbCfg.enabled ~= false
    local panelBorderColor = activeMode == "light" and "#00000014" or "#ffffff14"
    local transparencyMode = blurEnabled and "glass" or "solid"

    local wallpaperSchemeMap = {
      tonal_spot = "m3-tonal-spot",
      vibrant = "vibrant",
      neutral = "m3-monochrome",
      expressive = "m3-rainbow",
      static = "m3-tonal-spot",
    }

    local schemeCmd
    if colorCfg.source == "wallpaper" and not usedCompiledWallpaper then
      local wpScheme = wallpaperSchemeMap[colorCfg.scheme or "tonal_spot"] or "m3-tonal-spot"
      schemeCmd = { "noctalia", "msg", "color-scheme-set", "wallpaper", wpScheme }
    else
      schemeCmd = { "noctalia", "msg", "color-scheme-set", "custom", "ChromeOS" }
    end

    -- Phase 1: persist all settings via `noctalia msg` first.
    local persistCommands = {
      { "noctalia", "msg", "config-set", "theme.shell_mode", '"follow"' },
      { "noctalia", "msg", "config-set", "shell.corner_radius_scale", formatTomlFloat(cornerScale) },
      { "noctalia", "msg", "config-set", "shell.panel.borders", hbEnabled and "true" or "false" },
    }
    if hbEnabled then
      table.insert(persistCommands, {
        "noctalia", "msg", "config-set", "shell.panel.border_color", string.format('"%s"', panelBorderColor),
      })
    end
    table.insert(persistCommands, {
      "noctalia", "msg", "config-set", "shell.panel.border_width", hbEnabled and "1.0" or "0.0",
    })
    table.insert(persistCommands, {
      "noctalia", "msg", "config-set", "shell.panel.transparency_mode", string.format('"%s"', transparencyMode),
    })
    table.insert(persistCommands, schemeCmd)
    table.insert(persistCommands, { "noctalia", "msg", "theme-mode-set", colorCfg.mode or "dark" })

    -- Phase 2 (after Noctalia finishes writing settings.toml): strip any pinned
    -- per-wallpaper favorite theme override so it can't shadow [theme], then reload
    -- Noctalia + regenerate templates + refresh plugin panels.
    local resolvedStateDir = resolveStateDir(stateDir)
    local reloadCommands = {
      { "noctalia", "msg", "config-reload" },
      { "noctalia", "msg", "templates-apply" },
      { "noctalia", "msg", "plugin", "bergabruh/chromeos-shell:shelf-status", "all", "refresh" },
      { "noctalia", "msg", "plugin", "bergabruh/chromeos-shell:quick-settings", "all", "refresh" },
      { "noctalia", "msg", "plugin", "bergabruh/chromeos-shell:notifications", "all", "refresh" },
    }

    runQueue(persistCommands, 1, function(ok, err)
      if not ok then
        if onDone then
          onDone(false, err)
        end
        return
      end
      clearActiveWallpaperFavoriteTheme(resolvedStateDir)
      runQueue(reloadCommands, 1, onDone)
    end)
  end

  if needsWallpaperSeed then
    extractWallpaperSeed(function(extractedSeed)
      local ok, err = pcall(finishApply, extractedSeed)
      if not ok and onDone then
        onDone(false, tostring(err))
      end
    end)
  else
    finishApply(nil)
  end
end

return M
