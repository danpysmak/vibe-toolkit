-- Look Away: the 20-20-20 rule. Every 20 minutes the screen fades to dusk and asks you to look out
-- the window for 20 seconds; a soft chime says when it's over, since your eyes are elsewhere.
-- A Vibe Toolkit tool: the hub loads it, turns it on and off, and shows its menu.
-- Don't edit the installed copy: updates replace it. Your settings go in
-- ~/.hammerspoon/vibe-toolkit/config/look-away.lua, which updates never touch.
local ctx = ...
local cfg = {
  every   = 20,                     -- minutes of screen time between breaks (also menu → Break Every)
  seconds = 20,                     -- how long a break lasts (also menu → Break Length)
  message = "Look out the window",  -- the one line on the screen
  away    = 5,                      -- minutes without touching the keyboard or mouse that count as stepping away
  waitForCamera = true,             -- hold a break while the camera is on (video calls)
  volume  = 0.6,                    -- the chime, relative to the Mac's volume
}
local file = ctx.config or {}
for k, v in pairs(file) do cfg[k] = v end
local KEY = "lookAway."  -- hs.settings prefix: the chime on/off, Break Every, Break Length
-- Break Every and Break Length: the latest change wins, the menu's or the settings file's. A menu
-- choice remembers what the file said then (<key>File); once the file has another number there,
-- the file wins and the menu choice is forgotten, so "ask Claude to change it" keeps working. A
-- line that isn't there doesn't count: a file the hub couldn't read arrives empty.
for _, k in ipairs({ "every", "seconds" }) do
  local v = hs.settings.get(KEY .. k)
  if v ~= nil and file[k] ~= nil and hs.settings.get(KEY .. k .. "File") ~= tostring(file[k]) then
    hs.settings.clear(KEY .. k); hs.settings.clear(KEY .. k .. "File")
  elseif type(v) == "number" and v > 0 then
    cfg[k] = v
  end
end
local function remember(k, n)  -- a choice from the menu
  cfg[k] = n
  hs.settings.set(KEY .. k, n); hs.settings.set(KEY .. k .. "File", tostring(file[k]))
end
local function positive(v, default) v = tonumber(v); return (v and v > 0) and v or default end
cfg.every, cfg.seconds = positive(cfg.every, 20), positive(cfg.seconds, 20)
cfg.away, cfg.volume = positive(cfg.away, 5), positive(cfg.volume, 0.6)
if type(cfg.message) ~= "string" then cfg.message = "Look out the window" end

local M = {}

-- ---------- the look (NOTES.md, "The design") ----------
local FADE_IN, FADE_OUT, FADE_SKIP, FADE_HINT = 2, 1, 0.4, 0.4  -- seconds
local TYPING_PAUSE, MAX_WAIT = 4, 60  -- a due break waits for a 4 s pause in your typing, at most a minute
local HORIZON, GAP = 220, 30          -- the horizon line's width, and its distance below the message (points)
local LEVEL = hs.canvas.windowLevels.popUpMenu - 1  -- above the menu bar and Dock, below a menu you open
local BEHAVIOR = { "canJoinAllSpaces", "stationary", "fullScreenAuxiliary" }  -- every Space, full-screen apps too
local function dusk(alpha) return { red = 0.03, green = 0.035, blue = 0.05, alpha = alpha } end
local function white(alpha) return { white = 1, alpha = alpha } end

local function now() return hs.timer.secondsSinceEpoch() end
local function log(msg) print("look-away: " .. msg) end

-- ---------- the chime ----------
local chimeOn = hs.settings.get(KEY .. "chime") ~= false
local chime = hs.sound.getByFile(ctx.dir .. "/sounds/chime.mp3")
if chime then chime:volume(cfg.volume) end
local function playChime() if chime then chime:stop(); chime:play() end end

-- ---------- the break on screen ----------
local brk  -- the break showing now: { parts = { {back, horizon, hint}, … }, shownAt, start, seconds, hinted }

