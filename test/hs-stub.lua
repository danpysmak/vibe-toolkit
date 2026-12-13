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
    canvases = {}, caffeinateWatchers = {}, cameras = { { inUse = false } },
    screens = { { x = 0, y = 0, w = 1512, h = 982 } },
  }
  sim.lastInput = sim.clock  -- hs.host.idleTime() is the time since this; sim.key and sim.touch() move it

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
  -- Styled text: the attributes the tools use, checked the way hs.styledtext reads them. Objects
  -- keep their runs ({text, attrs}) so tests can see which part has which color. Joining follows
  -- Hammerspoon: styled..styled and styled..string give styled text, but string..styled gives a
  -- plain string (the styles are lost).
  local function checkColor(c, what)
    want(type(c) == "table", what .. " must be a color table")
    if c.list ~= nil or c.name ~= nil then
      want(type(c.list) == "string" and type(c.name) == "string", what .. ": list and name must both be strings")
      return
    end
    for k, v in pairs(c) do
      want(({ red = 1, green = 1, blue = 1, alpha = 1, white = 1 })[k] and type(v) == "number" and v >= 0 and v <= 1,
        what .. ": unknown or bad key " .. tostring(k))
    end
  end
  local STYLE_KEYS = { font = true, color = true, paragraphStyle = true }
  local PARA_KEYS = { alignment = true, tabStops = true, defaultTabInterval = true, lineBreak = true }
  local TAB_TYPES = { left = true, right = true, center = true, decimal = true }
  local function checkStyle(attrs)
    for k, v in pairs(attrs) do
      want(STYLE_KEYS[k], "styledtext: unknown attribute " .. tostring(k))
      if k == "font" then
        want(type(v) == "string" or (type(v) == "table" and type(v.name) == "string" and type(v.size) == "number"),
          "styledtext font must be a name or {name, size}")
      elseif k == "color" then checkColor(v, "styledtext color")
      elseif k == "paragraphStyle" then
        want(type(v) == "table", "paragraphStyle must be a table")
        for pk in pairs(v) do want(PARA_KEYS[pk], "paragraphStyle: unknown key " .. tostring(pk)) end
        for i, stop in ipairs(v.tabStops or {}) do
          want(type(stop) == "table" and type(stop.location) == "number"
            and (stop.tabStopType == nil or TAB_TYPES[stop.tabStopType]), "tabStops[" .. i .. "] needs {location, tabStopType}")
        end
      end
    end
  end
  local STYLED = {}
  local function newStyled(runs)
    local text = {}
    for _, r in ipairs(runs) do text[#text + 1] = r[1] end
    return setmetatable({ __styled = true, text = table.concat(text), runs = runs }, STYLED)
  end
  local styledMethods = { getString = function(self) return self.text end }
  STYLED.__index = function(_, k)
    if styledMethods[k] then return styledMethods[k] end
    error(("hs stub: hs.styledtext object.%s isn't stubbed"):format(tostring(k)), 2)
  end
  STYLED.__concat = function(a, b)
    if type(a) == "string" then return a .. b.text end  -- string..styled: a plain string, as in Hammerspoon
    local runs = { table.unpack(a.runs) }
    if type(b) == "string" then runs[#runs + 1] = { b, a.runs[#a.runs][2] }
    else for _, r in ipairs(b.runs) do runs[#runs + 1] = r end end
    return newStyled(runs)
  end
  local styledtext = strict("hs.styledtext", {
    new = function(text, attrs)
      want(type(text) == "string", "styledtext.new needs a string")
      want(attrs == nil or type(attrs) == "table", "styledtext attributes must be a table")
      checkStyle(attrs or {})
      return newStyled({ { text, attrs or {} } })
    end,
    defaultFonts = { menuBar = { name = ".AppleSystemUIFont", size = 13 }, menu = { name = ".AppleSystemUIFont", size = 13 } },
  })
  sim.styledMeta = STYLED
  -- The element attributes hs.canvas knows (a subset: what the tools use), and their allowed values.
  local ELEMENT_KEYS = { type = true, frame = true, action = true, fillColor = true, strokeColor = true,
    strokeWidth = true, fillGradient = true, fillGradientColors = true, fillGradientCenter = true,
    roundedRectRadii = true, text = true, textSize = true, textColor = true, textAlignment = true,
    textFont = true, image = true, center = true, radius = true, startAngle = true, endAngle = true }
  local ELEMENT_TYPES = { arc = true, circle = true, ellipticalArc = true, image = true, oval = true,
    points = true, rectangle = true, resetClip = true, segments = true, text = true, canvas = true }
  local LEVELS = { normal = true, floating = true, modalPanel = true, mainMenu = true, status = true,
    popUpMenu = true, overlay = true, screenSaver = true }
  local BEHAVIORS = { default = true, canJoinAllSpaces = true, moveToActiveSpace = true, managed = true,
    transient = true, stationary = true, participatesInCycle = true, ignoresCycle = true,
    fullScreenPrimary = true, fullScreenAuxiliary = true }
  local function isColor(c)
    if type(c) ~= "table" then return false end
    for k, v in pairs(c) do
      if not (k == "red" or k == "green" or k == "blue" or k == "alpha" or k == "white") or type(v) ~= "number" then return false end
    end
    return true
  end
  local function isRect(f)
    return type(f) == "table" and type(f.x) == "number" and type(f.y) == "number" and type(f.w) == "number" and type(f.h) == "number"
  end
  local function checkElement(e, i)
    want(type(e) == "table" and ELEMENT_TYPES[e.type], "canvas element " .. i .. " needs a known type")
    for k, v in pairs(e) do
      want(ELEMENT_KEYS[k], "canvas element " .. i .. ": unknown attribute " .. tostring(k))
      if k == "frame" then want(isRect(v), "canvas element " .. i .. ": frame needs numeric x, y, w, h") end
      if k == "fillColor" or k == "strokeColor" or k == "textColor" then want(isColor(v), "canvas element " .. i .. ": " .. k .. " must be a color table") end
      if k == "fillGradient" then want(v == "none" or v == "linear" or v == "radial", "canvas element " .. i .. ": fillGradient is none, linear or radial") end
      if k == "fillGradientColors" then
        want(type(v) == "table" and #v >= 2, "canvas element " .. i .. ": fillGradientColors needs two or more colors")
        for _, c in ipairs(v) do want(isColor(c), "canvas element " .. i .. ": a gradient color must be a color table") end
      end
      if k == "textAlignment" then want(v == "left" or v == "right" or v == "center" or v == "justified" or v == "natural", "canvas element " .. i .. ": bad textAlignment") end
      if k == "textSize" then want(type(v) == "number" and v > 0, "canvas element " .. i .. ": textSize must be a number") end
      if k == "text" then want(type(v) == "string" or (type(v) == "table" and v.__styled), "canvas element " .. i .. ": text must be a string or styledtext") end
      if k == "image" then want(isImage(v), "canvas image element needs an hs.image") end
      if k == "action" then want(v == "fill" or v == "stroke" or v == "strokeAndFill" or v == "clip" or v == "build" or v == "skip", "canvas element " .. i .. ": bad action") end
      if k == "roundedRectRadii" then want(type(v) == "table" and type(v.xRadius) == "number" and type(v.yRadius) == "number", "canvas element " .. i .. ": roundedRectRadii needs xRadius and yRadius") end
    end
  end
  local canvas = strict("hs.canvas", {
    windowLevels = strict("hs.canvas.windowLevels", { normal = 0, floating = 3, modalPanel = 8, utility = 19,
      dock = 20, mainMenu = 24, status = 25, popUpMenu = 101, overlay = 102, help = 200, dragging = 500, screenSaver = 1000 }),
    new = function(frame)
      want(isRect(frame), "canvas.new needs a frame with numeric x, y, w, h")
      local c = { frame = frame, elements = {}, deleted = false, shown = false }
      sim.canvases[#sim.canvases + 1] = c
      local function fade(t) want(t == nil or (type(t) == "number" and t >= 0), "a fade time must be a number of seconds") end
      local obj = {
        minimumTextSize = function(_, i, st)
          want(type(i) == "number", "minimumTextSize needs an element index")
          local s = type(st) == "table" and st.text or tostring(st)
          return { w = 7 * utf8.len(s), h = 16 }
        end,
        frame = function(_, f) if f then c.frame = f end return c.frame end,
        imageFromCanvas = function()
          want(not c.deleted, "canvas used after delete")
          for i, e in ipairs(c.elements) do checkElement(e, i) end
          local out = newImage(c.frame.w, c.frame.h, "canvas")
          out._info().elements = c.elements
          return out
        end,
        show = function(self, t)
          want(not c.deleted, "canvas used after delete"); fade(t)
          for i, e in ipairs(c.elements) do checkElement(e, i) end
          c.shown, c.fadeIn = true, t; return self
        end,
        hide = function(self, t) want(not c.deleted, "canvas used after delete"); fade(t); c.shown = false; return self end,
        level = function(self, l)
          want(not c.deleted, "canvas used after delete")
          want(LEVELS[l] or type(l) == "number", "canvas:level: unknown level " .. tostring(l))
          c.level = l; return self
        end,
        behavior = function(self, b)
          want(not c.deleted, "canvas used after delete")
          want(type(b) == "table", "canvas:behavior: pass a list of hs.canvas.windowBehaviors keys")
          for _, k in ipairs(b) do want(BEHAVIORS[k], "canvas:behavior: unknown behavior " .. tostring(k)) end
          c.behavior = b; return self
        end,
        elementAttribute = function(self, i, k, v)
          want(not c.deleted, "canvas used after delete")
          want(type(i) == "number" and c.elements[i], "elementAttribute: no element " .. tostring(i))
          want(ELEMENT_KEYS[k], "elementAttribute: unknown attribute " .. tostring(k))
          if v == nil then return c.elements[i][k] end
          c.elements[i][k] = v
          checkElement(c.elements[i], i)
          return self
        end,
        delete = function(_, t) fade(t); c.deleted, c.shown, c.fadeOut = true, false, t end,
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
    sim.lastInput = sim.clock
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

  -- Idle time: seconds since the last key or mouse event (sim.key, or sim.touch() for the mouse).
  function sim.touch() sim.lastInput = sim.clock end
  local host = strict("hs.host", {
    idleTime = function() return sim.clock - sim.lastInput end,
    interfaceStyle = function() return sim.interfaceStyle end,  -- "Dark", or nil for Light Mode
  })
  -- Cameras: sim.cameras[i].inUse says whether some app is using it.
  local camera = strict("hs.camera", {
    allCameras = function()
      local out = {}
      for _, cam in ipairs(sim.cameras) do
        out[#out + 1] = strict("camera", { isInUse = function() return cam.inUse end })
      end
      return out
    end,
  })
  -- Sleep, wake, lock: sim.caffeinate("screensDidLock") plays the event.
  local CAFFEINATE = { systemDidWake = 0, systemWillSleep = 1, systemWillPowerOff = 2, screensDidSleep = 3,
    screensDidWake = 4, sessionDidResignActive = 5, sessionDidBecomeActive = 6, screensaverDidStart = 7,
    screensaverWillStop = 8, screensaverDidStop = 9, screensDidLock = 10, screensDidUnlock = 11 }
  local watcherApi = {
    new = function(fn)
      want(isFn(fn), "caffeinate.watcher.new needs a function")
      local w = { fn = fn, on = false }
      sim.caffeinateWatchers[#sim.caffeinateWatchers + 1] = w
      return strict("caffeinate watcher", {
        start = function(self) w.on = true; return self end,
        stop = function(self) w.on = false; return self end,
      })
    end,
  }
  for k, v in pairs(CAFFEINATE) do watcherApi[k] = v end
  local caffeinate = strict("hs.caffeinate", { watcher = strict("hs.caffeinate.watcher", watcherApi) })
  function sim.caffeinate(name)
    want(CAFFEINATE[name] ~= nil, "no caffeinate event " .. tostring(name))
    for _, w in ipairs(sim.caffeinateWatchers) do if w.on then w.fn(CAFFEINATE[name]) end end
  end
  -- Displays: sim.screens holds each one's full frame.
  local screen = strict("hs.screen", {
    allScreens = function()
      local out = {}
      for _, f in ipairs(sim.screens) do
        out[#out + 1] = strict("screen", { fullFrame = function() return { x = f.x, y = f.y, w = f.w, h = f.h } end })
      end
      return out
    end,
  })
  -- The canvases that are showing right now.
  function sim.visible()
    local out = {}
    for _, c in ipairs(sim.canvases) do if c.shown and not c.deleted then out[#out + 1] = c end end
    return out
  end

  local application = strict("hs.application", {
    frontmostApplication = function()
      return strict("application", { bundleID = function() return sim.frontApp end })
    end,
  })

  local hs = strict("hs", {
    configdir = opts.configdir or "/tmp/hs-stub",
    getObjectMetatable = function(name)
      want(name == "hs.styledtext", "getObjectMetatable: only hs.styledtext is stubbed, not " .. tostring(name))
      return STYLED
    end,
    settings = settings, image = image, styledtext = styledtext, canvas = canvas, menubar = menubar,
    eventtap = eventtap, keycodes = keycodes, hotkey = hotkey, sound = sound, fs = fs, alert = alert,
    dialog = dialog, task = task, pathwatcher = pathwatcher, application = application,
    distributednotifications = distributednotifications, host = host, camera = camera, caffeinate = caffeinate,
    screen = screen,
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
