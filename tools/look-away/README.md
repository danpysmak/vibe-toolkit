# Look Away

The 20-20-20 rule, done gently: every 20 minutes of screen time, your screen fades to dusk for 20
seconds and asks you to look out the window. A soft chime tells you when it's over, since your
eyes are somewhere else.

## What you'll notice

- The screen fades to near-dark over 2 seconds. In the middle there's one line, **Look out the
  window**, with a thin line under it that shortens over the 20 seconds. Nothing else: no buttons,
  no numbers.
- When the 20 seconds are up, a soft two-note chime plays and the screen fades back.
- You can keep working if you have to: clicks go through to your apps. **Esc** ends a break early.
  "Esc to skip" shows at the bottom of the screen once you touch the keyboard or mouse.

## When a break comes, and when it doesn't

- **After 20 minutes at the Mac.**
- **Never mid-sentence:** a break that's due waits until you stop typing for 2 seconds (at most a
  minute).
- **Not during video calls:** while your camera is on, it waits until the call is over.
- **Stepping away counts as a break:** if the screen locks or sleeps, or nothing is touched for 5
  minutes, the 20 minutes start over when you're back.

## Use

Vibe Toolkit menu bar icon → Look Away:

| Item | What it does |
|---|---|
| *Next break in 12 min* | when the next break comes, or why it's waiting |
| Turn Off | no breaks until you choose Turn On |
| Take a Break Now | a break right away: to try it, or when your eyes feel tired |
| Chime When Done | the chime at the end of a break (on by default); checking it plays it |
| Uninstall Look Away… | removes it and its settings, and checks that they're gone |

## Settings

The chime is in its menu. Everything else is in
`~/.hammerspoon/vibe-toolkit/config/look-away.lua` (or ask Claude to change it). Saving the file
applies it right away, and updates never touch it:

```lua
return {
  every   = 20,                     -- minutes of screen time between breaks
  seconds = 20,                     -- how long a break lasts
  message = "Look out the window",  -- e.g. "Look into the distance"
  away    = 5,                      -- minutes without touching anything that count as stepping away
  waitForCamera = true,             -- false: breaks come during video calls too
  volume  = 0.6,                    -- the chime, relative to the Mac's volume
}
```

## Privacy

It reads only how long it's been since you last touched the keyboard or mouse (never what you
typed) and whether the camera is on (never what it sees). It records nothing, needs no
Accessibility permission, and makes no network connections.

## Install and remove

Part of Vibe Toolkit (see the [main README](../../README.md)): `vibe-toolkit install look-away`,
and `vibe-toolkit uninstall look-away` (or menu → Look Away → Uninstall Look Away…).

## Source

`look-away.lua` is the tool. `make_sound.py` synthesizes `sounds/chime.mp3` from scratch (numpy +
lameenc, no samples). The icons in `icons/` come from the `binoculars` SF Symbol:
`swift ../../lib/make_icons.swift binoculars icons` on a Mac. Tests: `lua tools/look-away/test/test.lua`
from the repo root.
