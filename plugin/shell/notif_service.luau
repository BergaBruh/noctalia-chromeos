--!nonstrict
-- Headless [[service]] daemon capturing live org.freedesktop.Notifications.Notify
-- D-Bus traffic into pluginDataDir()/live_notifications.json so shelf_status.luau
-- and notifications.luau stay live on Noctalia v5.6+ (where notification_history.enc
-- is encrypted and unreadable by plugins).

local System = require("./lib/system.luau")

local streamStarted = false
local seededActive = false
local seqCounter = 0

local function variantData(tbl, key)
  if type(tbl) ~= "table" then
    return nil
  end
  local entry = tbl[key]
  if type(entry) == "table" then
    return entry.data
  end
  return entry
end

local function isTransientHint(hints)
  local v = variantData(hints, "transient")
  return v == true or v == 1
end

local function handleBusctlLine(line)
  if type(line) ~= "string" or line == "" then
    return
  end
  -- Ignore non-JSON preamble or blank lines
  if line:sub(1, 1) ~= "{" then
    return
  end
  local msg = noctalia.json.decode(line)
  if type(msg) ~= "table" then
    return
  end
  if msg.type ~= "method_call" or msg.member ~= "Notify" then
    return
  end
  local payload = msg.payload
  if type(payload) ~= "table" or type(payload.data) ~= "table" then
    return
  end

  local data = payload.data
  local appName = type(data[1]) == "string" and data[1] or ""
  local replacesId = tonumber(data[2]) or 0
  local appIcon = type(data[3]) == "string" and data[3] or ""
  local summary = type(data[4]) == "string" and data[4] or ""
  local body = type(data[5]) == "string" and data[5] or ""
  local hints = type(data[7]) == "table" and data[7] or {}

  if isTransientHint(hints) then
    return
  end

  local desktopEntry = variantData(hints, "desktop-entry")
  if type(desktopEntry) ~= "string" then
    desktopEntry = ""
  end
  local urgency = variantData(hints, "urgency")
  local nowMs = noctalia.nowMs()
  seqCounter += 1
  local cookie = tonumber(msg.cookie) or seqCounter

  System.recordLiveNotification({
    id = "live-" .. tostring(nowMs) .. "-" .. tostring(cookie) .. "-" .. tostring(seqCounter),
    appName = appName,
    desktopEntry = desktopEntry,
    appIcon = appIcon,
    summary = summary,
    body = body,
    urgency = urgency,
    receivedMs = nowMs,
    replacesId = replacesId,
  })
end

-- Fallback streaming parser for systems without systemd's `busctl` (uses `dbus-monitor`).
local dmMsg = nil

local function unescapeDbusString(raw)
  local s = raw:gsub("\\n", "\n"):gsub("\\t", "\t"):gsub('\\"', '"'):gsub("\\\\", "\\")
  return s
end

local function flushDbusMonitorMsg()
  if dmMsg == nil then
    return
  end
  local cur = dmMsg
  dmMsg = nil
  if cur.transient then
    return
  end
  if (cur.summary or "") == "" and (cur.body or "") == "" then
    return
  end
  local nowMs = noctalia.nowMs()
  seqCounter += 1
  System.recordLiveNotification({
    id = "live-" .. tostring(nowMs) .. "-" .. tostring(seqCounter),
    appName = cur.appName or "",
    desktopEntry = cur.desktopEntry or "",
    appIcon = cur.appIcon or "",
    summary = cur.summary or "",
    body = cur.body or "",
    urgency = cur.urgency,
    receivedMs = nowMs,
    replacesId = cur.replacesId or 0,
  })
end

