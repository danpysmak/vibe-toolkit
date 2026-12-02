-- Typing Nag: a sound and an on-screen nudge when you hand-type a long burst of text.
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
}
for k, v in pairs(ctx.config or {}) do cfg[k] = v end

local KEY = "typingNag."  -- hs.settings prefix: sound choice, voice toggle, threshold, today's count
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

-- ---------- today's count ----------
local function today() return os.date("%Y-%m-%d") end  -- this Mac's local date
M.nagsToday = hs.settings.get(KEY .. "day") == today() and (hs.settings.get(KEY .. "nags") or 0) or 0

-- Starts a new count when the date changes. Runs from the 5 s tick, so the menu bar shows no
-- number right after midnight instead of keeping yesterday's until the next nag.
local function rollDay()
  if hs.settings.get(KEY .. "day") == today() then return end
  hs.settings.set(KEY .. "day", today()); hs.settings.set(KEY .. "nags", 0)
  M.nagsToday = 0
  ctx.refresh()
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
  if SKIP_KEYS[code] or not isPrintable(e:getCharacters(true)) then return false end

  local app = hs.application.frontmostApplication()
  if app and ignore[app:bundleID() or ""] then return false end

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
  end)
end

function M.stop()
  M.tap:stop()
  if M.tick then M.tick:stop(); M.tick = nil end
  if M.voiceTimer then M.voiceTimer:stop(); M.voiceTimer = nil end
  reset()
end

function M.status()
  rollDay()
  return { M.nagsToday == 1 and "1 nag today" or (M.nagsToday .. " nags today") }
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
  }
end

return M
