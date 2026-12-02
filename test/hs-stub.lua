-- A strict fake Hammerspoon for tests: anything a module touches that isn't modelled here is an
-- error, and the functions check their arguments the way the real ones need them. A forgiving
-- stub once hid a crash (hs.speech.new(nil)) that killed typing-nag on the real Mac.
--
--   local stub = dofile("test/hs-stub.lua")
--   local hs, sim = stub.new{ configdir = "/tmp/x" }   -- also sets the global hs
--   sim.advance(5)                                     -- runs due timers on a fake clock
--
-- os.time() and os.date() follow the fake clock, which starts on 2026-12-01 at 10:00 local time
-- (or at opts.start, a Unix time).
-- With settingsDir, hs.settings is stored as files the way test/install-test.sh's fake
-- `defaults` reads them: <dir>/<key> holds what `defaults read` prints, <dir>/.typed/<key> the
-- Lua value.
local M = {}

local realTime, realDate = os.time, os.date
local START = realTime({ year = 2026, month = 12, day = 1, hour = 10, min = 0, sec = 0 })

local function strict(name, t)
  return setmetatable(t, { __index = function(_, k)
    error(("hs stub: %s.%s isn't stubbed"):format(name, tostring(k)), 2)
  end })
end
local function want(cond, msg) if not cond then error("hs stub: " .. msg, 3) end end
local function isFn(f) return type(f) == "function" end
local function exists(p) local f = io.open(p); if f then f:close(); return true end return false end
local function isDir(p) return os.execute("test -d '" .. p:gsub("'", "'\\''") .. "'") == true end

-- Width and height of a PNG, from its header.
local function pngSize(path)
  local f = io.open(path, "rb"); if not f then return nil end
  local h = f:read(24); f:close()
  if not h or #h < 24 or h:sub(2, 4) ~= "PNG" then return nil end
  local function u32(i) local a, b, c, d = h:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end
  return u32(17), u32(21)
end

