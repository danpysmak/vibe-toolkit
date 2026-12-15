# typing-nag: maintainer notes

What the code doesn't tell you. User-facing docs are in `README.md`. How Vibe Toolkit loads and
controls it is in `../../hub/NOTES.md`.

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
- Every key typed (Backspace too) adds the time since the previous one, unless more than
  `pauseReset` (4 s) went by: that's "typing time" for **~1 h 15 min lost to typing** in the menu.
- State (sound choice, voice on/off, today's count, typing totals) is kept in `hs.settings` under
  `typingNag.*`. Your own overrides come from the hub (`ctx.config`, from
  `~/.hammerspoon/vibe-toolkit/config/typing-nag.lua`).
- **Since 1.5 it's a Vibe Toolkit tool** (`start`/`stop`/`status`/`badge`/`menu`). The hub owns
  the menu bar icon (it draws `badge()`, today's count, into the icon), Pause/Turn Off, settings
  loading and reloads. A pause left running by 1.1–1.4 (`typingNag.pausedUntil`) is handed to the
  hub on first load. `vibe-toolkit` copies `typing-nag.lua`, `icons/` and `sounds/` as they are:
  the old generated `install.sh` with base64 tarballs is gone.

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
  Since 1.5 the hub does this for every tool, and there's also Turn Off (the owner agreed to it
  on 2026-12-01). Since 1.7 Pause for 1 Hour is a quick action right under its row, and Typing
  Nag is the only tool that pauses (2026-12-03); the bag's dot shows it's paused. The `pauseFor`
  setting went away with it. Since 1.10 (Vibe Toolkit 1.5, 2026-12-15) its menu has Pause for 30
  Minutes / 1 Hour / 3 Hours where Turn Off was (Turn Off moved to the bottom, by Uninstall), and
  Default Pause ▸ after Nag After picks the quick action (the hub's `vibeToolkit.typing-nag.pauseFor`).
- **Paused, it still counts** (1.10, 2026-12-15). Pause for 1 Hour stops only the nagging: the
  key watcher and the 5 s tick keep running for the Lost / Typing / Voice table (`pause()`, which
  the hub calls instead of `stop()` since Vibe Toolkit 1.5). The owner asked for it: "the whole
  point is how much you lost to typing in total, regardless of the circumstances". **Turn Off
  still stops everything**, because a tool that says Off mustn't be watching the keyboard (the
  toolkit's "nothing sits silently" rule); the owner was told, and can ask for Off to count too.
  A burst typed while paused never nags: `start()` begins a fresh one.
- **The daily count resets at local midnight** (1.1). Before, it only reset on the first nag of
  the new day. A 5 s tick and every menu open check the date.
- **Icon:** the `music.mic` SF Symbol (handheld mic), rendered to cropped 4× PNGs
  (`icons/on.png`, `icons/off.png`) by `../../lib/make_icons.swift`, because Hammerspoon can't
  load symbols by name. It was chosen so it
  doesn't look like the other mic icons in the menu bar (macOS's own, Wispr's, and formerly
  telegram-mic-fix's). Paused = greyed out (alpha 0.35). Before that it was an emoji 🎙, then
  the stock mic / mic.slash.
- **The count is drawn into the icon image** (1.4; the hub's `compose()` since 1.5). As a
  separate title, macOS packed it tight against the icon and left a wide gap after it. If drawing
  fails, it falls back to a title.
- **Its own icon is off by default** (1.6; `pin=Show Count in Menu Bar`, `pinned=no`). 1.5 had
  it on, and the owner saw three icons instead of one: only the Vibe Toolkit bag by default. The
  count is always in its menu.
- **Nag After** (1.6) puts the threshold in the menu: 40, 60, 80 or 120, saved as
  `typingNag.threshold`, which wins over `threshold` in the settings file.
- **Time lost to typing** (1.8, 2026-12-10). The idea is from a friend's version, which showed
  two times in its own menu bar item (`[mic] 27m · [keyboard] 1h42m`) and a line like "24676
  characters, 102 min typing (by voice: ~27 min)". The owner liked the idea but found it clunky.
  What was built: **one number, the difference**, as a grey line in the menu, plus the same since
  Monday (the owner picked that extra). Nothing new in the menu bar.
  - **All typing counts**, not only bursts past Nag After. Counting only long bursts was proposed
    (code and commands typed by hand would inflate it); the owner chose all typing: "nobody types
    code by hand now".
  - **Voice pace: 900 characters a minute** (`speakRate`, ~150 words at ~6 characters a word, a
    relaxed dictation pace). The friend's numbers imply the same rate. Wispr Flow claims faster,
    but starting and checking dictation takes time too.
  - **Saved by the 5 s tick, not on every key:** the key watcher has to stay fast (macOS disables
    slow ones). A reload or quit can drop up to 5 s of typing.
  - **Stored as four numbers** (`typingNag.chars`, `.secs` for `typingNag.day`; `.weekChars`,
    `.weekSecs` for the earlier days of that week), folded together when the day changes. Plain
    numbers rather than a table per day: nothing to prune, and `defaults read` shows them.
  - **Rejected (2026-12-10):** the menu bar pill; a second line on the nag ("48 s of typing · ~10 s
    to say it"); showing minutes instead of the count on the optional menu bar icon.
- **The time table** (1.9, 2026-12-13) replaced 1.8's lines. The owner found "~1 h 15 min lost to
  typing" unclear and hard to believe: you think "but I'd have spent time talking too", and the
  line doesn't show it. The friend's version did, by showing both times. Steps on the way, all
  the owner's picks: show both times (typing and voice), then the loss as well, then a small
  table with **Lost first**, **no "~"** ("the point is clear"), short times ("1h 42m"), tight
  columns, and **Lost in yellow** to show how badly it's going.
  - **Lost = rounded Typing − rounded Voice**, so each row adds up as shown (11m − 3m = 8m, where
    the exact figure would round to 7m).
  - **Columns need styled text:** macOS menus can't line up plain text, so the rows are
    `hs.styledtext` with right-aligned tab stops at 118, 178 and 235 pt, measured on the Mac with
    the 13 pt menu font ("This week" 61 pt, "1h 56m" about 45 pt, "10h 50m" 53 pt): about 12 pt
    between columns for a full week. 227 pt for Voice was tried first and ran "7h 49m 1h 56m"
    together. The hub shows styled status lines
    since Vibe Toolkit 1.4. The first line ("12 nags today") stays plain text.
  - **Colors are set on every cell:** the grey is macOS's `disabledControlTextColor` (from the
    System color list), on the assumption that macOS draws a greyed-out item's styled text in its
    own colors. If it greys it out instead, the table is all grey but still lines up. Yellow is
    `systemYellowColor` in Dark Mode and a darker gold (0.72, 0.55, 0) in Light Mode, where
    macOS's yellow is hard to read on a light menu (`hs.host.interfaceStyle()`, checked each time
    the menu opens).
  - **Rejected (2026-12-13):** both times without the loss; the loss first in a sentence ("1h 15m
    lost (typed 1h 42m, voice ~27m)"); a word count ("Typed 4,112 words in 1h 42m"); orange and
    red for Lost; a How It's Counted ▸ submenu with the rules (built, then dropped before release:
    "I don't think we need it"; the rules are in README.md).

## Testing status

- `lua tools/typing-nag/test/test.lua` (94 checks, on the strict stub): bursts and what ends
  them, escalation, voice and its fallback, sounds, ignored apps and synthetic keys, start/stop,
  pause (counts without nagging, one tick, Turn Off while paused),
  the tick restarting a disabled key watcher, midnight, the count across reloads, settings,
  moving in a 1.1–1.4 pause, typing time (pauses, Backspace), the table (cells, short times,
  rows adding up, colors in Dark and Light Mode, tab stops), and the week and Monday. Installing, moving in and uninstalling are in `test/install-test.sh`.
  The original 1.1 simulator (19 checks) was never saved.
- Real-Mac confirmation: `vibe-toolkit` shows "on" once the hub reports
  `vibeToolkit.typing-nag.loaded = ok`.
- 1.5 runs on the Conductor Mac (2026-12-02); 1.6 hasn't run on a Mac yet. The 1.9 table was
  seen on the owner's Mac in Light Mode (a screenshot, 2026-12-13): the columns line up, Lost is
  gold on the greyed-out rows, and the grey matches the nag count. Not seen yet: Dark Mode's
  yellow. 1.10's counting while paused is tested only on the stub.

## Ideas proposed but not built (2026-10)

1. A reward for dictating: a coin sound and a streak when the dictation key is pressed. This
   probably helps the habit most.
2. Per-app thresholds, e.g. strict in Slack/Conductor/email and relaxed in editors.
3. Nag, then start dictation with one key.
4. A weekly trend of nags per day in the menu.
5. A "gym mode" first week: lower threshold and louder voice, eased off as nags drop.
