-- Simulator tests for look-away.lua on the strict fake Hammerspoon (test/hs-stub.lua): when a
-- break comes (20 minutes of screen time, a pause in typing, not during a video call, not after
-- stepping away), what it draws, the horizon line, Return, the hint, the chime, sleep and lock,
-- several displays, the menu, Break Every and Break Length, How It Works and the settings file.
-- Run from the repo: lua tools/look-away/test/test.lua
local DIR = arg[0]:match("^(.*)/test/[^/]+$") or "."
local stub = dofile(DIR .. "/../../test/hs-stub.lua")
local pass, fail = 0, 0
local function check(name, cond, detail)
  if cond then pass = pass + 1 else
    fail = fail + 1
    print("FAIL  " .. name .. (detail ~= nil and ("  →  " .. tostring(detail)) or ""))
  end
end

local CHIME = DIR .. "/sounds/chime.mp3"
local hs, sim, M

-- A fresh fake Mac with Look Away loaded (and on, unless start == false).
local function fresh(config, opts)
  opts = opts or {}
  hs, sim = stub.new()
  if opts.screens then sim.screens = opts.screens end
  if opts.settings then for k, v in pairs(opts.settings) do sim.settings[k] = v end end
  M = assert(loadfile(DIR .. "/look-away.lua"))({ id = "look-away", name = "Look Away", version = "test",
    dir = DIR, config = config or {}, refresh = function() end, pauseUntil = function() end })
  if opts.start ~= false then M.start() end
end

-- Working at the Mac: some input every few seconds, for this many seconds.
local function work(seconds)
  local stop = sim.clock + seconds
  while sim.clock < stop do sim.touch(); sim.advance(math.min(3, stop - sim.clock)) end
