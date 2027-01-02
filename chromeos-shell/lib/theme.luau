--!nonstrict
-- ChromeOS GM3 (Jelly) theme token loader, HighlightBorder builder,
-- and chromeos-theme.json schema helper for Noctalia v5.6.0.

local M = {}

-- Exact verified #669df6 (kTonalSpot) defaults from docs/design/chromeos-tokens-spec.md
M.DEFAULTS = {
  dark = {
    primary = "#aac7ff",
    onPrimary = "#002f64",
    primaryContainer = "#3c475c",
    onPrimaryContainer = "#d6e3ff",
    systemPrimaryContainer = "#aac7ff",
    systemOnPrimaryContainer = "#001b3e",
    secondary = "#bec6dc",
    onSecondary = "#283141",
    secondaryContainer = "#3e4759",
    onSecondaryContainer = "#dae2f9",
    tertiary = "#dcbce0",
    onTertiary = "#3f2844",
    surface = "#191c20",
    surface3 = "#292f39",
    systemBase = "#000000",
    systemBaseElevated = "#292f39e6",
    systemBaseElevatedOpaque = "#292f39",
    toastShield80 = "#292f39cc",
    systemOnBase = "#5b5e6680",
    systemOnBaseOpaque = "#44474e",
    systemOnBase1 = "#fdfbff1a",
    onSurface = "#e2e2e9",
    onSurfaceVariant = "#c4c6d0",
    outline = "#8e9099",
    separator = "#e2e2e924",
    disabled = "#e2e2e961",
    disabledOpaque = "#44474e",
    disabledContainer = "#e2e2e91f",
    systemHighlight = "#ffffff0f",
    systemBorder = "#00000014",
    focusRing = "#aac7ff",
    success = "#6ddc94",
    successContainer = "#27332a",
    onSuccessContainer = "#89f9af",
    warning = "#f7be00",
    systemWarningContainer = "#f7be00",
    systemOnWarningContainer = "#251a00",
    error = "#ffb59e",
    systemErrorContainer = "#ffb59e",
    systemOnErrorContainer = "#3a0b00",
    progress = "#75d3f0",
    privacyIndicator = "#37be5f",
  },
  light = {
    primary = "#3b5e98",
    onPrimary = "#ffffff",
    primaryContainer = "#d6e3ff",
    onPrimaryContainer = "#001b3e",
    systemPrimaryContainer = "#aac7ff",
    systemOnPrimaryContainer = "#001b3e",
    secondary = "#565f71",
    onSecondary = "#ffffff",
    secondaryContainer = "#dae2f9",
    onSecondaryContainer = "#131c2b",
    tertiary = "#705575",
    onTertiary = "#ffffff",
    surface = "#fdfbff",
    surface3 = "#e8eaf4",
    systemBase = "#e0e2ec",
    systemBaseElevated = "#e8eaf4e6",
    systemBaseElevatedOpaque = "#e8eaf4",
    toastShield80 = "#e8eaf4cc",
    systemOnBase = "#fdfbff99",
    systemOnBaseOpaque = "#eff0fa",
    systemOnBase1 = "#191c200f",
    onSurface = "#191c20",
    onSurfaceVariant = "#44474e",
    outline = "#74777f",
    separator = "#191c2024",
    disabled = "#191c2061",
    disabledOpaque = "#c4c6d0",
    disabledContainer = "#191c201f",
    systemHighlight = "#ffffff29",
    systemBorder = "#00000014",
    focusRing = "#3b5e98",
    success = "#00894c",
    successContainer = "#c2ffd0",
    onSuccessContainer = "#00522b",
    warning = "#967200",
    systemWarningContainer = "#f7be00",
    systemOnWarningContainer = "#251a00",
    error = "#cd4d22",
    systemErrorContainer = "#ffb59e",
    systemOnErrorContainer = "#3a0b00",
    progress = "#00829d",
    privacyIndicator = "#146c2e",
  },
}

