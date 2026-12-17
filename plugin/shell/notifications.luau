--!nonstrict
-- ChromeOS Notification Center Bubble (NotificationCenterBubble).
-- 412x440 glass bubble with ChromeOS 16px outer / 4px inner asymmetric stacked cards
-- (2px stack seam, API 52 clip + translateY), UTF-8-safe single-line title & 2-line
-- body clamping, elevated card contrast, persistent Clear All + dismiss 'x',
-- and instant live D-Bus sync.

local Theme = require("./lib/theme.luau")
local System = require("./lib/system.luau")

local state = {
  items = {},
  dndOn = false,
  isOpen = false,
  iconCache = {},
}

local render -- forward declaration

local function resolveAppIcon(desktopEntry, appIcon)
  local candidates = {}
  if type(desktopEntry) == "string" and desktopEntry ~= "" then
    table.insert(candidates, desktopEntry)
  end
  if type(appIcon) == "string" and appIcon ~= "" and appIcon ~= desktopEntry then
    table.insert(candidates, appIcon)
  end
  for _, key in ipairs(candidates) do
    if key:sub(1, 1) == "/" then
      if noctalia.fileExists(key) then
        return key
      end
    else
      if state.iconCache[key] == nil then
        state.iconCache[key] = noctalia.appIconPath(key, 24) or false
      end
      if state.iconCache[key] then
        return state.iconCache[key]
      end
    end
  end
  return nil
end

-- Flattens embedded newlines (preventing Pango's per-paragraph maxLines overflow on
-- multi-paragraph alerts) and truncates cleanly on UTF-8 codepoint boundaries.
local function clampText(raw, maxChars)
  if type(raw) ~= "string" or raw == "" then
    return ""
  end
  local flat = raw:gsub("\r\n", " "):gsub("[\r\n\t]+", " "):gsub("%s%s+", " ")
  flat = noctalia.string.trim(flat)
  if flat == "" or maxChars <= 0 then
    return flat
  end

  local count = 0
  local byteLen = #flat
  local cutPos = nil
  local i = 1
  while i <= byteLen do
    local b = string.byte(flat, i)
    local step = 1
    if b >= 0xF0 then
      step = 4
    elseif b >= 0xE0 then
      step = 3
    elseif b >= 0xC0 then
      step = 2
    end
    count += 1
    if count == maxChars then
      cutPos = math.min(byteLen, i + step - 1)
    elseif count > maxChars then
      break
    end
    i += step
  end

  if count <= maxChars or cutPos == nil then
    return flat
  end
  local prefix = noctalia.string.trim(flat:sub(1, cutPos))
  return prefix .. "…"
end

local function formatRelativeTime(receivedMs)
  if type(receivedMs) ~= "number" or receivedMs <= 0 then
    return ""
  end
  local nowMs = noctalia.nowMs()
  local diffSec = math.max(0, math.floor((nowMs - receivedMs) / 1000))
  if diffSec < 60 then
    return noctalia.tr("notif.just_now")
  elseif diffSec < 3600 then
    return tostring(math.floor(diffSec / 60)) .. "m"
  elseif diffSec < 86400 then
    return tostring(math.floor(diffSec / 3600)) .. "h"
  end
  return tostring(math.floor(diffSec / 86400)) .. "d"
end

