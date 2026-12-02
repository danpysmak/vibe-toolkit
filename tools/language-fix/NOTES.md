# language-fix: maintainer notes

What the code doesn't tell you. User-facing docs are in `README.md`, and the full build chat is
`../../docs/history/03-layout-fix-1.0.md` (it was called layout-fix then). How Vibe Toolkit loads and controls it is in
`../../hub/NOTES.md`.

## Why it exists

The owner types in English and Russian and often forgets to switch layouts. Since December 2023
they'd used their own Automator Quick Action, "Convert EN RU" on ⌘\. Its conversion was exactly
right, but it was slow (about 1 s per press) and often did nothing. See `reference/README.md`.

**Root causes of the old tool:**
- Automator starts a fresh runner and two JavaScript engines on every press. Its helper,
  `input-source-selector`, was Intel-only and ran under Rosetta.
- Quick Actions only work in apps that support macOS Services. Notes does; Firefox doesn't, and
  Chromium and Electron rich editors are unreliable. When it fails, nothing visible happens.
- ⌘\ is taken by VS Code/Cursor (Split Editor), Notion, the Claude app, Figma and Google Docs,
  and a Service shortcut has the lowest priority.

## How it works

1. A Hammerspoon hotkey catches ⌘' before any app sees it. Since 1.1 it's created at load and
   enabled by the hub's `start()` (disabled by `stop()`: Pause, Turn Off), so pausing gives ⌘'
   back to the app in front. `stop()` also puts the clipboard back at once if a conversion is in
   flight.
2. It saves the clipboard, sends ⌘C and waits for the clipboard's change count to move.
3. It converts the text key for key. The first character that exists in only one layout decides
   the direction. The tables and rule are the original script's.
4. It sends ⌘V, then restores the clipboard 0.5 s later, unless you copied something new in the
   meantime. Temporary clipboard items are marked transient/concealed so clipboard-history apps
   skip them.
5. It switches to the layout the text was converted into, using `hs.keycodes`. That removes the
   need for the Intel helper.

Measured on the owner's Mac: 20–30 ms per press, and up to about 150 ms on the first press in a
freshly opened browser. Tested live in TextEdit, Chrome, Firefox, VS Code and Zed.

## Decisions and their reasons

- **Shortcut ⌘'.** The owner picked it, and nothing on their Mac used it (Xcode uses it for
  "next issue"). It's right next to the old ⌘\ and uses the same pinky.
  - Tapping right ⌘ was rejected: the owner wants to save that key for something used more often.
  - ⌘; is taken by the Claude app and spellcheck, and ⌘. is Cancel/Stop everywhere.
  - Also considered: ⌥⌘\\, ⌃⌥⌘\\, ⌥⌘A, ⌥⌘Z, and Caps Lock as Hyper.
- **The Ё fix:** the original tables had a Latin Ë (U+00CB) where Cyrillic Ё belongs, so `~` ↔
  `Ё` didn't convert. Fixing it was the owner's choice, and it's the only intended difference
  from the original.
- **It switches to the language the text was converted into**, rather than toggling relative
  to the current layout. The old script also treated Ukrainian – PC as a Cyrillic source.
- **A separate tool from typing-nag** (the owner's choice), sharing the same Hammerspoon. Until
  Vibe Toolkit, each had its own installer and a `.layout-fix-installed-hammerspoon` /
  `.typing-nag-installed-hammerspoon` marker handed between them; `vibe-toolkit` turns either into
  `.vibe-toolkit-installed-hammerspoon` when it moves them in.
- **Renamed from Layout Fix to Language Fix** (1.1, the owner's choice on 2026-12-02): "layout"
  suggested something about the interface. The folder, id (`language-fix`), settings file and
  `hs.settings` prefix (`languageFix.`) changed with it; the settings inside (`switchLayout`,
  `english`, `russian`, …) kept their names so existing settings files still work. `vibe-toolkit`
  moves an old `~/.hammerspoon/layout-fix.lua` install in under the new name.
- **Icon: the `character.cursor.ibeam` SF Symbol** (a text cursor; 1.1), drawn on the Mac by
  `lib/make_icons.swift`. The owner picked it over `keyboard`, `globe`, `arrow.left.arrow.right` and
  `textformat.abc`. It's not
  a menu bar icon option (no `pin=`): it's a shortcut, with nothing to show there.
- **Switch Keyboard Language Too** (1.2) is the `switchLayout` setting as a menu item, saved as
  `languageFix.switchLayout`, which wins over the settings file.
- **Nothing selected → nothing happens**, with a "Select the text first" hint. VS Code, Cursor
  and Zed copy the whole line on ⌘C without a selection. That copy is detected by its pasteboard
  label, or for `lineCopyApps` by being a single line ending in a newline.

## Known limitations

- The result is pasted as plain text, so bold or links inside the selection are lost.
- ⌘Z undoes a conversion in one step.
- The app's own ⌘C of your selection may still appear in clipboard-history apps.

## The old setup (cleaned up 2026-11-13)

Moved to the Trash on the owner's Mac:
- the `Convert EN RU`, `New Convert` and `Change Lang` workflows
- `/usr/local/bin/input-source-selector` and `~/Documents/Programming/InputSourceSelector-master`
- a backup of the Services shortcut settings

The four Services entries on ⌘\ were removed. An exact copy of `Convert EN RU.workflow` was put
into the `reference/` folder of `layout-fix-1.0.zip` on the Mac, but **it isn't in this repo
yet** (see BACKLOG.md). Its code is preserved in `reference/README.md` and
`test/original-convert-en-ru.js`.

## Tests

- `node test/reference.js` runs the original JavaScript, copied verbatim from the workflow, on
  3,041 strings and writes `test/cases.lua` (generated, gitignored).
- `lua test/test.lua` checks the conversion against those cases and runs a simulator: a fake
  Hammerspoon, clipboard, layouts, clock, and an app text field that behaves like real apps, plus start/stop from the hub. 727 checks.
- Installing, moving in 1.0, updating and uninstalling are checked by the repo's
  `test/install-test.sh` (the old per-tool installer and its 26-check test were replaced by
  `vibe-toolkit`).
- **1.1 hasn't run on the real Mac yet**, and language fix isn't installed on the owner's Mac as of
  2026-12-01.
