# Backlog

Open bugs, follow-ups and ideas. Each item says where it came from. Per CLAUDE.md, propose a
fix and get an OK before building it or installing it on the Mac.

## Next

- [ ] **Install on the other Mac** (the owner runs the Install line from `README.md`): moves
  typing-nag 1.4, layout-fix 1.0 (as Language Fix) and telegram-mic-fix 1.4 in. The Conductor Mac
  has run Vibe Toolkit 1.1 since 2026-12-02.
- [ ] **Quieter Telegram Mic Fix builds:** `vibe-toolkit update` shows every compiler warning
  while it builds Telegram Mic Fix (BlackHole's and Swift's, all harmless). Show them only if the
  build fails.
- [ ] **Telegram Mic Fix's installer still says "tuning fork icon in the menu bar"** at the end; it
  should point to the Vibe Toolkit menu. Fix with its next version (a version bump rebuilds the
  app, and macOS then asks for microphone access again).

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
- History: `docs/history/04-*` (end).

### telegram-mic-fix: the mic stays open while the Sound settings page is open
- With System Settings → Sound open and Telegram in front, the page's level meter follows the
  input to the virtual mic, so the fix keeps the real mic open the whole time Telegram is in
  front.
- A proposed 1.5 would open the mic only while Telegram itself records. **On 2026-11-14 the
  owner chose to keep 1.4 as is for now.** Don't build this without asking again.
- History: `docs/history/05-*`.

## Follow-ups

- [ ] **Add the original Automator workflow to `tools/language-fix/reference/`.** The only exact
  copy of `Convert EN RU.workflow` is inside `layout-fix-1.0.zip`, which was moved off the Desktop
  by 2026-11-14 (originals may still be in the Trash). Terminal can't read the Trash (no Full Disk
  Access), so the owner has to look in Finder. Commit it from the Mac: copying it through command
  output corrupted it before.
- [x] ~~Confirm the repo matches what's installed on the Mac~~: checked 2026-12-01, it doesn't
  (only typing nag 1.1). See CLAUDE.md. `vibe-toolkit` now shows this any time.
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
