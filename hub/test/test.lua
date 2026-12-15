-- Simulator tests for hub.lua on the strict fake Hammerspoon (test/hs-stub.lua): the menu, on /
-- paused / off for each tool, Pause All, pinning, a tool that fails to load, Accessibility,
-- settings files, and the real typing-nag, language-fix and look-away loaded the way they're installed.
-- Run from the repo: lua hub/test/test.lua
local HUB_DIR = arg[0]:match("^(.*)/test/[^/]+$") or "."
local REPO = HUB_DIR .. "/.."
local stub = dofile(REPO .. "/test/hs-stub.lua")
local pass, fail = 0, 0
local say = print
print = function() end  -- the hub logs problems with print; the tests check them by other means
local function check(name, cond, detail)
  if cond then pass = pass + 1 else
    fail = fail + 1
    say("FAIL  " .. name .. (detail ~= nil and ("  →  " .. tostring(detail)) or ""))
  end
end

local function sh(cmd) assert(os.execute(cmd), cmd) end
local function write(path, text) local f = assert(io.open(path, "w")); f:write(text); f:close() end
local function read(path) local f = io.open(path); if not f then return nil end local s = f:read("a"); f:close(); return s end

local CONFIGDIR, ROOT
local hs, sim, H, store
local quiet = true

-- A fresh ~/.hammerspoon with the hub installed (icons borrowed from typing-nag for the test).
local function newHome()
  CONFIGDIR = os.tmpname(); os.remove(CONFIGDIR)
  ROOT = CONFIGDIR .. "/vibe-toolkit"
  sh("mkdir -p '" .. ROOT .. "/tools' '" .. ROOT .. "/config' '" .. ROOT .. "/icons'")
  local src = read(REPO .. "/hub/hub.lua"):gsub("__VERSION__", "1.0")
  write(ROOT .. "/hub.lua", src)
  sh("cp " .. REPO .. "/tools/typing-nag/icons/*.png '" .. ROOT .. "/icons/'")
  store = nil
end

