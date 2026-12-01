# typing-nag: maintainer notes

What the code doesn't tell you. User-facing docs are in `README.md`, and the full build chats are
in `../docs/history/01-*` and `02-*`, plus the icon part of `04-*`.

## Why it exists

The owner kept forgetting to dictate (Wispr Flow, Fn) and hand-typed long messages instead. They
wanted "reinforcement learning on myself": an always-on nudge when typing a long sentence, but
never for short things like a few words, search queries or shortcuts.

## How it works

- A Hammerspoon `eventtap` on keyDown counts printable characters in the current **burst**. A
  burst ends after 4 s idle, on Enter/Tab/Esc, or on any ⌘/Ctrl shortcut. Backspace and arrows
  don't count.
- Synthetic keystrokes are ignored (`eventSourceUnixProcessID ~= 0`), so text inserted by
  dictation tools or text expanders never triggers it. If real typing ever stops triggering,
  `ignoreSynthetic = false` is the escape hatch.
- It nags at 60 characters, then every 40 more. Within one burst the messages escalate, and from
  the 2nd nag a voice speaks through `/usr/bin/say` (Zarvox).
- State (sound choice, voice on/off, today's count, pause deadline) is kept in `hs.settings`
  under `typingNag.*`. Your own overrides go in `~/.hammerspoon/typing-nag-config.lua`.
- `install.sh` is generated: `build.sh` embeds `sounds/*.mp3` and `icons/*.png` as base64
  tarballs and stamps the version and notes from `CHANGELOG.md`. The tarball isn't
  byte-reproducible (tar/gzip timestamps), but its contents are.

## Decisions and their reasons

- **Homebrew is required.** A Homebrew-free install was built once and removed at the owner's
  request ("everyone has homebrew").
- **The sounds are synthesized in code** (`make_sounds.py`: numpy + lameenc), so there are no
  samples and no licensing questions. Default: `club-bonk`. `club-bonk-double` was added as an
  option on request; the original wasn't changed.
- **Voice through `say`, not `hs.speech`:** on macOS 26, `hs.speech` can't see novelty voices
  like Zarvox. Version 1.0 crashed on `hs.speech.new(nil)`. If the voice is missing, it falls back
  to the default voice.
- **Pause lasts 1 hour, then resumes by itself** (1.1). The owner didn't want an indefinite
  pause they'd forget about. The deadline is wall-clock time, so it survives sleep and reloads.
- **The daily count resets at local midnight** (1.1). Before, it only reset on the first nag of
  the new day. A 5 s tick and every menu open check the date.
- **Icon:** the `music.mic` SF Symbol (handheld mic), rendered to cropped 4× PNGs by
  `make_icons.swift`, because Hammerspoon can't load symbols by name. It was chosen so it
  doesn't look like the other mic icons in the menu bar (macOS's own, Wispr's, and formerly
  telegram-mic-fix's). Paused = greyed out (alpha 0.35). Before that it was an emoji 🎙, then
  the stock mic / mic.slash.
- **The count is drawn into the icon image** (1.4). As a separate title, macOS packed it tight
  against the icon and left a wide gap after it. If drawing fails, it falls back to a title.

## Testing status

- There are **no automated tests in this repo.** The original Lua simulator (19 checks: midnight
  reset, pause/resume across reloads, config handling) and the installer test ran in temporary
  folders and weren't saved. Rebuilding them in the style of `layout-fix/test/` is in BACKLOG.md.
- Real-Mac confirmation: after installing, `defaults read org.hammerspoon.Hammerspoon
  typingNag.loadedAt` must show a fresh timestamp, because it's written by the last line of the
  module.

## Ideas proposed but not built (2026-10)

1. A reward for dictating: a coin sound and a streak when the dictation key is pressed. This
   probably helps the habit most.
2. Per-app thresholds, e.g. strict in Slack/Conductor/email and relaxed in editors.
3. Nag, then start dictation with one key.
4. A weekly trend of nags per day in the menu.
5. A "gym mode" first week: lower threshold and louder voice, eased off as nags drop.
