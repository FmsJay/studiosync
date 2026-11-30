# rt-wp11: the panel, ReaImGui, SonoBus and NINJAM are gone (WP11, 2026-11-29)

WP11 of `docs/rt/rt-parity.md`, done now on James's word (D3's grace period skipped). The web view docked in REAPER is StudioSync's only UI.
Then, on James's answer to Q1, the SonoBus and NINJAM code went too, not only their UI. Committed on `realtime` in three parts, not pushed:

| Commit | What |
|---|---|
| `0274179` | Part 1: the panel and its four UI page modules go; the Classic panel bits (WP10's leftovers); the extension's menu; Draw and Prepare without the panel |
| `96b85b5` | Part 2: every ReaImGui function in lib, three panel-only modules, the installers' ReaImGui, the ReaImGui gate in `tools/compile_check.py` |
| part 3 (this doc) | SonoBus, NINJAM, Time-sync and the producer's seat (see the table below) |

EXT_VERSION / `tools.EXT_WANT` are not bumped (its history comment still says 1.0.42's Classic panel action). `lib/files.txt` is behind the code
until `tools/make_index.py` runs at release (files_check notes it). The DLL was rebuilt, never committed.

## Part 1: the panel

**Deleted:** `StudioSync - Prepare session.lua`, `lib/page_groups.lua`, `lib/page_rooms.lua`, `lib/page_play.lua`, `lib/page_hear.lua`; the panel's
3626 lines (`StudioSync - Panel.lua` is now a stub, below).

**Moved before deleting** (the models something else calls):
- `page_play`'s Time-sync connect went to `lib/timesync.lua` (part 3 then deleted Time-sync altogether).
- `page_hear.their_time_on / set_their_time` went to `lib/rtmode.lua` (part 3 kept only the built-in Their time).
- `page_groups.checklist_steps` was already `weblobby.checklist_steps`; `tests/test_checklist.lua` reads that now.

**The Classic panel bits** (rt-ui11's "What's left"):
- Autostart's panel branches (installer restart, sync problem, `panel reopen`, a session opening) open only the web view now.
- Gone: `uiopen.which` and `uiopen.panel`; Settings' rows `ui_web`, Open the Classic panel, Show advanced controls and Show the Play/Jam tab;
  Open page's Classic panel item (Open page has 11 pages + its title).
- An old `ui = panel` means the web view: the new extension never reads `ui`, and Autostart deletes it once (below).

**The extension** (`extension/reaper_menu.cpp`, `webui_dock.{cpp,h}`):
- No panel SCRIPT and no "StudioSync: Classic panel" action or menu item.
- The StudioSync action (toolbar button, Extensions and View menus) always opens the web view (`webui_dock_button`). Its toggle is the web
  view's (`webui_dock_lit`).
- `webui_dock_is_ui()` is gone.
- ReaPersona's build (`-DREAPERSONA`) keeps its script lookup.
- Built: `extension\build_windows.cmd` and `build_windows.cmd reapersona` both clean. `tests\build_webui_dock_test.cmd`: all ok.

**No panel to fall back to:**
- `webenv.open(cfg, page, sub)` is shared by Open page, the Panel stub, Publish session and the radial menu's Chat / History / Restore
  (`paneldo.show`). It opens the web view at a page. Without the extension's web view it shows `compat.ext_box`'s words. Where the window
  can't open (no WebView2 or WebKitGTK), it says why and offers the page in the browser.
- `band.panel_show` and `band.SHOWN.Panel` went.
- The ExtState `panel do` keeps its name: it's the radial menu's and the actions' request to Live sync (`lib/paneldo.lua`), not the panel's.

**Draw without the panel:** the web Chat page has **Draw in REAPER**, shown on this computer only. Its `{ draw = true }` goes through
`page_chat.web_action`, refused unless `StudioSync_WebUIPollHere() == 1`. It sets `draw on` and starts `StudioSync - Draw.lua`, as the
panel's button did. `{ draw = false }` clears it. Draw's own bar (Done, Esc) still stops it. Live sync still starts the overlay for others'
drawings. Draw.lua is unchanged.

**Prepare without the script:**
- Share (Publish session) on an unprepared project opens Health > Prepare this project in the web view and says so in the log.
- Prepare's Continue, or a scan with nothing to do, marks the project prepared (`prepared <proj>`), so Share goes on the next time.

**ExtState left by the panel:**
- Autostart deletes these once, persisted: `panel minimized`, `panel behind`, `theme`, `keyboard nav`, `banner`, `who hide away`, `box told`,
  `show advanced`, `show play`, `ui`.
- The rest are harmless:
  - `panel alive`, `panel page`, `setup tab`, `panel start small` and `panel reopen` are non-persistent, and nothing reads them.
  - `open panel at start` is still the installer's key; it opens the web view on Studio.
  - `panel for <tab>` is Autostart's once-per-opening mark (the name is kept).
- Readers fixed:
  - `sync.put_back` and `undo.say` show their tooltip by the mouse always: there's no panel to show it.
  - `calibrate`'s Measure opens Settings > Advanced in the web view.
  - `page_restore`'s `panel page` write is gone.

**Words:** `live.PLACES` now names web view places (Health > Checks, Settings > Advanced > Tailscale, …). `sync_off` names the Live sync action.
The pages' "Classic panel" strings went (`ai.js`, `chat.js`, `daw.js` (2 strings), `home.js`), and `tabs.js`'s COMING map is empty: every page
is built.

### The Panel stub (recommended, and built)

`StudioSync - Panel.lua` is 10 lines: fromfolder's hand-over, then `webenv.open(cfg, "session")` with a studio project in front, else
`"studio"`. **Keep it.** A computer upgrading from a panel build may have:
- a key, a custom toolbar button or a menu item bound to "Script: StudioSync - Panel.lua";
- REAPER's own startup, or an old `__startup.lua` line.

Without the file, each of those gives "script not found". With the stub, they open StudioSync's window.
- The stub isn't in `band.SHOWN`, so the Actions list keeps it only where a key, toolbar or menu runs it (`band.sync_actions`' `used` rule).
- With an old 1.0.42 extension and `ui = panel`, the toolbar runs the stub, which opens the web view directly (`StudioSync_WebUIDock`, never
  the toolbar action): no loop.
- Drop it a few releases from now, once nobody's bindings name it.

## Part 2: ReaImGui

Every ImGui function the parity table lists went, plus the rest the grep found. That includes the ImGui halves of `page_chat`, `page_restore`,
`page_health` and `page_plugins`, `chooser`'s window (REAPER's plain menu stays), `colours`' editor, `tools`' toasts, bars and invite popups,
and `liveaudio`'s bar, picker and call card.

**Deleted modules:** `lib/theme.lua`, `lib/callwin.lua`, `lib/smooth.lua` (nothing else used them).

**Kept:** every model a web*.lua, Live sync or Autostart calls. Examples:
- `page_chat.web_action/read/post/unread/mark/resolve/go`
- `page_restore.init/plan_for/open_at/R.test`
- `page_health.maint_rows/web_act/web_button`
- `page_plugins.used/translations/apply_here`
- `leave.model/start/press/tick/buttons`
- `claimask.web_action`, `hoptry.web_action`, `webcall.la_press`
- `fxpick.list`, `pack.get`
- `tools.guest_invite/let_in/toast_words`

`band.copy(text)` uses SWS only, and logs when SWS is missing. `compat`'s ReaImGui Health row and its `reaper_imgui` family went.

**The gate:** `tools/compile_check.py` (a fatal step of `tests/run.py`) now also fails when any `.lua` the release ships (`StudioSync - *.lua`,
`lib/*.lua`) has `ImGui_`, `require "imgui"` or `band.imgui`. `tests/test_0_60_rt_wp11.lua` section 5 checks each file that used to draw
with ImGui, that the three modules are gone, and that the gate is there.

**Installers** (`install_windows.ps1`, `install_mac.sh`, `install_linux.sh`, `studiosync_setup.lua`, `SKILL.md`):
- ReaImGui and its `imgui.lua` shim are no longer installed. js_ReaScriptAPI and SWS stay (Draw uses js_).
- The setup's last step opens StudioSync's window through `_STUDIOSYNC_OPEN`.
- The setup no longer writes `show advanced`.
- `index.xml` has no dependency entries (ReaPack's index doesn't carry them here), so there was nothing to drop there or in
  `tools/make_index.py`.

## Part 3: SonoBus and NINJAM (James, Q1)

| Gone | Notes |
|---|---|
| `lib/sonobus.lua`, `lib/guest.lua`, `lib/producer.lua`, `lib/stamp.lua`, `lib/latency.lua`, `lib/timesync.lua`, `StudioSync - Measure guest delay.lua` | No stub for Measure guest delay: it only measured a SonoBus guest |
| `lib/ninjam/` (the server and relay builds, `bandsync.cfg`), `tools/ninjam-relay`, `tools/ninjam-server`, their CI jobs | `make_index.py`, `sign_release.py` and `fromfolder.lua` no longer ship or check them |
| `live.lua`'s ReaNINJAM and SonoBus code (906 to 230 lines) | It keeps PLACES, MODE_INFO, DRIVING, `builtin_audio`, `armed`, live MIDI's helpers, and `is_live_fx` (it names the old plug-ins so mixlayer, rooms and sessionfile still strip them) |
| `hear.lua` except Their time's delay | It keeps the delay JSFX, `mix`, `delay` and `set_delay`, which built-in Their time uses |
| `rtmode`'s SonoBus ways (My time, SonoBus's Their time), `same_room`, `sb_link`, Time-sync | Its ways are Their time (built in) and In time |
| `setup.sonobus`, and `setup.check` / `setup.all`'s SonoBus and NINJAM parts (`play_along`) | |
| `services`' NINJAM server, relay and firewall; `groups.sonobus_server` and `server_ok` | |
| Live sync's ReaNINJAM clips, the producer's cues and duck, the status fields `listen/produce*/stamping/measure/lets/call/rt` | An older client's producer cue is marked fired and ignored |
| Health's SonoBus row and Time-sync words; Prepare's Add SonoBus row; Play page's SonoBus lines (the badge reads "in time") | |
| The installers' SonoBus install and the Windows NINJAM firewall step | Tailscale stays |

