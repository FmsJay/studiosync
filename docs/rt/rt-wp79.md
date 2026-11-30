# rt-wp79: Projects leftovers in the web view (WP7) and the legacy SonoBus/NINJAM UI dropped (WP9), 2026-11-29

WP7 and WP9 of `docs/rt/rt-parity.md`. WP9 applies decision D2 (James, 2026-11-28): the SonoBus and NINJAM controls go. The studio's own
live audio and In time replaced them.

## WP7: the Studio tab's Projects, the panel's last few

All of these are on **Studio > Projects** (`lib/webui/home.js`), on this computer's page only.

| Control | Where | Page action (`{ topic = "home", lobby = {...} }`) | Goes through |
|---|---|---|---|
| **New from template…** | a dropdown in the projects bar, shown when the studio has templates | `template = name` | `extras.open_template` (only a name `extras.templates` lists) |
| **Keep every project on this computer** | a box in the projects bar | `keep_all = true / false` | new `songsync.set_keep_all` (the panel's box calls it too) |
| **Delete my local copy…** | a project's ⋯ menu (greyed "Only its listing is here" when it isn't here in full) | `local_delete = { song }` | `lib/localcopy.lua`'s job (`localcopy.start`), as the panel's |
| **Delete my local copies…** | a folder's heading, Folders view | `local_delete = { folder }` | the same job, for the folder's projects that are here in full |
| **Stop** | the line under the bar while a delete runs | `local_stop = true` | `localcopy.cancel` |
| **Remove this folder** | an empty folder's heading, Folders view (empty folders show now, as in the panel) | `rmfolder = name, sure = true` | new `weblobby.remove_folder` (the panel's menu item calls it too) |
| **Open room X** | a project's ⋯ menu | `open = { song, room }` (unchanged) | `webhome.open`, which runs Open session as the panel's menu does |

- **Open a room** was already in the ⋯ menu for other projects. It now shows for the project you're in too, with every room but the one you're in.
- **The delete's question** is lib/localcopy.lua's own ("Confirmed on…, its files (N) go to the Recycle Bin…, with its project folder (path)"). It
  names this computer's folders, so it never goes on a topic. As in the panel, REAPER asks it in its own box (`reaper.MB`), one project at a time.
  - The job runs a slice on each `webhome.tick` while a page looks (`weblobby.copy_step`). That is Live sync's tick, or Autostart's once a second.
  - The page shows only the job's words ("Looking at 'X'", "Moving 'X' to the Recycle Bin") and the result in the said line.
  - Files go to the Recycle Bin or Trash, through the job's own `bin_start`, as before.
  - A job the panel started is left to the panel: the page neither steps nor stops it.
- **Remove this folder** asks first on the page (`confirm`). The server needs `sure`, as the panel's other destructive actions do. Like the panel, it
  removes `_band/folders/<name>.json`, a marker file with no data in it. It's only allowed for a name that `_band/folders` lists, and only while
  no project of the studio is in that folder. Every project counts, including ones a guest can't see.
- The lobby topic gains `templates` (names, at most 50), `keep_all` and `copy = { words }`. Each project on the home topic gains `full` (it's here
  in full: `songsync.is_here`).

**New model functions** (the panel calls them too): `songsync.set_keep_all(cfg, on)`, `weblobby.remove_folder(cfg, name)`, and
`weblobby.copy_step()` (the web's half of the panel's `local_copy_job`).

## WP9: what was removed

| From | Removed |
|---|---|
| `lib/page_play.lua` | `section_live`, all of it: the Mode radio (Time-sync / Real time / Jam) and its words, SonoBus's Connect / Open / Disconnect, its status lines and Copy join link. Also the NINJAM server: its address, Save for the studio, Test it, its status line, Host it here, Stop server. Also Send my audio, ReaNINJAM's Connect, NINJAM click on/off, Show / Hide it, Disconnect, the Session-mode and server-moved warnings, and the (?) help. Along with it: `LIVE_MODES`, `test_server`, the page's `live_mode` / `live_send` / `srv_*` state, and `M.reset_start` (nothing read it). |
| `lib/page_hear.lua` | `page.realtime`: My time / Their time radios, Their time's ms drag and measured line, and SonoBus Guest with Uncompressed from them, Measure their delay, Line up their takes and Use a file they recorded. Also `page.person` (SonoBus's Mute / Muted per person), `MY_TIME_TIP`, `THEIR_TIME_TIP`, and the local `run()`. |
| `StudioSync - Panel.lua` | Play/Jam's SonoBus/NINJAM columns (the page is Follow now). Home's `page_hear.realtime` call under the Real time switch. Who's here's `page_hear.person` calls (both layouts). **Invite a SonoBus guest**. Settings > Studio > **Private live audio** (`studio_private_audio`). Settings > Advanced > **Real time buffer** and **What you send** (`ui.settings_buffer`). The 7 tooltips of removed widgets. Reworded: Show the Play/Jam tab's label and tip, the Play/Jam page's line, and Home's "On: Time-sync…" line. |
| Only those reached | `live.toggle_click`, `live.show_windows`, `services.stop_ninjam`, `guest.line_up`, `groups.set_sonobus_server` |
| `lib/websettings.lua` | the `show_play` row's label: "Show the Play/Jam tab (Follow, the panel)" |