-- Preset definitions aligned with docs/design/chromeos-tokens-spec.md & Stream A presets/
M.PRESETS = {
  { id = "authentic_dark", label = "Authentic Dark", mode = "dark", source = "static", seedColor = "#669df6", scheme = "tonal_spot", blurEnabled = true, surfaceOpacity = 0.90, radiusScale = 1.0, density = "dense" },
  { id = "authentic_light", label = "Authentic Light", mode = "light", source = "static", seedColor = "#669df6", scheme = "tonal_spot", blurEnabled = true, surfaceOpacity = 0.90, radiusScale = 1.0, density = "dense" },
  { id = "vibrant_dark", label = "Vibrant Dark", mode = "dark", source = "static", seedColor = "#669df6", scheme = "vibrant", blurEnabled = true, surfaceOpacity = 0.90, radiusScale = 1.0, density = "dense" },
  { id = "expressive_dark", label = "Expressive Dark", mode = "dark", source = "static", seedColor = "#669df6", scheme = "expressive", blurEnabled = true, surfaceOpacity = 0.90, radiusScale = 1.0, density = "dense" },
  { id = "opaque_performance", label = "Opaque Perf", mode = "dark", source = "static", seedColor = "#669df6", scheme = "neutral", blurEnabled = false, surfaceOpacity = 1.00, radiusScale = 1.0, density = "dense" },
  { id = "compact_dark", label = "Compact Dark", mode = "dark", source = "static", seedColor = "#669df6", scheme = "static", blurEnabled = true, surfaceOpacity = 0.90, radiusScale = 0.85, density = "dense" },
}

M.CHROMEOS_SWATCHES = {
  "#669DF6",
  "#12B5CB",
  "#34A853",
  "#FBBC04",
  "#EE675C",
  "#A142F4",
}

function M.configDirCandidates()
  local list = {}
  local noc = noctalia.getenv("NOCTALIA_CONFIG_HOME")
  if noc ~= nil and noc ~= "" then
    local base = noctalia.expandPath(noc)
    table.insert(list, base .. "/noctalia")
    table.insert(list, base)
  end
  local xdg = noctalia.getenv("XDG_CONFIG_HOME")
  if xdg ~= nil and xdg ~= "" then
    table.insert(list, noctalia.expandPath(xdg) .. "/noctalia")
  end
  table.insert(list, noctalia.expandPath("~/.config/noctalia"))
  return list
end

function M.configDir()
  return M.configDirCandidates()[1]
end

function M.stateDir()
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

function M.defaultThemeConfig()
  return {
    schemaVersion = 1,
    preset = "authentic_dark",
    color = {
      mode = "dark",
      source = "static",
      seedColor = "#669df6",
      scheme = "tonal_spot",
      specVersion = "2021",
      harmonizeStatus = true,
    },
    material = {
      blurEnabled = true,
      blurSigma = 30,
      blurQuality = 0.33,
      surfaceOpacity = 0.90,
      toastOpacity = 0.80,
      highlightBorder = {
        enabled = true,
        innerOpacityScale = 1.0,
      },
      bubbleShadow = "none",
    },
    geometry = {
      radiusScale = 1.0,
      bubbleRadius = 24,
      launcherRadius = 16,
      cardRadius = 16,
      stackedInnerRadius = 4,
      windowCornerRadius = 12,
      workAreaPadding = 8,
    },
    shelf = {
      position = "bottom",
      density = "dense",
      style = "docked",
      opaqueOnMaximized = true,
      showDatePill = true,
      autoHide = false,
    },
    quickSettings = {
      width = 400,
      detailedViewHeight = 464,
      showMediaPlayer = true,
      showBatteryPill = true,
    },
    typography = {
      displayFamily = "Google Sans",
      uiFamily = "Google Sans Text",
      fallbackStack = { "Product Sans", "Roboto", "Inter", "Noto Sans", "sans-serif" },
      scale = 1.0,
    },
    motion = {
      enabled = true,
      durationScale = 1.0,
    },
  }
