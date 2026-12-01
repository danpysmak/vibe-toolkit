# Backlog

Open bugs, follow-ups and ideas. Each item says where it came from. Per CLAUDE.md, propose a
fix and get an OK before building it or installing it on the Mac.

## Open bugs

### telegram-mic-fix: "Operation not permitted" when a friend installs from the zip
- **Seen:** 2026-11-13. A friend ran `install.sh` from a shared 1.3 zip. Right after the password
  prompt, it failed with "Operation not permitted".
- **Diagnosis (reproduced on the owner's Mac, not yet fixed):** a zip delivered by Telegram,
  AirDrop or a browser gets the `com.apple.quarantine` flag on every file. After installing the
  driver, `install.sh` runs `TelegramMicFix --status` straight from the unzipped folder to see
  whether the driver loaded. macOS kills that ad-hoc-signed, unnotarized binary (`Killed: 9`).
  With the flag cleared, the same binary works.
- **Likely fix:** clear the quarantine flag on the package folder at the top of `install.sh`, or
  run the status check from the installed copy (which `install.sh` already de-quarantines).
  Then test it with a quarantined copy.
- **Workaround today:** `xattr -dr com.apple.quarantine telegram-mic-fix`, then `bash install.sh`.
- History: `docs/history/04-*` (end).

### telegram-mic-fix: the mic stays open while the Sound settings page is open
- With System Settings → Sound open and Telegram in front, the page's level meter follows the
  input to the virtual mic, so the fix keeps the real mic open the whole time Telegram is in
  front.
- A proposed 1.5 would open the mic only while Telegram itself records. **On 2026-11-14 the
  owner chose to keep 1.4 as is for now.** Don't build this without asking again.
- History: `docs/history/05-*`.

## Follow-ups from the migration

- [ ] **Add the original Automator workflow to `layout-fix/reference/`.** The only exact copy of
  `Convert EN RU.workflow` is inside `layout-fix-1.0.zip` on the owner's Mac, which was moved
  off the Desktop by 2026-11-14 (originals may still be in the Trash). Commit it from the Mac:
  copying it to the cloud through command output corrupted it before.
- [ ] **Confirm the repo matches what's installed on the Mac** (typing-nag 1.4, layout-fix 1.0,
  telegram-mic-fix 1.4). This is a read-only check of `~/.hammerspoon/*.lua` and the app's
  version. The previous workspace's notes say they matched, but the Mac didn't respond during
  the migration.
- [ ] **Automated tests for typing-nag**, modeled on `layout-fix/test/`: a Lua simulator for
  bursts, escalation, midnight reset, pause/resume across reloads and broken config, plus an
  installer test in a throwaway HOME. The originals weren't saved.
- [ ] `telegram-mic-fix/package.sh` copies every zip to `~/Desktop`. Consider leaving it only in
  `share/` now that the repo is the home.
- [ ] Maybe: one top-level command to install, update or uninstall any tool
  (e.g. `./toolkit install typing-nag`), so building first isn't a separate step.

## Ideas

- **typing-nag:** a reward for dictating (coin sound + streak), per-app thresholds, nag then
  start dictation, a weekly trend, a "gym mode" first week. Details in `typing-nag/NOTES.md`.
- **A tap of right ⌘ alone is free** on the owner's Mac, and they want to save it for something
  worth binding.
- _(new ideas go here)_
