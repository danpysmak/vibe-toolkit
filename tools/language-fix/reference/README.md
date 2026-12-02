# Reference: the old "Convert EN RU" Quick Action

This folder keeps the Automator Quick Action that language fix replaced, exactly as it was on the
Mac. It's here for reference only. **Don't install it:** it needs the Intel-only helper
`/usr/local/bin/input-source-selector`, which was removed along with it.

- **Where it lived:** `~/Library/Services/Convert EN RU.workflow` (created December 2023). Its
  shortcut was ⌘\ (System Settings → Keyboard → Keyboard Shortcuts → Services).
- **Why it was replaced:** each press took about 1 second, and in many apps it did nothing.
  Quick Actions only work in apps that support macOS Services: Notes does, Firefox doesn't, and
  many web and Electron text fields don't. Other apps also used ⌘\ for their own features.
- **What language fix kept:** the conversion tables and the rule for deciding the direction,
  character for character. The tests in `../src/test/` compare the two on about 3,000 strings.
  The one change: Shift+` now gives the Cyrillic Ё, where the original had the Latin Ë.

## The 6 steps

**Step 1, Set Value of Variable:** saves the selected text.

**Step 2, Run Shell Script:** reads the current keyboard layout.

```bash
/usr/local/bin/input-source-selector current
```

**Step 3, Run JavaScript:** picks the other layout.

```js
function run(input, parameters) {
	let new_lang = "TEST TEXT";
	let ru = "com.apple.keylayout.RussianWin (Russian – PC)";
	let ua = "com.apple.keylayout.Ukrainian-PC (Ukrainian)";
	let us = "com.apple.keylayout.US (U.S.)";

	if (String(input) === ru || String(input) === ua) {
		new_lang = "com.apple.keylayout.US";
	} else if (String(input) === us)  {
		new_lang = "com.apple.keylayout.RussianWin";
	}

	return new_lang;

}
```

On any other layout it returns "TEST TEXT". The next step then fails, so the whole Quick
Action stops and nothing is replaced.

**Step 4, Run Shell Script:** switches to that layout (the layout name comes in as an argument).

```bash
/usr/local/bin/input-source-selector select "$1"
```

**Step 5, Get Value of Variable:** gets the selected text back.

**Step 6, Run JavaScript:** converts the text, and its result replaces the selection. The code is
long, so it's kept verbatim in `../src/test/original-convert-en-ru.js` and inside the workflow itself.

## Removed in the November 2026 cleanup (not kept)

- **"New Convert"** was an earlier draft: step 6 on its own, without the layout switch.
- **"Change Lang"** was an empty workflow.
- **`input-source-selector`** was a build of the open-source InputSourceSelector tool. Its
  source folder was `~/Documents/Programming/InputSourceSelector-master`.
