-- Simulator tests for typing-nag.lua on the strict fake Hammerspoon (test/hs-stub.lua): bursts,
-- escalation, voice, sounds, midnight, on/off from the hub, and settings.
-- Run from the repo: lua tools/typing-nag/test/test.lua
local DIR = arg[0]:match("^(.*)/test/[^/]+$") or "."
local REPO = DIR .. "/../.."
local stub = dofile(REPO .. "/test/hs-stub.lua")
local pass, fail = 0, 0
local function check(name, cond, detail)
  if cond then pass = pass + 1 else
    fail = fail + 1
    print("FAIL  " .. name .. (detail ~= nil and ("  →  " .. tostring(detail)) or ""))
  end
end

local VOICES = "Albert              en_US    # Hello! My name is Albert.\nZarvox              en_US    # Hello! My name is Zarvox.\n"
local hs, sim, ctx, refreshes, pausedTo
local store  -- hs.settings survive "reloads", like the real ones

-- Loads the module the way the hub does. o.config: your settings; o.keep: keep the settings store.
local function load(o)
  o = o or {}
  local keepClock = sim and sim.clock
  hs, sim = stub.new({ execute = function(cmd) if cmd:find("say -v", 1, true) then return VOICES, true end return "", true end })
  if o.keep and store then sim.settings = store end
  if keepClock and o.keep then sim.clock = keepClock end
  store = sim.settings
  refreshes, pausedTo = 0, nil
  ctx = { id = "typing-nag", name = "Typing Nag", version = "test", dir = DIR, config = o.config or {},
    refresh = function() refreshes = refreshes + 1 end,
    pauseUntil = function(t) pausedTo = t end }
  local M = assert(loadfile(DIR .. "/typing-nag.lua"))(ctx)
  if o.start ~= false then M.start() end
  return M
end
local function says() local n = 0; for _, t in ipairs(sim.tasks) do if t.path == "/usr/bin/say" then n = n + 1 end end; return n end
local function lastSay() for i = #sim.tasks, 1, -1 do if sim.tasks[i].path == "/usr/bin/say" then return sim.tasks[i] end end end
local function chars(n) return ("abcdefghij"):rep(math.ceil(n / 10)):sub(1, n) end

