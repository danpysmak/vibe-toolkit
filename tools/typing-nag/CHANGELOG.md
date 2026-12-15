# Changelog

To ship a new version: add a section at the top. The first `## ` heading is the version, and its
bullets are what `vibe-toolkit install` and `update` print as "What's new". Write them for the user.

## 1.10 — 2026-12-15
- Pause for 30 Minutes, 1 Hour or 3 Hours, at the top of Typing Nag's menu. Default Pause (after Nag After) chooses the one right under Typing Nag in the Vibe Toolkit menu; it starts as 1 hour.
- While Typing Nag is paused, it keeps counting your typing for the Lost / Typing / Voice table: only the nagging stops. Turn Off, now at the bottom of its menu, still stops everything.

## 1.9 — 2026-12-13
- The time typing cost you is now a small table at the top of Typing Nag's menu: Lost (in yellow), Typing and Voice, for today and this week. You see what you typed, what saying it would have taken, and the difference, in short times like 1h 42m.

## 1.8 — 2026-12-10
- Typing Nag's menu now shows how much time typing cost you compared with dictating, e.g. "~1 h 15 min lost to typing", and below it the total since Monday. It counts all your typing, at about 150 spoken words a minute.

## 1.7 — 2026-12-03
- Pause for 1 Hour is now right under Typing Nag in the Vibe Toolkit menu, one click away (Resume Now while it's paused).

## 1.6 — 2026-12-02
- Typing Nag no longer has its own menu bar icon: it's in the Vibe Toolkit menu. Turn on Show Count in Menu Bar in its menu to get the mic with today's count back.
- New in its menu: Nag After, to choose how many characters it lets you type before it nags (40, 60, 80 or 120).

## 1.5 — 2026-12-01
- Typing Nag is now part of Vibe Toolkit. Its menu is in the Vibe Toolkit menu bar icon, and it keeps its own icon with today's count. Turn off Show in Menu Bar if you'd rather have just the Vibe Toolkit icon.
- Besides Pause for 1 Hour, you can now Turn Off Typing Nag until you turn it on again.
- Your settings file is now ~/.hammerspoon/vibe-toolkit/config/typing-nag.lua (menu → Edit Settings…), and saving it applies it right away. Every tool pauses for 1 hour, so the pauseFor setting is gone.
- The menu says "1 nag today" instead of "1 nags today".

## 1.4 — 2026-11-13
- With nags on the counter, the number no longer sits cramped against the icon with a wide gap after it: the icon and number are now spaced evenly, like other menu bar icons.

## 1.3 — 2026-11-13
- The menu bar icon no longer adds extra space next to it: its image is trimmed to the microphone itself.

## 1.2 — 2026-11-13
- The menu bar icon is now a handheld mic, so it no longer looks like the other microphone icons in the menu bar. It's greyed out while paused.

## 1.1 — 2026-10-24
- Pause is now "Pause for 1 hour": nagging turns itself back on when the hour is up, even across restarts.
- The daily count now starts over at midnight (your Mac's time) instead of on the first nag of the next day.
- Running install.sh again updates an existing install and keeps your settings.
- Your own settings go in ~/.hammerspoon/typing-nag-config.lua, which updates never overwrite.
- The menu shows the installed version.

## 1.0 — 2026-10-22
- First release: 60-character nag, 11 sounds, voice escalation, menu bar mic icon, uninstall.
