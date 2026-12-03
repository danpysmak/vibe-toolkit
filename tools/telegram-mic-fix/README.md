# Telegram Mic Fix

Makes Telegram for Mac voice messages play at the right speed and pitch when they're recorded
with a mic that only supports 44.1 kHz, like the JOUNIVO USB mic. Without it, those messages
play about 9% fast and 1.5 semitones high (the "Donald Duck" sound).

## Install or update

Part of Vibe Toolkit (see the [main README](../../README.md)):
```bash
vibe-toolkit install telegram-mic-fix
```
From a clone of the repo this builds the app and the driver first, which needs Xcode or its
Command Line Tools. A Vibe Toolkit zip made on a Mac has them built already.

It's a row in the Vibe Toolkit menu (the duffle bag). Without Vibe Toolkit's menu (if
Hammerspoon isn't running, or on a Mac without the other tools) it shows its own tuning fork icon
instead, with the same items.

macOS asks for your password once, to install the audio driver; sound cuts out for a second while
it loads. The first time, macOS also asks to let Telegram Mic Fix use the microphone: click
**Allow**.

Installing or removing the driver restarts macOS's sound system. Apps that had the mic open at
that moment may stop hearing you until you quit and reopen them (Wispr Flow did, in testing).

Installing a newer version (`vibe-toolkit update`) updates everything in place. The driver is
only reinstalled (with a password prompt) when it changed.

## Turning it off and removing it

Everything is in **Vibe Toolkit menu → Telegram Mic Fix** (or its tuning fork icon, see above):

| Menu item | What it does |
|---|---|
| *status* | one line: what it's doing, naming your mic. E.g. "Not needed with MacBook Air Microphone", "JOUNIVO USB: needs the fix", "Telegram will record JOUNIVO USB through the fix", "Telegram is recording JOUNIVO USB through the fix". A second line only when you need to act ("Needs microphone access") |
| **Turn Off** / **Turn On** | Off: it stops switching and never opens your mic. Telegram records straight from your mic again. The setting survives restarts. |
| **Uninstall Telegram Mic Fix…** | Removes everything below, puts your mic input back, and checks that each item is gone. A Terminal window shows each step. |
| **Show Log** | What it did and when: every switch, every recording, every error. |

You can also run `vibe-toolkit uninstall telegram-mic-fix`, or `bash uninstall.sh` from this
folder; they do exactly the same thing.

The icon is greyed out while it's off. While Telegram is recording through it, macOS shows its
usual orange microphone indicator next to it.

## What it installs (the complete list)

| Item | Where |
|---|---|
| The menu bar app | `~/Applications/Telegram Mic Fix.app` |
| Start at login | `~/Library/LaunchAgents/local.telegram-mic-fix.plist` |
| The "Telegram Mic Fix" virtual mic | `/Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver` |
| On/Off setting and the last mic it switched from | `~/Library/Preferences/local.telegram-mic-fix.plist` |
| Log (kept under 1 MB) | `~/Library/Logs/Telegram Mic Fix.log` |
| Microphone permission | System Settings → Privacy & Security → Microphone |

### Removing it by hand

If the uninstaller can't run for some reason:

```bash
launchctl bootout gui/$(id -u)/local.telegram-mic-fix
rm -f ~/Library/LaunchAgents/local.telegram-mic-fix.plist
rm -rf ~/Applications/"Telegram Mic Fix.app"
defaults delete local.telegram-mic-fix; rm -f ~/Library/Logs/"Telegram Mic Fix"*.log
tccutil reset Microphone local.telegram-mic-fix
sudo rm -rf /Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver && sudo killall coreaudiod
```

Then pick your mic again in System Settings → Sound → Input if needed.

## Why Telegram gets it wrong

Telegram for Mac records from the system's current input. If that mic offers 48 kHz, Telegram
uses it. Otherwise it records at the mic's own rate, but its encoder always assumes 48 kHz: it only
converts 16 and 24 kHz (Bluetooth headsets). So 44.1 kHz audio is played back 48/44.1 = 1.088×
too fast. Browsers and meeting apps convert properly, which is why the mic sounds fine there.
Source: [`AudioRecorder.swift`](https://github.com/TelegramMessenger/telegram-macos/blob/master/packages/TelegramMedia/Sources/AudioRecorder.swift)
in Telegram's open-source macOS app (version 13.2).

macOS's own "aggregate device" can present the mic at 48 kHz, but Telegram's "set 48 kHz" call
fails on it and Telegram then records nothing, so a small driver is needed.

## How it works

1. **The driver** adds a microphone called **Telegram Mic Fix** that runs at 48 kHz only, plus a
   hidden twin. Whatever is played into the twin comes out of the mic. It's BlackHole 0.7.2
   (open source, GPL-3.0) with these settings, and one change so it accepts the way Telegram sets
   the sample rate.
2. **While Telegram is the active app**, and your current mic is one Telegram gets wrong, the app
   switches macOS's input to Telegram Mic Fix. When any other app becomes active, it switches back
   immediately. It doesn't switch if another app (a call in Zoom, Meet, Teams…) is recording from
   your mic, so calls are never touched. Wispr Flow keeps the mic open all the time, and System
   Settings → Sound keeps it open for its level meter, so those two don't count.
3. **While something records from Telegram Mic Fix**, the app opens your real mic and plays it
   into the twin, converted from 44.1 to 48 kHz by macOS's own converter. Two seconds after the
   recording stops, it closes your mic. (Telegram often stops and restarts its recorder within a
   fraction of a second; those two seconds mean the restart doesn't lose anything.)

Opening the mic takes about 0.15 s, so the first ~0.15 s of a voice message is silent. Measured
on a 1 kHz test tone recorded exactly the way Telegram records: 1000.0 Hz through the fix,
1088.4 Hz without it (the 9% speed-up), with the same level and no dropouts.

Mics that already work with Telegram (the MacBook mic, AirPods, iPhone) are left alone. It
recognizes the mic by what it supports, not by name, so plugging the JOUNIVO into another USB
port doesn't matter.

### AirPods

macOS switches the input to AirPods every time you put them in your ears, and back to your mic
when you take them out. That's macOS, not this fix. While the AirPods are the input, Telegram
records from them correctly, so the fix stays out of the way. To record with the JOUNIVO while
listening on AirPods, pick it in System Settings → Sound → Input, as before. That choice lasts
until you next put the AirPods in.

## Building from source

`bash package.sh` on a Mac with Xcode (or just its Command Line Tools) builds the driver (`src/driver/build-driver.sh` downloads
BlackHole 0.7.2 and checks it's the expected commit) and the app (`src/app/main.swift`) into
`share/telegram-mic-fix/`, next to `share/telegram-mic-fix-<version>.zip`. `vibe-toolkit install`
runs it for you. To release a new version, add a section to the
top of `CHANGELOG.md` first.
