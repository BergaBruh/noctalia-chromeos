--!nonstrict
-- ChromeOS Shelf Status Area + asymmetric Date/Status pills bar widget.
-- Implements ChromeOS GM3 Status Area: circular 32x32 unread/DND badge,
-- asymmetric Date pill (16px left / 4px right, toggles Noctalia Calendar/Clock),
-- and paired asymmetric Status pill (4px left / 16px right, HH:MM + Wi-Fi + BT + Battery,
-- lighting up in systemPrimaryContainer when Quick Settings is open).

local Theme = require("./lib/theme.luau")
local System = require("./lib/system.luau")

local state = {
  wifiOn = true,
  wifiSsid = "",
  ethOn = false,
  ethName = "",
  btOn = false,
  dndOn = false,
  battery = nil,
  unreadCount = 0,
  qsOpen = noctalia.state.get("chromeos_qs_open") == true,
  notifOpen = noctalia.state.get("chromeos_notif_open") == true,
  tickCount = 0,
}

local renderWidget -- forward declaration

local function batteryGlyph(bat)
  if bat == nil then
    return nil
  end
  if bat.charging then
    return "battery-charging"
  end
  local pct = bat.percent or 0
  if pct >= 85 then
    return "battery-4"
  elseif pct >= 60 then
    return "battery-3"
  elseif pct >= 35 then
    return "battery-2"
  elseif pct >= 15 then
    return "battery-1"
  end
  return "battery"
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

local function refreshStatusAsync()
  local pending = 5
  local function done()
    pending -= 1
    if pending == 0 then
      publishSnapshot()
      renderWidget()
    end
  end
  System.getWifi(function(on, ssid)
    state.wifiOn = on
    state.wifiSsid = ssid or ""
    done()
  end)
  System.getEthernet(function(on, name)
    state.ethOn = on
    state.ethName = name or ""
    done()
  end)
  System.getBluetooth(function(on)
    state.btOn = on
    done()
  end)
  System.getDnd(function(on)
    state.dndOn = on
    done()
  end)
  System.getBattery(function(bat)
    state.battery = bat
    done()
  end)
end

-- Renders a true ChromeOS asymmetric horizontal pill (e.g. leftR=16, rightR=4 or leftR=4, rightR=16)
-- using API 52 clip + translateX with zero overlap and zero alpha seam:
--   [leftCap: width=leftR, clipped left half of 2*leftR rounded box]
--   [body:    radius=0 flat fill containing content + side inset spacers]
--   [rightCap: width=rightR, clipped right half of 2*rightR rounded box shifted by -rightR]
local function asymmetricPill(opts, contentChildren)
  local height = opts.height or 32
  local leftR = math.max(0, math.min(math.floor(height / 2), opts.leftR or 16))
  local rightR = math.max(0, math.min(math.floor(height / 2), opts.rightR or 16))
  local fill = opts.fill

  if leftR == rightR then
    return ui.row({
      key = opts.key,
      height = height,
      paddingH = 12,
      gap = opts.gap or 7,
      align = "center",
      justify = "center",
      fill = fill,
      radius = leftR,
      tooltip = opts.tooltip,
      onClick = opts.onClick,
    }, contentChildren)
  end

  local pieces = {}

  if leftR > 0 then
    table.insert(pieces, ui.row({
      key = opts.key .. "-lcap",
      width = leftR,
      height = height,
      clip = true,
      align = "center",
    }, {
      ui.box({
        width = leftR * 2,
        height = height,
        radius = leftR,
        fill = fill,
      }),
    }))
  end

  local bodyChildren = {}
  local extraLeft = math.max(0, 12 - leftR)
  local extraRight = math.max(0, 12 - rightR)
  if extraLeft > 0 then
    table.insert(bodyChildren, ui.box({ width = extraLeft, height = 1 }))
  end
  table.insert(bodyChildren, ui.row({
    gap = opts.gap or 7,
    align = "center",
    justify = "center",
  }, contentChildren))
  if extraRight > 0 then
    table.insert(bodyChildren, ui.box({ width = extraRight, height = 1 }))
  end

  table.insert(pieces, ui.row({
    key = opts.key .. "-body",
    height = height,
    gap = 0,
    align = "center",
    justify = "center",
    fill = fill,
  }, bodyChildren))

  if rightR > 0 then
    table.insert(pieces, ui.row({
      key = opts.key .. "-rcap",
      width = rightR,
      height = height,
      clip = true,
      align = "center",
    }, {
      ui.box({
        width = rightR * 2,
        height = height,
        radius = rightR,
        fill = fill,
        translateX = -rightR,
      }),
    }))
  end

  return ui.row({
    key = opts.key,
    height = height,
    gap = 0,
    align = "center",
    tooltip = opts.tooltip,
    onClick = opts.onClick,
  }, pieces)