## WP9: what was kept, and why

| Kept | Why |
|---|---|
| `page_play.section_together` (Follow) | The Play/Jam tab still shows it (Settings > Advanced). |
| `page_play.connect / disconnect / time_sync / time_sync_on / bars_behind / interval_bars / server_for / reset_server` | `lib/rtmode.lua` (the `timesync` way), `lib/paneldo.lua` (the radial menu's `timesync` verb), the panel's Home (`time_sync_on`), `page_health`'s `reset_live_server`, `tests/test_timesync.lua` |
| `page_hear.fit`, `their_time_on`, `set_their_time`, `produce`, `produce_button`, `producer`, `ninjam_line` | the panel's layout helper; rtmode's My time / Their time; the producer's seat (D5: the panel's stays until WP11) |
| `lib/sonobus.lua`, `setup.sonobus`, `lib/hear.lua`, `lib/guest.lua` (the rest), `live.SONOBUS` | rtmode's SonoBus ways (offered only while the studio's own live audio is off, or still on so they can be turned off), Chat > Call's SonoBus, the producer's SonoBus route, and `set_their_time`'s guest delay |
| `groups.sonobus_secret` / `new_sonobus_secret` | **Live audio's password comes from it** (`liveaudio.lua`: `groups.sonobus_secret`). Not SonoBus-only despite the name. |
| `groups.sonobus_server` (the read) | `setup.sonobus` still meets through a private server a band set before. A SonoBus still in use keeps its audio inside Tailscale (not weakened). A bad leftover value is ignored (`server_ok`). There's no UI to set it now. |
| `live.lua`'s NINJAM (configure, fx, keep_hidden, disconnect, status, channel_mode), `services.ninjam_for` | Time-sync's connect and the producer |
| `extras.swap_in_file` | `tests/reaper/extras.lua` checks it (a model function; no UI calls it now) |
| `StudioSync - Measure guest delay.lua` | an action in REAPER's Actions list (`lib/files.txt`, `tests/test_actions.lua`); someone may have bound it |
| `rtmode.sb_link` | set when SonoBus is set up; nothing reads it now. Left because it's one line in three shared files (rtmode, paneldo, Panel) |
| The panel's other SonoBus bits: Real time's Turn SonoBus off, Each person's volume (SonoBus's window), Chat > Call's SonoBus, Can't hear?'s SonoBus bullets | Not in D2's list. Needed to turn an old SonoBus way off. They go with the panel (WP11). |

**Old settings still load.**
- `live_mode` (ProjExtState: the old radio's `listen` / `jam`, or anything else) is read only by `time_sync_on`. Any value but `""` or `synced`
  means not Time-sync, with no error.
- ExtState `rt buffer` and `rt quality` are read by `setup.sonobus` as before. `show play` still shows Play/Jam (Follow).
- band.json's `sonobus_server` is read with `server_ok`. A value like `sonobus` gives nil (SonoBus's public server); a real `host:port` is
  still used. band.json's `sonobus` secret is kept.
