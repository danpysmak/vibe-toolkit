-- Typing Nag: a sound and an on-screen nudge when you hand-type a long burst of text, and in
-- its menu, the time typing cost you today and this week compared with saying it.
-- A Vibe Toolkit tool: the hub loads it, turns it on and off, and shows its menu and icon.
-- Don't edit the installed copy: updates replace it. Your settings go in
-- ~/.hammerspoon/vibe-toolkit/config/typing-nag.lua (its menu has the common ones), which updates never touch.
local ctx = ...
local cfg = {
  threshold   = 60,     -- characters in one burst before the first nag (~10 words)
  repeatEvery = 40,     -- keep nagging every N more characters
  pauseReset  = 4,      -- seconds without typing that end a burst
  volume      = 1.0,
  voice       = "Zarvox", -- macOS voice for escalation: "Bad News", "Whisper", "Trinoids", "Fred", ...
  voiceFrom   = 2,      -- start talking at the Nth nag of one burst (0 = never)
  messages    = {       -- on-screen text, escalating within one burst
    "🎙  Dictate it. Fn Fn.",
    "🐒  Still typing? Use your voice.",
    "🪨  Stone-age input detected.",
    "🔥  That's a paragraph. Say it.",
  },
  voiceLines  = {
    "Ook ook. Use your voice.",
    "Stone age typing detected.",
    "Step away from the keyboard.",
    "You could have said that by now.",
  },
  ignoreApps  = {       -- bundle IDs where typing is fine, e.g.:
    -- "com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.VSCode",
  },
  ignoreSynthetic = true, -- skip keystrokes sent by apps (text expanders, dictation tools)
  speakRate   = 900,    -- characters a minute by voice (~150 words), for the Voice column in the menu
}
for k, v in pairs(ctx.config or {}) do cfg[k] = v end

local KEY = "typingNag."  -- hs.settings prefix: sound choice, voice toggle, threshold, today's count and typing
-- What you pick in the menu wins over the settings file.
if type(hs.settings.get(KEY .. "threshold")) == "number" then cfg.threshold = hs.settings.get(KEY .. "threshold") end
local SOUNDS_DIR = ctx.dir .. "/sounds/"
local M = {}
local count, lastKey, nextNag, burstNags = 0, 0, cfg.threshold, 0

local ignore = {}
for _, id in ipairs(cfg.ignoreApps) do ignore[id] = true end

-- Before Vibe Toolkit, typing nag kept its own pause. Hand a pause that's still running to the hub.
local legacyPause = hs.settings.get(KEY .. "pausedUntil")
if legacyPause ~= nil then
  hs.settings.clear(KEY .. "pausedUntil")
  if type(legacyPause) == "number" and legacyPause > os.time() then ctx.pauseUntil(legacyPause) end
end

