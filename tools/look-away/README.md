# Look Away

The 20-20-20 rule, done gently: every 20 minutes of screen time, your screen fades to dusk for 20
seconds and asks you to look out the window. A soft chime tells you when it's over, since your
eyes are somewhere else.

## How it works

The same six lines as Look Away → How It Works in its menu:

- Every 20 minutes, the screen fades for 20 seconds
- Look out the window until the chime
- Esc skips a break
- Waits for a pause in your typing
- Waits while your camera is on
- 5 minutes without touching the Mac counts as a break

A few details: a thin line under the message shortens as the seconds pass. Clicks go through to
your apps, and a menu you open shows on top. "Esc to skip" appears at the bottom once you touch
the keyboard or mouse. A break waits at most a minute for a pause in your typing, and locking the
screen counts as stepping away too.

## Use

Vibe Toolkit menu bar icon → Look Away:

| Item | What it does |
|---|---|
| *Next break in 12 min* | when the next break comes, or why it's waiting |
| Turn Off | no breaks until you choose Turn On |
| Take a Break Now | a break right away: to try it, or when your eyes feel tired |
| Chime When Done | the chime at the end of a break (on by default); checking it plays it |
| How It Works ▸ | the six lines above, with your own settings' numbers |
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
