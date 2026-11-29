# Drawing over REAPER's arrange view without ReaImGui (rt-draw3, 2026-11-29)

`docs/rt/rt-parity.md` decision D1, James's answer: keep drawing on REAPER's own arrange window ("feels good to draw on REAPER, especially
with the web view docked"), rebuilt without ReaImGui so WP11 can drop the dependency. **Tested offline only** (a Lua test against a stand-in
REAPER and stand-in js_ReaScriptAPI); **not run in REAPER yet.** The live set `tools/live/sets/draw3.py` is written for that, not run.

## Route: js_ReaScriptAPI's LICE compositing
`StudioSync - Draw.lua` now draws into LICE bitmaps that `JS_Composite` blits over REAPER's arrange view (child 1000, "trackview") each time
REAPER paints it. Why this route:
- js_ReaScriptAPI is already required (the old overlay used it for the mouse), so nothing new to install; ReaImGui is no longer needed by Draw.
- The drawings are part of REAPER's own window: they move, dock and hide with it, never sit over another app, and need no window of ours
  (the old ImGui overlay was a borderless window placed over the arrange view, made TopMost while drawing).
- Clicks pass straight to REAPER when not drawing (nothing is over the arrange view to catch them); the mouse wheel always reaches REAPER.

### How it works
- **Two bitmaps, client-sized, unstretched** (so a small repaint, the play cursor's, blits only its part): `base` holds everyone's drawings
  and the toolbar; `top` holds the stroke being drawn, so dragging redraws one stroke, not the room. Each is linked to the window only while
  it has something to show: an empty room, or another project tab, costs REAPER's paints nothing.
- **Redraw only on change.** Each pass builds a key from the view (client size, `GetSet_ArrangeView2`, each shown track's oid/`I_TCPY`/
  `I_TCPH`/`I_WNDH`), the room's drawing ids, "show only", and the toolbar's choices; the bitmap is redrawn only when it differs. A redraw of
  `base` waits twice the last one's cost (at most 0.5 s), so zooming over a crowded room uses at most a third of the thread and catches up when
  the zoom stops. Points under 2 px apart are skipped and segments wholly off screen aren't drawn.
- **Colours are written pre-multiplied** (the blit expects it: js_ReaScriptAPI's JS_Composite notes say GDI blitting doesn't multiply on
  Windows), every shape in COPY mode. So a see-through Highlighter crossing itself stays one strength (the ImGui overlay had seams).
- **Shapes:** a line `w` wide is two `JS_LICE_FillTriangle`s plus a round end (`JS_LICE_FillCircle`); Box, Circle (32 segments), Arrow (with a
  filled head), Pen, Highlighter (3x wide, alpha 0x55), Text (a GDI Arial font turned into a LICE font, on a dark backing so it has alpha and
  reads over any item). LICE can't measure a GDI font's text, so a word's width is estimated (0.55 x its size per character): the Eraser's
  rectangle for text and the toolbar's button widths use that estimate.
- **Input while drawing:** the arrange view's `WM_LBUTTONDOWN/UP/DBLCLK` and `WM_MOUSEMOVE` are intercepted (blocked) as before; the button
  comes from `JS_Mouse_GetState`, and a press quicker than a pass from `JS_WindowMessage_Peek("WM_LBUTTONDOWN")` (its time and client x/y).
  Positions are client pixels from `JS_Window_ScreenToClient`, top-down on every system (no macOS flip any more). Esc is
  `JS_VKeys_GetDown` since the last pass, key 0x1B (the old fallback read byte 28, which is key 0x1C). The cursor is a crosshair over the
  tracks, an arrow over the toolbar.
- **The toolbar** is a strip drawn on `base`, at the foot of the tracks or the top (Top/Bottom), hit by the same rectangles it's drawn from:
  Pen, Highlighter, Line, Arrow, Box, Circle, Text, Eraser; six swatches and Mine; S, M, L; Done, Undo, Clear mine, Hide, Top/Bottom; the
  tool's hint. Picked over `gfx.showmenu` (needs a gfx window on some systems, and a menu per change) and over driving the overlay from the web
  view's Draw controls (those show only on the web's Project/Mixer pages, not wherever the view is docked). It works docked or undocked
  because it's on REAPER's own window.
- **Text** still asks with `GetUserInputs` and Clear mine still confirms with `MB`: both are REAPER's own, not ImGui, so they stay. The mouse
  is let go while either box is up.