-- ---------- sounds ----------
local PACK = {}
if hs.fs.attributes(SOUNDS_DIR) then
  for f in hs.fs.dir(SOUNDS_DIR) do
    local name = f:match("^(.+)%.mp3$")
    if name then PACK[#PACK + 1] = name end
  end
  table.sort(PACK)
end
local SYSTEM = hs.sound.systemSounds()
table.sort(SYSTEM)

local choice = hs.settings.get(KEY .. "sound")
  or (hs.fs.attributes(SOUNDS_DIR .. "club-bonk.mp3") and "club-bonk" or "Funk")

local cache = {}
local function play(name)
  if name == "random" then name = #PACK > 0 and PACK[math.random(#PACK)] or "Funk" end
  if cache[name] == nil then
    local s = hs.fs.attributes(SOUNDS_DIR .. name .. ".mp3")
      and hs.sound.getByFile(SOUNDS_DIR .. name .. ".mp3") or hs.sound.getByName(name)
    if s then s:volume(cfg.volume) end
    cache[name] = s or false
  end
  if cache[name] then cache[name]:stop(); cache[name]:play() end
end

-- ---------- voice ----------
-- Uses /usr/bin/say: hs.speech can't see novelty voices like Zarvox on recent macOS.
local voices = "\n" .. (hs.execute("/usr/bin/say -v '?'") or "")
local voiceArgs = voices:find("\n" .. cfg.voice .. " ", 1, true) and { "-v", cfg.voice } or {}
local voiceOn = hs.settings.get(KEY .. "voice") ~= false

local function sayLine()
  if M.sayTask and M.sayTask:isRunning() then return end
  local args = { table.unpack(voiceArgs) }
  args[#args + 1] = cfg.voiceLines[math.random(#cfg.voiceLines)]
  M.sayTask = hs.task.new("/usr/bin/say", nil, args)
  M.sayTask:start()
end

-- ---------- today's count, and the time typing took ----------
local function today() return os.date("%Y-%m-%d") end  -- this Mac's local date
local day = hs.settings.get(KEY .. "day")               -- the day the saved numbers are for
M.nagsToday = day == today() and (hs.settings.get(KEY .. "nags") or 0) or 0

-- Characters typed and seconds spent typing them, for `day` and for the earlier days of its week.
-- Only the totals: never which keys. Saved by the 5 s tick, not on every key (a slow key watcher
-- gets disabled by macOS).
local TYPED = { "chars", "secs", "weekChars", "weekSecs" }
local typed, typedDirty, lastTyped = {}, false, nil
for _, k in ipairs(TYPED) do
  local v = hs.settings.get(KEY .. k)
  typed[k] = type(v) == "number" and v or 0
end
local function saveTyped()
  for _, k in ipairs(TYPED) do hs.settings.set(KEY .. k, typed[k]) end
  typedDirty = false
end

-- The Monday of a "YYYY-MM-DD" date's week, as "YYYY-MM-DD" (nil if it isn't a date).
local function weekOf(date)
  local y, m, d = tostring(date):match("^(%d+)-(%d+)-(%d+)$")
  if not y then return nil end
  local noon = os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
  local back = (os.date("*t", noon).wday + 5) % 7  -- days since Monday (wday 1 = Sunday)
  return os.date("%Y-%m-%d", noon - back * 86400)
end

-- Starts a new day when the date changes: the count goes back to 0, and the day's typing joins
-- the week's (or the week starts over on a Monday). Runs from the 5 s tick, so the menu bar shows
-- no number right after midnight instead of keeping yesterday's until the next nag.
local function rollDay()
  local now = today()
  if day == now then return end
  if day and weekOf(day) == weekOf(now) then
    typed.weekChars = typed.weekChars + typed.chars; typed.weekSecs = typed.weekSecs + typed.secs
  else
    typed.weekChars, typed.weekSecs = 0, 0
  end
  typed.chars, typed.secs = 0, 0
  day = now
  hs.settings.set(KEY .. "day", now); hs.settings.set(KEY .. "nags", 0)
  saveTyped()
  M.nagsToday = 0
  ctx.refresh()
end

-- Every key typed adds the time since the one before, unless typing had stopped in between (a
-- pause longer than pauseReset, the same rule that ends a burst).
local function addTyping(now, chars)
  rollDay()
  if lastTyped and now - lastTyped <= cfg.pauseReset then typed.secs = typed.secs + (now - lastTyped) end
  lastTyped = now
  typed.chars = typed.chars + chars
  typedDirty = true
end

-- ---------- the table atop its menu ----------
--                  Lost  Typing  Voice
--   Today        1h 15m  1h 42m    27m
--   This week    5h 50m  7h 50m     2h
-- Voice is how long saying the same characters would take. Lost is Typing minus Voice, worked
-- out from the rounded minutes, so the row always adds up.
local function minutes(secs) return math.floor(secs / 60 + 0.5) end
local function hm(m, secs)  -- "0m", "<1m", "27m", "2h", "1h 42m"
  if m == 0 then return (secs or 0) > 0 and "<1m" or "0m" end
  if m < 60 then return m .. "m" end
  local h, r = math.floor(m / 60), m % 60
  return h .. "h" .. (r > 0 and (" " .. r .. "m") or "")
end

-- Columns line up on right-aligned tab stops: the right edges of Lost, Typing and Voice, in points
-- from the start of the line. Measured with macOS 26's 13 pt menu font: "This week" is 61 pt and
-- "1h 56m" about 45 pt wide, so a full week's numbers keep about 12 pt between columns ("10h 50m",
-- 53 pt, still fits).
local MENU_FONT = hs.styledtext.defaultFonts.menu or { name = ".AppleSystemUIFont", size = 13 }
local HEAD_FONT = { name = MENU_FONT.name, size = 11 }
local PARA = { tabStops = {
  { location = 118, tabStopType = "right" }, { location = 178, tabStopType = "right" },
  { location = 235, tabStopType = "right" },
} }
-- Styled text keeps its own colors in a menu, so the grey is set too: the one macOS uses for
-- lines you can't click. Lost is yellow: macOS's own in Dark Mode, a darker gold in Light Mode,
-- where that yellow is hard to read on a light menu.
local GREY = { list = "System", name = "disabledControlTextColor" }
local YELLOW_DARK = { list = "System", name = "systemYellowColor" }
local YELLOW_LIGHT = { red = 0.72, green = 0.55, blue = 0 }

