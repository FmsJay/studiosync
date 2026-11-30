# L6: screen share, pointer, Ask for control, Show its window (rt-l6, 2026-11-30)

Live check L6 of `docs/rt/remaining-2026-11-29.md`: the desktop shares REAPER to the laptop. The items are `docs/rt/rt-share.md`'s second
round "To check in REAPER" 1-9 (10 is the Mac: skipped), which also cover findings 2 and 4 (`docs/rt/findings-2026-11-27.md`). All four
computers on 0.67.5, extension 1.0.46.

## How it runs

`python tools/live/live.py run l6 --on d,l` (set `tools/live/sets/l6.py`, Win32 reads in `tools/live/sets/_win.py`).

- **Both ends are the real product.** Each computer's own web page (the laptop's through its ssh tunnel, `sets/_web.py`), in the desktop's
  headless Chrome with fake media devices. The call is signalled through both REAPERs' Live sync and the link. Control goes the product's
  own way: the laptop page's real mouse and key events on the watched picture, then the data channel, the desktop page, `POST /api/input`,
  and the desktop extension's `SendInput` into the desktop's REAPER.
- **Effects are read back, not screenshotted.** Selection, volume, name, the arrange view and FX windows come from REAPER through the dev
  hook. Control state comes from `StudioSync_RemoteControlStatus`. The pointer, foreground window, key state and window frames come from
  Win32 on the desktop.
- **What stands in:** the desktop page's `getDisplayMedia`. Headless Chrome can't drive the browser's picker (it offered only a 1280x720
  fake screen), so the page gets a drawn canvas exactly the size of the shared window's visible frame (DWM's, as a browser captures it), with
  the surface it says it is. The extension's shape check then does its real work against REAPER's or the plug-in's window.
