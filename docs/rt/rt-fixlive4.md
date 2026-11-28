# rt-fixlive4: a grey stand-in brought back by StudioSync's Undo stays grey (2026-11-28)

Live check e4 of `tools/live/sets/sync2e.py` on 0.65.4 (desktop + LinuxBox): LinuxBox deletes Gtr while the desktop records a take on
it, with LinuxBox's Syncthing paused and its media folder read-only; LinuxBox's StudioSync Undo brings Gtr back with the take as a grey
stand-in (`Gtr|2.00+16.00~`); after the resume the audio file is on LinuxBox, but the item stays grey for over 4 minutes
(`tools/live/reports/sync2e-20261128-131629.json`).

## Root cause

StudioSync's Undo and Redo run as scripts of their own (`StudioSync - Undo.lua` / `Redo.lua`), each in its own Lua state. When the Undo
brings a deleted track back, `mirror.revert` notes what the track holds (`contents_owed`: the items and parts `lib/evindex.lua` knows on
it) in `sync.contents_due`, for Live sync's next receive pass to judge and land, and to try again each pass while one can't land
(rt-sync2c). That table lived in the Undo script's Lua state and was gone when the script ended: Live sync's receive never saw it.

So the take, recorded on LinuxBox as "gone with its track" when its change came in while Gtr was deleted, was only ever put back by
the heal. Phase 8 (0.65.4) runs that heal at once when a caught-up bandmate's content code differs: it ran seconds after the Undo, the
take's audio wasn't there, `mirror.apply` made the grey stand-in and returned "later", and a heal isn't run again for the same codes for
`mirror.HEAL_AGAIN` (300 s). The audio arriving changes no code, so nothing tried again within the check's 4 minutes. On 0.65.2 the heal
came only after a minute of differing, by which time the audio was there, so the take landed whole (the pass in
`sync2e-20261128-082846.json`); the cause was the same, only the timing hid it. (Phase 7 isn't what changed it; phase 8's heal at once is.)

The soak never showed it: its computers run `undo.step` in the same Lua state as their receive, so the table reached it.

## Fix

- `sync.owe_contents(proj, oids)` (`lib/sync.lua`): appends the oids to a non-persisted ExtState per tab, `contents due <proj>`, the same
  way the Undo's ask reaches Live sync (`undo ask <proj>`). `mirror.revert`'s `contents_owed` (`lib/mirror.lua`) now calls it.
- `sync.receive` takes that ExtState in (and deletes it) beside its own `sync.contents_due`; from there it's the existing path: judged,
  landed, and an item whose audio isn't here yet stays due and is tried again each pass, landing on its stand-in once the file is there.
- The soak (`tools/soak/node.lua`, `step`) now runs undo.step with a `sync.contents_due` of its own, as REAPER does, so the soak can no
  longer hide this class.

## Test

`tools/soak/scenarios/undo-standin.json`: James's Syncthing paused 18-80 s (link up), James deletes Gtr while Bee records a take on it,
James undoes at 30 s; the check wants Gtr back with both items on every computer and no stand-in; the undo probe after it. Without the
`lib` fix (HEAD's `lib` with this commit's `node.lua`): fails, `doubles:James: a stand-in left on Gtr`. With it: passes.

## Gate

- `python tests/run.py --no-luals`: fails 0, local time and `TZ=UTC0` (see the report for the counts).
- `python tools/soak/soak.py --scenario all`: 22 of 22 (the 21 before plus undo-standin).
- `python tools/soak/soak.py --quick`: 7 of 7.

## Live

Not run: the fix is on the undoing computer's side (LinuxBox in e4: its Undo script writes the ExtState, its Live sync reads it), and
LinuxBox runs the deployed 0.65.4. After a release, `python tools/live/live.py run sync2e -k e4 --on d,x` should end with
`Gtr|2.00+16.00` on both, nothing grey.

## Bug 5 ("(yours, not sent)" copy beside the brought-back track, seen on 11-27's runs)

