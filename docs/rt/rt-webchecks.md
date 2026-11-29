# Web page checks on real REAPERs (rt-webchecks, 2026-11-28)

The web pages' features that were built and tested only against stand-ins (backlog section 2: 2.11 history playback, 2.12 chat, 2.13
drawing; the Project page's edits, commit 68cc8d7; the Sheet and Beat pages, commit 2746c01), turned into live check sets for
`tools/live/live.py` and run on the laptop's real REAPER 0.66.1 in a scratch song of their own ("WC Checks", Smiley Studios, room Open).
None of these had a live record since 11-21 (`git log`, `docs/rt/*`).

## How the pages are driven (tools/live/sets/_web.py)

- Headless Chrome from the desktop (Playwright, the installed Chrome, fake media devices, `--mute-audio`): no camera, microphone or sound.
- The laptop's own page, as its own computer sees it: an ssh tunnel to its `127.0.0.1:47281`, and a small proxy on the desktop that writes
  the Host and Origin the extension expects of a page on its own computer (`webui_auth`). So the page is "local" there (what James's browser
  on that computer gets), no phone-link token is involved or printed, and nothing reaches the desktop's own web UI (the desktop's page, in
  two-computer runs, is its plain `127.0.0.1:47281`).
- Clicks and drags are real mouse input on the real page (canvas coordinates from the page's own `window.ssDaw` geometry); a colour box and a
  file drop are dispatched as the browser would. Results are read back from REAPER (through the dev hook) and from the files on disk.
- `WC_LOCAL_PAGES=sheet.js,...` serves those page files from this checkout instead of the computer's deployed copy: a page fix tried on the
  real REAPER before it's released (the report notes it).
- The song: `ensure_song` publishes "WC Checks" from the first computer of the run when the studio hasn't got it (Publish session, as
  `live.py song` does on the desktop), live audio muted and deafened first, room set to Open.

## Commands

```bash
# single computer (the laptop), any time:
python tools/live/live.py run wcedit  --on l --song "WC Checks"
python tools/live/live.py run wcsheet --on l --song "WC Checks"
python tools/live/live.py run wcdraw  --on l --song "WC Checks"
python tools/live/live.py run wchist  --on l --song "WC Checks"
python tools/live/live.py run wcchat  --on l --song "WC Checks"
# two computers, once the desktop is free (opens WC Checks on the desktop too; the two-computer scenarios and the ones that use the desktop
# when it's there):
python tools/live/live.py song --on d,l --song "WC Checks"
for s in wcedit wcsheet wcdraw wcchat; do python tools/live/live.py run $s --on d,l --song "WC Checks"; done
python tools/live/live.py song --on d,l --song "WC Checks" --close
```

b3's two-computer count-in: `python tools/live/live.py run wcsheet --on d,x --song "WC Checks" -k b3` (LinuxBox: `export X_IP=...`; the
laptop's REAPER has no audio device running).

## Results (0.66.1 as deployed; reports in `tools/live/reports/`, not committed)

Pass/fail is the deployed build's. "Fixed" = a commit here, not released: the orchestrator gates and deploys, then the set is run again.

### 1. History playback (rt-history2 checks 1-6): `wchist`, reports `wchist-20261128-214202.json` (h1), `wchist-20261128-212842.json` (h4)