- **Others' drawings:** Live sync starts the overlay as before (`band.start_draw`); its gate now asks for `JS_Composite` instead of ReaImGui.
- **Same layer, same files:** loading, saving, the Eraser, Undo and Clear mine go through `lib/webdraw.lua` exactly as before
  (`rooms/<room>/drawings/<id>.json`, the link's live messages), so the web Draw and the overlay show each other's strokes.
- **"draw state"** (ExtState, this session only): `{ at, n, shown = [{ id, x, y, k }] (first visible point, client pixels, up to 60), w, h
  (the arrange view's client size), arrange (found), rc (JS_Composite's result: 0 while nothing has been drawn), linked, top, metal, drawing, cost = { avg_ms, max_ms, passes, redraws } (the last second), injected }`. Written
  on each redraw and once a second. **"draw inject"**: a check's stroke `{ kind, pts = [[x, y]...] client pixels, color, size, text }`, mapped
  and kept exactly as the mouse's; the answer is `injected = { id }` or `{ err }`.

## Platforms (from js_ReaScriptAPI's source, `juliansader/ReaExtensions`, `js_ReaScriptAPI/Source code/js_ReaScriptAPI.cpp`, master, last changed 2022-05-01)
- `JS_Composite` (line ~3635) subclasses the window's procedure on every system: `SetWindowLongPtr(GWLP_WNDPROC)` on Windows,
  `SetWindowLong(GWL_WNDPROC)` under SWELL (`#ifndef _WIN32`, lines 7-13, covers both macOS and Linux). Its `WM_PAINT` handler (~2715-2900)
  calls REAPER's own paint, then blits each linked bitmap: `AlphaBlend(..., AC_SRC_ALPHA)` on Windows, SWELL's
  `StretchBlt(..., SRCCOPY_USEALPHACHAN)` on macOS and Linux (line 10/12). So the same code path exists on all three.
- **macOS with Metal:** the source's own comment (~line 2699): "On macOS, this may not be true if GPU acceleration is enabled in REAPER's
  Preferences -> Advanced UI/system tweaks. Some users report that the composited images are not visible at all." Changelog v1.210: "macOS:
  Compositing still doesn't work if Metal graphics is enabled"; v1.215: "If Metal graphics, JS_Composite clips to client area" (an attempted
  fix, not confirmed working). `JS_Window_EnableMetal(hwnd)` reports the mode (0 on Windows and Linux).

| System | Gets |
|---|---|
| Windows | The overlay: drawings and toolbar on REAPER's arrange view. (The source warns of flicker if a window is invalidated too often; the overlay invalidates only on change, and `JS_Composite_Delay` isn't used so REAPER's own repaints aren't slowed.) |
| Linux | The overlay (SWELL path). Not yet seen on a real Linux REAPER: LinuxBox (`--on x`) can run the live set. |
| macOS, Metal off | The overlay (SWELL path). Untested. |
| macOS, Metal on | The overlay still runs (v1.215 may show it), logs once that it may not show, and reports `metal` in "draw state". The fallback that always works is the web view's Draw on the Project page (same layer, no native drawing). Not detected visually: there's no way to read whether REAPER blitted it. |

