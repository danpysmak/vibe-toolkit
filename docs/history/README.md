# Build history

The chats these tools were built in, kept for context: why things are the way they are, what the
owner asked for and rejected, and what was tested. They took place in a Conductor workspace
attached to an unrelated repo, between 2026-10-22 and 2026-11-14.

Files 01–04 are Conductor's own exports; long stretches of tool work show as
`[N messages elided]`. File 05 had no export and was rebuilt from the session log: each user
message and the assistant's final reply to it.

| File | Covers |
|---|---|
| `01-typing-nag-1.0.md` | the original idea, sounds, uninstall, the Zarvox crash on macOS 26, icons, sharing as a zip |
| `02-typing-nag-1.1.md` | Pause for 1 hour, midnight reset, update-in-place installer, the bash 3.2 `unbound variable` bug |
| `03-layout-fix-1.0.md` | diagnosing the old Automator Quick Action, choosing ⌘', cleanup of the old setup, keeping a reference copy |
| `04-telegram-mic-fix-1.0-1.3.md` | the 44.1 kHz root cause, the driver + bridge design, icons for both tools (typing-nag 1.2–1.4), the friend's install error |
| `05-telegram-mic-fix-1.4-airpods.md` | AirPods / System Settings bug → 1.4, and the "affect nothing but Telegram" boundary |

The decisions that still matter are summarized in each tool's `NOTES.md` and in `CLAUDE.md`, and
those are kept up to date. These files are not.

Names have changed since: layout-fix is **Language Fix** (`tools/language-fix/`) since 2026-12-02,
and the tools now live under `tools/` in one package, Vibe Toolkit.
