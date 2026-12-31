--!nonstrict
-- ChromeOS Quick Settings Bubble (UnifiedSystemTrayBubble / QuickSettingsView).
-- 400px wide, 24px radius, dual-stroke HighlightBorder, 2-col 180x64 Primary FeatureTiles
-- morphing to system_primary_container on active, 4-col 86x64 Compact tiles,
-- MPRIS Media card, Volume & Brightness sliders, and harmonized Battery + Session footer.

local Theme = require("./lib/theme.luau")
local System = require("./lib/system.luau")

local state = {
  wifiOn = true,
  wifiSsid = "",
  ethOn = false,
  ethName = "",
  btOn = false,
  btDevice = "",
  dndOn = false,
  nightLightOn = false,
  caffeineOn = false,
  packetAvailable = System.isPacketInstalled(),
  packetRunning = false,
  packetVisible = false,
  packetDeviceName = "",
  volume = 50,
  muted = false,
  brightness = 80,
  hasBrightness = true,
  brightnessDisplays = {},
  battery = nil,
  isOpen = false,
  lastMediaSig = "",
  lastDark = nil,
}

-- Cached per-open theme config + tokens so slider drags & rapid interactions do zero disk I/O
local cachedThemeCfg = nil
local cachedTokens = nil

local render -- forward declaration

local function hydrateFromSharedSnapshot()
  local snap = noctalia.state.get("chromeos_sys_snapshot")
  if type(snap) ~= "table" then
    return
  end
  if type(snap.wifiOn) == "boolean" then
    state.wifiOn = snap.wifiOn
  end
  if type(snap.wifiSsid) == "string" then
    state.wifiSsid = snap.wifiSsid
  end
  if type(snap.ethOn) == "boolean" then
    state.ethOn = snap.ethOn
  end
  if type(snap.ethName) == "string" then
    state.ethName = snap.ethName
  end
  if type(snap.btOn) == "boolean" then
    state.btOn = snap.btOn
  end
  if type(snap.dndOn) == "boolean" then
    state.dndOn = snap.dndOn
  end
  if type(snap.battery) == "table" then
    state.battery = snap.battery
  end
end

local function publishSnapshot()
  noctalia.state.set("chromeos_sys_snapshot", {
    wifiOn = state.wifiOn,
    wifiSsid = state.wifiSsid,
    ethOn = state.ethOn,
    ethName = state.ethName,
    btOn = state.btOn,
    dndOn = state.dndOn,
    battery = state.battery,
  })
end

local function refreshThemeCache()
  cachedThemeCfg = Theme.loadThemeConfig()
  cachedTokens = Theme.resolveTokens(nil)
  state.lastDark = noctalia.isDarkMode()
end

