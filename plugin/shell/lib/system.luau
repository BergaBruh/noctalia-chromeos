--!nonstrict
-- Safe async system & Noctalia IPC helpers for the ChromeOS Shell plugin.
-- Uses direct argv arrays in noctalia.runAsync() to avoid shell injection.

local Theme = require("./theme.luau")

local M = {}

local function trim(s)
  if type(s) ~= "string" then
    return ""
  end
  return noctalia.string.trim(s)
end

-- ── Repository / Engine CLI Discovery ────────────────────────────────────────

function M.resolveRepoPath()
  local configured = noctalia.getConfig("repo_path")
  if type(configured) == "string" and trim(configured) ~= "" then
    local expanded = noctalia.expandPath(trim(configured))
    if noctalia.fileExists(expanded .. "/engine/src/cli.ts") then
      return expanded
    end
  end

  local pdir = noctalia.pluginDir()
  if type(pdir) == "string" and pdir ~= "" then
    -- Handle .../noctalia-chromeos/plugin/shell -> ../..
    local candidate = pdir:gsub("/plugin/shell/?$", "")
    if candidate ~= pdir and noctalia.fileExists(candidate .. "/engine/src/cli.ts") then
      return candidate
    end
    local parentTwo = pdir .. "/../.."
    if noctalia.fileExists(parentTwo .. "/engine/src/cli.ts") then
      return parentTwo
    end
  end

  for _, fallback in ipairs({
    "~/Documents/noctalia-chromeos",
    "~/Projects/noctalia-chromeos",
    "~/noctalia-chromeos",
  }) do
    local expanded = noctalia.expandPath(fallback)
    if noctalia.fileExists(expanded .. "/engine/src/cli.ts") then
      return expanded
    end
  end

  return nil
end

function M.applyThemeViaEngine(themeCfg, onDone)
  local okSave, stagedPathOrErr = Theme.saveDraftThemeConfig(themeCfg)
  if not okSave then
    if onDone then
      onDone(false, stagedPathOrErr)
    end
    return
  end

  local repoPath = M.resolveRepoPath()
  if repoPath == nil then
    if onDone then
      onDone(false, noctalia.tr("customizer.cli_missing"))
    end
    return
  end

  local cliPath = repoPath .. "/engine/src/cli.ts"
  local argv = {
    "sh",
    "-c",
    "cli=$(realpath \"$1\" 2>/dev/null || printf '%s' \"$1\"); shift; exec node \"$cli\" \"$@\"",
    "noctalia-chromeos-apply",
    cliPath,
    "apply",
    stagedPathOrErr,
  }
  local nocConfig = noctalia.getenv("NOCTALIA_CONFIG_HOME")
  if nocConfig ~= nil and nocConfig ~= "" then
    table.insert(argv, "--config-home")
    table.insert(argv, noctalia.expandPath(nocConfig) .. "/noctalia")
  end

  noctalia.runAsync(argv, function(res)
    if res ~= nil and res.exitCode == 0 then
      if onDone then
        onDone(true, trim(res.stdout))
      end
    else
      local errMsg = (res and trim(res.stderr) ~= "" and trim(res.stderr))
        or (res and trim(res.stdout) ~= "" and trim(res.stdout))
        or "engine/src/cli.ts apply failed"
      if onDone then
        onDone(false, errMsg)
      end
    end
  end)
end

-- ── Audio (PipeWire / wpctl + noctalia msg, with >= 60ms slider throttle) ───

local SLIDER_THROTTLE_MS = 60
local _lastVolSendMs = 0
local _lastVolSent = -1
local _hasWpctl = noctalia.commandExists("wpctl")
local _hasBrightnessctl = noctalia.commandExists("brightnessctl")
local _lastBriSendMs = 0
local _lastBriSent = -1

function M.getVolume(cb)
  if not _hasWpctl then
    cb(50, false)
    return
  end
  noctalia.runAsync({ "wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@" }, function(res)
    if res == nil or res.exitCode ~= 0 then
      cb(50, false)
      return
    end
    local out = res.stdout or ""
    local num = tonumber(out:match("Volume:%s*([%d%.]+)"))
    local muted = out:find("MUTED", 1, true) ~= nil
    local pct = num ~= nil and math.floor(math.max(0, math.min(150, num * 100)) + 0.5) or 50
    cb(math.min(100, pct), muted)
  end)
