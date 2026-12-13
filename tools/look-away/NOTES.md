# look-away: maintainer notes

What the code doesn't tell you. User-facing docs are in `README.md`. How Vibe Toolkit loads and
controls it is in `../../hub/NOTES.md`.

## Why it exists

The owner wanted a clean reminder to follow the 20-20-20 rule (every 20 minutes, look at
something 20 feet away for 20 seconds), with the focus on UX: something seen many times a day,
so it has to be minimal and beautiful. The design below was proposed with mockups on 2026-12-03
and approved as is ("I'm in love with this"). Don't change how it looks or behaves without asking.

## The design (approved 2026-12-03)

The idea: **the screen gets quiet instead of asking for attention**, so your eyes go elsewhere.

- **The dusk:** every display is covered by one canvas, a deep blue-black (`r .03, g .035, b .05`)
  with a radial gradient: alpha .985 in the middle to .94 at the corners (stops .985, .975, .955,
  .945, .94, evenly spaced). Your work stays faintly visible, so the Mac never looks frozen, but
  nothing behind the message competes with it.
- **The message:** "Look out the window", system font, 32 pt, white at .93, centred. The owner's
  own words ("remind me to look in the window"); friends without a window can change it.
- **The horizon line** (the countdown): 220 × 2 pt, 30 pt under the message, a white .10 track
  with a white .62 line that shortens from both ends toward the centre over the 20 seconds. It
  starts once the fade-in is done.
