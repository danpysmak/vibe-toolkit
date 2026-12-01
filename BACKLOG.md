# Backlog

Open bugs, follow-ups and ideas. Each item says where it came from. Per CLAUDE.md, propose a
fix and get an OK before building it or installing it on the Mac.

## Next: finish Vibe Toolkit (plan agreed 2026-12-01)

The hub, the `vibe-toolkit` command, Typing Nag 1.5 and Layout Fix 1.1 are built and tested in
the sandbox. Still to do:

- [ ] **Icons, on the Mac:** pick the hub icon and Layout Fix's from a sheet
  (`swift lib/make_icons.swift --sheet /tmp/icons.png <symbol>…`), render them into
  `hub/icons/` and `tools/layout-fix/icons/` (then add `icons` to its `files=`), and commit them
  from the Mac (binary files sent through command output arrive corrupted). Until then the hub
  shows "VT" as text.
- [ ] **Telegram Mic Fix 1.5 in the hub:** a `--set-enabled on|off` flag, a notification when its
  state changes, and hiding its own icon only while the hub is running. Its row then gets Pause
  and Turn Off like the others. Mac only. (Its `package.sh` already stopped copying a zip to
  `~/Desktop`, on 2026-12-01: untested on the Mac.)
- [ ] **Install on both Macs** (ask first): the Install line from `README.md`. On the Conductor
  Mac it moves typing nag 1.1 in; on the other Mac (the owner runs it) typing-nag 1.4, layout-fix
  1.0 and telegram-mic-fix 1.4. Then check by eye: the menus, icon spacing, the dot, Hammerspoon's
  icon hidden, Edit Settings…, Uninstall in Terminal.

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

- [ ] **Add the original Automator workflow to `tools/layout-fix/reference/`.** The only exact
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
