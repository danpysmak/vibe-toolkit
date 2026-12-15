# Typing Nag

A Vibe Toolkit tool that **bonks you when you hand-type a long sentence**: a nudge to use voice
dictation instead. Short stuff (a few words, shortcuts, search queries) never triggers it.

- 60 characters in one go → a sound + an on-screen nudge
- keep going → it escalates ("🪨 Stone-age input detected"), and a robot voice joins in
- 11 synthesized sounds to pick from (club bonk, sad trombone, red alert, chimp pant-hoot, …)
- its menu shows a small table: the time typing cost you today and this week, compared with saying it
- open `preview/index.html` to hear them all before installing

## Install

Part of Vibe Toolkit (see the [main README](../../README.md)):
```bash
vibe-toolkit install typing-nag
```
If you had typing nag 1.0–1.4 from its own installer, this moves it in: your sound, voice
setting, today's count and your settings file are kept.

## Use

Its handheld microphone icon in the menu bar shows today's count. Click it, or go through the
Vibe Toolkit icon → Typing Nag:

| Item | What it does |
|---|---|
| *N nags today* | today's count; starts over at midnight |
| *Lost · Typing · Voice* table | for today and this week (since Monday): how long you typed, how long saying it would have taken, and the difference, Lost, in yellow (see below). Shown once you've typed for a minute this week |
| Pause for 30 Minutes / 1 Hour / 3 Hours | no nags for that long (your typing still counts for the table), then back on by itself (also across restarts); Resume Now while paused |
| Sound ▸ | pick a sound (plays on select), Random from the Pack, or any macOS sound |
| Voice Escalation | robot voice from the 2nd nag in one burst; uncheck to silence |
| Nag After ▸ | how many characters before the first nag: 40, 60 (default), 80 or 120 |
| Default Pause ▸ | which pause sits right under Typing Nag in the Vibe Toolkit menu, one click away: 30 Minutes, 1 Hour (default) or 3 Hours |
| Show Count in Menu Bar | its own mic icon with today's count, next to the Vibe Toolkit bag (off by default) |
| Turn Off | quiet, and not counting, until you choose Turn On |
| Uninstall Typing Nag… | removes it and its settings, and checks that they're gone |

## Settings

Sound, voice, Nag After and Default Pause are in its menu. Everything else is in
`~/.hammerspoon/vibe-toolkit/config/typing-nag.lua` (or ask Claude to change it). Saving the file
applies it right away, and updates never touch it. It overrides any option from the `cfg` block at
the top of `typing-nag.lua`: threshold (60 chars), repeat interval, idle reset (4 s), voice
(`Zarvox`, `Bad News`, `Whisper`, …), the on-screen messages and voice lines, apps to ignore
(e.g. your terminal or code editor), and how fast you speak (`speakRate`, 900 characters a
minute):
```lua
return {
  threshold  = 80,
  ignoreApps = { "com.apple.Terminal", "com.microsoft.VSCode" },
}
```

## Privacy

It watches key-down events locally to **count** characters in the current burst. It never
records which keys you press. It writes nothing but today's count, how many characters you typed
and for how long (totals for today and for earlier days this week), and your settings, and it
makes no network connections. Password fields are invisible to it (macOS secure input). The whole thing is
about 300 lines of readable Lua in `typing-nag.lua`.

## How it counts

A "burst" is printable characters typed without a 4-second pause. Enter, Tab, Esc, and any
⌘/Ctrl shortcut end the burst; Backspace and arrow keys don't count. Text inserted by dictation
or other apps (synthetic keystrokes) is ignored.

## The time table

```
 12 nags today
              Lost  Typing  Voice
 Today      1h 15m  1h 42m    27m
 This week  5h 50m  7h 50m     2h
```

- **Typing** is the time between your keystrokes, Backspace included (fixing typos is part of
  typing). A pause over 4 seconds isn't typing, so time spent reading or thinking never counts.
- **All typing counts**, short or long, in every app except the ones you ignore. Text that
  dictation or other apps insert doesn't.
- **Voice** is the same characters at 900 a minute (about 150 words, a relaxed dictation pace).
  Change it with `speakRate` in your settings file.
- **Lost** is Typing minus Voice, in yellow, worked out from the minutes shown so each row adds
  up. Today starts over at midnight, the week on Monday.
- **Paused, it still counts:** a pause stops only the nagging. **Turned off**, it
  doesn't watch the keyboard at all, so nothing is counted.

## Troubleshooting

- **The menu says to allow Accessibility:** System Settings → Privacy & Security →
  Accessibility → turn on Hammerspoon. Vibe Toolkit reloads by itself once it's on.
- **It never bonks:** set `ignoreSynthetic = false` in your settings.
- **Anything else:** Vibe Toolkit icon → Vibe Toolkit → Hammerspoon Console shows errors.

## Source

`typing-nag.lua` is the tool. `make_sounds.py` synthesizes the sounds from scratch (numpy +
lameenc, no samples) into `sounds/`. The icons in `icons/` come from the `music.mic` SF Symbol:
`swift ../../lib/make_icons.swift music.mic icons` on a Mac. Tests: `lua test/test.lua` from the
repo root (`lua tools/typing-nag/test/test.lua`).

**Releasing a new version:** add a `## <version> — <date>` section at the top of
`CHANGELOG.md`. Its bullet points are what `vibe-toolkit update` prints as "What's new".
