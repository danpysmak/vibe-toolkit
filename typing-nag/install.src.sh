#!/bin/bash
# Typing nag: plays a sound when you hand-type a long stretch of text on your Mac.
# Installs Hammerspoon (if missing), drops ~/.hammerspoon/typing-nag.lua + a sound pack + its menu bar icons,
# loads it from init.lua.
# Already installed? Running this again updates it in place; settings, today's count and
# typing-nag-config.lua are kept.
# Remove everything: menu bar mic icon → Uninstall…, or: bash ~/.hammerspoon/typing-nag-uninstall.sh
# (install.sh is generated from install.src.sh by build.sh: version + notes from CHANGELOG.md, sounds/*.mp3 and
# icons/*.png embedded)
set -euo pipefail

NEW="__VERSION__"
OLD=""
if [ -f ~/.hammerspoon/typing-nag.lua ]; then
  OLD=$(sed -n 's/^local VERSION = "\(.*\)"$/\1/p' ~/.hammerspoon/typing-nag.lua)
  OLD=${OLD:-1.0}  # 1.0 predates version numbers
fi
if [ -z "${OLD}" ]; then echo "Installing typing nag ${NEW}…"
elif [ "${OLD}" = "${NEW}" ]; then echo "Typing nag ${NEW} is already installed. Reinstalling it…"
else echo "Updating typing nag ${OLD} → ${NEW}…"; fi

mkdir -p ~/.hammerspoon
if [ ! -d /Applications/Hammerspoon.app ]; then
  command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh"; exit 1; }
  brew install --cask hammerspoon
  touch ~/.hammerspoon/.typing-nag-installed-hammerspoon  # uninstall removes Hammerspoon too
fi

