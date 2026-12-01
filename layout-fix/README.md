# ⌨️ Layout fix 1.0

Typed a sentence in the wrong keyboard layout? **Select it and press ⌘'** (Cmd + the `'` key).
It's retyped in the other layout, and your keyboard switches to that language for what you type next.

| You typed | You get | Layout switches to |
|---|---|---|
| `ghbdtn` | `привет` | Russian – PC |
| `руддщ` | `hello` | U.S. |

It works in any app where you can copy and paste: browsers, Slack, Notion, VS Code, Telegram,
Firefox, Office. It takes about a tenth of a second.

## Install

Open Terminal in this folder and run:
```bash
bash install.sh
```
If you already use typing nag, that's it: layout fix runs in the same Hammerspoon app.

On a Mac without [Hammerspoon](https://www.hammerspoon.org) (a free, open-source automation
app), the installer adds it with Homebrew. macOS will then ask you to allow Hammerspoon under
**System Settings → Privacy & Security → Accessibility**. Turn it on, then click the Hammerspoon
menu bar icon → **Reload Config**.

The installer adds one line to `~/.hammerspoon/init.lua`, tagged `-- layout-fix`. The rest of
your Hammerspoon setup is untouched.

## Update

Unzip the newer version and run the same command:
```bash
bash install.sh
```
It updates in place (`Updating layout fix 1.0 → 1.1…`), lists what's new, and keeps your
`layout-fix-config.lua`.

## Use

1. Select the text that came out in the wrong layout (a word, a sentence, a whole paragraph).
2. Press **⌘'**.

Nothing selected? You get a short "Select the text first" hint, and nothing changes. In code
editors (VS Code, Cursor, Zed), ⌘C with nothing selected copies the whole line. Layout fix
recognizes that copy and leaves the line alone. **⌘Z** undoes a conversion.

## Customize

Edit `~/.hammerspoon/layout-fix-config.lua`, then reload Hammerspoon. If you use typing nag,
that's its mic menu → **Reload**. Updates never touch this file. For example:
```lua
return {
  hotkey       = { mods = { "cmd", "alt" }, key = "a" },  -- a different shortcut
  switchLayout = false,                                   -- fix the text only
}
```
The shortcut is a physical key position on a US keyboard, so it's the same key in English and
Russian. All options and their defaults are at the top of `layout-fix.lua`.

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

```bash
bash ~/.hammerspoon/layout-fix-uninstall.sh
```
This removes layout fix and its line in `init.lua`. If layout fix or typing nag installed
Hammerspoon, Hammerspoon is removed when the last of the two is uninstalled.

## Source and tests

`src/` has everything to rebuild:
- `layout-fix.lua` is the tool itself.
- `install.src.sh` is the installer template.
- `build.sh` stamps the version and embeds the Lua into `install.sh`.

`src/test/` checks the conversion against the original Automator script, character for
character, on about 3,000 strings. It also has a simulator for the clipboard, layouts and editor
edge cases. To run it:
```bash
node test/reference.js && lua test/test.lua
```

`reference/` keeps the old "Convert EN RU" Automator Quick Action this replaced, exactly as it
was, with a readable copy of its code. It's there for reference only; don't install it.

**Releasing a new version:** add a `## <version> — <date>` section at the top of
`CHANGELOG.md`, then run `bash package.sh`.