**What live audio still uses:**
- `groups.sonobus_secret(root)` and `groups.new_sonobus_secret`, unchanged: band.json's `sonobus` field, so an old studio's value still
  works.
- The secret feeds `liveaudio.lua`, `direct.lua`, `nat.lua`, `hops.lua`, `webui.lua` and `signed.lua`. `removal.lua` renews it.
- Built-in Their time uses `hear.mix`, `set_delay` and `delay`.
- In time (`streams.lua`), Jam (`jam.lua`) and the hub (`hub.lua`) never used the NINJAM code.

**Old settings load, ignored:**
- A ProjExtState `live_mode` is never read.
- `rt`, `call`, `rt talk only` and `hear their time` are cleared when a project opens.
- An "rt kind" or "rt kind last" of `my` or `timesync` goes to In time.
- band.json's `sonobus_server` is ignored.
- The ExtStates `rt buffer`, `rt quality`, `ninjam *` and `live audio duck play` are never read.
- The "timesync" verb (radial menu, API, an old key) only logs that Time-sync was removed.
- An old project's SonoBus or ReaNINJAM on the master or a StudioSync helper track is taken out when the project opens (`live.all_off`).
- `tests/test_0_60_rt_wp11.lua` section 6 checks these.

## Tests

`python tests/run.py --no-luals`: **fails 0** before each of the three commits (part 3: run on the final working tree; `test_0_60_rt_bigproj` flaked once in the fork's run and passed alone).

**Updated** to test the model they were testing:
- Part 1: `answers_skip`, `chathist`, `edits`, `fix7_join`, `follow2`, `native`, `p7`, `play2`, `prune`, `settings2`, `sonox`, `ui10b`,
  `ui11` (rewritten for web only), `wp79`, `0_61_rt_requests`, `test_actions`, `test_checklist`, `test_timesync`.
- Part 2: `0_59_48_ui`, `0_59_49_ui`, `borrow`, `calibrate`, `cloudmodes2`, `draw`, `notes`, `play2`, `prune`, `settings2`, `setup_mic`,
  `share`, `sonox`, `webpages`, `test_review99`, `test_services`, `tests/reaper/rt_prefs.lua` (step 9 is words only).
- Part 3: `0_59_32`, `follow2`, `native`, `p12`, `play2`, `prune`, `sonox`, `ui4`, `webpages`, `wp79`, `0_61_rt_requests`, `test_actions`,
  `test_extras`, `test_live`, `test_producer` (now `together.plan` only), `test_review96/98/99/100`, `test_trusted`, `tests/reaper/extras.lua`,
  `tests/reaper/control_parts.lua`, `rt_play2_browser.mjs`, `rt_ui4_browser.mjs`.

**New:** `tests/test_0_60_rt_wp11.lua`. It covers:
- the Panel stub (Session, Studio, no extension);
- Draw from the web Chat page (refused from another device);
- Share and Prepare;
- what's gone and what moved;
- no ReaImGui;
- SonoBus and NINJAM gone, the secret kept, and old settings loading.

**Deleted:** everything each one covered is gone.

| Test | What it covered |
|---|---|
| `tests/test_0_60_rt_setup_studios.lua` | The panel's Studios and Projects pages on a stand-in ImGui |
| `tests/test_smooth.lua` | The panel's ImGui scrolling |
| `tests/reaper/page_modules.lua` | The panel's page modules drawn in REAPER |
| `tests/test_callsplit.lua`, `tests/test_guest.lua`, `tests/test_sonobus.lua`, `tests/test_timesync.lua` | SonoBus, the guest and Time-sync |
| `tests/reaper/call_split.lua`, `tests/reaper/hear_mix.lua`, `tests/reaper/stamp_chain.lua` | The same, in REAPER. `hear_mix` also rendered Their time's delay; that REAPER check isn't replaced yet |

**Browser suite:** all 20 `tests/rt_*_browser.mjs` passed on the part 3 working tree, `rt_p14` included.

## Live check (James)

```bash
python tools/live/live.py run wp11 --on d,l,x
```

`tools/live/sets/wp11.py` uses the "WC Checks" song. Each scenario skips on a StudioSync from before WP11.

| Key | Checks |
|---|---|
| w1 | **No ReaImGui from StudioSync.** No `.lua` in the folder REAPER runs StudioSync from mentions `ImGui_`. No ReaImGui window appears (a window whose class names imgui, counted against what was there before) while a session opening is simulated and through a minute of Live sync. The simulated opening clears Autostart's `panel for` mark, so Autostart opens the web view. The Panel stub, Open page and the radial menu run in the hook's Lua with every `reaper.ImGui_*` wrapped, and call none of them. |
| w2 | **Every web page still loads.** Each tab and sub-tab the page lists as here is shown in turn (headless Chrome, fake devices), with no page error, no console error and no "Coming here soon" placeholder. |
| w3 | **The old Panel action opens the web view.** With the window closed, running "StudioSync - Panel.lua" opens it on Session. With an old `ui = panel` set, the toolbar's `_STUDIOSYNC_OPEN` opens the web view too. The window's state and `ui` are put back. |

Notes on w1:
- Each ReaScript has its own Lua state, so wrapping `reaper.ImGui_CreateContext` in the hook can't see Live sync's or Autostart's calls. w1
  uses three things instead: the files on disk, ReaImGui's windows (js_ReaScriptAPI listing), and the wrapper around the three scripts the
  hook can run itself.
- js_ reports class names only partly on macOS and Linux. Where the listing isn't there, the window part is skipped and noted.

Older sets:
- `ui11` ui2 and ui3 now skip (no Classic panel). `native8` nv1 expects 12 Open page items.
- `lkrt` and `onepanel1` mention removed things only in skip messages.

## Untested / left

- **Never in REAPER:**
  - the stub on an upgraded computer's real key binding;
  - Draw in REAPER from the Chat page;
  - Share on an unprepared project opening Health > Prepare;
  - `live.all_off` taking an old SonoBus or ReaNINJAM off an old project at open (it changes those projects: master and helper tracks only);
  - the simplified Their time delay JSFX.
- **Kept but nothing calls them now** (follow-ups, not removed):
  - `liveaudio.echo` (no web warning yet);
  - colours' Colour the project models (`set_named`, `auto`, `put_back_all`, …);
  - `joins.list` was removed (only the panel used it).
- **The try and share asks:** Live sync still writes them, and any local script can answer, but nothing on this computer reads them now.
  The page's own answers are unchanged.
- **Not changed:**
  - **Tailscale policy:** `services.lua` (lines 1112, 1158 and 1421) still opens port 2049 ("jams (NINJAM)") to guests. Dropping it rewrites
    a security policy, so it's a follow-up.
  - `extension/direct.cpp:8` names the deleted `njrelay.c` in a comment.
  - `README.md` still describes the panel, SonoBus and Time-sync.
  - `lib/mirror.lua` (another agent's) still filters ReaNINJAM and SonoBus off the master (harmless: it keeps old leftovers local).
- **Release steps (coordinator):** EXT_VERSION and `tools.EXT_WANT`, `tools/make_index.py` (files.txt, index.xml), and the Mac and Linux
  builds of the extension.

## Review later (security)

- The Chat page's `draw` action starts a script on this computer: this-computer-only (`StudioSync_WebUIPollHere`), as Note at cursor is.
- `webenv.open` opens only the local web view, or `127.0.0.1` with this computer's port in the browser (Open page's own path).
- Removing SonoBus took no check away. The secret's derivation and every live audio check are unchanged.
- An older client's producer cue is now dropped, not acted on: less reach, not more.
- Port 2049 for guests in the Tailscale policy (above) is a review item.