| Check | Result |
|---|---|
| 1 Listen renders the moment: the map then | **pass**: rendered in StudioSync's own hidden background REAPER (`ready`, `tempo then`); its prep.lua puts 120 bpm back over today's 60. job.rpp and prep.lua kept in `reports/shots/*-hear-*` |
| 1 markers then | **fail, known limit** (rt-sync3a "Known limits"): the preview has today's markers (job.rpp: `WC then`, `WC now`; the prep's marker list empty). Checked last in h1 so the rest runs |
| 2 a deleted take on its beat | **left**: not automated |
| 3 track order then | **pass**: job.rpp has Take above Keys (Keys moved above it after the point). The master-automation half: **left** |
| 4 Restore this point | **pass**: the words mention the tempo map; after Restore 120 bpm and only `WC then`; History > Changes "Undo this change" on its row brings 60 bpm and `WC now` back |
| 5 phone (Safari) | **half**: the preview is served as `audio/ogg`. Safari on a phone: **left** (James's list) |
| 6 lapse | **pass**: "Tempo 120 bpm" at the point's frame, "Tempo 60 bpm" after; Listen played in the (muted) page, the playhead followed the audio, the lapse stayed at the point. **Fail, fixed 60550ea**: the last frame showed 68 lanes with 2 tracks in REAPER: each marker or region (an object since rt-sync3a) made an "(unnamed)" lane that never went |

### 2. Drawing (rt-draw2's ten checks): `wcdraw`, report `wcdraw-20261128-213715.json` (d,l)

| Check | Result |
|---|---|
| 1 Line, Box, Highlighter | **pass**: mouse drags on the laptop's Project page; each file in the panel's form (`line`/`box`/`marker`, 2/2/13 points, yellow 0xfff04dff, pink, `webdraw.valid`), on the desktop's disk 1.9 s later and on the desktop's page. The panel's own look over REAPER's arrange view: **left** |
| 2 Undo x3, Redo x2, a new drawing greys Redo | **pass** (put-backs keep their first time) |
| 3 Eraser then Undo | **pass** |
| 4 the other computer's Undo; an admin's Eraser | **pass**: the laptop's Undo takes only its Line; the desktop (owner) erases the laptop's Line, then its Undo leaves that gone and takes its own Box |
| 5 the Mixer's own pile | **pass** |
| 6 phone | **left** (the S23 over adb, or a touch drag in an emulated `record.html`: not built) |
| 7, 8 share notes | **left** (a screen share between two computers) |
| 9 History's Mixer row | **pass** (unticking Drawings on the Mixer page takes it off History) |
| 10 Undo after Live sync restarts | **pass**. **Found, fixed 148b8fd**: closing the song logged `ERROR in hops.on_exit: ... bad argument #1 to 'GetProjExtState' (ReaProject expected)` |
| round 2 (Syncthing paused 11 min) | **left** |

### 3. Chat (rt-chat2): `wcchat`, report `wcchat-20261128-213902.json` (d,l)

| Check | Result |
|---|---|
| 1 DM + @mention | **pass**: on the desktop's disk within a second (real Syncthing); the desktop's chip shows "@", opening the DM clears it. A third person's disk: not checked |
| 2 channels | **pass**: made, renamed, archived (on the desktop's disk in 2-4 s); Live sync refuses a message into the archived channel. **Fail, fixed 3af497c**: the box stayed open after Archive until another pick (passes with `WC_LOCAL_PAGES=chat.js`) |
| 3 a DM file, link only; Save | **pass**: nothing under the DM's `files/` on either disk; the desktop's card; Save writes the same bytes to Received files |
| 4 with B's REAPER closed | **left** |
| 5 programs refused | **pass**: `.exe` refused on the page; MZ bytes named `.wav` refused by Live sync; nothing left behind |
| 6 Studio chip | **pass**: `_band/chat/files/<key>` on the desktop's disk in 4 s, same SHA-256 |
| 7 phone + File; 150 MB | **left** |

### 4. Project page edits (68cc8d7): `wcedit`, reports `wcedit-20261128-213323.json` (d,l), `wcedit-20261128-214504.json` and `-214739.json` (e5)

| Check | Result |
|---|---|
| move (onto another track), trim both edges, split | **pass**: undo points "StudioSync web page: move item" etc.; on the desktop |
| mute, colour, No colour | **pass**: muted 0.7 s after the click, on the desktop 0.2 s after that |
| one Ctrl+Z undoes each web edit | **fail, fixed 4526d8a**: Ctrl+Z (StudioSync's Undo) after the page's split, or REAPER's Edit > Undo (e6), deleted the item outright on both computers ("3 change(s) brought back"): a web edit doesn't move Live sync's edit count, so it joined the act before it (the item's insertion, within ACT_KEEP) |
| markers and regions | **pass**: + Marker, dragged, renamed (the page's prompt), + Region over the item, region dragged; on the desktop |
| View sends nothing; no `edit` flag refused | **pass** |
| a bandmate's claimed track (Claims room) | **pass on the second run**: the move asked James and went back to A in 39 s with nobody answering. **The first run differed**: `ok` with no ask, and the item stayed on the laptop's B, the track reading "B (yours, not sent)". See Open |
| snapping off; phone tap/long press; fixed lanes | **left** |

### 5. Sheet and Beat (2746c01): `wcsheet`, report `wcsheet-20261128-214059.json` (d,l), then s4 and b3's

| Check | Result |
|---|---|
| sections from regions, saved to `sheet/<user>.json` | **pass** (bars 1, 3, 5; ids `r:WC Verse:1` ...; saved 2.0 s after the last key) |
| a later version wins; Use this version | **fail, fixed 890a9e4**: after Use this version the file, the topic and "Edited by you" said yours, but the box kept the other version (the button kept the focus). Passes with `WC_LOCAL_PAGES=sheet.js` alone and between two computers (s4: the laptop's words on the desktop's page 0.3 s after leaving the box; the later desktop version wins on both with the laptop's kept under it; Use this version puts the laptop's back on both) |
| teleprompter | **pass** |
| Beat page, stopped | **pass** ("3.3", "WC Chorus", "Next: WC Verse", the third dot lit) |
| Beat page playing: the page's beat is REAPER's | **pass** on the desktop: page minus REAPER 1-19 ms (REAPER's position carried to the page's moment on the link clock) |
| synced count-in | **pass**, desktop and LinuxBox together: Starting together 5..1, Count-in 4 3 2 1 half a second apart, Playing; each 0.10-0.11 s after its computer's `fire` |

The laptop's REAPER has no audio device running (`Audio_IsRunning` 0): Play does nothing there, so b2/b3 skip with that reason. Past the Beat
page's map (`MAX_BEATS` 6000, about 50 minutes at 120) the count-in shows only "1" (`ssBeat.countin` doesn't go on past the map as `where`
does): seen at 5000 s, not fixed.

## Bugs found (each with its failing check)

| Bug | Check | Commit |
|---|---|---|
| A web page's edit joins the act before it: one Undo of a page's split deleted the item | wcedit e1, e2, e6; tests/test_0_60_rt_edits.lua | 4526d8a |
| `hops.on_exit` reads a closed tab: an error in the log at every song close | wcdraw d10's log; tests/test_0_60_rt_hoptry.lua | 148b8fd |
| History's lapse: a lane per marker or region | wchist h1, wcdraw d9; tests/test_0_60_rt_history.lua | 60550ea |
| Sheet: Use this version didn't show the chosen version | wcsheet s2, s4; tests/test_0_60_rt_songsheet.lua | 890a9e4 |
| Chat: an archived channel's box stayed open | wcchat c3; tests/test_0_60_rt_chat2.lua | 3af497c |

`python tests/run.py --no-luals` ends `fails 0`; `tools/free_names.py` ok.

## After the next deploy

```bash
python tools/live/live.py song --on d,l --song "WC Checks"
python tools/live/live.py run wcedit  --on d,l --song "WC Checks"            # e1, e2, e6 should pass now
python tools/live/live.py run wcsheet --on d,l --song "WC Checks" -k s       # s2, s4 without WC_LOCAL_PAGES
python tools/live/live.py run wcchat  --on d,l --song "WC Checks" -k c3
python tools/live/live.py run wchist  --on l   --song "WC Checks"            # h1's lanes (its markers check stays the known limit)
python tools/live/live.py song --on d,l --song "WC Checks" --close
```

## Open

- e5's first run: a web move onto a track James claimed (Claims room) answered `ok` without an ask and was kept aside on the laptop
  ("B (yours, not sent)"); the second asked as designed. lib/claimask.lua `web_ask` predicted no ask while mirror.watch didn't send it.
  Worth repeating a few times before reading anything into it.
- History's preview places today's markers (rt-sync3a's known limit).
- Left: rt-history2 2 and 3's master automation; rt-draw2 6-8, the panel's look, round 2; rt-chat2 4, 7 and 150 MB; the Project page's phone
  parts and snapping off.
- "WC Checks" stays in the studio as a scratch song (as "LV Checks" does); its tab is closed on all three computers. Every scenario takes its
  tracks, markers, regions, sheet files, drawings, chat messages, channel and Received-files copy away. Syncthing left three
  `~syncthing~*.json.tmp` in the song's drawings folder on the desktop (drawings made and removed within seconds); Syncthing tidies those.

## Security, review later

- `_web.py`'s proxy makes a computer's page look local to it (Host and Origin rewritten, through an ssh tunnel): test tooling on the desktop's
  loopback only; anyone using it already has ssh to that computer.