-- ---------- 1. a burst ----------
do
  local M = load()
  sim.type(chars(59))
  check("59 characters: no nag", #sim.alerts == 0 and #sim.played == 0)
  sim.type("x")
  check("60th character: a nag", #sim.alerts == 1 and sim.alerts[1] == "🎙  Dictate it. Fn Fn.", sim.alerts[1])
  check("the default sound is club-bonk", sim.played[1] and sim.played[1]:match("club%-bonk%.mp3$"), sim.played[1])
  check("today's count is 1, and saved", M.nagsToday == 1 and store["typingNag.nags"] == 1)
  check("the hub is asked to redraw (the count on the icon)", refreshes >= 1, refreshes)
  check("status reads '1 nag today'", M.status()[1] == "1 nag today", M.status()[1])
  check("badge is the count", M.badge() == "1", M.badge())
  sim.advance(1)
  check("no voice on the first nag", says() == 0)
  sim.type(chars(39))
  check("39 more: no second nag yet", #sim.alerts == 1)
  sim.type("x")
  check("40 more: second nag, escalated message", #sim.alerts == 2 and sim.alerts[2]:find("Still typing", 1, true), sim.alerts[2])
  sim.advance(1)
  check("voice joins on the 2nd nag, with Zarvox", says() == 1 and lastSay().args[1] == "-v" and lastSay().args[2] == "Zarvox")
  sim.type(chars(40 * 5))
  check("messages stop escalating at the last one", sim.alerts[#sim.alerts] == "🔥  That's a paragraph. Say it.", sim.alerts[#sim.alerts])
  check("status pluralises", M.status()[1] == M.nagsToday .. " nags today" and M.nagsToday == 7, M.status()[1])
end

-- ---------- 2. what ends a burst ----------
do
  load()
  sim.type(chars(50)); sim.advance(5); sim.type(chars(50))
  check("a 4 s pause ends the burst", #sim.alerts == 0)
  for _, k in ipairs({ { "\r", 36, "Enter" }, { "\t", 48, "Tab" }, { "\27", 53, "Esc" } }) do
    load()
    sim.type(chars(50)); sim.key(k[1], { code = k[2] }); sim.type(chars(50))
    check(k[3] .. " ends the burst", #sim.alerts == 0)
  end
  load()
  sim.type(chars(50)); sim.key("c", { flags = { cmd = true } }); sim.type(chars(50))
  check("a ⌘ shortcut ends the burst", #sim.alerts == 0)
  load()
  sim.type(chars(50)); sim.key("c", { flags = { ctrl = true } }); sim.type(chars(50))
  check("a ⌃ shortcut ends the burst", #sim.alerts == 0)
  load()
  sim.type(chars(55)); for _ = 1, 10 do sim.key("\8", { code = 51 }) end; sim.key("\u{F702}"); sim.type(chars(4))
  check("Backspace and arrows don't count", #sim.alerts == 0)
  sim.type("x")
  check("…and don't end the burst either", #sim.alerts == 1)
end

-- ---------- 3. text you didn't type ----------
do
  load()
  sim.type(chars(100), { pid = 512 })
  check("keystrokes sent by apps (dictation, expanders) are ignored", #sim.alerts == 0)
  load({ config = { ignoreSynthetic = false } })
  sim.type(chars(60), { pid = 512 })
  check("ignoreSynthetic = false counts them", #sim.alerts == 1)
  load({ config = { ignoreApps = { "com.apple.Terminal" } } })
  sim.frontApp = "com.apple.Terminal"
  sim.type(chars(100))
  check("ignored apps never nag", #sim.alerts == 0)
  sim.frontApp = "com.tinyspeck.slackmacgap"
  sim.type(chars(60))
  check("other apps still do", #sim.alerts == 1)
end

-- ---------- 4. on and off (the hub's Pause / Turn Off) ----------
do
  local M = load({ start = false })
  sim.type(chars(100))
  check("before start(): nothing", #sim.alerts == 0)
  M.start()
  sim.type(chars(50)); M.stop(); sim.type(chars(100))
  check("stop(): no nags", #sim.alerts == 0)
  M.start(); sim.type(chars(50))
  check("start() again: a fresh burst (the 50 before stop don't count)", #sim.alerts == 0)
  sim.type(chars(10))
  check("…then it nags as usual", #sim.alerts == 1)
  sim.taps[1].on = false  -- macOS disables slow key watchers
  sim.advance(5)
  check("the 5 s tick restarts a disabled key watcher", sim.taps[1].on == true)
  M.stop(); sim.advance(10)
  check("stopped: the tick doesn't restart it", sim.taps[1].on == false)
end

-- ---------- 4b. paused (the hub's Pause for 1 Hour): no nags, but the typing still counts ----------
do
  local function ticks() local n = 0; for _, t in ipairs(sim.timers) do if t.on and t.interval == 5 then n = n + 1 end end; return n end
  local M = load()
  M.pause()
  sim.type(chars(200)); sim.advance(5)
  check("paused: no nags", #sim.alerts == 0 and #sim.played == 0)
  check("…but the typing counts, and the tick saves it", store["typingNag.chars"] == 200 and sim.taps[1].on == true, store["typingNag.chars"])
  sim.type(chars(59)); M.start(); sim.type("x")
  check("back on: a fresh burst (what you typed while paused never nags)", #sim.alerts == 0)
  sim.type(chars(59))
  check("…then it nags as usual", #sim.alerts == 1)
  check("…with one 5 s tick, not two", ticks() == 1, ticks())
  M.pause(); sim.type(chars(100)); M.stop()
  local counted = store["typingNag.chars"]
  check("Turn Off while paused saves the count", counted == 200 + 60 + 59 + 100, counted)
  sim.type(chars(100)); sim.advance(10)
  check("…and stops the counting", store["typingNag.chars"] == counted and sim.taps[1].on == false and ticks() == 0)

  M = load({ start = false })  -- loaded during a pause (after a reload)
  M.pause()
  sim.type(chars(100)); sim.advance(5)
  check("paused from the start: counts, doesn't nag", store["typingNag.chars"] == 100 and #sim.alerts == 0)
end

-- ---------- 5. today's count ----------
do
  local M = load()
  sim.type(chars(60)); sim.advance(5); sim.type(chars(60)); sim.advance(5)
  check("2 nags today", M.nagsToday == 2)
  M = load({ keep = true })
  check("the count survives a reload", M.nagsToday == 2 and M.badge() == "2")
  local r = refreshes
  sim.advance(14 * 3600 + 10)  -- 10:00 → past midnight
  check("after midnight the count starts over", M.nagsToday == 0 and store["typingNag.nags"] == 0)
  check("…and the hub redraws without the number", refreshes > r and M.badge() == nil)
  check("…status says 0", M.status()[1] == "0 nags today")
  sim.type(chars(60))
  check("first nag of the new day is 1", M.nagsToday == 1)
  store["typingNag.day"] = "2026-11-30"; store["typingNag.nags"] = 9
  M = load({ keep = true })
  check("a count saved on an earlier day isn't shown", M.nagsToday == 0)
end

-- ---------- 6. voice and sound menus ----------
do
  local M = load()
  local items = sim.checkItems(M.menu(), "typing-nag")
  local voice = sim.find(items, "Voice Escalation")
  check("voice item names the voice and is on", voice and voice.title == "Voice Escalation (Zarvox)" and voice.checked == true)
  voice.fn()
  check("turning voice off is saved", store["typingNag.voice"] == false)
  sim.type(chars(100)); sim.advance(2)
  check("voice off: no speech on the 2nd nag", says() == 0 and #sim.alerts == 2)
  M = load({ keep = true })
  check("voice off survives a reload", sim.find(M.menu(), "Voice Escalation").checked == false)
  sim.find(M.menu(), "Voice Escalation").fn()
  check("turning it on plays a sample line", says() == 1 and store["typingNag.voice"] == true)

  local sad = sim.find(M.menu(), "Sound", "sad-trombone")
  check("the sound menu lists the pack", sad ~= nil)
  local before = #sim.played
  sad.fn()
  check("picking a sound plays it and saves it", #sim.played == before + 1 and store["typingNag.sound"] == "sad-trombone")
  check("…and it's ticked", sim.find(M.menu(), "Sound", "sad-trombone").checked == true)
  sim.type(chars(60))
  check("the next nag uses it", sim.played[#sim.played]:match("sad%-trombone%.mp3$"))
  check("macOS sounds are in a submenu", sim.find(M.menu(), "Sound", "macOS Sounds", "Glass") ~= nil)
  sim.find(M.menu(), "Sound", "Random").fn()
  sim.type(chars(60), { gap = 0.1 }); sim.advance(5); sim.type(chars(60))
  local last = sim.played[#sim.played]
  check("random picks from the pack", last and last:match("/sounds/[%w%-]+%.mp3$"), last)

  load({ config = { voice = "Nobody" } })
  sim.type(chars(100)); sim.advance(2)
  check("a voice that isn't installed falls back to the default voice", says() == 1 and lastSay().args[1] ~= "-v", lastSay() and lastSay().args[1])
  load({ config = { voiceFrom = 0 } })
  sim.type(chars(200)); sim.advance(2)
  check("voiceFrom = 0: never speaks", says() == 0)
  load({ config = { threshold = 20, repeatEvery = 10 } })
  sim.type(chars(30))
  check("threshold and repeatEvery from your settings", #sim.alerts == 2)
end

-- ---------- 6b. Nag After (the threshold, from the menu) ----------
do
  local M = load()
  local nag = sim.find(M.menu(), "Nag After")
  check("Nag After lists 40, 60, 80, 120; 60 ticked", nag and #nag.menu == 4 and sim.find(nag.menu, "60 Characters").checked == true)
  sim.find(M.menu(), "Nag After", "40 Characters").fn()
  sim.type(chars(39))
  check("40: no nag at 39", #sim.alerts == 0)
  sim.type("x")
  check("40: a nag at 40", #sim.alerts == 1 and store["typingNag.threshold"] == 40)
  M = load({ keep = true, config = { threshold = 70 } })
  check("the menu's choice survives a reload and wins over the settings file", sim.find(M.menu(), "Nag After", "40 Characters").checked == true)
  store["typingNag.threshold"] = nil
  M = load({ keep = true, config = { threshold = 70 } })
  check("a value from the settings file is listed and ticked", sim.find(M.menu(), "Nag After", "70 Characters").checked == true
    and #sim.find(M.menu(), "Nag After").menu == 5)
end

-- ---------- 7. moving in from typing nag 1.1–1.4 ----------
do
  load()
  store["typingNag.pausedUntil"] = os.time() + 1800
  load({ keep = true })
  check("a running pause from the old version is handed to the hub", pausedTo == os.time() + 1800, pausedTo)
  check("…and the old key is gone", store["typingNag.pausedUntil"] == nil)
  store["typingNag.pausedUntil"] = os.time() - 60
  load({ keep = true })
  check("an expired old pause is just removed", pausedTo == nil and store["typingNag.pausedUntil"] == nil)
end

-- ---------- 8. typing time ----------
local function typedNow() return store["typingNag.chars"] or 0, store["typingNag.secs"] or 0 end
do
  local M = load()
  sim.type("abc", { gap = 1 }); sim.advance(10); sim.type("d")    -- 2 s, then an 11 s pause
  sim.key("\8", { code = 51 }); sim.advance(1); sim.key("\8", { code = 51 })  -- 0.1 s + 1 s
  M.stop()
  local c, s = typedNow()
  check("typing time is the time between keys, Backspace too; a pause over 4 s isn't typing",
    c == 4 and math.abs(s - 3.1) < 0.001, c .. " chars, " .. s .. " s")

  load()
  sim.type("ab", { gap = 1 }); sim.key("\8", { code = 51 }); sim.advance(5)
  c, s = typedNow()
  check("Backspace adds time, not characters; the tick saves it", c == 2 and s == 2, c .. " chars, " .. s .. " s")

  load({ config = { ignoreApps = { "com.apple.Terminal" } } })
  sim.frontApp = "com.apple.Terminal"
  sim.type(chars(100)); sim.type(chars(100), { pid = 512 }); sim.advance(5)
  check("ignored apps and keys sent by apps aren't typing", (typedNow()) == 0 and select(2, typedNow()) == 0)
end

-- ---------- 9. the Lost / Typing / Voice table ----------
-- A status line's cells (split at its tabs), e.g. { "Today", "1h 15m", "1h 42m", "27m" }.
local function cells(line)
  local out = {}
  for c in (line:getString() .. "\t"):gmatch("([^\t]*)\t") do out[#out + 1] = c end
  return out
end
local function rowIs(M, i, want)
  local st = M.status()
  local got = st[i] and type(st[i]) ~= "string" and table.concat(cells(st[i]), " | ") or tostring(st[i])
  return got == table.concat(want, " | "), got
end
local function setTyped(day, c, s, wc, ws)
  store["typingNag.day"], store["typingNag.chars"], store["typingNag.secs"] = day, c, s
  store["typingNag.weekChars"], store["typingNag.weekSecs"] = wc or 0, ws or 0
end
do
  local M = load()
  sim.type(chars(100), { gap = 0.25 })
  check("under a minute of typing this week: just the count", #M.status() == 1, #M.status())
  sim.type(chars(2900), { gap = 0.25 })  -- 3000 characters in 12.5 min; 3.3 min by voice
  local st = M.status()
  check("then a header and two rows under the count", #st == 4 and st[1] == M.nagsToday .. " nags today", #st)
  check("the header: Lost first, then Typing and Voice", table.concat(cells(st[2]), "|") == "|Lost|Typing|Voice", st[2]:getString())
  check("all typing counts, not just long bursts: Today 9m lost, 12m typing, 3m by voice", rowIs(M, 3, { "Today", "9m", "12m", "3m" }))
  check("…and This week says the same on the week's first day", rowIs(M, 4, { "This week", "9m", "12m", "3m" }))

  local today = os.date("%Y-%m-%d")
  setTyped(today, 24676, 6120)  -- 102 min typing, 27.4 min by voice
  M = load({ keep = true })
  check("the numbers survive a reload, in the short format: 1h 15m, 1h 42m, 27m", rowIs(M, 3, { "Today", "1h 15m", "1h 42m", "27m" }))
  setTyped(today, 0, 3600)
  M = load({ keep = true })
  check("a whole hour reads 1h; no text, no voice: 0m", rowIs(M, 3, { "Today", "1h", "1h", "0m" }))
  setTyped(today, 100, 40)
  M = load({ keep = true })
  check("under a minute by voice reads <1m", rowIs(M, 3, { "Today", "1m", "1m", "<1m" }))
  setTyped(today, 3060, 636)  -- 10.6 min typing, 3.4 by voice: 7.2 lost, but the row has to add up
  M = load({ keep = true })
  check("Lost is Typing minus Voice as shown, so the row adds up (11m − 3m = 8m)", rowIs(M, 3, { "Today", "8m", "11m", "3m" }))
  setTyped(today, 4500, 1800)
  M = load({ keep = true, config = { speakRate = 450 } })
  check("speakRate from your settings: 4500 characters at 450 a minute is 10m by voice", rowIs(M, 3, { "Today", "20m", "30m", "10m" }))

  -- how the rows are drawn
  M = load({ keep = true })
  local row3 = M.status()[3]
  local lostStyle, restStyle = row3.runs[2][2], row3.runs[3][2]
  check("Light Mode: Lost is a dark gold", lostStyle.color.red == 0.72 and lostStyle.color.list == nil)
  check("…the other cells are macOS's grey for lines you can't click",
    row3.runs[1][2].color.name == "disabledControlTextColor" and restStyle.color.name == "disabledControlTextColor")
  check("…in the menu font, on right-aligned tab stops at 118, 178, 235 pt",
    restStyle.font.size == 13 and restStyle.paragraphStyle.tabStops[1].location == 118
    and restStyle.paragraphStyle.tabStops[3].location == 235 and restStyle.paragraphStyle.tabStops[2].tabStopType == "right")
  check("…and the header is smaller", M.status()[2].runs[1][2].font.size == 11)
  sim.interfaceStyle = "Dark"
  check("Dark Mode: Lost is macOS's own yellow", M.status()[3].runs[2][2].color.name == "systemYellowColor")
  check("the first line is still the plain count (the pinned icon's tooltip)", M.status()[1] == M.nagsToday .. " nags today" and M.nagsToday > 0)
end

-- ---------- 10. this week ----------
do
  local M = load()  -- Tuesday 2026-12-01
  store["typingNag.nags"] = 3
  setTyped("2026-11-30", 0, 3600)  -- Monday
  M = load({ keep = true })
  check("Monday's typing moves to This week; Today starts at 0", rowIs(M, 3, { "Today", "0m", "0m", "0m" })
    and rowIs(M, 4, { "This week", "1h", "1h", "0m" }) and M.status()[1] == "0 nags today")
  check("…and is saved that way", store["typingNag.chars"] == 0 and store["typingNag.weekSecs"] == 3600)
  sim.type(chars(3000), { gap = 0.25 })
  check("with typing today: Today 9m, This week 1h 9m (1h 12m typing, 3m by voice)",
    rowIs(M, 3, { "Today", "9m", "12m", "3m" }) and rowIs(M, 4, { "This week", "1h 9m", "1h 12m", "3m" }), select(2, rowIs(M, 4, {})))
  M.stop(); sim.advance(5 * 86400); M.start()  -- Sunday
  check("Sunday is still the same week", rowIs(M, 3, { "Today", "0m", "0m", "0m" }) and rowIs(M, 4, { "This week", "1h 9m", "1h 12m", "3m" }))
  M.stop(); sim.advance(86400); M.start()  -- Monday
  check("a new week starts on Monday: no table until there's typing", #M.status() == 1 and store["typingNag.weekSecs"] == 0)

  setTyped("2026-12-05", 0, 3600, 0, 7200)  -- last Saturday
  M = load({ keep = true })
  check("days from an earlier week aren't counted", #M.status() == 1)
  sim.type(chars(3000), { gap = 0.25 })
  check("…so This week starts with today", rowIs(M, 4, { "This week", "9m", "12m", "3m" }))
end

print(("typing-nag: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
