# telegram-mic-fix: maintainer notes

What the code doesn't tell you. User-facing docs, including the full list of what it installs,
are in `README.md`.

**In Vibe Toolkit** it's an app tool (`kind=app` in `tool.conf`): `vibe-toolkit` runs its
`package.sh` and `install.sh`/`uninstall.sh` and records it. Since 1.5 the Vibe Toolkit menu shows
and controls it through distributed notifications (`local.telegram-mic-fix.command` / `.state`,
the "Vibe Toolkit" section of `main.swift`; the protocol is in `../../hub/NOTES.md` → App tools).
Its own tuning fork icon is hidden only while the hub's heartbeat names it, so without the hub it
behaves exactly like 1.4. On/off stays the app's own setting (`enabled`), so it's the same in its
own menu and in the hub's. Still to check on a Mac: the quarantine fix (`../../BACKLOG.md`).

## The boundary (the owner's hard rule)

> "You just fix the telegram and I deal with the rest. The fix MUST not affect any other behaviour."

- The fix acts **only while Telegram is the active app**. It never changes which mic other apps
  use, and it never "helps" with mic or AirPods selection.
- On 2026-11-14 an option to keep the JOUNIVO as the input when AirPods connect was proposed and
  firmly rejected. Don't bring it back.
- **Clean off switch:** the menu offers Turn Off, Uninstall (which checks every item is gone) and
  Show Log. "It should never sit silently somewhere in the system."

## Root cause

- The JOUNIVO USB mic supports only 44.1 kHz. Every other input on the Mac runs at 48 kHz.
- Telegram for Mac (13.2, the Swift app `ru.keepcoder.Telegram`) records from the default input.
  If the mic offers 48 kHz it uses that; otherwise it records at the mic's rate. Its encoder
  always assumes 48 kHz, and it only converts 16 and 24 kHz itself. As a result, 44.1 kHz audio
  plays 48/44.1 = 1.088× fast, about 1.5 semitones high. Source: `AudioRecorder.swift` in
  telegram-macos.

## Rejected alternatives

- **An aggregate device** (Audio MIDI Setup) presents the mic at 48 kHz, but Telegram's "set
  48 kHz" call failed in all 6 setups tried, and Telegram then silently records nothing.
- **Patching Telegram** would break its signature and updates.
- **Telegram Desktop, Telegram Web, or Loopback ($109):** the owner is strongly opposed to all of
  these.

## How it works

1. **Driver:** BlackHole 0.7.2 (GPL-3.0), built by `src/driver/build-driver.sh` from a pinned
   commit. It's configured as a visible 1-channel, 48 kHz-only input "Telegram Mic Fix" plus a
   hidden output twin "(feed)". One patch: BlackHole requires an 8-byte sample-rate value, while
   Telegram sends 16 bytes, so the size check is relaxed to `<`. The factory UUID is fixed so
   updates replace the same plug-in.
2. **App** (`src/app/main.swift`, menu bar, LaunchAgent with KeepAlive on crash):
   - **Input switching:** while Telegram is frontmost and the current input is a mic Telegram
     gets wrong, it sets the default input to the virtual mic. It sets it back as soon as
     another app is frontmost. The mic is recognized by its capabilities, not its name.
   - It **doesn't switch** if another app is recording from the real mic (e.g. a call). It
     ignores Wispr Flow (always-open mic) and System Settings → Sound (level meter).
   - **The bridge:** while something records from the virtual mic, it opens the real mic with
     a Core Audio unit at the mic's own rate and feeds a ring buffer. A second audio unit plays
     that into the twin, and macOS converts 44.1 → 48 kHz on that side. It closes 2 s after
     recording stops, which covers Telegram's quick stop-and-restart.
   - Since 1.4 it also re-checks when the default input changes (e.g. AirPods taking over).
   - The binary has CLI flags `--status` (version, driver loaded?) and `--restore-input`, which
     the installer and uninstaller use.
