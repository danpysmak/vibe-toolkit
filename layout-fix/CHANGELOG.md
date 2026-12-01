# Changelog

To ship a new version: add a section at the top (the first `## ` heading is the version
`install.sh` reports), then run `bash package.sh`. Running the new `install.sh` on a Mac that
already has layout fix updates it in place and prints that section.

## 1.0 — 2026-11-13
- First release: select text typed in the wrong layout, press ⌘', and it's retyped in the other one (English ⇄ Russian). The keyboard layout switches too.
- Works in any app that can copy and paste: browsers, Electron apps, Firefox, Telegram, Office.
- Replaces the old "Convert EN RU" Automator Quick Action. The conversion is the same, except ~ and Ё now convert correctly (they used a Latin Ë).
- Switches to the language the text was converted into, even if you already switched by hand or are on another layout.
- Your clipboard is put back afterwards, and clipboard history apps skip the temporary copy.