-- Coalesced refresh: runs all async probes in parallel and triggers AT MOST ONE render()
-- after all callbacks complete (and skips rendering completely if nothing changed!).
local _refreshSeq = 0
local function refreshAll()
  _refreshSeq += 1
  local seq = _refreshSeq
  local pending = 8
  local dirty = false

  local nl = System.getNightLight()
  if nl ~= state.nightLightOn then
    state.nightLightOn = nl
    dirty = true
  end

  local function settle(changed)
    if seq ~= _refreshSeq or not state.isOpen then
      return
    end
    if changed then
      dirty = true
    end
    pending -= 1
    if pending == 0 and dirty then
      render()
    end
  end

  System.getWifi(function(on, ssid)
    local nextSsid = ssid or ""
    local changed = (state.wifiOn ~= on) or (state.wifiSsid ~= nextSsid)
    state.wifiOn = on
    state.wifiSsid = nextSsid
    settle(changed)
  end)
  System.getEthernet(function(on, name)
    local nextName = name or ""
    local changed = (state.ethOn ~= on) or (state.ethName ~= nextName)
    state.ethOn = on
    state.ethName = nextName
    settle(changed)
  end)
  System.getBluetooth(function(on, dev)
    local nextDev = dev or ""
    local changed = (state.btOn ~= on) or (state.btDevice ~= nextDev)
    state.btOn = on
    state.btDevice = nextDev
    settle(changed)
  end)
  System.getDnd(function(on)
    local changed = (state.dndOn ~= on)
    state.dndOn = on
    settle(changed)
  end)
  System.getPacketStatus(function(pkt)
    local avail = pkt ~= nil and pkt.available == true
    local running = pkt ~= nil and pkt.running == true
    local visible = pkt ~= nil and pkt.visible == true
    local devName = (pkt ~= nil and type(pkt.deviceName) == "string") and pkt.deviceName or ""
    local changed = (state.packetAvailable ~= avail)
      or (state.packetRunning ~= running)
      or (state.packetVisible ~= visible)
      or (state.packetDeviceName ~= devName)
    state.packetAvailable = avail
    state.packetRunning = running
    state.packetVisible = visible
    state.packetDeviceName = devName
    settle(changed)
  end)
  System.getVolume(function(vol, muted)
    local changed = (state.volume ~= vol) or (state.muted ~= muted)
    state.volume = vol
    state.muted = muted
    settle(changed)
  end)
  System.getBrightnessDisplays(function(displays)
    local list = type(displays) == "table" and displays or {}
    local available = #list > 0
    local changed = (state.hasBrightness ~= available) or (#state.brightnessDisplays ~= #list)
    if not changed and available then
      for i, disp in ipairs(list) do
        local prev = state.brightnessDisplays[i]
        if prev == nil or prev.id ~= disp.id or prev.percent ~= disp.percent or prev.name ~= disp.name then
          changed = true
          break
        end
      end
    end
    state.brightnessDisplays = list
    state.hasBrightness = available
    if available then
      state.brightness = list[1].percent
    end
    settle(changed)
  end)
  System.getBattery(function(bat)
    local oldPct = state.battery and state.battery.percent or -1
    local oldChg = state.battery and state.battery.charging or false
    local newPct = bat and bat.percent or -1
    local newChg = bat and bat.charging or false
    local changed = (oldPct ~= newPct) or (oldChg ~= newChg)
    state.battery = bat
    settle(changed)
  end)
end

-- Primary FeatureTile (180x64, radius 16px, active -> systemPrimaryContainer)
-- Authentic flat ChromeOS GM3 tile: bare leading icon on flat tonal surface (no inner box).
local function primaryTile(tokens, themeCfg, opts)
  local active = opts.active == true
  local tileRadius = Theme.effectiveRadius(16, themeCfg)
  local fill = active and tokens.systemPrimaryContainer or tokens.effectiveCardBg
  local titleColor = active and tokens.systemOnPrimaryContainer or tokens.onSurface
  local subColor = active and tokens.systemOnPrimaryContainer or tokens.onSurfaceVariant

  local children = {
    ui.row({
      key = opts.key .. "-icon",
      width = 32,
      height = 52,
      align = "center",
      justify = "center",
      onClick = opts.onToggle,
    }, {
      ui.glyph({
        name = opts.glyph,
        size = 20,
        color = titleColor,
      }),
    }),
    ui.column({
      key = opts.key .. "-text",
      flexGrow = 1,
      justify = "center",
      gap = 1,
      onClick = opts.onDrillIn or opts.onToggle,
    }, {
      ui.label({
        text = opts.title,
        fontSize = 13,
        fontWeight = "medium",
        color = titleColor,
        maxLines = 1,
      }),
      ui.label({
        text = opts.subtitle,
        fontSize = 12,
        fontWeight = "normal",
        color = subColor,
        maxLines = 1,
      }),
    }),
  }

  if opts.onDrillIn ~= nil then
    table.insert(children, ui.row({
      key = opts.key .. "-chevron",
      width = 20,
      height = 52,
      align = "center",
      justify = "center",
      onClick = opts.onDrillIn,
    }, {
      ui.glyph({
        name = "chevron-right",
        size = 16,
        color = subColor,
      }),
    }))
  end

  return ui.row({
    key = opts.key,
    flexGrow = 1,
    height = 64,
    paddingH = 12,
    paddingV = 6,
    gap = 8,
    align = "center",
    fill = fill,
    radius = tileRadius,
    tooltip = opts.tooltip,
    onClick = opts.onToggle,
  }, children)
end

-- Compact FeatureTile (86x60, radius 16px, centered 20px icon + 11px label)
local function compactTile(tokens, themeCfg, opts)
  local active = opts.active == true
  local tileRadius = Theme.effectiveRadius(16, themeCfg)
  local fill = active and tokens.systemPrimaryContainer or tokens.effectiveCardBg
  local fg = active and tokens.systemOnPrimaryContainer or tokens.onSurface

  return ui.column({
    key = opts.key,
    flexGrow = 1,
    height = 60,
    paddingH = 6,
    paddingV = 8,
    gap = 4,
    align = "center",
    justify = "center",
    fill = fill,
    radius = tileRadius,
    tooltip = opts.tooltip,
    onClick = opts.onClick,
  }, {
    ui.glyph({
      name = opts.glyph,
      size = 20,
      color = fg,
    }),
    ui.label({
      text = opts.label,
      fontSize = 11,
      fontWeight = "normal",
      color = fg,
      maxLines = 1,
      textAlign = "center",
    }),
  })
end

-- Circular 34x34 ChromeOS IconButton for footer
local function footerIconButton(tokens, themeCfg, opts)
  local pillRadius = Theme.effectiveRadius(17, themeCfg)
  return ui.row({
    key = opts.key,
    width = 34,
    height = 34,
    radius = pillRadius,
    fill = opts.active and tokens.systemPrimaryContainer or tokens.effectiveCardBg,
    align = "center",
    justify = "center",
    tooltip = opts.tooltip,
    onClick = opts.onClick,
  }, {
    ui.glyph({
      name = opts.glyph,
      size = 18,
      color = opts.active and tokens.systemOnPrimaryContainer or tokens.onSurface,
    }),
  })
end

-- ChromeOS Volume / Brightness Slider Row: single flat pill (no nested icon/chevron boxes)
local function sliderRow(tokens, themeCfg, opts)
  local pillRadius = Theme.effectiveRadius(18, themeCfg)
  local muted = opts.muted == true
  local enabled = opts.enabled ~= false
  local iconColor = (not enabled or muted) and tokens.onSurfaceVariant or tokens.primary

  local children = {
    ui.row({
      key = opts.key .. "-btn",
      width = 28,
      height = 28,
      align = "center",
      justify = "center",
      tooltip = opts.tooltip,
      onClick = opts.onIconClick,
    }, {
      ui.glyph({
        name = opts.glyph,
        size = 18,
        color = iconColor,
      }),
    }),
    ui.slider({
      key = opts.key .. "-slider",
      min = opts.min or 0,
      max = opts.max or 100,
      step = 2,
      value = opts.value,
      controlSize = "sm",
      enabled = enabled,
      flexGrow = 1,
      onChange = opts.onChange,
      onDragEnd = opts.onDragEnd,
    }),
    ui.label({
      key = opts.key .. "-pct",
      text = tostring(math.floor(opts.value + 0.5)) .. "%",
      fontSize = 12,
      fontWeight = "medium",
      color = enabled and tokens.onSurfaceVariant or tokens.disabled,
      width = 34,
      textAlign = "end",
    }),
  }

  if opts.onDrillIn ~= nil then
    table.insert(children, ui.row({
      key = opts.key .. "-more",
      width = 22,
      height = 28,
      align = "center",
      justify = "center",
      onClick = opts.onDrillIn,
    }, {
      ui.glyph({
        name = "chevron-right",
        size = 16,
        color = tokens.onSurfaceVariant,
      }),
    }))
  end

  return ui.row({
    key = opts.key,
    height = 38,
    paddingH = 10,
    gap = 6,
    align = "center",
    fill = tokens.effectiveCardBg,
    radius = pillRadius,
  }, children)
end

-- Active MPRIS Media Player card (single flat card, no nested album square)
local function mediaCard(tokens, themeCfg)
  if noctalia.getConfig("show_media_card") == false then
    return nil
  end
  if type(themeCfg.quickSettings) == "table" and themeCfg.quickSettings.showMediaPlayer == false then
    return nil
  end
  if noctalia.mediaPlayer == nil then
    return nil
  end
  local player = noctalia.mediaPlayer()
  if type(player) ~= "table" or player.status == "Stopped" then
    return nil
  end

  local cardRadius = Theme.effectiveRadius(16, themeCfg)
  local title = (type(player.title) == "string" and player.title ~= "") and player.title or noctalia.tr("qs.media_unknown")
  local artist = ""
  if type(player.artists) == "table" and #player.artists > 0 then
    artist = tostring(player.artists[1])
  elseif type(player.identity) == "string" then
    artist = player.identity
  end
  local progress = 0
  if type(player.lengthMs) == "number" and player.lengthMs > 0 and type(player.positionMs) == "number" then
    progress = math.max(0, math.min(1, player.positionMs / player.lengthMs))
  end
  local isPlaying = player.status == "Playing"

  return ui.column({
    key = "media-card",
    paddingH = 12,
    paddingV = 8,
    gap = 6,
    fill = tokens.effectiveCardBg,
    radius = cardRadius,
  }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.glyph({
        name = "music",
        size = 18,
        color = tokens.primary,
      }),
      ui.column({ flexGrow = 1, gap = 1 }, {
        ui.label({
          text = title,
          fontSize = 13,
          fontWeight = "medium",
          color = tokens.onSurface,
          maxLines = 1,
        }),
        ui.label({
          text = artist,
          fontSize = 11,
          color = tokens.onSurfaceVariant,
          maxLines = 1,
        }),
      }),
      ui.row({ gap = 2, align = "center" }, {
        ui.button({
          key = "media-prev",
          glyph = "player-skip-back",
          glyphSize = 14,
          variant = "ghost",
          controlSize = "sm",
          onClick = function()
            System.mediaAction("previous")
          end,
        }),
        ui.button({
          key = "media-playpause",
          glyph = isPlaying and "player-pause" or "player-play",
          glyphSize = 15,
          variant = "primary",
          controlSize = "sm",
          onClick = function()
            System.mediaAction("toggle")
          end,
        }),
        ui.button({
          key = "media-next",
          glyph = "player-skip-forward",
          glyphSize = 14,
          variant = "ghost",
          controlSize = "sm",
          onClick = function()
            System.mediaAction("next")
          end,
        }),
      }),
    }),
    ui.progress({
      progress = progress,
      fill = tokens.systemPrimaryContainer,
      track = tokens.disabledContainer,
      radius = 2,
      height = 3,
    }),
  })
