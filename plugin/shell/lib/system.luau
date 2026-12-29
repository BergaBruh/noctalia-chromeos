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
local _hasDdcutil = noctalia.commandExists("ddcutil")
local _hasPython3 = noctalia.commandExists("python3")
local _hasBusctl = noctalia.commandExists("busctl")
local _hasGdbus = noctalia.commandExists("gdbus")
local _hasFlatpak = noctalia.commandExists("flatpak")
local _hasPacketBin = noctalia.commandExists("packet")
local _packetInstalledCache = nil
local _packetDbusProbedOnce = false
local _lastBriSendMs = 0
local _lastBriSent = -1
local _ddcDisplaysCache = nil
local _ddcCacheSig = nil
local _ddcSyncedOnce = false
local _ddcDetectWaiters = nil
local _ddcQueue = {}
local _ddcBusy = false
local _ddcPendingWrites = {}
local _ddcWriteQueued = {}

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
  local devices = noctalia.listDir("/sys/class/backlight")
  if type(devices) ~= "table" or #devices == 0 then
    cb(80, false)
    return
  end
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
    if res ~= nil and res.exitCode == 0 then
      local pctStr = (res.stdout or ""):match(",(%d+)%%,")
      local pct = tonumber(pctStr)
      if pct ~= nil then
        cb(math.max(0, math.min(100, pct)), true)
        return
      end
    end
    readSysfsBrightness(cb)
  end)
end

local DDC_RAW_GET_PY = [[
import fcntl, os, sys, time
bus = int(sys.argv[1])
fd = os.open(f"/dev/i2c-{bus}", os.O_RDWR)
try:
    fcntl.ioctl(fd, 0x0703, 0x37)
    p = bytes([0x51, 0x82, 0x01, 0x10])
    c = 0x6E
    for b in p:
        c ^= b
    os.write(fd, p + bytes([c]))
    time.sleep(0.04)
    r = os.read(fd, 12)
finally:
    os.close(fd)
if len(r) >= 10 and r[2] == 0x02 and r[3] == 0x00 and r[4] == 0x10:
    print(f"{(r[8] << 8) | r[9]} {(r[6] << 8) | r[7]}")
else:
    sys.exit(1)
]]

local DDC_RAW_SET_PY = [[
import fcntl, os, sys
bus, val = int(sys.argv[1]), int(sys.argv[2])
fd = os.open(f"/dev/i2c-{bus}", os.O_RDWR)
try:
    fcntl.ioctl(fd, 0x0703, 0x37)
    p = bytes([0x51, 0x84, 0x03, 0x10, (val >> 8) & 0xFF, val & 0xFF])
    c = 0x6E
    for b in p:
        c ^= b
    os.write(fd, p + bytes([c]))
finally:
    os.close(fd)
]]

local function drmConnectorSignature()
  local entries = noctalia.listDir("/sys/class/drm")
  if type(entries) ~= "table" then
    return ""
  end
  local connected = {}
  for _, name in ipairs(entries) do
    if name:match("^card%d+%-") then
      local st = trim(noctalia.readFile("/sys/class/drm/" .. name .. "/status") or "")
      if st == "connected" then
        table.insert(connected, name)
      end
    end
  end
  table.sort(connected)
  return table.concat(connected, ",")
end

local function ddcCachePath()
  local dir = noctalia.pluginDataDir()
  if type(dir) ~= "string" or dir == "" then
    return nil
  end
  return dir .. "/ddc-displays.json"
end

local function saveDdcCache(sig, displays)
  local path = ddcCachePath()
  if path == nil then
    return
  end
  local clean = {}
  for _, d in ipairs(displays) do
    table.insert(clean, {
      id = tostring(d.id),
      bus = d.bus ~= nil and tostring(d.bus) or nil,
      name = tostring(d.name or ("Monitor " .. tostring(d.id))),
      percent = math.floor(math.max(0, math.min(100, tonumber(d.percent) or 80)) + 0.5),
      maxVal = math.max(1, tonumber(d.maxVal) or 100),
      kind = "ddc",
    })
  end
  local encoded = noctalia.json.encode({ sig = sig, displays = clean }, false)
  if encoded ~= nil then
    noctalia.writeFile(path, encoded .. "\n")
  end
