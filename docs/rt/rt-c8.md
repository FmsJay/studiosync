# rt-c8: small sync and Health items (2026-11-30)

Package C8 of `docs/rt/remaining-2026-11-29.md`, plus the load guard's blind spot from `docs/rt/rt-livechk.md` bug 1.

## Summary for James

- **A plug-in Undo inside the 5 s crash guard now goes through by itself.** It used to say "do it again". It now says the chain "waits a
  few seconds ... goes back by itself", and Live sync puts it back once the gap has passed. While building it I found that the guard never
  worked for Ctrl+Z at all: the Undo action runs in its own script, which didn't know when the band's chain had landed. It does now.
- **Health names whose changes are held** by the version floor ("Cee's changes are held: their StudioSync is older ...").
- **A damaged event file heals at once.** When the folder's copy doesn't read, the direct link's inbox copy is read instead, and the inbox
  keeps it until the folder's copy matches.
- **The release check refuses** a hash (`mirror.HV`) or event format (`band.FORMAT`) change since the last release unless `sync.LEVEL` rose too.
- **The live tool writes automation as a person does**, and a new check (`sync2f f9`) keeps the old script-made case covered.
- **The load guard now sees a reload of the same file.** It watches for the undo history emptying, or the applied marks going back to the
  file's.

## What was built

### 1. Plug-in Undo retried after `FX_SET_GAP` (rt-sync2i Recommendation 2)

