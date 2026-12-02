# Changelog

To ship a new version: add a section at the top. The first `## ` heading is the version, and its
bullets are what `vibe-toolkit install` and `update` print as "What's new". Write them for the user.

## 1.2 — 2026-12-02
- New in its menu: Switch Keyboard Language Too. Turn it off to fix the text but leave your keyboard as it is.

## 1.1 — 2026-12-02
- Layout Fix is now called Language Fix: it fixes text typed in the wrong language. Same shortcut (⌘'), same settings.
- Language Fix is now part of Vibe Toolkit, so it has a menu: Vibe Toolkit menu bar icon → Language Fix. Pause it for an hour, or turn it off when an app needs ⌘' for itself.
- The menu shows your shortcut. Edit Settings… opens your settings file, and saving it applies it right away.
- A shortcut setting with a key that doesn't exist now shows as an error in the menu, instead of the shortcut silently not working.
- It has its own icon in the menu (a text cursor), greyed out while it's paused or off.

## 1.0 — 2026-11-13
- First release: select text typed in the wrong layout, press ⌘', and it's retyped in the other one (English ⇄ Russian). The keyboard layout switches too.
- Works in any app that can copy and paste: browsers, Electron apps, Firefox, Telegram, Office.
- Replaces the old "Convert EN RU" Automator Quick Action. The conversion is the same, except ~ and Ё now convert correctly (they used a Latin Ë).
- Switches to the language the text was converted into, even if you already switched by hand or are on another layout.
- Your clipboard is put back afterwards, and clipboard history apps skip the temporary copy.
