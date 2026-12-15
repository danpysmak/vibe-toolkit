# Vibe Toolkit

Small personal tools that fix everyday annoyances on my Mac, kept as one package. One command
installs, updates and removes them, and one menu bar icon lets you pause, turn off, set up or
remove each tool on its own.

| | On any Mac (Terminal) |
|---|---|
| **Install** (once) | `git clone https://github.com/danpysmak/vibe-toolkit.git ~/vibe-toolkit && ~/vibe-toolkit/vibe-toolkit install` |
| **Update** (fixes, new versions, new tools) | `vibe-toolkit update`, or Vibe Toolkit menu bar icon → Vibe Toolkit → Update… |
| **See what's installed** | `vibe-toolkit` |
| **Remove everything** | `vibe-toolkit uninstall --all`, or the menu → Vibe Toolkit → Uninstall Vibe Toolkit… |

A Mac that has these tools from before Vibe Toolkit (their own installers) needs only the Install
line: it moves them in, keeping your settings.

## The tools

| Tool | What it fixes | How it works | Version |
|---|---|---|---|
| [**Typing Nag**](tools/typing-nag/) | I hand-type long sentences instead of dictating | Plays a sound (a club bonk by default) once you hand-type 60+ characters in one go. Short text never triggers it. Its menu has a small table of the time typing cost you today and this week, next to what saying it would have taken. | 1.10 |
| [**Language Fix**](tools/language-fix/) | Text typed with the keyboard set to the wrong language (`ghbdtn` instead of `привет`) | Select the text and press **⌘'**. It's retyped in the other language (English ⇄ Russian), and the keyboard switches to it too. | 1.2 |
| [**Telegram Mic Fix**](tools/telegram-mic-fix/) | Telegram voice messages recorded with the JOUNIVO USB mic sound like Donald Duck | While Telegram is the active app, it routes the mic through a virtual 48 kHz mic. Nothing changes in any other app. | 1.6 |
| [**Look Away**](tools/look-away/) | Staring at the screen for hours (the 20-20-20 rule: every 20 minutes, look 20 feet away for 20 seconds) | Every 20 minutes the screen fades to dusk for 20 seconds with one line, "Look out the window", and a soft chime says when it's over. It waits until you pause typing, skips video calls, and stepping away counts as a break. You choose how often and how long in its menu. | 1.2 |