local function handleDbusMonitorLine(line)
  if type(line) ~= "string" then
    return
  end
  if line:find("^method call ") or line:find("^signal ") or line:find("^method return ") or line:find("^error ") then
    flushDbusMonitorMsg()
    if line:find("interface=org.freedesktop.Notifications; member=Notify", 1, true) then
      dmMsg = {
        argIdx = 0,
        inArray = 0,
        lastHintKey = nil,
        transient = false,
      }
    end
    return
  end

  if dmMsg == nil then
    return
  end

  local trimmed = noctalia.string.trim(line)
  if trimmed == "array [" then
    dmMsg.inArray += 1
    return
  elseif trimmed == "]" then
    dmMsg.inArray = math.max(0, dmMsg.inArray - 1)
    if dmMsg.inArray == 0 then
      dmMsg.lastHintKey = nil
    end
    return
  end

  if dmMsg.inArray == 0 then
    local strVal = trimmed:match('^string "(.*)"$')
    if strVal ~= nil then
      dmMsg.argIdx += 1
      local decoded = unescapeDbusString(strVal)
      if dmMsg.argIdx == 1 then
        dmMsg.appName = decoded
      elseif dmMsg.argIdx == 3 then
        dmMsg.appIcon = decoded
      elseif dmMsg.argIdx == 4 then
        dmMsg.summary = decoded
      elseif dmMsg.argIdx == 5 then
        dmMsg.body = decoded
      end
      return
    end
    local u32 = trimmed:match("^uint32 (%d+)$")
    if u32 ~= nil then
      dmMsg.argIdx += 1
      if dmMsg.argIdx == 2 then
        dmMsg.replacesId = tonumber(u32) or 0
      end
      return
    end
    if trimmed:match("^int32 %-?%d+$") then
      -- Final argument (expire_timeout) of Notify(susssasa{sv}i)
      flushDbusMonitorMsg()
      return
    end
  else
    -- Inside hints dict array
    local keyStr = trimmed:match('^string "(.*)"$')
    if keyStr ~= nil then
      dmMsg.lastHintKey = keyStr
      return
    end
    if dmMsg.lastHintKey == "desktop-entry" then
      local val = trimmed:match('^variant%s+string "(.*)"$')
      if val ~= nil then
        dmMsg.desktopEntry = unescapeDbusString(val)
        dmMsg.lastHintKey = nil
      end
    elseif dmMsg.lastHintKey == "urgency" then
      local b = trimmed:match("^variant%s+byte (%d+)$")
      if b ~= nil then
        dmMsg.urgency = tonumber(b)
        dmMsg.lastHintKey = nil
      end
    elseif dmMsg.lastHintKey == "transient" then
      local flag = trimmed:match("^variant%s+boolean (%a+)$")
      if flag ~= nil then
        dmMsg.transient = (flag == "true")
        dmMsg.lastHintKey = nil
      end
    end
  end
end

local function seedActiveNotifications()
  if not noctalia.commandExists("busctl") then
    return
  end
  noctalia.runAsync({
    "busctl", "--user", "--json=short", "call",
    "org.freedesktop.Notifications",
    "/org/freedesktop/Notifications",
    "org.freedesktop.Notifications",
    "GetNotifications",
  }, function(res)
    if res == nil or res.exitCode ~= 0 then
      return
    end
    local parsed = noctalia.json.decode(res.stdout or "")
    if type(parsed) ~= "table" or type(parsed.data) ~= "table" or type(parsed.data[1]) ~= "table" then
      return
    end
    local list = parsed.data[1]
    local nowMs = noctalia.nowMs()
    for idx, n in ipairs(list) do
      if type(n) == "table" then
        local dbusId = tonumber(variantData(n, "id")) or idx
        System.recordLiveNotification({
          id = "active-" .. tostring(dbusId),
          appName = tostring(variantData(n, "app_name") or ""),
          desktopEntry = tostring(variantData(n, "desktop_entry") or ""),
          appIcon = tostring(variantData(n, "icon") or ""),
          summary = tostring(variantData(n, "summary") or ""),
          body = tostring(variantData(n, "body") or ""),
          urgency = variantData(n, "urgency"),
          receivedMs = nowMs - (#list - idx),
          replacesId = dbusId,
        })
      end
    end
  end)
end

local function startWatcher()
  if streamStarted then
    return
  end
  if noctalia.commandExists("busctl") then
    local cmd = "exec busctl --user monitor --json=short --match \"type='method_call',interface='org.freedesktop.Notifications',member='Notify'\""
    streamStarted = noctalia.runStream(cmd, handleBusctlLine) == true
  elseif noctalia.commandExists("dbus-monitor") then
    local cmd = "exec dbus-monitor --session \"eavesdrop='true',type='method_call',interface='org.freedesktop.Notifications',member='Notify'\""
    streamStarted = noctalia.runStream(cmd, handleDbusMonitorLine) == true
  end
end

function update()
  noctalia.setUpdateInterval(60000)
  if not streamStarted then
    startWatcher()
  end
  if not seededActive then
    seededActive = true
    seedActiveNotifications()
  end
end

function onIpc(event)
  if event == "sync" then
    seedActiveNotifications()
    noctalia.state.set("chromeos_notif_rev", noctalia.nowMs())
  end
end