end

local function loadDdcCache(sig)
  local path = ddcCachePath()
  if path == nil then
    return nil
  end
  local raw = noctalia.readFile(path)
  if type(raw) ~= "string" or raw == "" then
    return nil
  end
  local parsed = noctalia.json.decode(raw)
  if type(parsed) ~= "table" or parsed.sig ~= sig or type(parsed.displays) ~= "table" then
    return nil
  end
  local out = {}
  for _, d in ipairs(parsed.displays) do
    if type(d) ~= "table" or type(d.bus) ~= "string" or not d.bus:match("^%d+$") then
      return nil
    end
    table.insert(out, {
      id = tostring(d.id or d.bus),
      bus = d.bus,
      name = tostring(d.name or ("Monitor " .. tostring(d.id or d.bus))),
      percent = math.floor(math.max(0, math.min(100, tonumber(d.percent) or 80)) + 0.5),
      maxVal = math.max(1, tonumber(d.maxVal) or 100),
      kind = "ddc",
    })
  end
  return out
end

local function cloneDisplays(list)
  local out = {}
  for _, d in ipairs(list) do
    table.insert(out, {
      id = d.id,
      bus = d.bus,
      name = d.name,
      percent = d.percent,
      maxVal = d.maxVal,
      kind = d.kind,
    })
  end
  return out
end

local function runNextDdc()
  if _ddcBusy then
    return
  end
  local job = table.remove(_ddcQueue, 1)
  if job == nil then
    return
  end
  _ddcBusy = true
  job(function()
    _ddcBusy = false
    runNextDdc()
  end)
end

local function enqueueDdc(job)
  table.insert(_ddcQueue, job)
  runNextDdc()
end

local function parseDdcDisplays(stdout)
  local displays = {}
  local current = nil
  for line in (stdout or ""):gmatch("[^\r\n]+") do
    local num = line:match("^Display%s+(%d+)")
    if num ~= nil then
      if current ~= nil then
        table.insert(displays, current)
      end
      current = { id = num, bus = nil, name = "Monitor " .. num, percent = 80, maxVal = 100, kind = "ddc" }
    elseif current ~= nil then
      local bus = line:match("I2C bus:%s*/dev/i2c%-(%d+)")
      if bus ~= nil then
        current.bus = bus
      end
      local model = line:match("^%s*Monitor:%s*[^:]+:([^:]+):")
      if model ~= nil and trim(model) ~= "" then
        current.name = trim(model)
      end
    end
  end
  if current ~= nil then
    table.insert(displays, current)
  end
  return displays
end

local function ddcReadBrightness(disp, done)
  local function fallbackDdcutil()
    if not _hasDdcutil then
      done()
      return
    end
    local argv
    if disp.bus ~= nil then
      argv = { "ddcutil", "--bus", disp.bus, "--skip-ddc-checks", "--sleep-multiplier", "0.1", "getvcp", "10", "--brief" }
    else
      argv = { "ddcutil", "--display", disp.id, "getvcp", "10", "--brief" }
    end
    noctalia.runAsync(argv, function(r2)
      if r2 ~= nil and r2.exitCode == 0 then
        local cur, maxVal = (r2.stdout or ""):match("VCP%s+10%s+C%s+(%d+)%s+(%d+)")
        local c = tonumber(cur)
        local m = tonumber(maxVal)
        if c ~= nil and m ~= nil and m > 0 then
          disp.maxVal = m
          disp.percent = math.floor(math.max(0, math.min(100, (c * 100) / m)) + 0.5)
        end
      end
      done()
    end)
  end

  if _hasPython3 and disp.bus ~= nil then
    noctalia.runAsync({ "python3", "-c", DDC_RAW_GET_PY, disp.bus }, function(res)
      if res ~= nil and res.exitCode == 0 then
        local cur, maxVal = (res.stdout or ""):match("(%d+)%s+(%d+)")
        local c = tonumber(cur)
        local m = tonumber(maxVal)
        if c ~= nil and m ~= nil and m > 0 then
          disp.maxVal = m
          disp.percent = math.floor(math.max(0, math.min(100, (c * 100) / m)) + 0.5)
          done()
          return
        end
      end
      fallbackDdcutil()
    end)
  else
    fallbackDdcutil()
  end
