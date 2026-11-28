# rt-sync3a: markers and regions as objects, and the legacy readers dropped (2026-11-28)

rt-sync2's §12 Recommendations 3 and 8 (and rt-converge's Recommendation 9, second half). On top of 854453a (0.65.5). Committed on `realtime`
only: nothing pushed, deployed, released or version-bumped; `lib/webui.lua` and `lib/webui/index.html` (someone else's uncommitted edits)
untouched. One new lib file, `lib/marks.lua` (`lib/files.txt` gets it at release, `tools/make_index.py`).

## Summary for James

- **Every marker and region is its own thing now**, sent, merged and undone like a track or an item. The tempo map is still one thing (the
  "timeline"). Before, markers rode inside the timeline and the newest whole list won.
- What that fixes, each checked by a soak scenario that fails on 0.65.5:
  - a marker added on one computer while another changes the tempo: both stay, the marker on its beat (before, one of the two was lost);
  - markers added at the same moment on several computers: all stay (before, all but one computer's were lost);
  - a region renamed on one computer while it's moved on another: renamed and moved (before, one of the two);
  - StudioSync's Undo of a marker delete, with a bandmate's marker change in between: the marker comes back and their change stays.
- **Update every computer together.** This is StudioSync level 15 (event format 3): a computer on level 14 is below the floor, sends nothing
  and holds these changes until it updates.
- **Updating sends one thing per marker, once.** The first time each computer opens a song on this build, its existing markers get ids that
  every computer works out the same way, so two computers updating at the same moment don't double anything. The first one to look sends
  them; the others find them already there.
- **One thing you might notice:** a marker's number (the "1", "2" REAPER shows) is each computer's own again, as before rt-edits. A new
  marker asks for the sender's number, so they usually agree; two markers made at the same moment on two computers can end up numbered
  differently, and renumbering on one computer isn't sent. The render matrix (which tracks render a region) still travels.
- **History readers for very old changes are gone** (changes that carried their tempo map, `tm`, and the hash version 12/13 tolerances).
  Kept, because songs here still need them: reading a pre-beats item on today's map (Nostalgia holds 280 such items), and `after` (track
  places from before ranks: Nostalgia's 13 tracks have no rank yet).

## Commits

| Commit | What | Fails without it |
| --- | --- | --- |
| 148cd70 | markers and regions as objects: `lib/marks.lua` (new), hooks in `lib/mirror.lua`, `lib/look.lua`, `lib/judge.lua`, `lib/sync.lua`, `lib/undo.lua`, `lib/recall.lua`, `lib/band.lua`; the timeline is the tempo map alone; LEVEL 15, FORMAT 3; the stand-in REAPER's marker GUIDs and calls; the soak oracle; 4 scenarios; `tests/test_0_61_rt_marks.lua` (new); tests that pinned the timeline's markers changed | `test_0_61_rt_marks` 1-6; scenarios `marker-vs-tempo`, `markers-at-once`, `region-rename-move`, `undo-marker-delete` (all four fail on 0.65.5) |
| d04dc52 | the legacy readers go: `tm`, `retimed`, hash version 12/13 tolerances, a Restore's `map_of` for versions from before beats | (see "Removed", tests changed) |
| (this commit) | `tools/live/sets/sync3a.py` (new), this doc | |

## The object

`lib/marks.lua`. An oid `K-...`, kind `marker` (`mirror.KIND.K`). Its state is a table, merged field by field as a track's settings are
(`mirror.MERGES.marker = "merge_track"`):

| Field | What |
| --- | --- |
| `region` | 1 or 0 |
| `at` | its place, and a region's end, as **one** field (a move and a resize made at once never leave a region ending before it starts): quarter notes (`beat = 1`) where the project's timebase is beats (1, 2), else seconds; to 1e-6 (`beats.q6`) |
| `name`, `color` (`band.color_out`), `lane` (REAPER 7.62's ruler lane), `render` (the region's render row: track ids) | as `band.capture_markers` read them |
| `num` | REAPER's number where it was made: asked for when it's added here (`AddRegionOrMarker`'s wantidx), **never compared or hashed** |

- **Hash:** `mirror.hash("K\n" .. marks.line(state))`, every field but `num`. A tempo change moves a beats marker in REAPER and leaves its
  state as it was, so the tempo-maker's look sends nothing for it (as items since rt-sync2f).
- **Which REAPER marker is which:** markers carry no P_EXT, so each computer maps REAPER's own marker GUID (`GetSetRegionOrMarkerInfo_String
  "GUID"`, REAPER 7.62+) to the oid in the project's ExtState section `BandSync.marks`. A marker added by `marks.apply` is mapped on the spot.
- **The look** (`mirror.scan`, `mirror.quick_scan`) adds the markers to its objects every look (a song has few), after the quick look's
  `found` test (a marker change says nothing about what the hints missed on the tracks: one item edit made with a marker went a look later, a
  second Undo step, until that was moved). A marker gone since the last look is a `W.gone` candidate. `W.one`, `W.send`, `W.gone`,
  `W.refuse` and `W.put_back` treat it as any object; its permission name is "" with no place, which is what `can(me, nil, nil)` judged for
  the timeline (Driver only: the driver's; Claims: anyone's; Admins only: admins'). A refused new marker is taken off again (the timeline put
  the old list back).
- **Receiving:** `sync.readable` checks a marker's state as bandmate data (`marks.valid`: those fields only, sizes, finite numbers);
  `mirror.receive` and the judge treat it as any object; `mirror.apply` hands it to `marks.apply` (change by GUID, add, delete). Health's
  content code and buckets cover it (they read every record); heal, Restore and Undo from ancestry go through `mirror.revert` unchanged.
- **The timeline** (`lib/sync.lua`) is the tempo map and the project's settings. `TIMELINE_FORMAT` 7: its signature's second part stays,
  empty, so every reader of a signature works as before. A timeline change from before still lists markers: nothing reads that list.

## The conversion (an existing room's markers become objects)

1. **When:** the first time this build reads the project's markers (`marks.read`; the project's ExtState `BandSync.marks/converted` not set
   yet), whether a look or an incoming marker's apply reads first.
2. **Ids:** each existing marker gets `K-OLD<k>-<num>-<region>`: its REAPER number and kind, `k` counting repeats of the same pair in REAPER's
   order. Every computer that applied the same timeline holds the same numbers (the timeline carried them since rt-edits), so two computers
   converting at the same moment give each marker the same oid, and no marker is doubled. Markers made after it get `mirror.new_oid("K", user)`.
3. **Sending once:** the look sends a converted marker the room doesn't have yet (one version, no `base_ev`). One the room already has
   (another computer converted first) is anchored to the room's version (`marks.anchor`, from `W.one`, before anything is sent): equal, its
   record names that version; different (changed or deleted since, read here from an older file), the room's version is put in place. Two
   computers that convert in the same second each send a first version; the judge merges such first versions **from nothing**
   (`judge.settled`'s `opt.root`, `mirror.event_file`'s empty base for two `K-OLD` roots), so they are one version, and later changes merge
   on it as on anything.

Why REAPER's number and not a GUID or a place: a marker's GUID is each computer's own (each REAPER made its own copy of the marker), and a
place in seconds is read with each computer's float noise and moves with every tempo change. The number is what the old timeline made equal
everywhere, and it's what a person sees. Why not "no conversion versions at all" (a version every computer rebuilds from the last timeline):
that keeps reading the old timeline's marker list for good, and a late joiner with a fresh project would need it too. One version per marker,
once, then the log holds every marker like any object.

## Undo

- **Removed** (timeline-specific Undo that objects make unnecessary): the markers half of `sync.undo_timeline` (`mark_key`, `placed`, the
  "what T added goes, what it took away comes back" list logic, `timeline_differs` on markers), `mirror.time_on` (markers moved from one map
  onto another), the markers half of `sync.timeline_words`, `sync.timeline_carry` and the markers half of `sync.timeline_unsent` /
  `timeline_redo` (a marker of yours not sent yet when a newer timeline landed), `band.apply_markers` and `band.match_markers` (the whole
  list put in place by matching).
- A marker's Undo is Undo from ancestry (rt-sync2i): a creation's reverse is a deletion, a deletion's the version before, an edit's
  `undo.reverse` (where you both changed the same field, going back wins, as for a track's name).
- **Kept as it was, generalised:** rt-edits round 5's rule that an act whose marker a bandmate took away since is passed over (so the next
  press is the change before it) now reads the objects: `undo.step` passes over an act of marker changes only whose every marker is gone
  since (`undo passed`, as before).
- The tempo map keeps its timeline Undo (`sync.undo_timeline`, the map alone).

## Levels

- **`sync.LEVEL` 15**, **`band.FORMAT` 3** (a StudioSync on format 2 holds a marker change, or a timeline without markers, as too new).
- **`mirror.HV` stays 14:** no hash of any existing kind changed; a marker's hash is new and has no older form to tell apart.

## Removed: the legacy readers (d04dc52)

Checked first against every song in the Smiley Studios folder (the live test song and James's), by each object's newest version and whether
its track is still there:

| Song | Live objects held at a version from before | Needs |
| --- | --- | --- |
| LV Checks (the live test song) | none (2 tracks, hash version 14) | nothing |
| Nostalgia | 280 items, 13 tracks, 11 chains, 1 automation: format 1, hash version 7, no `tm` | the look's reading of a pre-beats version on today's map (`W.reads_as`), and `after` (no rank yet) |
| SS Test Project 112326 | 4 items with `tm` (made under 120 bpm, today's map 120), 9 tracks, 6 chains | the same reading on today's map gives what `tm` gave |
| Cross Test | 1 track, hash version 8 | `after` |

So:

| Removed | Lines (lib) | It did |
| --- | --- | --- |
| `mirror.legacy_beats` and its call in `plain_event` | mirror.lua -40 +6 (with the next two rows' mirror parts) | a format-1 version naming its map (`tm`, `tb`) read into beats by it; a hash version 12 item's fades read from shares (`beats.upgrade12`) |
| `beats.upgrade`, `beats.upgrade12`, `beats.near`, `beats.ends_off` | beats.lua -76 +2 | their maths |
| `W.reads_as`'s hash version 12/13 tolerances | look.lua -5 +3 | a record of version 12 or 13 re-anchored within 1e-7 quarter notes, or without a take's end stretch markers |
| the `retimed` merge rule (`event_file`'s `only_w` / `only_l`, `mirror.receive`'s `only_map` words) | | a side an older StudioSync sent as only a tempo map's move brought nothing to a merge |
| `mirror.revert`'s unmarked upgrade, `opts.map_of` (History's and the Restore page's), `page_restore`'s `map_of_now` | page_restore.lua -11 +2, histhear.lua -3 +2 | a Restore of a version from before beats placed it by the map it was made under (now its seconds land as they are) |

In all: 135 lines of lib out, 15 in. The markers' timeline code that 148cd70 took out (the markers half of the timeline's Undo, carry, redo,
heal, first look and apply; `band.apply_markers`, `band.match_markers`, `mirror.time_on`): `lib/sync.lua` -213 +69, `lib/band.lua` -104 +47
(of which `band.set_render` and `band.marker_at` are the parts kept), `lib/mirror.lua`'s `time_on` -6.

**Kept, and why:**
- `W.reads_as`'s reading of an unmarked (pre-beats) version on today's map: Nostalgia's 280 items and its automation are held at format-1
  versions. Without it the first look of Nostalgia on a computer that hasn't re-anchored sends all 280 again, and on one that has, the drift
  check ("this item wasn't the studio's version") puts all 280 back every session.
- `after` (tracks): Nostalgia's and Cross Test's tracks have no rank yet. Their places, the rank migration (`mirror.rank_room`, which goes by
  the studio's newest order list) and `mirror.track_hash` (which includes `after`: dropping it is a hash change for every track) all read it.
- `histhear.map_of` for History's **preview** (listening to a past moment): it places a version from before beats by the map it was made
  under. Display only (nothing is sent), and the preview's whole tempo plan and its tests (`test_0_60_rt_history2` 1-3, rt-p6) rest on it.
- History's display of an old timeline's marker list (`histhear`'s preview, `webhistory`'s time lapse, `recall`'s words): display only.
- `beats.seconds_on`, `map_qn`, `map_time`, `map_ok`: History's preview of a version in beats on the map then (`then_map`), not legacy.

## Tests

- **New:** `tests/test_0_61_rt_marks.lua` (parts 1-6 above); soak scenarios `marker-vs-tempo.json`, `markers-at-once.json`,
  `region-rename-move.json`, `undo-marker-delete.json` (each fails on 0.65.5's lib, run there with the same files: the marker lost, the tempo
  lost, a marker lost, the rename or the move lost, Cue still gone).
- **The stand-in REAPER** (`tests/fixtures/editreaper.lua`): every marker a GUID unique across the run's stand-ins; REAPER 7.62's per-marker
  calls by handle and by GUID (`GetRegionOrMarker(proj, -1, guid)`), `AddRegionOrMarker`, `DeleteProjectMarkerByIndex`; a number already
  taken refused (`SetProjectMarkerByIndex2`, `I_NUMBER`) or replaced by the next free one (adding), as REAPER does.
- **The soak's oracle** (`tools/soak/node.lua`) compares markers without their number, in one order by place, kind and name.
- **Deleted test parts** (each pinned the timeline's markers):
  - `tests/test_markers.lua` (all: `band.match_markers`)
  - `test_0_60_rt_converge` 11: "the case" (two timeline changes in History's rows); 23: a timeline change carries its maker's clock
  - `test_0_60_rt_edits`: the case "markers and regions renumbered"; the REAPER check's renumbering and older-format "seen" timeline; REAPER
    check F7's timeline-file stamps, "kept on top" and first-catch-up wait (rewritten as the object version); the "unsent" section's "kept on
    top" log lines for markers
  - `test_0_60_rt_crashsafe` 2: "a marker of yours goes out at once" through the timeline
- **Changed expectations** (the new behaviour is the point): `test_0_60_rt_converge` 23 (Cee's rename back and Bee's move both stand, "Cue"
  not "N1"; Bee's Undo of a rename Cee renamed again goes back, as Undo from ancestry does); `test_0_60_rt_edits` (marker changes counted as
  marker objects; the render matrix in the region's own change; the echo of SWS's colouring one change per marker; markers compared to the
  microsecond; a tempo change in place of a marker where a section was about the timeline files); `test_0_60_rt_nohold` and
  `test_0_60_rt_merge` (a region's change is its own object); `test_0_60_rt_colours` 5 (the default colour put back through `marks.apply`);
  `test_0_61_rt_beats` 6 (format 3, level 15); `test_0_60_rt_crashsafe` 1 (a timeline's markers aren't read).

## Gates

| Check | 854453a (before) | 148cd70 | d04dc52 (final) |
| --- | --- | --- | --- |
| `tests/run.py --no-luals`, local time | fails 1 (`test_0_60_rt_bigproj`, a timing check under load) | fails 1: `test_0_60_rt_drivebg` | fails 1: `test_0_60_rt_drivebg` |
| the same, `TZ=UTC0` | | | fails 1: `test_0_60_rt_drivebg` |
| `soak.py --scenario all` | (the 4 new scenarios fail on it) | 27 of 27 as they say | 27 of 27 as they say |
| long soak, 237 seeds at 150 edits, 8 procs, fresh clone (`range.py`) | 237 (rt-sync2k) | | **237 of 237** |
| soak `--quick`, detcheck (in run.py) | ok, ok | ok, ok | ok, ok |

**`test_0_60_rt_drivebg` is this desktop's, not this round's:** "ps: the job never finished" fails the same way on a fresh clone of 854453a
today (its PowerShell job hangs: PowerShell itself hangs on this desktop right now, as the memory note on a stuck drive says). Nothing here
touches Drive. Rerun it alone once PowerShell answers again.

`soak.py --scenario all`: 27 scenarios (the 4 new ones; `timeline-order.json` changed: its Bee no longer looks inside her edit, which since
markers are objects ran the deletion guard before the soak had noted her edit, and put the region back; its premise, two timeline changes
ordered, is moot now; kept for its end state).

The live checks weren't run against 0.65.5 to check the harness: the orchestrator's own live run (`live.py run floor`, then `sync2f`) held
the computers the whole round. `live.py sets` loads the set and lists its five scenarios.

## Live checks

`tools/live/sets/sync3a.py`, SONG "LV Checks", `--on d,x`: `$env:X_IP="192.168.86.129"; python tools/live/live.py run sync3a --on d,x`.
Each scenario first checks this build is on both computers (`lib/marks.lua` in the studio's `_tools/studiosync`) and stops at once with
"needs this build (rt-sync3a)" otherwise. Markers are named with the scenario's prefix and deleted after it; the tempo goes back to 120.

| | What | Pass |
| --- | --- | --- |
| a | LinuxBox cut off (Syncthing paused, link cut, inside the VM) sets the first tempo to 100; the desktop adds a marker at 20 s (quarter note 40 at 120) | the marker once on both, on quarter note 40, and tempo 100 on both |
| b | a marker added on each at one shared moment (`ctx.at_once`) | both markers, once each, on both |
| c | a region; LinuxBox cut off; the desktop renames it, LinuxBox moves it to 36-40 s | one region, renamed, at 36-40 s, on both |
| d | a marker, deleted on the desktop, then StudioSync's Undo there | the marker back at 44 s on both |
| e | every marker on each computer has its id (`converted` set) and a record that reads as it is; then a minute with nobody editing | no marker change from either; at most one first version of a converted marker per computer |

## Known limits

- **Marker numbers are each computer's own** (see the summary). A deterministic numbering would need a rule for two markers wanting one
  number (the one with the lower oid keeps it) plus telling a collision's renumbering from a person's: designed, not built.
- **Region claims** (`sync.authority`'s spans) still read `session.json`'s marker list, which only a computer on an older build kept
  current (true before this round too). A claimed region's span goes by that list.
- **History's preview and time lapse** show old timeline changes' markers and none of the new marker objects.
- **REAPER 7.62+ is needed for marker objects** (`GetRegionOrMarker`); on an older REAPER the markers aren't sent or received (nothing
  else is affected). Add-by-handle uses `AddRegionOrMarker` (7.72+), else finds the new marker by its number.
- **A marker's timebase** follows the project's (as automation does); REAPER 7's per-lane ruler timebase isn't read.
- **Crash-safe sessions** keep an unsent marker change as any object's (`mirror.restore_unsent`'s K).

## Review-later (security)

- `marks.valid` bounds a bandmate's marker state (known fields only, `name` 1 KiB, `render` 8 KiB, finite numbers under 1e12). A member can
  still add many markers; there's no count cap (as for items).
- A marker's permission is the timeline's (`can(me, nil, nil)`): no per-region claim protects a marker change.