- **James's OK (Q3).** Input goes only into the test song "LV Checks", and only while nobody else uses the desktop. Before every phase that
  moves the desktop's pointer or injects input, `gate()` waits for 5 minutes with no input except the set's own (GetLastInputInfo, minus the
  set's own injection times). It also waits while the mouse is on another computer through Synergy (SynergyDesk in front), because input
  injected then could go to that computer. After 30 minutes of waiting it stops the set.
- **Raising REAPER.** Hermes covers REAPER's whole screen on the desktop. Injected input only lands on REAPER's own windows, so for
  injecting phases REAPER's window is raised (topmost, then not topmost, without taking focus). The window that was in front is raised
  again afterwards.

## Results (2026-11-30, 0.67.5 / extension 1.0.46)

James used the desktop the whole time (Hermes, YouTube Studio, Claude; input every few seconds). The first injecting phase waited the full
30 minutes, 09:57-10:27, and the set stopped as his OK says. Everything before the first gate of each scenario then ran with
`L6_NO_INJECT=1`. **No product failure was found, and no code changed.** The input half of items 2-7 is still to run.

| Item | What | Result |
|---|---|---|
| 1 | `StudioSync_RemoteControlStatus()` before any share | **pass** on both: `{"sys":true,"area":false,...}` |
| 2 | the arrow | **part**: a window share of REAPER's frame (0,0 1920x1032) matches in the extension (`area`, `can` true, the pointer read in it). The arrow moving and hiding needs the desktop's pointer moved: **not run** (James active) |
| 3 | Ask, Allow (page and strip), click, fader, wheel, keys | **not run** (injects input) |
| 4 | the eight take-back paths, with a held key | **not run** (injects input) |
| 5 | a window over REAPER, REAPER's dialog, Alt+Tab/Esc/F4 | **not run** (injects input) |
| 6 | a non-REAPER window; the whole screen | **part pass**: a non-REAPER window (820x610) gives no area, no pointer and a greyed Ask for control. The whole screen gives an area but `can` false and a greyed Ask. The arrow on the whole screen needs the pointer moved: not run |
| 7 | Show its window via Try, controlled | **part pass**: the laptop tried the desktop's `JS: BandSync live mix` and its Try tab's Show its window reached the desktop ("James-Laptop asks to see your bandsync live mix window ..."). Show it floated the plug-in (491x268) and the laptop watched at once, with no Watch to press. The desktop's bar named the window, and the extension matched the plug-in's window (`area`, `can` true). Moving a slider from the laptop: not run. No hop track or floating window was left after |
| 8 | pop-out, full screen there, back | **pass**: Pop out opened `?pop=share`. The tile and all its tools moved there (Ask for control, Full screen, ...) and left the main page. Full screen filled the pop-out with the tile. Closing it brought the share back, still live |
| 9 | mixed monitor scaling | **couldn't automate**: the desktop's three monitors are all 96 dpi (100 %). A 150 % monitor needs Windows' display scaling changed, a system setting |
| 10 | the Mac | skipped (Windows-only testing) |

Findings 2 and 4 are items 2-8 (cursor, Ask for control, pop-out, full screen; control of a plug-in's window): covered as far as the table
says.

## To finish

Run `python tools/live/live.py run l6 --on d,l` when James is away from the desktop. With his mouse on the desktop's own screens
(not on the laptop through Synergy), each injecting scenario starts after 5 idle minutes. s4 takes about 10 minutes, because one path
waits out the 3-minute idle. The injecting halves of s2-s7 have run only up to their gates, so a harness bug there is possible. The likely
spots are `geo()` finding the TCP name, volume and FX parts by `GetThingFromPoint` in the desktop's layout, the inline rename that starts
from a double-click, and the JSFX slider search in s7.

Notes for that run:
- REAPER is raised above Hermes for injecting phases. The window in front before is raised again afterwards, but REAPER keeps keyboard
  focus: a background process can't hand focus back.
- s4's own-mouse and Ctrl+Alt+Esc paths send untagged input from the runner (Python, not elevated). If REAPER runs elevated, Windows may
  not pass those to its low-level hook (UIPI); a failure there would read "control back" timing out.
- s5 puts a small topmost window (a red "l6 cover" label, 160x60) over REAPER for a few seconds, and sends Alt+F4 from the laptop. If the
  refusal ever failed, REAPER's save prompt would come up; cancel it, and never save.

## Review-later notes

None new beyond rt-share's list. The run confirmed that the extension's shape check really is the only thing telling "REAPER's window" from
another window of the same size (rt-share "Not done / limits").

## Second run (orchestrator, 11:59, James's OK to run now) and fixes

`tools/live/reports/l6-20261130-115923.json`:
- **s1, s2 and s8 passed.** In s2 the arrow sat at 0.3003, 0.3997 for the pointer at 0.3, 0.4 of REAPER, and at 0.7201, 0.6003 for 0.72,
  0.6. It went off REAPER's window and hid after resting.
- **s4 passed six of its eight paths**, each with Shift held on the laptop and let go on the desktop, and a click after doing nothing:

  | Path | Took | Why |
  |---|---|---|
  | own mouse | 3.3 s | "you moved your mouse" |
  | Ctrl+Alt+Esc | 0.4 s | "you pressed Ctrl+Alt+Esc" |
  | Take back | 0.2 s | "you took control back" |
  | RemoteControlStop | 0.3 s | "you took control back" |
  | Stop controlling | 0.2 s | "you took control back" |
  | 3 minutes idle | 180.1 s | "no input from them for a while" |
- **s3 failed in the set, not the product.** This TCP layout names the track's name field `tcp.label`, not `tcp.name`, so the search found no
  name. Fixed: `tcp.label` or `tcp.name`.
- **s4's lease path and s5-s7 never started.** The gate then waited 30 minutes ("last input not ours 2 s ago"). One cause is certain. When
  the 3-minute idle ended control, the extension let go of the laptop's held Shift, a key-up it injects itself (tagged `RC_MAGIC`). The set
  hadn't injected anything for 180 s, so it counted that as James. Whether later input during the wait was his can't be told from that run.
  Fixed:
  - Every wait on the extension's status, every share stop and every page close now counts as the set's own moment, so the extension's
    let-gos at those points are ours.
  - The runner installs low-level keyboard and mouse hooks (`_win.start_watch`). Each event's tag says whose it is: `RC_MAGIC` (the
    extension, i.e. what the laptop drives) and the set's own `L6_TAG` are ours. Anything else (a hand, Synergy, RustDesk) is someone
    else's.
  - Input the hook doesn't see at all counts as someone else's unless the set had just injected. Windows keeps an elevated or Synergy-held
    window's input from a medium-integrity hook: on 11-30 the hook saw nothing while James drove the laptop through Synergy.
  - Each wait note now says what the hook saw: ours, physical, and injected by other programs.

## Third run (orchestrator, 0.67.6) and fixes

- **s4, s6 and s7 passed.**
  - s4: all eight take-back paths.
  - s6: a non-REAPER window gets no arrow and no control. The whole screen gets the arrow at 0.25, 0.251 for the pointer at a quarter
    of REAPER's screen, and no control.
  - s7 (run with a 20 s idle wait at James's word): the laptop's drag in the plug-in's own window moved a JSFX slider from 1 to 2.
- **Nothing was left behind.** Afterwards the desktop had the same four tabs as before, no `LV` test track, no open FX chain, and no
  "Add FX" or "l6 cover" window.
- `L6_IDLE_S` now sets the idle wait (default 300 s), e.g. `L6_IDLE_S=20` when James says start now.

**s3 and s5: both first tries failed on the first click into REAPER.** s3's selecting click did nothing, and so did s5's FX-button
click; both worked on the retry. In each case another program was in front, and the first injected click only brought REAPER forward.
The set's fault: `activate()` now clicks a blank TCP spot from the laptop until REAPER is in front, then clears the selection, before any
check of its own. s4 uses it too. (Product idea, not built: the extension could bring the shared window forward on Allow, so a
controller's first click counts. That's a C++ change in remotectl.cpp's grant path.)

**s3 retry: the fader drag didn't change the volume.** This layout's volume control is a 21 px knob, and the drag started at its top edge
and went diagonally. Under those conditions, the s7 slider drag working doesn't settle it. The set now drags up 60 px from the knob's
middle, then right 60 px. If neither takes, it turns the wheel over the knob and says which case it is:
- **Input reaches the knob but the drag doesn't take:** most likely REAPER's knob drag warps the cursor and reads relative motion, which
  the extension's absolute `SendInput` moves don't give. The fix would be in C++, `remotectl.cpp` `input()`: while a button is held, send
  moves as relative `MOUSEEVENTF_MOVE` deltas (target minus the last target), with Windows' pointer acceleration allowed for. Not built:
  it needs the rerun's answer first.
- **Nothing reaches the knob:** the set's point is wrong.

**s5: Escape didn't close REAPER's "Add FX to Track" window.** The set had pressed Alt+Tab, Alt+Esc and Alt+F4 first. The extension
refuses the Tab, Esc and F4 but passes each Alt down and up. Three lone Alt presses leave a window's menu bar active, and Escape then only
leaves the menu. The set now:
- presses Escape first;
- notes the window's owner chain, so a failure says whether the extension would pass keys to it at all (it passes keys only to the shared
  window and windows it owns);
- closes the chain;
- then tries the Alt combinations on REAPER's main window, and ends with an Escape to leave the menu bar.

## Fourth run (orchestrator, 0.67.7): s5 passes; s3's wheel check was wrong

- **s5 passed:** Escape into REAPER's Add FX window, and Alt+Tab, Alt+Esc and Alt+F4 doing nothing.
- **s3:** the activation click, then the selecting click, both worked, and the drag up from the knob's middle took the volume from 1.0 to
  31.623. Knob drags need no extension change.
- **s3's wheel check expected a move that couldn't happen, so the set was wrong, not the product.** On this rig plain mousewheel over the
  arrange view is "View: Scroll vertically" (reaper-kb.ini `KEY 255 248 989 0`; mouse modifiers don't touch the wheel), and LV Checks with
  the one test track fits its view. The scroll info read page 584 of max 584: nothing to scroll, so the arrange view rightly didn't move.
- **The extension's wheel path is fine.** `remotectl.cpp` `input()` moves the pointer to the point first, only if REAPER's own window is
  under it, then sends `MOUSEEVENTF_WHEEL` with `rc_wheel`: the browser's 300 px down becomes -360, three notches down, capped at 10
  notches.
- **Fix:**
  - s3 now adds 8 filler test tracks, 110 px each, under its track, and checks the view really has room to scroll before the wheel.
  - The wheel goes over the middle of the arrange view.
  - Any move counts, since a persona may map the wheel to a zoom: the vertical scroll, the time shown, or the tracks' total height.
  - The view goes back to the top before the keys step.
