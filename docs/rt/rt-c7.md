# rt-c7: History, Chat and Studio pages (package C7, 2026-11-30)

Package C7 of `docs/rt/remaining-2026-11-29.md`. Each item was left open in the note named beside it.

## What changed

| Item (from) | Now | Where |
|---|---|---|
| **Restore this… opens its version's row** (rt-onepanel1 "left") | The web Project page's Restore this… still goes `dawview.action` → `band.panel_do("restore <file>")` → `paneldo.run`. The nav it writes now carries `version = <file>`. In REAPER's docked view, History > Versions opens with that row unfolded and scrolled into view. Only a fresh nav (5 s) opens it, and only once per nav id, as tabs.js's rule. | `lib/webenv.lua` (`version_ok`; `nav_request`/`show`/`open` take a version; `nav_model` checks it again), `lib/paneldo.lua`, `lib/webui/history.js` (`navVersion`) |
| **Close for the tab "Open this point in REAPER" opens** (rt-ui3 "left") | While that tab is in front, Autostart answers the page (no studio project in front). The env topic says `front.point`. The Studio tab says "“…” is a point from History, open in a tab of its own: nothing in it is synced." with **Close this tab**, and never offers Share. Close saves the copy over itself first, so REAPER doesn't ask, then closes the tab. | `lib/histhear.lua` (`is_point`, `close_point`), `lib/weblobby.lua` (env `point`, lobby action `close_point`), `lib/webenv.lua` (model), `lib/webui/home.js` |
| **Drawings in Chat's All, with Go** (rt-chathist "left") | All lists the room's drawings beside its notes and likes, newest first (at most 100): "arrow drawing (at 0:42.5)", "text: …", "pen drawing on the Mixer". Go (this computer only) puts the edit cursor where the drawing starts, selects its track and scrolls it into view. A Mixer drawing has no Go. The Everyone box filters drawings too. | `lib/page_chat.lua` (`notes_model`'s `draws`, `drawing_of`, `go_draw`, action `go_draw`), `lib/webui/chat.js` |
| **Since I was last here, grouped by person** (rt-chathist, parity row P) | With the box ticked, History > Changes groups the rows under "Bo: 5 changes" headings. The person with the newest change comes first. | `lib/webui/history.js`, `history.css` |
| **Show folder names** (rt-wp79 / rt-people2 "not built") | Studio > Your studios has the panel's **Show folder names** box (kept per browser). Each studio card then shows "Folder: <its folder's own name> · Drive: <its cloud folder>". | `lib/weblobby.lua` (`folder`, `drive` on each studio), `lib/webui/home.js` |
| **A delete started from another browser** (rt-wp79 "left") | In a browser, the running delete's line says "REAPER asks before each project goes, in its own window: look there." From another device, it names the computer instead. The docked view keeps the old line. | `lib/webui/home.js` |
| **Guests' Projects and Longer** (rt-people2 "not built") | Studio > People > Guests shows, for the owner and admins: **Longer…** (the invitation's choices; added to the guest's end, or to now if their time is up), and **Projects…** (Every project, or Only these with ticks, then Save; ticks survive redraws). | `lib/weblobby.lua` (`people.guests[].sees`, actions `guest_longer`, `guest_songs`), `lib/tools.lua` (`guest_longer`), `lib/webui/people.js` |
| **"Nobody online for N days"** (rt-people2 "not built") | A studio card says "Nobody in it has been online for N days. It may have been closed, or you taken out: if so, Leave." from 7 days on (`groups.QUIET_DAYS`, `services.days_quiet`, held 30 s). | `lib/weblobby.lua` (`studio_info`'s `quiet`), `lib/webui/home.js` |
| **"song" → "project"** (tracker `idea-project-word`, findings 11) | About 60 user-visible strings, as James decided. Page files: History's time lapse ("Project length", "Length"), Listen/Restore ("The project as it was", "The whole project"), drawing tips, the mixer note, the listening page, the guest and Record pages. Health and log lines the pages show: `compat.lua`'s checks ("studio project"), the content-apart row and log (`page_health.lua`, `mirror.lua`), the delete ask (`claimask.lua`), and bounces, double, jam, liveaudio, audience, webdraw, webnotes, websettings, joinboot. Code identifiers, comments and the `song` ids in HTML are unchanged. | the files named; 4 tests and 2 live sets that read the words |

## Security

- Every new action that acts is this computer's page only (`StudioSync_WebUIPollHere`), checked before any model call:
  - `close_point` joins weblobby's `PROJ_LOCAL`.
  - `guest_longer` and `guest_songs` join `LOCAL_ONLY`.
  - `go_draw` is in page_chat's here-only group (with mark, resolve, go and only).
- **Kept checks:**
  - Longer and Projects: owner and admins only (`groups.may_manage`). The device must be one of the studio's guests now. Longer takes only a `removal.GUEST_FOR` choice. Projects keeps only names `band.songs` lists, at most 200, each through weblobby's `str`. lib/access.lua's own trust rules apply on the guest's computer as before.
  - Drawing Go: only an id `webdraw.id_ok` accepts, and only one the room's `webdraw.read` holds. Arrange-view drawings only.
  - Close: only a front tab whose file is in histhear's own cache folder (`/bandsync-hear/<hash>/look-<hash>/… , not synced).rpp`). A tab with a studio binding is never closed, whatever its name. Its save only writes that temp copy.
  - The nav `version` must be a plain `.json` name (dawview.action's rule). It is checked when written and again when read back. It is only used to pick a row that the topic already lists.
- No size limit or permission changed.

## Shared files, small hunks

- `lib/webui/call.js` (one title string), `lib/page_health.lua` (2 strings), `lib/mirror.lua` (1 log string), `lib/claimask.lua` (1 string), `lib/webnotes.lua` (1 string): words only. Each blob was built from HEAD plus my hunk, because rt-c6 and rt-c8 had uncommitted edits in them.
- `lib/weblobby.lua` (rt-c6 is also editing it): additive edits in `model`, `studio_info`, `people`, `people_act`, `projects_act` and `env`.
- Not touched: `lib/webui.lua`, `index.html`, `shell.js`, `tabs.js`, `notes.js`, `app.js`. history.js reads the nav topic itself, so tabs.js didn't need to change.

## Tests

- `tests/test_0_60_rt_c7.lua`. It covers:
  - the nav version: good, bad and read-back; paneldo's restore reaches `webenv.open` with it.
  - `is_point` with either slash, and never a studio project or a look-alike; `close_point` front-tab rules, a bound tab never closed, and the env flag.
  - the lobby's `close_point`: refused from another device, closed from this one.
  - drawings in `notes_model`: order, cap, a Mixer drawing with no place, only the needed fields.
  - Go on a drawing: refused remotely, an unknown or bad id, a Mixer drawing; otherwise cursor and track.
  - folder, drive and quiet on the studio model, never the path.
  - Longer and Projects: remote, member, unknown device, a non-choice, an expired guest from now, projects filtered, all; the topic's `sees`.
- Browser tests (stand-in server, headless Chromium, no devices opened):
  - `tests/rt_chathist_browser.mjs` gained drawings in All (Go sends `go_draw`, no Go for a Mixer one or on another device, the Everyone filter), the since grouping and back to flat, and the docked view opening the nav's version row (once per nav, not for an old nav).
  - `tests/rt_people_browser.mjs` gained Longer and Projects (sent values, ticks kept across a redraw, Every project, none for a member), the quiet note, Show folder names (kept per browser), the delete line in a browser and on another device, and the point's bar (Close sends `close_point`, no Share, no Close on another device).
- Run on a clean export of HEAD (`e785cde`) plus this package: `rt_people`, `rt_chathist`, `rt_ui1`, `rt_ui2`, `rt_ui3`, `rt_ui6`, `rt_ui9`, `rt_wp7`, `rt_notes`, `rt_askweb` and `rt_settings2` all ok.
- Updated for the wording: `test_0_60_rt_askweb.lua`, `test_0_60_rt_bounces.lua`, `test_0_60_rt_reopen.lua`, `test_0_60_rt_health2.lua`; live `askweb.py`, `wchist.py` h4.
- `python tests/run.py --no-luals` on that export: see the report.

## Live check (James)

```bash
python tools/live/live.py run wchist -k h5 -k h6 --on l --song "WC Checks"
```

| Key | Checks |
|---|---|
| h5 | The test song's oldest listed version (of the first three) goes through `dawview.action { restore = file }`, as the Project page's Restore this… does. REAPER's `web nav` and the page's nav topic name that version. A page that takes itself for the docked view (a stand-in WebView2 channel) shows History > Versions with that row open and its restores under it. The docked view opened. Nothing is restored. Skips without versions or a docked view. |
| h6 | The h1 story, then History > Playback's **Open this point in REAPER** at a frame before the tempo change. The point's tab comes to the front with no binding. The env topic says `front.point`. Studio shows "…a point from History…" with **Close this tab** and no Share. Close closes it (no point tab left), and the song's Live sync still runs. A cleanup closes any point tab left and brings the song back to the front. |

`wchist` h4 now presses "The whole project" (the label changed). `askweb` reads "Delete 2 of the project's 3 tracks…".

## Untested / left

- **No live run** (James runs h5 and h6).
- The version row opens only in REAPER's docked view, as tabs.js's nav does. A browser on this computer isn't moved by a nav.
- Close shows on the Studio tab, because History hides while no studio project is in front. If REAPER has the point's tab in front but Autostart isn't running, nobody answers the page and Close does nothing.
- A point tab that isn't in front isn't listed: Close only acts on the front tab.
- Drawings in All come with the `chat_notes` topic, so they show only for This project and This room, as the notes do. Go doesn't open the Project page; it moves REAPER's cursor.
- Show folder names is per browser (localStorage), not per computer as the panel's ExtState was.
- Wording: the remaining "song" words are code (identifiers, the `song` ids in HTML, the `'song history'` legacy route key in shell.js) and comments. Words that only reach `band.log` from modules outside the pages weren't swept beyond the ones listed.

## Review later (security)

- A studio card's `folder` (the last part of the studio folder's path) and `drive` (its cloud folder's name) are on the lobby topic, which a remote page with the studio's web token can read. Never the path itself. The panel showed them on this computer only.
- `close_point` saves the point's copy over itself before closing. It is a temp file outside the studio, rewritten by the next Open this point.
- Longer and Projects trust `groups.may_manage` on this computer, as the panel's buttons did. The guest's computer still checks who wrote the access list (lib/trust.lua).
