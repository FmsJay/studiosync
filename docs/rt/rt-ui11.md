# rt-ui11: the switch, the web view as the default UI (WP10, 2026-11-29)

WP10 of `docs/rt/rt-parity.md` (roadmap Phase 11). The web view docked in REAPER is now StudioSync's UI by default, on new and existing
computers. The ImGui panel stays as the **Classic panel** for one release after a band test passes on the web view (decision D3), then WP11
deletes it.

## The setting

ExtState `BandSync/ui`: unset or `web` means the web view; `panel` means the Classic panel. The old default was the panel unless `ui` was
`web`. Now only an explicit `panel` keeps it.

- Settings > This computer > Window: **"StudioSync opens in this window (off: the Classic panel)"** (`ui_web`). Turning it on writes `web`
  and turning it off writes `panel`. It is read as on unless the value is `panel`.
- The same Window section has a new button, **Open the Classic panel** (`classic_panel`). It opens the panel beside the web view, as any
  computer row does from this computer only. If the panel is already running it stays open, because running it again would close it.
- With no extension web view (the extension isn't loaded or is too old, which Autostart's box already reports), the Classic panel opens, as
  `paneldo.show` falls back.

## What opens where (new `lib/uiopen.lua`)

`uiopen.which()` returns "web" or "panel". `uiopen.show(page, sub, strip)` opens StudioSync's window: it writes the nav, then calls
`StudioSync_WebUIDock(1)`, or `(2)` for the strip. It does this only where the window isn't open already, read from the window's own action
toggle (`_STUDIOSYNC_WEBUI_DOCK`), just as the panel's opens did nothing while the panel ran.

Autostart's opens, each kept as before under `ui = panel`:

| Autostart | Default (web) | `ui = panel` |
|---|---|---|
| The installer's restart (`open panel at start`) | The web view on **Studio**, full | The panel, as before |
| Something stopped syncing (`say_problem`) | The web view's **strip** on **Health** (nav without wake, `Dock(2)`). If the window is open, nothing changes: its strip says "Sync off" or "Health needs you" | The panel's tiny box, as before |
| A StudioSync session opens (once per opening) | The web view on **Session**, full (docked or floating where it was kept) | The panel, as before |
| `panel reopen` | Still the panel. Only a running Classic panel writes this key, when it's stopped while minimized. With the web default that happens only when someone opened the Classic panel themselves | The panel |

When the window can't open:
- **The server isn't up yet** (REAPER just started; the installer's restart always hits this). `uiopen.tick()`, one line in Autostart's
  2-second loop, tries again each pass for 30 s (`uiopen.WAIT`). If it still can't open, it writes a line to the log and shows no box.
- **No WebView2 or WebKitGTK.** It shows the dock's own reason and offers the same page in the browser, the same fallback as
  `StudioSync - Open page.lua` (now shared: `webenv.show` and `webenv.offer_browser`). It asks once per Autostart run and only while nothing
  plays, because the box holds every script. After that, it writes to the log.

## Extension (C++)

