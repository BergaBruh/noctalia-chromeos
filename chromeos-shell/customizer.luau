--!nonstrict
-- In-Shell ChromeOS Visual Customizer Panel (bergabruh/chromeos-shell:customizer).
-- Provides native ui.colorPicker, presets, ColorScheme, Light/Dark, blur/opacity,
-- HighlightBorder, corner radius scale, shelf density/position, live surface preview,
-- and one-click Apply using the built-in pure Luau HCT compiler.

local Theme = require("./lib/theme.luau")
local System = require("./lib/system.luau")

local SCHEMES = { "tonal_spot", "vibrant", "neutral", "expressive", "static" }
local SCHEME_LABELS = { "Tonal Spot (Default)", "Vibrant", "Neutral", "Expressive", "Static" }

local DENSITIES = { "dense", "semi_dense", "comfortable" }
local DENSITY_LABELS = { "Dense (48 px)", "Semi-Dense (52 px)", "Comfortable (56 px)" }

local POSITIONS = { "bottom", "left", "right" }
local POSITION_LABELS = { "Bottom", "Left", "Right" }

local draft = Theme.defaultThemeConfig()
local statusMsg = ""
local statusIsError = false
local applying = false
local studioBin = System.findVisualStudioBinary()

local render -- forward declaration

local function indexOfZeroBased(list, value)
  for i, item in ipairs(list) do
    if item == value then
      return i - 1
    end
  end
  return 0
end

local function applyPresetToDraft(presetDef)
  draft.preset = presetDef.id
  draft.color.mode = presetDef.mode
  draft.color.source = presetDef.source
  draft.color.seedColor = Theme.normalizeHex6(presetDef.seedColor, "#669df6")
  draft.color.scheme = presetDef.scheme
  draft.material.blurEnabled = presetDef.blurEnabled
  draft.material.surfaceOpacity = presetDef.surfaceOpacity
  draft.geometry.radiusScale = presetDef.radiusScale
  draft.shelf.density = presetDef.density
  statusMsg = presetDef.label
  statusIsError = false
  render()
end

local function sectionCard(tokens, themeCfg, key, title, children)
  local cardRadius = Theme.effectiveRadius(16, themeCfg)
  local content = {
    ui.label({
      text = title,
      fontSize = 13,
      fontWeight = "bold",
      color = tokens.onSurface,
    }),
  }
  for _, child in ipairs(children) do
    table.insert(content, child)
  end
  return ui.column({
    key = key,
    padding = 12,
    gap = 10,
    fill = tokens.effectiveCardBg,
    radius = cardRadius,
  }, content)
end

local function toggleRow(tokens, key, label, checked, onToggle)
  return ui.row({
    key = key,
    align = "center",
    justify = "space_between",
  }, {
    ui.label({
      text = label,
      fontSize = 13,
      color = tokens.onSurface,
      flexGrow = 1,
    }),
    ui.toggle({
      key = key .. "-toggle",
      checked = checked == true,
      onChange = function(valStr)
        onToggle(valStr == "true")
      end,
    }),
  })
end

local function sliderControl(tokens, key, label, valueText, minV, maxV, stepV, value, onUpdate)
  return ui.column({ key = key, gap = 4 }, {
    ui.row({ align = "center", justify = "space_between" }, {
      ui.label({
        text = label,
        fontSize = 12,
        color = tokens.onSurface,
      }),
      ui.label({
        text = valueText,
        fontSize = 12,
        fontWeight = "medium",
        color = tokens.onSurfaceVariant,
      }),
    }),
    ui.slider({
      key = key .. "-slider",
      min = minV,
      max = maxV,
      step = stepV,
      value = value,
      controlSize = "sm",
      onChange = function(valStr)
        local n = tonumber(valStr)
        if n ~= nil then
          onUpdate(n)
        end
      end,
    }),
  })
end

local function pillChip(tokens, themeCfg, key, label, selected, onClick)
  local pillRadius = Theme.effectiveRadius(16, themeCfg)
  return ui.row({
    key = key,
    height = 30,
    paddingH = 12,
    radius = pillRadius,
    fill = selected and tokens.systemPrimaryContainer or Theme.withAlpha(tokens.onSurface, 0.08),
    align = "center",
    justify = "center",
    flexGrow = 1,
    onClick = onClick,
  }, {
    ui.label({
      text = label,
      fontSize = 12,
      fontWeight = "medium",
      color = selected and tokens.systemOnPrimaryContainer or tokens.onSurface,
      maxLines = 1,
      textAlign = "center",
    }),
  })
end

