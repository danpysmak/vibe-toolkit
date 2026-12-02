-- Simulator tests for hub.lua on the strict fake Hammerspoon (test/hs-stub.lua): the menu, on /
-- paused / off for each tool, Pause All, pinning, a tool that fails to load, Accessibility,
-- settings files, and the real typing-nag and language-fix loaded the way they're installed.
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
LOG, BADGE, FAILSTATUS = {}, {}, {}
local FAKE = [[
local ctx = ...
local M = {}
function M.start() LOG[#LOG + 1] = ctx.id .. ":start" end
function M.stop() LOG[#LOG + 1] = ctx.id .. ":stop" end
function M.status() if FAILSTATUS[ctx.id] then error("status broke") end return ctx.id .. " is fine" end
function M.badge() return BADGE[ctx.id] end
function M.menu() return { { title = ctx.id .. " option", fn = function() LOG[#LOG + 1] = ctx.id .. ":option" end } } end
CONFIGS = CONFIGS or {}; CONFIGS[ctx.id] = ctx.config
return M
]]
local function mktool(id, name, opts)
  opts = opts or {}
  local dir = ROOT .. "/tools/" .. id
  sh("mkdir -p '" .. dir .. "'")
  write(dir .. "/tool.conf", ("name=%s\nkind=%s\nversion=%s\npinned=%s\naccessibility=%s\n%s")
    :format(name, opts.kind or "hammerspoon", opts.version or "2.0", opts.pinned or "no", opts.accessibility or "no",
      opts.pin and ("pin=" .. opts.pin .. "\n") or ""))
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

-- ---------- 2. two tools: on, paused, off ----------
do
  newHome()
  mktool("alpha", "Alpha", { icons = true, pin = "Show in Menu Bar" })
  mktool("beta", "Beta", { pinned = "yes", icons = true, pin = "Show in Menu Bar" })
  mktool("gamma", "Gamma")
  boot()
  check("both tools started", logged("alpha:start") and logged("beta:start"))
  check("each reports it loaded", store["vibeToolkit.alpha.loaded"] == "ok" and store["vibeToolkit.beta.loaded"] == "ok")
  local items = menu()
  check("rows in name order, plain names while on", items[1].title == "Alpha" and items[2].title == "Beta", items[1].title)
  check("rows have the tool's icon, centred in a fixed box", items[1].image and items[1].image:size().w == 18 and items[1].image:template() == true)
  check("submenu: status first", items[1].menu[1].title == "alpha is fine" and items[1].menu[1].disabled)
  check("submenu: Pause and Turn Off",
    sim.find(items, "Alpha", "Pause for 1 Hour") and sim.find(items, "Alpha", "Turn Off"))
  check("submenu: the tool's own items", sim.find(items, "Alpha", "alpha option") ~= nil)
  check("submenu: its own icon item (it has one), uninstall, version",
    sim.find(items, "Alpha", "Show in Menu Bar") and sim.find(items, "Alpha", "Uninstall Alpha…") and sim.find(items, "Alpha", "Version 2.0"))
  check("no generic Edit Settings… item", sim.find(items, "Alpha", "Edit Settings") == nil)
  check("a tool with nothing to show in the menu bar has no item for it", sim.find(items, "Gamma", "Show in Menu Bar") == nil
    and sim.find(items, "Gamma", "Uninstall Gamma…") ~= nil)
  check("Pause All offered, Resume All not", sim.find(items, "Pause All for 1 Hour") and not sim.find(items, "Resume All"))
  check("hub icon: no dot while everything's on", kinds(hubItem().icon) == "", kinds(hubItem().icon))

  -- pinned
  local pins = sim.live()
  check("Beta is pinned: its own icon next to the hub's", #pins == 2 and pins[2].autosaveName == "vibe-toolkit.beta")
  local pinItems = sim.open(pins[2])
  check("its icon opens the same menu as its row", pinItems[1].title == "beta is fine" and sim.find(pinItems, "Show in Menu Bar").checked == true)
  BADGE.beta = "3"; H.refresh()
  check("a tool's badge is drawn next to its icon", kinds(pins[2].icon) == "text,image", kinds(pins[2].icon))
  check("tooltip carries the status", pins[2].tooltip == "Beta: beta is fine", pins[2].tooltip)

  -- pause
  click("Alpha", "Pause for 1 Hour")
  check("Pause stops the tool", logged("alpha:stop"))
  check("row shows until when", row("Alpha").title == "Alpha · Paused until 11:00", row("Alpha").title)
  check("submenu: Resume Now and Turn Off", sim.find(menu(), "Alpha", "Resume Now") and sim.find(menu(), "Alpha", "Turn Off"))
  check("submenu says paused until", sim.find(menu(), "Alpha", "Paused until 11:00") ~= nil)
  check("hub icon gets a dot while something's not running", kinds(hubItem().icon) == "image,circle", kinds(hubItem().icon))
  local img = hubItem().icon
  local dot = elements(img)[2]
  check("the dot fits inside the icon image (not clipped)", dot.center.x + dot.radius <= img:size().w and dot.center.y - dot.radius >= 0,
    ("dot right edge %.1f, image width %.1f"):format(dot.center.x + dot.radius, img:size().w))
  check("hub tooltip names it", hubItem().tooltip == "Vibe Toolkit: Alpha not running", hubItem().tooltip)
  check("Resume All now offered", sim.find(menu(), "Resume All") ~= nil)
  LOG = {}
  sim.advance(3600 + 5)
  check("after an hour it starts again", logged("alpha:start"))
  check("…says so", sim.alerts[#sim.alerts] == "Alpha is back on.", sim.alerts[#sim.alerts])
  check("…and the row is plain again", row("Alpha").title == "Alpha")

  -- a pause survives a reload
  click("Alpha", "Pause for 1 Hour")
  boot()
  check("paused across a reload: not started", not logged("alpha:start") and logged("beta:start"))
  click("Alpha", "Resume Now")
  check("Resume Now starts it", logged("alpha:start") and row("Alpha").title == "Alpha")

  -- off
  click("Beta", "Turn Off")
  check("Turn Off stops it", logged("beta:stop") and row("Beta").title == "Beta · Off")
  check("submenu offers only Turn On", sim.find(menu(), "Beta", "Turn On") and not sim.find(menu(), "Beta", "Pause for 1 Hour"))
  check("its pinned icon is greyed, with no number", kinds(sim.live()[2].icon) == "" and sim.live()[2].icon._info().from:match("off%.png$"))
  sim.advance(7200)
  check("off stays off (no timer)", row("Beta").title == "Beta · Off")
  boot()
  check("off survives a reload", not logged("beta:start") and row("Beta").title == "Beta · Off")
  click("Beta", "Turn On")
  check("Turn On starts it", logged("beta:start") and row("Beta").title == "Beta")

  -- pause all
  LOG = {}
  click("Pause All for 1 Hour")
  check("Pause All stops every tool", logged("alpha:stop") and logged("beta:stop"))
  check("hub icon greyed (no dot) when nothing runs", hubItem().icon._info().from:match("off%.png$") and kinds(hubItem().icon) == "")
  check("only Resume All offered", sim.find(menu(), "Resume All") and not sim.find(menu(), "Pause All"))
  sim.advance(3600 + 5)
  check("they come back together, one message", sim.alerts[#sim.alerts] == "Alpha, Beta and Gamma are back on.", sim.alerts[#sim.alerts])
  click("Pause All for 1 Hour"); click("Resume All")
  check("Resume All starts them", row("Alpha").title == "Alpha" and row("Beta").title == "Beta")
  click("Beta", "Turn Off"); click("Pause All for 1 Hour"); click("Resume All")
  check("Pause All / Resume All leave a tool you turned off alone", row("Beta").title == "Beta · Off" and row("Alpha").title == "Alpha")
  click("Beta", "Turn On")

  -- pinning
  click("Beta", "Show in Menu Bar")
  check("unpinning removes its icon: only the hub icon is left", #sim.live() == 1)
  check("unpinned survives a reload", (function() boot(); return #sim.live() == 1 end)())
  click("Alpha", "Show in Menu Bar")
  check("pinning adds an icon", #sim.live() == 2 and sim.live()[2].autosaveName == "vibe-toolkit.alpha")
  click("Alpha", "Show in Menu Bar")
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
  check("broken tools leave the hub icon with a dot", kinds(hubItem().icon) == "image,circle")
  check("your settings reach the tool", CONFIGS.alpha.speed == 3)
  check("a broken settings file: defaults, and the menu says so", next(CONFIGS.gamma) == nil
    and sim.find(menu(), "Gamma", "Your settings file has an error") ~= nil)
  FAILSTATUS.gamma = true
  check("status() failing doesn't break the menu", sim.find(menu(), "Gamma", "Pause for 1 Hour") ~= nil)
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
  for _, id in ipairs({ "typing-nag", "language-fix" }) do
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
  check("real tools: both load", store["vibeToolkit.typing-nag.loaded"] == "ok" and store["vibeToolkit.language-fix.loaded"] == "ok",
    tostring(store["vibeToolkit.typing-nag.loaded"]) .. " / " .. tostring(store["vibeToolkit.language-fix.loaded"]))
  check("real tools: listed by name", items[1].title == "Language Fix" and items[2].title == "Typing Nag")
  check("real tools: nothing has its own icon by default: only the bag", #sim.live() == 1)
  check("real tools: Typing Nag's own items", sim.find(items, "Typing Nag", "Sound", "club-bonk") and sim.find(items, "Typing Nag", "Voice Escalation")
    and sim.find(items, "Typing Nag", "Nag After", "60 Characters").checked and sim.find(items, "Typing Nag", "Show Count in Menu Bar").checked == false)
  check("real tools: Language Fix's status", sim.find(items, "Language Fix", "Select text, then press ⌘'") ~= nil)
  check("real tools: Language Fix's own setting", sim.find(items, "Language Fix", "Switch Keyboard Language Too").checked == true)
  check("real tools: Language Fix has no menu bar icon item", sim.find(items, "Language Fix", "Menu Bar") == nil)
  check("real tools: Language Fix's shortcut is on", sim.hotkeys[1].on == true)
  check("real tools: each row has its tool's icon", items[1].image ~= nil and items[2].image ~= nil)
  sim.type(("x"):rep(60))
  check("real tools: Typing Nag nags", #sim.alerts == 1)
  click("Typing Nag", "Show Count in Menu Bar")
  check("real tools: Show Count in Menu Bar adds its icon, with the count", #sim.live() == 2 and kinds(sim.live()[2].icon) == "text,image")
  click("Typing Nag", "Pause for 1 Hour")
  sim.type(("x"):rep(100))
  check("real tools: paused Typing Nag is quiet", #sim.alerts == 1 and sim.taps[1].on == false)
  check("real tools: …and its icon is greyed without the count", kinds(sim.live()[2].icon) == "")
  click("Language Fix", "Turn Off")
  check("real tools: Language Fix off releases ⌘'", sim.hotkeys[1].on == false)
  click("Language Fix", "Switch Keyboard Language Too")
  check("real tools: Language Fix's setting is saved", store["languageFix.switchLayout"] == false
    and sim.find(menu(), "Language Fix", "Switch Keyboard Language Too").checked == false)
  click("Typing Nag", "Resume Now"); click("Typing Nag", "Nag After", "40 Characters")
  sim.advance(5); sim.type(("x"):rep(40))
  check("real tools: Nag After 40 nags at 40 characters", #sim.alerts == 2 and store["typingNag.threshold"] == 40)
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
  check("app: Pause, Turn Off, Show Log, Uninstall; nothing else",
    sim.find(menu(), "Fake App", "Pause for 1 Hour") and sim.find(menu(), "Fake App", "Turn Off") and sim.find(menu(), "Fake App", "Show Log")
    and sim.find(menu(), "Fake App", "Uninstall Fake App…") and not sim.find(menu(), "Fake App", "Menu Bar")
    and not sim.find(menu(), "Fake App", "Allow Microphone"))
  check("app: nothing sent at load beyond asking", #APP.got == 1)
  local n = #sim.posted
  sim.advance(20)
  check("app: a heartbeat every 20 s", #sim.posted > n and sim.lastPosted("local.vibe-toolkit.hub").info.showing == "fake-app")

  click("Fake App", "Show Log")
  check("app: Show Log asks the app", APP.got[#APP.got] == "showLog")
  click("Fake App", "Pause for 1 Hour")
  check("app: Pause turns the app off", APP.enabled == false and row("Fake App").title:find("^Fake App · Paused until") ~= nil)
  sim.advance(3600 + 5)
  check("app: after an hour it's turned back on", APP.enabled == true and row("Fake App").title == "Fake App")
  click("Fake App", "Turn Off")
  check("app: Turn Off", APP.enabled == false and row("Fake App").title == "Fake App · Off")
  click("Fake App", "Turn On")
  check("app: Turn On", APP.enabled == true and row("Fake App").title == "Fake App")

  APP.enabled = false; appSays()
  check("app: turned off in the app itself → Off in the bag", row("Fake App").title == "Fake App · Off")
  click("Fake App", "Turn On"); click("Fake App", "Pause for 1 Hour")
  APP.enabled = true; appSays()
  check("app: turned on in the app itself ends a pause", row("Fake App").title == "Fake App" and store["vibeToolkit.fake-app.pausedUntil"] == nil)

  APP.enabled = false; appSays()
  APP.got = {}
  boot({ app = fakeApp({ enabled = false }) })
  check("app: a reload never overrides what the app is set to", not got("on") and row("Fake App").title == "Fake App · Off")

  APP.enabled = true; appSays()
  APP.hold = true
  click("Fake App", "Pause for 1 Hour")
  appSays({ enabled = "1" })  -- sent before the app got "off"
  check("app: an answer from before our command doesn't undo it", row("Fake App").title:find("Paused until") ~= nil)
  sim.deliver("local.fake-app.state", APP.held[#APP.held])
  check("app: …and the real answer keeps it paused", row("Fake App").title:find("Paused until") ~= nil and APP.enabled == false)
  APP.hold = false
  click("Fake App", "Resume Now")

  APP.mic = false; appSays()
  check("app: no microphone access → it offers to fix that", sim.find(menu(), "Fake App", "Allow Microphone Access…") ~= nil)
  click("Fake App", "Allow Microphone Access…")
  check("app: …by asking the app", APP.got[#APP.got] == "allowMic")
  APP.mic = true; appSays()

  click("Pause All for 1 Hour")
  check("app: Pause All includes it", APP.enabled == false)
  click("Resume All")
  check("app: Resume All too", APP.enabled == true)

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