end

-- Harmonized ChromeOS Battery Pill (normal=success, low=warning, critical=error)
local function batteryPill(tokens, themeCfg)
  if noctalia.getConfig("show_battery_pill") == false then
    return nil
  end
  if type(themeCfg.quickSettings) == "table" and themeCfg.quickSettings.showBatteryPill == false then
    return nil
  end
  local bat = state.battery
  if bat == nil then
    return nil
  end

  local pillRadius = Theme.effectiveRadius(16, themeCfg)
  local fill = tokens.successContainer
  local fg = tokens.onSuccessContainer
  if not bat.charging and bat.percent <= 15 then
    fill = tokens.systemErrorContainer
    fg = tokens.systemOnErrorContainer
  elseif not bat.charging and bat.percent <= 25 then
    fill = tokens.systemWarningContainer
    fg = tokens.systemOnWarningContainer
  end

  local label = tostring(bat.percent) .. "%"
  if bat.charging then
    label = label .. " · " .. noctalia.tr("qs.charging")
  end

  return ui.row({
    key = "battery-pill",
    height = 32,
    paddingH = 12,
    gap = 6,
    radius = pillRadius,
    fill = fill,
    align = "center",
    onClick = function()
      panel.close()
      System.openControlCenterTab("power")
    end,
  }, {
    ui.glyph({
      name = bat.charging and "battery-charging" or "battery-3",
      size = 16,
      color = fg,
    }),
    ui.label({
      text = label,
      fontSize = 13,
      fontWeight = "medium",
      color = fg,
    }),
  })
