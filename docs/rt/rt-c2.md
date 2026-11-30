# rt-c2: markers and History (2026-11-29)

Package C2 of `docs/rt/remaining-2026-11-29.md`: History's preview with the marker objects then, the same marker numbers on every computer,
and History's Undo ask reworded. Committed on `realtime` only: nothing pushed, released, deployed or version-bumped (EXT_VERSION untouched).
`lib/webui.lua`, `lib/webui/index.html`, the panel and `page_*.lua` untouched.

## Summary for James

- **Marker and region numbers are the same on every computer now.** Each marker asks for a number (the one it was made with, or the one a
  person gave it). Two markers asking for one number (made at the same moment on two computers) are settled the same way everywhere: the one
  with the lower id keeps it, the other takes the lowest number free. A renumbering you do in REAPER goes to everyone; a number StudioSync
  moves to keep the rule is nobody's change and sends nothing.
- **History's Listen (and Open this point in REAPER) has the markers as they were at that point**, not today's: a marker renamed since has
  its old name, one made since isn't there, one deleted since is back, each where its beats were on the tempo map then.
- **Restore this point puts back markers changed since the point too.** Before, it only took away markers made since (the Restore's plan
  left out marker objects that still existed, as if they were a track's parts).
- **History's Undo ask** now says "X changed it after this: what they changed stays, unless this change changed it too." (it said
  "undoing it takes their change back too", which stopped being true with rt-sync2i's Undo from ancestry).
- **Update every computer together:** StudioSync level 16 (`sync.LEVEL`), hash version 15 (`mirror.HV`): a marker's number is in its hash.
  The first look after updating sends nothing for existing markers: each takes the number its room version has (see "Updating").

## Commits

| Commit | What |
| --- | --- |
| (see `git log --grep rt-c2`) | marker numbering (`lib/marks.lua`, the look's hook in `lib/look.lua`, `mirror.HV` 15, `sync.LEVEL` 16); History's preview markers and `histhear.settle` (`lib/histhear.lua`); the ask (`lib/webrestore.lua`); tests, soak scenario, live sets, this doc |

## The numbering rule (`lib/marks.lua`)

- **`num`** in a marker's state is the number it asks for. It's compared and hashed now (`marks.KEYS`), so it merges per field like a name.
- **`marks.numbers(list)`** (pure): per kind (regions and markers are numbered apart, as REAPER does), sorted by asked number then oid; each
  gets its asked number unless a lower oid took it; the rest, in that order, the lowest number free. A marker with no oid yet (made here, not
  looked at) keeps its own number and counts as taken.
- **Per GUID in the project's `BandSync.marks` ExtState:** `n:<guid>` the number it asks for, `p:<guid>` the number it was last read or put at
  here. Cleared with the marker.
- **`marks.read`** (every look, every apply): asks are `n:` (or REAPER's number the first time); a marker whose REAPER number isn't its `p:`
  was renumbered by a person, and asks for that now. Then `marks.renumber` puts every marker with an oid at the rule's number (those off it go
  first to numbers past every one, since REAPER refuses a taken number, then to their own), moving a region's render-matrix row with it; then
  `n:` and `p:` are written where they changed. The state's `num` is the ask, so a move made by the rule reads as unchanged.
- **`marks.apply`** writes `n:` from the version's number; the read at its end places it.
- **`marks.read(proj, nil, true)`** (peek): nothing written or renumbered (History's preview reads the song so; previewing never touches the
  project).

### Updating (hv 14 records)

A marker recorded under hash version 14 has a record hash without the number, so the first look after updating finds every marker
"changed". `marks.adopt` (called from `W.one` in `lib/look.lua`) takes such a record's version, when it reads as this marker but for the
number, as the marker's ask (`n:` = the version's number), re-records it and sends nothing; the next read moves REAPER's number there. Once
per record: a record already adopted holds this build's hash of the version. A K-OLD marker the room already has goes through `marks.anchor`
as before (its version's number lands with it).

## History

- **`histhear.markers_then(today, plan, entries, upto, tl, colour_in)`** (pure): from today's marker objects and the plan
  (`mirror.plan_restore`, settled): a version then replaces today's state, `false` drops it, an oid only in the plan (deleted since) comes back;
  numbered by `marks.numbers` (then's set). A point before any marker object (an older song before its conversion) keeps the old timeline's
  marker list then (`tl.markers`), as before.
- **`copy_at`** puts that list in `info.tl.markers` for the "then" slot; **prep** places each by its `at`: quarter notes (`beat = 1`) through
  `TimeMap2_QNToTime` after the map then is in, else seconds; with its number and colour (`band.color_in`).
- **`histhear.settle`**: a marker (`K-`) sits on no track, so it's no longer "left out" for want of a track `T-<its id>`. This also fixes
  Restore this point (it uses the same plan): markers changed or deleted since the point now come back.
- Not changed: the time lapse (`lib/webhistory.lua`) already shows marker objects as lanes of their own (rt-webchecks).

## The ask

`webrestore.undo_words`: "Undo <what>... Everything else stays; the undo goes to the others as a new change. X, Y changed it after this:
what they changed stays, unless this change changed it too." ("what you changed" when only you did). The panel's own MessageBox
(`lib/page_restore.lua:188`) still has the old words: the panel is being deleted (WP11), so it was left alone.

## Tests

- **New `tests/test_0_60_rt_c2.lua`:** 1 the rule (pure); 2 on a stand-in REAPER: a number asked for twice, the rule's move unchanged, a
  person's renumbering a change, a freed number going to the one that asked; 3 the look adopts an hv 14 record and sends nothing, a later
  renumbering goes; 4 `markers_then` (changed, made, deleted since, untouched; a number asked twice then), the old timeline's list before any
  object, `settle` keeping markers, prep placing beats on the map then. Knock-outs checked: without `marks.adopt` part 3 fails ("nothing
  goes out for it (1)"); with the old `settle` part 4 fails.
- **Changed:** `test_0_61_rt_marks` 1 (the number is hashed), 3 (a number asked for twice: the lower oid keeps it); `test_0_61_rt_beats` 6
  (hash version 15, level 16); `test_0_60_rt_ui3` (the ask's words, and that "takes their change back" is gone).
- **Soak:** the oracle (`tools/soak/node.lua`) compares marker numbers now (it dropped them since rt-sync3a), so every scenario and seed checks
  numbering converges. `markers-at-once` gets a check (Ja and Be numbered 2 and 3, Ce 3, everywhere); new `marker-numbers` (two markers
  asking for 2 made apart; a person's renumbering travels; the winner deleted, the loser moves down without its earlier move having been sent).
  Both fail with `marks.renumber` knocked out ("markers differ (James vs Bee)"); `marker-numbers` fails with the `p:` test knocked out.

## Live checks (written, not run)

- `tools/live/sets/sync3a.py` **f** (`--on d,x`): a marker added on each at one moment gets the same numbers on both, apart; LinuxBox
  renumbers its marker to 90, which reaches the desktop. Skips with "needs rt-c2's build" on an older lib. **e** now reads markers with
  `marks.read(P, nil, true)` (no writes) and doubles as the update check: no marker change goes out after updating to hv 15.
- `tools/live/sets/wchist.py` **h1** (`--on l --song "WC Checks"`): the prep's marker list has WC then and not WC now (the known limit is
  gone; it no longer accepts job.rpp's markers instead). **h4**: WC then is renamed after the point, and the Restore must bring it back as
  WC then.

`$env:X_IP="192.168.86.129"; python tools/live/live.py run sync3a -k f --on d,x` and `python tools/live/live.py run wchist --on l --song "WC Checks"`.

## Known limits

- **A person's renumbering and a bandmate's change to the same marker inside one look** (a fraction of a second): the bandmate's version's
  number is written as the ask and the renumbering is lost.
- **REAPER's I_NUMBER setter** (`SetRegionOrMarkerInfo_Value`) is what moves a number; checked on the stand-in only. Whether REAPER moves a
  region's render-matrix row with its number isn't known, so StudioSync sets the row at the new number and clears the old one.
- An older song with two markers of one number and kind: both keep asking for it; the rule numbers them apart everywhere.
- Mixed-version soak runs (`soak.py --old`) compare marker numbers only when the node's lib has `marks.numbers`.

## Review later (security)

- `n:`/`p:` ExtState keys grow by two per marker ever made here (cleared when StudioSync deletes it, not when a person does), as the oid map does.
- The number is bandmate data inside `marks.valid`'s existing bound (finite, under 1e12); `marks.numbers` treats an ask outside 0..999999 as
  none (lowest free), so REAPER's int is never overrun. A member can still ask any number in that range, which the rule places like any other.