end

local function dispatchVolume(clamped)
  _lastVolSendMs = noctalia.nowMs()
  _lastVolSent = clamped
  if _hasWpctl then
    -- Direct PipeWire write avoids spawning a noctalia IPC client + overlapping OSD during drag
    noctalia.runAsync({ "wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", string.format("%.2f", clamped / 100) })
  else
    noctalia.runAsync({ "noctalia", "msg", "volume-set", tostring(clamped) })
  end
end

function M.setVolume(percent, force)
  local clamped = math.floor(math.max(0, math.min(100, tonumber(percent) or 0)) + 0.5)
  if not force then
    if clamped == _lastVolSent then
      return
    end
    if (noctalia.nowMs() - _lastVolSendMs) < SLIDER_THROTTLE_MS then
      return
    end
  end
  dispatchVolume(clamped)
end

function M.toggleMute()
  noctalia.runAsync({ "noctalia", "msg", "volume-mute" })
end

-- ── Brightness (brightnessctl + noctalia msg, with >= 60ms slider throttle) ─

local function readSysfsBrightness(cb)
  noctalia.runAsync({
    "sh",
    "-c",
    "for d in /sys/class/backlight/*; do [ -r \"$d/brightness\" ] && [ -r \"$d/max_brightness\" ] && awk -v b=\"$(cat \"$d/brightness\")\" -v m=\"$(cat \"$d/max_brightness\")\" 'BEGIN { if (m > 0) printf \"%d\\n\", int((b * 100 / m) + 0.5) }' && break; done",
  }, function(res)
    if res == nil or res.exitCode ~= 0 then
      cb(80, false)
      return
    end
    local pct = tonumber(trim(res.stdout or ""))
    if pct ~= nil then
      cb(math.max(0, math.min(100, pct)), true)
    else
      cb(80, false)
    end
  end)
end

function M.getBrightness(cb)
  if not _hasBrightnessctl then
    readSysfsBrightness(cb)
    return
  end
  noctalia.runAsync({ "brightnessctl", "-m" }, function(res)
    if res == nil or res.exitCode ~= 0 then
      readSysfsBrightness(cb)
      return
    end
    local pctStr = (res.stdout or ""):match(",(%d+)%%,")
    local pct = tonumber(pctStr)
    if pct ~= nil then
      cb(math.max(0, math.min(100, pct)), true)
    else
      readSysfsBrightness(cb)
    end
  end)
end

local function dispatchBrightness(clamped)
  _lastBriSendMs = noctalia.nowMs()
  _lastBriSent = clamped
  if _hasBrightnessctl then
    noctalia.runAsync({ "brightnessctl", "-q", "set", tostring(clamped) .. "%" })
  else
    noctalia.runAsync({ "noctalia", "msg", "brightness-set", tostring(clamped) })
  end
end

function M.setBrightness(percent, force)
  local clamped = math.floor(math.max(1, math.min(100, tonumber(percent) or 50)) + 0.5)
  if not force then
    if clamped == _lastBriSent then
      return
    end
    if (noctalia.nowMs() - _lastBriSendMs) < SLIDER_THROTTLE_MS then
      return
    end
  end
  dispatchBrightness(clamped)
end

-- ── Wi-Fi (nmcli + noctalia msg) ─────────────────────────────────────────────

function M.getWifi(cb)
  if not noctalia.commandExists("nmcli") then
    noctalia.runAsync({ "noctalia", "msg", "wifi-status" }, function(res)
      local out = trim(res and res.stdout or ""):lower()
      local on = out:find("enabled", 1, true) ~= nil or out:find("on", 1, true) ~= nil or out:find("connected", 1, true) ~= nil
      cb(on, "")
    end)
    return
  end
  noctalia.runAsync({ "nmcli", "-t", "-f", "ACTIVE,SSID", "dev", "wifi" }, function(res)
    if res ~= nil and res.exitCode == 0 then
      for line in (res.stdout or ""):gmatch("[^\r\n]+") do
        local active, ssid = line:match("^([^:]+):(.*)$")
        if active == "yes" then
          cb(true, ssid or "")
          return
        end
      end
    end
    noctalia.runAsync({ "nmcli", "radio", "wifi" }, function(r2)
      local radioOn = trim(r2 and r2.stdout or ""):lower() == "enabled"
      cb(radioOn, "")
    end)
  end)