end
local function status() return M.status()[1] end
local function hotkey(key) for _, h in ipairs(sim.hotkeys) do if h.key == key then return h end end end
local function skip() return hotkey("return") end  -- the keypad's Enter is checked along with it
local function skipOn(on) return skip().on == on and hotkey("padenter").on == on end
local function chimes() local n = 0; for _, p in ipairs(sim.played) do if p == CHIME then n = n + 1 end end return n end
local function textOf(c) for _, e in ipairs(c.elements) do if e.type == "text" then return e.text end end end
-- What's on screen: the dimmed backgrounds, the horizon lines and the hints.
local function onScreen()
  local r = { backs = {}, horizons = {}, hints = {} }
  for _, c in ipairs(sim.visible()) do
    if c.frame.h == 2 then r.horizons[#r.horizons + 1] = c
    elseif textOf(c) == "Return to skip" then r.hints[#r.hints + 1] = c
    else r.backs[#r.backs + 1] = c end
  end
  return r
end
local function item(title) for _, it in ipairs(M.menu()) do if it.title == title then return it end end end

-- ---------- 1. loading and the first 20 minutes ----------
fresh(nil, { start = false })
check("loads and returns start/stop/status/menu", type(M.start) == "function" and type(M.stop) == "function"
  and type(M.status) == "function" and type(M.menu) == "function")
check("off: no status line (the hub says Off)", #M.status() == 0)
check("Return and the keypad's Enter aren't taken while no break shows", skip() and hotkey("padenter") and skipOn(false))
check("Esc is never taken: it cancels dictation (Wispr Flow)", hotkey("escape") == nil)
M.start()
check("on: next break in 20 min", status() == "Next break in 20 min", status())
work(10 * 60)
check("halfway: next break in 10 min", status() == "Next break in 10 min", status())
check("nothing on screen yet", #sim.visible() == 0)
work(9 * 60 + 30)
check("under a minute left", status() == "Next break in under a minute", status())

-- ---------- 2. it waits for a pause in your typing ----------
fresh()
work(20 * 60 - 5)
for _ = 1, 20 do sim.type("x", { gap = 0.5 }) end  -- typing through the moment it's due
check("typing when it's due: no break yet", #sim.visible() == 0)
check("…and the menu says it's waiting for a pause", status() == "Next break when you pause typing", status())
sim.advance(3)
check("a 3 s pause to find the next word: still no break", #sim.visible() == 0)
sim.type("x", { gap = 0.5 })
sim.advance(3.4)
check("…nor after the next word and another 3 s pause", #sim.visible() == 0)
sim.advance(1)
local s = onScreen()
check("a 4 s pause: the break starts", #s.backs == 1 and #s.horizons == 1, #sim.visible())
check("…fading in over 2 s", s.backs[1].fadeIn == 2 and s.horizons[1].fadeIn == 2)
check("…with the message", textOf(s.backs[1]) == "Look out the window")
check("…above the menu bar and Dock but below menus you open, on every Space and over full-screen apps", s.backs[1].level == 100
  and table.concat(s.backs[1].behavior, ",") == "canJoinAllSpaces,stationary,fullScreenAuxiliary")
check("…covering the whole display", s.backs[1].frame.x == 0 and s.backs[1].frame.y == 0
  and s.backs[1].frame.w == 1512 and s.backs[1].frame.h == 982)
check("…darker in the middle", s.backs[1].elements[1].fillGradient == "radial"
  and s.backs[1].elements[1].fillGradientColors[1].alpha > s.backs[1].elements[1].fillGradientColors[5].alpha)
check("…the horizon line centred under the message", s.horizons[1].frame.x == (1512 - 220) / 2
  and s.horizons[1].frame.y > s.backs[1].elements[2].frame.y)
check("…no hint until you touch something", #s.hints == 0)
check("…Return skips it now (and the keypad's Enter)", skipOn(true))
check("…the menu says so", status() == "Taking a break", status())

-- ---------- 3. the horizon line, the hint, and the end ----------
local function lineWidth() return onScreen().horizons[1].elements[2].frame.w end
fresh()
M.menu()[1].fn()  -- Take a Break Now: starts this instant
sim.advance(1.9)
check("during the fade the line is whole", lineWidth() == 220, lineWidth())
sim.advance(10)
check("halfway the line is half as long", math.abs(lineWidth() - 110) < 3, lineWidth())
check("…and stays centred", math.abs(onScreen().horizons[1].elements[2].frame.x - 55) < 2)
sim.touch()
sim.advance(0.1)
s = onScreen()
check("touching the mouse shows Return to skip", #s.hints == 1 and s.hints[1].fadeIn == 0.4)
check("…near the bottom of the display", s.hints[1].frame.y > 800)
local backs = sim.visible()
sim.advance(10.1)
check("after 20 s the break ends", #sim.visible() == 0, #sim.visible())
check("…fading out over 1 s", backs[1].deleted and backs[1].fadeOut == 1)
check("…with the chime", chimes() == 1, chimes())
check("…Return is yours again", skipOn(false))
check("…and the next break is 20 min away", status() == "Next break in 20 min", status())

-- ---------- 4. typing straight through: it comes anyway after a minute ----------
fresh()
work(20 * 60 - 5)
for _ = 1, 110 do sim.type("x", { gap = 0.5 }) end  -- 55 s of steady typing
check("typing past the moment it's due: still waiting", #sim.visible() == 0)
for _ = 1, 30 do sim.type("x", { gap = 0.5 }) end  -- another 15 s
check("a due break waits at most a minute for a pause", #onScreen().backs == 1)

-- ---------- 5. Return ----------
fresh()
M.menu()[1].fn()  -- Take a Break Now
backs = sim.visible()
check("Take a Break Now starts one right away", #onScreen().backs == 1)
sim.advance(1)
check("input in the first second doesn't show the hint (the click that started it)", #onScreen().hints == 0)
sim.advance(5)
skip().fn()
check("Return ends it at once", #sim.visible() == 0 and backs[1].fadeOut == 0.4)
check("…without the chime", chimes() == 0)
check("…and frees Return", skipOn(false))
check("…next break in 20 min", status() == "Next break in 20 min", status())
sim.advance(30)
check("nothing comes back after Return", #sim.visible() == 0 and chimes() == 0)
fresh()
M.menu()[1].fn()
sim.advance(3)
hotkey("padenter").fn()
check("the keypad's Enter ends it too", #sim.visible() == 0 and chimes() == 0 and skipOn(false))

-- ---------- 6. video calls ----------
fresh()
sim.cameras[1].inUse = true
work(25 * 60)
check("camera on: no break", #sim.visible() == 0)
check("…the menu says it's waiting", status() == "Waiting for your video call to end", status())
sim.cameras[1].inUse = false
sim.advance(3)
check("camera off: the break comes", #onScreen().backs == 1)
fresh({ waitForCamera = false })
sim.cameras[1].inUse = true
work(20 * 60); sim.advance(3)
check("waitForCamera = false: breaks come during calls", #onScreen().backs == 1)
fresh()
sim.cameras = {}
work(20 * 60); sim.advance(3)
check("a Mac without a camera gets breaks", #onScreen().backs == 1)

-- ---------- 7. stepping away counts as a break ----------
fresh()
work(15 * 60)
sim.advance(6 * 60)  -- away from the Mac: nothing touched
check("away (no input for 5 min): no break while you're gone", #sim.visible() == 0)
work(15 * 60)
check("back: a fresh 20 minutes, so none 15 min later", #sim.visible() == 0, status())
work(5 * 60); sim.advance(3)
check("…and one 20 min after you came back", #onScreen().backs == 1)
fresh({ away = 1 })
work(15 * 60); sim.advance(70); work(15 * 60)
check("away = 1: a minute away counts", #sim.visible() == 0)

-- ---------- 8. lock, sleep, wake ----------
fresh()
work(20 * 60); sim.advance(3)
backs = sim.visible()
sim.caffeinate("screensDidLock")
check("locking the screen ends a break", #sim.visible() == 0 and backs[1].deleted)
check("…without the chime", chimes() == 0)
sim.caffeinate("screensDidUnlock")
check("unlocking: a fresh 20 minutes", status() == "Next break in 20 min", status())
fresh()
work(15 * 60)
sim.caffeinate("systemWillSleep")
sim.advance(2 * 3600)  -- asleep: on the Mac no timers run, and the clock jumps
sim.caffeinate("systemDidWake")
sim.touch(); sim.advance(1)
check("waking from sleep: no break right away", #sim.visible() == 0)
check("…a fresh 20 minutes", status() == "Next break in 20 min", status())

-- ---------- 9. several displays ----------
fresh(nil, { screens = { { x = 0, y = 0, w = 1512, h = 982 }, { x = 1512, y = -200, w = 2560, h = 1440 } } })
M.menu()[1].fn()
s = onScreen()
check("two displays: both dim", #s.backs == 2 and #s.horizons == 2)
local second
for _, c in ipairs(s.backs) do if c.frame.x == 1512 then second = c end end
check("…the second one where it is", second and second.frame.y == -200 and second.frame.w == 2560)
check("…the message on both", second and textOf(second) == "Look out the window")
local h2
for _, c in ipairs(s.horizons) do if c.frame.x > 1512 then h2 = c end end
check("…the horizon line centred on the second", h2 and h2.frame.x == 1512 + (2560 - 220) / 2)

-- ---------- 10. the chime and the menu ----------
fresh()
local chime = item("Chime When Done")
check("Chime When Done is on by default", chime and chime.checked == true)
chime.fn()
check("…unchecking saves it", sim.settings["lookAway.chime"] == false and item("Chime When Done").checked == false)
M.menu()[1].fn(); sim.advance(23)
check("…and a break ends quietly", #sim.visible() == 0 and chimes() == 0)
item("Chime When Done").fn()
check("checking it plays the chime, so you hear it", chimes() == 1 and sim.settings["lookAway.chime"] == true)
fresh(nil, { settings = { ["lookAway.chime"] = false } })
check("the choice survives a reload", item("Chime When Done").checked == false)

-- ---------- 11. turning it off ----------
fresh()
M.menu()[1].fn()
M.stop()
check("Turn Off during a break removes it", #sim.visible() == 0 and skipOn(false))
check("…status is empty (the hub says Off)", #M.status() == 0)
work(45 * 60); sim.advance(5)
check("off: no breaks", #sim.visible() == 0)
M.start()
check("back on: a fresh 20 minutes", status() == "Next break in 20 min", status())

-- ---------- 12. the settings file ----------
fresh({ every = 1, seconds = 5, message = "Look into the distance" })
check("every = 1", status() == "Next break in 1 min", status())
work(60); sim.advance(3)
check("message", #onScreen().backs == 1 and textOf(onScreen().backs[1]) == "Look into the distance")
sim.advance(2 + 5 + 0.1)
check("seconds = 5", #sim.visible() == 0 and chimes() == 1)
fresh({ every = "soon", seconds = -3, message = 42 })
check("nonsense in the settings file: the defaults", status() == "Next break in 20 min", status())
M.menu()[1].fn()
check("…and the default message", textOf(onScreen().backs[1]) == "Look out the window")

-- ---------- 13. How It Works ----------
local function how()
  local out = {}
  for _, it in ipairs(item("How It Works").menu) do
    check("How It Works: every line is grey information", it.title == "-" or it.disabled == true, it.title)
    out[#out + 1] = it.title
  end
  return table.concat(out, " | ")
end
fresh()
check("How It Works: the six rules", how() == "Every 20 minutes, the screen fades for 20 seconds | Look out the window until the chime"
  .. " | Return skips a break | - | Waits for a pause in your typing | Waits while your camera is on"
  .. " | 5 minutes without touching the Mac counts as a break", how())
check("How It Works: it's the last of its items", M.menu()[#M.menu()].title == "How It Works")
item("Chime When Done").fn()
check("How It Works: chime off", how():find("Look out the window until the screen comes back", 1, true) ~= nil, how())
fresh({ every = 1, seconds = 1, away = 1, waitForCamera = false, message = "Rest your eyes." })
check("How It Works: follows the settings file", how() == "Every minute, the screen fades for 1 second | Rest your eyes until the chime"
  .. " | Return skips a break | - | Waits for a pause in your typing | 1 minute without touching the Mac counts as a break", how())
fresh({ every = 30, seconds = 30 })
check("How It Works: other numbers", how():find("Every 30 minutes, the screen fades for 30 seconds", 1, true) == 1, how())

-- ---------- 14. Break Every and Break Length ----------
-- A submenu's choices, the checked one marked: "15 Minutes, [20 Minutes], 30 Minutes".
local function choices(title)
  local out = {}
  for _, it in ipairs(item(title).menu) do out[#out + 1] = it.checked and ("[" .. it.title .. "]") or it.title end
  return table.concat(out, ", ")
end
local function pick(title, choice)
  for _, it in ipairs(item(title).menu) do if it.title == choice then return it.fn() end end
  error("no " .. choice .. " in " .. title)
end
fresh()
check("Break Every: the choices, 20 checked", choices("Break Every") == "15 Minutes, [20 Minutes], 30 Minutes, 45 Minutes, 60 Minutes",
  choices("Break Every"))
check("Break Length: the choices, 20 checked", choices("Break Length") == "10 Seconds, 15 Seconds, [20 Seconds], 30 Seconds, 60 Seconds",
  choices("Break Length"))
check("they sit between Take a Break Now and Chime When Done", M.menu()[1].title == "Take a Break Now"
  and M.menu()[2].title == "Break Every" and M.menu()[3].title == "Break Length" and M.menu()[4].title == "Chime When Done")

-- Break Length
fresh()
pick("Break Length", "10 Seconds")
check("Break Length 10: saved, with what the file said then", sim.settings["lookAway.seconds"] == 10
  and sim.settings["lookAway.secondsFile"] == "nil", sim.settings["lookAway.seconds"])
check("…checked", choices("Break Length") == "[10 Seconds], 15 Seconds, 20 Seconds, 30 Seconds, 60 Seconds", choices("Break Length"))
check("…How It Works says so", how():find("the screen fades for 10 seconds", 1, true) ~= nil, how())
check("…the next break is still 20 min away", status() == "Next break in 20 min", status())
M.menu()[1].fn(); sim.advance(2 + 5)
check("…a break's line is half gone 5 s in", math.abs(lineWidth() - 110) < 3, lineWidth())
sim.advance(5.1)
check("…and it ends after 10 s, with the chime", #sim.visible() == 0 and chimes() == 1, #sim.visible())
fresh()
M.menu()[1].fn(); sim.advance(2 + 5)
pick("Break Length", "60 Seconds")
sim.advance(1)
check("a break that's showing keeps its length: the line doesn't jump", math.abs(lineWidth() - 154) < 3, lineWidth())
sim.advance(14.1)
check("…it ends after its 20 s", #sim.visible() == 0 and chimes() == 1)
M.menu()[1].fn(); sim.advance(2 + 25)
check("…and the next one lasts 60 s", #onScreen().backs == 1)
sim.advance(35.1)
check("…to the end", #sim.visible() == 0 and chimes() == 2)

-- Break Every
fresh()
work(10 * 60)
pick("Break Every", "30 Minutes")
check("Break Every 30: saved", sim.settings["lookAway.every"] == 30, sim.settings["lookAway.every"])
check("…checked", choices("Break Every") == "15 Minutes, 20 Minutes, [30 Minutes], 45 Minutes, 60 Minutes", choices("Break Every"))
check("…counts from the last break: 10 min in, 20 to go", status() == "Next break in 20 min", status())
check("…How It Works says so", how():find("Every 30 minutes, the screen fades", 1, true) == 1, how())
work(15 * 60); sim.advance(3)
check("…no break at 20 min", #sim.visible() == 0)
work(5 * 60); sim.advance(3)
check("…one at 30", #onScreen().backs == 1)
sim.advance(23)
check("…and the next is 30 min after it", status() == "Next break in 30 min", status())
fresh()
work(18 * 60)
pick("Break Every", "15 Minutes")
sim.advance(3)
check("Break Every 15 when it's been 18: a break at your next pause", #onScreen().backs == 1)
fresh()
work(20 * 60 - 5)
for _ = 1, 60 do sim.type("x", { gap = 0.5 }) end  -- typing through the moment it's due
check("a due break waiting for a pause…", status() == "Next break when you pause typing", status())
pick("Break Every", "30 Minutes")
check("…moves to 30 min after the last break", status() == "Next break in 10 min", status())
work(10 * 60 - 35)
for _ = 1, 80 do sim.type("x", { gap = 0.5 }) end  -- typing through the new moment, for 40 s
check("…and waits for a pause from then, not from the first time it was due", #sim.visible() == 0
  and status() == "Next break when you pause typing", status())
sim.advance(5)
check("…until you pause", #onScreen().backs == 1)
fresh(nil, { start = false })
pick("Break Every", "45 Minutes")
M.start()
check("chosen while off: Turn On starts 45 min", status() == "Next break in 45 min", status())
fresh()
M.menu()[1].fn()
pick("Break Every", "15 Minutes")
check("chosen during a break: the break goes on", #onScreen().backs == 1)
sim.advance(23)
check("…and the next one is 15 min after it", status() == "Next break in 15 min", status())

-- saved choices, and the settings file: the latest change wins
local function reload(config) local saved = sim.settings; fresh(config, { settings = saved }) end
fresh()
pick("Break Every", "45 Minutes"); pick("Break Length", "30 Seconds")
reload()
check("the choices survive a reload", status() == "Next break in 45 min"
  and choices("Break Length") == "10 Seconds, 15 Seconds, 20 Seconds, [30 Seconds], 60 Seconds", choices("Break Length"))
fresh({ every = 10, seconds = 5 })
pick("Break Every", "30 Minutes")
reload({ every = 10, seconds = 5, message = "Look into the distance" })
check("a menu choice wins over what the file already said", status() == "Next break in 30 min", status())
check("…the file still counts for what the menu didn't set", how():find("fades for 5 seconds", 1, true) ~= nil, how())
check("…its number shows in the list, checked", choices("Break Length") == "[5 Seconds], 10 Seconds, 15 Seconds, 20 Seconds, 30 Seconds, 60 Seconds",
  choices("Break Length"))
reload({ every = 25, seconds = 5 })
check("editing the file after the menu: the file wins", status() == "Next break in 25 min", status())
check("…and the menu choice is forgotten", sim.settings["lookAway.every"] == nil and sim.settings["lookAway.everyFile"] == nil)
reload({ every = 25, seconds = 5 })
check("…for good", status() == "Next break in 25 min", status())
fresh()
pick("Break Length", "60 Seconds")
reload({ seconds = 15 })
check("uncommenting the line in the file counts as editing it", choices("Break Length"):find("[15 Seconds]", 1, true) ~= nil, choices("Break Length"))
fresh({ seconds = 15 })
pick("Break Length", "60 Seconds")
reload({})
check("a file the hub couldn't read (it arrives empty) doesn't erase a menu choice",
  choices("Break Length"):find("[60 Seconds]", 1, true) ~= nil and sim.settings["lookAway.seconds"] == 60, choices("Break Length"))
reload({ seconds = 15 })
check("…and once it's fixed, the choice still holds", choices("Break Length"):find("[60 Seconds]", 1, true) ~= nil, choices("Break Length"))
fresh({ every = 25, seconds = 1 })
check("a number between the choices sits in order", choices("Break Every") == "15 Minutes, 20 Minutes, [25 Minutes], 30 Minutes, 45 Minutes, 60 Minutes",
  choices("Break Every"))
check("…one second, singular", choices("Break Length"):find("[1 Second]", 1, true) == 1, choices("Break Length"))
fresh(nil, { settings = { ["lookAway.every"] = -5, ["lookAway.everyFile"] = "nil", ["lookAway.seconds"] = "long", ["lookAway.secondsFile"] = "nil" } })
check("nonsense saved in Hammerspoon's settings: the defaults", status() == "Next break in 20 min"
  and choices("Break Length"):find("[20 Seconds]", 1, true) ~= nil, choices("Break Length"))

print(("look-away: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
