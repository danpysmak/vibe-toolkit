# Backlog

Open bugs, follow-ups and ideas. Each item says where it came from. Per CLAUDE.md, propose a
fix and get an OK before building it.

## Next

- [ ] **See Look Away on a real Mac.** 1.0 loads cleanly on one, but no break has been watched
  yet: how the dusk and fades look, over a full-screen app, on a second display, clicks passing
  through, and that a video call holds a break (`hs.camera`). Take a Break Now is the quick
  way to check. 1.1 adds Break Every ▸ and Break Length ▸ (try a 10-second break). 1.2 skips
  with Return instead of Esc: start a Wispr Flow recording, Take a Break Now, press Return, and
  the break should end with the recording still going.
- [ ] **Typing Nag's time table on a real Mac.** Seen in Light Mode (owner's screenshot,
  2026-12-13): columns line up, Lost is gold, the grey matches. Still to see: Lost in Dark Mode,
  and 1.10's counting while paused (pause it, type, the table keeps growing), and Vibe Toolkit
  1.5's menus: Turn Off at the bottom of every tool's menu, Typing Nag's three pauses and Default
  Pause ▸.
- [ ] **Is Typing Nag's Voice estimate realistic?** (owner, 2026-12-13: "not exactly convinced
  the difference is that big"). Typing counts every gap up to 4 s, so thinking pauses are in it;
  Voice is the text at 900 characters a minute (~150 words, a conversational pace that includes
  natural pauses). The owner says they dictate in a natural flow with few pauses. Proposed, not
  decided: set `speakRate` from Wispr Flow's own words-per-minute figure, and/or record how much
  of Typing is key presses vs. 1–4 s pauses for a few days before changing the formula.

## Open bugs

### telegram-mic-fix: "Operation not permitted" when a friend installs from the zip
- **Seen:** 2026-11-13. A friend ran `install.sh` from a shared 1.3 zip. Right after the password
  prompt, it failed with "Operation not permitted".
- **Diagnosis (reproduced on the owner's Mac):** a zip delivered by Telegram, AirDrop or a browser
  gets the `com.apple.quarantine` flag on every file. After installing the driver, `install.sh`
  runs `TelegramMicFix --status` straight from the unzipped folder, and macOS kills that ad-hoc
  signed, unnotarized binary (`Killed: 9`). With the flag cleared, the same binary works.
- **Status (2026-12-01):** per-tool zips are gone. `vibe-toolkit install` clears the quarantine
  flag on the whole package before installing anything, which should fix it. Not yet tested on a
  Mac with a quarantined copy.

### telegram-mic-fix: the mic stays open while the Sound settings page is open
- With System Settings → Sound open and Telegram in front, the page's level meter follows the
  input to the virtual mic, so the fix keeps the real mic open the whole time Telegram is in
  front.
- A proposed 1.5 would open the mic only while Telegram itself records. **On 2026-11-14 the
  owner chose to keep 1.4 as is for now.** Don't build this without asking again.

## Follow-ups

- [ ] **Add the original Automator workflow to `tools/language-fix/reference/`.** The only exact
  copy of `Convert EN RU.workflow` is inside `layout-fix-1.0.zip`, which was moved off the Desktop
  by 2026-11-14 (originals may still be in the Trash). Terminal can't read the Trash (no Full Disk
  Access), so the owner has to look in Finder. Commit it from the Mac: copying it through command
  output corrupted it before.
- [x] ~~Automated tests for typing-nag~~: `tools/typing-nag/test/test.lua`, 55 checks.
- [x] ~~One top-level command to install, update or uninstall any tool~~: `vibe-toolkit`.

## Ideas

- **typing-nag:** a reward for dictating (coin sound + streak), per-app thresholds, nag then
  start dictation, a weekly trend, a "gym mode" first week. Details in `tools/typing-nag/NOTES.md`.
- **A tap of right ⌘ alone is free** on the owner's Mac, and they want to save it for something
  worth binding.
- **A native SwiftUI hub** (option B from 2026-12-01) if the menus ever feel limiting: switches,
  a Settings window. It would use the same tool contract.
- _(new ideas go here)_
