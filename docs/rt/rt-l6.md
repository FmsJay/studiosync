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