- **"Return to skip"** ("Esc to skip" until 1.2, see below): 13 pt, white .34, 72 pt above the
  bottom edge. Hidden until you touch the keyboard or mouse during a break (progressive
  disclosure: it shows exactly when you'd want to skip). Input in the break's first second
  doesn't count (the click on Take a Break Now).
- **Timing:** fade in 2 s, the break 20 s (Break Length, 1.1), fade out 1 s with the chime;
  skipping (Return) fades out in 0.4 s without the chime.
- **The start is visual, the end is a sound:** you're looking at the screen when a break starts,
  and out the window when it ends. The chime (`make_sound.py`) is two soft mallet notes rising a
  fifth, C5 then G5, about -6 dBFS, played at volume 0.6: a cue, not an alert.
- No buttons, no numbers, no icon in the break; no stats or streaks; no snooze.
- **How It Works ▸** in its menu: six grey lines, so someone you share it with can learn the
  rules (the owner's request, 2026-12-03). Rules, not exceptions: "5 minutes without touching
  the Mac counts as a break" explains the long-movie case without a line of its own. The lines
  use this Mac's settings (every, seconds, away, the message, the camera check, the chime), so
  they're always true. A submenu rather than a window (nothing to open or close, no new kind of
  UI) or an `hs.dialog` alert (that blocks Hammerspoon, so Typing Nag would stop counting while
  it's open). Grey, like every information line in Vibe Toolkit's menus; black would look
  clickable. The same lines are in `README.md`: keep them in step. Left out on purpose: locking
  the screen (stepping away covers it), the one-minute cap on waiting for a pause, the mic.

The mockups were HTML rendered in the sandbox with Inter standing in for the system font
(`.context/` of that session, not kept). The numbers above are the spec.

### Rejected while designing

- **A notification banner:** easy to ignore, looks like every other notification, can't show the
  20 seconds.
- **A full-screen blocker with buttons** (the usual break apps): heavy; people turn those off
  within a week.
- **A small pill at the top of the screen:** polite, but you keep looking at the screen.
- **A countdown ring:** tried first in the mockup; a thin partial ring reads as a loading spinner.
  Counting-down numbers feel like pressure.

## Break Every and Break Length (1.1, owner's request 2026-12-07)

The owner asked for "their own duration": both the time between breaks and the break's length,
in the menu. They picked the lengths (10, 15, 20, 30, 60 s); the intervals (15, 20, 30, 45,
60 min) were proposed and taken as part of "both".

- Submenus like Typing Nag's Nag After: the choice in use is checked, and a number from the
  settings file that isn't in the list is added to it in order.
- **A fixed list, not a box to type in:** an `hs.dialog` prompt blocks Hammerspoon while it's
  open (Typing Nag stops counting). Any other number goes in the settings file.
- **Saved** as `lookAway.every` / `lookAway.seconds`, each with `…File`: what the settings file
  said when you picked (`tostring`, so `"nil"` when the line is commented out).
- **The latest change wins.** Typing Nag's Nag After simply wins over the file, so a later edit
  of the file (or Claude changing it) is silently ignored. Here, once the file has a *different
  number* than when you picked, the file wins and the menu choice is cleared. A line that's
  missing doesn't count: the hub hands a tool `{}` when its file doesn't parse (TextEdit's
  half-saved files), and that mustn't erase a choice.
- **Break Length** applies from the next break: a break on screen keeps its length (stored in
  the break, `brk.seconds`), so its horizon line doesn't jump.
- **Break Every** counts from the last break (`since`): 10 minutes in, 20 → 30 leaves 20 to go.
  If the new interval has already passed (18 minutes in, 20 → 15), the break comes at your next
  pause in typing. A due break's wait (`dueSince`) starts over, so the one-minute cap counts from
  the new moment. Rejected: restarting the 20 minutes on every change (switching to a shorter
  interval would postpone the break instead).

## Return, not Esc, and a 4 s pause (1.2, owner's request 2026-12-13)

- **Return skips a break** (and the keypad's Enter). Esc did until 1.2, but the owner dictates
  with Wispr Flow a lot, often while looking out the window during a break, and Esc cancels a
  Wispr recording (minutes of it, recoverable from Wispr's history only the slow way). Wispr
  watches the keyboard below hotkeys, so it sees Esc whatever Look Away does with it. The owner
  checked that Return doesn't cancel a recording. Esc is the cancel key in most dictation apps,
  so it's Return for everyone, with no setting to bring Esc back (owner's call).
- Return is taken only while a break shows, like Esc was, so it can't send a half-typed message
  in the app in front. The cost: pressing Return just as a break appears skips it and the
  keystroke doesn't reach the app (press it again). Known gap: if Wispr types a Return for you
  during a break (a voice command for it), that skips the break instead.
- **Rejected:** Space (too easy to hit, the owner's call). Keeping Esc but ignoring it while you
  dictate: nothing reliably says Wispr is recording (the mic is open whenever Telegram is in
  front, for Telegram Mic Fix), and watching Wispr's on-screen pill would need Accessibility and
  break when Wispr changes. Swallowing Esc before Wispr sees it: an event tap needs
  Accessibility, which tap sees a key first isn't guaranteed, and Look Away would be changing how
  another app works. A combo like ⌘Esc: Wispr may still react to the Esc, and it's two keys to
  find while looking away.
- **The typing pause went from 2 s to 4 s:** the owner stopped for a moment to think of the next
  word and the break came. The one-minute cap stays, so steady typing with no 4 s pause still
  gets its break after a minute.

## When a break comes

- A 1 s tick. `due` is Break Every (20 minutes) after the last break, the start, or coming back.
- **Away:** `hs.host.idleTime()` ≥ 5 min restarts the cycle on every tick while you're away, so the
  20 minutes start when you're back. A `hs.caffeinate.watcher` does the same on lock, display
  sleep, system sleep, screensaver and fast user switching, and on the matching wake/unlock (the
  clock jumps during sleep, and idle time after waking is small, so without this a break would
  fire right after wake). Lock/sleep also ends a break that's showing, without the chime.
- **Typing:** a due break waits until `idleTime() ≥ 4` s (2 s until 1.2), for at most 60 s. Idle time includes the
  mouse, so steady mouse work also hits the 60 s cap.
- **Video calls:** any camera with `hs.camera:isInUse()` holds a due break, with no cap. Only the
  camera, **not the mic**: Telegram Mic Fix keeps the mic open whenever Telegram is in front, and
  dictation (Wispr Flow) uses it, so a mic check would hold breaks back for no reason. Known gap:
  sharing your screen with the camera off shows the dusk to others; Return ends it. `waitForCamera =
  false` turns the check off.
- Known limit: a long movie where nothing is touched for 5 minutes counts as away, so no breaks
  during it.
- No pause (only Typing Nag pauses, owner's rule of 2026-12-03); Turn Off is there.

## How it's drawn

- Three canvases per display: the dusk with the message (static, drawn once), the horizon line
  (its own 220 × 2 canvas, the only thing redrawn: 30 times a second, so a full-screen canvas is
  never redrawn per frame) and the hint (its own canvas, so `show(0.4)` fades it in).
- Level `popUpMenu - 1` (100): above the menu bar and Dock, but a menu you open during a break
  (the bag, an app's menu) shows on top of the dusk, readable. `overlay` (102) would dim it.
  Behaviours `canJoinAllSpaces`, `stationary`, `fullScreenAuxiliary` (every Space, over
  full-screen apps, unaffected by Mission Control).
- **Clicks go through:** a canvas with no mouse callback ignores the mouse, so nothing here sets
  one. Keep it that way.
- Rectangles set `action = "fill"`: the default is stroke-and-fill, which would outline the
  horizon line in black.
- **Return** (and `padenter`, the keypad's Enter) are `hs.hotkey`s created at load and enabled
  only while a break shows, so they belong to your apps the rest of the time. While a break
  shows, Return goes to Look Away, not the app in front. Hotkeys don't need Accessibility, so
  neither does Look Away. Programs that watch the keyboard with an event tap (Wispr Flow) still
  see the key; that's why it isn't Esc.
- The API was checked against the docs bundled with Hammerspoon 1.1.1 on the Conductor Mac
  (2026-12-03): fades, levels, behaviours, gradients (stops evenly spaced), default text font (the
  system font), `hs.host.idleTime`, `hs.camera:isInUse`, the caffeinate constants.

## Testing status

- `lua tools/look-away/test/test.lua` (216 checks, on the strict stub, which now models
  `hs.host`, `hs.camera`, `hs.caffeinate.watcher`, `hs.screen` and canvas show/hide/fades/levels
  with every element attribute checked): the 20 minutes, waiting for a pause and its cap, the
  camera, away and back, lock/sleep/wake, what's drawn and where, the horizon line, the hint,
  Return (and the 4 s pause), the chime, two displays, Turn Off, the settings file, How It Works, Break Every and Break
  Length (when each applies, saved choices, the menu against the settings file).
- **Not yet seen on a real Mac** (as of 1.2): how the dusk and the fades look, the canvas over
  full-screen apps and on a second display, clicks passing through, `hs.camera` during a real
  call, 1.1's two submenus, and 1.2's Return (that it skips, and that a Wispr Flow recording
  keeps going). Take a Break Now is the quick way to check.

## Ideas not built

- Breaks during passive video (a long movie): would need to tell watching from being away.
- Holding breaks while the screen is shared (macOS has no simple API for it).