- `rt kind last` = `my` is unchanged (rtmode's switch already maps it, and with live audio on it goes to In time).

## Shared files, small edits

- `StudioSync - Panel.lua`: the WP9 removals above (−106 lines, +8). `lib/page_groups.lua`: Keep every project and Remove this folder call the new
  model functions.
- `lib/webhome.lua`: two additive lines, `copy_step` each tick and each project's `full`.
- `lib/songsync.lua`: `set_keep_all`.
- `lib/live.lua`, `lib/services.lua`, `lib/guest.lua`, `lib/groups.lua`: only removals.
- `lib/websettings.lua`: one label. `lib/webui/home.css`: rules for the new parts.
- `tests/reaper/page_modules.lua`: `page_play` draws `section_together` only. `tests/test_0_60_rt_prune.lua`: two asserts read the panel as it is
  now (no buffer card; Play/Jam without NINJAM).
- Not touched: `lib/webui.lua`, `lib/webui/index.html` (other agents' edits), and rt-native's files (Radial menu, Open page, Autostart,
  `webui_dock.cpp`).

## Tests

- `tests/test_0_60_rt_wp79.lua`:
  - From another device, every WP7 action is refused, with nothing called or changed.
  - Each action goes through its model call (spied), with its refusals: an unknown template; a folder with projects, including one a guest
    can't see; a name `_band/folders` doesn't list; not sure; only its listing here; a tab open; one job at a time; a job the panel started.
  - The job's slices: its question goes to `reaper.MB` and never reaches the lobby topic; the result goes in the said line; No keeps it; Stop.
  - The lobby's `templates`, `keep_all` and `copy`.
  - The panel's and webhome's wiring.
  - WP9: the removed code is absent from page_play, page_hear, the panel and the dead functions. What's kept loads, with `live_mode` = listen,
    jam or sonobus. `groups.sonobus_server` ignores a `sonobus` value and keeps a real one. The lobby builds with SonoBus leftovers in ExtState.
- `tests/rt_wp7_browser.mjs` (stand-in server, headless Chromium, no media devices): 27 checks.
  - Template pick, Keep every project on and off.
  - Open room for another project and for the one you're in.
  - Delete my local copy: a project, greyed when only its listing is here, and a folder.
  - An empty folder's Remove: No sends nothing, Yes sends `sure`; it hides while searching.
  - A delete running, with Stop.
  - Another device: none of these but Open room, and a running delete without Stop.
- I re-ran the `rt_ui2`, `rt_people` and `rt_ui1` browser tests: they pass. rt_ui2 reads folder headings, which is why a folder's buttons sit
  beside its `<h4>`, not in it.
- `python tests/run.py --no-luals`: fails 0 (2026-11-29, with rt-native's WP8 committed).

## Live check (James)

```bash
python tools/live/live.py run wc7 --on d,l
```

`tools/live/sets/wc7.py` uses the "WC Checks" song. c2-c4 run on the first computer only.

| Key | Checks |
|---|---|
| c1 | Keep every project on, then off again (or the reverse), from each computer's own page. Each time it's read back in REAPER (`songsync.keep_all`) and on the lobby topic. The studio's `.stignore` ends byte-for-byte as it was. **Note:** while it's on (a few seconds), Syncthing may start pulling a project in full on that computer. |
| c2 | A side room "WC7 <time>" is made (`rooms.create`) and its tab closed. The project's ⋯ menu on the page shows **Open room WC7 …**, and pressing it opens the room's tab in REAPER. Cleanup: the tab is emptied and closed without saving, and the room is archived (`rooms.bin`). |
| c3 | Skips when the studio has no template. Otherwise the first one is picked in **New from template…**: a new tab opens and the page says so. Cleanup: the new tab is emptied and closed, nothing saved. |
| c4 | A folder "WC7 Folder <time>" is made with the page's New folder. In the Folders view it shows empty with **Remove this folder**; pressing it (the confirm accepted) deletes its file, and it leaves the page. |

Delete my local copy is never pressed live.

**Run on 0.66.10 (James's coordinator, then me, 2026-11-29):** c4 passed; c3 was skipped (the studio has no template); c1 wasn't run.
- **c2 failed on its first try.** The room's tab opened, but the page never said "opening…".
  - The cause is in the product. Once the opened tab comes to the front, that tab's own Live sync (or Autostart) answers the page.
    `webhome.open` had kept the note in the old tab's script memory, so no build carried it.
  - Fix: the note now lives in non-persistent ExtState `web opened` (`webhome.opened()`), so whichever script answers next shows it.
- **The retries failed too:** each made a room with the same per-minute name, and the archived room from the first try still blocked it.
  - c2 now names its room per try, and its cleanup is registered before the room is made.
  - The leftover "WC7 170640" was already archived by try 1's cleanup (`rooms.bin`); I archived it again through the same call.
- **Rerun of c2 on 0.66.10:** PASS. The page showed "in WC Checks / WC7 171129-607", and the room was archived afterwards. On 0.66.10 the
  check accepts that; from the next build the page also says it's opening.

## Untested / left

- **No live run** (James runs wc7). REAPER's question box for a delete started from the page is checked only offline (`reaper.MB` stubbed).
- A delete started from a page in a separate browser asks in REAPER's own window. The page's line says "REAPER asks before each project goes",
  but someone at the browser may not see the box.
- The job runs only while a page looks, as the panel's ran only while its Projects page was drawn. Closing the page mid-delete pauses it at its
  step, and it carries on when a page looks again.
- Remove this folder doesn't list folders past webhome's project cap (`webhome.PROJECTS`). The server checks every project anyway.
- **Not done (named, not asked for):**
  - The panel's drag-and-drop onto a folder: the web has the ⋯ menu's Folder picker.
  - Show folder names.
  - Removing the remaining SonoBus model code: rtmode's SonoBus ways, Chat > Call's SonoBus, hear/guest/sonobus/setup.sonobus. That belongs to
    WP11, or to a decision to drop SonoBus entirely, not only its UI.

## Review later (security)

- `local_delete` takes a song name that `band.songs(cfg)` lists, or a folder name it matches against each project's `folder.json`. Paths are
  never taken from the page. The job keeps all its own checks: another copy confirmed, asked again before the bin, Syncthing told to ignore it
  first.
- Open room stays allowed from another device, as Open is (`webhome.open` checks the song and room, and Open session asks as ever). It changes
  which tab is open on that computer. It doesn't delete or change any data.
- `keep_all` from this computer's page can make that computer download every project. Same trust as the panel's box (a local POST with
  `X-StudioSync`).
