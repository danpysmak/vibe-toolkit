# CLAUDE.md

Vibe Toolkit: small personal tools that fix everyday annoyances on the owner's Mac, managed as
one package (the `vibe-toolkit` command and one menu bar hub). Start with `README.md` (the tools,
the menu, the command), then `hub/NOTES.md` for how the toolkit is built, then the tool's own
`README.md` and `NOTES.md` before changing it. Open work is in `BACKLOG.md`.

This file is about building and releasing the tools. It doesn't track what's installed on any
Mac: the owner has more than one, friends install from this public repo too, and updating is
each user's own step.

## Working with the owner (read this first)

These rules come from the chats the tools were built in. Breaking them caused real friction.
(The chats were in `docs/history/` until 2026-12-03; they're still in the git history:
`git show f3724ff:docs/history/README.md`.)

- **Diagnose, then propose, then build.** For a new problem, explain what you found and the fix
  you'd build, with trade-offs, and wait for a go-ahead before implementing.
- **Don't install, update or change anything on the owner's Mac** unless they ask for that
  specific change, and say first what will change. Updating is theirs: they run Update… when a
  release is out. A read-only check (versions, logs, file listings) is fine; say what it reads.
- **A tool only does its own job.** It must not change any other behaviour of the Mac. Don't
  propose system-wide "improvements" as part of a fix. Example: telegram-mic-fix handles
  Telegram only. Keeping the JOUNIVO as the input when AirPods connect was proposed and firmly
  rejected: the owner manages their own mic and AirPods.
- **Tools stay separate.** Vibe Toolkit is one package with one menu, but each tool keeps its own
  row, on/off state, settings, version and uninstall, and a broken tool must not stop the others.
  Don't merge tools or share state between them.
- **Nothing may sit silently in the system.** Every tool has a visible off switch (its row in the
  hub, or its own menu bar icon) and an uninstall that removes everything and confirms that it did.
