# rt-native: the native shrink (WP8, 2026-11-29)

WP8 of `docs/rt/rt-parity.md`: what has to stay native (REAPER's keys and toolbars, no extension) without ReaImGui. Decisions D6 (the radial
menu becomes REAPER's own menu) and D8 (no window menu for the floating web view: nothing built).

## What changed

| Piece | Now |
|---|---|
| `StudioSync - Radial menu.lua` | REAPER's own menu at the mouse (`band.pick`, which is `gfx.showmenu`), no ReaImGui. Same items, same order, same moves as the wheel: a greyed title naming the song; Undo, Redo, Restore… (History), Real time mode, Chat through `band.panel_do` (Live sync's `lib/paneldo.lua`, rt-onepanel1: Restore… and Chat open the web view on History > Changes and Chat); Take control runs its script here as the wheel did; Ping here puts the marker. Switches show as menu ticks: Real time mode ticked while on, "You're driving" ticked and greyed (as the wheel greyed its slice). The wheel's one-line descriptions are folded into the item labels. |
| new `StudioSync - Open page.lua` | A menu of StudioSync's pages at the mouse (Studio, Session, Project, Project > Mixer, Chat, History, History > Versions, Plug-ins, AI, Health, Settings); the one clicked opens in the docked web view (`webui.start` + `webenv.nav_request(page, sub, true)` + `StudioSync_WebUIDock(1)`, the path rt-onepanel1 uses). Where the docked view can't open (no WebView2 / WebKitGTK, server not up) it says the dock's own reason and offers the same page in the browser (`http://127.0.0.1:<port>/#page/sub`). With no extension it shows Autostart's box words. In the Actions list by default (`band.SHOWN["Open page"]`), for a key or toolbar button. One script with a menu rather than one per page: one Actions entry, and the menu stays at the mouse like the radial. |
| `StudioSync - Autostart.lua` | New: when StudioSync's extension isn't loaded, or is older than `tools.EXT_WANT`, one `reaper.MB` per REAPER start (not on an update's reload, not in the hidden renderer, only while nothing plays), words from `compat.ext_box`: what's wrong, what it means for a musician, and what to do (quit and restart REAPER; then the installer or ReaPack Synchronize; Windows antivirus / Mac Safari-quarantine hints). The first line also goes to the log. There was no such box before (rt-parity section 3 asked for it). |
| `lib/compat.lua` | `compat.ext_box(loaded, have, want, os)`: the box's words, pure. |
| `lib/band.lua` | `band.SHOWN` gains "Open page" (one line + comment). |
| `extension/webui_dock.cpp` | Error strings only, reworded for a musician ("StudioSync's window …", what to do: restart REAPER, install the WebView2 Runtime with its full link, install/update WebKitGTK). The "not running yet" one no longer says to open the panel. No behaviour change; `fail()`'s 160-byte buffer still fits the longest (115). `webui_dock_mac.mm` not touched. |

Nothing added to `lib/files.txt`: `tools/make_index.py` lists every top-level `StudioSync - *.lua` in `files.txt` and `index.xml` (as a
ReaPack `main` action), so Open page ships at the next release, and Autostart's `band.sync_actions` registers it on each computer.

## Checks

- `tests/test_0_60_rt_native.lua`: each radial item (0-8) runs its verb (and only it); ticks and greys; no studio project: said, no menu;
  each Open page item writes the nav the web view takes (page, sub, wake) and opens the dock; nothing picked: nothing; dock fails: the
  reason + browser offer, Yes opens `#chat`, No nothing; no extension: the box words; ReaImGui unreachable (any `ImGui*` lookup on the
  `reaper` stub throws; `band.imgui` throws) and absent from both sources; `compat.ext_box` missing / Mac / Linux / too old / current /
  newer; Autostart calls it once per start, after the renderer check, only while nothing plays.
- `python tests/run.py --no-luals`: see the report.
- Native: `extension\build_windows.cmd` builds; `tests\build_webui_dock_test.cmd` all ok.

## Live check (James)

```bash
python tools/live/live.py run native8 --on l
```

`tools/live/sets/native8.py` runs the real scripts in the hook's Lua with `gfx.showmenu` answering an item (no real menu: it would block
REAPER) and fromfolder's hand-over held off for that call. nv1 Open page Chat then History > Versions (nav + docked read back), nv2 the
radial's verbs are all handled by `lib/paneldo.lua`, its menu names the song, its Chat item opens the web view on Chat, nv3 no extension box
on a computer with a current extension. Needs the release that ships Open page.

## Untested / left

- Never shown a real `gfx.showmenu` in REAPER (blocking). The `!#` (ticked and greyed) prefix order is what REAPER documents as flags at
  the item's start; check once by eye on each OS: the radial while driving, and that the title row can't be clicked.
- Autostart's box is modal at REAPER's start. On a computer where the extension really is missing or old it appears once per start and
  holds REAPER until OK (live sets on such a computer would wait on it); nv3 checks the test computers wouldn't show it.
- The "too old" case also shows on the first start after an update whose extension the computer couldn't put in (fromfolder already logs
  why). If that proves noisy, limit the box to "not loaded".
- `webui_dock_mac.mm`'s strings weren't in scope.
- Restore… opens History > Changes, as before (rt-onepanel1 notes the exact-row follow-up).

## Review later (security)

- Open page writes the same local `web nav` ExtState as the radial and rt-ui1's Open in REAPER; the page route is checked by
  `webenv.route` (nine pages, short alphabetic sub). The browser fallback opens only `127.0.0.1` with this computer's port.
