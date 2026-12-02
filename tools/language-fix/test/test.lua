-- Simulator tests for language-fix.lua: a fake Hammerspoon (clipboard, keyboard layouts, clock,
-- key events) and a fake app with a text field that reacts to ⌘C/⌘V like real apps do.
-- Run from the package folder: lua test/test.lua   (needs test/cases.lua: node test/reference.js)
local DIR = arg[0]:match("^(.*)/test/[^/]+$") or "."
local MODULE = DIR .. "/language-fix.lua"
local pass, fail = 0, 0
local function check(name, cond, detail)
  if cond then pass = pass + 1 else
    fail = fail + 1
    print("FAIL  " .. name .. (detail and ("  →  " .. tostring(detail)) or ""))
  end
end

-- ---------- fake clock + timers ----------
local clock, timers = 1000.0, {}
local function newTimer(delay, interval, fn)
  local t = { at = clock + delay, interval = interval, fn = fn, running = true }
  function t:stop() self.running = false end
  timers[#timers + 1] = t
  return t
end
local function advance(dt)
  local target = clock + dt
  while true do
    local nxt
    for _, t in ipairs(timers) do
      if t.running and t.at <= target and (not nxt or t.at < nxt.at) then nxt = t end
    end
    if not nxt then break end
    clock = nxt.at
    if nxt.interval then nxt.at = nxt.at + nxt.interval else nxt.running = false end
    nxt.fn()
  end
  clock = target
end

-- ---------- fake clipboard ----------
local PB = { items = {}, cc = 0, failRead = false }
local function copyT(t) local c = {}; for k, v in pairs(t) do c[k] = v end; return c end
local function setItems(items) PB.items = items; PB.cc = PB.cc + 1 end
local function types(item) local r = {}; for k in pairs(item or {}) do r[#r + 1] = k end; table.sort(r); return r end
local pasteboard = {
  changeCount = function() return PB.cc end,
  readString = function()
    if PB.failRead then PB.failRead = false; error("simulated read failure") end
    return PB.items[1] and PB.items[1]["public.utf8-plain-text"]
  end,
  readAllData = function() return copyT(PB.items[1] or {}) end,
  writeAllData = function(a, b) setItems({ copyT(b or a) }); return true end,
  allContentTypes = function() local r = {}; for i, it in ipairs(PB.items) do r[i] = types(it) end; return r end,
  contentTypes = function() return types(PB.items[1]) end,
  readDataForUTI = function(_, uti) return PB.items[1] and PB.items[1][uti] end,
  readURL = function(_, all)
    local r = {}
    for _, it in ipairs(PB.items) do
      if it["public.file-url"] then r[#r + 1] = { url = it["public.file-url"], __luaSkinType = "NSURL" } end
    end
    if #r == 0 then return nil end
    return all and r or r[1]
  end,
  writeObjects = function(objs)
    local items = {}
    for i, o in ipairs(objs) do items[i] = { ["public.file-url"] = o.url } end
    setItems(items); return true
  end,
  clearContents = function() setItems({}); return true end,
}

-- ---------- fake app with a text field ----------
-- mode: "normal" (copies the selection, nothing if empty), "vscode"/"zed"/"plainline" (copy
-- the whole line when nothing is selected), "nocopy" (never copies).
local App
local function newApp(o)
  App = { id = o.id or "com.apple.TextEdit", text = o.text or "", mode = o.mode or "normal",
    copyDelay = o.copyDelay or 0.02, pasteDelay = o.pasteDelay or 0.02, keys = {} }
  App.s, App.e = o.s or 0, o.e or #App.text
  if o.selected then
    local i, j = App.text:find(o.selected, 1, true); App.s, App.e = i - 1, j
  end
  return App
end
local function utf16(s) return (s:gsub(".", "%0\0")) end
local function onKey(code)
  App.keys[#App.keys + 1] = code
  if code == 8 then -- ⌘C
    newTimer(App.copyDelay, nil, function()
      local sel = App.text:sub(App.s + 1, App.e)
      if sel ~= "" and App.mode ~= "nocopy" then
        local item = { ["public.utf8-plain-text"] = sel, ["public.rtf"] = "{\\rtf1 " .. sel .. "}" }
        if App.mode == "vscode" then
          item["org.chromium.web-custom-data"] = utf16('vscode-editor-data{"version":1,"isFromEmptySelection":false}')
        elseif App.mode == "zed" then
          item["zed-metadata"] = '[{"len":3,"is_entire_line":false,"first_line_indent":0}]'
        end
        setItems({ item })
      elseif sel == "" and App.mode ~= "normal" and App.mode ~= "nocopy" then
        local line = App.text:match("^[^\n]*") .. "\n"
        local item = { ["public.utf8-plain-text"] = line }
        if App.mode == "vscode" then
          item["org.chromium.web-custom-data"] = utf16('vscode-editor-data{"version":1,"isFromEmptySelection":true,"multicursorText":null}')
        elseif App.mode == "zed" then
          item["zed-metadata"] = '[{"len":7,"is_entire_line":true,"first_line_indent":0}]'
        end
        setItems({ item })
      end
    end)
  elseif code == 9 then -- ⌘V: reads the clipboard when it gets to it (web apps can be late)
    newTimer(App.pasteDelay, nil, function()
      local t = PB.items[1] and PB.items[1]["public.utf8-plain-text"] or ""
      App.text = App.text:sub(1, App.s) .. t .. App.text:sub(App.e + 1)
      App.s, App.e = App.s + #t, App.s + #t
    end)
  end
end

-- ---------- fake hs ----------
local layout, alerts, hotkeys
local CONFIG_DIR = os.getenv("TMPDIR") or "/tmp"
CONFIG_DIR = CONFIG_DIR:gsub("/$", "") .. "/language-fix-test-" .. tostring(os.time())
os.execute("mkdir -p '" .. CONFIG_DIR .. "'")
local printed = {}
local realPrint = print
hs = {
  configdir = CONFIG_DIR,
  fs = { attributes = function(p) local f = io.open(p); if f then f:close(); return {} end end },
  pasteboard = pasteboard,
  timer = {
    secondsSinceEpoch = function() return clock end,
    doEvery = function(i, fn) return newTimer(i, i, fn) end,
    doAfter = function(d, fn) return newTimer(d, nil, fn) end,
  },
  eventtap = { event = { newKeyEvent = function(mods, code, down)
    return { post = function() if down and mods[1] == "cmd" then onKey(code) end end }
  end } },
  keycodes = {
    map = { f13 = 105 },
    currentSourceID = function(id)
      if id then layout = id; return true end
      return layout
    end,
  },
  hotkey = { new = function(mods, code, fn)
    local h = { mods = mods, code = code, fn = fn, on = false }
    hotkeys[#hotkeys + 1] = h
    return { enable = function(self) h.on = true; return self end, disable = function(self) h.on = false; return self end }
  end },
  alert = { show = function(msg) alerts[#alerts + 1] = msg end },
  application = { frontmostApplication = function() return { bundleID = function() return App.id end } end },
  settings = {
    get = function(k) assert(type(k) == "string"); return SETTINGS[k] end,
    set = function(k, v) assert(type(k) == "string" and v ~= nil); SETTINGS[k] = v end,
  },
}
SETTINGS = {}

local US, RU, UA = "com.apple.keylayout.US", "com.apple.keylayout.RussianWin", "com.apple.keylayout.Ukrainian-PC"
local ORIGINAL = { ["public.utf8-plain-text"] = "MY CLIPBOARD", ["public.rtf"] = "{\\rtf1 MY}" }

local function load(o)
  o = o or {}
  timers, alerts, hotkeys, printed = {}, {}, {}, {}
  layout = o.layout or US
  PB.items, PB.failRead = { copyT(o.clipboard or ORIGINAL) }, false
  if o.clipboardItems then PB.items = o.clipboardItems end
  print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
  local M = assert(loadfile(MODULE))({ id = "language-fix", dir = DIR, config = o.config or {} })  -- what the hub passes
  print = realPrint
  if o.start ~= false then M.start() end
  return M
end
local function clip() return PB.items[1] and PB.items[1]["public.utf8-plain-text"] end
local function isOriginal()
  local i = PB.items[1]
  return #PB.items == 1 and i and i["public.utf8-plain-text"] == "MY CLIPBOARD" and i["public.rtf"] == "{\\rtf1 MY}"
end

-- ---------- 1. conversion matches the original script ----------
do
  local M = load()
  local ok, cases = pcall(dofile, DIR .. "/test/cases.lua")
  check("cases.lua present (run: node test/reference.js)", ok, cases)
  local same, mismatches, fixDiffs = 0, 0, 0
  for _, c in ipairs(ok and cases or {}) do
    local out = M.convert(c[1])
    if out == c[3] then same = same + 1 else
      mismatches = mismatches + 1
      if mismatches <= 5 then check("matches original (Ё-fixed) for " .. ("%q"):format(c[1]), false, ("%q vs %q"):format(out, c[3])) end
    end
    if c[2] ~= c[3] then
      fixDiffs = fixDiffs + 1
      local touches = c[1]:find("Ë", 1, true) or c[1]:find("Ё", 1, true) or c[1]:find("~", 1, true)
      check("fix only affects Ë/Ё/~ inputs", touches, ("%q"):format(c[1]))
    end
  end
  check("all " .. (ok and #cases or 0) .. " cases match the original exactly (with the Ё fix)", mismatches == 0, mismatches .. " mismatches")
  realPrint(("conversion: %d/%d cases identical to the original script; %d differ from the unfixed original only because of the Ё fix")
    :format(same, ok and #cases or 0, fixDiffs))
  check("ghbdtn → привет", M.convert("ghbdtn") == "привет")
  check("руддщ → hello", M.convert("руддщ") == "hello")
  check("` ~ → ё Ё (the fix)", M.convert("`~") == "ёЁ")
  check("ё Ё → ` ~ (the fix)", M.convert("ёЁ") == "`~")
end

-- ---------- 2. hotkey ----------
do
  local M = load({ start = false })
  check("binds ⌘' as the physical key (keycode 39)", #hotkeys == 1 and hotkeys[1].code == 39 and hotkeys[1].mods[1] == "cmd" and #hotkeys[1].mods == 1)
  check("the shortcut is off until the hub starts the tool", hotkeys[1].on == false)
  M.start()
  check("start() turns the shortcut on", hotkeys[1].on == true)
  M.stop()
  check("stop() turns it off (Pause / Turn Off)", hotkeys[1].on == false)
  M.start()
  check("start() again turns it back on", hotkeys[1].on == true)
  check("status names the shortcut", M.status()[1] == "Select text, then press ⌘'", M.status()[1])
  M = load({ config = { hotkey = { mods = { "cmd", "alt" }, key = "A" }, restoreAfter = 0.8 } })
  check("config can change the shortcut (⌥⌘A → keycode 0)", hotkeys[1].code == 0 and hotkeys[1].mods[2] == "alt")
  check("status shows the new shortcut in macOS order", M.status()[1] == "Select text, then press ⌥⌘A", M.status()[1])
  local item = M.menu()[1]
  check("its menu has Switch Keyboard Language Too, on by default", item.title == "Switch Keyboard Language Too" and item.checked == true)
  item.fn()
  check("…turning it off is saved", SETTINGS["languageFix.switchLayout"] == false and M.menu()[1].checked == false)
  M = load({ config = { switchLayout = true } })
  check("…and wins over the settings file after a reload", M.menu()[1].checked == false)
  SETTINGS = {}
  M = load({ config = { hotkey = { mods = { "cmd" }, key = "nosuchkey" } }, start = false })
  local ok, err = pcall(M.start)
  check("an unknown key fails start() with a reason the hub shows", not ok and tostring(err):find("unknown key in the shortcut setting: nosuchkey", 1, true), err)
end

-- ---------- 3. the shortcut, end to end ----------
local function scenario(name, o, after)
  local M = load(o)
  newApp(o.app)
  hotkeys[1].fn()
  advance(o.wait or 0.2)
  after(M)
  advance(2)
end

scenario("en→ru", { app = { text = "ghbdtn" } }, function(M)
  check("en→ru: text converted", App.text == "привет", App.text)
  check("en→ru: layout → Russian", layout == RU, layout)
  check("en→ru: temporary clipboard is marked transient", PB.items[1]["org.nspasteboard.TransientType"] ~= nil)
  check("en→ru: result 'converted'", M.last and M.last.result == "converted")
  advance(0.5)
  check("en→ru: your clipboard is back, all types", isOriginal())
end)

scenario("turned off right after a conversion", { app = { text = "ghbdtn" } }, function(M)
  check("off mid-conversion: text was converted", App.text == "привет", App.text)
  check("off mid-conversion: clipboard still holds the temporary copy", not isOriginal())
  M.stop()
  check("off mid-conversion: your clipboard is back at once", isOriginal())
end)

scenario("ru→en", { layout = RU, app = { text = "руддщ" } }, function()
  check("ru→en: text converted", App.text == "hello", App.text)
  check("ru→en: layout → US", layout == US, layout)
end)

scenario("part of a line", { app = { text = "I said ghbdtn to her", selected = "ghbdtn" } }, function()
  check("only the selection changes", App.text == "I said привет to her", App.text)
end)

scenario("nothing selected", { app = { text = "ghbdtn", s = 3, e = 3 }, wait = 0.7 }, function(M)
  local cc = PB.cc
  check("nothing selected: text untouched", App.text == "ghbdtn")
  check("nothing selected: no paste", #App.keys == 1, #App.keys)
  check("nothing selected: hint shown", alerts[1] == "Select the text first", alerts[1])
  check("nothing selected: layout unchanged", layout == US)
  check("nothing selected: clipboard never touched", isOriginal() and PB.cc == cc)
  check("nothing selected: result", M.last.result == "nothing selected")
end)

for _, mode in ipairs({ "vscode", "zed" }) do
  scenario(mode .. " line copy", { app = { id = "x." .. mode, mode = mode, text = "ghbdtn", s = 2, e = 2 }, wait = 0.7 }, function()
    check(mode .. ": whole-line copy is not converted", App.text == "ghbdtn", App.text)
    check(mode .. ": clipboard restored", isOriginal())
    check(mode .. ": hint shown", alerts[1] == "Select the text first")
  end)
  scenario(mode .. " real selection of a line", { app = { id = "x." .. mode, mode = mode, text = "ghbdtn\nnext", selected = "ghbdtn\n" } }, function()
    check(mode .. ": a selected full line still converts", App.text == "привет\nnext", App.text)
  end)
end

scenario("unlabeled line copy in a code editor", { app = { id = "com.github.atom", mode = "plainline", text = "ghbdtn", s = 1, e = 1 }, wait = 0.7 }, function()
  check("atom: unlabeled whole-line copy is not converted", App.text == "ghbdtn", App.text)
  check("atom: clipboard restored", isOriginal())
end)

scenario("selected line + line break outside code editors", { app = { text = "ghbdtn\nnext", selected = "ghbdtn\n" } }, function()
  check("TextEdit: a selected line with its line break converts", App.text == "привет\nnext", App.text)
end)

scenario("no letters", { app = { text = "12 34" } }, function(M)
  check("digits: text unchanged, nothing pasted", App.text == "12 34" and #App.keys == 1)
  check("digits: layout flips like the old Quick Action", layout == RU, layout)
  check("digits: clipboard restored right away", isOriginal())
  check("digits: result", M.last.result == "unchanged")
end)

scenario("already switched by hand", { layout = US, app = { text = "руддщ" } }, function()
  check("typed in Russian, switched to US by hand: converts", App.text == "hello")
  check("…and stays on US (the old one flipped to Russian)", layout == US, layout)
end)

scenario("unexpected layout", { layout = "com.apple.keylayout.ABC", app = { text = "ghbdtn" } }, function()
  check("ABC layout: converts", App.text == "привет")
  check("ABC layout: switches to Russian (the old one stopped with an error)", layout == RU, layout)
end)

scenario("Ukrainian layout", { layout = UA, app = { text = "руддщ" } }, function()
  check("Ukrainian layout: converts and switches to US", App.text == "hello" and layout == US, layout)
end)

scenario("slow web app paste", { app = { text = "ghbdtn", pasteDelay = 0.35 }, wait = 0.45 }, function()
  check("app that pastes 0.35 s late still gets the converted text", App.text == "привет", App.text)
end)

scenario("slow copy", { app = { text = "ghbdtn", copyDelay = 0.3 }, wait = 0.5 }, function()
  check("app that copies 0.3 s late still converts", App.text == "привет", App.text)
end)

scenario("app never copies", { app = { text = "ghbdtn", mode = "nocopy" }, wait = 0.7 }, function(M)
  check("no copy: gives up after the timeout, nothing changed", App.text == "ghbdtn" and isOriginal() and M.last.result == "nothing selected")
end)

scenario("you copy something new right after", { app = { text = "ghbdtn" }, wait = 0.1 }, function()
  setItems({ { ["public.utf8-plain-text"] = "NEW COPY" } })
  advance(1)
  check("a new copy during the restore window is kept", clip() == "NEW COPY", clip())
end)

scenario("press twice quickly (convert and convert back)", { app = { text = "ghbdtn" }, wait = 0.15 }, function()
  App.s, App.e = 0, #App.text
  hotkeys[1].fn()
  advance(0.2)
  check("double press: text back to the original", App.text == "ghbdtn", App.text)
  advance(1)
  check("double press: your clipboard is back, not the converted text", isOriginal())
end)

scenario("second press while the first restore is still waiting", { app = { text = "ghbdtn", pasteDelay = 0.3 }, wait = 0.4 }, function()
  App.s, App.e = 0, #App.text
  hotkeys[1].fn()   -- the first press's restore timer is due at ~0.55 s; this paste lands at ~0.73 s
  advance(0.5)
  check("second press: the old restore timer can't clobber the new paste", App.text == "ghbdtn", App.text)
  advance(1)
  check("second press: your clipboard is back afterwards", isOriginal())
end)

scenario("busy", { app = { text = "ghbdtn", copyDelay = 0.2 }, wait = 0.05 }, function()
  hotkeys[1].fn()  -- second press while still waiting for the copy
  advance(0.3)
  local copies = 0
  for _, k in ipairs(App.keys) do if k == 8 then copies = copies + 1 end end
  check("a press while busy is ignored", copies == 1 and App.text == "привет", copies)
end)

scenario("several files copied", {
  clipboardItems = { { ["public.file-url"] = "file:///a.txt" }, { ["public.file-url"] = "file:///b.txt" } },
  app = { text = "ghbdtn" } }, function()
  advance(1)
  check("files: both file items are restored",
    #PB.items == 2 and PB.items[1]["public.file-url"] == "file:///a.txt" and PB.items[2]["public.file-url"] == "file:///b.txt")
  check("files: text converted", App.text == "привет")
end)

scenario("empty clipboard", { clipboardItems = {}, app = { text = "ghbdtn" } }, function()
  advance(1)
  check("empty clipboard stays empty afterwards", #PB.items == 0, #PB.items)
end)

do -- an error must not leave the shortcut stuck
  local M = load()
  newApp({ text = "ghbdtn" })
  PB.failRead = true
  print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
  hotkeys[1].fn(); advance(0.2)
  print = realPrint
  check("error: logged, result 'error'", M.last.result == "error" and #printed > 0, M.last.result)
  check("error: clipboard restored", isOriginal())
  App.s, App.e = 0, #App.text
  hotkeys[1].fn(); advance(0.2)
  check("error: the next press works", App.text == "привет", App.text)
end

os.execute("rm -rf '" .. CONFIG_DIR .. "'")
realPrint(("%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
