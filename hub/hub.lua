-- Vibe Toolkit hub: one menu bar icon that lists every installed tool. From it you pause, turn off,
-- pin, set up and uninstall each tool on its own. The hub starts and stops tools; it doesn't know
-- what any of them does, and a tool that fails to load doesn't stop the others.
--
-- Tools come in two kinds: Hammerspoon tools run inside the hub; app tools (Telegram Mic Fix) are
-- their own apps, which the hub shows and controls through distributed notifications.
--
-- Installed as ~/.hammerspoon/vibe-toolkit/hub.lua and loaded by the lines tagged
-- "-- vibe-toolkit" in ~/.hammerspoon/init.lua. Don't edit the installed copy: `vibe-toolkit
-- install` replaces it. The tool rules are in the repo's CLAUDE.md ("Tool contract").
local VERSION = "__VERSION__"
local ROOT = hs.configdir .. "/vibe-toolkit"
local KEY = "vibeToolkit."
local PAUSES = { 30, 60, 180 }  -- minutes: Pause for 30 Minutes, 1 Hour, 3 Hours
local DEFAULT_PAUSE = 60         -- the quick action under the row, until you choose another
local AX_PANE = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
local OWN_HAMMERSPOON = hs.configdir .. "/.vibe-toolkit-installed-hammerspoon"

local H = { version = VERSION, tools = {} }

local function log(msg) print("vibe-toolkit: " .. msg) end
local function exists(p) return hs.fs.attributes(p) ~= nil end
local function shq(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
-- Kept in H, so Lua's garbage collector can't take the task while `open` is still running.
local function open(...) H.openTask = hs.task.new("/usr/bin/open", nil, { ... }); H.openTask:start() end
local function hhmm(t) return os.date("%H:%M", t) end

-- tool.conf: "key=value" lines; # starts a comment.
local function readConf(path)
  local f = io.open(path)
  if not f then return nil end
  local c = {}
  for line in f:lines() do
    if not line:match("^%s*#") then
      local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
      if k then c[k] = v end
    end
  end
  f:close()
  return c
end

-- ---------- icons ----------
-- Icons are template PNGs rendered from SF Symbols (lib/make_icons.swift): on.png, and off.png
-- for the greyed-out look. They're 4x pixels tagged with their size in points; if that tag were
-- ignored, scale them down.
local function loadImage(path)
  if not exists(path) then return nil end
  local img = hs.image.imageFromPath(path)
  if img and img:size().w > 30 then img = img:setSize({ w = img:size().w / 4, h = img:size().h / 4 }, true) end
  return img
end

local FONT = hs.styledtext.defaultFonts.menuBar or { name = ".AppleSystemUIFont", size = 13 }
local BADGE_GAP, DOT = 4, 5  -- points between icon and number; size of the "something's off" dot

-- Draws a number after the icon and/or a small dot at its top right, as one image. As a separate
-- title, macOS packs the number tight against the icon and leaves a wide gap after it; an
-- image-only item gets the same even padding as every other menu bar icon.
local function compose(img, badge, dot)
  if (badge == nil or badge == "") and not dot then return img end
  local i = img:size()
  local c = hs.canvas.new({ x = 0, y = 0, w = 100, h = 40 })
  local w, h, n = i.w, i.h, 0
  if dot then w = w + DOT - 1 end  -- the dot overlaps the icon's top-right corner by 1 pt
  local st, t
  if badge and badge ~= "" then
    st = hs.styledtext.new(badge, { font = FONT, color = { white = 0, alpha = 1 } })
    c[1] = { type = "text", text = st }
    t = c:minimumTextSize(1, st)
    w, h = math.ceil(w + BADGE_GAP + t.w), math.ceil(math.max(i.h, t.h))
    c[1].frame = { x = w - t.w, y = (h - t.h) / 2, w = t.w, h = t.h }
    n = 1
  end
  c:frame({ x = 0, y = 0, w = w, h = h })
  c[n + 1] = { type = "image", image = img, frame = { x = 0, y = (h - i.h) / 2, w = i.w, h = i.h } }
  if dot then
    c[n + 2] = { type = "circle", action = "fill", fillColor = { white = 0, alpha = 1 },
      center = { x = w - DOT / 2, y = (h - i.h) / 2 + DOT / 2 }, radius = DOT / 2 }
  end
  local out = c:imageFromCanvas()
  c:delete()
  return out
end

-- Menu rows get their icon centred in a fixed box, so the tool names line up.
local ROW = { w = 18, h = 16 }
local function rowImage(img)
  if not img then return nil end
  local i = img:size()
  local scale = math.min(1, ROW.h / i.h, ROW.w / i.w)
  local w, h = i.w * scale, i.h * scale
  local c = hs.canvas.new({ x = 0, y = 0, w = ROW.w, h = ROW.h })
  c[1] = { type = "image", image = img, frame = { x = (ROW.w - w) / 2, y = (ROW.h - h) / 2, w = w, h = h } }
  local out = c:imageFromCanvas()
  c:delete()
  return out:template(true)
end

-- Quick actions sit right under their tool's row, indented one level, with an empty image the
-- size of a row icon so their text starts under the tool's name and then steps in.
local function spacerImage()
  if not H.spacer then
    local c = hs.canvas.new({ x = 0, y = 0, w = ROW.w, h = ROW.h })
    H.spacer = c:imageFromCanvas():template(true)
    c:delete()
  end
  return H.spacer
end

-- ---------- state ----------
-- Each tool is on or off (until you turn it on). A tool that makes sense to pause (tool.conf
-- `pause=yes`: Typing Nag) can also be paused until a time, and comes back on by itself.
local function pausable(t) return t.conf.pause == "yes" end
local function stateOf(t)
  if t.error then return "error" end
  if hs.settings.get(KEY .. t.id .. ".off") then return "off" end
  local p = hs.settings.get(KEY .. t.id .. ".pausedUntil")
  if pausable(t) and type(p) == "number" and p > os.time() then return "paused", p end
  return "on"
end

-- A tool can also have its own menu bar icon only if it has something to show there (tool.conf
-- `pin=` names the menu item, e.g. Typing Nag's count). Off unless you turn it on.
local function pinned(t)
  if not t.conf.pin then return false end
  local p = hs.settings.get(KEY .. t.id .. ".pinned")
  if p == nil then return t.conf.pinned == "yes" end
  return p
end

local function setError(t, msg)
  t.error = msg
  log(t.id .. ": " .. msg)
  hs.settings.set(KEY .. t.id .. ".loaded", "error: " .. msg)
end

-- Starts or stops a tool so it matches its state. A tool that pauses can keep a quiet part going
-- while it's paused (Typing Nag keeps counting your typing): if it has pause(), that's called
-- instead of stop() when it's paused, also at load during a pause, and stop() still comes when
-- it's turned off, paused or not. An app tool is left alone until it has said what state it's in
-- (so a reload never overrides what you chose in the app itself).
local function apply(t)
  if not t.mod then return end
  if t.app and not t.app.info then return end
  local st = stateOf(t)
  local want = st == "on"
  local quiet = st == "paused" and type(t.mod.pause) == "function"
  if want == t.running and quiet == (t.quiet or false) then return end
  local ok, err = pcall(want and t.mod.start or quiet and t.mod.pause or t.mod.stop)
  if ok then
    t.running, t.quiet = want, quiet
  else
    t.running, t.quiet = false, false
    setError(t, (want and "couldn't start: " or quiet and "couldn't pause: " or "couldn't stop: ") .. tostring(err))
  end
end

local refresh  -- defined below; redraws the menu bar

-- The tools in the menu: every Hammerspoon tool, and each app tool once it has answered.
local function shown()
  local out = {}
  for _, t in ipairs(H.tools) do if not t.app or t.app.info then out[#out + 1] = t end end
  return out
end

-- ---------- app tools ----------
-- The hub says it's here every 20 s ("local.vibe-toolkit.hub"), naming the app tools it shows; an
-- app hides its own icon only while it's named, and shows it again a minute after the last one.
-- The hub sends "<control>.command" {action = on/off/showLog/allowMic/status}; the app answers
-- with "<control>.state" {enabled, micAllowed, lines, version} whenever that changes.
local function beat()
  local ids = {}
  for _, t in ipairs(H.tools) do if t.app and t.app.info then ids[#ids + 1] = t.id end end
  hs.distributednotifications.post("local.vibe-toolkit.hub", nil, { showing = table.concat(ids, ",") })
end

local function appState(t, info)
  local first = t.app.info == nil
  t.app.info = info
  t.version = info.version or t.version
  local on = info.enabled == "1"
  local expect = t.app.expect
  if expect and os.time() <= expect.untilTime and expect.on ~= on then
    -- An answer sent before our last command arrived: the next one will match.
  else
    t.app.expect = nil
    t.running = on
    if on then
      -- Turned on, maybe in the app itself: that ends a pause or an off.
      hs.settings.clear(KEY .. t.id .. ".off")
      hs.settings.clear(KEY .. t.id .. ".pausedUntil")
    elseif not hs.settings.get(KEY .. t.id .. ".off") then
      local p = hs.settings.get(KEY .. t.id .. ".pausedUntil")
      if not (type(p) == "number" and p > os.time()) then hs.settings.set(KEY .. t.id .. ".off", true) end
    end
  end
  if first then
    hs.settings.set(KEY .. t.id .. ".loaded", "ok")
    beat()
  end
  if refresh then refresh() end
end

local function appTool(t)
  local control = t.conf.control
  local a = {}
  t.app = a
  local function send(action, expectOn)
    if expectOn ~= nil then a.expect = { on = expectOn, untilTime = os.time() + 3 } end
    hs.distributednotifications.post(control .. ".command", nil, { action = action })
  end
  a.watcher = hs.distributednotifications.new(function(_, _, info)
    if type(info) == "table" then appState(t, info) end
  end, control .. ".state"):start()
  t.mod = {
    start = function() send("on", true) end,
    stop = function() send("off", false) end,
    status = function()
      local out = {}
      for l in ((a.info and a.info.lines) or ""):gmatch("[^\n]+") do out[#out + 1] = l end
      return out
    end,
    menu = function()
      local items = {}
      if a.info and a.info.enabled == "1" and a.info.micAllowed == "0" then
        items[#items + 1] = { title = "Allow Microphone Access…", fn = function() send("allowMic") end }
      end
      items[#items + 1] = { title = "Show Log", fn = function() send("showLog") end }
      return items
    end,
  }
  a.ask = function() send("status") end  -- once every tool is loaded
end

-- ---------- loading tools ----------
local function loadTool(id)
  local dir = ROOT .. "/tools/" .. id
  local conf = readConf(dir .. "/tool.conf")
  if not conf then return nil end
  local t = { id = id, dir = dir, conf = conf, name = conf.name or id, version = conf.version or "?",
    running = false, configPath = ROOT .. "/config/" .. id .. ".lua" }
  t.icons = { on = loadImage(dir .. "/icons/on.png"), off = loadImage(dir .. "/icons/off.png") }
  t.icons.off = t.icons.off or t.icons.on
  if conf.kind == "app" then
    if not conf.control then return nil end  -- an app that can't be controlled keeps its own icon
    appTool(t)
    return t
  end
  if conf.kind ~= "hammerspoon" then return nil end

  -- Your settings for this tool. A broken file is reported and ignored: the defaults apply.
  local config = {}
  if exists(t.configPath) then
    local ok, res = pcall(dofile, t.configPath)
    if ok and type(res) == "table" then
      config = res
    else
      t.configError = ok and "it doesn't return a table" or tostring(res)
      log(id .. ": ignoring config/" .. id .. ".lua: " .. t.configError)
    end
  end

  local ctx = {
    id = id, name = t.name, version = t.version, dir = dir, config = config,
    refresh = function() if refresh then refresh() end end,
    -- For moving an older version's own pause into the hub.
    pauseUntil = function(epoch) hs.settings.set(KEY .. id .. ".pausedUntil", epoch) end,
  }
  local chunk, err = loadfile(dir .. "/" .. id .. ".lua")
  if chunk then
    local ok, mod = pcall(chunk, ctx)
    if ok and type(mod) == "table" and type(mod.start) == "function" and type(mod.stop) == "function" then
      t.mod = mod
    else
      err = ok and "it doesn't return start and stop" or tostring(mod)
    end
  end
  if err then setError(t, "didn't load: " .. tostring(err)) else hs.settings.set(KEY .. id .. ".loaded", "ok") end
  return t
end

local function loadTools()
  local ids = {}
  if exists(ROOT .. "/tools") then
    for name in hs.fs.dir(ROOT .. "/tools") do
      if name:sub(1, 1) ~= "." and exists(ROOT .. "/tools/" .. name .. "/tool.conf") then ids[#ids + 1] = name end
    end
  end
  for _, id in ipairs(ids) do
    local t = loadTool(id)
    if t then H.tools[#H.tools + 1] = t end
  end
  table.sort(H.tools, function(a, b) return a.name:lower() < b.name:lower() end)
end

-- ---------- actions ----------
-- Runs a vibe-toolkit command in a Terminal window, so you see what it does.
local function inTerminal(args)
  local dir = (os.getenv("TMPDIR") or "/tmp/"):gsub("/?$", "/")
  local file = ("%svibe-toolkit-%d-%d.command"):format(dir, os.time(), math.random(1000000))
  local f = io.open(file, "w")
  if not f then return log("couldn't write " .. file) end
  f:write("#!/bin/bash\nrm -f \"$0\"\n/bin/bash " .. shq(ROOT .. "/vibe-toolkit") .. " " .. args .. "\n")
  f:close()
  os.execute("chmod +x " .. shq(file))
  open("-a", "Terminal", file)
end

local function names(list)
  if #list <= 1 then return list[1] or "" end
  return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

local function setPause(t, untilTime)
  if untilTime then hs.settings.set(KEY .. t.id .. ".pausedUntil", untilTime)
  else hs.settings.clear(KEY .. t.id .. ".pausedUntil") end
  apply(t)
end
-- A tool that can pause has Pause for 30 Minutes / 1 Hour / 3 Hours atop its menu, and one of
-- them (Default Pause ▸, 1 hour unless you choose another) as its quick action.
local function pauseLabel(m)  -- "30 Minutes", "1 Hour", "3 Hours"
  if m % 60 ~= 0 then return m .. " Minutes" end
  local h = math.floor(m / 60)
  return h .. (h == 1 and " Hour" or " Hours")
end
local function defaultPause(t)
  local m = hs.settings.get(KEY .. t.id .. ".pauseFor")
  for _, p in ipairs(PAUSES) do if p == m then return m end end
  return DEFAULT_PAUSE
end
local function pause(t, minutes) setPause(t, os.time() + (minutes or defaultPause(t)) * 60); refresh() end
local function resume(t) setPause(t, nil); refresh() end
local function turnOff(t)
  hs.settings.set(KEY .. t.id .. ".off", true)
  setPause(t, nil); refresh()
end
local function turnOn(t)
  hs.settings.clear(KEY .. t.id .. ".off")
  setPause(t, nil); refresh()
end

local function uninstall(t)
  local what = "Removes it and everything it added to this Mac. The other tools stay."
  local inHammerspoon, apps = 0, {}
  for _, o in ipairs(shown()) do
    if o.app then apps[#apps + 1] = o.name else inHammerspoon = inHammerspoon + 1 end
  end
  if not t.app and inHammerspoon <= 1 then
    what = "Removes it and everything it added to this Mac. It's the last tool that runs in Vibe Toolkit's menu, so the menu goes too"
      .. (exists(OWN_HAMMERSPOON) and ", and so does Hammerspoon, which Vibe Toolkit installed" or "")
      .. (#apps > 0 and (". " .. names(apps) .. " goes back to its own menu bar icon.") or ".")
  end
  local answer = hs.dialog.blockAlert("Uninstall " .. t.name .. "?", what, "Uninstall", "Cancel")
  if answer == "Uninstall" then inTerminal("uninstall " .. t.id) end
end

local function uninstallAll()
  local answer = hs.dialog.blockAlert("Uninstall Vibe Toolkit?",
    "Removes every tool, the hub and everything they added to this Mac, and checks that it's all gone.",
    "Uninstall", "Cancel")
  if answer == "Uninstall" then inTerminal("uninstall --all") end
end

-- ---------- menus ----------
local function lines(x)
  if type(x) == "string" then return x ~= "" and { x } or {} end
  if type(x) == "table" then return x end
  return {}
end

-- A status line can be styled text (hs.styledtext): columns lined up with tab stops, a colored
-- number. The menu shows it as it is. (A tooltip built with .. gets its plain text: in
-- Hammerspoon, "string" .. styledtext is a plain string.)
local STYLED = hs.getObjectMetatable("hs.styledtext")
local function isStyled(x) return STYLED ~= nil and getmetatable(x) == STYLED end

local function call(t, fname)
  if not t.mod or type(t.mod[fname]) ~= "function" then return nil end
  local ok, res = pcall(t.mod[fname])
  if ok then return res end
  log(t.id .. ": " .. fname .. "() failed: " .. tostring(res))
  return nil
end

-- A tool's own items, minus anything Hammerspoon couldn't show (no title, a bad fn).
local function clean(items)
  local out = {}
  for _, it in ipairs(type(items) == "table" and items or {}) do
    if type(it) == "table" and type(it.title) == "string" then
      if it.menu ~= nil then it.menu = clean(it.menu) end
      if it.fn ~= nil and type(it.fn) ~= "function" then it.fn = nil end
      out[#out + 1] = it
    end
  end
  return out
end

-- If building a menu ever fails, you still get one: with Hammerspoon's own icon hidden, this is
-- the only way to the console, Reload and Uninstall.
local function fallbackItems(err)
  return {
    { title = "Vibe Toolkit couldn't build this menu", disabled = true },
    { title = (tostring(err):gsub("\n.*", ""):sub(1, 80)), disabled = true },
    { title = "-" },
    { title = "Show Hammerspoon Console", fn = function() hs.openConsole() end },
    { title = "Reload", fn = function() hs.reload() end },
    { title = "Uninstall Vibe Toolkit…", fn = function() H.uninstallAll() end },
  }
end
local function safely(build, ...)
  local ok, items = pcall(build, ...)
  if ok then return items end
  log("couldn't build a menu: " .. tostring(items))
  return fallbackItems(items)
end

-- The actions you reach for often, shown right under the tool's row: its default pause (or Resume
-- Now) for a tool that can pause, and any the tool offers itself (quick()).
local function quickItems(t)
  local st = stateOf(t)
  if st == "error" or st == "off" then return {} end
  local items = {}
  if pausable(t) then
    if st == "paused" then items[#items + 1] = { title = "Resume Now", fn = function() resume(t) end }
    else items[#items + 1] = { title = "Pause for " .. pauseLabel(defaultPause(t)), fn = function() pause(t) end } end
  end
  for _, it in ipairs(clean(call(t, "quick"))) do items[#items + 1] = it end
  return items
end

-- One tool's menu, top to bottom: what it's doing; the pauses (a tool that can pause); its own
-- settings (then Default Pause ▸); Show in Menu Bar (if it has one); Turn Off right above
-- Uninstall, because turning a tool off is the rare, lasting choice (owner, 2026-12-15); Version.
-- The tool's own quick actions are under its row in the Vibe Toolkit menu, and here on its own
-- icon's menu (if it has one).
local function toolItems(t, inHub)
  local items = {}
  local function info(s) items[#items + 1] = { title = s, disabled = true } end
  local function item(title, fn, extra)
    local it = { title = title, fn = fn }
    for k, v in pairs(extra or {}) do it[k] = v end
    items[#items + 1] = it
  end
  local function sep() if #items > 0 and items[#items].title ~= "-" then items[#items + 1] = { title = "-" } end end

  local st, untilTime = stateOf(t)
  if st == "error" then
    info(t.name .. " didn't load")
    info(t.error:gsub("\n.*", ""):sub(1, 80))
    sep()
    item("Show Hammerspoon Console", function() hs.openConsole() end)
    item("Reload", function() hs.reload() end)
  else
    for _, l in ipairs(lines(call(t, "status"))) do info(isStyled(l) and l or tostring(l)) end
    if st == "paused" then info("Paused until " .. hhmm(untilTime))
    elseif st == "off" then info("Off") end
    if t.configError then info("Your settings file has an error, so the defaults apply") end
    sep()
    if pausable(t) and st == "paused" then item("Resume Now", function() resume(t) end)
    elseif pausable(t) and st == "on" then
      for _, m in ipairs(PAUSES) do item("Pause for " .. pauseLabel(m), function() pause(t, m) end) end
    end
    if not inHub then for _, it in ipairs(clean(call(t, "quick"))) do items[#items + 1] = it end end
    sep()
    for _, it in ipairs(clean(call(t, "menu"))) do items[#items + 1] = it end
    if pausable(t) then
      local choices = {}
      for _, m in ipairs(PAUSES) do
        choices[#choices + 1] = { title = pauseLabel(m), checked = defaultPause(t) == m, fn = function()
          hs.settings.set(KEY .. t.id .. ".pauseFor", m)
        end }
      end
      item("Default Pause", nil, { menu = choices })
    end
  end
  if t.conf.pin then
    sep()
    item(t.conf.pin, function()
      hs.settings.set(KEY .. t.id .. ".pinned", not pinned(t)); refresh()
    end, { checked = pinned(t) })
  end
  sep()
  if st == "off" then item("Turn On", function() turnOn(t) end)
  elseif st ~= "error" then item("Turn Off", function() turnOff(t) end) end
  item("Uninstall " .. t.name .. "…", function() uninstall(t) end)
  info("Version " .. t.version)
  return items
end

local function rowTitle(t)
  local st, untilTime = stateOf(t)
  if st == "paused" then return t.name .. " · Paused until " .. hhmm(untilTime) end
  if st == "off" then return t.name .. " · Off" end
  if st == "error" then return t.name .. " · Didn't load" end
  return t.name
end

local function needsAccessibility()
  for _, t in ipairs(H.tools) do if not t.app and t.conf.accessibility == "yes" then return true end end
  return false
end

local function hubItems()
  local items = {}
  if needsAccessibility() and not hs.accessibilityState(false) then
    items[#items + 1] = { title = "Allow Hammerspoon in Accessibility Settings…", fn = function() open(AX_PANE) end }
    items[#items + 1] = { title = "-" }
  end
  local tools = shown()
  for _, t in ipairs(tools) do
    local st = stateOf(t)
    local okImg, img = pcall(rowImage, st == "on" and t.icons.on or t.icons.off)
    items[#items + 1] = { title = rowTitle(t), image = okImg and img or nil, menu = safely(toolItems, t, true) }
    local okQ, quick = pcall(quickItems, t)
    if okQ then
      local okS, spacer = pcall(spacerImage)
      for _, q in ipairs(quick) do
        q.indent = 1
        q.image = okS and spacer or nil
        items[#items + 1] = q
      end
    end
  end
  if #tools == 0 then items[#items + 1] = { title = "No tools installed", disabled = true } end
  items[#items + 1] = { title = "-" }
  items[#items + 1] = { title = "Vibe Toolkit", menu = {
    { title = "Update…", fn = function() inTerminal("update") end },
    { title = "Status…", fn = function() inTerminal("status") end },
    { title = "Reload", fn = function() hs.reload() end },
    { title = "Hammerspoon Console", fn = function() hs.openConsole() end },
    { title = "-" },
    { title = "Uninstall Vibe Toolkit…", fn = function() H.uninstallAll() end },
    { title = "Version " .. VERSION, disabled = true },
  } }
  return items
end

-- ---------- menu bar ----------
H.icons = { on = loadImage(ROOT .. "/icons/on.png"), off = loadImage(ROOT .. "/icons/off.png") }
H.icons.off = H.icons.off or H.icons.on

-- The bag gets a dot while a tool is paused (temporarily off): it comes back by itself, and the dot
-- says so. A tool you turned off doesn't change the icon; it's your setting. Greyed out = nothing
-- at all is running.
local function drawHub()
  if not H.menu then return end
  local paused, running, tools = {}, 0, shown()
  for _, t in ipairs(tools) do
    local st, untilTime = stateOf(t)
    if st == "on" then running = running + 1
    elseif st == "paused" then paused[#paused + 1] = t.name .. " until " .. hhmm(untilTime) end
  end
  local idle = #tools > 0 and running == 0
  if H.icons.on then
    local ok, img = pcall(compose, idle and H.icons.off or H.icons.on, nil, #paused > 0)
    H.menu:setIcon(ok and img or H.icons.on, true)
    if not ok then log("couldn't draw the icon: " .. tostring(img)) end
  else
    H.menu:setTitle(#paused > 0 and "VT•" or "VT")  -- no icon file: only in development
  end
  H.menu:setTooltip("Vibe Toolkit" .. (#paused > 0 and (": " .. names(paused) .. " paused") or ""))
end

local function drawPin(t)
  local st, untilTime = stateOf(t)
  local base = st == "on" and t.icons.on or t.icons.off
  local badge = st == "on" and call(t, "badge") or nil
  if type(badge) ~= "string" then badge = nil end
  if base then
    local ok, img = pcall(compose, base, badge, false)
    if ok then t.item:setIcon(img, true); t.item:setTitle("")
    else
      log("couldn't draw " .. t.id .. "'s icon: " .. tostring(img))
      t.item:setIcon(base, true); t.item:setTitle(badge or "")
    end
  else
    t.item:setTitle(t.name .. (badge and (" " .. badge) or ""))
  end
  local status = lines(call(t, "status"))[1]
  local tip = st == "paused" and ("paused until " .. hhmm(untilTime)) or st == "off" and "off"
    or st == "error" and "didn't load" or status
  t.item:setTooltip(t.name .. (tip and (": " .. tip) or ""))
end

local function syncPins()
  for _, t in ipairs(H.tools) do
    local want = pinned(t)
    if want and not t.item then
      t.item = hs.menubar.new(true, "vibe-toolkit." .. t.id)
      if t.item then t.item:setMenu(function() return safely(toolItems, t, false) end) end
    elseif not want and t.item then
      t.item:delete(); t.item = nil
    end
    if t.item then drawPin(t) end
  end
end

refresh = function()
  drawHub()
  syncPins()
end
H.refresh = function() refresh() end

-- ---------- start ----------
loadTools()
for _, t in ipairs(H.tools) do  -- only pausable tools pause; clear a pause left from Vibe Toolkit 1.0/1.1
  if not pausable(t) then hs.settings.clear(KEY .. t.id .. ".pausedUntil") end
end
for _, t in ipairs(H.tools) do apply(t) end
for _, t in ipairs(H.tools) do if t.app then t.app.ask() end end

H.uninstallAll = uninstallAll
H.menu = hs.menubar.new(true, "vibe-toolkit")
if H.menu then H.menu:setMenu(function() return safely(hubItems) end) end
-- With the hub icon up, Hammerspoon's own icon is hidden (its Reload and Console are in the hub's
-- Vibe Toolkit menu), but only if Vibe Toolkit installed Hammerspoon. A Hammerspoon you set up
-- yourself keeps its icon.
if exists(OWN_HAMMERSPOON) then hs.menuIcon(H.menu == nil) end
refresh()

-- `vibe-toolkit uninstall` asks this before it removes a Hammerspoon that Vibe Toolkit installed:
-- take it out of your login items (only Hammerspoon itself can).
hs.urlevent.bind("vibe-toolkit-autolaunch-off", function() hs.autoLaunch(false) end)

-- The heartbeat app tools hide their own icons by (see "app tools"): every 20 s. The first one
-- waits a moment for the apps to answer, so reloading Hammerspoon doesn't make their icons blink.
H.beatTimer = hs.timer.doEvery(20, beat)
H.firstBeat = hs.timer.doAfter(3, beat)

-- Every 5 s: end pauses that are over, and notice when Accessibility gets turned on (the tools
-- that need it only work after a reload then).
H.ax = hs.accessibilityState(false)
hs.settings.set(KEY .. "accessibility", H.ax)
H.tick = hs.timer.doEvery(5, function()
  local back = {}
  for _, t in ipairs(H.tools) do
    local p = hs.settings.get(KEY .. t.id .. ".pausedUntil")
    if type(p) == "number" and p <= os.time() then
      setPause(t, nil)
      if stateOf(t) == "on" then back[#back + 1] = t.name end
    end
  end
  if #back > 0 then
    hs.alert.show(names(back) .. (#back == 1 and " is" or " are") .. " back on.", 2)
    refresh()
  end
  local ax = hs.accessibilityState(false)
  if ax ~= H.ax then
    H.ax = ax
    hs.settings.set(KEY .. "accessibility", ax)
    if ax and needsAccessibility() then hs.reload() else refresh() end
  end
end)

-- Saving a settings file in config/ applies it: Hammerspoon reloads half a second later. A file
-- with a mistake in it (half-typed, or TextEdit's curly quotes) isn't applied; you're told where.
local function nameOf(id)
  for _, t in ipairs(H.tools) do if t.id == id then return t.name end end
  return id
end
if exists(ROOT .. "/config") then
  H.watcher = hs.pathwatcher.new(ROOT .. "/config", function(paths)
    local changed = false
    for _, p in ipairs(paths or {}) do
      local id = p:match("([^/]+)%.lua$")
      if id and id:sub(1, 1) ~= "." then
        if exists(p) then
          local chunk, err = loadfile(p)
          if not chunk then
            local line, why = tostring(err):match(":(%d+): (.*)$")
            hs.alert.show(nameOf(id) .. ": your settings have a mistake" .. (line and (" on line " .. line) or "")
              .. ", so they weren't applied" .. (why and (" (" .. why .. ")") or "") .. ".", 5)
            return
          end
        end
        changed = true
      end
    end
    if not changed then return end
    if H.reloadTimer then H.reloadTimer:stop() end
    H.reloadTimer = hs.timer.doAfter(0.5, function()
      hs.settings.set(KEY .. "reloadedForSettings", true)
      hs.reload()
    end)
  end):start()
end
if hs.settings.get(KEY .. "reloadedForSettings") then
  hs.settings.clear(KEY .. "reloadedForSettings")
  hs.alert.show("Settings applied", 1)
end

hs.settings.set(KEY .. "loadedAt", os.date("%Y-%m-%d %H:%M:%S"))  -- lets vibe-toolkit confirm a clean load
return H