- **One icon, the bag.** Every tool, app tools included, lives in the Vibe Toolkit menu; no tool
  adds its own menu bar icon unless the owner turns it on (only Typing Nag's count can be). Each
  tool's submenu has **that tool's own settings** as menu items, and at the bottom Turn Off right
  above Uninstall (Turn Off is the rare, lasting choice, 2026-12-15); menus don't have to look
  alike (2026-12-02). Actions used often go **right under the tool's row,
  indented** (quick actions), not a submenu away. Only Typing Nag can pause (30 minutes, 1 hour or 3
  hours atop its menu; its Default Pause ▸ is the quick action); no Pause All. The bag's dot means "something is paused", nothing else
  (2026-12-03). See `hub/NOTES.md`.
- **Keep a reference copy of anything you replace or remove** (see `language-fix/reference/`).
  Move old things to the Trash rather than deleting them.
- **Don't break what works; add an option.** For example, `club-bonk-double` was added next to
  `club-bonk` instead of changing it.
- **Homebrew is a given.** Don't build Homebrew-free install paths.
- **Report honestly.** Say what was tested where (Linux simulator vs. the real Mac) and what
  wasn't tested.

## The repo is public

Friends install from it, so every file, commit and PR is public. That's fine for the usual
details of a home project: the owner's name and email in commits, their Mac, apps, devices and
preferences in the notes. What must never go in:
- **Secrets:** passwords, keys, tokens, recovery codes. A tool that needs one reads it on the Mac
  (from the Keychain or the user's settings file), never from the repo.
- **Private data:** documents or their contents, ID or bank numbers, date of birth, home address,
  phone number, health details, private messages or recordings. Test data is made up.

If a tool would need or touch anything like that, **say so in chat before building it**: what it
would touch, and how the data stays on the Mac and out of the repo. Do this even when the owner
doesn't bring it up; they may have forgotten the repo is public.

## What the tools are built for

Vibe Toolkit must work the same on any Mac: each of the owner's, and a friend's. It's built and
checked against macOS 26 on Apple Silicon, with Homebrew (at `/opt/homebrew`) and Hammerspoon
1.1.1 (installed through Homebrew if missing). Telegram Mic Fix is built on the Mac it's
installed on, with Xcode or its Command Line Tools.

The owner's setup, which the tools are designed around (from the build chats; check before
relying on it):
- Keyboard layouts: U.S. (`com.apple.keylayout.US`) and Russian – PC (`com.apple.keylayout.RussianWin`)
- Dictation: Wispr Flow (Fn, Fn+Space, left ⌘+Fn, ⌃+Fn, ⌥M). macOS Dictation is off.
- Shortcuts already taken: ⌘Space / ⌃⌥Space (layout switching), ⌥Space (Raycast), ⌃Space (ChatGPT),
  ⌘' (language-fix). **A tap of right ⌘ alone is free**, and the owner is saving it for something worth binding.
- Mic: JOUNIVO USB (44.1 kHz only). Also AirPods Pro. Telegram for Mac (`ru.keepcoder.Telegram`), not Telegram Desktop.
- Apps on the Mac (seen in a shortcut scan, 2026-11): Chrome, Arc, Dia, Firefox, Safari, Slack,
  Notion, Telegram, Discord, Figma, VS Code, Cursor, Zed, Claude, Codex, 1Password. A shortcut
  scan can't see shortcuts defined inside websites, Arc, Dia, Telegram or Raycast.

## Building on the Mac

This repo is worked on from a Conductor cloud workspace (Linux). A few things need macOS, and the
owner's Mac is reachable only through Conductor's `RunLocalCommand` tool, which they approve
command by command. Use it for building and checking, not for installing:
- **What needs macOS:** drawing icons (`lib/make_icons.swift`), building Telegram Mic Fix (swiftc,
  clang, codesign, lipo, ditto), and Hammerspoon's API docs as the installed version has them
  (`/Applications/Hammerspoon.app/Contents/Resources/docs.json`, readable with `python3`).
- **Bring files made on the Mac into the repo through git:** clone the PR branch into a temporary
  folder in `/tmp`, make the files there, commit and push, delete the folder, then pull here.
  Never copy them through command output (a binary arrived corrupted that way), and never work in
  the owner's own clone.
- Terminal there can't read `~/.Trash` (no Full Disk Access).

## Releasing

A release is a PR merged into `main`. Build and test in the sandbox, open a PR, and merge once the
owner OKs it (see Versioning first). Users get it with `vibe-toolkit update` (menu → Vibe Toolkit
→ Update…), which installs only what changed and offers each new tool once; a first install is
the Install line in `README.md`. That step is theirs: the work ends at the merge, with what was
tested where and what still needs a look on a real Mac.

## Repo conventions

- **Layout:** `vibe-toolkit` (the command), `hub/` (the menu bar hub), `tools/<tool>/` (one
  self-contained folder per tool), `lib/`, `templates/`, `test/`. See `README.md` → Repo layout.
- **A tool folder has:** `tool.conf`, the tool, `README.md` (for users), `CHANGELOG.md`, `NOTES.md`
  (for maintainers: decisions, rejected alternatives, known issues), and tests.
- **Versioning:** the first `## x.y — YYYY-MM-DD` heading in a tool's `CHANGELOG.md` is its
  version; the root `CHANGELOG.md` is Vibe Toolkit's own (hub + command). Its bullets become
  "What's new" in `vibe-toolkit install`/`update`. Write them for the user, describing what
  they'll notice. Commit the tool's source, docs and CHANGELOG together with the version bump.
- **Every change that reaches a Mac gets a new version, above main's.** `vibe-toolkit update`
  installs a tool only when its version differs from the installed one, so a change shipped
  under a number a Mac already has never arrives there, and nothing says so. Two workspaces that
  don't know about each other can both take the same next number, so **right before merging a
  PR: `git fetch origin && git merge origin/main`, then `bash test/run-all.sh` again.** If main
  already has your number (the CHANGELOG conflicts, or `test/version-check.sh` says so), move
  your bullets to a new section numbered above main's, on top. Never add them to a section that's
  already on main, and never keep two sections with the same number. Docs and tests don't need
  a new version; the top of `test/version-check.sh` lists what does.
- **Generated files are never committed:** `share/` and `tools/*/share/` (zips and builds),
  `*.wav`, `tools/language-fix/test/cases.lua`. See `.gitignore`.
- **Installing is `vibe-toolkit`'s job,** not the tools': fresh install, update (`Updating A →
  B…` + What's new for every version in between) and same-version reinstall. It keeps the user's
  settings files and menu choices, moves pre-toolkit installs in, and verifies uninstalls with
  ✓/✗ lines. App tools keep their own `install.sh`/`uninstall.sh`, which it calls.

## Tool contract

**`tool.conf`** (`key=value`, `#` comments): `name` (Title Case, shown in menus), `kind`
(`hammerspoon` or `app`), `summary` (one line, ASCII), `icon` (SF Symbol), `pause` (`yes` only
if pausing it for an hour is something you'd do often: Typing Nag), `pin` (only if it has
something to show in the menu bar: the menu item that turns its own icon on, e.g. "Show Count in
Menu Bar") and `pinned` (`yes`: on by default; keep it `no`), `accessibility` (`yes` if it needs
it), `settings` (its `hs.settings` key prefix; uninstall deletes those keys), `files` (what to
install). App tools: `control` (the notification name the hub and the app talk under), `app`
(path under `~`), `build`, `installer`, `uninstaller`, `paths` (everything it installs, checked
on uninstall), `password` (`yes` if it asks for one). The installed copy gets `version=`.

**A Hammerspoon tool** (`tools/<id>/<id>.lua`) is a chunk the hub loads with a context
(`local ctx = ...`: `id`, `name`, `version`, `dir`, `config` = the user's settings table,
`refresh()` to redraw its icon/menu). It returns a table with `start()` and `stop()` (required;
`stop` undoes everything `start` did) and optionally `status()` (grey line(s) atop its menu; a
line can be `hs.styledtext` for columns or color, with its grey set too, like Typing Nag's table),
`pause()` (a tool with `pause=yes` only: called instead of `stop()` while it's paused, to keep a
quiet part going, like Typing Nag's counting; `stop()` still comes on Turn Off),
`badge()` (text drawn next to its own icon, if it has one), `menu()` (its own items: put its
settings here, saved in `hs.settings`, winning over the settings file) and `quick()` (actions
used often, shown indented right under its row). Create watchers and
hotkeys at load but start them only in `start()`. Never build your own menu bar item, pause
logic, settings loading or `loadedAt`: the hub does those.

**An app tool** (its own app, e.g. Telegram Mic Fix) talks to the hub through distributed
notifications named after `control`: it answers `<control>.command` {action: on, off, status,
…} with `<control>.state` {enabled, lines, version, …} whenever that changes, and hides its own
menu bar icon only while the hub's heartbeat (`local.vibe-toolkit.hub`, every 20 s) names it in
`showing`. Details in `hub/NOTES.md`.

**The installed layout:** `~/.hammerspoon/vibe-toolkit/` with `hub.lua`, `tools/<id>/`,
`config/<id>.lua` (the user's, created from the tool's `config.lua` once, never overwritten), the
`vibe-toolkit` command and `source`. `init.lua` gets two lines at the end that load the hub, all
our lines ending in `-- vibe-toolkit`. If Vibe Toolkit installed Hammerspoon (one marker,
`.vibe-toolkit-installed-hammerspoon`), it also gets `hs.menuIcon(true)` as the *first* line and
`hs.autoLaunch(true)`: Hammerspoon's icon shows until the hub has loaded and hides it, so a
failure anywhere leaves it visible. Hammerspoon is only installed for Hammerspoon tools (an
app tool alone doesn't need it), and it's removed with the last of them; a Hammerspoon that was
already there (in `/Applications`, `~/Applications` or Homebrew) is never marked as ours. The hub writes `vibeToolkit.loadedAt` last and
`vibeToolkit.<id>.loaded` (`ok` or `error: …`) per tool: `vibe-toolkit` reads those to confirm a
clean load (`defaults read org.hammerspoon.Hammerspoon vibeToolkit.loadedAt`).

**Menu bar icons:** monochrome template images based on SF Symbols, distinct per tool
(typing-nag = `music.mic`, telegram-mic-fix = `tuningfork`, look-away = `binoculars`), greyed out when off. No emoji
icons. Check spacing against neighbouring icons: no extra padding, and draw a count into the
image rather than setting it as a title (the hub does this for `badge()`). Hammerspoon can't
load SF Symbols by name, so render them to PNG on a Mac: `mkdir -p tools/<id>/icons && swift
lib/make_icons.swift <symbol> tools/<id>/icons` (it needs the folder to exist; `--sheet` draws
candidates to choose from).

**New tool checklist:** copy `templates/hammerspoon-tool/` to `tools/<id>/` (rename `tool.lua`
to `<id>.lua`, replace `__ID__`, `__NAME__`, `__DATE__`), fill in its files, draw its icon on the
Mac, write tests (on `test/hs-stub.lua`), add a row to each table in `README.md` (including
"Everything Vibe Toolkit puts on the Mac"), and extend `test/install-test.sh` if it installs
anything beyond its folder. Check it against "The repo is public" above. Once merged,
`vibe-toolkit update` offers it to everyone, once.

## Testing

- `bash test/run-all.sh` runs everything that works in the sandbox (needs `lua` 5.4 and `node`;
  `sudo dnf install -y lua` if missing). Say what was tested where; the real Mac is the final test.
- Hammerspoon stubs must be strict: `test/hs-stub.lua` errors on anything it doesn't model and
  checks arguments. A forgiving stub hid a crash (`hs.speech.new(nil)`) that killed typing-nag on
  the real Mac.
- `test/install-test.sh` works on a throwaway copy of the package. Never point `vibe-toolkit
  update` at the workspace repo: it runs `git pull`.
- `test/version-check.sh` (part of `run-all.sh`) fetches `main` and compares this branch with
  it, uncommitted files included. It fails while a change that reaches the Mac has no new version
  yet, so expect it to fail mid-work until you add the CHANGELOG section. Its own tests are in
  `test/version-check-test.sh`.

## Shell portability (bugs that already happened)

- macOS runs **bash 3.2**. Always write `${VAR}` with braces: `$NEW…` was read as one variable
  name and failed with `unbound variable`.
- BSD vs. GNU tools: `sed -i ''` on macOS. Build scripts must run on both macOS and Linux.
- Files delivered over AirDrop, browsers or messengers get `com.apple.quarantine`. macOS kills
  an unnotarized binary run straight from such a folder.
- `set -euo pipefail`: a lookup on a missing file (`sed`, `awk`) inside `$(…)` stops the script
  silently. Helpers in `vibe-toolkit` end in `|| true` for that reason.

## Git

- `main` is the only long-lived branch. Work on a feature branch and open a PR into `main`.
- Before merging a PR, bring it up to date with `main` and run the tests again (see Versioning).
