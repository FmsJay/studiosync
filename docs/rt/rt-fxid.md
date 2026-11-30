# rt-fxid: stable plug-in ids when mirror sets a chain

## The problem

Mirror set a track's chain (a band `fx` event) from plug-in blocks with no FXID lines, as the band sends them. REAPER then gave the new
plug-ins the old chain's GUIDs **by position**, whatever went there: after the band replaced ReaComp + Hop with ReaComp + ReaEQ, ReaEQ carried
the Hop's old GUID (rt-livechk's FX GUID sweep, `docs/rt/rt-livechk.md`). hops, offload and the libraries cache were made safe by hand
(`f46f3b6`, `e785cde`); this fixes the write.

## What changed

- `mirror.with_fxids(track_chunk, block, own)` (lib/mirror.lua, beside `fx_blocks`): the band's chain with an `FXID` line for each top-level
  plug-in, put where REAPER writes it (after the plug-in, before `WAK`; at the plug-in's end when it has no WAK).
  - A plug-in keeps the id of the song's plug-in at its place in the chain here when it's the same plug-in: `plugins.key` of its name, so a
    VST3 for the VST of the same plug-in, or another OS's form of it, still counts. That's what REAPER did for the same plug-in, and what knob
    memory, hops' `rec.of` and offload rely on.
  - Otherwise a new `reaper.genGuid` id. Never fresh ids for every write: a knob change rewrites the chain, and everything keyed by id would
    see all-new plug-ins.
  - `own`: this computer's own plug-ins (band_local_fx `for=` entries: Hops, translations, drum maps; the master's live mix) are not places
    and their ids are never handed out. So a song plug-in after a Hop lines up with the song's chain, which REAPER's by-place ids got wrong.
  - An id already used once (REAPER's next-FX id left two FX sharing one, rt-livechk bug 3) isn't given twice.
- `mirror.apply` kind `fx` calls it before writing the chunk.
- The master's live mix (SonoBus, ReaNINJAM, the live mix plug-in) now goes back **with its own FXID**. It was stripped because REAPER would
  have handed the live link's id to the band's first plug-in too; with every band plug-in carrying an id now, keeping it is what stops a
  collision. It's still found by name (`mirror.live_fx`), as before.
- `tests/fixtures/editreaper.lua`: the stand-in REAPER has `genGuid` (from its own GUID counter).

## Nothing goes out again

What a track sends and hashes is `mirror.fxchain`, which leaves FXID lines out (`FX_LOCAL`). A chain written with ids reads back and hashes
exactly as the band's, and as a chain REAPER gave ids to before this change: updating sends no track's plug-ins again, and no `mirror.HV` /
`sync.LEVEL` bump is needed. `tests/test_0_60_rt_fxid.lua` block 3 checks the read-back, the hash `apply` lands with, and the hash of an old
REAPER-id'd chain against a new one.

## Tests

- `tests/test_0_60_rt_fxid.lua`: the pure function (kept, new, own skipped, reordered, VST3 for VST, a JSFX, a duplicate id, longer chain, no
  WAK, empty chain, no chain, a container), `mirror.apply` over ReaComp + Hop (ReaComp keeps its id, ReaEQ its own; a knob change keeps every
  id), the hash, and the master's live mix keeping its id at the end. Block 2 fails with `with_fxids` as identity (the old write; checked).
- Live: `tools/live/sets/ld4.py` b5 now also checks, on the desktop after the laptop adds ReaEQ, that ReaEQ's GUID isn't the Hop's old one,
  the borrowed plug-in keeps its GUID, and no two plug-ins share one: `live.py run ld4 -k b5` after a release with this change.

## Untested / limits

- Plug-ins **inside a container** still get their ids from REAPER as before (shortcut noted in `with_fxids`): the container itself is one
  place and keeps or gets its id. Nothing keys a plug-in inside a container by id today.
- Matching is by place, as the recommendation says: the band deleting the first of A, B, C gives B and C new ids (different plug-ins at each
  place), as REAPER did. Lining up by name would keep them; not done, as knob memory reads by place.
- Not run in REAPER: that REAPER keeps an FXID it's given in a chunk (it does for hops' `put_block`, rt-livechk's scratch-tab test).

## Review later (security)

- None new: ids are written only into this computer's own track chunk; nothing received carries or sets them.
