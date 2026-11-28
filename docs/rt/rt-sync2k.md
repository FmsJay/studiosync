# rt-sync2k: phase 9, shape: object records and the look as a module (2026-11-28)

rt-sync2's phase 9 (`docs/rt/rt-sync2.md` §5d, §9) and §12 item 10. On top of fa301d8 (0.65.4). **A refactor: no hv, level, wire or
format change**, nothing deployed, released, pushed or version-bumped; `lib/webui.lua` and `lib/webui/index.html` (someone else's
uncommitted edits) untouched. `lib/files.txt` not edited (it lists the two new files at release, `tools/make_index.py` globs `lib/*.lua`;
`band.lua`'s loader finds them through `package.path` as it does `judge`, `rank` and the rest).

## Summary for James

- Nothing you can see changes. `lib/mirror.lua` is 1,834 lines shorter: the look (what decides what goes out and what's put back) is its
  own file now, and every per-object flag StudioSync keeps lives in one place.
- One small fix comes with it: when a tab closes, everything StudioSync noted about that project's tracks, items and plug-ins goes too.
  Before, a new tab that REAPER happened to open at the same memory address could inherit the old tab's notes (the bug class commits 29,
  33, 44 and 46 fixed one table at a time).

## Commits

| Commit | What |
| --- | --- |
| 5bd8f0f | `lib/objrec.lua` (new): one record per project and object; `mirror.unsent` its first view; the look's sweep (`mirror.sweep_unsent`) drops the whole record of an object neither here nor known; `tests/test_0_60_rt_objrec.lua` (new) |
| f473652 | `drift_seen`, `drift_put`, `asked_of` as views (`mirror.drifts`, a count per project, stays its own table) |
| a05f768 | `auto`, `print_quiet` |
| 705db73 | `sessions`, `reopened`, `anchor_seen`, `said_outside`, `copied` |
| 999975d | the chain notes: `fx_seen`, `fx_knobs`, `fxk_ok`, `fx_set_at`, `fx_readback`, `fx_loading`, `fx_load_knobs`, `fx_open_text`, `fx_quiet`, `fx_quiet_presets`, `fx_last`, `fx_doubt` (four comments said `oid ->` or `chain ->`; they say `proj .. oid ->` now, the key they have) |
| bd9ac50 | `kept_new`, `track_seen`, `gone_why`, `previewing` |
| e52b371 | `kept_aside` |
| 7337023 | a closed tab's records go: the look's sweep of closed tabs (`mirror.item_states`) calls `objrec.drop_project`; objrec test part 4 |
| b8b841e | `lib/look.lua` (new): `mirror.watch` and `W.*` moved out whole (a pure move) |
| 7d288ad | each `W.*` reads `w.x` directly; the four-line unpacks go (13 parts) |
| d969d8c | §12 item 10: the sender-side timers under one heading in `lib/look.lua`, with 5b's rule |
| (this doc) | docs/rt/rt-sync2k.md |

## Line counts

| File | Before (fa301d8) | After |
| --- | --- | --- |
| `lib/mirror.lua` | 7,258 | 5,424 |
| `lib/look.lua` | (none) | 1,857 |
| `lib/objrec.lua` | (none) | 52 |

## 1. `lib/objrec.lua`

`local recs = require("objrec").new()` near the top of mirror.lua (`mirror.objrec` for the look and tests). Each per-object table is a view:
`mirror.unsent = recs.view("unsent")`, and so on for the 29 tables keyed `tostring(proj) .. oid` (list in the commits above).

- `recs.view(field)`: the field's table, the same key shape as before.
- `recs.get(proj, oid)`: the object's record, `{ field = value }` across every view, or nil.
- `recs.drop(proj, oid)`: every field of the object goes. Called by the look's sweep for an object neither in REAPER nor known to the band
  (it cleared only `unsent` there before).
- `recs.drop_project(proj)`: every field of each of the project's objects goes. Called when the look finds a tab closed.

**Where this differs from §5d's sketch, and why.** §5d said `P[proj][oid]` records with a metatable view over the old key shape. Two
things made that the wrong build:
1. The old key can't be split back into `(proj, oid)` reliably. Tests use plain strings as projects (`"P1"`, so `"P1I-2"`), and a pointer's
   printed width differs by platform (`userdata: 0x55d4...` on Linux and Mac, 16 fixed digits on Windows). A split that guessed wrong
   would scatter one object's fields.
2. A metatable costs a function call on every read. The quick look reads these flags for every object it looks at, and walks `unsent`,
   `auto` and `reopened` every pass. `pairs` must also keep its exact order, because detcheck compares every byte against the commit before.

So a view is the field's own plain table, registered in the store. An object's record is its row across those tables, and the lifecycle
(drop an object, drop a project) is in one place, which is what §5d was for. `held_back` (already `tostring(proj) -> { oid }`) and the
per-project tables (`drifts`, `looks`, `edit_seen`, ...) stay as they were.

**Callers converted:** none needed it, since every view is the same table it was. The two new drops are the only new callers. `tests/*`
that replace a table (`mirror.unsent = {}`, `mirror.anchor_seen = {}`) still work: mirror reads `mirror.<name>` every time, so the test's
table is the one used. The store's drops just don't see it.

**Keys that run past the oid** (`anchor_seen`: oid + known hash; `copied`: oid + event id + hash) are taken by `drop_project`, but not by
an object's `drop`.

## 2. `lib/look.lua`

- `look.install(mirror, P)` defines `W`, `mirror.W`, `mirror.watch` and everything that lay between them in mirror.lua: the quick look's
  side (`look_dirty`, `look_commit`, `flagged` ...), `mirror.user_edited`, `undo_top`, `counting_writes`, `print_want`, `has_takes`,
  `refusal_words`, `test_drift`, `guard_say` and the tables there. It runs at the same point of mirror.lua's loading where that code was,
  with mirror's own locals it uses passed in `P` (20 functions plus `beats`, `rank` and `recs`). So `StudioSync - Live sync.lua`, the tests
  and `tools/soak/node.lua` call `mirror.watch` and `mirror.W` unchanged. A mirror loaded again (`package.loaded.mirror = nil`, as some tests
  do) installs its own, as before.
- The body is `install`'s, left unindented so it reads, and blames with `-w -C`, as it did in mirror.lua.
- **Unpacks gone:** `W.others_claims`, `keep_held`, `credit`, `bus_note`, `order`, `put_back`, `propose`, `send`, `refuse`, `one`,
  `prints`, `gone` and `remember_holds` each lost their four lines; every free use of an unpacked name is now `w.<name>`. That's 13 parts,
  not §5d's 12; `W.each`, `W.past_preview` and `W.reads_as` never had the unpack. A scope-following rewrite did it, so a name a part declares
  itself keeps its own local (`W.order`'s `local moved_set`, `W.order`'s inner `local band`, `W.send`'s `local playing, holds`). No part
  assigned an unpacked name, and only `watch` itself (between parts) and `W.order` (at its end) assign `w`'s unpacked fields. So reading
  `w.x` where a local copy was read gives the same value.

## 3. The sender-side timers (§12 item 10)

They're at the top of `look.install`, under the heading "The sender-side timers", with 5b's rule ("a timer may decide when something
happens, or whether this computer sends. It never decides which version anyone holds"):

- `SESSION_SECS` 30
- `EDIT_SECS` 30
- `ACT_SECS` 2.5
- `ACT_KEEP` 70
- `FX_LOAD_SECS` 60

The values are unchanged. Their old places in mirror.lua now hold a one-line pointer. `FX_SET_GAP`, the crash guard's wait in `apply`, stays
where it was: it's a wait on receive, not a send decision.

## Tests whose reach changed

Only one test changed: `tests/test_0_60_rt_claims.lua` line 283, a source check of W.send's auto-claim line.
- It reads `lib/look.lua` now instead of `lib/mirror.lua` (b8b841e).
- The line it looks for is spelled `if w.opts.sent and w.edited ~= false then pcall(w.opts.sent, o, name, ev) end` (7d288ad). It was
  `opts.sent`, from the removed unpack.

The assertion's meaning and message are unchanged. No other test's assertions were touched.

## Gate

- **`python tests/run.py --no-luals`** at d969d8c: `fails 0` in local time.
  - With `TZ=UTC0`, the first run had one failure: `test_0_60_rt_bigproj`'s "quick look after one MIDI note changed" took 35.0 ms against
    a 31 ms strict budget. A rerun of the whole suite gave `fails 0`, and the test passed 4 of 4 on its own under UTC.
  - Every intermediate commit passed its touched tests, check_locals, free_names and compile_check. The suite ran in full at 7337023,
    b8b841e (after the claims reach fix), 7d288ad and d969d8c.
- **`python tools/soak/detcheck.py --against fa301d8`**: identical after every commit, on seeds 1-4, and on seeds 1-6 for the unpack
  commit (60 edits each).
- **`python tools/soak/soak.py --scenario all`**: 21, 21 as they say.
- **Long soak** (`range.py . --procs 8`, from a fresh clone of d969d8c): 237 seeds, 237 passed (as before).
- **Timing** (`test_0_60_rt_bigproj`'s own measurements, and `test_0_60_rt_drivebg`'s wall time): medians of 4 runs each, the fa301d8
  tree and this one run one after the other.

| Measure | fa301d8 | d969d8c | Change |
| --- | --- | --- | --- |
| a look with nothing changed (ms) | 128.8 | 124.2 | -4% |
| a look after one edit | 201.0 | 203.5 | +1% |
| colour parity's look | 18.8 | 15.7 | -17% |
| quick look, nothing changed | 17.5 | 19.0 | +9% |
| quick look, one item moved | 21.0 | 19.0 | -10% |
| quick look, one MIDI note | 24.5 | 26.0 | +6% |
| editing tick p95 | 7.5 | 8.5 | +13% |
| idle tick median and p95, caught-up pass, mirror.root | same | same | |
| memory (MB) | 110.1 | 110.0 | 0% |
| drivebg wall (s) | 25.5 | 25.5 | 0% |

  The quick looks and ticks are measured in whole milliseconds by `os.clock`, so they move by a step of 1 ms (5-13% at these sizes) either
  way from run to run: colour parity's -17% and the moved item's -10% are the same noise. Nothing here moves beyond it. The look now reads
  `w.x` where a local copy was read, one table read more per use, and drops the 30 table reads each part made on entry. If the UTC
  bigproj miss recurs, this is the first place to look.

## What I couldn't move, or left

- **Records keyed by `(proj, oid)` structurally**: not done, for the reasons in section 1.
- **Dropping a record when the judge says the object is gone and it isn't in REAPER** (§5d's wording): wired only where the look already
  knew that, in `sweep_unsent`, which runs for objects with an unsent flag. Doing it for every record each pass would walk every object's
  record every look. And deciding it from the judge's answer would change when flags clear, which is a behaviour change, not a refactor.
- **The prefix loops** over `gone_why` (W.gone, the opening's reset), `unsent` (Live sync's outbox, `mirror.waiting`, `flagged`) and
  `reopened` are unchanged. Converting them to a per-project call would need the split from section 1. They behave as before.
- Locals that mirror.lua now only passes to the look (`perm_name`, `keep_track`, `new_act` and others) stay in mirror.lua. Moving them was
  outside "behaviour unchanged, one module per step" and saves nothing at run time.

## Untested

No live REAPER check (none was needed for a refactor). James runs the full live regression after release. Worth watching there: closing a
tab and opening another in the same REAPER session. That tab's look starts with no notes from the closed one; before, it could have
inherited them at the same address.

## Review-later (security)

None new. `objrec` holds no data that wasn't already kept, and nothing received reaches it differently.