-- A tool that logs what the hub calls. opts: conf lines, body (replaces the module), icons.
LOG, BADGE, FAILSTATUS, QUICK, STATUS = {}, {}, {}, {}, {}
local FAKE = [[
local ctx = ...
local M = {}
function M.start() LOG[#LOG + 1] = ctx.id .. ":start" end
function M.stop() LOG[#LOG + 1] = ctx.id .. ":stop" end
function M.status() if FAILSTATUS[ctx.id] then error("status broke") end return STATUS[ctx.id] or (ctx.id .. " is fine") end
function M.badge() return BADGE[ctx.id] end
function M.menu() return { { title = ctx.id .. " option", fn = function() LOG[#LOG + 1] = ctx.id .. ":option" end } } end
function M.quick() return QUICK[ctx.id] end
if PAUSES and PAUSES[ctx.id] then function M.pause() LOG[#LOG + 1] = ctx.id .. ":pause" end end
CONFIGS = CONFIGS or {}; CONFIGS[ctx.id] = ctx.config
return M
]]
local function mktool(id, name, opts)
  opts = opts or {}
  local dir = ROOT .. "/tools/" .. id
  sh("mkdir -p '" .. dir .. "'")
  write(dir .. "/tool.conf", ("name=%s\nkind=%s\nversion=%s\npinned=%s\naccessibility=%s\n%s")
    :format(name, opts.kind or "hammerspoon", opts.version or "2.0", opts.pinned or "no", opts.accessibility or "no",
      (opts.pin and ("pin=" .. opts.pin .. "\n") or "") .. (opts.pause and "pause=yes\n" or "")))
  write(dir .. "/" .. id .. ".lua", opts.body or FAKE)
  if opts.icons then sh("mkdir -p '" .. dir .. "/icons' && cp " .. REPO .. "/tools/typing-nag/icons/*.png '" .. dir .. "/icons/'") end
end

-- Loads (or reloads: settings kept) the hub.
local function boot(o)
  o = o or {}
  local clock = sim and sim.clock
  hs, sim = stub.new({ configdir = CONFIGDIR, ax = o.ax })
  if store and not o.fresh then sim.settings = store; sim.clock = clock end
  if o.app then o.app(sim) end  -- an app tool's app, answering the hub
  store = sim.settings
  LOG = {}
  if not quiet then print = say end
  H = dofile(ROOT .. "/hub.lua")
  print = function() end
  return H
end
local function hubItem() return sim.menubars[1] end
local function menu() return sim.open(hubItem()) end
local function row(name) return sim.find(menu(), name) end
local function click(...) local it = sim.find(menu(), ...); assert(it and it.fn, "no item " .. table.concat({ ... }, " ▸ ")); it.fn() end
local function logged(s) for _, l in ipairs(LOG) do if l == s then return true end end return false end
local function elements(img) return img and img._info().elements end
local function kinds(img) local r = {}; for _, e in ipairs(elements(img) or {}) do r[#r + 1] = e.type end; return table.concat(r, ",") end
local function terminalCommand()
  for i = #sim.tasks, 1, -1 do
    local t = sim.tasks[i]
    if t.path == "/usr/bin/open" and t.args[1] == "-a" and t.args[2] == "Terminal" then return read(t.args[3]) end
  end
end

-- ---------- 1. nothing installed ----------
do
  newHome(); boot()
  local items = menu()
  check("empty: says so", sim.find(items, "No tools installed") ~= nil)
  check("empty: footer has Update, Status, Reload, Console, Uninstall, Version",
    sim.find(items, "Vibe Toolkit", "Update…") and sim.find(items, "Vibe Toolkit", "Status…") and sim.find(items, "Vibe Toolkit", "Reload")
    and sim.find(items, "Vibe Toolkit", "Hammerspoon Console") and sim.find(items, "Vibe Toolkit", "Uninstall Vibe Toolkit…")
    and sim.find(items, "Vibe Toolkit", "Version 1.0"))
  check("empty: no Pause All", sim.find(items, "Pause All") == nil)
  check("one menu bar icon", #sim.live() == 1 and hubItem().autosaveName == "vibe-toolkit")
  check("reports a clean load", type(store["vibeToolkit.loadedAt"]) == "string")
  check("Hammerspoon's icon is left alone when you installed Hammerspoon yourself", sim.menuIcon == nil)
end

-- ---------- 2. tools: on, paused (only a tool that can pause), off ----------
-- The items right under a tool's row (its quick actions), in the top-level menu.
local function under(name)
  local items, out = menu(), {}
  for i, it in ipairs(items) do
    if it.title == name or it.title:find("^" .. name .. " · ") then
      for j = i + 1, #items do
        if items[j].indent ~= 1 then break end
        out[#out + 1] = items[j]
      end
    end
  end
  return out
end
do
  newHome()
  mktool("alpha", "Alpha", { icons = true, pin = "Show in Menu Bar", pause = true })
  mktool("beta", "Beta", { pinned = "yes", icons = true, pin = "Show in Menu Bar", pause = true })
  mktool("gamma", "Gamma", { icons = true })
  boot()
  check("tools started", logged("alpha:start") and logged("beta:start") and logged("gamma:start"))
  check("each reports it loaded", store["vibeToolkit.alpha.loaded"] == "ok" and store["vibeToolkit.beta.loaded"] == "ok")
  local items = menu()
  check("rows in name order, plain names while on", items[1].title == "Alpha" and items[3].title == "Beta", items[1].title)
  check("rows have the tool's icon, centred in a fixed box", items[1].image and items[1].image:size().w == 18 and items[1].image:template() == true)

  -- quick actions: right under the row, indented, text lined up under the tool's name
  local q = under("Alpha")
  check("a tool that can pause has Pause for 1 Hour right under its row", #q == 1 and q[1].title == "Pause for 1 Hour" and q[1].fn ~= nil)
  check("…indented one level, with a blank image the size of a row icon",
    q[1].indent == 1 and q[1].image and q[1].image:size().w == 18 and q[1].image:size().h == 16 and kinds(q[1].image) == "")
  check("a tool that can't pause has nothing under its row", #under("Gamma") == 0)
  check("no Pause All or Resume All", not sim.find(menu(), "Pause All") and not sim.find(menu(), "Resume All"))

  -- submenus
  check("submenu: status first", items[1].menu[1].title == "alpha is fine" and items[1].menu[1].disabled)
  local function order(name) local o = {}; for _, it in ipairs(sim.find(menu(), name).menu) do o[#o + 1] = it.title end; return table.concat(o, " | ") end
  check("submenu order, a tool that can pause: status, the pauses, its own items, Default Pause, its icon item, Turn Off right above Uninstall",
    order("Alpha") == "alpha is fine | - | Pause for 30 Minutes | Pause for 1 Hour | Pause for 3 Hours | - | alpha option | Default Pause"
      .. " | - | Show in Menu Bar | - | Turn Off | Uninstall Alpha… | Version 2.0", order("Alpha"))
  check("submenu order, a tool that can't pause: no pauses, no Default Pause, Turn Off at the bottom too",
    order("Gamma") == "gamma is fine | - | gamma option | - | Turn Off | Uninstall Gamma… | Version 2.0", order("Gamma"))
  click("Alpha", "Pause for 30 Minutes")
  check("Pause for 30 Minutes pauses for 30 minutes", store["vibeToolkit.alpha.pausedUntil"] == os.time() + 1800)
  check("…and the submenu then has Resume Now instead of the pauses", order("Alpha"):find("alpha is fine | Paused until 10:30 | - | Resume Now | - | alpha option", 1, true)
    and not sim.find(menu(), "Alpha", "Pause for"), order("Alpha"))
  click("Alpha", "Resume Now")
  click("Alpha", "Pause for 3 Hours")
  check("Pause for 3 Hours pauses for 3 hours", store["vibeToolkit.alpha.pausedUntil"] == os.time() + 3 * 3600)
  under("Alpha")[1].fn()
  local dp = sim.find(menu(), "Alpha", "Default Pause")
  check("Default Pause: 30 Minutes, 1 Hour (ticked), 3 Hours", dp and #dp.menu == 3 and dp.menu[1].title == "30 Minutes"
    and dp.menu[2].title == "1 Hour" and dp.menu[2].checked == true and dp.menu[3].title == "3 Hours" and not dp.menu[3].checked)
  click("Alpha", "Default Pause", "3 Hours")
  check("choosing 3 Hours is saved and ticked", store["vibeToolkit.alpha.pauseFor"] == 180 and sim.find(menu(), "Alpha", "Default Pause", "3 Hours").checked)
  check("…and becomes the quick action under the row", under("Alpha")[1].title == "Pause for 3 Hours", under("Alpha")[1].title)
  under("Alpha")[1].fn()
  check("…which pauses for 3 hours", store["vibeToolkit.alpha.pausedUntil"] == os.time() + 3 * 3600)
  under("Alpha")[1].fn()
  store["vibeToolkit.alpha.pauseFor"] = 45
  check("a default that isn't one of the choices falls back to 1 hour", under("Alpha")[1].title == "Pause for 1 Hour")
  store["vibeToolkit.alpha.pauseFor"] = nil
  click("Gamma", "Turn Off")
  check("a tool that's off: Turn On in the same place, right above Uninstall",
    order("Gamma"):find("| Turn On | Uninstall Gamma… | Version 2.0", 1, true) ~= nil, order("Gamma"))
  click("Gamma", "Turn On"); LOG = {}
  check("submenu: the tool's own items", sim.find(items, "Alpha", "alpha option") ~= nil)
  check("submenu: its own icon item (it has one), uninstall, version",
    sim.find(items, "Alpha", "Show in Menu Bar") and sim.find(items, "Alpha", "Uninstall Alpha…") and sim.find(items, "Alpha", "Version 2.0"))
  check("no generic Edit Settings… item", sim.find(items, "Alpha", "Edit Settings") == nil)
  check("a tool with nothing to show in the menu bar has no item for it", sim.find(items, "Gamma", "Show in Menu Bar") == nil
    and sim.find(items, "Gamma", "Uninstall Gamma…") ~= nil)
  check("hub icon: plain while everything's on", kinds(hubItem().icon) == "", kinds(hubItem().icon))

  -- a tool's own quick actions
  QUICK.gamma = { { title = "Do the Thing", fn = function() LOG[#LOG + 1] = "gamma:thing" end }, { title = 42 } }
  q = under("Gamma")
  check("a tool can add its own quick actions (bad ones are dropped)", #q == 1 and q[1].title == "Do the Thing" and q[1].indent == 1)
  q[1].fn()
  check("…and they work", logged("gamma:thing"))
  QUICK.gamma = nil

  -- pinned: its own icon's menu has the quick actions too
  local pins = sim.live()
  check("Beta is pinned: its own icon next to the hub's", #pins == 2 and pins[2].autosaveName == "vibe-toolkit.beta")
  local pinItems = sim.open(pins[2])
  check("its icon opens its menu", pinItems[1].title == "beta is fine" and sim.find(pinItems, "Show in Menu Bar").checked == true)
  check("…with Pause for 1 Hour in it (no top-level list there)", sim.find(pinItems, "Pause for 1 Hour") ~= nil)
  BADGE.beta = "3"; H.refresh()
  check("a tool's badge is drawn next to its icon", kinds(pins[2].icon) == "text,image", kinds(pins[2].icon))
  check("tooltip carries the status", pins[2].tooltip == "Beta: beta is fine", pins[2].tooltip)
  STATUS.beta = { hs.styledtext.new("Today\t1h", { color = { list = "System", name = "systemYellowColor" } }), "plain line" }
  H.refresh()
  pinItems = sim.open(pins[2])
  check("a styled status line is shown as it is, greyed like the others",
    getmetatable(pinItems[1].title) == sim.styledMeta and pinItems[1].disabled == true and pinItems[2].title == "plain line")
  check("…and the tooltip gets its plain text", pins[2].tooltip == "Beta: Today\t1h", pins[2].tooltip)
  STATUS.beta = nil; H.refresh()

  -- pause
  under("Alpha")[1].fn()
  check("Pause stops the tool", logged("alpha:stop"))
  check("row shows until when", row("Alpha").title == "Alpha · Paused until 11:00", row("Alpha").title)
  q = under("Alpha")
  check("the quick action turns into Resume Now", #q == 1 and q[1].title == "Resume Now")
  check("submenu says paused until, and still has Turn Off", sim.find(menu(), "Alpha", "Paused until 11:00") and sim.find(menu(), "Alpha", "Turn Off"))
  check("the bag gets a dot while something's paused", kinds(hubItem().icon) == "image,circle", kinds(hubItem().icon))
  local img = hubItem().icon
  local dot = elements(img)[2]
  check("the dot fits inside the icon image (not clipped)", dot.center.x + dot.radius <= img:size().w and dot.center.y - dot.radius >= 0,
    ("dot right edge %.1f, image width %.1f"):format(dot.center.x + dot.radius, img:size().w))
  check("hub tooltip says what's paused until when", hubItem().tooltip == "Vibe Toolkit: Alpha until 11:00 paused", hubItem().tooltip)
  LOG = {}
  sim.advance(3600 + 5)
  check("after an hour it starts again", logged("alpha:start"))
  check("…says so", sim.alerts[#sim.alerts] == "Alpha is back on.", sim.alerts[#sim.alerts])
  check("…the row is plain again, and the dot is gone", row("Alpha").title == "Alpha" and kinds(hubItem().icon) == "")

  -- a pause survives a reload
  under("Alpha")[1].fn()
  boot()
  check("paused across a reload: not started", not logged("alpha:start") and logged("beta:start"))
  under("Alpha")[1].fn()
  check("Resume Now starts it", logged("alpha:start") and row("Alpha").title == "Alpha" and under("Alpha")[1].title == "Pause for 1 Hour")

  -- off
  click("Gamma", "Turn Off")
  check("Turn Off stops it", logged("gamma:stop") and row("Gamma").title == "Gamma · Off")
  check("a tool you turned off doesn't put a dot on the bag", kinds(hubItem().icon) == "" and not hubItem().icon._info().from:match("off%.png$"))
  check("submenu offers Turn On", sim.find(menu(), "Gamma", "Turn On") ~= nil)
  click("Beta", "Turn Off")
  check("an off tool has no quick actions", #under("Beta") == 0)
  check("its pinned icon is greyed, with no number", kinds(sim.live()[2].icon) == "" and sim.live()[2].icon._info().from:match("off%.png$"))
  sim.advance(7200)
  check("off stays off (no timer)", row("Beta").title == "Beta · Off")
  boot()
  check("off survives a reload", not logged("beta:start") and row("Beta").title == "Beta · Off")
  under("Alpha")[1].fn()
  check("nothing running at all: the bag is greyed, with the dot for the pause", hubItem().icon._info().elements
    and kinds(hubItem().icon) == "image,circle" and hubItem().icon._info().elements[1].image._info().from:match("off%.png$"))
  under("Alpha")[1].fn()
  click("Beta", "Turn On"); click("Gamma", "Turn On")
  check("Turn On starts it", logged("beta:start") and row("Beta").title == "Beta" and row("Gamma").title == "Gamma")

  -- a pause left on a tool that can't pause any more (Vibe Toolkit 1.0/1.1 let every tool pause)
  store["vibeToolkit.gamma.pausedUntil"] = os.time() + 1800
  boot()
  check("an old pause on a tool that can't pause is cleared: it runs", logged("gamma:start") and row("Gamma").title == "Gamma"
    and store["vibeToolkit.gamma.pausedUntil"] == nil)

  -- pinning
  click("Beta", "Show in Menu Bar")
  check("unpinning removes its icon: only the hub icon is left", #sim.live() == 1)
  check("unpinned survives a reload", (function() boot(); return #sim.live() == 1 end)())
  click("Alpha", "Show in Menu Bar")
  check("pinning adds an icon", #sim.live() == 2 and sim.live()[2].autosaveName == "vibe-toolkit.alpha")
  click("Alpha", "Show in Menu Bar")
end

-- ---------- 2b. a tool that keeps a quiet part going while paused: pause() ----------
do
  newHome()
  PAUSES = { delta = true }
  mktool("delta", "Delta", { pause = true })
  mktool("epsilon", "Epsilon", { pause = true })  -- can pause, but has no pause()
  boot()
  under("Delta")[1].fn()
  check("paused: a tool with pause() gets pause(), not stop()", logged("delta:pause") and not logged("delta:stop"))
  check("…and its row says it's paused, like any other", row("Delta").title:find("Paused until", 1, true) ~= nil, row("Delta").title)
  under("Epsilon")[1].fn()
  check("…a tool without pause() still gets stop()", logged("epsilon:stop"))
  boot()
  check("reloaded during the pause: pause() again, not start()", logged("delta:pause") and not logged("delta:start"))
  click("Delta", "Turn Off")
  check("Turn Off while paused: stop()", logged("delta:stop"))
  LOG = {}; click("Delta", "Turn On")
  check("Turn On: start()", logged("delta:start"))
  under("Delta")[1].fn(); LOG = {}
  sim.advance(3600 + 10)
  check("when the hour is up: start(), with no stop() in between", logged("delta:start") and not logged("delta:stop"))
  click("Delta", "Turn Off"); boot()
  check("turned off, then reloaded: none of them is called", not (logged("delta:pause") or logged("delta:stop") or logged("delta:start")))
  PAUSES = nil
end

-- ---------- 3. one broken tool doesn't stop the others ----------
do
  newHome()
  mktool("alpha", "Alpha")
  mktool("broken", "Broken", { body = "local x = = 1" })
  mktool("crashy", "Crashy", { body = "local M = {}; function M.start() error('no mic') end; function M.stop() end; return M" })
  mktool("junk", "Junk", { body = "return 42" })
  mktool("gamma", "Gamma")
  mktool("someapp", "Some App", { kind = "app" })
  write(ROOT .. "/config/gamma.lua", "return {")
  write(ROOT .. "/config/alpha.lua", "return { speed = 3 }")
  boot()
  check("the good tools still start", logged("alpha:start") and logged("gamma:start"))
  check("a syntax error: row says it didn't load", row("Broken").title == "Broken · Didn't load")
  check("…the reason is in its menu, with the console", sim.find(menu(), "Broken", "didn't load:") and sim.find(menu(), "Broken", "Show Hammerspoon Console"))
  check("…and reported for vibe-toolkit status", tostring(store["vibeToolkit.broken.loaded"]):find("^error: didn't load") ~= nil, store["vibeToolkit.broken.loaded"])
  check("…its Uninstall is still there", sim.find(menu(), "Broken", "Uninstall Broken…") ~= nil)
  check("start() failing: didn't load, with the reason", row("Crashy").title == "Crashy · Didn't load"
    and sim.find(menu(), "Crashy", "couldn't start:") ~= nil)
  check("a module that returns junk: didn't load", row("Junk").title == "Junk · Didn't load")
  check("a broken tool doesn't put a dot on the bag (its row says what's wrong)", kinds(hubItem().icon) == "")
  check("your settings reach the tool", CONFIGS.alpha.speed == 3)
  check("a broken settings file: defaults, and the menu says so", next(CONFIGS.gamma) == nil
    and sim.find(menu(), "Gamma", "Your settings file has an error") ~= nil)
  FAILSTATUS.gamma = true
  check("status() failing doesn't break the menu", sim.find(menu(), "Gamma", "Turn Off") ~= nil)
  FAILSTATUS.gamma = nil
  check("an app tool it can't control (no control= in tool.conf) isn't listed", row("Some App") == nil)
end

-- ---------- 3b. order, a stale pause, an empty module ----------
do
  newHome()
  mktool("zeta", "Aardvark"); mktool("alpha", "Alpha")
  mktool("hollow", "Hollow", { body = "return {}" })
  boot()
  check("rows are sorted by name, not folder", menu()[1].title == "Aardvark" and menu()[2].title == "Alpha", menu()[1].title)
  check("a module without start/stop didn't load", row("Hollow").title == "Hollow · Didn't load")
  store["vibeToolkit.alpha.pausedUntil"] = os.time() - 600  -- the pause ran out while Hammerspoon wasn't running
  boot()
  check("a pause that ran out while Hammerspoon was closed: started at load", logged("alpha:start") and row("Alpha").title == "Alpha")
end

-- ---------- 4. Hammerspoon's own icon ----------
do
  newHome(); write(CONFIGDIR .. "/.vibe-toolkit-installed-hammerspoon", "")
  boot()
  check("Vibe Toolkit installed Hammerspoon: its own icon is hidden", sim.menuIcon == false)
end

-- ---------- 5. Accessibility ----------
do
  newHome(); mktool("alpha", "Alpha", { accessibility = "yes" })
  boot({ ax = false })
  local first = menu()[1]
  check("no permission: the first item says what to do", first.title == "Allow Hammerspoon in Accessibility Settings…")
  first.fn()
  local t = sim.tasks[#sim.tasks]
  check("…and opens that settings page", t.path == "/usr/bin/open" and t.args[1]:find("Privacy_Accessibility", 1, true))
  check("…reported for vibe-toolkit status", store["vibeToolkit.accessibility"] == false)
  sim.ax = true; sim.advance(5)
  check("permission given: Hammerspoon reloads so the tools work", sim.reloads == 1 and store["vibeToolkit.accessibility"] == true)
  newHome(); mktool("alpha", "Alpha")
  boot({ ax = false })
  check("no tool needs it: no item", menu()[1].title == "Alpha")
end

-- ---------- 6. settings, uninstall and the footer ----------
do
  newHome(); mktool("alpha", "Alpha"); mktool("beta", "Beta")
  boot()
  local cfgPath = ROOT .. "/config/alpha.lua"

  local w = sim.watchers[1]
  check("the settings folder is watched", w and w.on and w.path == ROOT .. "/config")
  w.fn({ ROOT .. "/config/.alpha.lua.swp" }); sim.advance(1)
  check("editor temp files don't reload", sim.reloads == 0)
  write(cfgPath, "return { speed = “fast” }")  -- TextEdit's curly quotes
  w.fn({ cfgPath }); sim.advance(1)
  check("a settings file with a mistake isn't applied", sim.reloads == 0)
  check("…and you're told where", (sim.alerts[#sim.alerts] or ""):find("^Alpha: your settings have a mistake on line 1, so they weren't applied %(") ~= nil, sim.alerts[#sim.alerts])
  write(cfgPath, "return { speed = 3 }")
  w.fn({ cfgPath }); w.fn({ cfgPath }); sim.advance(1)
  check("saving a good settings file reloads once", sim.reloads == 1)
  boot()
  check("…and says the settings were applied", sim.alerts[#sim.alerts] == "Settings applied")

  sim.dialogAnswer = "Cancel"
  click("Alpha", "Uninstall Alpha…")
  check("Uninstall asks first; Cancel does nothing", sim.dialogs[1] == "Uninstall Alpha?" and terminalCommand() == nil)
  check("vibe-toolkit can ask the hub to take Hammerspoon out of login items", sim.urls["vibe-toolkit-autolaunch-off"] ~= nil)
  sim.urls["vibe-toolkit-autolaunch-off"]()
  check("…which it does", sim.autoLaunch == false)
  sim.dialogAnswer = "Uninstall"
  click("Alpha", "Uninstall Alpha…")
  local cmd = terminalCommand() or ""
  check("Uninstall runs vibe-toolkit in Terminal, so you see the checks",
    cmd:find("/vibe-toolkit/vibe-toolkit' uninstall alpha", 1, true) ~= nil, cmd)
  click("Vibe Toolkit", "Uninstall Vibe Toolkit…")
  check("Uninstall Vibe Toolkit… removes everything", (terminalCommand() or ""):find("uninstall --all", 1, true) ~= nil)
  click("Vibe Toolkit", "Update…")
  check("Update… runs vibe-toolkit update", (terminalCommand() or ""):find("' update", 1, true) ~= nil)
  click("Vibe Toolkit", "Status…")
  check("Status… runs vibe-toolkit status", (terminalCommand() or ""):find("' status", 1, true) ~= nil)
  click("Vibe Toolkit", "Reload"); click("Vibe Toolkit", "Hammerspoon Console")
  check("Reload and Console", sim.reloads == 1 and sim.consoleOpened == 1)
  click("Alpha", "alpha option")
  check("a tool's own items work from the hub", logged("alpha:option"))
end

-- ---------- 6b. menus that can't break ----------
do
  newHome(); mktool("alpha", "Alpha"); mktool("only", "Only")
  write(ROOT .. "/tools/alpha/alpha.lua", (read(ROOT .. "/tools/alpha/alpha.lua"):gsub("function M.menu%(%) return .- end\n",
    'function M.menu() return { { title = "Good", fn = function() end }, { fn = function() end }, 42, { title = "Bad fn", fn = "x" }, { title = "Sub", menu = { {}, { title = "Deep" } } } } end\n')))
  boot()
  local items = menu()
  check("a tool's items without a title are left out", sim.find(items, "Alpha", "Good") and #sim.find(items, "Alpha", "Sub").menu == 1)
  check("…and an fn that isn't a function is dropped", sim.find(items, "Alpha", "Bad fn").fn == nil)
  local realGet = hs.settings.get
  hs.settings.get = function() error("boom") end
  items = menu()
  hs.settings.get = realGet
  check("if the menu can't be built, you still get Console, Reload and Uninstall",
    items[1].title == "Vibe Toolkit couldn't build this menu" and sim.find(items, "Show Hammerspoon Console") and sim.find(items, "Reload") and sim.find(items, "Uninstall Vibe Toolkit…"))
  hs.canvas.new = function() error("no canvas") end
  items = menu()
  check("an icon that can't be drawn just leaves the row without one", items[1].title == "Alpha" and items[1].image == nil)

  newHome(); mktool("only", "Only"); write(CONFIGDIR .. "/.vibe-toolkit-installed-hammerspoon", "")
  boot(); sim.dialogAnswer = "Cancel"
  click("Only", "Uninstall Only…")
  check("uninstalling the last tool says the menu and Hammerspoon go too",
    (sim.dialogInfo[1] or ""):find("It's the last tool that runs in Vibe Toolkit's menu, so the menu goes too, and so does Hammerspoon", 1, true) ~= nil, sim.dialogInfo[1])
  newHome(); mktool("one", "One"); mktool("two", "Two")
  boot(); sim.dialogAnswer = "Cancel"
  click("One", "Uninstall One…")
  check("…while with others left, they stay", sim.dialogInfo[1] == "Removes it and everything it added to this Mac. The other tools stay.", sim.dialogInfo[1])
end

-- ---------- 7. the real tools, installed the way vibe-toolkit installs them ----------
do
  newHome()
  for _, id in ipairs({ "typing-nag", "language-fix", "look-away" }) do
    local src, dst = REPO .. "/tools/" .. id, ROOT .. "/tools/" .. id
    local files = read(src .. "/tool.conf"):match("\nfiles=([^\n]*)")
    sh("mkdir -p '" .. dst .. "'")
    for f in files:gmatch("%S+") do sh("cp -R '" .. src .. "/" .. f .. "' '" .. dst .. "/'") end
    write(dst .. "/tool.conf", read(src .. "/tool.conf") .. "version=9.9\n")
    sh("cp '" .. src .. "/config.lua' '" .. ROOT .. "/config/" .. id .. ".lua'")
  end
  quiet = false
  boot()
  quiet = true
  local items = menu()
  check("real tools: all three load", store["vibeToolkit.typing-nag.loaded"] == "ok" and store["vibeToolkit.language-fix.loaded"] == "ok"
    and store["vibeToolkit.look-away.loaded"] == "ok",
    tostring(store["vibeToolkit.typing-nag.loaded"]) .. " / " .. tostring(store["vibeToolkit.language-fix.loaded"])
    .. " / " .. tostring(store["vibeToolkit.look-away.loaded"]))
  check("real tools: listed by name", items[1].title == "Language Fix" and items[2].title == "Look Away" and items[3].title == "Typing Nag")
  check("real tools: nothing has its own icon by default: only the bag", #sim.live() == 1)
  check("real tools: Typing Nag's own items", sim.find(items, "Typing Nag", "Sound", "club-bonk") and sim.find(items, "Typing Nag", "Voice Escalation")
    and sim.find(items, "Typing Nag", "Nag After", "60 Characters").checked and sim.find(items, "Typing Nag", "Show Count in Menu Bar").checked == false)
  check("real tools: Language Fix's status", sim.find(items, "Language Fix", "Select text, then press ⌘'") ~= nil)
  check("real tools: Language Fix's own setting", sim.find(items, "Language Fix", "Switch Keyboard Language Too").checked == true)
  check("real tools: Language Fix has no menu bar icon item", sim.find(items, "Language Fix", "Menu Bar") == nil)
  check("real tools: Language Fix's shortcut is on", sim.hotkeys[1].on == true)
  check("real tools: each row has its tool's icon", items[1].image ~= nil and items[2].image ~= nil and items[3].image ~= nil)
  check("real tools: Look Away's status and own items", sim.find(items, "Look Away", "Next break in 20 min") ~= nil
    and sim.find(items, "Look Away", "Take a Break Now") ~= nil and sim.find(items, "Look Away", "Chime When Done").checked == true)
  check("real tools: Look Away's How It Works", sim.find(items, "Look Away", "How It Works", "Return skips a break") ~= nil)
  check("real tools: Look Away's Break Every and Break Length", sim.find(items, "Look Away", "Break Every", "20 Minutes").checked == true
    and sim.find(items, "Look Away", "Break Length", "20 Seconds").checked == true)
  check("real tools: Look Away has no quick actions and can't pause", #under("Look Away") == 0 and not sim.find(items, "Look Away", "Pause"))
  click("Look Away", "Take a Break Now")
  check("real tools: Take a Break Now dims the screen", #sim.visible() == 2 and sim.hotkeys[2].key == "return" and sim.hotkeys[2].on == true)
  local played = #sim.played
  sim.advance(23)
  check("real tools: …and the break ends with the chime", #sim.visible() == 0 and sim.hotkeys[2].on == false
    and #sim.played == played + 1 and sim.played[#sim.played]:find("look%-away/sounds/chime%.mp3$") ~= nil)
  click("Look Away", "Turn Off")
  check("real tools: Look Away off says Off, without its own status", sim.find(menu(), "Look Away", "Off") ~= nil
    and sim.find(menu(), "Look Away", "Next break") == nil)
  click("Look Away", "Turn On")
  sim.type(("x"):rep(60))
  check("real tools: Typing Nag nags", #sim.alerts == 1)
  click("Typing Nag", "Show Count in Menu Bar")
  check("real tools: Show Count in Menu Bar adds its icon, with the count", #sim.live() == 2 and kinds(sim.live()[2].icon) == "text,image")
  check("real tools: Typing Nag's Pause for 1 Hour is right under its row", under("Typing Nag")[1].title == "Pause for 1 Hour")
  check("real tools: Language Fix can't pause", #under("Language Fix") == 0 and not sim.find(menu(), "Language Fix", "Pause"))
  under("Typing Nag")[1].fn()
  sim.type(("x"):rep(100)); sim.advance(5)
  check("real tools: paused Typing Nag is quiet", #sim.alerts == 1)
  check("real tools: …but still counts your typing for its table", sim.taps[1].on == true and store["typingNag.chars"] == 160,
    store["typingNag.chars"])
  check("real tools: …and its icon is greyed without the count", kinds(sim.live()[2].icon) == "")
  click("Language Fix", "Turn Off")
  check("real tools: Language Fix off releases ⌘'", sim.hotkeys[1].on == false)
  click("Language Fix", "Switch Keyboard Language Too")
  check("real tools: Language Fix's setting is saved", store["languageFix.switchLayout"] == false
    and sim.find(menu(), "Language Fix", "Switch Keyboard Language Too").checked == false)
  under("Typing Nag")[1].fn(); click("Typing Nag", "Nag After", "40 Characters")
  sim.advance(5); sim.type(("x"):rep(40))
  check("real tools: Nag After 40 nags at 40 characters", #sim.alerts == 2 and store["typingNag.threshold"] == 40)
  under("Typing Nag")[1].fn(); click("Typing Nag", "Turn Off")
  local counted = store["typingNag.chars"]
  sim.type(("x"):rep(50)); sim.advance(5)
  check("real tools: Turn Off, even while paused, stops the counting too", sim.taps[1].on == false and store["typingNag.chars"] == counted)
  click("Typing Nag", "Turn On")
  click("Typing Nag", "Show Count in Menu Bar")
  check("real tools: turned off again → only the bag", #sim.live() == 1)
end

-- ---------- 8. an app tool (like Telegram Mic Fix) in the bag ----------
-- A fake app that answers the hub the way telegram-mic-fix 1.5 does.
local APP
local function fakeApp(o)
  APP = { running = true, enabled = true, mic = true, lines = "Waiting for Telegram\nJOUNIVO USB: needs the fix in Telegram",
    got = {}, hold = false, held = {} }
  for k, v in pairs(o or {}) do APP[k] = v end
  return function(sim)
    sim.onPost = function(name, info)
      if name ~= "local.fake-app.command" then return end
      APP.got[#APP.got + 1] = info.action
      if not APP.running then return end
      if info.action == "on" then APP.enabled = true elseif info.action == "off" then APP.enabled = false end
      local reply = { enabled = APP.enabled and "1" or "0", micAllowed = APP.mic and "1" or "0", lines = APP.lines, version = "1.5" }
      if APP.hold then APP.held[#APP.held + 1] = reply else sim.deliver("local.fake-app.state", reply) end
    end
  end
end
local function appSays(o)  -- the app posts its state by itself (e.g. you used its own menu)
  local r = { enabled = APP.enabled and "1" or "0", micAllowed = APP.mic and "1" or "0", lines = APP.lines, version = "1.5" }
  for k, v in pairs(o or {}) do r[k] = v end
  sim.deliver("local.fake-app.state", r)
end
local function got(action) for _, a in ipairs(APP.got) do if a == action then return true end end return false end
local function mkapp()
  local dir = ROOT .. "/tools/fake-app"
  sh("mkdir -p '" .. dir .. "/icons' && cp " .. REPO .. "/tools/typing-nag/icons/*.png '" .. dir .. "/icons/'")
  write(dir .. "/tool.conf", "name=Fake App\nkind=app\nversion=1.4\ncontrol=local.fake-app\n")
end
do
  newHome(); mktool("alpha", "Alpha"); mkapp()
  boot({ app = fakeApp({ running = false }) })
  check("app: asks the app what it's doing at load", got("status"))
  check("app: an app that doesn't answer isn't listed", row("Fake App") == nil and #sim.live() == 1)
  sim.advance(4)
  check("app: the heartbeat doesn't claim it", sim.lastPosted("local.vibe-toolkit.hub").info.showing == "")

  boot({ app = fakeApp() })
  local r = row("Fake App")
  check("app: once it answers, it has a row with its icon", r ~= nil and r.title == "Fake App" and r.image ~= nil)
  check("app: told at once that the hub shows it", sim.lastPosted("local.vibe-toolkit.hub").info.showing == "fake-app")
  check("app: its status lines", sim.find(menu(), "Fake App", "Waiting for Telegram") and sim.find(menu(), "Fake App", "JOUNIVO USB: needs the fix in Telegram"))
  check("app: its version comes from the app", sim.find(menu(), "Fake App", "Version 1.5") ~= nil)
  check("app: Turn Off, Show Log, Uninstall; no Pause, nothing under its row",
    not sim.find(menu(), "Fake App", "Pause") and #under("Fake App") == 0 and sim.find(menu(), "Fake App", "Turn Off") and sim.find(menu(), "Fake App", "Show Log")
    and sim.find(menu(), "Fake App", "Uninstall Fake App…") and not sim.find(menu(), "Fake App", "Menu Bar")
    and not sim.find(menu(), "Fake App", "Allow Microphone"))
  check("app: nothing sent at load beyond asking", #APP.got == 1)
  local n = #sim.posted
  sim.advance(20)
  check("app: a heartbeat every 20 s", #sim.posted > n and sim.lastPosted("local.vibe-toolkit.hub").info.showing == "fake-app")

  click("Fake App", "Show Log")
  check("app: Show Log asks the app", APP.got[#APP.got] == "showLog")
  click("Fake App", "Turn Off")
  check("app: Turn Off", APP.enabled == false and row("Fake App").title == "Fake App · Off")
  click("Fake App", "Turn On")
  check("app: Turn On", APP.enabled == true and row("Fake App").title == "Fake App")

  APP.enabled = false; appSays()
  check("app: turned off in the app itself → Off in the bag", row("Fake App").title == "Fake App · Off")
  check("…which doesn't put a dot on the bag", kinds(hubItem().icon) == "")
  APP.enabled = true; appSays()
  check("app: turned on in the app itself → on in the bag", row("Fake App").title == "Fake App")

  APP.enabled = false; appSays()
  APP.got = {}
  boot({ app = fakeApp({ enabled = false }) })
  check("app: a reload never overrides what the app is set to", not got("on") and row("Fake App").title == "Fake App · Off")

  APP.enabled = true; appSays()
  APP.hold = true
  click("Fake App", "Turn Off")
  appSays({ enabled = "1" })  -- sent before the app got "off"
  check("app: an answer from before our command doesn't undo it", row("Fake App").title == "Fake App · Off")
  sim.deliver("local.fake-app.state", APP.held[#APP.held])
  check("app: …and the real answer keeps it off", row("Fake App").title == "Fake App · Off" and APP.enabled == false)
  APP.hold = false
  click("Fake App", "Turn On")

  APP.mic = false; appSays()
  check("app: no microphone access → it offers to fix that", sim.find(menu(), "Fake App", "Allow Microphone Access…") ~= nil)
  click("Fake App", "Allow Microphone Access…")
  check("app: …by asking the app", APP.got[#APP.got] == "allowMic")
  APP.mic = true; appSays()


  sim.dialogAnswer = "Cancel"
  click("Fake App", "Uninstall Fake App…")
  check("app: uninstalling it leaves the rest", sim.dialogInfo[#sim.dialogInfo] == "Removes it and everything it added to this Mac. The other tools stay.")
  click("Alpha", "Uninstall Alpha…")
  check("app: uninstalling the last Hammerspoon tool says the app gets its own icon back",
    (sim.dialogInfo[#sim.dialogInfo] or ""):find("so the menu goes too. Fake App goes back to its own menu bar icon.", 1, true) ~= nil, sim.dialogInfo[#sim.dialogInfo])
  sim.dialogAnswer = "Uninstall"
  click("Fake App", "Uninstall Fake App…")
  check("app: Uninstall runs vibe-toolkit for it", (terminalCommand() or ""):find("' uninstall fake-app", 1, true) ~= nil)
  check("app: it doesn't count for Accessibility", menu()[1].title ~= "Allow Hammerspoon in Accessibility Settings…")
end

say(("hub: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