end

local function deepMerge(base, overlay)
  if type(base) ~= "table" or type(overlay) ~= "table" then
    return overlay ~= nil and overlay or base
  end
  local out = {}
  for k, v in pairs(base) do
    out[k] = v
  end
  for k, v in pairs(overlay) do
    if type(v) == "table" and type(out[k]) == "table" and #v == 0 then
      out[k] = deepMerge(out[k], v)
    else
      out[k] = v
    end
  end
  return out
end

function M.cloneTable(t)
  if type(t) ~= "table" then
    return t
  end
  local copy = {}
  for k, v in pairs(t) do
    copy[k] = M.cloneTable(v)
  end
  return copy
end

function M.normalizeHex6(hex, fallback)
  if type(hex) ~= "string" then
    return fallback or "#669df6"
  end
  local clean = hex:gsub("^#", "")
  if #clean == 8 then
    clean = clean:sub(1, 6)
  elseif #clean == 3 then
    clean = clean:sub(1, 1):rep(2) .. clean:sub(2, 2):rep(2) .. clean:sub(3, 3):rep(2)
  end
  if #clean == 6 and clean:match("^[0-9a-fA-F]+$") then
    return "#" .. clean:lower()
  end
  return fallback or "#669df6"
end

function M.withAlpha(hex, alpha)
  local base = M.normalizeHex6(hex, "#292f39")
  local clamped = math.max(0, math.min(1, tonumber(alpha) or 1))
  local byte = math.floor(clamped * 255 + 0.5)
  return string.format("%s%02x", base, byte)
end

local function kebabToCamel(key)
  return (key:gsub("%-(%w)", function(c)
    return c:upper()
  end))
end

local function copyTokenMap(dst, src)
  if type(src) ~= "table" then
    return
  end
  for k, v in pairs(src) do
    if type(k) == "string" and type(v) == "string" and v:sub(1, 1) == "#" then
      dst[k] = v
      local camel = kebabToCamel(k)
      dst[camel] = v
    end
  end
end

local _cfgCache = {
  path = nil,
  mtime = -1,
  value = nil,
}

local _tokensCache = {
  tokensPath = nil,
  tokensMtime = -1,
  cfgMtime = -1,
  isDark = nil,
  primaryHex = nil,
  value = nil,
}

local function fileMtime(path)
  if type(path) ~= "string" or path == "" then
    return -1
  end
  local info = noctalia.fileInfo(path)
  if type(info) == "table" and type(info.mtime) == "number" then
    return info.mtime
  end
  return -1
end

function M.invalidateCache()
  _cfgCache.mtime = -1
  _cfgCache.value = nil
  _tokensCache.value = nil
end

function M.loadThemeConfig()
  local candidates = {}
  for _, dir in ipairs(M.configDirCandidates()) do
    table.insert(candidates, dir .. "/chromeos-theme.json")
  end
  local dataDir = noctalia.pluginDataDir()
  if dataDir ~= nil and dataDir ~= "" then
    table.insert(candidates, dataDir .. "/chromeos-theme.json")
  end
  for _, path in ipairs(candidates) do
    local mtime = fileMtime(path)
    if mtime >= 0 then
      if _cfgCache.value ~= nil and _cfgCache.path == path and _cfgCache.mtime == mtime then
        return M.cloneTable(_cfgCache.value), path
      end
      local raw = noctalia.readFile(path)
      if raw ~= nil and raw ~= "" then
        local decoded = noctalia.json.decode(raw)
        if type(decoded) == "table" then
          local defaults = M.defaultThemeConfig()
          local merged = deepMerge(defaults, decoded)
          merged.resolvedTokens = nil
          _cfgCache.path = path
          _cfgCache.mtime = mtime
          _cfgCache.value = merged
          return M.cloneTable(merged), path
        end
      end
    end
  end
  return M.defaultThemeConfig(), nil
