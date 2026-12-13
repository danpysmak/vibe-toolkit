# Changelog

To ship a new version: add a section at the top. The first `## ` heading is the version, and its
bullets are what `vibe-toolkit install` and `update` print as "What's new". Write them for the user.

## 1.2 — 2026-12-13
- Return skips a break now, instead of Esc. Esc also cancels dictation in Wispr Flow (and most dictation apps), so skipping a break could throw away a long recording.
- A break waits for a longer pause in your typing (4 seconds instead of 2), so stopping to think of the next word no longer brings one on.

## 1.1 — 2026-12-07
- Choose how long a break lasts: Break Length in its menu (10, 15, 20, 30 or 60 seconds).
- Choose how often breaks come: Break Every in its menu (15, 20, 30, 45 or 60 minutes). It counts from your last break, so switching from 20 to 30 minutes ten minutes in leaves 20 to go.
- Your choices are kept through updates. Any other number still goes in the settings file, and then shows in the menu too: whichever you changed last counts.

## 1.0 — 2026-12-03
- Every 20 minutes the screen fades to dusk for 20 seconds and asks you to look out the window. A soft chime tells you when it's over.
- It waits until you pause typing, and doesn't come during video calls. Stepping away (screen locked, or 5 minutes without touching anything) counts as a break.
- Esc skips a break. Take a Break Now, Chime When Done and How It Works (the rules in six lines) are in its menu.