3. It's ad-hoc signed (`codesign -s -`). macOS ties the microphone permission to the exact
   build, so the installer resets that permission whenever the binary changes, and macOS asks again.

## What its menu says (owner's wording, 2026-12-03)

One line that says what it's doing and names the mic once; a second line only when the owner has
to act. (Before 1.6 it showed an activity line plus a separate line about the mic, which said the
same thing twice, and a stale note from the last time Telegram was in front.) `statusLines()`:

| Situation | Shows |
|---|---|
| Turned off | Off: Telegram records straight from your mic |
| A mic Telegram handles (MacBook, AirPods, iPhone), Telegram in front or not | Not needed with MacBook Air Microphone |
| JOUNIVO, Telegram not in front | JOUNIVO USB: needs the fix |
| JOUNIVO, Telegram in front (switched) | Telegram will record JOUNIVO USB through the fix |
| Recording through the fix | Telegram is recording JOUNIVO USB through the fix |
| Telegram in front, but a call is using the mic | Not switching: Zoom is using JOUNIVO USB |
| Another app records from "Telegram Mic Fix" (picked in that app) | Zoom is recording JOUNIVO USB through the fix |
| The owner set "Telegram Mic Fix" as the Mac's input themselves | Your Mac's input is set to Telegram Mic Fix |
| No microphone at all | No microphone connected |
| Microphone access missing, and the mic needs the fix | that line + "Needs microphone access" (and Allow Microphone Access… in the menu) |
| Audio driver not loaded | Its audio driver isn't loaded / Reinstall it: vibe-toolkit install telegram-mic-fix |

Off and a missing driver override everything. Missing microphone access is only mentioned (and
the Allow item only offered, via `needsMicAccess`) when the mic needs the fix. The 2 s after a
recording ends show the "will record" or "needs the fix" line. The reason a switch didn't happen
(`note`) is cleared when Telegram isn't in front.

## Measurements

- A 1 kHz test tone recorded the way Telegram records came out at **1000.0 Hz** through the fix
  and 1088.4 Hz without it. Same level, no dropouts.
- The first ~0.15 s of a voice note is silent while the mic opens.
- When the app was force-killed while switched, the LaunchAgent restarted it within a second
  and the input was restored.

## Side effects to know

- Installing or removing the driver restarts `coreaudiod`. Apps holding the mic, like Wispr
  Flow, may need a restart.
- "Telegram Mic Fix" appears in every app's microphone list. It's harmless unless selected.
- While Telegram is in front, the system input *is* the virtual mic: that's the only input
  Telegram reads.
- **Open (owner chose to keep 1.4 as is, 2026-11-14):** if System Settings → Sound is open while
  Telegram is in front, the page's level meter follows the input to the virtual mic, and the fix
  keeps the real mic open the whole time Telegram is in front. The proposed 1.5 fix would open
  the mic only while Telegram itself records.

## Icon history

Stock mic (1.0) → paper plane, but it looked like Telegram itself (1.1) → **tuning fork**, for
"fixes pitch" (1.2) → padding fixed to match other icons (1.3). Off = greyed out. There's no
separate "recording" look, because macOS's orange mic indicator already shows that.

## Building and testing

- Building is Mac only: `bash package.sh` needs Xcode or the Command Line Tools and git. It
  builds a universal (arm64 + x86_64) app and driver into `share/telegram-mic-fix/` and a zip
  next to it. Since 2026-12-01 it no longer copies the zip to `~/Desktop`: `vibe-toolkit` runs it
  on every install, and `vibe-toolkit share` makes the zip for sharing.
- There are no automated tests. Verification was done by hand on the owner's Mac: the tone test,
  each update from 1.0 to 1.4, and uninstall with independent checks that nothing was left.
- Diagnostics: `~/Library/Logs/Telegram Mic Fix.log` (menu → Show Log) logs every switch,
  recording and error, and why it left the input alone.
