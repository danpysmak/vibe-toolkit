# Changelog

To ship a new version: add a section at the top (the first `## ` heading is the version
`install.sh` reports), then run `bash package.sh`. Running the new `install.sh` on a Mac that
already has typing nag updates it in place and prints that section.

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