Not the same cause: it's on the desktop, which doesn't run the Undo and receives the track's return in Live sync as usual. The take is
taken back off "(yours, not sent)" only when its kept note (`mirror.kept_aside`) was made, which the track deletion skips for an item
marked unsent at that moment (`mirror.unsent` / `unsent_elsewhere`); the take then lands again from its version and the kept copy stays.
That's the likely path (the take sent, then flagged unsent again before LinuxBox's deletion landed), not confirmed: the reports carry no
desktop log. Not seen on 0.65.4's run. Not fixed here.

## Part 2 (the coordinator's two follow-ups)

### 2a. Every stand-in on the due list (commit 627ca96)

A stand-in made by the heal (or a put-back, or anything but the receive's own retry) waited for the next heal for the same content
codes, up to `HEAL_AGAIN` after its audio was there. Now `mirror.apply`, whenever it leaves a stand-in (audio not here; not for
StudioSync's Undo, `no_standin`), notes the item's id with `sync.owe_contents`. Live sync's receive then judges it every pass and it
lands on its stand-in as soon as the file is there; once the judge's answer is something else (a deletion), that lands instead and
takes the stand-in. `HEAL_AGAIN` is unchanged.

`sync.owe_contents` now keeps each id once and only the newest `sync.OWED_MAX` (2000): a waiting stand-in notes its id on every try,
and in a tab Live sync doesn't run in nothing takes the list in. An id dropped past the cap is still found by the heal.

Tests: `tools/soak/scenarios/heal-standin.json` (undo-standin with the Undo's `contents due` taken away right after it, so the take
comes back only by the heal at once, grey) fails at a46a9fd ("a stand-in left on Gtr") and passes with it.
`tests/test_0_60_rt_fixlive4.lua` parts 1-2: the list (once each, the newest kept), and `mirror.apply` owing a stand-in, not the Undo's.

### 2b. The look's notes from an Undo, Redo or Restore (second commit)

`mirror.revert` and `mirror.apply` also left two notes in Live sync's own tables, lost the same way when they run in an Undo or Redo
script or the panel (a Restore): `mirror.order_owed` (the studio's track order put back at the end of the next look: a folder's track
an Undo brought back otherwise left its child out of the folder on that computer, rt-sync2f's 9018) and clearing `mirror.last_act`
(what the next look finds isn't the rest of the act before the Undo). Now `mirror.owe(proj, "order" | "act")` writes them to a
non-persisted ExtState per tab, `look owes <proj>`, two words at most (each once, so nothing grows), and `mirror.take_owed`, called by
`mirror.watch` as it starts its act (`lib/look.lua`), takes them in and clears it. The writers: `mirror.revert` (act; order for a track
put back in a ranked room) and `mirror.apply` (order, for a track placed while playing). The look and the receive's own
`mirror.order_owed` writes (Live sync's state) are unchanged.

The soak now runs undo.step and its Restore with fresh `sync.contents_due`, `mirror.order_owed` and `mirror.last_act`
(`tools/soak/node.lua`, `own_state`), as REAPER's own Lua states would. With that, `tools/soak/scenarios/seed-9018.json` fails
without this commit ("after Bee's undo ...") and passes with it. `tests/test_0_60_rt_fixlive4.lua` part 3: owed once each, taken in
and cleared by the look.

### Gate (part 2)

Each commit: `python tests/run.py --no-luals` fails 0 local and `TZ=UTC0`, run one at a time; `python tools/soak/soak.py --scenario
all` all as they say (23 after 2a, 23 after 2b). After 2a the first runs failed only `tools/ears` with `MemoryError: std::bad_alloc`
(scipy / OpenBLAS: the machine had 0.7 GB free while the coordinator's gate ran); `tools/ears` alone passed 14 of 14, local and UTC.

## Limits

- `contents due <proj>` keeps at most `OWED_MAX` ids; a dropped one waits for the heal.
- Live checks not run (the coordinator's gate and range.py hold the machine). The fixes act on the computer that undoes; LinuxBox
  needs a release with them before e4 can show it.
