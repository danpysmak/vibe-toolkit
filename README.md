# vibe-toolkit

Small personal tools that fix everyday annoyances on my Mac. Each tool sits in its own folder,
installs with one script, updates in place when you run that script again, and can be fully
removed with one command.

## The tools

| Tool | What it fixes | How it works | Menu bar | Version |
|---|---|---|---|---|
| [**typing-nag**](typing-nag/) | I hand-type long sentences instead of dictating | Plays a sound (a club bonk by default) once you hand-type 60+ characters in one go. Short text never triggers it. | Handheld mic + today's count | 1.4 |
| [**layout-fix**](layout-fix/) | Text typed in the wrong keyboard layout (`ghbdtn` instead of `привет`) | Select the text and press **⌘'**. It's retyped in the other layout (English ⇄ Russian), and the keyboard layout switches too. | — | 1.0 |
| [**telegram-mic-fix**](telegram-mic-fix/) | Telegram voice messages recorded with the JOUNIVO USB mic sound like Donald Duck | While Telegram is the active app, it routes the mic through a virtual 48 kHz mic. Nothing changes in any other app. | Tuning fork | 1.4 |

| Tool | Runs as | Needs |
|---|---|---|
| typing-nag | a [Hammerspoon](https://www.hammerspoon.org) module | Homebrew (it installs Hammerspoon if missing) + Accessibility permission |
| layout-fix | a Hammerspoon module (in the same Hammerspoon as typing-nag) | same as typing-nag |
| telegram-mic-fix | a native menu bar app + an audio driver (patched [BlackHole](https://github.com/ExistentialAudio/BlackHole)) | macOS 15+, Xcode Command Line Tools to build, admin password once, microphone permission |

Each tool's own README explains its menu, settings and troubleshooting. Its `NOTES.md` covers
why it's built the way it is, what was tried and rejected, and known issues.

## Install, update, remove

Clone the repo on the Mac once:

```bash
git clone https://github.com/danpysmak/vibe-toolkit.git ~/vibe-toolkit && cd ~/vibe-toolkit
```

| Tool | Install or update | Remove |
|---|---|---|
| typing-nag | `bash typing-nag/build.sh && bash typing-nag/install.sh` | mic icon → **Uninstall…**, or `bash ~/.hammerspoon/typing-nag-uninstall.sh` |
| layout-fix | `bash layout-fix/build.sh && bash layout-fix/install.sh` | `bash ~/.hammerspoon/layout-fix-uninstall.sh` |
| telegram-mic-fix | `bash telegram-mic-fix/package.sh && bash telegram-mic-fix/share/telegram-mic-fix/install.sh` | tuning fork → **Uninstall Telegram Mic Fix…**, or `bash telegram-mic-fix/uninstall.sh` |

- **To update,** run `git pull` and then the same install command. Each installer detects the
  installed version and prints `Updating X 1.3 → 1.4…` plus what's new. Your settings are kept.
- `build.sh` / `package.sh` produce `install.sh` (and for telegram-mic-fix, the app and driver)
  from the sources. Those outputs are gitignored, so a fresh clone always needs the build step.
- typing-nag and layout-fix share one Hammerspoon. Whichever of them installed it, Hammerspoon
  is only removed when the last of the two is uninstalled.

### Sharing a tool with someone

`bash <tool>/package.sh` builds a zip in `<tool>/share/` (telegram-mic-fix also copies it to
`~/Desktop`). Send the zip; the other person unzips it and runs `bash install.sh`. The tool
READMEs are written for that person, which is why they describe a `src/` folder: the zip puts
the sources there.

> **Known issue:** telegram-mic-fix zips that arrive over AirDrop, a browser or a messenger fail
> with "Operation not permitted" after the password prompt. See [BACKLOG.md](BACKLOG.md).
> Workaround: `xattr -dr com.apple.quarantine telegram-mic-fix` before running `install.sh`.

## Everything these tools put on the Mac

Nothing is installed anywhere else, and every uninstaller removes all of it.

| Tool | Files | Other |
|---|---|---|
| typing-nag | `~/.hammerspoon/typing-nag.lua`, `typing-nag-config.lua` (yours), `typing-nag-sounds/`, `typing-nag-icons/`, `typing-nag-uninstall.sh`; lines tagged `-- typing-nag` in `~/.hammerspoon/init.lua` | `typingNag.*` keys in Hammerspoon's preferences |
| layout-fix | `~/.hammerspoon/layout-fix.lua`, `layout-fix-config.lua` (yours), `layout-fix-uninstall.sh`; lines tagged `-- layout-fix` in `init.lua` | `layoutFix.loadedAt` in Hammerspoon's preferences |
| shared | `/Applications/Hammerspoon.app` + a `.<tool>-installed-hammerspoon` marker, but only if one of the tools installed Hammerspoon | Accessibility permission for Hammerspoon |
| telegram-mic-fix | `~/Applications/Telegram Mic Fix.app`, `~/Library/LaunchAgents/local.telegram-mic-fix.plist`, `/Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver`, `~/Library/Preferences/local.telegram-mic-fix.plist`, `~/Library/Logs/Telegram Mic Fix.log` | Microphone permission |

## Rules every tool follows

1. **It only does its own job.** A tool never changes how the rest of the Mac behaves, even
   when that looks like a helpful extra.
2. **It's always visible and easy to switch off.** Each tool has a menu bar icon or a documented
   one-line uninstall, and the uninstall removes everything it added. Nothing is left running
   unnoticed.
3. **One script installs, updates and reinstalls.** `install.sh` detects what's there and keeps
   the user's settings. Your own settings live in a separate file that updates never overwrite.
4. **The version comes from `CHANGELOG.md`.** The first `## x.y — date` heading is the version.
   Its bullet points are what the installer prints as "What's new".
5. **Menu bar icons are monochrome SF Symbols-style template images.** Each tool's icon looks
   different from the others, takes the same space as other apps' icons, and is greyed out
   while the tool is off or paused.

## Repo layout

```
README.md            this overview
CLAUDE.md            how to work on this repo (for AI agents and for me)
BACKLOG.md           open bugs, follow-ups and ideas
typing-nag/          Hammerspoon module + synthesized sound pack
layout-fix/          Hammerspoon module + tests against the original Automator script
telegram-mic-fix/    Swift menu bar app + BlackHole-based driver
docs/history/        the original build chats, for context
```

## Testing

| Tool | Where | Command |
|---|---|---|
| layout-fix | anywhere with `node` + `lua` | `cd layout-fix && node test/reference.js && lua test/test.lua` (718 checks) |
| layout-fix installer | Linux sandbox only (fakes `/Applications` with sudo) | `bash layout-fix/test/install-test.sh` (26 checks) |
| typing-nag | none yet | see BACKLOG.md |
| telegram-mic-fix | on the Mac, by hand | see `telegram-mic-fix/NOTES.md` |
