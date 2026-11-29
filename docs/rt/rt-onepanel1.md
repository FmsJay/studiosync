# rt-onepanel1: the panel's executor moved into Live sync (WP1, 2026-11-28)

WP1 of `docs/rt/rt-parity.md`. Before this, the panel's `F.page` was the only thing that carried out the radial menu's choices, the bindable
actions `Claim selected tracks`, `Keep selected tracks local` and `Local mixing` (all through `band.panel_do`), every `lib/api.lua`
request, and the web Project page's "Restore this…" (`lib/dawview.lua`), so they all needed the panel running (and opened it).

## What moved where

| Was (panel) | Now |
|---|---|
| `F.page`'s "panel do" / `api.take_request` handler (every verb) | `lib/paneldo.lua` `paneldo.run`, called by Live sync's tab in front each tick (`paneldo.tick`, one line in `StudioSync - Live sync.lua` beside `webui.tick`) |
| `claim()`, `part_name()`, `describe()`, `ui.keep_local()`, `ui.set_local_mix()` | `paneldo.claim`, `paneldo.part_name`, `paneldo.describe`, `paneldo.keep_local`, `paneldo.set_local_mix`; the panel's own buttons call them |
| `same_room_on`, `set_same_room`, `ui.rt_kind`, `ui.set_rt_kind`, `ui.rt_switch`, `sb_link` | new `lib/rtmode.lua` (`rt.same_room_on`, `rt.set_same_room`, `rt.kind`, `rt.set_kind`, `rt.switch`, `rt.sb_link`), set up with getters like the page modules; the panel's `ui.*` wrappers keep its "pick a way" state. Live sync sets up `rtmode` and `page_play` (for Time-sync) with its own getters |
| The panel's no-project page dropping a script's request | `paneldo.unhomed`, from Autostart's 2 s loop (one line) |
| `band.panel_do` opened the panel | it writes "panel do" and starts this tab's Live sync if it isn't running (only for a studio tab); `api.request` the same |

Verbs that show a page open the **web view** at it: `chat` → Chat, `history` → History > Changes, `restore <file>` (the web Project page's
Restore this…) → History > Versions, through the existing nav path (`webenv.nav_request(page, sub, wake)` + `StudioSync_WebUIDock(1)`);
no new open-at-page code was needed. Where the docked view can't open (older extension, no WebView2/WebKitGTK: the dock returns -1), it
falls back to today's behaviour through `band.panel_show`: ExtState **"panel show"**, which opens the panel (or unfolds it) on Chat or Restore.
That key, and the panel's own "See what changed" (which wrote "panel do" before), is all the panel reads now, so a request is never done
twice with the panel open.

Checks kept exactly: claim's Admins-only refusal for a non-admin (from `sync.authority`'s mode, as the panel's `who.mode`), "select the
tracks first", the API's verb list and refusal of anything else, the one-line 500-character chat, Local mixing off's whose-mix menu, Undo /
Redo's ask, Take control's own script with its boxes, only the tab in front taking a request, a request with no studio project in front
dropped and said.

Small edits in shared files: `StudioSync - Live sync.lua` (+1 line), `StudioSync - Autostart.lua` (+1 line), `lib/band.lua` (`panel_do`,
new `panel_show`), `lib/api.lua` (`request`, comments), `lib/dawview.lua` (the restore line's words), the three action scripts' and the
radial menu's header comments, `tests/test_0_60_rt_dawview.lua` and `tests/test_0_60_rt_sonox.lua` (they read the moved text where it is now).
Not touched: Autostart's panel opening (WP10/11), the panel itself beyond the moved code, `lib/webui.lua`, `lib/webui/index.html`.

## Tests

- `tests/test_0_61_rt_requests.lua`: every verb run by Live sync's tick with no panel (undo, redo, realtime on/off through the real
  `lib/rtmode.lua`, timesync on/off/flip, chat page and message, history, restore, hold, localmix on / off dismissed / off with the studio's
  mix, claim, keeplocal, takecontrol, API requests both through `api.request` and written straight to ExtState); pages in the web view and the
  panel fallback (no dock, dock failing, panel already running); once only (a tab behind doesn't take it, the front tab clears it, the panel's
  source no longer reads "panel do" or the API); refusals (Admins only, nothing selected, chat cut, unknown verb, no studio project in front,
  Live sync started only for a studio tab without one).
- `python tests/run.py --no-luals`: fails 0. `tools/free_names.py` ok.

## Live check (James)

```bash
python tools/live/live.py run onepanel1 --on l          # or --on d,l: the laptop does it
```

`tools/live/sets/onepanel1.py`, 7 scenarios, each with the panel closed first and checked still closed (and nothing left waiting) after:
op1 the Claim action (claims file read back), op2 Keep local twice (the track's `band_local` flag kept, then cleared), op3 the Local mixing
action (on, read back; put off again as the web page does), op4 the radial's Chat and Restore… (web nav page/sub, docked view open), op5 the
radial's Real time on and off (In time read back; skipped without the studio's own live audio), op6 API requests (claim, localmix, a chat
message read back then deleted, hold, an unknown verb in the log, history in the web view), op7 the web Project page's Restore this…
(History > Versions; nothing restored).

## Untested / left

- Not live-checked (they always ask in a modal box, which would hold the REAPER under test): Undo, Redo, Take control, Local mixing off,
  Time-sync's ReaNINJAM connect, the claim refusals' boxes. Covered offline only.
- Restore this… opens History > Versions, not that version's row: the version is named in the log line. Opening the exact row needs a
  `version` field on the nav topic and `history.js` reading it (not done: `history.js` is shared and the task said smallest path).
- The panel's Restore list no longer refreshes at once after an Undo from the radial menu (`restore.refresh_soon` was panel-only); it
  refreshes on its own pass.
- Modal asks (Undo's, Local mixing off's menu, Take control's boxes, claim refusals) now run inside Live sync's tick, so the tab's sync
  pauses while one is up, as all of REAPER does for a modal box.
- A request made while the studio tab's Live sync can't run (another REAPER syncs the song, it failed to start) waits until a Live sync
  for the tab in front runs; with no studio tab in front Autostart drops a script's request within 2 s.

## Review later (security)

- `api.request` verbs now run from Live sync's tick on any computer where a local script writes the ExtState: same trust as before (a local
  script could already run the panel's code). The chat limit and the Admins-only claim refusal are unchanged.
- `restore <file>` comes only from `dawview.action`, which checks the file is one of the song's versions; on the web path the file isn't
  used at all, on the panel path `page_restore.open_version` only marks the row.