render = function()
  local tokens = Theme.resolveTokens(draft)
  local bubbleRadius = (type(draft.geometry) == "table" and tonumber(draft.geometry.bubbleRadius)) or 24
  local pillRadius = Theme.effectiveRadius(16, draft)
  local seedHex = Theme.normalizeHex6(draft.color.seedColor, "#669df6")

  -- Header: Title + optional Visual Studio (when built) + Close
  local headerActions = {}
  if studioBin ~= nil then
    table.insert(headerActions, ui.button({
      key = "btn-open-studio",
      text = noctalia.tr("customizer.open_studio"),
      glyph = "external-link",
      glyphSize = 14,
      fontSize = 12,
      variant = "outline",
      controlSize = "sm",
      onClick = function()
        System.openVisualStudio(studioBin)
      end,
    }))
  end
  table.insert(headerActions, ui.button({
    key = "btn-close",
    glyph = "x",
    glyphSize = 14,
    variant = "ghost",
    controlSize = "sm",
    onClick = function()
      panel.close()
    end,
  }))

  local header = ui.row({
    key = "customizer-header",
    gap = 8,
    align = "center",
    justify = "space_between",
  }, {
    ui.row({ gap = 8, align = "center", flexGrow = 1 }, {
      ui.row({
        width = 32,
        height = 32,
        radius = pillRadius,
        fill = tokens.systemPrimaryContainer,
        align = "center",
        justify = "center",
      }, {
        ui.glyph({
          name = "palette",
          size = 18,
          color = tokens.systemOnPrimaryContainer,
        }),
      }),
      ui.label({
        text = noctalia.tr("customizer.title"),
        fontSize = 15,
        fontWeight = "medium",
        color = tokens.onSurface,
        maxLines = 1,
        flexGrow = 1,
      }),
    }),
    ui.row({ gap = 6, align = "center" }, headerActions),
  })

  -- Section 1: Presets (2 rows of 3 chips)
  local presetRow1 = {}
  local presetRow2 = {}
  for idx, p in ipairs(Theme.PRESETS) do
    local chip = pillChip(tokens, draft, "preset-" .. p.id, p.label, draft.preset == p.id, function()
      applyPresetToDraft(p)
    end)
    if idx <= 3 then
      table.insert(presetRow1, chip)
    else
      table.insert(presetRow2, chip)
    end
  end

  local presetsSection = sectionCard(tokens, draft, "sec-presets", noctalia.tr("customizer.section.presets"), {
    ui.row({ gap = 6 }, presetRow1),
    ui.row({ gap = 6 }, presetRow2),
  })

  -- Section 2: Color & Monet (HCT)
  local isWallpaperSource = draft.color.source == "wallpaper"
  local activeSpec = draft.color.specVersion or "2021"
  local colorChildren = {
    ui.row({ gap = 6, align = "center" }, {
      ui.label({
        text = noctalia.tr("customizer.mode"),
        fontSize = 12,
        color = tokens.onSurfaceVariant,
        width = 86,
      }),
      pillChip(tokens, draft, "mode-dark", "Dark", draft.color.mode == "dark", function()
        draft.color.mode = "dark"
        draft.preset = "custom"
        render()
      end),
      pillChip(tokens, draft, "mode-light", "Light", draft.color.mode == "light", function()
        draft.color.mode = "light"
        draft.preset = "custom"
        render()
      end),
      pillChip(tokens, draft, "mode-auto", "Auto", draft.color.mode == "auto", function()
        draft.color.mode = "auto"
        draft.preset = "custom"
        render()
      end),
    }),
    ui.row({ gap = 6, align = "center" }, {
      ui.label({
        text = noctalia.tr("customizer.source"),
        fontSize = 12,
        color = tokens.onSurfaceVariant,
        width = 86,
      }),
      pillChip(tokens, draft, "src-static", "Seed Hex", draft.color.source == "static", function()
        draft.color.source = "static"
        draft.preset = "custom"
        render()
      end),
      pillChip(tokens, draft, "src-wall", "Wallpaper", draft.color.source == "wallpaper", function()
        draft.color.source = "wallpaper"
        draft.preset = "custom"
        render()
      end),
    }),
    ui.row({ gap = 8, align = "center" }, {
      ui.label({
        text = noctalia.tr("customizer.scheme"),
        fontSize = 12,
        color = tokens.onSurfaceVariant,
        width = 86,
      }),
      ui.select({
        key = "select-scheme",
        options = SCHEME_LABELS,
        selectedIndex = indexOfZeroBased(SCHEMES, draft.color.scheme),
        controlSize = "sm",
        flexGrow = 1,
        onChange = function(idxStr)
          local idx = (tonumber(idxStr) or 0) + 1
          if SCHEMES[idx] ~= nil then
            draft.color.scheme = SCHEMES[idx]
            draft.preset = "custom"
            render()
          end
        end,
      }),
    }),
    ui.row({ gap = 6, align = "center" }, {
      ui.label({
        text = noctalia.tr("customizer.spec_version"),
        fontSize = 12,
        color = tokens.onSurfaceVariant,
        width = 86,
      }),
      pillChip(tokens, draft, "spec-2021", "2021 (Jelly)", activeSpec == "2021", function()
        draft.color.specVersion = "2021"
        draft.preset = "custom"
        render()
      end),
      pillChip(tokens, draft, "spec-2025", "2025 (Expr)", activeSpec == "2025", function()
        draft.color.specVersion = "2025"
        draft.preset = "custom"
        render()
      end),
      pillChip(tokens, draft, "spec-2026", "2026 (CMF)", activeSpec == "2026", function()
        draft.color.specVersion = "2026"
        draft.preset = "custom"
        render()
      end),
    }),
  }

  if isWallpaperSource then
    table.insert(colorChildren, ui.label({
      key = "wallpaper-source-hint",
      text = activeSpec == "2021"
        and noctalia.tr("customizer.wallpaper_source_hint")
        or noctalia.tr("customizer.wallpaper_spec_hint"),
      fontSize = 11,
      color = tokens.onSurfaceVariant,
      maxLines = 3,
    }))
    if activeSpec ~= "2021" then
      table.insert(colorChildren, toggleRow(tokens, "toggle-harmonize", noctalia.tr("customizer.harmonize"), draft.color.harmonizeStatus, function(v)
        draft.color.harmonizeStatus = v
        draft.preset = "custom"
        render()
      end))
    end
  else
    table.insert(colorChildren, ui.row({ gap = 8, align = "center" }, {
      ui.box({
        width = 20,
        height = 20,
        radius = 10,
        fill = seedHex,
        border = tokens.outline,
        borderWidth = 1,
      }),
      ui.label({
        text = noctalia.tr("customizer.seed_color") .. ": " .. seedHex:upper(),
        fontSize = 12,
        fontWeight = "medium",
        color = tokens.onSurface,
      }),
    }))
    table.insert(colorChildren, ui.colorPicker({
      key = "seed-color-picker",
      value = seedHex:upper(),
      alpha = false,
      inputs = "hex",
      width = 340,
      swatches = Theme.CHROMEOS_SWATCHES,
      onChange = function(hex)
        draft.color.seedColor = Theme.normalizeHex6(hex, seedHex)
        draft.preset = "custom"
        render()
      end,
      onChangeEnd = function(hex)
        draft.color.seedColor = Theme.normalizeHex6(hex, seedHex)
        draft.preset = "custom"
        render()
      end,
    }))
    table.insert(colorChildren, toggleRow(tokens, "toggle-harmonize", noctalia.tr("customizer.harmonize"), draft.color.harmonizeStatus, function(v)
      draft.color.harmonizeStatus = v
      draft.preset = "custom"
      render()
    end))
  end

  local colorSection = sectionCard(tokens, draft, "sec-color", noctalia.tr("customizer.section.color"), colorChildren)

  -- Section 3: Materials & Blur
  local materialSection = sectionCard(tokens, draft, "sec-material", noctalia.tr("customizer.section.material"), {
    toggleRow(tokens, "toggle-blur", noctalia.tr("customizer.blur_enabled"), draft.material.blurEnabled, function(v)
      draft.material.blurEnabled = v
      draft.preset = "custom"
      render()
    end),
    sliderControl(
      tokens,
      "slider-sigma",
      noctalia.tr("customizer.blur_sigma"),
      tostring(math.floor((draft.material.blurSigma or 30) + 0.5)) .. " px",
      0,
      60,
      2,
      draft.material.blurSigma or 30,
      function(v)
        draft.material.blurSigma = v
        draft.preset = "custom"
        render()
      end
    ),
    sliderControl(
      tokens,
      "slider-surface-alpha",
      noctalia.tr("customizer.surface_opacity"),
      tostring(math.floor((draft.material.surfaceOpacity or 0.90) * 100 + 0.5)) .. "%",
      0.65,
      1.00,
      0.02,
      draft.material.surfaceOpacity or 0.90,
      function(v)
        draft.material.surfaceOpacity = math.floor(v * 100 + 0.5) / 100
        draft.preset = "custom"
        render()
      end
    ),
    sliderControl(
      tokens,
      "slider-toast-alpha",
      noctalia.tr("customizer.toast_opacity"),
      tostring(math.floor((draft.material.toastOpacity or 0.80) * 100 + 0.5)) .. "%",
      0.65,
      1.00,
      0.02,
      draft.material.toastOpacity or 0.80,
      function(v)
        draft.material.toastOpacity = math.floor(v * 100 + 0.5) / 100
        draft.preset = "custom"
        render()
      end
    ),
    toggleRow(
      tokens,
      "toggle-hb",
      noctalia.tr("customizer.highlight_border"),
      draft.material.highlightBorder.enabled,
      function(v)
        draft.material.highlightBorder.enabled = v
        draft.preset = "custom"
        render()
      end
    ),
    sliderControl(
      tokens,
      "slider-hb-scale",
      noctalia.tr("customizer.highlight_scale"),
      string.format("%.1fx", draft.material.highlightBorder.innerOpacityScale or 1.0),
      0.0,
      2.0,
      0.1,
      draft.material.highlightBorder.innerOpacityScale or 1.0,
      function(v)
        draft.material.highlightBorder.innerOpacityScale = math.floor(v * 10 + 0.5) / 10
        draft.preset = "custom"
        render()
      end
    ),
  })

  -- Section 4: Geometry & Shelf
  local geometrySection = sectionCard(tokens, draft, "sec-geometry", noctalia.tr("customizer.section.geometry"), {
    sliderControl(
      tokens,
      "slider-radius-scale",
      noctalia.tr("customizer.radius_scale"),
      string.format("%.2fx", draft.geometry.radiusScale or 1.0),
      0.0,
      1.5,
      0.05,
      draft.geometry.radiusScale or 1.0,
      function(v)
        draft.geometry.radiusScale = math.floor(v * 100 + 0.5) / 100
        draft.preset = "custom"
        render()
      end
    ),
    ui.row({ gap = 8, align = "center" }, {
      ui.label({
        text = noctalia.tr("customizer.shelf_density"),
        fontSize = 12,
        color = tokens.onSurfaceVariant,
        width = 100,
      }),
      ui.select({
        key = "select-density",
        options = DENSITY_LABELS,
        selectedIndex = indexOfZeroBased(DENSITIES, draft.shelf.density),
        controlSize = "sm",
        flexGrow = 1,
        onChange = function(idxStr)
          local idx = (tonumber(idxStr) or 0) + 1
          if DENSITIES[idx] ~= nil then
            draft.shelf.density = DENSITIES[idx]
            draft.preset = "custom"
            render()
          end
        end,
      }),
    }),
    ui.row({ gap = 8, align = "center" }, {
      ui.label({
        text = noctalia.tr("customizer.shelf_position"),
        fontSize = 12,
        color = tokens.onSurfaceVariant,
        width = 100,
      }),
      ui.select({
        key = "select-position",
        options = POSITION_LABELS,
        selectedIndex = indexOfZeroBased(POSITIONS, draft.shelf.position),
        controlSize = "sm",
        flexGrow = 1,
        onChange = function(idxStr)
          local idx = (tonumber(idxStr) or 0) + 1
          if POSITIONS[idx] ~= nil then
            draft.shelf.position = POSITIONS[idx]
            draft.preset = "custom"
            render()
          end
        end,
      }),
    }),
    toggleRow(
      tokens,
      "toggle-shelf-float",
      noctalia.tr("customizer.shelf_floating"),
      draft.shelf.style == "floating",
      function(v)
        draft.shelf.style = v and "floating" or "docked"
        draft.preset = "custom"
        render()
      end
    ),
    toggleRow(
      tokens,
      "toggle-shelf-autohide",
      noctalia.tr("customizer.shelf_autohide"),
      draft.shelf.autoHide,
      function(v)
        draft.shelf.autoHide = v
        draft.preset = "custom"
        render()
      end
    ),
    sliderControl(
      tokens,
      "slider-type-scale",
      noctalia.tr("customizer.type_scale"),
      string.format("%.2fx", draft.typography.scale or 1.0),
      0.85,
      1.25,
      0.05,
      draft.typography.scale or 1.0,
      function(v)
        draft.typography.scale = math.floor(v * 100 + 0.5) / 100
        draft.preset = "custom"
        render()
      end
    ),
  })

  -- Section 5: Live Surface Preview Strip (single flat container, no nested boxes)
  local previewTileRadius = Theme.effectiveRadius(16, draft)
  local previewSection = sectionCard(tokens, draft, "sec-preview", noctalia.tr("customizer.section.preview"), {
    ui.row({ gap = 8 }, {
      ui.row({
        flexGrow = 1,
        height = 48,
        paddingH = 12,
        gap = 8,
        align = "center",
        fill = isWallpaperSource and tokens.systemPrimaryContainer or seedHex,
        radius = previewTileRadius,
      }, {
        ui.glyph({
          name = "wifi",
          size = 18,
          color = isWallpaperSource and tokens.systemOnPrimaryContainer or "#001b3e",
        }),
        ui.column({ gap = 1 }, {
          ui.label({
            text = "Wi-Fi",
            fontSize = 12,
            fontWeight = "medium",
            color = isWallpaperSource and tokens.systemOnPrimaryContainer or "#001b3e",
          }),
          ui.label({
            text = draft.color.scheme .. " · " .. activeSpec,
            fontSize = 10,
            color = isWallpaperSource and tokens.systemOnPrimaryContainer or "#001b3e",
          }),
        }),
      }),
      ui.row({
        flexGrow = 1,
        height = 48,
        paddingH = 12,
        gap = 8,
        align = "center",
        fill = Theme.withAlpha(tokens.onSurface, 0.08),
        radius = previewTileRadius,
      }, {
        ui.glyph({ name = "moon-stars", size = 18, color = tokens.onSurface }),
        ui.column({ gap = 1 }, {
          ui.label({ text = "Night Light", fontSize = 12, fontWeight = "medium", color = tokens.onSurface }),
          ui.label({
            text = draft.material.blurEnabled and ("Blur " .. tostring(math.floor(draft.material.blurSigma))) or "Opaque",
            fontSize = 10,
            color = tokens.onSurfaceVariant,
          }),
        }),
      }),
    }),
  })

  local scrollBody = ui.scroll({
    key = "customizer-scroll",
    flexGrow = 1,
    gap = 10,
  }, {
    presetsSection,
    colorSection,
    materialSection,
    geometrySection,
    previewSection,
  })

  local footerChildren = {}
  if statusMsg ~= "" then
    table.insert(footerChildren, ui.label({
      key = "status-label",
      text = statusMsg,
      fontSize = 11,
      color = statusIsError and tokens.error or tokens.success,
      maxLines = 2,
    }))
  end

  table.insert(footerChildren, ui.row({
    key = "customizer-actions",
    gap = 8,
    align = "center",
    justify = "space_between",
  }, {
    ui.button({
      key = "btn-reset",
      text = noctalia.tr("customizer.reset"),
      variant = "ghost",
      controlSize = "sm",
      onClick = function()
        draft = Theme.loadThemeConfig()
        statusMsg = ""
        statusIsError = false
        render()
      end,
    }),
    ui.row({ gap = 8 }, {
      ui.button({
        key = "btn-save-draft",
        text = noctalia.tr("customizer.save_draft"),
        variant = "outline",
        controlSize = "sm",
        onClick = function()
          local ok, err = Theme.saveDraftThemeConfig(draft)
          statusIsError = not ok
          statusMsg = ok and noctalia.tr("customizer.draft_saved") or tostring(err)
          render()
        end,
      }),
      ui.button({
        key = "btn-apply",
        text = applying and noctalia.tr("customizer.applying") or noctalia.tr("customizer.apply_live"),
        glyph = "check",
        glyphSize = 14,
        variant = "primary",
        controlSize = "sm",
        enabled = not applying,
        onClick = function()
          applying = true
          statusIsError = false
          statusMsg = noctalia.tr("customizer.applying")
          render()
          System.applyTheme(draft, function(ok, msg)
            applying = false
            statusIsError = not ok
            statusMsg = ok and noctalia.tr("customizer.applied_ok") or tostring(msg)
            if ok then
              noctalia.notify("ChromeOS Theme", noctalia.tr("customizer.applied_ok"))
            else
              noctalia.notifyError("ChromeOS Theme", tostring(msg))
            end
            render()
          end)
        end,
      }),
    }),
  }))

  panel.render(Theme.highlightFrame(tokens, draft, {
    radius = bubbleRadius,
    padding = 0,
    gap = 10,
  }, {
    header,
    scrollBody,
    ui.column({ key = "customizer-footer", gap = 6 }, footerChildren),
  }))
end

function onOpen()
  draft = Theme.loadThemeConfig()
  statusMsg = ""
  statusIsError = false
  applying = false
  studioBin = System.findVisualStudioBinary()
  render()
end

function onIpc(event)
  if event == "reload" then
    draft = Theme.loadThemeConfig()
    render()
  end
end
