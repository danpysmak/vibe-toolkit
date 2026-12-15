# hub: maintainer notes

How Vibe Toolkit is put together, and why. User-facing docs are in `../README.md`; the tool
contract is in `../CLAUDE.md`.

## What it is

- `hub.lua` runs inside Hammerspoon. It loads every tool in `~/.hammerspoon/vibe-toolkit/tools/`,
  starts the ones that are on, and draws one menu bar icon with a row per tool. It knows nothing
  about what a tool does: it calls `start`, `stop`, `status`, `badge` and `menu`.
- `../vibe-toolkit` is the package manager: it copies tools in, moves pre-toolkit installs in,
  writes the `init.lua` lines, restarts Hammerspoon, and reads back what the hub reports.

## Why it runs inside Hammerspoon (owner's choice, 2026-12-01)

Option A of the proposal in that session. The alternative considered closest was **B, a native
SwiftUI hub app** (a Control Center-style panel with switches and a Settings window), rejected for
now because:
- Typing Nag and Language Fix need Hammerspoon anyway (key watching, hotkeys, clipboard, layouts).
  A separate app would have to mirror every tool's menu across processes.
- Hammerspoon is signed by its developer, so its Accessibility permission survives our updates.
  An app of ours would be ad-hoc signed, and macOS would ask for Accessibility again after every
  update (telegram-mic-fix shows the same thing with the microphone).
- Everything here builds and is tested in the Linux sandbox; a Swift app builds only on the Mac.
- B can still be built later on the same tool contract.