end

renderWidget = function()
  local themeCfg = Theme.loadThemeConfig()
  local tokens = Theme.resolveTokens(nil)
  local showDate = noctalia.getConfig("show_date_pill") ~= false
  if type(themeCfg.shelf) == "table" and themeCfg.shelf.showDatePill == false then
    showDate = false
  end

  local outerR = Theme.effectiveRadius(16, themeCfg)
  local innerR = outerR == 0 and 0 or math.max(4, Theme.effectiveRadius(4, themeCfg))
  local pillFill = tokens.effectiveCardBg or tokens.systemOnBase
  local fg = tokens.onSurface
  local isVertical = barWidget.isVertical()

  local timeText = noctalia.formatTime("%H:%M")
  local dateText = noctalia.formatTime("%b %e"):gsub("%s+", " ")

  local rootChildren = {}

  -- Circular 32x32 notification / unread / DND button (always visible left of Date pill):
  -- - DND active: muted bell-off (accent when panel open)
  -- - Unread > 0: ChromeOS accent circle with bold unread count (1..99)
  -- - Unread == 0: subtle bell pill (accent when panel open) so Notification Center stays 1-click away
  local showAccentBadge = state.notifOpen or (state.unreadCount > 0 and not state.dndOn)
  local badgeFill = showAccentBadge and tokens.systemPrimaryContainer or pillFill
  local badgeFg = showAccentBadge and tokens.systemOnPrimaryContainer or tokens.onSurfaceVariant
  local notifChildren = {}
  if state.dndOn then
    table.insert(notifChildren, ui.glyph({
      name = "bell-off",
      size = 16,
      color = badgeFg,
    }))
  elseif state.unreadCount > 0 then
    table.insert(notifChildren, ui.label({
      text = tostring(math.min(99, state.unreadCount)),
      fontSize = 12,
      fontWeight = "bold",
      color = badgeFg,
    }))
  else
    table.insert(notifChildren, ui.glyph({
      name = "bell",
      size = 16,
      color = badgeFg,
    }))
  end

  table.insert(rootChildren, ui.row({
    key = "notif-pill",
    width = 32,
    height = 32,
    align = "center",
    justify = "center",
    fill = badgeFill,
    radius = outerR,
    tooltip = noctalia.tr("shelf.tooltip.notifications"),
    onClick = function()
      noctalia.togglePanel("bergabruh/chromeos-shell:notifications")
    end,
  }, notifChildren))

  -- Paired asymmetric Date (16px/4px) + Status (4px/16px) pills with 2px ChromeOS seam
  local pairedChildren = {}

  if showDate and not isVertical then
    table.insert(pairedChildren, asymmetricPill({
      key = "date-pill",
      height = 32,
      leftR = outerR,
      rightR = innerR,
      fill = pillFill,
      tooltip = noctalia.tr("shelf.tooltip.calendar"),
      onClick = function()
        System.toggleControlCenterTab("calendar")
      end,
    }, {
      ui.label({
        text = dateText,
        fontSize = 13,
        fontWeight = "medium",
        color = fg,
      }),
    }))
  end

  local statusActive = state.qsOpen == true
  local statusFill = statusActive and tokens.systemPrimaryContainer or pillFill
  local statusFg = statusActive and tokens.systemOnPrimaryContainer or fg
  local statusMuted = statusActive and tokens.systemOnPrimaryContainer or tokens.onSurfaceVariant

  local statusItems = {}
  table.insert(statusItems, ui.label({
    key = "clock",
    text = timeText,
    fontSize = 13,
    fontWeight = "medium",
    color = statusFg,
  }))

  local netActive = state.ethOn or state.wifiOn
  local netGlyph = state.ethOn and "network" or (state.wifiOn and "wifi" or "wifi-off")
  table.insert(statusItems, ui.glyph({
    key = "wifi",
    name = netGlyph,
    size = 18,
    color = netActive and statusFg or statusMuted,
  }))

  table.insert(statusItems, ui.glyph({
    key = "bt",
    name = state.btOn and "bluetooth" or "bluetooth-off",
    size = 18,
    color = state.btOn and statusFg or statusMuted,
  }))

  local batIcon = batteryGlyph(state.battery)
  if batIcon ~= nil and state.battery ~= nil then
    local batColor = statusFg
    if not statusActive then
      if state.battery.percent <= 15 and not state.battery.charging then
        batColor = tokens.error
      elseif state.battery.charging then
        batColor = tokens.success
      end
    end
    table.insert(statusItems, ui.glyph({
      key = "bat-icon",
      name = batIcon,
      size = 20,
      color = batColor,
    }))
  end

  if isVertical then
    table.insert(pairedChildren, ui.column({
      key = "status-pill",
      paddingH = 6,
      paddingV = 8,
      gap = 7,
      align = "center",
      justify = "center",
      fill = statusFill,
      radius = outerR,
      tooltip = noctalia.tr("shelf.tooltip.quick_settings"),
      onClick = function()
        noctalia.togglePanel("bergabruh/chromeos-shell:quick-settings")
      end,
    }, statusItems))
  else
    table.insert(pairedChildren, asymmetricPill({
      key = "status-pill",
      height = 32,
      leftR = showDate and innerR or outerR,
      rightR = outerR,
      gap = 7,
      fill = statusFill,
      tooltip = noctalia.tr("shelf.tooltip.quick_settings"),
      onClick = function()
        noctalia.togglePanel("bergabruh/chromeos-shell:quick-settings")
      end,
    }, statusItems))
  end

  local pairContainer = isVertical and ui.column or ui.row
  table.insert(rootChildren, pairContainer({
    key = "paired-status-area",
    gap = 2,
    align = "center",
  }, pairedChildren))

  local outer = isVertical and ui.column or ui.row
  barWidget.render(outer({
    gap = 4,
    align = "center",
  }, rootChildren))