end

render = function()
  if cachedThemeCfg == nil or cachedTokens == nil or state.lastDark ~= noctalia.isDarkMode() then
    refreshThemeCache()
  end
  local themeCfg = cachedThemeCfg
  local tokens = cachedTokens
  local bubbleRadius = (type(themeCfg.geometry) == "table" and tonumber(themeCfg.geometry.bubbleRadius)) or 24

  local netActive = state.ethOn or state.wifiOn
  local netTitle = noctalia.tr("qs.wifi")
  local netSub = noctalia.tr("qs.off")
  local netGlyph = "wifi-off"
  if state.ethOn and state.wifiOn then
    netTitle = noctalia.tr("qs.network")
    netSub = noctalia.tr("qs.ethernet") .. " + Wi-Fi"
    netGlyph = "network"
  elseif state.ethOn then
    netTitle = noctalia.tr("qs.network")
    netSub = state.ethName ~= "" and state.ethName or noctalia.tr("qs.ethernet")
    netGlyph = "network"
  elseif state.wifiOn then
    netTitle = noctalia.tr("qs.wifi")
    netSub = state.wifiSsid ~= "" and state.wifiSsid or noctalia.tr("qs.connected")
    netGlyph = "wifi"
  end
  local btSub = state.btOn
    and (state.btDevice ~= "" and state.btDevice or noctalia.tr("qs.on"))
    or noctalia.tr("qs.off")

  local sections = {}

  -- Row 1: Primary FeatureTiles (Network [Wi-Fi + LAN] + Bluetooth)
  table.insert(sections, ui.row({ key = "tile-row-1", gap = 8 }, {
    primaryTile(tokens, themeCfg, {
      key = "tile-wifi",
      glyph = netGlyph,
      title = netTitle,
      subtitle = netSub,
      active = netActive,
      onToggle = function()
        state.wifiOn = not state.wifiOn
        System.toggleWifi()
        publishSnapshot()
        render()
      end,
      onDrillIn = function()
        panel.close()
        System.openControlCenterTab("network")
      end,
    }),
    primaryTile(tokens, themeCfg, {
      key = "tile-bt",
      glyph = state.btOn and "bluetooth" or "bluetooth-off",
      title = noctalia.tr("qs.bluetooth"),
      subtitle = btSub,
      active = state.btOn,
      onToggle = function()
        state.btOn = not state.btOn
        System.toggleBluetooth()
        publishSnapshot()
        render()
      end,
      onDrillIn = function()
        panel.close()
        System.openControlCenterTab("bluetooth")
      end,
    }),
  }))

  -- Row 2: Primary FeatureTiles (Do Not Disturb + Night Light)
  table.insert(sections, ui.row({ key = "tile-row-2", gap = 8 }, {
    primaryTile(tokens, themeCfg, {
      key = "tile-dnd",
      glyph = state.dndOn and "bell-off" or "bell",
      title = noctalia.tr("qs.dnd"),
      subtitle = state.dndOn and noctalia.tr("qs.on") or noctalia.tr("qs.off"),
      active = state.dndOn,
      onToggle = function()
        state.dndOn = not state.dndOn
        System.toggleDnd()
        publishSnapshot()
        render()
      end,
      onDrillIn = function()
        noctalia.togglePanel("bergabruh/chromeos-shell:notifications")
      end,
    }),
    primaryTile(tokens, themeCfg, {
      key = "tile-nightlight",
      glyph = "moon-stars",
      title = noctalia.tr("qs.night_light"),
      subtitle = state.nightLightOn and noctalia.tr("qs.on") or noctalia.tr("qs.off"),
      active = state.nightLightOn,
      onToggle = function()
        state.nightLightOn = not state.nightLightOn
        System.toggleNightLight()
        render()
      end,
    }),
  }))

  -- Optional Row: Packet (Quick Share) — shown automatically when Packet is detected
  if state.packetAvailable then
    local packetSub
    if state.packetVisible then
      if state.packetDeviceName ~= "" then
        packetSub = noctalia.tr("qs.quick_share_visible") .. " · " .. state.packetDeviceName
      else
        packetSub = noctalia.tr("qs.quick_share_visible")
      end
    elseif state.packetRunning then
      packetSub = noctalia.tr("qs.quick_share_hidden")
    else
      packetSub = noctalia.tr("qs.off")
    end

    table.insert(sections, ui.row({ key = "tile-row-packet", gap = 8 }, {
      primaryTile(tokens, themeCfg, {
        key = "tile-packet",
        glyph = "arrows-exchange",
        title = noctalia.tr("qs.quick_share"),
        subtitle = packetSub,
        tooltip = noctalia.tr("qs.quick_share_tooltip"),
        active = state.packetVisible,
        onToggle = function()
          local target = not state.packetVisible
          state.packetVisible = target
          if target then
            state.packetRunning = true
          end
          render()
          System.setPacketVisibility(target, function()
            System.getPacketStatus(function(pkt)
              if not state.isOpen or type(pkt) ~= "table" then
                return
              end
              state.packetAvailable = pkt.available == true
              state.packetRunning = pkt.running == true
              state.packetVisible = pkt.visible == true
              state.packetDeviceName = type(pkt.deviceName) == "string" and pkt.deviceName or ""
              render()
            end)
          end)
        end,
        onDrillIn = function()
          panel.close()
          System.openPacket()
        end,
      }),
    }))
  end

  -- Row 3: 4 Compact FeatureTiles (Theme Mode, Keep Awake, Power Profile, Customize)
  local isDark = noctalia.isDarkMode()
  table.insert(sections, ui.row({ key = "tile-row-3", gap = 8 }, {
    compactTile(tokens, themeCfg, {
      key = "compact-theme",
      glyph = isDark and "moon" or "sun",
      label = isDark and noctalia.tr("qs.dark") or noctalia.tr("qs.light"),
      active = isDark,
      onClick = function()
        System.toggleThemeMode(function()
          refreshThemeCache()
          render()
        end)
      end,
    }),
    compactTile(tokens, themeCfg, {
      key = "compact-caffeine",
      glyph = "eye",
      label = noctalia.tr("qs.caffeine"),
      active = state.caffeineOn,
      onClick = function()
        state.caffeineOn = not state.caffeineOn
        System.toggleCaffeine()
        render()
      end,
    }),
    compactTile(tokens, themeCfg, {
      key = "compact-power",
      glyph = "bolt",
      label = noctalia.tr("qs.power_profile"),
      active = false,
      onClick = function()
        System.cyclePowerProfile()
      end,
    }),
    compactTile(tokens, themeCfg, {
      key = "compact-customizer",
      glyph = "palette",
      label = noctalia.tr("qs.customizer"),
      active = false,
      tooltip = noctalia.tr("qs.customizer_tooltip"),
      onClick = function()
        noctalia.togglePanel("bergabruh/chromeos-shell:customizer")
      end,
    }),
  }))

  -- Optional Active Media Player Card
  local media = mediaCard(tokens, themeCfg)
  if media ~= nil then
    table.insert(sections, media)
  end

  -- Sliders (Volume + Brightness)
  local sliderGroup = {
    sliderRow(tokens, themeCfg, {
      key = "slider-volume",
      glyph = (state.muted or state.volume == 0) and "volume-off" or "volume",
      value = state.volume,
      muted = state.muted,
      min = 0,
      max = 100,
      tooltip = noctalia.tr("qs.volume"),
      onIconClick = function()
        state.muted = not state.muted
        System.toggleMute()
        render()
      end,
      onChange = function(valStr)
        local n = tonumber(valStr)
        if n ~= nil then
          local rounded = math.floor(n + 0.5)
          if rounded ~= state.volume then
            state.volume = rounded
            System.setVolume(rounded, false)
            render()
          end
        end
      end,
      onDragEnd = function(valStr)
        local n = tonumber(valStr)
        if n ~= nil then
          local rounded = math.floor(n + 0.5)
          state.volume = rounded
          System.setVolume(rounded, true)
          render()
        end
      end,
      onDrillIn = function()
        panel.close()
        System.openControlCenterTab("audio")
      end,
    }),
  }

  if #state.brightnessDisplays > 0 then
    for i, disp in ipairs(state.brightnessDisplays) do
      local dispLabel = (#state.brightnessDisplays > 1) and (disp.name or ("Monitor " .. tostring(i))) or noctalia.tr("qs.brightness")
      table.insert(sliderGroup, sliderRow(tokens, themeCfg, {
        key = "slider-brightness-" .. tostring(disp.id or i),
        glyph = "brightness-up",
        value = disp.percent,
        muted = false,
        enabled = true,
        min = 0,
        max = 100,
        tooltip = dispLabel,
        onIconClick = function()
          panel.close()
          System.openControlCenterTab("monitor")
        end,
        onChange = function(valStr)
          local n = tonumber(valStr)
          if n ~= nil then
            local rounded = math.floor(n + 0.5)
            if rounded ~= disp.percent then
              disp.percent = rounded
              if i == 1 then
                state.brightness = rounded
              end
              if disp.kind == "ddc" then
                disp._dirty = true
              else
                System.setDisplayBrightness(disp, rounded, false)
              end
              render()
            end
          end
        end,
        onDragEnd = function(valStr)
          local n = tonumber(valStr)
          if n ~= nil then
            local rounded = math.floor(n + 0.5)
            disp.percent = rounded
            disp._dirty = false
            if i == 1 then
              state.brightness = rounded
            end
            System.setDisplayBrightness(disp, rounded, true)
            render()
          end
        end,
      }))
    end
  else
    table.insert(sliderGroup, sliderRow(tokens, themeCfg, {
      key = "slider-brightness",
      glyph = "brightness-up",
      value = state.brightness,
      muted = false,
      enabled = false,
      min = 5,
      max = 100,
      tooltip = noctalia.tr("qs.brightness"),
      onIconClick = function()
        panel.close()
        System.openControlCenterTab("monitor")
      end,
      onChange = function() end,
      onDragEnd = function() end,
    }))
  end

  table.insert(sections, ui.column({ key = "sliders", gap = 8 }, sliderGroup))

  -- Footer: Power + Battery Pill (left) | Lock + Notifications + Customizer + Settings (right)
  local leftFooter = {
    footerIconButton(tokens, themeCfg, {
      key = "btn-power",
      glyph = "power",
      tooltip = noctalia.tr("qs.power_tooltip"),
      onClick = function()
        panel.close()
        noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "session" })
      end,
    }),
  }
  local batPill = batteryPill(tokens, themeCfg)
  if batPill ~= nil then
    table.insert(leftFooter, batPill)
  end

  local rightFooter = {
    footerIconButton(tokens, themeCfg, {
      key = "btn-lock",
      glyph = "lock",
      tooltip = noctalia.tr("qs.lock_tooltip"),
      onClick = function()
        panel.close()
        System.sessionAction("lock")
      end,
    }),
    footerIconButton(tokens, themeCfg, {
      key = "btn-notifs",
      glyph = "bell",
      tooltip = noctalia.tr("qs.notifications_tooltip"),
      onClick = function()
        noctalia.togglePanel("bergabruh/chromeos-shell:notifications")
      end,
    }),
    footerIconButton(tokens, themeCfg, {
      key = "btn-customizer",
      glyph = "palette",
      tooltip = noctalia.tr("qs.customizer_tooltip"),
      onClick = function()
        noctalia.togglePanel("bergabruh/chromeos-shell:customizer")
      end,
    }),
    footerIconButton(tokens, themeCfg, {
      key = "btn-settings",
      glyph = "settings",
      tooltip = noctalia.tr("qs.settings_tooltip"),
      onClick = function()
        panel.close()
        System.openSettings("appearance")
      end,
    }),
  }

  table.insert(sections, ui.row({
    key = "footer",
    align = "center",
    justify = "space_between",
  }, {
    ui.row({ gap = 8, align = "center" }, leftFooter),
    ui.row({ gap = 6, align = "center" }, rightFooter),
  }))

  panel.render(Theme.highlightFrame(tokens, themeCfg, {
    radius = bubbleRadius,
    padding = 0,
    gap = 10,
    flexGrow = false,
  }, sections))
