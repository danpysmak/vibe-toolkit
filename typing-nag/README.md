# 🎙 Typing nag 1.4

A tiny Mac menu bar tool that **bonks you when you hand-type a long sentence** — a nudge to use
voice dictation instead. Short stuff (a few words, shortcuts, search queries) never triggers it.

- 60 characters in one go → a sound + an on-screen nudge
- keep going → it escalates ("🪨 Stone-age input detected"), and a robot voice joins in
- 11 synthesized sounds to pick from (club bonk, sad trombone, red alert, chimp pant-hoot, …)
- open `listen.html` to hear them all before installing

## Install (2 minutes)

1. Open Terminal in this folder and run:
   ```bash
   bash install.sh
   ```
   It installs [Hammerspoon](https://www.hammerspoon.org) (free, open-source Mac automation app)
   with Homebrew if you don't have it yet.
2. macOS will ask to allow Hammerspoon under **System Settings → Privacy & Security →
   Accessibility**. Turn it on. (Keystroke watching is impossible without this.)
3. Click the Hammerspoon icon in the menu bar → **Reload Config**. A handheld microphone icon
   appears in the menu bar. Done.

Already use Hammerspoon? The installer only adds one line to your `~/.hammerspoon/init.lua`,
tagged `-- typing-nag`; the rest of your config is untouched.

## Update

Got a newer zip? Unzip it and run the same command:
```bash
bash install.sh
```
It sees the existing install and updates it in place: `Updating typing nag 1.0 → 1.1…`,
then a list of what's new. Your sound choice, voice setting, today's count and
`typing-nag-config.lua` are kept, and there's no permission step this time. The installed
version is at the bottom of the mic menu. Release notes are in `CHANGELOG.md`.

## Use

Click the handheld microphone in the menu bar:

| Item | What it does |
|---|---|
| *N nags today* | today's count (also shown next to the icon); starts over at midnight |
| Pause for 1 hour | icon is greyed out; nagging comes back by itself after an hour (also across restarts) |
| Resume now | shown while paused, along with the time it will resume |
| Sound ▸ | pick a sound (plays on select), 🎲 random, or any macOS sound |
| Voice escalation | robot voice from the 2nd nag in one burst; uncheck to silence |
| Uninstall… | removes everything (see below) |
| *Version 1.1* | which version is installed |

## Customize

Edit `~/.hammerspoon/typing-nag-config.lua`, then menu → **Reload**. Updates never touch
this file. It overrides any option from the `cfg` block at the top of `typing-nag.lua`:
threshold (60 chars), repeat interval, idle reset (4 s), pause length (60 min), voice
(`Zarvox`, `Bad News`, `Whisper`, …), the on-screen messages and voice lines, and apps to
ignore (e.g. your terminal or code editor):
```lua
return {
  threshold  = 80,
  pauseFor   = 30,
  ignoreApps = { "com.apple.Terminal", "com.microsoft.VSCode" },
}
```

## Uninstall

Menu → **Uninstall…**, or `bash ~/.hammerspoon/typing-nag-uninstall.sh`.

If the installer installed Hammerspoon, uninstall removes Hammerspoon too (app, settings,
login item, Accessibility permission). If you already had Hammerspoon, it only removes the
typing-nag files and its one line in `init.lua`.

## Privacy

It watches key-down events locally to **count** characters in the current burst. It never
records which keys you press, writes nothing but today's nag count and your settings, and
makes no network connections. Password fields are invisible to it (macOS secure input).
The whole thing is ~270 lines of readable Lua in `src/install.src.sh`.

## How it counts

A "burst" is printable characters typed without a 4-second pause. Enter, Tab, Esc, and any
⌘/Ctrl shortcut end the burst; Backspace and arrow keys don't count. Text inserted by dictation
or other apps (synthetic keystrokes) is ignored.

## Troubleshooting

- **No microphone icon:** check Accessibility permission (step 2), then Hammerspoon → Reload Config.
- **Icon shows but never bonks:** set `ignoreSynthetic = false` in the config and reload.
- **Anything else:** Hammerspoon menu → Console shows errors.

## Source

`src/` has everything to rebuild: `make_sounds.py` synthesizes the sounds from scratch
(numpy + lameenc, no samples), `install.src.sh` is the installer template, and `build.sh`
embeds `sounds/*.mp3` into `install.sh` (`bash src/build.sh`).

**Releasing a new version:** add a `## <version> — <date>` section at the top of
`CHANGELOG.md` and rebuild. The first heading sets the version the installer reports and
shows in the menu, and its bullet points are what the installer prints as "What's new".