end

-- Live accent sync when Quick Settings or Notification Center opens/closes
noctalia.state.watch("chromeos_qs_open", function(val)
  state.qsOpen = val == true
  renderWidget()
end)

noctalia.state.watch("chromeos_sys_snapshot", function(snap)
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
  renderWidget()
end)

noctalia.state.watch("chromeos_notif_open", function(val)
  state.notifOpen = val == true
  renderWidget()
end)

noctalia.state.watch("chromeos_notif_rev", function()
  local _, unread = System.readNotificationHistory()
  state.unreadCount = unread
  renderWidget()
end)

function update()
  noctalia.setUpdateInterval(2000)
  state.tickCount += 1
  local _, unread = System.readNotificationHistory()
  state.unreadCount = unread
  if state.tickCount == 1 or (state.tickCount % 3 == 0) then
    refreshStatusAsync()
  end
  renderWidget()
end

function onClick()
  noctalia.togglePanel("bergabruh/chromeos-shell:quick-settings")
end

function onRightClick()
  noctalia.togglePanel("bergabruh/chromeos-shell:customizer")
end

function onIpc(event)
  if event == "refresh" then
    refreshStatusAsync()
    renderWidget()
  elseif event == "toggle-qs" then
    noctalia.togglePanel("bergabruh/chromeos-shell:quick-settings")
  elseif event == "toggle-customizer" then
    noctalia.togglePanel("bergabruh/chromeos-shell:customizer")
  end
end