local function visibleItems()
  local out = {}
  local limit = math.min(#state.items, 30)
  for i = 1, limit do
    table.insert(out, state.items[i])
  end
  return out
end

local function maxReceivedMsInState()
  local maxMs = 0
  for _, item in ipairs(state.items) do
    if type(item.receivedMs) == "number" and item.receivedMs > maxMs then
      maxMs = item.receivedMs
    end
  end
  return maxMs
end

local function avatarColorFor(tokens, item, idx)
  if item.urgency == "critical" then
    return tokens.systemErrorContainer, tokens.systemOnErrorContainer
  end
  local palette = {
    { tokens.systemPrimaryContainer, tokens.systemOnPrimaryContainer },
    { tokens.successContainer, tokens.onSuccessContainer },
    { tokens.systemWarningContainer, tokens.systemOnWarningContainer },
    { tokens.primaryContainer, tokens.onPrimaryContainer },
  }
  local pick = palette[((idx - 1) % #palette) + 1]
  return pick[1], pick[2]
end

-- Renders a ChromeOS stacked notification card with independent topR / bottomR
-- (16px outer / 4px inner) using API 52 clip + translateY with zero overlap or alpha seam.
local function asymmetricCard(opts, contentChildren)
  local topR = math.max(0, opts.topR or 16)
  local bottomR = math.max(0, opts.bottomR or 16)
  local fill = opts.fill
  local gap = opts.gap or 3

  if topR == bottomR then
    return ui.column({
      key = opts.key,
      paddingH = 14,
      paddingV = 11,
      gap = gap,
      fill = fill,
      radius = topR,
      align = "stretch",
    }, contentChildren)
  end

  local pieces = {}

  if topR > 0 then
    table.insert(pieces, ui.column({
      key = opts.key .. "-tcap",
      height = topR,
      clip = true,
      align = "stretch",
    }, {
      ui.box({
        height = topR * 2,
        radius = topR,
        fill = fill,
      }),
    }))
  end

  local bodyChildren = {}
  local topExtra = math.max(0, 11 - topR - gap)
  local bottomExtra = math.max(0, 11 - bottomR - gap)
  if topExtra > 0 then
    table.insert(bodyChildren, ui.box({ height = topExtra }))
  end
  for _, child in ipairs(contentChildren) do
    table.insert(bodyChildren, child)
  end
  if bottomExtra > 0 then
    table.insert(bodyChildren, ui.box({ height = bottomExtra }))
  end

  table.insert(pieces, ui.column({
    key = opts.key .. "-body",
    paddingH = 14,
    gap = gap,
    fill = fill,
    align = "stretch",
  }, bodyChildren))

  if bottomR > 0 then
    table.insert(pieces, ui.column({
      key = opts.key .. "-bcap",
      height = bottomR,
      clip = true,
      align = "stretch",
    }, {
      ui.box({
        height = bottomR * 2,
        radius = bottomR,
        fill = fill,
        translateY = -bottomR,
      }),
    }))
  end

  return ui.column({
    key = opts.key,
    gap = 0,
    align = "stretch",
  }, pieces)
end

local function resolveCardFill(tokens, themeCfg)
  local mat = type(themeCfg.material) == "table" and themeCfg.material or {}
  local blurOn = mat.blurEnabled ~= false
  local surfaceAlpha = tonumber(mat.surfaceOpacity) or 0.90
  local baseOpaque = tokens.systemOnBaseOpaque or tokens.surface3 or (tokens.isDark and "#3b404c" or "#eff0fa")
  if not blurOn or surfaceAlpha >= 0.999 then
    return baseOpaque
  end
  return Theme.withAlpha(baseOpaque, tokens.isDark and 0.82 or 0.92)
end

local function renderNotificationCard(tokens, themeCfg, cardFill, item, idx, total)
  local outerR = Theme.effectiveRadius(
    (type(themeCfg.geometry) == "table" and tonumber(themeCfg.geometry.cardRadius)) or 16,
    themeCfg
  )
  local stackedInnerBase = (type(themeCfg.geometry) == "table" and tonumber(themeCfg.geometry.stackedInnerRadius)) or 4
  local innerR = outerR == 0 and 0 or math.max(4, Theme.effectiveRadius(stackedInnerBase, themeCfg))

  local topR = (idx == 1) and outerR or innerR
  local bottomR = (idx == total) and outerR or innerR

  local relTime = formatRelativeTime(item.receivedMs)
  local iconPath = resolveAppIcon(item.desktopEntry, item.appIcon)

  local leadingIcon
  if iconPath ~= nil then
    leadingIcon = ui.image({
      path = iconPath,
      width = 18,
      height = 18,
      radius = 9,
      fit = "cover",
    })
  else
    local bg, fg = avatarColorFor(tokens, item, idx)
    local initial = item.appName:sub(1, 1):upper()
    if initial == "" then
      initial = "N"
    end
    leadingIcon = ui.row({
      width = 18,
      height = 18,
      radius = 9,
      fill = bg,
      align = "center",
      justify = "center",
    }, {
      ui.label({
        text = initial,
        fontSize = 10,
        fontWeight = "bold",
        color = fg,
      }),
    })
  end

  local headerLeft = {
    leadingIcon,
    ui.label({
      text = clampText(item.appName, 26),
      fontSize = 12,
      fontWeight = "medium",
      color = tokens.primary,
      maxLines = 1,
    }),
  }
  if relTime ~= "" then
    table.insert(headerLeft, ui.label({
      text = "· " .. relTime,
      fontSize = 11,
      fontWeight = "normal",
      color = tokens.onSurfaceVariant,
      maxLines = 1,
    }))
  end

  local itemId = item.id
  local cardChildren = {
    ui.row({ align = "center", gap = 6 }, {
      ui.row({ align = "center", gap = 6, flexGrow = 1 }, headerLeft),
      ui.button({
        key = "dismiss-" .. itemId,
        glyph = "x",
        glyphSize = 12,
        variant = "ghost",
        width = 22,
        height = 22,
        tooltip = noctalia.tr("notif.dismiss_tooltip"),
        onClick = function()
          System.dismissNotification(itemId)
          local updated = System.readNotificationHistory()
          state.items = updated
          if #updated == 0 then
            System.clearAllNotifications(maxReceivedMsInState())
          end
          render()
        end,
      }),
    }),
  }

  local summaryText = clampText(item.summary, 48)
  if summaryText ~= "" then
    table.insert(cardChildren, ui.label({
      text = summaryText,
      fontSize = 13,
      fontWeight = "medium",
      color = tokens.onSurface,
      maxLines = 1,
    }))
  end

  local bodyText = clampText(item.body, 96)
  if bodyText ~= "" then
    table.insert(cardChildren, ui.label({
      text = bodyText,
      fontSize = 12,
      fontWeight = "normal",
      color = tokens.onSurfaceVariant,
      maxLines = 2,
    }))
  end

  return asymmetricCard({
    key = "notif-" .. itemId,
    topR = topR,
    bottomR = bottomR,
    fill = cardFill,
    gap = 3,
  }, cardChildren)
end

local function refreshData()
  local items = System.readNotificationHistory()
  state.items = items
  System.getDnd(function(on)
    state.dndOn = on
    render()
  end)
  render()
end

render = function()
  local themeCfg = Theme.loadThemeConfig()
  local tokens = Theme.resolveTokens(nil)
  local bubbleRadius = (type(themeCfg.geometry) == "table" and tonumber(themeCfg.geometry.bubbleRadius)) or 24
  local cardRadius = Theme.effectiveRadius(
    (type(themeCfg.geometry) == "table" and tonumber(themeCfg.geometry.cardRadius)) or 16,
    themeCfg
  )
  local cardFill = resolveCardFill(tokens, themeCfg)

  local shown = visibleItems()
  local bodyNode
  if #shown == 0 then
    bodyNode = ui.column({
      key = "notif-empty",
      flexGrow = 1,
      paddingV = 36,
      paddingH = 16,
      gap = 8,
      align = "center",
      justify = "center",
      fill = cardFill,
      radius = cardRadius,
    }, {
      ui.glyph({
        name = state.dndOn and "bell-off" or "check",
        size = 28,
        color = tokens.onSurfaceVariant,
      }),
      ui.label({
        text = noctalia.tr("notif.empty_title"),
        fontSize = 14,
        fontWeight = "medium",
        color = tokens.onSurface,
      }),
      ui.label({
        text = noctalia.tr("notif.empty_body"),
        fontSize = 12,
        color = tokens.onSurfaceVariant,
        textAlign = "center",
      }),
    })
  else
    local cards = {}
    local total = #shown
    for idx, item in ipairs(shown) do
      table.insert(cards, renderNotificationCard(tokens, themeCfg, cardFill, item, idx, total))
    end
    bodyNode = ui.scroll({
      key = "notif-scroll",
      flexGrow = 1,
      gap = 2,
    }, cards)
  end

  -- ChromeOS StackedNotificationBar footer: muted count left, DND + ghost 'Clear all' right
  local footerSummary = tostring(#state.items) .. " " .. noctalia.tr("notif.count_suffix")
  local footer = ui.row({
    key = "notif-footer",
    height = 30,
    paddingH = 4,
    align = "center",
    justify = "space_between",
  }, {
    ui.label({
      text = footerSummary,
      fontSize = 12,
      fontWeight = "normal",
      color = tokens.onSurfaceVariant,
    }),
    ui.row({ gap = 6, align = "center" }, {
      ui.button({
        key = "btn-dnd-toggle",
        glyph = state.dndOn and "bell-off" or "bell",
        glyphSize = 15,
        variant = state.dndOn and "primary" or "ghost",
        width = 28,
        height = 28,
        tooltip = state.dndOn and noctalia.tr("notif.dnd_on") or noctalia.tr("notif.dnd_off"),
        onClick = function()
          state.dndOn = not state.dndOn
          System.toggleDnd()
          render()
        end,
      }),
      ui.button({
        key = "btn-clear-all",
        text = noctalia.tr("notif.clear_all"),
        fontSize = 13,
        variant = "ghost",
        controlSize = "sm",
        enabled = #state.items > 0,
        onClick = function()
          System.clearAllNotifications(maxReceivedMsInState())
          state.items = {}
          render()
        end,
      }),
    }),
  })

  panel.render(Theme.highlightFrame(tokens, themeCfg, {
    radius = bubbleRadius,
    padding = 0,
    gap = 8,
  }, {
    bodyNode,
    footer,
  }))
end

noctalia.state.watch("chromeos_notif_rev", function()
  if state.isOpen then
    state.items = System.readNotificationHistory()
    render()
  end
end)

function onOpen()
  state.isOpen = true
  noctalia.state.set("chromeos_notif_open", true)
  refreshData()
end

function onClose()
  state.isOpen = false
  noctalia.state.set("chromeos_notif_open", false)
end

function onIpc(event)
  if event == "refresh" then
    refreshData()
  end
end