## Cost (offline; real numbers come from live set o3)
Measured in the stand-in (Lua side; stand-in JS calls are cheap, real ones cost about a microsecond each):
- Idle (nothing changed): no JS/LICE calls; the layout read is 5 REAPER calls per shown track (~300 for 60 tracks). 0.1 ms in the stand-in.
- Dragging a pen stroke over 20 drawings: ~77 LICE calls a pass (the stroke's own bitmap only).
- Zooming every pass: 20 drawings of 100 points ~6,000 LICE calls a redraw; 200 such drawings ~55,000 (tens of ms), which the 2x-cost wait
  spreads out. Rooms that big will feel a zoom lag on the overlay, not in REAPER.
- Not measurable from Lua: REAPER's own blit of the bitmap on each of its repaints (a partial repaint blits only its part).

## Files
- `StudioSync - Draw.lua`: rewritten on JS_/LICE (no ImGui calls); same ExtState keys (`draw on`, `draw alive`, `draw quit`, `draw hidden`,
  `draw tool/size/color/bar`, `show only`) plus `draw state` and `draw inject`.
- `StudioSync - Live sync.lua` (shared, one line): the drawings gate asks for `reaper.JS_Composite` instead of `APIExists("ImGui_GetBuiltinPath")`.
- `tests/test_0_60_rt_draw3.lua` (new), `tools/live/sets/draw3.py` (new). `lib/files.txt` not touched (no file added or removed; the
  release's `tools/make_index.py` rewrites it).

## Tests
`tests/test_0_60_rt_draw3.lua` runs the real script against a stand-in REAPER/js_ReaScriptAPI that records every call and errors on any
ImGui name: the mapping (2.5 s halfway down a track and back; a zoom, a scroll, a 4x zoom-out, the tracks scrolled, a taller track; pixel ->
song -> pixel exact in four views; StudioSync's own track refused; envelope lanes at the track's foot); a draw.js add through
`webdraw.action` drawn by the overlay at the web's place and colour; an overlay Line dragged with the stand-in mouse kept in the layer's form,
sent over the link, and read back through the web topic and draw.js's anchor decoding to the same times, tracks and places; redraw only on
change (idle and a same-list re-read draw nothing; zoom, track height and resize redraw; a resize unlinks before resizing); the throttle (a
100 ms redraw holds the next back, then it catches up; fails with the throttle removed); dragging redraws only the stroke's bitmap; a quick
click on a toolbar button via the peeked message; Eraser (mine yes, Bo's no), Text, Undo; inject (kept, and refused on StudioSync's own
track); Esc gives the mouse back; another tab and an empty room unlink; Hide ends the loop; atexit frees bitmaps and fonts. Live sync's gate
and the source have no ImGui. `test_0_60_rt_draw.lua` and `test_0_60_rt_draw2.lua` (which read Draw.lua's source) pass unchanged.

## Live set `tools/live/sets/draw3.py` (for James's run; needs this build deployed)
- **o1**: a web arrow (the page's own action) shows in the overlay; its first point equals REAPER's own pixel for 2 s, a quarter down V
  (within 2 px); after a 2x zoom of REAPER's view, it moves to the new pixel; `rc` 1, linked.
- **o2**: a Line given to the overlay in client pixels (inject) is kept at 1-3 s halfway down V, shows in the web Draw's topic with its colour
  and oid, and with `--on d,l` arrives on the other computer and shows in that overlay at that REAPER's own pixel.
- **o3**: idle cost (no redraws, average under 2 ms) and the slowest pass while zooming (under 16 ms), noted.
- **o4**: drawing on holds `WM_LBUTTONDOWN`/`WM_MOUSEMOVE` on the arrange view (and not the wheel); drawing off gives them back
  (`JS_WindowMessage_ListIntercepts`, pcall-wrapped).
Every scenario puts back "draw hidden" and closes the overlay if it wasn't running, and removes its drawings' files.

## Not done / limits
- **No colour wheel** on the REAPER toolbar (swatches and Mine only); the web Draw has any colour.
- **Starting to draw without the panel:** the Chat page's Draw button still sets `draw on` and starts the script. When WP11 removes the panel,
  something else must set `draw on` (a web button calling the same two lines, or the action starting in drawing mode); not built here.
- Text widths are estimated; very long words may have a slightly short Eraser rectangle.
- The bar doesn't wrap: on an arrange view narrower than ~900 px its right end is cut off.
- Two bitmaps' order on REAPER's paint is js_ReaScriptAPI's (by pointer), so the stroke being drawn may sit under the toolbar's backing.
- macOS/Metal: see the table; not verified anywhere.
- REAPER's own blit cost per repaint isn't measured.

## Review later (security)
- `draw inject` lets any script on this computer save a drawing as this computer's user (any script can already write the file); it's
  bounded (400 points, 200 characters, `webdraw.valid`) and goes through the same save as the mouse.
- `draw state` shows drawing ids and screen positions to any script on this computer.
- Unchanged from rt-draw: link messages carry the author's name in the data; files are trusted as every shared-folder file is.

## To check in REAPER (two computers, the same song and room, this build deployed)
Run `python tools/live/live.py run draw3 --on d,l --song "WC Checks"`; then by eye: the Chat page's Draw on the desktop shows the bar at the
foot of the tracks with the web view docked and undocked; draw each tool; the laptop's overlay and both web Project pages show them; Esc and
Done stop; the wheel zooms while drawing. On the Mac: the same with REAPER's GPU/Metal option on and off, noting whether drawings show.

## Round 2 (live draw3 on 0.66.6, 2026-11-29)
- **The laptop's "overlay 0x0, JS_Composite 0, linked False"** was the state of an empty room, not a broken overlay: the overlay keeps no
  bitmap while the room has nothing to draw, and "draw state"'s `w`/`h` were the bitmap's size, so 0 x 0. The same runs show the laptop's
  overlay working (o1: the web arrow drawn within 1 px of REAPER's own pixel, linked with `rc` 1; o2: the injected Line kept). `w`/`h` are now
  the arrange view's size and `arrange` says it was found, so an empty room reads "1472x568, found, linked False". Test: the empty-room state
  in `test_0_60_rt_draw3.lua` (fails before: 0 x 0).
- draw3's start note says when there's nothing to draw yet; **o3** first gives the overlay a 40-point pen stroke across V, so its idle and
  zoom costs are measured with a drawing to redraw (the 0.66.6 run measured an empty room on the laptop: 0 drawings shown).