- `webui_dock.cpp`:
  - `webui_dock_is_ui()` is now true unless `ui` = `panel`, so the StudioSync toolbar button and the Extensions/View "StudioSync" item open
    the web view (rt-ui8's button behaviour), and the button is lit while the web view is open.
  - `StudioSync_WebUIDock(2)` is new. It opens the window as the strip, or leaves it as it is if it's already open. A docked view stays in
    its docker, because a docker has no strip.
  - The pending strip doesn't take the focus.
  - An older extension treats 2 as 1 and opens the window full.
- `reaper_menu.cpp`:
  - New action **"StudioSync: Classic panel"** (`STUDIOSYNC_CLASSIC_PANEL`). It runs the panel's script whatever `ui` is set to, and its
    tick follows the panel.
  - The action has an Extensions menu item under "StudioSync" (default menu only, as before).
  - The "isn't installed" box moved into `run_target()`, shared by both actions.
  - ReaPersona's build (`-DREAPERSONA`) has none of this.
- EXT_VERSION was not bumped.

## Naming: "Classic panel"

The panel is called the Classic panel in:
- the Settings labels (`ui_web`, Show advanced controls, Show the Play/Jam tab, and their log words)
- the Open page menu's new last item, **Classic panel**, which opens the panel (no studio settings needed)
- `ai.js` (where AI is turned on), `chat.js` (the filter's tooltip), `daw.js` (Restore this…'s tooltip and words), `home.js` (where to render
  mixes)
- `tabs.js` (the COMING placeholders, 14 strings)
- `live.PLACES.sync_off` and Autostart's "Live sync stopped" words

The shell's word map (`'the panel': 'StudioSync'`) was left as it was.

## Both at once

Nothing new is shared. The panel and the web view already read and write the same models and ExtStates. Settings' button opens the panel
beside an open web view, and Autostart doesn't open the web view on top of a running panel unless a session opens (under the default).
Live set ui3 checks that both are open with Live sync still running.

## Files

- New: `lib/uiopen.lua`, `tests/test_0_60_rt_ui11.lua`, `tools/live/sets/ui11.py`, this doc.
- Changed:
  - `StudioSync - Autostart.lua` (four blocks plus one tick line)
  - `StudioSync - Open page.lua`
  - `lib/webenv.lua` (`show`, `offer_browser`)
  - `lib/websettings.lua`, `lib/live.lua` (one string)
  - `lib/webui/{ai,chat,daw,home,tabs}.js` (strings only)
  - `extension/webui_dock.{cpp,h}`, `extension/reaper_menu.cpp`
- Tests touched: `tests/test_0_60_rt_native.lua` (Open page has 13 items), `tests/test_0_60_rt_ui10b.lua` (the new button counts as
  covered), `tools/live/sets/native8.py` (13 items).
- Shared files: `lib/webui/tabs.js` (strings in the COMING map only).
- Not touched: `lib/webui.lua`, `lib/webui/index.html`.

## Checks

- `tests/test_0_60_rt_ui11.lua` cuts Autostart's four open blocks out of the real file and runs them against a stand-in REAPER for each
  setting (none, `web`, `panel`) and with no extension. Checked:
  - which UI opens, with which page, wake, and Dock mode
  - by default no block opens the panel
  - an open window is left alone
  - with no server yet it waits, then opens, or logs after WAIT
  - with no WebView2 it gives the reason and the browser once, not while playing; Yes opens `#session`
  - the Settings row's get and set, and the Classic panel button
  - Open page's Classic panel item
  - the renamed strings
  - the C++ default, Dock 2 and the menu action (source checks)
- `python tests/run.py --no-luals`: fails 0 (files_check notes `lib/files.txt` is behind the code, which `tools/make_index.py` fixes at
  release; `lib/uiopen.lua` is new).
- Browser suite: all 19 `tests/rt_*_browser.mjs` passed, `rt_p14` included this time.
- Native: `extension\build_windows.cmd` (and `reapersona`) build clean; `tests\build_webui_dock_test.cmd` all ok.

## Live check (James)

```bash
python tools/live/live.py run ui11 --on d,l
```

Each scenario keeps the computer's `ui`, the web view's state and the panel's state, and puts them back. Opening a session is simulated by
clearing Autostart's `panel for <project> <file>` mark for the song's tab (nothing closed or reopened).
- **ui1:** the default, a session opens the web view on Session, and panel alive stays false.
- **ui2:** with `ui = panel`, the session opens the Classic panel and the web view stays closed.
- **ui3:** Settings' Open the Classic panel beside an open web view, then closed.

It needs the release that ships `lib/uiopen.lua` (otherwise it is skipped). `native8` nv1 now expects 13 Open page items.

## Untested / left

- Never seen in REAPER:
  - **Strip.** `Dock(2)` on Windows and Mac: the window opens full, then becomes the strip once the page loads (`pending`), so a brief
    flash is likely.
  - **Linux.** It has no strip (`dock_win_can` is false), so it opens full there.
- **Toolbar on existing computers.** After this release the toolbar button opens the web view on every computer that never chose. If
  someone wants the panel: Settings > Window, or the "StudioSync: Classic panel" action or menu item.
- **The radial menu.** Its Chat and History still open the web view even under `ui = panel` (`paneldo.show`, WP1). Left as it was.
- **Panel-only places.** `live.PLACES`' other entries (Settings > Health, …) still name the panel's places. They go with WP11.
- **For WP11:** delete the `else` branches in Autostart, `uiopen.panel`, the Classic panel action and menu item, Settings' button, Open
  page's item, and the `ui_web` row (or keep it as a no-op).

## Review later (security)

- No new input. `classic_panel` and `ui_web` are computer rows, set only from a page on this computer (`websettings.action`'s rule).
- `uiopen` writes the same local `web nav` ExtState as Open page, and the browser fallback opens only `127.0.0.1` with this computer's port.
- `StudioSync_WebUIDock(2)` adds no new path: it is the same window, in another shape.