end

function M.toggleWifi()
  noctalia.runAsync({ "noctalia", "msg", "wifi-toggle" })
end

function M.getEthernet(cb)
  if not noctalia.commandExists("nmcli") then
    cb(false, "")
    return
  end
  noctalia.runAsync({ "nmcli", "-t", "-f", "TYPE,STATE,CONNECTION", "dev" }, function(res)
    if res ~= nil and res.exitCode == 0 then
      for line in (res.stdout or ""):gmatch("[^\r\n]+") do
        local devType, devState, conn = line:match("^([^:]+):([^:]+):(.*)$")
        if devType == "ethernet" and devState == "connected" then
          local name = trim(conn or "")
          if name == "--" then
            name = ""
          end
          cb(true, name)
          return
        end
      end
    end
    cb(false, "")
  end)
end

-- ── Bluetooth (noctalia msg + bluetoothctl) ──────────────────────────────────

function M.getBluetooth(cb)
  noctalia.runAsync({ "noctalia", "msg", "bluetooth-status" }, function(res)
    local out = trim(res and res.stdout or ""):lower()
    local powered = out:find("enabled", 1, true) ~= nil
      or out:find("powered", 1, true) ~= nil
      or out:find("on", 1, true) ~= nil
      or out == "true"
    if not powered or not noctalia.commandExists("bluetoothctl") then
      cb(powered, "")
      return
    end
    noctalia.runAsync({ "bluetoothctl", "devices", "Connected" }, function(r2)
      local firstName = ""
      if r2 ~= nil and r2.exitCode == 0 then
        local firstLine = (r2.stdout or ""):match("[^\r\n]+")
        if firstLine then
          firstName = firstLine:match("^Device%s+[%x:]+%s+(.+)$") or ""
        end
      end
      cb(powered, trim(firstName))
    end)
  end)
end

function M.toggleBluetooth()
  noctalia.runAsync({ "noctalia", "msg", "bluetooth-toggle" })
end

-- ── DND, Night Light, Caffeine, Power Profile, Theme Mode ────────────────────

function M.getDnd(cb)
  noctalia.runAsync({ "noctalia", "msg", "notification-dnd-status" }, function(res)
    local out = trim(res and res.stdout or ""):lower()
    local active = out == "on" or out == "true" or out == "enabled" or out:find("enabled", 1, true) ~= nil
    cb(active)
  end)
end

function M.toggleDnd()
  noctalia.runAsync({ "noctalia", "msg", "notification-dnd-toggle" })
end

function M.getNightLight()
  local enabled = noctalia.getSetting("nightlight.enabled")
  local forced = noctalia.getSetting("nightlight.force")
  return enabled == true or forced == true
end

function M.toggleNightLight()
  noctalia.runAsync({ "noctalia", "msg", "nightlight-force-toggle" })
end

function M.toggleCaffeine()
  noctalia.runAsync({ "noctalia", "msg", "caffeine-toggle" })
end

function M.cyclePowerProfile()
  noctalia.runAsync({ "noctalia", "msg", "power-cycle" })
end

function M.toggleThemeMode(cb)
  noctalia.runAsync({ "noctalia", "msg", "theme-mode-toggle" }, function(res)
    if cb ~= nil then
      cb(res)
    end
  end)
end

-- ── Battery (async sysfs read, zero subprocess overhead) ─────────────────────

