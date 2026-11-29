# Panel vs web view: parity and the road to one UI (rt-parity, 2026-11-28)

Checked against the code at `4840c03` (0.66.2), not the docs. Plan it builds on: `docs/rt/ui-web-plan.md` (its section 1 inventory and the
Phase 1-11 plan; Phases 1-10b are built, Phase 11 isn't). Status: **M** match, **P** partial (what's missing said), **X** missing on the web,
**N** stays native. Web paths: pages in `lib/webui/`, servers in `lib/`. "Panel" = `StudioSync - Panel.lua`.

**Counts** (rows below): **M 72 · P 27 · X 49 · N 13** (161 rows; N = section 1.10's native prompts and scripts). Most X rows are Settings > Studio cards, legacy SonoBus/NINJAM controls,
onboarding (Invite, Let them in) and the panel's top-of-page bars.

**The one structural finding:** the panel is not only a UI. Its `F.page` (Panel 3302-3330) is the **executor of "panel do"**: the Radial
menu, three action scripts (`Claim selected tracks`, `Keep selected tracks local`, `Local mixing` all call `band.panel_do`), every
`lib/api.lua` request (`api.request` opens the panel to run it), and the web's own Project-page "Restore this…" (`lib/dawview.lua:539`
opens the panel's Restore page) all only work while the panel runs. That moves to Live sync first (WP1), before anything is deleted.

---

## 1. Inventory

### 1.1 Window, top bar and bars

| Panel feature | Where | Web equivalent | St |
|---|---|---|---|
| Crumbs Studio / Project / Room | Panel 233 `ui.crumb`, 2951 `F.top_bar` | shell.js top bar | M |
| Sync button (Sync off / Start / Sync on, who's behind) | Panel 125 `ui.sync_button`, 608 `section_sync` | shell.js status pill; no Start button (Live sync starts itself) | P |
| Update banner + Update | Panel 639 | health.js Updates, Health dot | M |
| Undo / Redo (your last change, for everyone) | Panel 3069 `undo_redo` | none (History > Changes has per-change Undo; REAPER keys are forwarded from the docked view) | X |
| Feedback (bug / idea / request) | Panel 3144, `lib/feedback.lua:152` | health.js Send feedback, `webpages.lua` `a.feedback` | M |
| Sync and exit (waits for a safe close) | Panel 3146-3153, `lib/leave.lua:269` | none | X |
| Window: dock side menu, Undock, drag to dock | Panel 2829 `ui.window_menu`, 2885 | shell.js Dock/Undock; side: REAPER's own docker menu | P |
| Window: Fill this screen, halves, next screen | Panel 2829 | none (full screen instead, rt-ui8) | X |
| Minimize to a strip / box ("pill"), its menu (Open, Call window, Lock, Size, Sync and exit, Close) | Panel 2906, 3640-3673 | `webui_dock.cpp` strip/button, websettings `button_size`, `lock` | P (no Call window, Sync and exit in its menu) |
| Hide when not in use / when REAPER takes the focus | Panel 2024 `ui.hide_row`, 2101 | websettings `focus` (strip/button/front/behind/fade) | M |
| Text size | Panel 2051 | settings.js You (CSS zoom) | M |
| Keyboard navigation | Panel 2059 | browser Tab/Enter (plan: drop) | M |
| Theme (Dark, Light, Midnight, Warm, Custom) + Colours editor | Panel 2037 `settings_look`, 2074, 1902; `lib/colours.lua:691` | settings.js theme: system/light/dark only | P |
| Toasts (what StudioSync just did) | Panel 3185, `tools.toast_show` (`lib/tools.lua:166`) | none (log only) | X |
| Removed-from-studio bar | `lib/tools.lua:522` | none | X |
| Let <device> in / Guest until (Syncthing join asks) | `lib/tools.lua:439 join_requests` | none (also auto-let-in after first press runs only here) | X |
| Claim asks Release / Keep | `lib/claimask.lua:557` | play.js Who's here (rt-askweb); not on the strip | P |
| Try asks Allow / Deny | `lib/hoptry.lua:432` | tryfx.js Your plug-ins | M |
| Screen-control asks Allow / Deny / Stop | `lib/webcall.lua:197` | call.js | M |
| Suggestions Accept / Decline / Review / Withdraw | `lib/suggest.lua:254` | none | X |
| Copied project: Open as a side room / Just look / Make this my project | Panel 3240-3268 | none | X |
| Edits not sent: OK / Use mine / Claim | `lib/tools.lua:559 put_back_bar` | none | X |
| Print problem: OK / Try again | `lib/tools.lua:531` | none | X |
| Live audio bar: mic, Deafen, echo warning, first-run note | `lib/liveaudio.lua:1072 bar_ui` | call.js top bar Mute / Deafen; no echo note | P |
| Full-quality copy bar | `lib/double.lua:630` | none | X |
| "View only: X is in control" banner | Panel (`websession.lua:20` key) | shell.js `stripWords` | M |

### 1.2 Studio and projects (no project open: `lib/page_groups.lua`)

| Panel feature | Where | Web equivalent | St |
|---|---|---|---|
| Your studios: Open (switch) | page_groups 356 | home.js, `weblobby.act` `use` | M |
| Start a studio (name, cloud copy) | page_groups 37-62 | home.js, `weblobby` `start` | P (no "keep a copy on <drive>" box) |
| Paste join code, Join (Tailscale-guest ask) | page_groups 88-137 | home.js, `weblobby` `join` | M |
| Rename studio | page_groups 367 | none | X |
| Close (owner) / Leave | page_groups 206, 378 | none | X |
| Closed: Delete my copy / Keep it | page_groups 410-418 | none | X |
| Start Syncthing | page_groups 175 | implicit in start/join (`services.ensure_syncthing`) | P |
| Invite a collaborator (join code, who-for, Tailscale guest) | page_groups 187, Panel 1716, `tools.lua:210 invite_popup` | none | X |
| Getting started checklist, Hide this | page_groups 265 | none | X |
| Projects: Open, Stage, Move to folder, New folder | page_groups 356, 489, 500, 571 | home.js, `weblobby` `stage`/`folder`/`newfolder` | M |
| Project menu: Open a room | page_groups 496 | Session > Rooms after opening | P |
| Share this project with the studio | page_groups 556 | home.js, `weblobby` `share` | M |
| New from template | page_groups 576 | none | X |
| Find a project | page_groups 595 | home.js search | M |
| Keep every project on this computer | page_groups 600 | none | X |
| Delete my local copy (project / folder) | page_groups 518, 676 | none | X |
| Remove this folder | page_groups 677 | none | X |
| Show folder names | page_groups 314 | none (folders view) | P |
| Pins, archive, recent, what's new | (web only) | home.js | M |

### 1.3 Home → Session (`page_home` Panel 2007, `websession.lua`, play.js)

| Panel feature | Where | Web equivalent | St |
|---|---|---|---|
| Who's here cards, state, live icons | Panel 1701 `ui.live_now`, 898 | play.js Who's here, `presence` topic | M |
| Show who's away | Panel 1771 | none | X |
| Since you were last here: OK / See what changed | Panel 1978 `ui.away` | home.js "Since you were last" | M |
| Follow / Following / Resume | Panel 2775 `tools.follow_button` | play.js, `webpages` `choice`/`resume` | M |
| Listen / Solo a person | Panel 949 `ui.listen_button` | mixer.js monitor mix (volume); no one-click Solo | P |
| Person menu: Make admin / member / owner, Remove, Keep them | Panel 826-890 | play.js, `websession` `admin`/`owner`/`remove`/`keep` | M |
| Person menu: Hand over driving, Give them control of (tracks/regions/time) | Panel 854-878 | play.js, `websession` `handover`/`give` | M |
| Person menu: Change my name | Panel 832 | profile.js | M |
| Who can edit (mode) + Take control now | Panel 647 `section_driver`, 692 | play.js, `websession` `mode`/`take` | M |
| Grants (Admins only: who has one, Let edit) | `lib/grants.lua:84` | app.js Let edit / Revoke, `grants.web_action` | M |
| Always follow the driver | Panel 1914 | `websession` `followdriver` | M |
| Claim selected tracks / region / time selection, Release, Release all, Release for someone away | Panel 1035-1084 | play.js, `websession` `claim`/`release`/`release_for` | M |
| Local mixing | Panel 1867 | play.js, `websession` `localmix` | M |
| Real time mode switch + its kinds (My time, Their time, Time-sync, Jam; SonoBus or built-in) | Panel 1570 `ui.rt_switch`, 1608; page_hear 68-72 | none: play.js says "switch on Real time mode on the panel's Home" (play.js:433) | X |
| Their time extras (Uncompressed, Line up takes, Use a file, SonoBus guest, guest's name) | page_hear 98-134, `lib/livex.lua:193` | none | X |
| Producer's seat (Produce, talkback, via, control) | page_hear 153-267 | none | X |
| Live ideas: Keep selected / Dismiss | Panel 1362 | play.js, `websession` `ideas` | M |
| What just happened (feed), Clear, Open the full console | Panel 1230 | History > Changes; Health > Log | M |
| Invite a SonoBus guest / guest without Tailscale | Panel 1727, `livex.lua:232`, `tools.lua:254` | guesthost.js browser guests (different path) | P |
| Video call, Can't hear? links | Panel 1635-1641 | call.js; health.js Can't hear? | M |
| Show dry and wet takes; bring offloaded FX back | Panel 1928-1944 | none | X |

### 1.4 Rooms (`lib/page_rooms.lua` → rooms.js, `webrooms.lua`)

| Panel feature | Where | Web | St |
|---|---|---|---|
| Rooms as squares, Go | page_rooms 287 | rooms.js | M |
| Create side room / Fork project | page_rooms 113-130 | rooms.js, `webrooms` `fork` | M |
| Come see! / Not now | page_rooms 104, 290 | rooms.js (on Session, not the bell) | M |
| Archive / Bring back | page_rooms 193, 215 | rooms.js | M |
| Bring into <parent> with per-change ticks | page_rooms 75-86 | rooms.js: all-or-nothing | P |
| Send selected to <parent> (with item count) | page_rooms 240-247 | rooms.js: asks without the count | P |
| Adopt as <parent> | page_rooms 262 | rooms.js | M |

### 1.5 Play/Jam (`lib/page_play.lua` → play.js, `webpages.lua`)

| Panel feature | Where | Web | St |
|---|---|---|---|
| Start together: from cursor/region, count-in, click, bars later, skip selection; Play / Record / Stop together | page_play `section_together` | play.js, `webpages` `go` | M |
| Follow each other, bars behind | page_play 303-322 | play.js | M |
| Record with them on my armed tracks | page_play 336 | play.js `norec` | M |
| Mode radio Time-sync / Real time / Jam | page_play 42 | none | X |
| SonoBus Connect / Open / Disconnect, Copy join link | page_play 84-94 | none | X |
| NINJAM: server, Save for the studio, Test, Host it here, Stop server, Send my audio, Connect, click, Hide/Show, Disconnect | page_play 102-176 | none | X |

### 1.6 Chat (`lib/page_chat.lua` → chat.js, `page_chat.web_action`)

| Panel feature | Where | Web | St |
|---|---|---|---|
| Scopes room / project / studio (To:) | page_chat 794, 879 | chat.js (plus channels, DMs) | M |
| Messages, Send; To-do Add/tick; Links Add/Open; delete own (asks) | page_chat 669, 891-975 | chat.js | M |
| All tab with notes and likes | page_chat 725 | chat.js All | M |
| All: Go (jump REAPER to a note) | page_chat 748 | shows the time only | P |
| Everyone / only from filter | page_chat 812 | none | X |
| Notes: Note at cursor / on selected take, resolved tick, Go | Panel 1265-1342 `section_notes` | display only | P |
| Likes: Like selected take | Panel 1310 | display only | P |
| Draw button, Show/Hide drawings | page_chat 836-849 | draw.js on Project/Mixer/History (its own on/off) | M |
| Web UI / Copy phone link | page_chat 864-868 | settings.js Devices | M |
| Call tab: Talk, Mic picker, Pop out, each person's volume/mute, talkback, Join the studio's call, Set it up | Panel 1449-1516, `liveaudio.lua:1233 call_ui` | call.js Mute/Deafen, Pop out, Video; mixer.js monitor mix | P (no join/leave live audio, hold-to-talk, talkback, mic picker: rt-ui9) |
| Call window | `lib/callwin.lua:46` | call.js pop-out | M |

### 1.7 Restore and Mixes (`lib/page_restore.lua` → history.js, `webrestore.lua`, `webmixes.lua`)

| Panel feature | Where | Web | St |
|---|---|---|---|
| Every change, filters, Clear filters | page_restore 423-438 | History > Changes | M |
| Since you were last here filter, grouping by person | page_restore | flat list | P |
| Go to it, Undo this change (asks) | page_restore 157-171 | Changes, `webrestore` `go`/`undo` | M |
| Restore selected tracks / whole project to here | page_restore 186-199 | Changes, `webrestore` `restore` (chosen tracks) | M |
| Open in side room / Fork from here | page_restore 222-226 | none | X |
| Save this version, Save permanently, Open as before StudioSync | page_restore 305-325 | Versions | M |
| Last session recap | page_restore 299, `recap.lua:393` | none | X |
| Kept automation Put mine back / Let it go | page_restore 369-385 | Changes | M |
| Render current mix, Export stems, Dry stems | page_restore 507-523 | Mixes, `webmixes` `render`/`stems` | M |
| Idle computers: stems per track/folder, mix on the hub, time selection only | page_restore 535-544 | Mixes `bounce` | M |
| Credits draft, Save as studio template, Save a copy outside | page_restore 549-567 | Mixes | M |
| Compare two mixes (A/B) | `extras.lua:125 ab_draw` | Mixes `ab` (this computer only) | M |
| Review (a mix for someone outside, their comments) | `review.lua:256` | none | X |
| Listening page Share / Copy / Open / Stop | Panel 2242-2258 | audiencehost.js listening links | M |

### 1.8 Plugins (`page_plugins.lua`, `fxpick.lua`, `pack.lua` → tryfx.js, `webplugins.lua`)

| Panel feature | Where | Web | St |
|---|---|---|---|
| This project: each plug-in, who lacks it | page_plugins | Plug-ins > This project | M |
| Stand-ins: Set/Change (REAPER's Add FX), remove, Apply here | page_plugins 292-358 | tryfx.js: plain search, not REAPER's window | P |
| Drum maps: Make a map, Save | page_plugins 157-216 | tryfx.js `drum`/`map` | M |
| Plug-ins everyone has: Update the folder now | Panel 1109-1124 | tryfx.js `folder` | M |
| Find a plug-in | `fxpick.lua:89` | Find (200 rows max) | M |
| Plug-in pack | `pack.lua:130` | Plug-in pack | M |
| Try a bandmate's plug-in | action script | Plug-ins > Try | M |

### 1.9 Settings (`page_setup` Panel 2671 → settings.js, `websettings.lua`; health.js)

| Panel feature | Where | Web | St |
|---|---|---|---|
| Health rows: link, Copy the line, action, Set keys, Dismiss, Show dismissed, Set up everything | page_health 406-447 | health.js, `page_health.web_act` | M |
| Update StudioSync / REAPER, About, upkeep | page_health 462-465 | Health > Updates | M |
| Can't hear? ways round it, Get Tailscale | Panel 2652-2664, `callapps.lua:72` | Health > Can't hear? | P (no Get Tailscale button) |
| Console: Clear, Copy, Log files | Panel 2706-2712 | Health > Log | P (no Clear) |
| You: name, colour | Panel 2422-2476, `people.lua:312` | profile.js | M |
| You: ReaPersona Open / Get | Panel 2485-2505 | none | X |
| Tailscale token: Make, Forget, Set up the tags | Panel 2521-2557 | none | X |
| Track colours / whose colours (people.track_options) | `people.lua:366`, Panel 1905 | none | X |
| Options: Parts play, Live set | Panel 2145-2156 | websettings `parts_play`, `live_set` | M |
| Options: background prints status, MIDI view options | `prints.lua:1150`, `midiview.lua:81` | none | X |
| Options: takes as they record, Jam/In time, full quality | `streams.lua:346`, `jam.lua:496`, `double.lua:649` | websettings `stream_listen`, `stream_bars`, `record_wav` | P (no double options) |
| Cloud copy: service, keep a copy, folder per studio, Make it now, cloud modes | Panel 701-745, 2415, `cloudmodes.lua:729` | none | X |
| Studio: phone alerts, call link, debug, folder updates, Tailscale only | Panel 2200-2392 | websettings `alerts`, `call`, `debug`, `debug_report`, `folder_updates`, `tailscale_only` | P (alerts Copy / Send a test, Open the _debug folder) |
| Studio: Private live audio Host it here / Turn off | Panel 2284-2296 | none | X |
| Studio: Use <network> for this studio | Panel 2333 | none | X |
| Studio: prints hops, lanes, direct link, live audio, NAT | `prints.lua:1164,1183`, `direct.lua:840`, `liveaudio.lua:1180`, `nat.lua:553` | websettings `print_hops`, `takes_to_lanes`, `direct`, `live_audio`, `nat` | M |
| Studio: live-audio inputs (this computer) | `liveaudio.lua:1180` | websettings `talk_input`, `talk_stereo`, `talk_kbps` | M |
| Studio: controllers (faders moving live) | `controllers.lua:387` | none | X |
| Studio: invitation links, revoke, studiosync:// handler | `joins.lua:424`, `invite.lua:520` | none | X |
| Studio: hub person | `hub.lua:815` | websettings `live_hub` (project hub mix only) | P |
| Studio: take names (AI) | `recap.lua:403` | hidden by decision 10 | M |
| Studio: AI switch | `ai.lua:657` | websettings `ai`, ai.js | P (no tool paths) |
| Studio: shared preferences | `sharedprefs.lua:263` | none | X |
| Studio: colour parity + theme colours | `colours.lua:973` | websettings `colour_parity` (switch only) | P |
| Studio: content (presets, small files) | `content.lua:182` | none | X |
| Studio: Tailscale guests list, End now | `tools.lua:339` | none | X |
| Studio: public links (owner) | (web only) | websettings `public_links` | M |
| Advanced: Keep selected tracks local | Panel 2585 | none (action script, which needs the panel: WP1) | X |
| Advanced: Try things in a side room | Panel 2590 | Session > Rooms | M |
| Advanced: Prepare this project | Panel 2594, `StudioSync - Prepare session.lua` | none | X |
| Advanced: show advanced / show Play/Jam | Panel 2741, 2737 | websettings `show_advanced`, `show_play` (panel only; plan: drop) | M |
| Advanced: all actions, phone link by itself, Ableton Link | Panel 2580-2615, `ablink.lua:245` | websettings `all_actions`, `phone_auto`, `ablink` | M |
| Advanced: SonoBus buffer, what you send | Panel 2621-2641 | none (legacy) | X |
| Advanced: Measure my latency | `calibrate.lua:321` | none | X |

### 1.10 Other scripts, prompts and dialogs

| Feature | Where | Web | St |
|---|---|---|---|
| Delete ask (claims mode) / Undo ask | `claimask.lua`, `undo.lua` | play.js, `claimask.web_action` (rt-askweb) | M |
| Draw over REAPER's arrange (toolbar, Pen…Text, Clear mine) | `StudioSync - Draw.lua` (ImGui overlay, GetUserInputs 294, MB 434); Live sync 558-560 starts it to show others' drawings | draw.js on the web's own Project / Mixer / History | N |
| Radial menu at the mouse | `StudioSync - Radial menu.lua` (ImGui) | none | N |
| Prepare session checklist | `StudioSync - Prepare session.lua` (ImGui) | none | X |
| Project chooser (Open session) | `lib/chooser.lua:161` (ImGui, plain-menu fallback) | Studio > Projects | N |
| First run: name, shared folder | `band.lua:600-611` (GetUserInputs, JS_Dialog_BrowseForFolder) | none (needs a studio first) | N |
| Publish session name / overwrite ask | `Publish session.lua:34, 51` | Studio `share` | N |
| Take control asks | `Take control.lua:43, 70` | `websession` `take` (`anyway`) | N |
| Try a bandmate's plug-in name box | `Try a bandmate's plug-in.lua:40` | Plug-ins > Try | N |
| Measure guest delay | `Measure guest delay.lua:17` (MB) | none | N |
| Update arrived ask | `Autostart.lua:111` | none | N |
| Code changed since you trusted it | `band.lua:1344` | none | N |
| Bind keys ask | `undo.lua:104` | Health `keys` row | N |
| Guest invitation warnings | `services.lua:1147-1156`, `livex.lua:239` | none (part of Invite, X above) | N |
| Save a copy outside: folder picker | `export.lua:139` | Mixes `copy` (same native picker, this computer only) | N |
| Status window | `StudioSync - Status.lua` (gfx, not ImGui) | Session Who's here | M |

---

## 2. What can't move to a web page

| Thing | Why it stays native | Smallest native form |
|---|---|---|
| Action scripts (Undo, Redo, Claim, Keep local, Local mixing, live audio keys, Take control, Try, Offload, Final mix, Run on a bandmate) | Key bindings and toolbars are REAPER's | Keep as is; WP1 makes the three panel-routed ones run in Live sync |
| "Open StudioSync at <page>" | A key or toolbar entry point | One script `StudioSync - Open page.lua` (or 6 tiny ones) writing `web nav` (webenv.nav_topic) + `StudioSync_WebUIDock(1)` |
| Radial menu | Must appear at the pointer within a frame, over the arrange | Replace ImGui with `gfx.showmenu` at the mouse (a native popup menu, no ReaImGui); Restore… and Chat go through the nav script |
| Draw over REAPER's arrange | It's REAPER's own window; a web view can't overlay it | Keep ImGui overlay (decision D1), or js_ReaScriptAPI `JS_Composite` + LICE bitmap (js_ is already required), or drop it (web Draw covers Project/Mixer) |
| First run (name, shared folder) | Before a studio exists there is no token or studio for the server | Keep `band.settings` (GetUserInputs + JS folder picker): already native, no ImGui |
| Extension missing / too old | No server, no web view | `reaper.MB` from Autostart once per start (section 3) |
| Modal yes/no asks from action scripts (Take control, Publish, Measure guest delay, Autostart update, trust, bind keys) | Started from a key, not a page | Keep `reaper.MB` (already native) |
| OS folder/file pickers (copy outside, shared folder) | OS dialogs | Keep `JS_Dialog_BrowseForFolder` |
| Project chooser | Opened by an action with no page open | Keep its plain-menu fallback (chooser.lua already has it), or have Open session open Studio > Projects |
| Plug-in windows, REAPER's Add FX, Render dialog | REAPER's windows | Opened from the page's actions as today |

## 3. Bootstrapping

| Situation | Today | Web-only needs |
|---|---|---|
| Extension not loaded (REAPER not restarted after install, Gatekeeper/AV block, old glibc) | Panel still works (ImGui); Health row "extension isn't loaded" (`compat.lua:386`, `direct.ext_problem`); no web UI (`webui.available()` false) | Autostart: one `reaper.MB` per start with the reason and the fix (restart REAPER / reinstall), plus the gfx `Status.lua` window as the read-only fallback. No other UI possible |
| Server not up when the button is pressed | `webui_dock.cpp:1241` "open the StudioSync panel once (or start Live sync)"; `server_port()` starts it from the noted folder | Reword (no panel); Autostart already starts it with the last studio (`weblobby.tick`) |
| WebView2 runtime missing (Windows 10) | `webui_dock.cpp:386` says so and `offer_browser` opens `127.0.0.1:47281` in the browser | Same: the browser page is the full UI. Add the runtime link to the box |
| WebKitGTK missing (Linux, Flatpak REAPER) | Looked up at run time; same box + browser offer (`webui_dock.cpp:487`) | Same |
| WKWebView (macOS) | Always present | Nothing |
| Web view fails mid-session | `fail()` logs; toolbar button offers the browser | Same; the strip/button need a "open in browser" item |
| No studio yet | Panel's Groups page (Start / Paste join code) | Studio tab lobby already works with no project (Autostart answers, `webroute.FREE`) |
| ReaImGui missing | Panel, Draw, Radial, Prepare refuse with a box | Irrelevant after WP12 (only Draw if D1 keeps it) |

## 4. Plan to one UI

Checks: `python tests/run.py --no-luals`; browser tests `node tests/rt_<wp>_browser.mjs` (stand-in server, fake devices, pattern of
`tests/rt_ui10b_browser.mjs`); live sets `python tools/live/live.py run <set> --on d,l` (pattern of `tools/live/sets/wc*.py`, `_web.py`).

| # | Package | Size | Files | Automatic check |
|---|---|---|---|---|
| WP1 | Move the "panel do" executor into Live sync: radial verbs, Claim / Keep local / Local mixing scripts, `api.request` verbs, `dawview` restore → History > Versions via nav | M | new `lib/paneldo.lua` (Panel 3302-3330 moved), `band.panel_do`, `lib/api.lua:104`, `lib/dawview.lua:539`, Live sync tick (one line), `page_play.time_sync` moved | `tests/test_0_60_rt_paneldo.lua`: each verb with no panel; live set `pdo.py`: run the Claim action with the panel closed, read claims back |
| WP2 | Notifications and bars: bell + strip for suggestions, edits put back, print problem, removed, Let <device> in (with its auto-let-in moved to Autostart), full-quality copy, claim/try asks, copied project, toasts; Undo / Redo and Sync and exit in the shell | M | new `lib/webnotes.lua`, `shell.js`, `tabs.js` (additive), `tools.lua`/`suggest.lua`/`leave.lua` models | `rt_notes_browser.mjs` (each note kind renders and answers); test_0_60_rt_notes.lua (answers go through the panel's own calls, remote refused) |
| WP3 | Onboarding and Studio > People: Invite a collaborator, invitation links/revoke, Tailscale guests End now, rename, Leave / Close, Delete my copy, getting started, cloud-copy box on Start | M | `weblobby.lua`, `home.js`, new `people.js` sub, `invite.lua`/`joins.lua` model fns | rt_people_browser.mjs; live set `lkinvite.py`: invite code from the desktop page, join from the laptop page |
| WP4 | How we play: Real time switch and kinds, join/leave live audio, hold to talk, talkback, mic picker, Solo, Their time extras, producer's seat | M | `webpages.lua`, `play.js`, `webcall.lua`, `call.js`, `page_hear.lua` models | rt_play2_browser.mjs; live set `lkrt.py` (switch on/off both computers, live audio muted/deafened) |
| WP5 | Chat and History leftovers: Note at cursor / on take, Like take, resolve, Go (move edit cursor), Everyone filter; Open in room / Fork from here, last-session recap, since-last-here, Review, per-change Bring into ticks, Send selected count | S+S | `chat.js`, `page_chat.lua`, `history.js`, `webrestore.lua`, `rooms.js`, `webrooms.lua` | extend rt_ui3/rt_ui6/chat browser tests; `wcchat`, `wchist` live sets |
| WP6 | Settings leftovers: cloud copy + modes, private live audio, Use network, Tailscale token/tags, controllers, shared prefs, colours/theme, content, hub person, AI paths, ReaPersona, latency, track colours, prints/MIDI view, alerts test, Log Clear, Get Tailscale, Keep selected tracks local, Prepare this project (web checklist or keep the script) | L | `websettings.lua` (rows), each module's small `model()`/`set()`, `settings.js`, `health.js` | test_0_60_rt_settings2.lua (each row's get/set, owner/admin rule); rt_ui10b-style browser test |
| WP7 | Projects leftovers: New from template, Delete my local copy, Keep every project, Remove folder, Open a room | S | `weblobby.lua`, `home.js` | rt_ui2 extended |
| WP8 | Native shrink: Radial → `gfx.showmenu`; Open-page action script(s); Autostart extension-missing box; reword dock errors | S | `StudioSync - Radial menu.lua`, new `StudioSync - Open page.lua`, `Autostart.lua`, `webui_dock.cpp` strings | test_0_60_rt_native.lua (nav written, menu items map to verbs) |
| WP9 | Drop legacy SonoBus/NINJAM UI (if D2 says so) or port it | S (drop) / M (port) | `page_play.lua`, `page_hear.lua` | tests that reference them updated |
| WP10 | Phase 11, the switch: `ui` = `web` by default; Autostart's four panel opens (Autostart 52, 78-84, 153-158, 256-262) open the web view's strip; `reaper_menu.cpp` toolbar target; panel = "Classic panel" | S | `Autostart.lua`, `websettings.lua` (`ui_web` default), `reaper_menu.cpp` | test_0_60_rt_ui11.lua (which UI opens per setting); whole browser suite; live set opening a session on d,l |
| WP11 | Delete the panel and ReaImGui (after D3's grace period) | L | list below | `tools/compile_check.py`, full `tests/run.py`, browser suite, all live sets |

### WP11: what goes and what references it

| Goes | Referenced by (must change) |
|---|---|
| `StudioSync - Panel.lua` | `extension/reaper_menu.cpp:44` (SCRIPT), `band.panel_do` (gone after WP1), Autostart (4 places), `lib/api.lua:104`, `lib/files.txt`, `index.xml` via `tools/make_index.py`, `tools/compile_check.py`, `lib/band.lua:837` (duplicate-action cleanup), `lib/compat.lua:420` (ReaImGui row) |
| `StudioSync - Prepare session.lua` (unless kept, D4) | `lib/files.txt`, index |
| `StudioSync - Draw.lua` (unless kept, D1) | Live sync 558-560 (`band.start_draw`, `band.lua:860`), `page_chat` 836-849, `lib/files.txt` |
| ImGui radial body | replaced in place (WP8) |
| `page_groups.lua`, `page_rooms.lua`, `page_play.lua`, `page_hear.lua` (UI only; web uses lib/rooms, forks, mirror, together, follow directly) | Panel only; `tests/reaper/page_modules.lua`, `test_0_60_rt_fix7_join.lua`, `test_0_60_rt_setup_studios.lua` |
| ImGui halves of `page_chat` (114 lines), `page_restore` (132), `page_health` (46), `page_plugins` (82): keep the models web*.lua call (`web_action`, `read`, `R.test`, `maint_rows`, `web_act`, `used`, `translations`, `apply_here`) | `webui.lua`, `webhome.lua`, `webmixes.lua`, `webrestore.lua`, `webpages.lua`, `webplugins.lua`, `invite.lua`, `listen.lua`, `ai.lua`, `bounces.lua`, `mirror.lua:3059` |
| ImGui functions in lib (delete each): `ablink.settings_ui`, `ai.studio_ui`, `band.copy`'s ImGui path, `band.imgui`, `calibrate.ui`, `callapps.card`, `callwin.draw/levels`, `chooser` window (keep plain menu), `claimask.bar`, `cloudmodes.studio_ui`, `colours.edit3/draw/parity_ui`, `compat.guard`'s ImGui use, `content.studio_ui`, `controllers.studio_ui`, `direct.studio_ui`, `double.bar_ui/options`, `extras.ab_draw`, `feedback.button/draw`, `fxpick.draw`, `grants.panel`, `hoptry.bar`, `hub.studio_ui`, `invite.panel_ui/studio_ui`, `jam.options`, `joins.studio_ui`, `leave.draw`, `liveaudio.bar_ui/input_picker/studio_ui/call_ui`, `livex.their_ui/guest_button`, `midiview.options`, `nat.studio_ui`, `pack.draw`, `people.colour_options/track_options`, `prints.options/hops_ui/lanes_ui`, `recap.section/names_ui`, `review.section`, `sharedprefs.rows_ui/studio_ui`, `streams.options`, `suggest.bar`, `theme.push/pop` (and its ImGui colours), `tools.toast_show/invite_popup/open_guest_invite/guest_invite_button/guests_list/join_requests/removed_bar/print_problem_bar/put_back_bar`, `webcall.bar` | Only the panel and each other (checked: no web*.lua calls any of them). `tools.join_requests`' auto-let-in and `joins.tick` call move to Autostart first (WP2) |
| Panel ExtState keys `panel alive`, `panel minimized`, `panel page`, `panel do`, `setup tab`, `panel start small`, `panel reopen`, `open panel at start` | `lib/sync.lua:33`, `lib/undo.lua:136` (tooltip fallback: becomes always-on), `calibrate.lua:294`, `page_restore.lua:218`, `page_rooms.lua:26,138`, `page_groups.lua:451`, Autostart |
| ReaImGui install steps | `installer/install_windows.ps1:30,501-539`, `install_mac.sh:29,564-596`, `install_linux.sh:21,570-602`, `installer/studiosync_setup.lua`, `index.xml` deps |
| Tests using ImGui stubs | `tests/reaper/page_modules.lua`, `tests/reaper/rt_prefs.lua`, `test_0_59_48_ui.lua`, `test_0_59_49_ui.lua`, `test_0_60_rt_cloudmodes2.lua`, `test_0_60_rt_linkmove.lua`, `test_0_60_rt_prune.lua`, `test_0_60_rt_setup_mic.lua`, `test_0_60_rt_setup_studios.lua`, `test_0_60_rt_share.lua`, `test_0_60_rt_sonox.lua`, `test_smooth.lua`; about 40 more load a page_* module or the panel's source (grep `StudioSync - Panel\|page_` in tests/) |

## 5. Decisions for James

| # | Decision | Recommended default |
|---|---|---|
| D1 | Draw over REAPER's own arrange: keep the ImGui overlay (ReaImGui stays for this one script), rewrite on js_ReaScriptAPI's LICE compositing, or drop it (the web's Draw covers Project, Mixer, History) | **Drop** once WP11 lands; the web Draw is the shared layer already and is live-checked (`wcdraw`) |
| D2 | SonoBus and NINJAM controls (Play/Jam mode radio, SonoBus connect, NINJAM server, Their time extras, SonoBus buffer): port or drop | **Drop** with the panel: the studio's own live audio and Jam replaced them (roadmap "replaced by built-in audio / interval streaming") |
| D3 | How long the panel stays as "Classic panel" after the switch (plan decision 5) | **One release** after a band test passes on the web view |
| D4 | Prepare this project: port the checklist to a web page, or keep the small ImGui script | **Port** as a Health-style list (it's 120 lines; keeping it keeps ReaImGui) |
| D5 | Producer's seat: port or drop | **Drop** unless someone uses it; nothing in the web plan names it |
| D6 | Radial menu: `gfx.showmenu` native menu at the mouse (no ReaImGui) vs keep the ImGui wheel | **gfx.showmenu** |
| D7 | Panel themes Midnight / Warm / Custom colours on the web | **Drop**: system / light / dark only |
| D8 | Window menu (Fill this screen, halves, next screen) for the floating web view | **Drop**: full screen covers it (rt-ui8) |
| D9 | Show dry and wet takes, Show who's away | **Drop** dry/wet (item 10 is its own task); **port** who's away as a fold on Who's here (S) |

**James's answers, 2026-11-28:** D2-D9 as recommended. **D1: keep drawing over REAPER's own arrange** ("feels good to draw on REAPER,
especially with the web view docked"), rebuilt without ReaImGui (js_ReaScriptAPI's LICE compositing, js_ is already required), so WP11 still
removes the ReaImGui dependency. Draw's rebuild is its own package before WP11.

## Review later (security)

- WP2's notes answer Accept / Let in / Use mine: each must be this-computer-only (`StudioSync_WebUIPollHere`), as `claimask.web_action` is.
- WP3 Invite from a page: a join code carries the studio's Syncthing id and possibly a Tailscale key; never publish it on a topic another
  device can read (`/api/state` is readable with the token; rt-ui4 noted the same for the log).
- WP1: `api.request` verbs then run from Live sync's tick; keep the one-line, 500-character chat limit and the admins-only claim refusal
  (Panel 3316-3326).