end

local function ddcWriteBrightness(disp, clampedPct, done)
  local maxVal = math.max(1, tonumber(disp.maxVal) or 100)
  local rawVal = math.floor(math.max(0, math.min(maxVal, (clampedPct * maxVal) / 100)) + 0.5)

  local function fallbackDdcutil()
    if not _hasDdcutil then
      done()
      return
    end
    local argv
    if disp.bus ~= nil then
      argv = { "ddcutil", "--bus", disp.bus, "--noverify", "--skip-ddc-checks", "--sleep-multiplier", "0.1", "setvcp", "10", tostring(rawVal) }
    else
      argv = { "ddcutil", "--display", disp.id, "setvcp", "10", tostring(rawVal), "--noverify" }
    end
    noctalia.runAsync(argv, function()
      done()
    end)
  end

  if _hasPython3 and disp.bus ~= nil then
    noctalia.runAsync({ "python3", "-c", DDC_RAW_SET_PY, disp.bus, tostring(rawVal) }, function(res)
      if res ~= nil and res.exitCode == 0 then
        done()
      else
        fallbackDdcutil()
      end
    end)
  else
    fallbackDdcutil()
  end
end

local function syncDisplaysSequentially(displays, sig, onComplete)
  local idx = 0
  local function nextOne()
    idx += 1
    local disp = displays[idx]
    if disp == nil then
      _ddcDisplaysCache = displays
      _ddcCacheSig = sig
      _ddcSyncedOnce = true
      saveDdcCache(sig, displays)
      onComplete(displays)
      return
    end
    enqueueDdc(function(release)
      ddcReadBrightness(disp, function()
        release()
        nextOne()
      end)
    end)
  end
  nextOne()
end

function M.getCachedBrightnessDisplays()
  local sig = drmConnectorSignature()
  if _ddcDisplaysCache ~= nil and _ddcCacheSig == sig then
    return cloneDisplays(_ddcDisplaysCache)
  end
  local saved = loadDdcCache(sig)
  if saved ~= nil then
    _ddcDisplaysCache = saved
    _ddcCacheSig = sig
    return cloneDisplays(saved)
  end
  return nil
end

local function readDdcDisplays(cb)
  if not _hasDdcutil and not _hasPython3 then
    cb({})
    return
  end
  local sig = drmConnectorSignature()

  -- Fast path: already synced in this session for the current monitor set -> ZERO I2C calls
  if _ddcDisplaysCache ~= nil and _ddcCacheSig == sig and _ddcSyncedOnce then
    cb(cloneDisplays(_ddcDisplaysCache))
    return
  end

  -- Coalesce concurrent callers while an initial detect/sync is already in flight
  if _ddcDetectWaiters ~= nil then
    table.insert(_ddcDetectWaiters, cb)
    return
  end
  _ddcDetectWaiters = { cb }

  local function finish(list)
    local waiters = _ddcDetectWaiters
    _ddcDetectWaiters = nil
    for _, w in ipairs(waiters) do
      w(cloneDisplays(list))
    end
  end

  -- Disk cache hit: skip ddcutil detect completely (never probes disconnected NVIDIA I2C buses)
  local saved = (_ddcDisplaysCache ~= nil and _ddcCacheSig == sig) and _ddcDisplaysCache or loadDdcCache(sig)
  if saved ~= nil then
    if #saved == 0 then
      _ddcDisplaysCache = {}
      _ddcCacheSig = sig
      _ddcSyncedOnce = true
      finish({})
      return
    end
    syncDisplaysSequentially(saved, sig, finish)
    return
  end

  -- Cold miss (first ever run or monitor plugged/unplugged): run ddcutil detect once
  if not _hasDdcutil then
    finish({})
    return
  end
  enqueueDdc(function(release)
    noctalia.runAsync({ "ddcutil", "detect", "--brief" }, function(res)
      release()
      if res == nil or res.exitCode ~= 0 then
        finish(_ddcDisplaysCache or {})
        return
      end
      local displays = parseDdcDisplays(res.stdout)
      if #displays == 0 then
        _ddcDisplaysCache = {}
        _ddcCacheSig = sig
        _ddcSyncedOnce = true
        saveDdcCache(sig, {})
        finish({})
        return
      end
      syncDisplaysSequentially(displays, sig, finish)
    end)
  end)
