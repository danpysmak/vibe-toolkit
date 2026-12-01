# CLAUDE.md

vibe-toolkit: small personal tools that fix everyday annoyances on the owner's Mac. Start with
`README.md` (what each tool is, how it's installed), then the tool's own `README.md` and
`NOTES.md` before changing it. Open work is in `BACKLOG.md`.

## Working with the owner (read this first)

These rules come from the build chats in `docs/history/`. Breaking them caused real friction.

- **Diagnose, then propose, then build.** For a new problem, explain what you found and the fix
  you'd build, with trade-offs, and wait for a go-ahead before implementing.
- **Never install, update or change anything on the Mac without an explicit OK for that specific
  change.** Describe what will change on the Mac first. This includes reinstalling a tool you
  just fixed. A read-only check (versions, logs, file listings) is fine, but say what it reads.
- **A tool only does its own job.** It must not change any other behaviour of the Mac. Don't
  propose system-wide "improvements" as part of a fix. Example: telegram-mic-fix handles
  Telegram only. Keeping the JOUNIVO as the input when AirPods connect was proposed and firmly
  rejected: the owner manages their own mic and AirPods.
- **Nothing may sit silently in the system.** Every tool has a visible off switch (menu bar) or
  a one-line uninstall, and the uninstall removes everything and confirms that it did.
- **Keep a reference copy of anything you replace or remove** (see `layout-fix/reference/`).
  Move old things to the Trash rather than deleting them.
- **Don't break what works; add an option.** For example, `club-bonk-double` was added next to
  `club-bonk` instead of changing it.
- **Homebrew is a given.** Don't build Homebrew-free install paths.
- **Report honestly.** Say what was tested where (Linux simulator vs. the real Mac) and what
  wasn't tested.

## The owner's Mac (as of 2026-11)

- Apple Silicon (M2), macOS 26, Homebrew, Hammerspoon (installed by typing-nag)
- Keyboard layouts: U.S. (`com.apple.keylayout.US`) and Russian – PC (`com.apple.keylayout.RussianWin`)
- Dictation: Wispr Flow (Fn, Fn+Space, left ⌘+Fn, ⌃+Fn, ⌥M). macOS Dictation is off.
- Shortcuts already taken: ⌘Space / ⌃⌥Space (layout switching), ⌥Space (Raycast), ⌃Space (ChatGPT),
  ⌘' (layout-fix). **A tap of right ⌘ alone is free**, and the owner is saving it for something worth binding.
- Mic: JOUNIVO USB (44.1 kHz only). Also AirPods Pro. Telegram for Mac (`ru.keepcoder.Telegram`), not Telegram Desktop.
- Apps on the Mac (seen in a shortcut scan, 2026-11): Chrome, Arc, Dia, Firefox, Safari, Slack,
  Notion, Telegram, Discord, Figma, VS Code, Cursor, Zed, Claude, Codex, 1Password. A shortcut
  scan can't see shortcuts defined inside websites, Arc, Dia, Telegram or Raycast.

## Reaching the Mac

This repo is usually worked on from a Conductor cloud workspace (Linux). The Mac is reachable only
through Conductor's `RunLocalCommand` tool, and the owner approves each command.
- Build and test in the sandbox, then install on the Mac only with the owner's OK. To install,
  either run the installer from a clone on the Mac (`git pull`) or from Conductor's synced copy
  of the workspace, which is under `~/conductor/remote-workspace-sync/` when "Sync files" is on.
- Move files from the Mac into the repo through git, by committing on the Mac. Don't copy them
  through command output: a binary file sent that way arrived corrupted.
- telegram-mic-fix can only be built on the Mac (swiftc, clang, codesign, lipo, ditto).

## Repo conventions

- **One folder per tool, self-contained:** `README.md` (for users, also shipped in the zip),
  `CHANGELOG.md`, `NOTES.md` (for maintainers: decisions, rejected alternatives, known issues),
  sources, `build.sh` and/or `package.sh`, and tests where possible.
- **Versioning:** the first `## x.y — YYYY-MM-DD` heading in the tool's `CHANGELOG.md` is the
  version. Build scripts stamp it into the installer/app. Its bullets become the installer's
  "What's new". Write the bullets for the user, describing what they'll notice.
- **Generated files are never committed:** `*/install.sh` for Hammerspoon tools (built from
  `install.src.sh`), `*/share/` (zips), `*.wav`, `layout-fix/test/cases.lua`. See `.gitignore`.
  telegram-mic-fix's `install.sh` and `uninstall.sh` *are* sources.
- **Installer contract:** one `install.sh` handles fresh install, update (`Updating A → B…` +
  What's new) and same-version reinstall. It keeps the user's settings and their
  `<tool>-config.lua`, and installs an uninstaller next to the tool.
- **Hammerspoon tools** live in `~/.hammerspoon/<tool>.lua` and are loaded by one line in
  `init.lua`. Every line a tool adds ends in `-- <tool>`, so uninstall strips exactly those.
  If a tool installed Hammerspoon, a `.<tool>-installed-hammerspoon` marker records it. The
  marker is handed between tools so Hammerspoon is removed only with the last tool. Each
  module writes a `<key>.loadedAt` timestamp as its last line, so you can confirm a clean load
  with `defaults read org.hammerspoon.Hammerspoon`.
- **Menu bar icons:** monochrome template images based on SF Symbols, distinct per tool
  (typing-nag = `music.mic`, telegram-mic-fix = `tuningfork`), greyed out when off. No emoji
  icons. Check spacing against neighbouring icons: no extra padding, and draw a count into the
  image rather than setting it as a title. Hammerspoon can't load SF Symbols by name, so render
  them to PNG (`typing-nag/make_icons.swift`).
- **New tool checklist:** a folder with the files above, a row in each table in `README.md`, an
  entry in the "Everything these tools put on the Mac" table, and an uninstall that is tested to
  leave nothing behind.

## Shell portability (bugs that already happened)

- macOS runs **bash 3.2**. Always write `${VAR}` with braces: `$NEW…` was read as one variable
  name and failed with `unbound variable`.
- BSD vs. GNU tools: `sed -i ''` on macOS. Build scripts must run on both macOS and Linux.
- Files delivered over AirDrop, browsers or messengers get `com.apple.quarantine`. macOS kills
  an unnotarized binary run straight from such a folder.
- Hammerspoon stubs in tests must be strict: a forgiving stub hid a crash (`hs.speech.new(nil)`)
  that killed typing-nag on the real Mac.

## Git

- `main` is the only long-lived branch. Work on a feature branch and open a PR into `main`.
- Commit the tool's source, docs and CHANGELOG together with the version bump.