function M.getBattery(cb)
  local supplies = noctalia.listDir("/sys/class/power_supply")
  if type(supplies) ~= "table" then
    cb(nil)
    return
  end
  local batName = nil
  for _, name in ipairs(supplies) do
    if name:match("^BAT") then
      batName = name
      break
    end
  end
  if batName == nil then
    cb(nil)
    return
  end
  local base = "/sys/class/power_supply/" .. batName
  noctalia.readFileAsync(base .. "/capacity", function(capRaw)
    local pct = tonumber(trim(capRaw or ""))
    if pct == nil then
      cb(nil)
      return
    end
    noctalia.readFileAsync(base .. "/status", function(statusRaw)
      local status = trim(statusRaw or "Unknown")
      cb({
        percent = math.max(0, math.min(100, math.floor(pct + 0.5))),
        status = status,
        charging = status == "Charging" or status == "Full",
      })
    end)
  end)
end

-- ── Live Notification Store + Legacy History Fallback ────────────────────────
-- Noctalia v5.6.0 encrypts notification_history.enc on disk and does not expose
-- notification history to Luau scripts. Our [[service]] (notif_service.luau)
-- listens to org.freedesktop.Notifications.Notify on the session bus and writes
-- captured notifications into pluginDataDir()/live_notifications.json, bumping
-- noctalia.state "chromeos_notif_rev" so shelf_status.luau and notifications.luau
-- update in real time.

local MAX_LIVE_NOTIFICATIONS = 60

local function notifStatePath()
  local dataDir = noctalia.pluginDataDir()
  if dataDir == nil or dataDir == "" then
    return nil
  end
  return dataDir .. "/notifications_state.json"
end

local function liveNotifsPath()
  local dataDir = noctalia.pluginDataDir()
  if dataDir == nil or dataDir == "" then
    return nil
  end
  return dataDir .. "/live_notifications.json"
end

function M.loadNotificationState()
  local path = notifStatePath()
  local fallback = { clearedBeforeMs = 0, dismissedIds = {} }
  if path == nil or not noctalia.fileExists(path) then
    return fallback
  end
  local raw = noctalia.readFile(path)
  if raw == nil or raw == "" then
    return fallback
  end
  local parsed = noctalia.json.decode(raw)
  if type(parsed) ~= "table" then
    return fallback
  end
  return {
    clearedBeforeMs = tonumber(parsed.clearedBeforeMs) or 0,
    dismissedIds = type(parsed.dismissedIds) == "table" and parsed.dismissedIds or {},
  }
end

local function saveNotificationState(st, bumpRev)
  local path = notifStatePath()
  if path == nil then
    return false
  end
  local encoded = noctalia.json.encode({
    clearedBeforeMs = tonumber(st.clearedBeforeMs) or 0,
    dismissedIds = type(st.dismissedIds) == "table" and st.dismissedIds or {},
  })
  if encoded == nil then
    return false
  end
  local ok = noctalia.writeFile(path, encoded .. "\n")
  if bumpRev ~= false then
    noctalia.state.set("chromeos_notif_rev", noctalia.nowMs())
  end
  return ok == true
end

function M.loadLiveNotifications()
  local path = liveNotifsPath()
  if path == nil or not noctalia.fileExists(path) then
    return {}
  end
  local raw = noctalia.readFile(path)
  if raw == nil or raw == "" then
    return {}
  end
  local parsed = noctalia.json.decode(raw)
  if type(parsed) ~= "table" then
    return {}
  end
  local out = {}
  for _, item in ipairs(parsed) do
    if type(item) == "table" and type(item.id) == "string" and item.id ~= "" then
      table.insert(out, item)
    end
  end
  return out
end

