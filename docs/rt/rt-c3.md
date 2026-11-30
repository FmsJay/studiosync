# rt-c3: claims by track id, region spans from REAPER's regions, removed tracks off the Claims list (2026-11-29)

Package C3 of `docs/rt/remaining-2026-11-29.md`. Committed on `realtime` only: nothing pushed, released, deployed or version-bumped. No
`sync.LEVEL`, `mirror.HV` or claims-file format change: the claims file already carried each track's id (`oids`, since 0.34), it just wasn't
read for judging. `lib/webui.lua`, `index.html`, the panel and `page_*.lua` untouched.

## Summary for James

- **A claim stays on its track through a rename or a reorder**, on every computer at once. Before, a claim was on a name: when someone
  else renamed a claimed track, the claim held on the new name only once the claimer's own Live sync had moved it in their file (and the
  soak, which doesn't run that, lost it). Now each computer finds the claimed track by its id in its own project and lists the claim under
  the name the track has there now. The old name still reads as claimed while no track has it, so a rename is still judged against the
  claim on the name before it (rt-claims "A track's rename and the claim on it").
- **A claimed region covers the region as it is now.** Its span was read from `session.json`'s marker list, which nothing keeps current
  since markers became objects (rt-sync3a). It now comes from the regions REAPER holds here (the marker objects, `lib/marks.lua`).
- **The web Claims list leaves out a claim on a track that isn't in the project any more** (Session > Who's here, and your own claims).
  The claim itself still holds until its owner drops it (a lasting one after 10 minutes, as before), so a track on its way back is covered.
- Every claim rule is as it was: Claims / Open / Driver only / Admins only, auto-claims, the ask (Release / Keep), refusals and grants.

## How it works

