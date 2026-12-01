# Layout Fix

A Vibe Toolkit tool. Typed a sentence in the wrong keyboard layout? **Select it and press ⌘'** (Cmd + the `'` key).
It's retyped in the other layout, and your keyboard switches to that language for what you type next.

| You typed | You get | Layout switches to |
|---|---|---|
| `ghbdtn` | `привет` | Russian – PC |
| `руддщ` | `hello` | U.S. |

It works in any app where you can copy and paste: browsers, Slack, Notion, VS Code, Telegram,
Firefox, Office. It takes about a tenth of a second.

## Install

Part of Vibe Toolkit (see the [main README](../../README.md)):
```bash
vibe-toolkit install layout-fix
```
If you had layout fix 1.0 from its own installer, this moves it in and keeps your settings file.

## Use

1. Select the text that came out in the wrong layout (a word, a sentence, a whole paragraph).
2. Press **⌘'**.

Its menu is Vibe Toolkit icon → Layout Fix: **Pause for 1 Hour** or **Turn Off** when an app
needs ⌘' for itself, **Edit Settings…**, and **Uninstall Layout Fix…**.

Nothing selected? You get a short "Select the text first" hint, and nothing changes. In code
editors (VS Code, Cursor, Zed), ⌘C with nothing selected copies the whole line. Layout fix
recognizes that copy and leaves the line alone. **⌘Z** undoes a conversion.

## Settings

Menu → **Edit Settings…** opens `~/.hammerspoon/vibe-toolkit/config/layout-fix.lua`. Saving it
applies it right away, and updates never touch it. For example:
```lua
return {
  hotkey       = { mods = { "cmd", "alt" }, key = "a" },  -- a different shortcut
  switchLayout = false,                                   -- fix the text only
}
```
The shortcut is a physical key position on a US keyboard, so it's the same key in English and
Russian. All options and their defaults are at the top of `layout-fix.lua`. A key that doesn't
exist shows up as an error in the menu.

## How it works, and why it's reliable

When you press ⌘', layout fix:
1. Saves your clipboard.
2. Copies your selection with ⌘C.
3. Converts it key for key. The first letter that exists in only one layout decides the direction.
4. Pastes the result with ⌘V.
5. Puts your clipboard back half a second later. If you copied something new in that time, it
   leaves your new copy alone.

Copy and paste work in practically every app. The old Automator Quick Action needed each app to
support macOS Services, which many don't, and other apps took its ⌘\ shortcut. That's why it
only worked reliably in Apple apps like Notes.

**Clipboard:** the temporary copy is marked so clipboard history apps (Raycast, Paste, Maccy)
skip it. The app's own ⌘C of your selection can still show up in those histories. Pasted text is
plain, so bold or links inside the selected text are lost.

## Uninstall

Menu → **Uninstall Layout Fix…**, or `vibe-toolkit uninstall layout-fix`. It removes the tool and
its settings file, then checks that they're gone.

## Source and tests

- `layout-fix.lua` is the tool.
- `test/` checks the conversion against the original Automator script, character for character,
  on about 3,000 strings. It also has a simulator for the clipboard, layouts and editor edge cases.
  To run it from the repo root:
  ```bash
  node tools/layout-fix/test/reference.js && lua tools/layout-fix/test/test.lua
  ```
- `reference/` keeps the old "Convert EN RU" Automator Quick Action this replaced, with a readable
  copy of its code. It's there for reference only; don't install it.

**Releasing a new version:** add a `## <version> — <date>` section at the top of
`CHANGELOG.md`. Its bullet points are what `vibe-toolkit update` prints as "What's new".