function M.new(opts)
  opts = opts or {}
  local sim = {
    clock = opts.start or START, timers = {}, alerts = {}, tasks = {}, executed = {}, menubars = {}, taps = {},
    hotkeys = {}, watchers = {}, reloads = 0, consoleOpened = 0, menuIcon = nil, autoLaunch = nil,
    ax = opts.ax ~= false, dialogAnswer = nil, dialogs = {}, frontApp = "com.apple.TextEdit",
    played = {}, settings = {}, printed = {}, urls = {}, dialogInfo = {}, posted = {}, noteWatchers = {},
  }

  -- ---------- clock ----------
  os.time = function(t) if t then return realTime(t) end return math.floor(sim.clock) end
  os.date = function(fmt, t) return realDate(fmt, t or math.floor(sim.clock)) end
  local function newTimer(delay, interval, fn)
    want(type(delay) == "number" and delay >= 0, "timer delay must be a number")
    want(isFn(fn), "timer needs a function")
    local t = { at = sim.clock + delay, interval = interval, fn = fn, on = true }
    local obj = strict("timer", {
      stop = function(self) t.on = false; return self end,
      start = function(self) t.on = true; t.at = sim.clock + (t.interval or delay); return self end,
      running = function() return t.on end,
    })
    sim.timers[#sim.timers + 1] = t
    return obj
  end
  function sim.advance(dt)
    local target = sim.clock + dt
    while true do
      local nxt
      for _, t in ipairs(sim.timers) do
        if t.on and t.at <= target and (not nxt or t.at < nxt.at) then nxt = t end
      end
      if not nxt then break end
      sim.clock = nxt.at
      if nxt.interval then nxt.at = nxt.at + nxt.interval else nxt.on = false end
      nxt.fn()
    end
    sim.clock = target
  end

  -- ---------- settings ----------
  local sdir = opts.settingsDir
  local function encode(v)
    if type(v) == "boolean" then return v and "1" or "0", "b:" .. (v and "1" or "0") end
    if type(v) == "number" then return tostring(v), "n:" .. tostring(v) end
    return tostring(v), "s:" .. tostring(v)
  end
  local function writeFile(p, s) local f = assert(io.open(p, "w")); f:write(s); f:close() end
  local function readFile(p) local f = io.open(p); if not f then return nil end local s = f:read("a"); f:close(); return s end
  local settings = strict("hs.settings", {
    get = function(k)
      want(type(k) == "string", "hs.settings.get needs a string key")
      if not sdir then return sim.settings[k] end
      local shown = readFile(sdir .. "/" .. k)
      if shown == nil then return nil end
      local typed = readFile(sdir .. "/.typed/" .. k)
      if not typed then return shown end
      local kind, v = typed:sub(1, 1), typed:sub(3)
      if kind == "b" then return v == "1" elseif kind == "n" then return tonumber(v) end
      return v
    end,
    set = function(k, v)
      want(type(k) == "string", "hs.settings.set needs a string key")
      want(v ~= nil, "hs.settings.set(k, nil): use hs.settings.clear")
      local t = type(v)
      want(t == "string" or t == "number" or t == "boolean", "hs.settings.set: unsupported value type " .. t)
      if not sdir then sim.settings[k] = v; return end
      local shown, typed = encode(v)
      os.execute("mkdir -p '" .. sdir .. "/.typed'")
      writeFile(sdir .. "/" .. k, shown); writeFile(sdir .. "/.typed/" .. k, typed)
    end,
    clear = function(k)
      want(type(k) == "string", "hs.settings.clear needs a string key")
      if not sdir then sim.settings[k] = nil; return true end
      os.remove(sdir .. "/" .. k); os.remove(sdir .. "/.typed/" .. k); return true
    end,
  })

  -- ---------- images, text, canvas ----------
  local function newImage(w, h, from)
    local img = { w = w, h = h, from = from, isTemplate = false, __image = true }
    return strict("hs.image object", setmetatable({
      size = function() return { w = img.w, h = img.h } end,
      setSize = function(self, s, absolute)
        want(type(s) == "table" and s.w and s.h, "image:setSize needs {w, h}")
        return newImage(s.w, s.h, from)
      end,
      template = function(self, state)
        if state == nil then return img.isTemplate end
        img.isTemplate = state; return self
      end,
      _info = function() return img end,
    }, nil))
  end
  local function isImage(x) return type(x) == "table" and rawget(x, "_info") ~= nil end
  local image = strict("hs.image", {
    imageFromPath = function(p)
      want(type(p) == "string", "imageFromPath needs a path")
      local w, h = pngSize(p)
      if not w then return nil end
      return newImage(w, h, p)
    end,
  })
  local styledtext = strict("hs.styledtext", {
    new = function(text, attrs)
      want(type(text) == "string", "styledtext.new needs a string")
      want(attrs == nil or type(attrs) == "table", "styledtext attributes must be a table")
      return { __styled = true, text = text }
    end,
    defaultFonts = { menuBar = { name = ".AppleSystemUIFont", size = 13 } },
  })
  local canvas = strict("hs.canvas", {
    new = function(frame)
      want(type(frame) == "table" and frame.w and frame.h, "canvas.new needs a frame")
      local c = { frame = frame, elements = {}, deleted = false }
      local obj = {
        minimumTextSize = function(_, i, st)
          want(type(i) == "number", "minimumTextSize needs an element index")
          local s = type(st) == "table" and st.text or tostring(st)
          return { w = 7 * utf8.len(s), h = 16 }
        end,
        frame = function(_, f) if f then c.frame = f end return c.frame end,
        imageFromCanvas = function()
          want(not c.deleted, "canvas used after delete")
          for i, e in ipairs(c.elements) do
            want(type(e) == "table" and e.type, "canvas element " .. i .. " needs a type")
            if e.type == "image" then want(isImage(e.image), "canvas image element needs an hs.image") end
          end
          local out = newImage(c.frame.w, c.frame.h, "canvas")
          out._info().elements = c.elements
          return out
        end,
        delete = function() c.deleted = true end,
      }
      return setmetatable({}, {
        __index = function(_, k)
          if type(k) == "number" then return c.elements[k] end
          if obj[k] then return obj[k] end
          error("hs stub: canvas:" .. tostring(k) .. " isn't stubbed", 2)
        end,
        __newindex = function(_, k, v)
          want(type(k) == "number", "canvas elements are set by index")
          c.elements[k] = v
        end,
        __len = function() return #c.elements end,
      })
    end,
  })

  -- ---------- menu bar ----------
  local ITEM_KEYS = { title = true, fn = true, checked = true, disabled = true, menu = true,
    image = true, tooltip = true, indent = true, state = true }
  local function checkItems(items, where)
    want(type(items) == "table", where .. ": a menu must be a table")
    for i, it in ipairs(items) do
      want(type(it) == "table", where .. ": item " .. i .. " isn't a table")
      for k in pairs(it) do want(ITEM_KEYS[k], where .. ": item '" .. tostring(it.title) .. "' has unknown key " .. tostring(k)) end
      want(type(it.title) == "string" or (type(it.title) == "table" and it.title.__styled), where .. ": item " .. i .. " needs a title")
      want(it.fn == nil or isFn(it.fn), where .. ": fn must be a function")
      want(it.image == nil or isImage(it.image), where .. ": image must be an hs.image")
      want(it.checked == nil or type(it.checked) == "boolean", where .. ": checked must be a boolean")
      want(it.disabled == nil or type(it.disabled) == "boolean", where .. ": disabled must be a boolean")
      if it.menu then checkItems(it.menu, where .. " ▸ " .. it.title) end
    end
    return items
  end
  sim.checkItems = checkItems
  local menubar = strict("hs.menubar", {
    new = function(inMenuBar, autosaveName)
      want(inMenuBar == nil or type(inMenuBar) == "boolean", "menubar.new: inMenuBar must be a boolean")
      want(autosaveName == nil or type(autosaveName) == "string", "menubar.new: autosaveName must be a string")
      local m = { autosaveName = autosaveName, deleted = false }
      sim.menubars[#sim.menubars + 1] = m
      local obj = strict("menubar object", {
        setIcon = function(self, img, template)
          want(not m.deleted, "menubar used after delete")
          want(img == nil or isImage(img), "setIcon needs an hs.image")
          m.icon, m.template = img, template; return self
        end,
        setTitle = function(self, t)
          want(not m.deleted, "menubar used after delete")
          want(t == nil or type(t) == "string", "setTitle needs a string")
          m.title = t; return self
        end,
        setTooltip = function(self, t) want(type(t) == "string", "setTooltip needs a string"); m.tooltip = t; return self end,
        setMenu = function(self, f)
          want(isFn(f) or type(f) == "table" or f == nil, "setMenu needs a function or a table")
          m.menu = f; return self
        end,
        delete = function() m.deleted = true end,
      })
      m.obj = obj
      return obj
    end,
  })
  -- Opens a menu bar item's menu the way a click does; returns the checked items.
  function sim.open(m)
    want(not m.deleted, "opened a deleted menu bar item")
    local items = type(m.menu) == "function" and m.menu() or m.menu
    return checkItems(items, m.autosaveName or "menu")
  end
  -- Finds an item by (part of) its title in a list of items, or a path of titles.
  function sim.find(items, ...)
    local found
    for _, part in ipairs({ ... }) do
      found = nil
      for _, it in ipairs(items or {}) do
        if type(it.title) == "string" and it.title:find(part, 1, true) then found = it; break end
      end
      if not found then return nil end
      items = found.menu
    end
    return found
  end
  function sim.live() local r = {}; for _, m in ipairs(sim.menubars) do if not m.deleted then r[#r + 1] = m end end; return r end

  -- ---------- keyboard ----------
  local eventtap = strict("hs.eventtap", {
    new = function(types, fn)
      want(type(types) == "table" and #types > 0, "eventtap.new needs event types")
      want(isFn(fn), "eventtap.new needs a function")
      local t = { fn = fn, on = false }
      sim.taps[#sim.taps + 1] = t
      return strict("eventtap object", {
        start = function(self) t.on = true; return self end,
        stop = function(self) t.on = false; return self end,
        isEnabled = function() return t.on end,
      })
    end,
    event = strict("hs.eventtap.event", {
      types = strict("event types", { keyDown = 10 }),
      properties = strict("event properties", { eventSourceUnixProcessID = 41 }),
    }),
  })
  -- Types text on the fake keyboard. o.pid ~= 0 means synthetic; o.flags, o.code for special keys.
  function sim.key(chars, o)
    o = o or {}
    local ev = strict("event", {
      getProperty = function(_, p) want(p == 41, "unknown event property"); return o.pid or 0 end,
      getFlags = function() return o.flags or {} end,
      getKeyCode = function() return o.code or 0 end,
      getCharacters = function(_, clean) return chars end,
    })
    for _, t in ipairs(sim.taps) do if t.on then t.fn(ev) end end
  end
  function sim.type(text, o)
    for _, cp in utf8.codes(text) do sim.key(utf8.char(cp), o); sim.advance((o and o.gap) or 0.1) end
  end
  local keycodes = strict("hs.keycodes", {
    map = strict("keycodes.map", { ["return"] = 36, padenter = 76, tab = 48, escape = 53, delete = 51, forwarddelete = 117 }),
  })
  local hotkey = strict("hs.hotkey", {
    new = function(mods, key, fn)
      want(type(mods) == "table", "hotkey.new needs a mods table")
      want(type(key) == "number" or type(key) == "string", "hotkey.new needs a key")
      want(isFn(fn), "hotkey.new needs a function")
      local h = { mods = mods, key = key, fn = fn, on = false }
      sim.hotkeys[#sim.hotkeys + 1] = h
      return strict("hotkey object", {
        enable = function(self) h.on = true; return self end,
        disable = function(self) h.on = false; return self end,
      })
    end,
  })

  -- ---------- everything else ----------
  local sound = strict("hs.sound", {
    getByFile = function(p)
      want(type(p) == "string", "getByFile needs a path")
      if not exists(p) then return nil end
      return strict("sound", {
        volume = function(self, v) want(type(v) == "number", "volume needs a number"); return self end,
        stop = function(self) return self end,
        play = function(self) sim.played[#sim.played + 1] = p; return self end,
      })
    end,
    getByName = function(n)
      want(type(n) == "string", "getByName needs a name")
      return strict("sound", {
        volume = function(self) return self end, stop = function(self) return self end,
        play = function(self) sim.played[#sim.played + 1] = n; return self end,
      })
    end,
    systemSounds = function() return { "Funk", "Glass", "Basso" } end,
  })
  local fs = strict("hs.fs", {
    attributes = function(p)
      want(type(p) == "string", "fs.attributes needs a path")
      if isDir(p) then return { mode = "directory" } end
      if exists(p) then return { mode = "file" } end
      return nil
    end,
    dir = function(p)
      want(isDir(p), "fs.dir: no such directory " .. tostring(p))
      local names = {}
      local h = io.popen("ls -a '" .. p:gsub("'", "'\\''") .. "'")
      for line in h:lines() do names[#names + 1] = line end
      h:close()
      local i = 0
      return function() i = i + 1; return names[i] end
    end,
  })
  local alert = strict("hs.alert", {
    show = function(msg, dur)
      want(type(msg) == "string", "alert.show needs a string")
      sim.alerts[#sim.alerts + 1] = msg
    end,
    closeAll = function() end,
  })
  local dialog = strict("hs.dialog", {
    blockAlert = function(msg, info, b1, b2)
      want(type(msg) == "string" and type(b1) == "string", "blockAlert needs a message and a button")
      sim.dialogs[#sim.dialogs + 1] = msg
      sim.dialogInfo[#sim.dialogInfo + 1] = info
      return sim.dialogAnswer or b1
    end,
  })
  local task = strict("hs.task", {
    new = function(path, cb, args)
      want(type(path) == "string" and path:sub(1, 1) == "/", "task.new needs an absolute path")
      want(cb == nil or isFn(cb), "task callback must be a function")
      want(args == nil or type(args) == "table", "task args must be a table")
      for _, a in ipairs(args or {}) do want(type(a) == "string", "task args must be strings") end
      local t = { path = path, args = args or {}, started = false, cb = cb }
      sim.tasks[#sim.tasks + 1] = t
      return strict("task object", {
        start = function(self) t.started = true; return self end,
        isRunning = function() return false end,
      })
    end,
  })
  local pathwatcher = strict("hs.pathwatcher", {
    new = function(p, fn)
      want(type(p) == "string" and isFn(fn), "pathwatcher.new needs a path and a function")
      local w = { path = p, fn = fn, on = false }
      sim.watchers[#sim.watchers + 1] = w
      return strict("pathwatcher", {
        start = function(self) w.on = true; return self end,
        stop = function(self) w.on = false; return self end,
      })
    end,
  })
  -- Distributed notifications: sim.posted records what's posted, sim.onPost(name, info) plays the
  -- other app, and sim.deliver(name, info) is that app posting back.
  local distributednotifications = strict("hs.distributednotifications", {
    new = function(fn, name, object)
      want(isFn(fn), "distributednotifications.new needs a function")
      want(name == nil or type(name) == "string", "distributednotifications.new: name must be a string")
      local w = { fn = fn, name = name, on = false }
      sim.noteWatchers[#sim.noteWatchers + 1] = w
      return strict("distributednotifications object", {
        start = function(self) w.on = true; return self end,
        stop = function(self) w.on = false; return self end,
      })
    end,
    post = function(name, sender, info)
      want(type(name) == "string", "distributednotifications.post needs a name")
      want(sender == nil or type(sender) == "string", "distributednotifications.post: sender must be a string")
      want(info == nil or type(info) == "table", "distributednotifications.post: userInfo must be a table")
      for k, v in pairs(info or {}) do want(type(k) == "string" and type(v) == "string", "userInfo keys and values must be strings") end
      sim.posted[#sim.posted + 1] = { name = name, info = info }
      if sim.onPost then sim.onPost(name, info) end
    end,
  })
  function sim.deliver(name, info)
    for _, w in ipairs(sim.noteWatchers) do
      if w.on and (w.name == nil or w.name == name) then w.fn(name, "", info) end
    end
  end
  function sim.lastPosted(name)
    for i = #sim.posted, 1, -1 do if sim.posted[i].name == name then return sim.posted[i] end end
  end

  local application = strict("hs.application", {
    frontmostApplication = function()
      return strict("application", { bundleID = function() return sim.frontApp end })
    end,
  })

  local hs = strict("hs", {
    configdir = opts.configdir or "/tmp/hs-stub",
    settings = settings, image = image, styledtext = styledtext, canvas = canvas, menubar = menubar,
    eventtap = eventtap, keycodes = keycodes, hotkey = hotkey, sound = sound, fs = fs, alert = alert,
    dialog = dialog, task = task, pathwatcher = pathwatcher, application = application,
    distributednotifications = distributednotifications,
    pasteboard = strict("hs.pasteboard", {}),  -- language-fix's own test models the clipboard
    urlevent = strict("hs.urlevent", {
      bind = function(name, fn)
        want(type(name) == "string" and isFn(fn), "urlevent.bind needs a name and a function")
        sim.urls[name] = fn
      end,
    }),
    timer = strict("hs.timer", {
      doEvery = function(i, fn) want(type(i) == "number" and i > 0, "doEvery needs an interval"); return newTimer(i, i, fn) end,
      doAfter = function(d, fn) return newTimer(d, nil, fn) end,
      secondsSinceEpoch = function() return sim.clock end,
    }),
    execute = function(cmd)
      want(type(cmd) == "string", "hs.execute needs a string")
      sim.executed[#sim.executed + 1] = cmd
      if opts.execute then return opts.execute(cmd) end
      return "", true
    end,
    reload = function() sim.reloads = sim.reloads + 1 end,
    openConsole = function() sim.consoleOpened = sim.consoleOpened + 1 end,
    menuIcon = function(state) want(type(state) == "boolean", "menuIcon needs a boolean"); sim.menuIcon = state end,
    autoLaunch = function(state) sim.autoLaunch = state end,
    accessibilityState = function(prompt)
      want(prompt == nil or type(prompt) == "boolean", "accessibilityState(prompt) needs a boolean")
      return sim.ax
    end,
  })
  _G.hs = hs
  return hs, sim
end

return M
