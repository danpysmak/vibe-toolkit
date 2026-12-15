# Changelog

Vibe Toolkit itself: the hub (its menu bar icon) and the `vibe-toolkit` command. Each tool has its
own `CHANGELOG.md` in `tools/<tool>/`. To ship a new version, add a section at the top: the first
`## ` heading is the version, and its bullets are what the installer prints as "What's new".

## 1.5 — 2026-12-15
- Turn Off (or Turn On) is now at the bottom of each tool's menu, right above Uninstall: it's the rare, lasting choice, not an everyday one.
- A paused tool can keep doing its quiet part: paused Typing Nag doesn't nag, but still counts your typing for its table.
- "What's new" no longer comes out empty when a tool goes from 1.1 to 1.10 (it took 1.10 for 1.1).

## 1.4 — 2026-12-13
- A tool's menu can now show lines with columns and color. Typing Nag 1.9 uses it for its Lost / Typing / Voice table.

## 1.3 — 2026-12-03
- Updating Telegram Mic Fix no longer fills the window with compiler warnings while it rebuilds: you see them only if the build fails.

## 1.2 — 2026-12-03
- Things you use often sit right under their tool in the Vibe Toolkit menu, indented, instead of a submenu away: Typing Nag's Pause for 1 Hour.
- Only Typing Nag can be paused; the other tools have Turn Off. Pause All and Resume All are gone.
- The dot on the bag now only means a tool is paused. A tool you turned off doesn't change the icon.

## 1.1 — 2026-12-02
- One icon for everything: Telegram Mic Fix is now in the Vibe Toolkit menu too, and Typing Nag no longer adds its own icon unless you ask for it.
- Each tool's menu now has that tool's own settings, instead of an Edit Settings… item that opened a file.

## 1.0 — 2026-12-01
- One menu bar icon for all your tools. Each tool has its own row: Pause for 1 Hour, Turn Off, its own options, Show in Menu Bar, Edit Settings… and Uninstall.
- With nothing pinned, the Vibe Toolkit icon is the only one in your menu bar. A dot on it means a tool is paused, off or didn't load; greyed out means none is running.
- One command installs, updates and removes everything: `vibe-toolkit install --all`, `vibe-toolkit update`, `vibe-toolkit uninstall <tool>`. On its own, `vibe-toolkit` shows what's installed and whether each tool is on.
- Saving a tool's settings file applies it right away.
- If Vibe Toolkit installed Hammerspoon, Hammerspoon's own icon is hidden. Its Reload and Console are in the Vibe Toolkit menu.
- A tool that fails to load says so in its row; the other tools keep working.