- **`sync.project_here(song, room, root)`** (lib/sync.lua): this computer's project for the song and room its Live sync runs, read once a
  second at most (or when REAPER's change count or track count moves): track names, `by_oid` (id -> name here), `oid_of` (name -> id), and
  the regions (`marks.read(proj, nil, true)`, a peek: nothing written or renumbered; nil on a REAPER without marker objects). Live sync's
  `claimask.tick` sets `sync.claims_here = { proj, song, room }`. Any other Lua (a script of its own such as StudioSync's Undo, a live
  check's probe) finds the tab bound to that song, room and studio (`band.binding`), looked for at most once a second. With no such tab
  claims go by name and spans by `session.json`, exactly as before.
- **`sync.authority`**: a track claim with an id found here is keyed by the track's name here (`who.tracks[<name now>]`, `name` = the name
  here, `stored` = the name in the claims file); newest-wins is unchanged. The claim's own name is an alias while no track here has that
  name. A claim on a track this project has by neither id nor name is taken out of `who.tracks` (what the web list, the track paint and
  `api.publish` read) and still answers `owner_of` / `is_claimed` through `who.track_of`. Region spans as above.
- **`sync.set_claims`** gives every track claimed by name alone its id from the project here (auto-claims, Claim selected, a Release's
  move to the asker), so new claims always carry ids and travel with them over the link.
- **Old claims files (migration):** a file with names only reads by name as before; its owner's Live sync gives each name its id
  (`sync.follow_claims`' existing "claimed before 0.34: find it by name, once"), and any later write (`set_claims`) does the same. Nothing
  needs converting by hand and no other computer has to update first.
- **`claimask.which`** names a track claim as the claimer's file has it (`stored`), which `claimask.remove` / `add`, the ask's key and the
  auto-claim touch match. The ask's words use that name too.
- **`sync.drop_gone_claims`** keeps your claim on a track renamed by someone that your file hasn't followed yet (found by id). Before, an
  auto-claim there was dropped at once if this ran before `follow_claims`.

## Files

- `lib/sync.lua`: `project_here`, the authority changes, `set_claims`' id fill, `drop_gone_claims`' id check.
- `lib/claimask.lua`: `which` (stored name, `track_of`), one line in `tick`.
- `tools/soak/node.lua`: one line (`sync.claims_here`, as Live sync sets it). New soak scenario `tools/soak/scenarios/claim-by-id.json`.
- `tests/test_0_60_rt_c3.lua` (new), `tools/live/sets/lkclaims.py` (c5-c7), this doc.
- Shared files: none of the listed ones (`StudioSync - Live sync.lua`, `lib/webui.lua`, `app.js`, `tabs.js`, `page_health.lua`) changed.
  `lib/websession.lua` and `lib/webui/play.js` didn't need to: both read `who.tracks`.

## Tests

- **`tests/test_0_60_rt_c3.lua`** on the stand-in REAPER: 1 a claim made by name gets its id; renamed and reordered by someone it stays
  Chilio's under the new name, the old name still reads claimed until the file follows, `which` gives the file's name and `remove` finds it;
  2 an old names-only file reads by name, migrates to ids, and a later track under the old name isn't the claimed one; 3 a region claim
  covers REAPER's region (40-60) and not `session.json`'s stale one (10-30), and falls back to the list with no project / another room's;
  4 a deleted track's claim is out of `who.tracks`, `webui.presence_model`'s list and `websession.claims_of`, and still holds; 5
  `drop_gone_claims` keeps an auto-claim on a renamed track and drops it once deleted. Knock-outs checked, each fails its part: no id lookup,
  no alias, no REAPER spans, gone claims kept in `who.tracks`, no id fill, no id in `drop_gone_claims`, `which` without `stored`.
- **`python tests/run.py --no-luals`** on a clean export of HEAD (ffc6db1) plus these changes: `fails 1`, which is
  `test_0_60_rt_nohold` ("git listed the Lua files (0)": an export isn't a git checkout); it passes in the worktree.
- **Soak:** `claim-by-id` passes as it says; with node.lua's `claims_here` knocked out (claims by name) it fails ("Kit is nil's").
  `python tools/soak/soak.py --scenario all`: 29 of 29 as they say; `--quick` and detcheck pass in the suite. The soak now judges with claims
  by id on every seed.

## Live checks (written, not run)

`tools/live/sets/lkclaims.py` (Claims room for each, Open after; needs rt-c3's build on every computer, else Skip):

- **c5** a claim survives a rename and a reorder by someone else: the desktop claims B (its file carries B's id); in Open the bandmate
  renames B to B2 and moves it above A; B2 is the desktop's on both; back in Claims the bandmate's fader move on B2 asks the desktop (Keep);
  the desktop's file names B2 with the same id.
- **c6** a region claim's span is the region REAPER holds: region R made at 10-20 s, moved to 30-40 s, claimed by the desktop: at 35 s the
  desktop's on both, at 15 s nobody's.
- **c7** a claim on a removed track isn't listed: the desktop claims C and deletes it; C leaves both computers' claims lists and the
  desktop's Session > Who's here page, and still reads as claimed on the desktop.

`python tools/live/live.py run lkclaims --on d,l --song "LK Checks" -k c5` (and `-k c6`, `-k c7`).

## Known limits

- **Region claims are still by region name** (a renamed region drops its claim; two regions of one name share one). Only the span reading
  changed; claiming a region by its marker id would be the same change as tracks', not asked for here.
- **Two tracks with one name** here: the id finds the right one for listing, but `can(user, name)` callers still pass names, so the two
  share whatever claim the name resolves to (as before).
- **The web Release button** sends the name shown (the name here). Your own file follows a rename within a pass (`follow_claims`), so a
  click in that second can answer "that wasn't one of your claims any more"; clicking again works.
- `claimask.which`'s words name the track as the claimer's file has it, which can be the name before a rename for a pass.

## Live run on 0.67.0 and the fix (lkclaims-20261129-214457)

- **c5 error** ("attempt to call a table value"): the check's own Lua. `(c.oids or {})[==[name]==]` reads as a call with a long string;
  now `[ [==[name]==] ]`.
- **c6 and c7 fail**: the live probes run in the dev hook's own Lua, where Live sync's `sync.claims_here` isn't set, so `project_here` found
  no project there and judged by names and `session.json`: the region at 35 s wasn't claimed (c6), and the deleted track stayed listed (c7).
  Live sync's own Lua (the look, the web page) was right. The same gap hit StudioSync's Undo and Redo, which run as scripts of their own.
  Fixed in the product: `project_here` finds the song's tab by its binding when `claims_here` doesn't name it. Test 3 covers it (fails with
  the lookup knocked out). Not re-run live.

## Review later (security)

- `oids` in a bandmate's claims file are read as lookup keys only (type-checked strings). A member could put another track's id under a
  name they claim and so claim that track under its real name; anyone can already claim any track by name (newest wins), so nothing new.
- `project_here` trusts `sync.claims_here`, set only by this computer's own Live sync.