end

local function mediaSignature()
  if noctalia.mediaPlayer == nil then
    return ""
  end
  local p = noctalia.mediaPlayer()
  if type(p) ~= "table" or p.status == "Stopped" then
    return ""
  end
  local sec = type(p.positionMs) == "number" and math.floor(p.positionMs / 1000) or 0
  return tostring(p.status) .. "|" .. tostring(p.title or "") .. "|" .. tostring(sec)
end

function onOpen()
  state.isOpen = true
  noctalia.state.set("chromeos_qs_open", true)
  hydrateFromSharedSnapshot()
  local cachedDisplays = System.getCachedBrightnessDisplays()
  if cachedDisplays ~= nil and #cachedDisplays > 0 then
    state.brightnessDisplays = cachedDisplays
    state.hasBrightness = true
    state.brightness = cachedDisplays[1].percent
  end
  refreshThemeCache()
  state.lastMediaSig = mediaSignature()
  panel.setWantsSecondTicks(state.lastMediaSig ~= "")
  render()
  refreshAll()
end

function onClose()
  for _, disp in ipairs(state.brightnessDisplays) do
    if disp._dirty then
      disp._dirty = false
      System.setDisplayBrightness(disp, disp.percent, true)
    end
  end
  state.isOpen = false
  panel.setWantsSecondTicks(false)
  noctalia.state.set("chromeos_qs_open", false)
end

function update()
  if not state.isOpen then
    return
  end
  local darkNow = noctalia.isDarkMode()
  local sigNow = mediaSignature()
  if sigNow == "" then
    panel.setWantsSecondTicks(false)
  end
  if darkNow ~= state.lastDark or sigNow ~= state.lastMediaSig then
    state.lastMediaSig = sigNow
    render()
  end
end

function onIpc(event)
  if event == "refresh" then
    refreshThemeCache()
    refreshAll()
  end
end