Also rejected: every tool keeping its own icon (10 tools = 10 icons), a personal Homebrew tap
(release machinery, and Homebrew isn't meant to write into `~/.hammerspoon`), SwiftBar or
Raycast as the control surface (another app; Raycast can't run the tools).

## The menu (owner's decisions, 2026-12-01, revised 2026-12-02 and 2026-12-03)

- **One icon: the bag.** Every tool, Telegram Mic Fix included, is a row in it. On 2026-12-02,
  after seeing a bag, a mic and a tuning fork in the menu bar, the owner made this firm: no tool
  adds its own icon by default. Only a tool with something to show there gets the option (`pin=`
  in `tool.conf`: Typing Nag's "Show Count in Menu Bar", off by default).
- **Only Typing Nag pauses** (2026-12-03; `pause=yes` in `tool.conf`). The other tools have just
  Turn Off / Turn On. Pause All and Resume All are gone. (1.0–1.1 gave every tool a pause; a pause
  left on a tool that can't pause any more is cleared at load.)
- **Paused isn't off** (1.5, 2026-12-15): a tool can keep a quiet part going while it's paused.
  If it has `pause()`, the hub calls that instead of `stop()` when it's paused (also at load
  during a pause), and `stop()` when it's turned off, paused or not. Typing Nag uses it to keep
  counting your typing for its table while it doesn't nag (owner: "the whole point is how much
  you lost to typing in total, regardless of the circumstances"). Turn Off still stops
  everything: a tool that says Off doesn't watch anything. A paused tool is never unseen: its row
  says "Paused until …" and the bag has the dot.
- **Quick actions sit right under their tool's row, indented** (2026-12-03): things used often
  are one click away, not in the submenu. Typing Nag's default pause / Resume Now is one; a
  tool can add its own with `quick()`. They're plain items with `indent = 1` and a blank image the
  size of a row icon, so their text starts under the tool's name and steps one level in. A
  tool's own `quick()` items aren't repeated in the submenu, but they are in its own icon's menu
  (no list there).
- **Three pause lengths, one default** (1.5, 2026-12-15): a tool that can pause has Pause for 30
  Minutes / 1 Hour / 3 Hours at the top of its menu (Resume Now while paused, nothing while off),
  and Default Pause ▸ after its own items picks which one is its quick action (1 hour unless you
  choose; saved as `vibeToolkit.<id>.pauseFor`, in minutes; anything else falls back to 1 hour).
  Still never an open-ended pause: the owner didn't want one they'd forget about.
- **The bag's dot means "something is paused"** (2026-12-03): temporarily quiet, coming back by
  itself. A tool you turned off doesn't change the icon (the owner keeps Telegram Mic Fix off on
  a Mac without the JOUNIVO), and neither does a tool that didn't load (its row says so). Greyed
  out = nothing at all is running.
- **Each tool's menu fits that tool** (owner, 2026-12-02: menus don't need to be identical). What
  every tool has: status line(s) at the top, and at the bottom Turn Off (or Turn On), Uninstall
  <Tool>…, Version. In between, its own settings as menu items (Typing Nag: Sound, Voice
  Escalation, Nag After; Language Fix: Switch Keyboard Language Too; Telegram Mic Fix: Show Log).
- **Turn Off sits at the bottom, right above Uninstall** (owner, 2026-12-15): turning a tool off
  is the rare, lasting choice, so it goes next to the other lasting one, not at the top where
  everyday actions are. Turn On takes the same place while a tool is off. The generic
  "Edit Settings…" (which opened a Lua file) is gone; the files still work for rare options.
- **A status line can be styled text** (1.4, for Typing Nag's Lost / Typing / Voice table):
  `hs.styledtext` is passed through to the menu as it is (detected with
  `hs.getObjectMetatable("hs.styledtext")`), anything else is `tostring`'d. A tooltip built with
  `..` gets the plain text by itself: in Hammerspoon, "string" .. styledtext is a string.
  A tool's own icon, if turned on, opens the same menu as its row.
- **Rows are quiet while on:** only "· Off", "· Paused until 15:30" or "· Didn't load" is added.
- **Hammerspoon's own icon is hidden** (`hs.menuIcon(false)`), but only when Vibe Toolkit
  installed Hammerspoon (the marker). Its Reload and Console are under Vibe Toolkit ▸. If the hub
  fails to load, the `init.lua` lines turn Hammerspoon's icon back on, so something is always
  visible.
- Names and items are Title Case, like macOS menus ("Pause for 1 Hour", "Typing Nag").
- Uninstall and Update run `vibe-toolkit` in a Terminal window (a self-deleting `.command` file,
  so no Automation permission is needed): you see the ✓/✗ checks. Uninstalling the last tool says
  that the menu (and Hammerspoon, if Vibe Toolkit installed it) goes too.
- **A menu can't fail to open.** Every menu is built inside `pcall`, with a fallback that still
  has Console, Reload and Uninstall (with Hammerspoon's icon hidden, it's the only way to them).
  A tool's own items without a title or with a bad `fn` are dropped.

## State

All in Hammerspoon's settings (`hs.settings`), so it survives reloads and restarts:
`vibeToolkit.<id>.off` (true = turned off), `.pausedUntil` (a wall-clock time, so it survives
sleep; checked every 5 s and at load), `.pinned` (unset = the tool's default), `.loaded` (`ok` or
`error: …`, for `vibe-toolkit`), plus `vibeToolkit.loadedAt` and `vibeToolkit.accessibility`.
Tools keep their own keys under their own prefix (`typingNag.*`).

## Things that look odd but are on purpose

- **Each tool is loaded in its own `pcall`,** and so are `start`, `stop`, `status`, `badge` and
  `menu`. Before Vibe Toolkit, a broken typing-nag module stopped `init.lua`, so layout-fix (now Language Fix) never
  loaded. Now the broken tool's row says "Didn't load" with the reason, and the rest run.
- **Saving a settings file reloads Hammerspoon** (a path watcher on `config/`, `.lua` files only,
  debounced 0.5 s), then shows "Settings applied". Tools can't half-apply settings that way. A
  file that doesn't parse isn't applied: an alert gives the line. That matters with TextEdit, which
  autosaves half-typed files and turns quotes curly.
- **Hammerspoon's icon line comes first in `init.lua`** (`hs.menuIcon(true)`, only when Vibe
  Toolkit installed Hammerspoon), and the hub hides the icon once it's up. If anything in
  `init.lua` fails before the hub loads, the icon stays visible.
- **Login item:** `vibe-toolkit uninstall` opens `hammerspoon://vibe-toolkit-autolaunch-off`
  before it removes a Hammerspoon that Vibe Toolkit installed; the hub then turns off
  Hammerspoon's launch at login (only Hammerspoon itself can).
- **When Accessibility gets turned on, the hub reloads Hammerspoon**, because key watchers created
  without it don't start working by themselves.
- **Menu row icons are centred in an 18×16 box** so the names line up whatever each icon's width.
- **The hub's icon is the `duffle.bag` SF Symbol** (the owner's pick on 2026-12-02: "kind of
  funny"), drawn on the Mac into `icons/`. macOS has no toolbox symbol; the other options were
  `latch.2.case`, `case`, `briefcase`, `wrench.and.screwdriver` (the first pick), `hammer`,
  `puzzlepiece.extension` and more (`swift lib/make_icons.swift --sheet …`). Without
  `icons/on.png` it would show "VT" as text, which is only for development.
- **The dot is drawn into the icon image** (like Typing Nag's count), not set as a title, so macOS
  pads it like every other icon.

## App tools (Telegram Mic Fix)

An app tool is its own app, not code in Hammerspoon. The hub shows and controls it through
distributed notifications named after `control=` in its `tool.conf`:
- **Hub → app:** `<control>.command` {action = on | off | status | showLog | allowMic}.
- **App → hub:** `<control>.state` {enabled = "1"/"0", micAllowed, lines (its status, one per
  line), version}, whenever that changes and in answer to any command.
- **Heartbeat:** `local.vibe-toolkit.hub` {showing = "telegram-mic-fix,…"} every 20 s (the first
  one 3 s after load, so a reload doesn't make icons blink). The app hides its own icon only while
  the latest heartbeat (under a minute old) names it. If Hammerspoon quits, or the hub can't see
  the app, the app's icon comes back: it never runs unseen.
- **The app is the truth about on/off.** At load the hub only asks; it never pushes a state, so
  a reload can't undo what you did in the app's own menu. Turning it on in the app ends a pause
  in the hub; turning it off shows as Off. (If an app tool were pausable, the pause would be the
  hub's: it sends off, then on; Telegram Mic Fix isn't.)
  An answer that was already on its way when the hub sent a command (within 3 s, and not matching
  it) is ignored.
- An app tool is listed only once it has answered, so an older app (Telegram Mic Fix 1.4) or one
  that isn't running never leaves a dead row.
- `vibe-toolkit` installs app tools while Hammerspoon is stopped, so the hub finds them as it
  loads, and copies `files=` (the icons) for their row.

## Not tested on the real Mac yet

Vibe Toolkit 1.0 runs on the Conductor Mac (2026-12-02). The 1.1 changes (app tools in the hub,
menus per tool) are tested only against the strict stub, and the app's Swift was only
type-checked on the Mac. 1.4's styled status lines haven't been seen in a real menu yet.

## Testing

`lua hub/test/test.lua` (the menu, states, pausing, pinning, broken tools, Accessibility,
settings, the real tools loaded as installed) and `bash test/install-test.sh` (the command, with
the real `init.lua`, hub and tools run on the stub by the fake `open -a Hammerspoon`).