end

function M.saveDraftThemeConfig(cfg)
  local dataDir = noctalia.pluginDataDir()
  if dataDir == nil or dataDir == "" then
    return false, "pluginDataDir unavailable"
  end
  local path = dataDir .. "/chromeos-theme.json"
  local clean = M.cloneTable(cfg)
  clean.resolvedTokens = nil
  local encoded, err = noctalia.json.encode(clean, true)
  if encoded == nil then
    return false, tostring(err)
  end
  local ok, werr = noctalia.writeFile(path, encoded .. "\n")
  if not ok then
    return false, tostring(werr)
  end
  M.invalidateCache()
  return true, path
end

local function safeGetColor(role)
  if noctalia.getColor == nil then
    return nil
  end
  local ok, value = pcall(noctalia.getColor, role)
  if ok and type(value) == "string" and value:sub(1, 1) == "#" then
    return value
  end
  return nil
end

-- Resolves active ChromeOS cros.sys.* tokens:
-- 1. Verified #669df6 GM3 defaults for active Dark/Light mode
-- 2. Live Noctalia palette overrides via noctalia.getColor(role)
-- 3. Exact compiled tokens from $NOCTALIA_CONFIG_HOME/noctalia/chromeos-tokens.json (if present)
-- Memoized by (tokensPath mtime, themeCfg mtime, isDark, livePrimary) when themeCfg is nil
-- so slider drags and rapid UI updates avoid synchronous disk reads + JSON decoding.
function M.resolveTokens(themeCfg)
  local cfg = themeCfg or M.loadThemeConfig()
  local colorCfg = type(cfg.color) == "table" and cfg.color or {}
  local isWallpaper = colorCfg.source == "wallpaper"
  local specVersion = colorCfg.specVersion or "2021"
  -- Wallpaper + 2021 delegates palette generation to Noctalia's native wallpaper engine.
  -- Seed Hex and Wallpaper + 2025/2026 compile ChromeOS HCT palettes into chromeos-tokens.json.
  local useNativeWallpaper = isWallpaper and specVersion ~= "2025" and specVersion ~= "2026"
  local isDark = noctalia.isDarkMode()
  local modeKey = isDark and "dark" or "light"
  local livePrimary = safeGetColor("primary")

  local tokensPath = nil
  local tokensMtime = -1
  if not useNativeWallpaper then
    for _, dir in ipairs(M.configDirCandidates()) do
      local candidate = dir .. "/chromeos-tokens.json"
      local mt = fileMtime(candidate)
      if mt >= 0 then
        tokensPath = candidate
        tokensMtime = mt
        break
      end
    end
  end

  if themeCfg == nil
    and _tokensCache.value ~= nil
    and _tokensCache.useNativeWallpaper == useNativeWallpaper
    and _tokensCache.tokensPath == tokensPath
    and _tokensCache.tokensMtime == tokensMtime
    and _tokensCache.cfgMtime == _cfgCache.mtime
    and _tokensCache.isDark == isDark
    and _tokensCache.primaryHex == livePrimary
  then
    return _tokensCache.value
  end

  local base = M.cloneTable(M.DEFAULTS[modeKey])

  -- Pull live Noctalia colors so dynamic palettes immediately reflect even before chromeos-tokens.json exists
  local liveOnPrimary = safeGetColor("on_primary")
  local livePrimaryContainer = safeGetColor("primary_container")
  local liveOnPrimaryContainer = safeGetColor("on_primary_container")
  local liveSurface = safeGetColor("surface")
  local liveSurfaceContainer = safeGetColor("surface_container")
  local liveSurfaceHigh = safeGetColor("surface_container_high")
  local liveOnSurface = safeGetColor("on_surface")
  local liveOnSurfaceVariant = safeGetColor("on_surface_variant")
  local liveOutline = safeGetColor("outline_variant")
  local liveError = safeGetColor("error")
  local liveOnError = safeGetColor("on_error")

  if livePrimary then
    base.primary = livePrimary
    base.focusRing = livePrimary
    if isDark then
      base.systemPrimaryContainer = livePrimary
    end
  end
  if liveOnPrimary then
    base.onPrimary = liveOnPrimary
    if isDark then
      base.systemOnPrimaryContainer = liveOnPrimary
    end
  end
  if livePrimaryContainer then
    base.primaryContainer = livePrimaryContainer
    if not isDark then
      base.systemPrimaryContainer = livePrimaryContainer
    end
  end
  if liveOnPrimaryContainer then
    base.onPrimaryContainer = liveOnPrimaryContainer
    if not isDark then
      base.systemOnPrimaryContainer = liveOnPrimaryContainer
    end
  end
  if liveSurface then
    base.surface = liveSurface
  end
  if liveSurfaceContainer then
    base.surface3 = liveSurfaceContainer
    base.systemBaseElevatedOpaque = liveSurfaceContainer
    base.systemBaseElevated = M.withAlpha(liveSurfaceContainer, 0.90)
    base.toastShield80 = M.withAlpha(liveSurfaceContainer, 0.80)
  end
  if liveSurfaceHigh then
    base.systemOnBaseOpaque = liveSurfaceHigh
    base.systemOnBase = M.withAlpha(liveSurfaceHigh, isDark and 0.55 or 0.65)
  end
  if liveOnSurface then
    base.onSurface = liveOnSurface
    base.separator = M.withAlpha(liveOnSurface, 0.14)
    base.disabled = M.withAlpha(liveOnSurface, 0.38)
    base.disabledContainer = M.withAlpha(liveOnSurface, 0.12)
  end
  if liveOnSurfaceVariant then
    base.onSurfaceVariant = liveOnSurfaceVariant
  end
  if liveOutline then
    base.outline = liveOutline
  end
  if liveError then
    base.error = liveError
  end
  if liveOnError then
    base.systemOnErrorContainer = liveOnError
  end

  -- Layer compiled ChromeOS tokens for Seed Hex and Wallpaper + 2025/2026 (CMF/Expressive).
  -- In native Wallpaper + 2021 mode (or fallback), keep Noctalia's live noctalia.getColor() palette intact.
  if not useNativeWallpaper and tokensPath ~= nil then
    local raw = noctalia.readFile(tokensPath)
    if raw ~= nil and raw ~= "" then
      local parsed = noctalia.json.decode(raw)
      local fellBackToNative = isWallpaper
        and type(parsed) == "table"
        and type(parsed.seed) == "table"
        and parsed.seed.wallpaperNativeFallback == true
      if type(parsed) == "table" and not fellBackToNative then
        local cros = parsed.chromeos
        if type(cros) == "table" and type(cros[modeKey]) == "table" then
          local modeBlock = cros[modeKey]
          copyTokenMap(base, modeBlock)
          if type(modeBlock.sys) == "table" then
            copyTokenMap(base, modeBlock.sys)
          end
        end
        if type(parsed.resolvedTokens) == "table" and type(parsed.resolvedTokens.colors) == "table" then
          copyTokenMap(base, parsed.resolvedTokens.colors)
        end
      end
    end
  end

  -- Apply surfaceOpacity / highlightBorder scale from chromeos-theme.json
  local mat = cfg.material or {}
  local blurOn = mat.blurEnabled ~= false
  local surfaceAlpha = tonumber(mat.surfaceOpacity) or 0.90
  local toastAlpha = tonumber(mat.toastOpacity) or 0.80

  if blurOn and surfaceAlpha < 0.999 then
    base.effectiveBubbleBg = M.withAlpha(base.systemBaseElevatedOpaque or base.surface3, surfaceAlpha)
    base.effectiveCardBg = base.systemOnBase
    base.effectiveToastBg = M.withAlpha(base.systemBaseElevatedOpaque or base.surface3, toastAlpha)
  else
    base.effectiveBubbleBg = base.systemBaseElevatedOpaque or base.surface3
    base.effectiveCardBg = base.systemOnBaseOpaque
    base.effectiveToastBg = base.systemBaseElevatedOpaque or base.surface3
  end

  local hb = mat.highlightBorder or {}
  local innerScale = tonumber(hb.innerOpacityScale) or 1.0
  local baseHighlightAlpha = isDark and 0.06 or 0.16
  base.effectiveHighlight = M.withAlpha("#ffffff", math.min(0.50, baseHighlightAlpha * innerScale))
  base.effectiveOuterBorder = base.systemBorder or "#00000014"
  base.isDark = isDark

  if themeCfg == nil then
    _tokensCache.useNativeWallpaper = useNativeWallpaper
    _tokensCache.tokensPath = tokensPath
    _tokensCache.tokensMtime = tokensMtime
    _tokensCache.cfgMtime = _cfgCache.mtime
    _tokensCache.isDark = isDark
    _tokensCache.primaryHex = livePrimary
    _tokensCache.value = base
  end

  return base