- `lib/mirror.lua`: `mirror.fx_set(key)` / `mirror.fx_set_when(key)`. When the band's chain replaces a track's chain, the time also goes
  into ExtState (`fx set <proj><oid>`, not persisted). `will_wait` and `apply` read the later of the two. **Bug fixed along the way:** the
  Ctrl+Z / Ctrl+Shift+Z actions (and the live checks' eval hook) run in their own Lua state. Their `mirror.fx_set_at` was always empty, so an
  Undo from Ctrl+Z replaced a chain seconds after the band's had, which is what the guard exists to stop (the RS5K crash, 0.59.14).
- `mirror.revert`: a waiting object is counted by `wait_one`. When every waiting object is a chain held only by the gap (stopped, tab in
  front) and the caller set `opts.gap_retry`, it returns a 4th value `{ at, oids }` and the words "N plug-in chain(s) wait a few seconds (a
  bandmate's chain just landed on that track, and REAPER needs a moment between two): they go back by themselves then". Otherwise it says
  "do it again" as before.
- `lib/undo.lua`: `undo.step` sets `gap_retry` for an Undo (not a Redo), and writes `undo retry <proj>` = `{ key, step, oids, at, tries }`.
  `undo.tick(proj, cfg, b)`, called from `claimask.tick` (Live sync, every 0.1 s, beside the bar's Yes), carries it out once `at` has passed.
  It runs `undo.step` with `opts.retry`:
  - `undo.retry_act` rebuilds the act with only the waiting chains, so the waiting chain isn't skipped because the first press's changes
    already name every row of the act (`undoes_all`);
  - it runs only if your newest act is still that act, or the press that took part of it back; anything of yours since, and nothing happens;
  - it doesn't ask again (the press was already answered);
  - it uses the press's `step` as its `act`, so one Redo takes back both;
  - at most `undo.RETRIES` (3) presses; a retry more than `RETRY_LATE` (60 s) late (Live sync wasn't running) is dropped.
- Shared files: `lib/claimask.lua` (one line in `claimask.tick`), `lib/mirror.lua` (above, small).

### 2. Health row for held changes (rt-floor Recommendation 5)

- `lib/sync.lua`: `sync.receive` notes, per sender, the newest time of a change of theirs held by the floor and of one with a level that
  wasn't (`sync.held_seen`). `sync.held_users(me)` returns the senders whose held change is newer than their last landed one, and that
  receive met in the last `HELD_FRESH` (300 s). A held file that's deleted or trimmed drops out that way. Reset when the floor rises.
- `lib/page_health.lua` (small additive edit, after the `update floor` row): a yellow `held <names>` row, at the floor only: "Cee's changes
  are held: their StudioSync is older than the studio's (level N), so nothing they change reaches anyone. They need to update StudioSync;
  what they changed meanwhile goes out then." Built in Live sync's Lua state (the web Health page), where `held_seen` lives.

### 3. The inbox copy when the folder's copy doesn't read (rt-sync2j Recommendation 2)

- `lib/direct.lua`: `direct.read_event(cfg, dir, f)` returns the folder's copy decoded, or else the inbox's (with `cfg` nil, any studio the
  link started, as `direct.path`). This costs nothing extra when the folder's copy reads.
- Used by `mirror`'s `plain_event`, `lazy_state` (a light event's state) and `light_event`, and by `sync.receive`'s read of each file. An
  id asked for by `needlist.want_id` therefore heals on the pass after the bandmate's copy lands, not after `UNREADABLE_SECS` (600 s).
- `direct.prune` removes an inbox copy only once the folder's copy is **the same bytes** (`band.read_raw`), not merely present. Before, a
  damaged folder copy made prune delete the good inbox copy within 10 s. An inbox copy that never matches still goes after `KEEP_SECS` (a day).

### 4. `tools/release_check.py` and the floor (rt-floor Recommendation 2)

- `levels()`, `levels_at(root, tag)` (`git show`), `floor_problem(now, was, tag)`. Against the previous release in `index.xml` (its tag
  `v<top>` must exist): `mirror.HV` or `band.FORMAT` changed and `sync.LEVEL` didn't rise, so the check refuses. Skipped when git or the
  tag can't say. `tools/test_release_check.py` `test_floor`.

### 5. `LV.env_add` as a person does (rt-fixlive2 Recommendation 1)

- `tools/live/lua/live.lua`: `vol_env(p, name, make)` now runs 40406 (show volume envelope) also when the chunk lookup's envelope isn't one
  the track counts. That's what a person's first point does. `LV.env_add(p, name, pts, "script")` keeps the old way.
- New live scenario **`sync2f f9`**: Drums' points written the script way, then a 110 bpm marker at 2 s. Every computer must keep them on
  QN 0/8/16/24 (`mirror.realise_envs`), and only the timeline goes out. f1/f6 now use the person's way.

### 6. The load guard and a reload of the same file (rt-livechk bug 1)

Design: REAPER runs no defer callback during a load (ld1 a1), so `busy()` can't fire, and the same file keeps the tab's name. A load
does leave two marks, read each tick once settled (`lib/loadguard.lua`):

- **The undo history empties.** `Undo_CanUndo2` and `Undo_CanRedo2` both nil where one wasn't. An Undo all the way back still has its
  redo, so it doesn't count.
- **The applied marks go back** (`sync.marks_moved`, rt-fixlive2's check, read through `package.loaded.sync`, so nothing without sync
  loaded). The file lacks a change this session applied. This catches ld1 a2's case, where an edit from a script follows the load in the
  same call and refills the history.

Either one starts the settling over. Live sync then logs "was loaded again in its tab", `loadguard.loads` counts it, and
`mirror.on_open` sees the new count. It costs two cheap calls a tick plus one ProjExtState read per room the tab receives. Limit (a
`shortcut:` comment in the code): a reload of a file saved after every change here, with no undo history before it, is still unseen. Nothing
differs then. A false positive costs one settle (≥1.5 s) and a log line; `mirror.on_open` still needs its own evidence (no old track
left, or marks moved) before it treats a look as an opening.

## Tests

- `tests/test_0_60_rt_converge.lua` part 40: Bee's chain lands on James's computer. The fx time is wiped from the Lua state to stand in
  for the Ctrl+Z script, then James presses Undo: nothing is replaced, the words say it waits, and a retry is recorded. `undo.tick` does
  nothing before the gap and acts after it (James's knob back, Bee's kept), on Bee's computer too, once only. The Redo then takes it back
  as one act. `undo.retry_act` is also tested pure.
- `tests/test_0_61_rt_floor.lua` part 6: `held_users` names Cee and Old; Cee updates (a level-11 change lands) and drops out; a held
  change not met for `HELD_FRESH` drops out.
- `tests/test_0_60_rt_c8.lua` (new): `direct.read_event` (no link, no inbox copy, inbox copy, folder copy that reads), `direct.prune`
  keeping the inbox copy until the bytes match, and `mirror.event_file` / `light_event` / lazy state reading the inbox copy.
  `sync.receive`'s use is checked by its source line only.
- `tests/test_0_60_rt_setup_load.lua`: a reload seen by its history emptying (not by an undo all the way back), and by the marks going back
  after a script's edit refilled the history. `tests/fixtures/bigreaper.lua` gains `Undo_CanUndo2`.
- `tools/test_release_check.py` `test_floor`.

## Live sets for REAPER (not run here)

| Key | Checks |
|---|---|
| `live.py run sync2i -k i5 --on d,x` (or `d,l`) | Undo of a chain within 5 s of the bandmate's chain landing: words say it waits, then the chain goes back on every computer by itself and the desktop's log has the carried-out Undo. Skips if the press came more than 5 s after the landing (run again) |
| `live.py run floor -k f4 --on d,x` | f4 now also waits for the desktop's web Health (`/api/state`) to show "LiveCheck's changes are held". The row stays up to 300 s after the clean-up deletes the test file |
| `live.py run ld1 -k a2 --on d,l` (or `d,x`) | unchanged set: its "was loaded again in its tab" check should now pass |
| `live.py run sync2f -k f9 --on d,x` | script-made automation follows a tempo change on every computer; only the timeline goes out |
| `live.py run sync2f -k f1 -k f6` | re-run: these now make the envelope as a person does |

## Untested / limits

- A Redo that hits the gap still says "do it again" (a Redo of part of an Undo finds the next Undo; retrying it would redo the wrong
  thing).
- A bandmate's change to the chain between the press and the retry isn't asked about again: the retry reverses onto what's held then (the
  merge keeps theirs where it's theirs alone).
- The retry runs from `claimask.tick`, which needs Live sync running in that tab; the Ctrl+Z script alone leaves the retry for it.
- The prune's byte compare reads both copies once per arrived file (every 10 s pass until it goes).
- The load guard's history signal is blind when REAPER stores undo history in the project (Preferences option): the history comes back
  with the file. The marks signal still applies.

## Review later (security)

- `undo retry <proj>` and `fx set <key>` are plain ExtState, which any script in this REAPER can write. A forged retry can only run
  StudioSync's own Undo for an act of yours that is still the newest. A forged `fx set` time can only make a chain wait a few seconds.
- `direct.read_event` trusts the inbox copy as much as the folder's. Both are bandmate data, checked by the same `readable` / `good` tests
  after the read.

## Live fixes (0.67.3 runs)

- **floor f4 failed** ("desktop's log doesn't say LiveCheck's StudioSync is older"). The log line was there on the first try (03:59:48,
  `[live LV Checks]`); the Health row wasn't, within 60 s, and the retry then failed on the log line, which is said once per sender per Live
  sync. Cause of the missing row: every tab's Live sync is a Lua state of its own and the web Health is built by the one whose tab is in
  front, while `sync.held_seen` lived only in the state of the tab that received the held change. Fix: `sync.held_note` shares what each
  receive meets through a studio-wide ExtState (`floor held <root>`; written when something new is met, or a held change is met again 60 s
  after the last write), and `sync.held_users(me, root)` reads it merged with its own. Cleared when the floor rises. f4 now uses a fake sender
  of its own each run (`LiveCheck<n>`), so a retry is told again. Test: `test_0_61_rt_floor` 6 reads the row from a second "tab" (an empty
  `held_seen`).
- **sync2i i5 never reached the retry**: the bandmate's chain reached the desktop seconds late and the check's round trips ate the rest of the
  5 s, on three runs. The press now runs in one eval with `mirror.FX_SET_GAP` widened to 30 s in the hook's own Lua state for that press
  only (put back in the same eval). Live sync's gap stays 5 s and carries the retry out by itself about 30 s after the landing. The note
  says how long after the landing the press came.
- **i5 again on 0.67.3: "-1.0 s after the chain landed", and "changed here since".** Not a product bug. The check waited for the bandmate's
  knob, but shared controllers (lib/controllers.lua) show a knob within ~50 ms over the link, long before the band's chain lands; -1 meant no
  landing time yet, and the press during the preview read the chain as changed here. A knob change also never starts the gap: the landing
  finds the chain already reading the same, so nothing is replaced (rightly, no plug-in reloads). i5 now has the bandmate add ReaDelay (not
  previewed) and waits for the landing time in ExtState, read from the hook's own Lua state as Ctrl+Z's script reads it. Live run
  `sync2i-20261130-042235`: **pass**. The press came 1.0 s after the landing and waited; Live sync carried it out at 04:22:11; ReaComp
  went and Bee's ReaDelay stayed, on both computers. That also shows C8's shared landing time works in REAPER from another script's state.
