# Changelog

To ship a new version: add a section at the top (the first `## ` heading is the version), then
run `bash package.sh` on a Mac with Xcode or its Command Line Tools. Running the new `install.sh` on a Mac that already has
Telegram Mic Fix updates it in place and prints that section.

## 1.6 — 2026-12-03
- Its status is one clear line that names your mic once: "Not needed with MacBook Air Microphone", "JOUNIVO USB: needs the fix", "Telegram will record JOUNIVO USB through the fix" while Telegram is in front, and "Telegram is recording JOUNIVO USB through the fix" while you record. A second line appears only when you need to do something, like allowing microphone access.
- A note from the last time Telegram was in front no longer stays on after you leave it.
- After this update, macOS asks again to let it use the microphone: click Allow.

## 1.5 — 2026-12-02
- Telegram Mic Fix is now in the Vibe Toolkit menu, with what it's doing, Pause for 1 Hour, Turn Off, Show Log and Uninstall. Its own tuning fork icon is hidden while that menu is there, and comes back within a minute if it isn't, so it never runs unseen.
- After this update, macOS asks again to let it use the microphone: click Allow.

## 1.4 — 2026-11-13
- Picking your mic in System Settings → Sound no longer stops the fix. That page keeps the mic open for its level meter while it's open, even in the background, and the fix mistook it for a call.
- AirPods: macOS switches the input to them whenever you put them in. If that happens while Telegram is active, taking them out no longer leaves "Telegram Mic Fix" as your input everywhere.
- Checks again whenever the input changes, not only when you switch apps.
- The log now says why the input was left alone, e.g. "AirPods Pro works with Telegram as it is".

## 1.3 — 2026-11-13
- The menu bar icon now takes the same space as other apps' icons. It had a few points of extra padding.

## 1.2 — 2026-11-13
- The menu bar icon is now a tuning fork: it fixes Telegram's pitch, and it doesn't look like a microphone or like Telegram itself. Greyed out = off.

## 1.1 — 2026-11-13
- The menu bar icon is now a paper plane (Telegram's symbol), so it no longer looks like the other microphone icons. Outline = on, filled = recording right now, greyed out = off.

## 1.0 — 2026-11-13
- First release: Telegram voice messages recorded with a 44.1 kHz-only mic (like the JOUNIVO) play at the right speed and pitch instead of 9% fast.
- Only acts while Telegram is the active app. Every other app keeps using your mic directly.
- Your mic is only opened while Telegram is actually recording (and for 2 seconds after, so Telegram's quick stop-and-restart doesn't cut off the start).
- Doesn't switch while another app (a call) is recording from your mic.
- Menu bar icon with On/Off and a one-click uninstaller that removes everything and checks it's gone.