-- One display's dusk: the dimmed screen with the message (one canvas, drawn once), the horizon
-- line (its own small canvas, the only thing redrawn as it shortens) and "Return to skip" (shown
-- only if you touch the keyboard or mouse). Canvases have no mouse callback, so clicks go
-- through to your apps.
local function buildDusk(f, into)
  local function canvas(frame)
    local c = hs.canvas.new(frame)
    if not c then error("couldn't create a canvas") end
    into[#into + 1] = c
    c:level(LEVEL)
    c:behavior(BEHAVIOR)
    return c
  end
  local back = canvas({ x = f.x, y = f.y, w = f.w, h = f.h })
  -- Darker in the middle, so whatever's behind the message never competes with it.
  back[1] = { type = "rectangle", action = "fill", frame = { x = 0, y = 0, w = f.w, h = f.h },
    fillGradient = "radial", fillGradientColors = { dusk(0.985), dusk(0.975), dusk(0.955), dusk(0.945), dusk(0.94) } }
  back[2] = { type = "text", text = cfg.message, textSize = 32, textColor = white(0.93), textAlignment = "center",
    frame = { x = 0, y = 0, w = f.w, h = 40 } }
  local th = math.ceil(back:minimumTextSize(2, cfg.message).h)
  local top = math.floor((f.h - (th + GAP + 2)) / 2)
  back:elementAttribute(2, "frame", { x = 0, y = top, w = f.w, h = th })

  local horizon = canvas({ x = f.x + (f.w - HORIZON) / 2, y = f.y + top + th + GAP, w = HORIZON, h = 2 })
  local round = { xRadius = 1, yRadius = 1 }
  horizon[1] = { type = "rectangle", action = "fill", fillColor = white(0.10), roundedRectRadii = round,
    frame = { x = 0, y = 0, w = HORIZON, h = 2 } }
  horizon[2] = { type = "rectangle", action = "fill", fillColor = white(0.62), roundedRectRadii = round,
    frame = { x = 0, y = 0, w = HORIZON, h = 2 } }

  local hint = canvas({ x = f.x + (f.w - 200) / 2, y = f.y + f.h - 90, w = 200, h = 18 })
  hint[1] = { type = "text", text = "Return to skip", textSize = 13, textColor = white(0.34), textAlignment = "center",
    frame = { x = 0, y = 0, w = 200, h = 18 } }
  return { back = back, horizon = horizon, hint = hint }
end

local due, dueSince, waiting  -- when the next break is due; since when a due one waits; why ("camera", "typing")
local since  -- when the screen time before the next break started counting (the last break, or coming back)
local running = false
local function restartCycle()
  since = now()
  due, dueSince, waiting = since + cfg.every * 60, nil, nil
end

local function skipKeys(on)  -- Return is Look Away's only while a break shows
  for _, h in ipairs(M.skipKeys) do if on then h:enable() else h:disable() end end
end

-- Ends the break: fades the dusk out, and chimes if you took the whole break.
local function finish(taken)
  if not brk then return end
  local b = brk
  brk = nil
  if M.frameTimer then M.frameTimer:stop(); M.frameTimer = nil end
  skipKeys(false)
  local fade = taken and FADE_OUT or FADE_SKIP
  for _, c in ipairs(b.canvases) do pcall(c.delete, c, fade) end
  if taken and chimeOn then playChime() end
  restartCycle()
end

-- 30 times a second while a break shows: shorten the horizon line, show "Return to skip" once you
-- touch the keyboard or mouse, and end the break when its time is up.
local function frame()
  local b = brk
  if not b then return end
  local t = now()
  local left = 1 - math.min(1, math.max(0, (t - b.start) / b.seconds))
  local w = HORIZON * left
  for _, p in ipairs(b.parts) do
    p.horizon:elementAttribute(2, "frame", { x = (HORIZON - w) / 2, y = 0, w = w, h = 2 })
  end
  -- Input in the first second is the click or keystroke that was already on its way.
  if not b.hinted and t - b.shownAt > 1 and hs.host.idleTime() < 0.5 then
    b.hinted = true
    for _, p in ipairs(b.parts) do p.hint:show(FADE_HINT) end
  end
  if left <= 0 then finish(true) end
end

local function startBreak()
  if brk then return end
  local b = { parts = {}, canvases = {}, shownAt = now(), seconds = cfg.seconds }  -- a new Break Length starts with the next break
  b.start = b.shownAt + FADE_IN  -- the line starts shortening once the screen has faded
  for _, scr in ipairs(hs.screen.allScreens() or {}) do
    local ok, parts = pcall(buildDusk, scr:fullFrame(), b.canvases)
    if ok then b.parts[#b.parts + 1] = parts else log("couldn't draw a break: " .. tostring(parts)) end
  end
  for _, p in ipairs(b.parts) do p.back:show(FADE_IN); p.horizon:show(FADE_IN) end
  brk = b
  waiting, dueSince = nil, nil
  skipKeys(true)
  M.frameTimer = hs.timer.doEvery(1 / 30, frame)
end

-- Return skips the break (only while one is showing: it's yours the rest of the time), and so
-- does the keypad's Enter. Not Esc: dictation apps (Wispr Flow) see every key before a hotkey
-- does, and Esc cancels a recording you may be in the middle of.
M.skipKeys = { hs.hotkey.new({}, "return", function() finish(false) end),
  hs.hotkey.new({}, "padenter", function() finish(false) end) }

-- ---------- when a break comes ----------
local function cameraOn()
  if not cfg.waitForCamera then return false end
  local ok, cams = pcall(hs.camera.allCameras)
  if not ok or type(cams) ~= "table" then return false end
  for _, c in ipairs(cams) do
    local okUse, inUse = pcall(c.isInUse, c)
    if okUse and inUse then return true end
  end
  return false
end

-- Every second: has it been 20 minutes of screen time, and is now a good moment?
local function tick()
  if brk then return end
  local t, idle = now(), hs.host.idleTime()
  if idle >= cfg.away * 60 then restartCycle(); return end  -- you stepped away: that was a break
  if t < due then return end
  if cameraOn() then waiting, dueSince = "camera", nil; return end
  dueSince = dueSince or t
  if idle < TYPING_PAUSE and t - dueSince < MAX_WAIT then waiting = "typing"; return end
  startBreak()
end

-- Locking the screen, display sleep and the screensaver mean you've stepped away: no break then,
-- and a fresh 20 minutes when you're back.
local W = hs.caffeinate.watcher
local AWAY = { [W.screensDidLock] = true, [W.screensDidSleep] = true, [W.systemWillSleep] = true,
  [W.screensaverDidStart] = true, [W.sessionDidResignActive] = true }
local BACK = { [W.screensDidUnlock] = true, [W.screensDidWake] = true, [W.systemDidWake] = true,
  [W.screensaverDidStop] = true, [W.sessionDidBecomeActive] = true }
M.sleepWatcher = W.new(function(event)
  if AWAY[event] then finish(false) end
  if (AWAY[event] or BACK[event]) and running then restartCycle() end
end)

-- ---------- what the hub calls ----------
function M.start()
  running = true
  restartCycle()
  M.sleepWatcher:start()
  M.tick = hs.timer.doEvery(1, tick)
end

function M.stop()
  running = false
  finish(false)
  M.sleepWatcher:stop()
  if M.tick then M.tick:stop(); M.tick = nil end
end

function M.status()
  if brk then return { "Taking a break" } end
  if not running then return {} end
  if waiting == "camera" then return { "Waiting for your video call to end" } end
  if waiting == "typing" then return { "Next break when you pause typing" } end
  local left = due - now()
  if left < 60 then return { "Next break in under a minute" } end
  return { ("Next break in %d min"):format(math.ceil(left / 60)) }
end

-- How It Works: the rules in six grey lines, true for this Mac's settings. Rules, not exceptions:
-- "5 minutes without touching the Mac counts as a break" already explains why a long movie gets
-- no breaks. The same lines are in README.md; keep them in step.
local function count(n, unit) return ("%g %s%s"):format(n, unit, n == 1 and "" or "s") end
local function howItWorks()
  local items = {}
  local function line(s) items[#items + 1] = { title = s, disabled = true } end
  local look = cfg.message:gsub("[%s%.!]+$", "")
  line(("Every %s, the screen fades for %s"):format(cfg.every == 1 and "minute" or count(cfg.every, "minute"),
    count(cfg.seconds, "second")))
  line(look .. (chimeOn and " until the chime" or " until the screen comes back"))
  line("Return skips a break")
  items[#items + 1] = { title = "-" }
  line("Waits for a pause in your typing")
  if cfg.waitForCamera then line("Waits while your camera is on") end
  line(count(cfg.away, "minute") .. " without touching the Mac counts as a break")
  return items
end

-- Break Every and Break Length: a few choices, the one in use checked. A number from the settings
-- file that isn't in the list is added to it. A fixed list rather than a box to type in: a dialog
-- would stop Hammerspoon (and Typing Nag's counting) while it's open. Any other number goes in the file.
local EVERY, LENGTHS = { 15, 20, 30, 45, 60 }, { 10, 15, 20, 30, 60 }  -- minutes, seconds
local function choices(list, current, unit, pick)
  local all, found = { table.unpack(list) }, false
  for _, n in ipairs(all) do found = found or n == current end
  if not found then all[#all + 1] = current; table.sort(all) end
  local items = {}
  for _, n in ipairs(all) do
    items[#items + 1] = { title = count(n, unit), checked = n == current, fn = function() pick(n) end }
  end
  return items
end

-- A new Break Every counts from the last break: 18 minutes after it, 30 leaves 12 to go, and 15
-- means a break at your next pause in typing.
local function setEvery(n)
  remember("every", n)
  if running and not brk then due, dueSince, waiting = since + n * 60, nil, nil end
end

local function setLength(n) remember("seconds", n) end

function M.menu()
  return {
    { title = "Take a Break Now", fn = function() startBreak() end },
    { title = "Break Every", menu = choices(EVERY, cfg.every, "Minute", setEvery) },
    { title = "Break Length", menu = choices(LENGTHS, cfg.seconds, "Second", setLength) },
    { title = "Chime When Done", checked = chimeOn, fn = function()
        chimeOn = not chimeOn
        hs.settings.set(KEY .. "chime", chimeOn)
        if chimeOn then playChime() end
      end },
    { title = "How It Works", menu = howItWorks() },
  }
end

return M