local function saveLiveNotifications(items, bumpRev)
  local path = liveNotifsPath()
  if path == nil then
    return false
  end
  local trimmed = {}
  local limit = math.min(#items, MAX_LIVE_NOTIFICATIONS)
  for i = 1, limit do
    table.insert(trimmed, items[i])
  end
  local encoded = noctalia.json.encode(trimmed)
  if encoded == nil then
    return false
  end
  local ok = noctalia.writeFile(path, encoded .. "\n")
  if bumpRev ~= false then
    noctalia.state.set("chromeos_notif_rev", noctalia.nowMs())
  end
  return ok == true
end

local function normalizeUrgency(val)
  if type(val) == "number" then
    if val == 0 then
      return "low"
    elseif val == 2 then
      return "critical"
    end
    return "normal"
  end
  if type(val) == "string" then
    local lower = val:lower()
    if lower == "low" or lower == "critical" or lower == "normal" then
      return lower
    end
  end
  return "normal"
end

function M.recordLiveNotification(entry)
  if type(entry) ~= "table" then
    return false
  end
  local summary = trim(entry.summary or "")
  local body = trim(entry.body or "")
  if summary == "" and body == "" then
    return false
  end

  local nowMs = noctalia.nowMs()
  local receivedMs = tonumber(entry.receivedMs) or nowMs
  local appName = trim(entry.appName or "")
  if appName == "" then
    appName = "System"
  end
  local desktopEntry = trim(entry.desktopEntry or "")
  local appIcon = trim(entry.appIcon or "")
  local replacesId = tonumber(entry.replacesId) or 0
  local urgency = normalizeUrgency(entry.urgency)
  local entryId = (type(entry.id) == "string" and entry.id ~= "")
    and entry.id
    or ("live-" .. tostring(receivedMs) .. "-" .. tostring(replacesId))

  local existing = M.loadLiveNotifications()
  local filtered = {}
  for _, prev in ipairs(existing) do
    local sameId = prev.id == entryId
    local replaced = replacesId > 0
      and tonumber(prev.replacesId) == replacesId
      and prev.appName == appName
    local sameRecentContent = prev.appName == appName
      and prev.summary == summary
      and prev.body == body
      and math.abs((tonumber(prev.receivedMs) or 0) - receivedMs) < 1500
    if not sameId and not replaced and not sameRecentContent then
      table.insert(filtered, prev)
    end
  end

  table.insert(filtered, 1, {
    id = entryId,
    appName = appName,
    desktopEntry = desktopEntry,
    appIcon = appIcon,
    summary = summary,
    body = body,
    urgency = urgency,
    receivedMs = receivedMs,
    replacesId = replacesId,
  })

  return saveLiveNotifications(filtered, true)
end

function M.readNotificationHistory()
  local nState = M.loadNotificationState()
  local clearedBeforeMs = nState.clearedBeforeMs or 0
  local dismissedIds = nState.dismissedIds or {}

  local list = {}
  local seenKeys = {}
  local unread = 0

  -- 1. Live notifications captured via session D-Bus (primary source on Noctalia v5.6+)
  local liveItems = M.loadLiveNotifications()
  for _, item in ipairs(liveItems) do
    local entryId = tostring(item.id)
    local receivedMs = tonumber(item.receivedMs) or 0
    local isCleared = clearedBeforeMs > 0 and receivedMs <= clearedBeforeMs
    local isDismissed = dismissedIds[entryId] == true
    if not isCleared and not isDismissed then
      seenKeys[entryId] = true
      unread += 1
      table.insert(list, {
        id = entryId,
        appName = (type(item.appName) == "string" and item.appName ~= "") and item.appName or "System",
        desktopEntry = type(item.desktopEntry) == "string" and item.desktopEntry or "",
        appIcon = type(item.appIcon) == "string" and item.appIcon or "",
        summary = type(item.summary) == "string" and item.summary or "",
        body = type(item.body) == "string" and item.body or "",
        urgency = normalizeUrgency(item.urgency),
        receivedMs = receivedMs,
        active = true,
        seen = false,
      })
    end
  end

  -- 2. Legacy plaintext notification_history.json fallback (filtered by clearedBeforeMs/dismissedIds)
  local legacyPath = Theme.stateDir() .. "/notification_history.json"
  if noctalia.fileExists(legacyPath) then
    local raw = noctalia.readFile(legacyPath)
    if raw ~= nil and raw ~= "" then
      local parsed = noctalia.json.decode(raw)
      if type(parsed) == "table" and type(parsed.entries) == "table" then
        for idx, entry in ipairs(parsed.entries) do
          if type(entry) == "table" and type(entry.notification) == "table" then
            local n = entry.notification
            local entryId = tostring(entry.event_serial or n.id or idx)
            local receivedMs = tonumber(n.received_wall_ms) or 0
            local isCleared = clearedBeforeMs > 0 and receivedMs <= clearedBeforeMs
            local isDismissed = dismissedIds[entryId] == true
            if not seenKeys[entryId] and not isCleared and not isDismissed then
              seenKeys[entryId] = true
              local isUnread = (entry.seen == false) or (entry.active == true)
              if isUnread then
                unread += 1
              end
              table.insert(list, {
                id = entryId,
                appName = (type(n.app_name) == "string" and n.app_name ~= "") and n.app_name or "System",
                desktopEntry = type(n.desktop_entry) == "string" and n.desktop_entry or "",
                appIcon = type(n.icon) == "string" and n.icon or "",
                summary = type(n.summary) == "string" and n.summary or "",
                body = type(n.body) == "string" and n.body or "",
                urgency = normalizeUrgency(n.urgency),
                receivedMs = receivedMs,
                active = entry.active == true,
                seen = entry.seen == true,
              })
            end
          end
        end
      end
    end
  end

  table.sort(list, function(a, b)
    return a.receivedMs > b.receivedMs
  end)

  return list, unread
end

function M.dismissNotification(entryId)
  if type(entryId) ~= "string" or entryId == "" then
    return
  end
  local liveItems = M.loadLiveNotifications()
  local nextLive = {}
  local removedLive = false
  for _, item in ipairs(liveItems) do
    if item.id == entryId then
      removedLive = true
    else
      table.insert(nextLive, item)
    end
  end
  if removedLive then
    saveLiveNotifications(nextLive, false)
  end

  local st = M.loadNotificationState()
  st.dismissedIds[entryId] = true
  saveNotificationState(st, true)
end

function M.clearAllNotifications(maxReceivedMs)
  local cutoff = math.max(noctalia.nowMs(), tonumber(maxReceivedMs) or 0)
  saveLiveNotifications({}, false)
  saveNotificationState({
    clearedBeforeMs = cutoff,
    dismissedIds = {},
  }, true)
  noctalia.runAsync({ "noctalia", "msg", "notification-clear-active" })
  noctalia.runAsync({ "noctalia", "msg", "notification-clear-history" })
end

-- ── Media, Session, Panels & Studio ──────────────────────────────────────────

function M.mediaAction(action)
  noctalia.runAsync({ "noctalia", "msg", "media", action })
end

function M.sessionAction(action)
  noctalia.runAsync({ "noctalia", "msg", "session", action })
end

function M.openControlCenterTab(tab)
  if tab ~= nil and tab ~= "" then
    noctalia.runAsync({ "noctalia", "msg", "panel-open", "control-center", tab })
  else
    noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center" })
  end
end

function M.toggleControlCenterTab(tab)
  if tab ~= nil and tab ~= "" then
    noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", tab })
  else
    noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center" })
  end
end

function M.openSettings(section)
  if section ~= nil and section ~= "" then
    noctalia.runAsync({ "noctalia", "msg", "settings-open", section })
  else
    noctalia.runAsync({ "noctalia", "msg", "settings-open" })
  end
end

function M.openVisualStudio()
  local repoPath = M.resolveRepoPath()
  local binPath = nil

  if repoPath ~= nil then
    local releaseBin = repoPath .. "/studio/target/release/noctalia-chromeos-studio"
    local debugBin = repoPath .. "/studio/target/debug/noctalia-chromeos-studio"
    if noctalia.fileExists(releaseBin) then
      binPath = releaseBin
    elseif noctalia.fileExists(debugBin) then
      binPath = debugBin
    end
  end

  if binPath == nil and noctalia.commandExists("noctalia-chromeos-studio") then
    binPath = "noctalia-chromeos-studio"
  end

  if binPath ~= nil then
    local argv = { binPath }
    local nocConfig = noctalia.getenv("NOCTALIA_CONFIG_HOME")
    if nocConfig ~= nil and nocConfig ~= "" then
      table.insert(argv, "--config-home")
      table.insert(argv, noctalia.expandPath(nocConfig) .. "/noctalia")
    end
    noctalia.runAsync(argv)
  end
end

return M