end

function M.effectiveRadius(basePx, themeCfg)
  local scale = 1.0
  if type(themeCfg) == "table" and type(themeCfg.geometry) == "table" then
    scale = tonumber(themeCfg.geometry.radiusScale) or 1.0
  end
  return math.max(0, math.floor(basePx * scale + 0.5))
end

-- Renders panel root layout without duplicating Noctalia's native PanelSurface frame.
-- For top-level panels (fill == nil), Noctalia's PanelSurface already provides the
-- compositor-blurred 24px glass bubble and translucent HighlightBorder — emitting a
-- second bordered box inside would create a nested "capsule inside capsule" ring.
-- When an explicit fill is supplied (e.g. embedded preview boxes), draws ChromeOS's
-- subtle dual-stroke HighlightBorder.
function M.highlightFrame(tokens, themeCfg, opts, children)
  local options = opts or {}
  local baseRadius = options.radius or 24
  local radius = M.effectiveRadius(baseRadius, themeCfg)
  local fill = options.fill
  -- PanelManager already applies Style::panelPadding (14px) around every top-level panel.
  -- Default to 0 inner padding when fill == nil to prevent double-padding squeeze.
  local defaultPad = fill == nil and 0 or 16
  local innerPadding = options.padding ~= nil and options.padding or defaultPad
  local innerGap = options.gap ~= nil and options.gap or 10

  local pluginHb = noctalia.getConfig("highlight_border")
  local themeHb = true
  if type(themeCfg) == "table" and type(themeCfg.material) == "table" and type(themeCfg.material.highlightBorder) == "table" then
    themeHb = themeCfg.material.highlightBorder.enabled ~= false
  end
  local useHighlightBorder = (pluginHb ~= false) and themeHb

  if fill == nil then
    local rootProps = {
      padding = innerPadding,
      gap = innerGap,
      width = options.width,
    }
    if options.flexGrow == nil then
      rootProps.flexGrow = 1
    elseif options.flexGrow ~= false then
      rootProps.flexGrow = options.flexGrow
    end
    return ui.column(rootProps, children)
  end

  if not useHighlightBorder then
    return ui.column({
      fill = fill,
      radius = radius,
      padding = innerPadding,
      gap = innerGap,
      width = options.width,
    }, children)
  end

  local innerRadius = math.max(0, radius - 1)
  return ui.column({
    fill = fill,
    radius = radius,
    border = tokens.effectiveOuterBorder or tokens.systemBorder,
    borderWidth = 1,
    padding = 1,
    width = options.width,
  }, {
    ui.column({
      radius = innerRadius,
      border = tokens.effectiveHighlight or tokens.systemHighlight,
      borderWidth = 1,
      padding = innerPadding,
      gap = innerGap,
    }, children),
  })
end

return M