cat > ~/.hammerspoon/typing-nag.lua <<'LUA'
-- Typing nag: a sound + on-screen nudge when you hand-type a long burst of text.
-- Don't edit this file: install.sh replaces it on every update. Put your changes in
-- ~/.hammerspoon/typing-nag-config.lua (kept across updates), then mic icon → Reload.
local VERSION = "__VERSION__"
local cfg = {
  threshold   = 60,     -- characters in one burst before the first nag (~10 words)
  repeatEvery = 40,     -- keep nagging every N more characters
  pauseReset  = 4,      -- seconds without typing that end a burst
  pauseFor    = 60,     -- minutes the menu's Pause lasts before nagging resumes on its own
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

-- Your overrides: typing-nag-config.lua returns a table of any keys above.
local USER_CFG = hs.configdir .. "/typing-nag-config.lua"
local okCfg, user = pcall(dofile, USER_CFG)
if okCfg and type(user) == "table" then
  for k, v in pairs(user) do cfg[k] = v end
elseif not okCfg and hs.fs.attributes(USER_CFG) then
  print("typing-nag: ignoring typing-nag-config.lua: " .. tostring(user))
end

local KEY = "typingNag."  -- hs.settings prefix (sound choice, voice toggle, today's count)
local SOUNDS_DIR = hs.configdir .. "/typing-nag-sounds/"
local M = { enabled = true, version = VERSION }
local count, lastKey, nextNag, burstNags = 0, 0, cfg.threshold, 0

local ignore = {}
for _, id in ipairs(cfg.ignoreApps) do ignore[id] = true end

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

-- ---------- state ----------
local function today() return os.date("%Y-%m-%d") end  -- this Mac's local date
M.nagsToday = hs.settings.get(KEY .. "day") == today() and (hs.settings.get(KEY .. "nags") or 0) or 0

-- A pause is a wall-clock deadline (os.time) saved in settings, so it survives reloads and sleep.
local pausedUntil = hs.settings.get(KEY .. "pausedUntil")
if pausedUntil and pausedUntil > os.time() then M.enabled = false else pausedUntil = nil end
local function untilText() return os.date("%H:%M", pausedUntil) end
local PAUSE_LABEL = cfg.pauseFor == 60 and "1 hour"
  or cfg.pauseFor % 60 == 0 and (cfg.pauseFor // 60) .. " hours" or cfg.pauseFor .. " minutes"

local menu = hs.menubar.new()

-- Menu bar icon: Apple's "music.mic" symbol (a handheld mic), so it doesn't look like the other mic
-- icons in the menu bar. Hammerspoon can't load SF Symbols by name, so install.sh ships it as two
-- PNGs in typing-nag-icons/ (drawn by make_icons.swift). Shown as template images: monochrome,
-- following the menu bar's light/dark colour. Greyed out = paused.
local function icon(file)
  local img = hs.image.imageFromPath(hs.configdir .. "/typing-nag-icons/" .. file)
  -- The PNGs are 4x pixels tagged with their size in points; if that tag were ignored, scale down.
  if img and img:size().w > 30 then img = img:setSize({ w = img:size().w / 4, h = img:size().h / 4 }, true) end
  return img
end
local ICON_ON, ICON_OFF = icon("on.png"), icon("paused.png")

-- Today's count is drawn into the icon image, in the menu bar's own font, instead of being set as
-- a separate title: macOS pads an icon + title item unevenly (number cramped against the mic, a
-- wide gap after it), while an image-only item gets the same even padding as every other icon.
local COUNT_FONT = hs.styledtext.defaultFonts.menuBar or { name = ".AppleSystemUIFont", size = 13 }
local COUNT_GAP = 4  -- points between the mic and the number
local function withCount(img, text)
  if text == "" then return img end
  local st = hs.styledtext.new(text, { font = COUNT_FONT, color = { white = 0, alpha = 1 } })
  local c = hs.canvas.new({ x = 0, y = 0, w = 100, h = 40 })
  c[1] = { type = "text", text = st }
  local t, i = c:minimumTextSize(1, st), img:size()
  local w, h = math.ceil(i.w + COUNT_GAP + t.w), math.ceil(math.max(i.h, t.h))
  c:frame({ x = 0, y = 0, w = w, h = h })
  c[1].frame = { x = w - t.w, y = (h - t.h) / 2, w = t.w, h = t.h }
  c[2] = { type = "image", image = img, frame = { x = 0, y = (h - i.h) / 2, w = i.w, h = i.h } }
  local out = c:imageFromCanvas()
  c:delete()
  return out
end

local function refreshMenu()
  if not menu then return end
  local count = M.nagsToday > 0 and tostring(M.nagsToday) or ""
  if ICON_ON and ICON_OFF then
    local base, shown = M.enabled and ICON_ON or ICON_OFF, M.enabled and count or ""
    local ok, img = pcall(withCount, base, shown)
    if ok and img then
      menu:setIcon(img, true)
      menu:setTitle("")
    else  -- drawing failed: fall back to icon + title
      if not ok then print("typing-nag: couldn't draw the count: " .. tostring(img)) end
      menu:setIcon(base, true)
      menu:setTitle(shown)
    end
  else
    menu:setTitle(M.enabled and ("🎙 " .. count) or "🎙⏸")
  end
  menu:setTooltip("Typing nag: " .. M.nagsToday .. " nags today"
    .. (M.enabled and "" or " (paused until " .. untilText() .. ")"))
end

-- Starts a new count when the date changes. Runs from the 5 s tick, so the menu bar shows 0
-- right after midnight instead of keeping yesterday's number until the next nag.
local function rollDay()
  if hs.settings.get(KEY .. "day") == today() then return end
  hs.settings.set(KEY .. "day", today()); hs.settings.set(KEY .. "nags", 0)
  M.nagsToday = 0
  refreshMenu()
end

local function reset() count = 0; nextNag = cfg.threshold; burstNags = 0 end

local function pause()
  pausedUntil = os.time() + cfg.pauseFor * 60
  hs.settings.set(KEY .. "pausedUntil", pausedUntil)
  M.enabled = false; reset(); refreshMenu()
end

local function resume()
  pausedUntil = nil
  hs.settings.clear(KEY .. "pausedUntil")
  M.enabled = true; reset(); refreshMenu()
end

local function nag()
  rollDay()
  M.nagsToday = M.nagsToday + 1
  hs.settings.set(KEY .. "nags", M.nagsToday)
  burstNags = burstNags + 1
  refreshMenu()
  play(choice)
  hs.alert.closeAll()
  hs.alert.show(cfg.messages[math.min(burstNags, #cfg.messages)], 1.5)
  if voiceOn and cfg.voiceFrom > 0 and burstNags >= cfg.voiceFrom then
    M.voiceTimer = hs.timer.doAfter(0.8, sayLine)  -- let the sound land first
  end
end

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
  if not M.enabled then return false end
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
end):start()

-- Every 5 s: restart the tap if macOS disabled it (it does that to slow taps), start a new
-- day's count after midnight, and end an expired pause.
M.tick = hs.timer.doEvery(5, function()
  if not M.tap:isEnabled() then M.tap:start() end
  rollDay()
  if pausedUntil and os.time() >= pausedUntil then
    resume()
    hs.alert.show("🎙  Typing nag is back on.", 2)
  end
end)

-- ---------- menu ----------
local function soundItem(name, label)
  return { title = label or name, checked = choice == name, fn = function()
    choice = name; hs.settings.set(KEY .. "sound", name); play(name)
  end }
end

local function soundMenu()
  local items = { soundItem("random", "🎲 Random from pack"), { title = "-" } }
  for _, n in ipairs(PACK) do items[#items + 1] = soundItem(n) end
  local sys = {}
  for _, n in ipairs(SYSTEM) do sys[#sys + 1] = soundItem(n) end
  items[#items + 1] = { title = "-" }
  items[#items + 1] = { title = "macOS sounds", menu = sys }
  return items
end

if menu then
  menu:setMenu(function()
    rollDay()
    local items = {
      { title = M.nagsToday .. " nags today", disabled = true },
      { title = "-" },
    }
    if M.enabled then
      items[#items + 1] = { title = "Pause for " .. PAUSE_LABEL, fn = pause }
    else
      items[#items + 1] = { title = "Paused until " .. untilText(), disabled = true }
      items[#items + 1] = { title = "Resume now", fn = resume }
    end
    for _, item in ipairs({
      { title = "Sound", menu = soundMenu() },
      { title = "Voice escalation (" .. cfg.voice .. ")", checked = voiceOn, fn = function()
          voiceOn = not voiceOn; hs.settings.set(KEY .. "voice", voiceOn)
          if voiceOn then sayLine() end
        end },
      { title = "Reload", fn = hs.reload },
      { title = "-" },
      { title = "Uninstall…", fn = function()
          local ok = hs.dialog.blockAlert("Remove typing nag?",
            "Deletes it from this Mac (and Hammerspoon, if typing nag installed it).",
            "Uninstall", "Cancel")
          if ok ~= "Uninstall" then return end
          if hs.fs.attributes(os.getenv("HOME") .. "/.hammerspoon/.typing-nag-installed-hammerspoon") then
            hs.autoLaunch(false)
          end
          hs.execute("/usr/bin/nohup /bin/bash ~/.hammerspoon/typing-nag-uninstall.sh >/dev/null 2>&1 &")
        end },
      { title = "Version " .. VERSION, disabled = true },
    }) do items[#items + 1] = item end
    return items
  end)
end
refreshMenu()
hs.settings.set(KEY .. "loadedAt", os.date("%Y-%m-%d %H:%M:%S"))  -- lets you confirm a clean load

return M
LUA

rm -rf ~/.hammerspoon/typing-nag-sounds && mkdir -p ~/.hammerspoon/typing-nag-sounds
base64 --decode > /tmp/typing-nag-sounds.tgz <<'B64'
__SOUNDS_B64__
B64
tar -xzf /tmp/typing-nag-sounds.tgz -C ~/.hammerspoon/typing-nag-sounds && rm /tmp/typing-nag-sounds.tgz

rm -rf ~/.hammerspoon/typing-nag-icons && mkdir -p ~/.hammerspoon/typing-nag-icons
base64 --decode > /tmp/typing-nag-icons.tgz <<'B64'
__ICONS_B64__
B64
tar -xzf /tmp/typing-nag-icons.tgz -C ~/.hammerspoon/typing-nag-icons && rm /tmp/typing-nag-icons.tgz

cat > ~/.hammerspoon/typing-nag-uninstall.sh <<'SH'
#!/bin/bash
# Removes typing nag. If its installer also installed Hammerspoon, removes Hammerspoon too.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
HS=~/.hammerspoon
killall Hammerspoon 2>/dev/null && sleep 1
sed -i '' '/-- typing-nag$/d' "$HS/init.lua" 2>/dev/null
rm -rf "$HS/typing-nag.lua" "$HS/typing-nag-config.lua" "$HS/typing-nag-sounds" "$HS/typing-nag-icons" "$HS/typing-nag-uninstall.sh"
for k in sound voice day nags pausedUntil loadedAt; do defaults delete org.hammerspoon.Hammerspoon "typingNag.$k" 2>/dev/null; done
if [ -f "$HS/.typing-nag-installed-hammerspoon" ]; then
  rm -f "$HS/.typing-nag-installed-hammerspoon"
  brew uninstall --cask hammerspoon 2>/dev/null || rm -rf /Applications/Hammerspoon.app
  defaults delete org.hammerspoon.Hammerspoon 2>/dev/null
  tccutil reset All org.hammerspoon.Hammerspoon 2>/dev/null
  [ -s "$HS/init.lua" ] && grep -q '[^[:space:]]' "$HS/init.lua" || rm -f "$HS/init.lua"
  rmdir "$HS/Spoons" "$HS" 2>/dev/null
else
  open -a Hammerspoon  # it was yours before typing nag; leave it running
fi
osascript -e 'display notification "Typing nag removed." with title "Typing nag"'
echo "Typing nag removed."
SH

# Your settings: created once, never overwritten by updates.
[ -f ~/.hammerspoon/typing-nag-config.lua ] || cat > ~/.hammerspoon/typing-nag-config.lua <<'LUA'
-- Typing nag settings. Updates never touch this file.
-- Uncomment and change anything, then mic icon → Reload. All options, with defaults,
-- are in the cfg block at the top of typing-nag.lua.
return {
  -- threshold   = 60,        -- characters before the first nag
  -- repeatEvery = 40,        -- nag again every N more characters
  -- pauseFor    = 60,        -- minutes "Pause" lasts
  -- voice       = "Zarvox",  -- or "Bad News", "Whisper", "Fred", ...
  -- ignoreApps  = { "com.apple.Terminal", "com.microsoft.VSCode" },
}
LUA

# Every line typing nag adds to init.lua ends in "-- typing-nag" so uninstall can strip exactly those.
touch ~/.hammerspoon/init.lua
if ! grep -q -- '-- typing-nag$' ~/.hammerspoon/init.lua; then
  echo 'typingNag = require("typing-nag") -- typing-nag' >> ~/.hammerspoon/init.lua
  [ -f ~/.hammerspoon/.typing-nag-installed-hammerspoon ] \
    && echo 'hs.autoLaunch(true) -- typing-nag' >> ~/.hammerspoon/init.lua
fi

killall Hammerspoon 2>/dev/null && sleep 1 || true
open -a Hammerspoon
echo
if [ -n "${OLD}" ] && [ "${OLD}" != "${NEW}" ]; then
  echo "Updated to ${NEW}. Your sound, voice setting, today's count and your own settings are kept."
  echo
  echo "What's new in ${NEW}:"
  cat <<'NOTES'
__NOTES__
NOTES
elif [ -n "${OLD}" ]; then
  echo "Done. Typing nag ${NEW} reinstalled."
else
  echo "Done. If there's no mic icon in the menu bar yet:"
  echo "  System Settings → Privacy & Security → Accessibility → turn on Hammerspoon,"
  echo "  then Hammerspoon menu bar icon → Reload Config."
  echo "Pick a sound: mic icon → Sound. Remove it later: mic icon → Uninstall…"
fi