local function cell(text, color, font)
  return hs.styledtext.new(text, { font = font or MENU_FONT, color = color or GREY, paragraphStyle = PARA })
end
local function row(label, chars, secs, yellow)
  local voice = chars / cfg.speakRate * 60
  local t, v = minutes(secs), minutes(voice)
  return cell(label) .. cell("\t" .. hm(math.max(0, t - v)), yellow)
    .. cell("\t" .. hm(t, secs) .. "\t" .. hm(v, voice))
end

local function reset() count = 0; nextNag = cfg.threshold; burstNags = 0 end

local function nag()
  rollDay()
  M.nagsToday = M.nagsToday + 1
  hs.settings.set(KEY .. "nags", M.nagsToday)
  burstNags = burstNags + 1
  ctx.refresh()
  play(choice)
  hs.alert.closeAll()
  hs.alert.show(cfg.messages[math.min(burstNags, #cfg.messages)], 1.5)
  if voiceOn and cfg.voiceFrom > 0 and burstNags >= cfg.voiceFrom then
    M.voiceTimer = hs.timer.doAfter(0.8, sayLine)  -- let the sound land first
  end
end

-- ---------- typing ----------
-- Printable text only: drops arrows/F-keys (Apple private-use range) and control chars.
local function isPrintable(chars)
  if not chars or chars == "" then return false end
  local ok, cp = pcall(utf8.codepoint, chars, 1)
  if not ok then return false end
  return cp >= 32 and cp ~= 127 and not (cp >= 0xF700 and cp <= 0xF8FF)
end

local keycodes = hs.keycodes.map
local RESET_KEYS = {
  [keycodes["return"]] = true, [keycodes.padenter] = true,
  [keycodes.tab] = true, [keycodes.escape] = true,
}
local SKIP_KEYS = { [keycodes.delete] = true, [keycodes.forwarddelete] = true }

M.tap = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function(e)
  if cfg.ignoreSynthetic
    and e:getProperty(hs.eventtap.event.properties.eventSourceUnixProcessID) ~= 0 then
    return false
  end

  local now = hs.timer.secondsSinceEpoch()
  if now - lastKey > cfg.pauseReset then reset() end
  lastKey = now

  local flags = e:getFlags()
  local code = e:getKeyCode()
  if flags.cmd or flags.ctrl or RESET_KEYS[code] then reset(); return false end
  local deleting = SKIP_KEYS[code]
  if not deleting and not isPrintable(e:getCharacters(true)) then return false end

  local app = hs.application.frontmostApplication()
  if app and ignore[app:bundleID() or ""] then lastTyped = nil; return false end

  -- Typing time counts every key, Backspace too (fixing typos is part of typing); the burst
  -- and the characters count only printable ones.
  addTyping(now, deleting and 0 or 1)
  if deleting then return false end

  count = count + 1
  if count >= nextNag then
    nextNag = nextNag + cfg.repeatEvery
    nag()
  end
  return false -- never swallow the key
end)

-- ---------- what the hub calls ----------
function M.start()
  reset()
  M.tap:start()
  -- Every 5 s: restart the key watcher if macOS disabled it (it does that to slow watchers), and
  -- start a new day's count after midnight.
  M.tick = hs.timer.doEvery(5, function()
    if not M.tap:isEnabled() then M.tap:start() end
    rollDay()
    if typedDirty then saveTyped() end
  end)
end

function M.stop()
  M.tap:stop()
  if M.tick then M.tick:stop(); M.tick = nil end
  if M.voiceTimer then M.voiceTimer:stop(); M.voiceTimer = nil end
  if typedDirty then saveTyped() end
  lastTyped = nil
  reset()
end

-- Grey lines atop its menu: today's count, then the table (today, and this week since Monday)
-- once there's a minute of typing this week.
function M.status()
  rollDay()
  local out = { M.nagsToday == 1 and "1 nag today" or (M.nagsToday .. " nags today") }
  local weekChars, weekSecs = typed.weekChars + typed.chars, typed.weekSecs + typed.secs
  if minutes(weekSecs) < 1 then return out end
  local yellow = hs.host.interfaceStyle() == "Dark" and YELLOW_DARK or YELLOW_LIGHT
  out[#out + 1] = cell("\tLost\tTyping\tVoice", GREY, HEAD_FONT)
  out[#out + 1] = row("Today", typed.chars, typed.secs, yellow)
  out[#out + 1] = row("This week", weekChars, weekSecs, yellow)
  return out
end

-- Today's count, drawn next to the icon when it's in the menu bar.
function M.badge()
  return M.nagsToday > 0 and tostring(M.nagsToday) or nil
end

local function soundItem(name, label)
  return { title = label or name, checked = choice == name, fn = function()
    choice = name; hs.settings.set(KEY .. "sound", name); play(name)
  end }
end

-- How It's Counted: what the table's numbers mean, in grey lines, true for this Mac's settings.
-- The same rules are in README.md; keep them in step.
local function howItsCounted()
  local items = {}
  local function line(s) items[#items + 1] = { title = s, disabled = true } end
  line("Lost: how much longer typing took than talking")
  line("Typing: the time between your keystrokes")
  line(("A pause over %g seconds isn't typing"):format(cfg.pauseReset))
  line(("Voice: the same text at about %d words a minute"):format(math.floor(cfg.speakRate / 60 + 0.5) * 10))
  items[#items + 1] = { title = "-" }
  line("Every app counts, except ones you ignore")
  if cfg.ignoreSynthetic then line("Text that dictation inserts doesn't count") end
  line("Today starts at midnight, the week on Monday")
  return items
end

local THRESHOLDS = { 40, 60, 80, 120 }
local function thresholdMenu()
  local list = { table.unpack(THRESHOLDS) }
  local found = false
  for _, n in ipairs(list) do found = found or n == cfg.threshold end
  if not found then list[#list + 1] = cfg.threshold; table.sort(list) end  -- a value from your settings file
  local items = {}
  for _, n in ipairs(list) do
    items[#items + 1] = { title = n .. " Characters", checked = cfg.threshold == n, fn = function()
      cfg.threshold = n; hs.settings.set(KEY .. "threshold", n); reset()
    end }
  end
  return items
end

function M.menu()
  local sounds = { soundItem("random", "Random from the Pack"), { title = "-" } }
  for _, n in ipairs(PACK) do sounds[#sounds + 1] = soundItem(n) end
  local sys = {}
  for _, n in ipairs(SYSTEM) do sys[#sys + 1] = soundItem(n) end
  sounds[#sounds + 1] = { title = "-" }
  sounds[#sounds + 1] = { title = "macOS Sounds", menu = sys }
  return {
    { title = "Sound", menu = sounds },
    { title = "Voice Escalation (" .. cfg.voice .. ")", checked = voiceOn, fn = function()
        voiceOn = not voiceOn; hs.settings.set(KEY .. "voice", voiceOn)
        if voiceOn then sayLine() end
      end },
    { title = "Nag After", menu = thresholdMenu() },
    { title = "How It's Counted", menu = howItsCounted() },
  }
end

return M