| Tool | Runs as | Needs |
|---|---|---|
| Typing Nag, Language Fix, Look Away | a tool inside the Vibe Toolkit hub, in [Hammerspoon](https://www.hammerspoon.org) | Homebrew (Hammerspoon is installed if missing); Typing Nag and Language Fix also need Accessibility permission for Hammerspoon |
| Telegram Mic Fix | its own app + an audio driver (patched [BlackHole](https://github.com/ExistentialAudio/BlackHole)), shown and controlled in the Vibe Toolkit menu | macOS 15+, Xcode Command Line Tools to build, your password once, microphone permission |

Each tool's own README explains what it does and its settings. Its `NOTES.md` covers why it's
built the way it is, what was tried and rejected, and known issues.

## Install

```bash
git clone https://github.com/danpysmak/vibe-toolkit.git ~/vibe-toolkit && ~/vibe-toolkit/vibe-toolkit install
```

It asks which tools you want (or use `install --all`). After that, everything is in the Vibe
Toolkit menu bar icon, and `vibe-toolkit` works from any Terminal window. Hammerspoon is only
installed if a tool needs it (Telegram Mic Fix on its own doesn't).

The first time, macOS asks to let Hammerspoon see the keyboard: System Settings → Privacy &
Security → Accessibility → turn on Hammerspoon. The Vibe Toolkit menu has a shortcut to that page
until it's done.

## The menu bar

One icon, a duffle bag, holds every tool:

```
 [bag]                                     ← the only icon

 ┌──────────────────────────────────────────┐
 │ [cursor] Language Fix                  ▸ │
 │ [binocs] Look Away                     ▸ │
 │ [fork]   Telegram Mic Fix · Off        ▸ │  ← a row says its state only when it isn't on
 │ [mic]    Typing Nag                    ▸ │
 │             Pause for 1 Hour             │  ← a quick action, right under its tool, indented
 ├──────────────────────────────────────────┤
 │ Vibe Toolkit                           ▸ │  ← Update…, Status…, Reload, Hammerspoon Console,
 └──────────────────────────────────────────┘     Uninstall Vibe Toolkit…, Version
```

Things you use often sit right under their tool, one click away: Typing Nag's default pause,
**Pause for 1 Hour** unless you pick another in its **Default Pause ▸** (it reads **Resume Now**
while paused, and Typing Nag comes back by itself; while paused it doesn't nag, but still counts
your typing for its table). Only Typing Nag pauses. Hover a tool for the rest: what it's doing,
**that tool's own settings**, and at the bottom **Turn Off**, right above Uninstall (turning a
tool off is the rare, lasting choice):

```
 Typing Nag ▸                    Language Fix ▸                       Telegram Mic Fix ▸
   3 nags today                    Select text, then press ⌘'           Waiting for Telegram
               Lost Typing Voice   Switch Keyboard Language Too ✓       JOUNIVO USB: needs the fix…
   Today         25m    33m   8m   Turn Off                             Show Log
   This week  1h 40m 2h 15m  35m   Uninstall Language Fix…              Turn Off
   Pause for 30 Minutes            Version 1.2                          Uninstall Telegram Mic Fix…
   Pause for 1 Hour                                                     Version 1.6
   Pause for 3 Hours
   Sound ▸
   Voice Escalation (Zarvox) ✓
   Nag After ▸ (40/60/80/120)
   Default Pause ▸ (30m/1h/3h)
   Show Count in Menu Bar
   Turn Off
   Uninstall Typing Nag…
   Version 1.10

 Look Away ▸
   Next break in 12 min
   Take a Break Now
   Break Every ▸ (15/20/30/45/60 min)
   Break Length ▸ (10/15/20/30/60 s)
   Chime When Done ✓
   How It Works ▸
   Turn Off
   Uninstall Look Away…
   Version 1.2
```

- **Only the bag, unless you ask.** Typing Nag can also show its own icon with today's count
  (Show Count in Menu Bar); it's off by default. Telegram Mic Fix shows its tuning fork only if
  the Vibe Toolkit menu isn't running, so it's never running unseen.
- Rarely changed options (Typing Nag's messages, apps to ignore, Language Fix's shortcut) live in
  each tool's settings file in `~/.hammerspoon/vibe-toolkit/config/`; saving it applies it. Or
  just ask Claude to change them.
- A **dot** on the bag means something is paused: temporarily quiet, and coming back by itself. A
  tool you've turned off (say, Telegram Mic Fix on a Mac without the JOUNIVO) doesn't change the
  icon. **Greyed out** means nothing at all is running.
- A tool that fails to load says so in its row, with the reason. The other tools keep working.
- If Vibe Toolkit installed Hammerspoon, Hammerspoon's own icon is hidden. Its Reload and Console
  are under Vibe Toolkit ▸.

## The `vibe-toolkit` command

| Command | What it does |
|---|---|
| `vibe-toolkit` | What's installed: each tool's installed and available version, and whether it's on, paused or off |
| `vibe-toolkit install [tool…]` | Install or update tools. No names: asks for each. `--all`: everything |
| `vibe-toolkit update` | Gets the latest (`git pull`), updates only what changed with "What's new" for each tool, and offers tools added since you last updated (each one once) |
| `vibe-toolkit uninstall <tool…>` | Remove tools, then check that every item is gone. `--all`: everything, including the hub (and Hammerspoon, if Vibe Toolkit installed it) |
| `vibe-toolkit share` | One zip with every tool, in `share/`, for sending to someone |

- **Updating** keeps your settings: each tool's settings file in
  `~/.hammerspoon/vibe-toolkit/config/`, and everything you chose in the menus.
- **How a fix or a new tool reaches your Mac:** you ask Claude for it; it's built and tested, then
  merged into `main` on GitHub. Then run `vibe-toolkit update` on each Mac (or menu → Update…).
- **Sharing:** the other person unzips it and runs `bash vibe-toolkit/vibe-toolkit install`, which
  asks which tools they want. Telegram Mic Fix is included already built, if the zip was made on a Mac.
- **Tools from before Vibe Toolkit** (typing nag 1.0–1.4, and layout fix 1.0, now Language Fix, from their own
  installers) move in automatically on the first install: settings kept, old files to the Trash.

## Everything Vibe Toolkit puts on the Mac

Nothing is installed anywhere else, and `vibe-toolkit uninstall --all` removes all of it, then
checks.

| What | Files | Other |
|---|---|---|
| Vibe Toolkit | `~/.hammerspoon/vibe-toolkit/`: `hub.lua`, `icons/`, the `vibe-toolkit` command, `source` (where it was installed from), `known` (tools you've been offered), `tools/` (one folder per tool), `config/` (your settings); lines tagged `-- vibe-toolkit` in `~/.hammerspoon/init.lua`; a link `vibe-toolkit` in Homebrew's `bin` folder (`/opt/homebrew/bin`) | `vibeToolkit.*` keys in Hammerspoon's settings |
| Hammerspoon | `/Applications/Hammerspoon.app` + a `.vibe-toolkit-installed-hammerspoon` marker, but only if Vibe Toolkit installed it | Accessibility permission; Hammerspoon's menu bar icon hidden (only if Vibe Toolkit installed it) |
| Typing Nag | `tools/typing-nag/` and `config/typing-nag.lua` in the folder above | `typingNag.*` keys in Hammerspoon's settings (your menu choices, today's count, typing totals for today and this week) |
| Language Fix | `tools/language-fix/` and `config/language-fix.lua` | `languageFix.*` keys (none so far) |
| Look Away | `tools/look-away/` and `config/look-away.lua` | `lookAway.*` keys (Break Every, Break Length, the chime on/off) |
| Telegram Mic Fix | `~/Applications/Telegram Mic Fix.app`, `~/Library/LaunchAgents/local.telegram-mic-fix.plist`, `/Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver`, `~/Library/Preferences/local.telegram-mic-fix.plist`, `~/Library/Logs/Telegram Mic Fix.log`; `tools/telegram-mic-fix/` (its record and icon) in the folder above | Microphone permission |

## Rules every tool follows

1. **It only does its own job.** A tool never changes how the rest of the Mac behaves, even when
   that looks like a helpful extra.
2. **It's always visible and easy to switch off.** Every tool has a row in the Vibe Toolkit menu
   with Turn Off and Uninstall, and the uninstall removes everything it added. Nothing is
   left running unnoticed.
3. **One command installs, updates and reinstalls.** Your settings live in files that updates
   never overwrite.
4. **The version comes from `CHANGELOG.md`.** The first `## x.y — date` heading is the version.
   Its bullet points are what the installer prints as "What's new".
5. **Menu bar icons are monochrome SF Symbols-style template images.** Each tool's icon looks
   different from the others, and is greyed out while the tool is off or paused.

## Repo layout

```
vibe-toolkit         the command: install, update, uninstall, status, share, new
CHANGELOG.md         Vibe Toolkit's own version (the hub and the command)
hub/                 the hub: hub.lua (menu bar icon, menus, on/off), icons/, tests
tools/<tool>/        one folder per tool: tool.conf, the tool, README, CHANGELOG, NOTES, tests
lib/make_icons.swift draws icons from SF Symbols (on a Mac)
templates/           the starting point for a new tool (copied when one is built)
test/                the strict fake Hammerspoon, the installer test, the version check, run-all.sh
CLAUDE.md            how to work on this repo (for AI agents and for me)
BACKLOG.md           open bugs, follow-ups and ideas
```

## Testing

```bash
bash test/run-all.sh     # everything below; needs lua 5.4 and node
```

| What | Where | Command |
|---|---|---|
| Language Fix: conversion and simulator | anywhere with `node` + `lua` | `node tools/language-fix/test/reference.js && lua tools/language-fix/test/test.lua` |
| Typing Nag: simulator | anywhere with `lua` | `lua tools/typing-nag/test/test.lua` |
| Look Away: simulator | anywhere with `lua` | `lua tools/look-away/test/test.lua` |
| The hub: menus, states, pinning, broken tools | anywhere with `lua` | `lua hub/test/test.lua` |
| `vibe-toolkit`: install, move-in, update, uninstall, share, new | Linux sandbox (fakes `/Applications` with sudo) | `bash test/install-test.sh` |
| Version numbers: every change that reaches a Mac has a new one, above `main`'s | anywhere with `git` (fetches `main`) | `bash test/version-check.sh`; its own tests: `bash test/version-check-test.sh` |
| Telegram Mic Fix | on the Mac, by hand | see `tools/telegram-mic-fix/NOTES.md` |