end

function M.getBrightnessDisplays(cb)
  M.getBrightness(function(pct, available)
    if available then
      cb({ { id = "backlight", name = "Display", percent = pct, kind = "backlight" } })
      return
    end
    readDdcDisplays(cb)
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

local function scheduleDdcWrite(key)
  if _ddcWriteQueued[key] then
    return
  end
  _ddcWriteQueued[key] = true
  enqueueDdc(function(release)
    _ddcWriteQueued[key] = nil
    local req = _ddcPendingWrites[key]
    _ddcPendingWrites[key] = nil
    if req == nil then
      release()
      return
    end
    ddcWriteBrightness(req.display, req.percent, function()
      release()
      if _ddcPendingWrites[key] ~= nil then
        scheduleDdcWrite(key)
      end
    end)
  end)
end

function M.setDisplayBrightness(display, percent, force)
  if display == nil or display.kind ~= "ddc" then
    M.setBrightness(percent, force)
    return
  end
  local clamped = math.floor(math.max(0, math.min(100, tonumber(percent) or 50)) + 0.5)
  local key = tostring(display.bus or display.id)
  if _ddcDisplaysCache ~= nil then
    for _, disp in ipairs(_ddcDisplaysCache) do
      if tostring(disp.bus or disp.id) == key then
        disp.percent = clamped
        break
      end
    end
    if _ddcCacheSig ~= nil then
      saveDdcCache(_ddcCacheSig, _ddcDisplaysCache)
    end
  end
  -- Never hammer I2C while the user is actively dragging; commit on release (force == true)
  if not force then
    return
  end
  _ddcPendingWrites[key] = { display = display, percent = clamped }
  scheduleDdcWrite(key)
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

-- ── Packet (Quick Share via io.github.nozwock.Packet D-Bus API) ──────────────

local PACKET_DETECT_PATHS = {
  "/var/lib/flatpak/exports/share/dbus-1/services/io.github.nozwock.Packet.Api.service",
  "/var/lib/flatpak/exports/share/applications/io.github.nozwock.Packet.desktop",
  "~/.local/share/flatpak/exports/share/dbus-1/services/io.github.nozwock.Packet.Api.service",
  "~/.local/share/flatpak/exports/share/applications/io.github.nozwock.Packet.desktop",
  "/usr/share/dbus-1/services/io.github.nozwock.Packet.Api.service",
  "/usr/local/share/dbus-1/services/io.github.nozwock.Packet.Api.service",
  "~/.local/share/dbus-1/services/io.github.nozwock.Packet.Api.service",
  "/usr/share/applications/io.github.nozwock.Packet.desktop",
  "/usr/local/share/applications/io.github.nozwock.Packet.desktop",
  "~/.local/share/applications/io.github.nozwock.Packet.desktop",
}

function M.isPacketInstalled(forceRecheck)
  if _packetInstalledCache ~= nil and not forceRecheck then
    return _packetInstalledCache
  end
  if _hasPacketBin then
    _packetInstalledCache = true
    return true
  end
  for _, rawPath in ipairs(PACKET_DETECT_PATHS) do
    local path = noctalia.expandPath(rawPath)
    if noctalia.fileExists(path) then
      _packetInstalledCache = true
      return true
    end
  end
  _packetInstalledCache = false
  return false
end

function M.getPacketStatus(cb)
  local installed = M.isPacketInstalled()
  if not installed and _packetDbusProbedOnce then
    cb({ available = false, running = false, visible = false, deviceName = "" })
    return
  end

  if _hasBusctl then
    _packetDbusProbedOnce = true
    noctalia.runAsync({
      "busctl",
      "--user",
      "--auto-start=no",
      "--json=short",
      "call",
      "io.github.nozwock.Packet.Api",
      "/io/github/nozwock/Packet",
      "org.freedesktop.DBus.Properties",
      "GetAll",
      "s",
      "io.github.nozwock.Packet1",
    }, function(res)
      if res ~= nil and res.exitCode == 0 then
        local parsed = noctalia.json.decode(res.stdout or "")
        local props = type(parsed) == "table" and type(parsed.data) == "table" and parsed.data[1] or nil
        if type(props) == "table" then
          local visible = type(props.DeviceVisibility) == "table" and props.DeviceVisibility.data == true
          local deviceName = (type(props.DeviceName) == "table" and type(props.DeviceName.data) == "string")
            and trim(props.DeviceName.data)
            or ""
          _packetInstalledCache = true
          cb({
            available = true,
            running = true,
            visible = visible,
            deviceName = deviceName,
          })
          return
        end
      end
      cb({
        available = installed,
        running = false,
        visible = false,
        deviceName = "",
      })
    end)
    return
  end

  if _hasGdbus then
    _packetDbusProbedOnce = true
    noctalia.runAsync({
      "gdbus",
      "call",
      "--session",
      "--dest",
      "org.freedesktop.DBus",
      "--object-path",
      "/org/freedesktop/DBus",
      "--method",
      "org.freedesktop.DBus.NameHasOwner",
      "io.github.nozwock.Packet.Api",
    }, function(ownerRes)
      local hasOwner = ownerRes ~= nil
        and ownerRes.exitCode == 0
        and (ownerRes.stdout or ""):find("true", 1, true) ~= nil
      if not hasOwner then
        cb({ available = installed, running = false, visible = false, deviceName = "" })
        return
      end
      noctalia.runAsync({
        "gdbus",
        "call",
        "--session",
        "--dest",
        "io.github.nozwock.Packet.Api",
        "--object-path",
        "/io/github/nozwock/Packet",
        "--method",
        "org.freedesktop.DBus.Properties.Get",
        "io.github.nozwock.Packet1",
        "DeviceVisibility",
      }, function(visRes)
        local visible = visRes ~= nil
          and visRes.exitCode == 0
          and (visRes.stdout or ""):find("true", 1, true) ~= nil
        _packetInstalledCache = true
        cb({ available = true, running = true, visible = visible, deviceName = "" })
      end)
    end)
    return
  end

  cb({ available = installed, running = false, visible = false, deviceName = "" })
end

function M.setPacketVisibility(visible, cb)
  local boolStr = visible and "true" or "false"
  if _hasBusctl then
    noctalia.runAsync({
      "busctl",
      "--user",
      "set-property",
      "io.github.nozwock.Packet.Api",
      "/io/github/nozwock/Packet",
      "io.github.nozwock.Packet1",
      "DeviceVisibility",
      "b",
      boolStr,
    }, function(res)
      if cb ~= nil then
        cb(res ~= nil and res.exitCode == 0)
      end
    end)
  elseif _hasGdbus then
    noctalia.runAsync({
      "gdbus",
      "call",
      "--session",
      "--dest",
      "io.github.nozwock.Packet.Api",
      "--object-path",
      "/io/github/nozwock/Packet",
      "--method",
      "org.freedesktop.DBus.Properties.Set",
      "io.github.nozwock.Packet1",
      "DeviceVisibility",
      "<" .. boolStr .. ">",
    }, function(res)
      if cb ~= nil then
        cb(res ~= nil and res.exitCode == 0)
      end
    end)
  elseif cb ~= nil then
    cb(false)
  end
end

function M.openPacket()
  if _hasBusctl then
    noctalia.runAsync({
      "busctl",
      "--user",
      "call",
      "io.github.nozwock.Packet",
      "/io/github/nozwock/Packet",
      "org.freedesktop.Application",
      "Activate",
      "a{sv}",
      "0",
    })
  elseif _hasGdbus then
    noctalia.runAsync({
      "gdbus",
      "call",
      "--session",
      "--dest",
      "io.github.nozwock.Packet",
      "--object-path",
      "/io/github/nozwock/Packet",
      "--method",
      "org.freedesktop.Application.Activate",
      "{}",
    })
  elseif _hasPacketBin then
    noctalia.runAsync({ "packet" })
  elseif _hasFlatpak then
    noctalia.runAsync({ "flatpak", "run", "io.github.nozwock.Packet" })
  end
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
