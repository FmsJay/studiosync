# Live checks for L1-L4 of the 11-29 triage (rt-livechk, 2026-11-29)

docs/rt/remaining-2026-11-29.md section 1, groups L1-L4: things built but never checked in REAPER. Each group is now a set for
`tools/live/live.py`. All four sets ran on the real computers: desktop d, laptop l, LinuxBox x, StudioSync 0.66.12, in "LV Checks"
(Smiley Studios). Live audio was Deafened with Mute me on everywhere, checked before every scenario. Nothing was saved. Every test track,
recorded file, scratch tab and fold was taken away again. Reports are in `tools/live/reports/` (not committed).

Sets: `tools/live/sets/_ld.py` (shared), `ld1.py` (Loading), `ld2.py` (People), `ld3.py` (Follow), `ld4.py` (Borrow a plug-in).

```bash
X_IP=192.168.86.129 python tools/live/live.py run ld1 --on d,l,x     # or ld2, ld3, ld4; -k a2 runs one scenario
```

## Results

### L1 Loading and opening: `ld1`

Reports: `ld1-20261129-191659.json` (a0, a1), `-192537.json` (a4, a5, a7), `-193033.json` (a6), `-193234.json` (a2).

| Scenario | Result |
|---|---|
| a0 studios with no project open: the web lobby | **pass** on the laptop, with an empty tab of the tool's in front. The lobby lists Chilio and Smiley Studios, Home lists the studio's projects, and looking opens nothing. It can't run on LinuxBox: the lobby is Autostart's, and Autostart is off there (Q7) |
| a1 the load guard's busy signal during a big load | **pass, with a finding.** tools/bigproject.lua's project (150 tracks, 520 JS plug-ins, 4,000 items) loaded in its own tab in 2.8 s on the desktop and 1.9 s on LinuxBox. **No defer callback ran during either load**, so `loadguard.busy()` (GetCurrentProjectInLoadSave) can never fire on Windows or Linux (bug 1) |
| a2 reload under Live sync | **fail (bug 1).** The laptop's song tab was loaded again from its own file, with an edit made straight after. The outcome was right: no deletion went out (one change sent, the edit), the eight tracks came back by catch-up, and the edit reached everyone. But Live sync never logged "was loaded again in its tab": the guard didn't see the reload |
| a3 REAPER's start with three studio tabs | couldn't automate: it needs a REAPER restart, which this set may not do |
| a4 peak builder: audio device closed, tab behind | **pass** on the laptop (device closed, its song tab behind WC Checks): peaks were built 6 s after the desktop's take, with no modal box (the laptop kept answering). LinuxBox has its device running, so REAPER's own builder is left to it there; with the take off screen it had no peak file after 180 s (bug 2). That half is now a note, not a check |
| a5 peak files out of syncing | **pass**: `(?d)*.reapeaks` is line 2 of `.stignore` on the desktop and the laptop, and line 4 on LinuxBox (after its `_debug` lines, before anything let through). The once-per-studio purge ran on the desktop and the laptop, not on LinuxBox (Autostart off) |
| a6 the web Project page's waveform after a take | **fail (bug 2)**: the laptop's take was on the desktop's page within 1-4 s, but stayed a flat line for 120 s. The desktop had **no peak file** for it: media there, audio device running |
| a7 24-bit WAV | **pass**: reaper.ini `reccfg=65766177180001CC` on the desktop and the laptop, and the song records `ZXZhdxgAAQ==` on all three. LinuxBox's default for new projects is unset (Autostart off) |

### L2 People: `ld2`

Reports: `ld2-20261129-193713.json` (p2, p3, p5), `-193845.json` (p4), `-194027.json` (p1).

| Scenario | Result |
|---|---|
| p1 read stays read | **pass**: LinuxBox posts in This room. When the desktop's own page opens Chat (This project), the room's count goes to 0 at once, Home's count drops, and both are still 0 20 s later. A second message read from the Studio conversation clears the room and the project too. The restart half isn't run (no restarts); the seen keys are kept ExtState |
| p2 your computers folded | **pass**: after Mine too on both sides, both read "yours" 13 s after the second press. LinuxBox's copies of the devices files list each other in `same`. LinuxBox reads one person, labels James-Laptop "James (James-Laptop)", and its Online now has one James entry with all seven places of both computers under it |
| p3 read on one, read on all | **pass**: with the computers folded, LinuxBox posts and the laptop's page reads it. The laptop writes `_band/seen/James-Laptop.json`, and the desktop's count drops 19 s later without its own page |
| p4 no Ask to join | **pass**: with the computers folded, the desktop's invite topic leaves James-Laptop out of `people` and has LinuxBox in `inside`. Asks made anyway are refused ("LinuxBox is in LV Checks already", "James-Laptop is one of your own computers"); nothing was sent |
| p5 Online now | **pass**: LinuxBox with LK Checks and LV Checks open shows once on the desktop's Home, with both places. The "also" goes 50 s after LK Checks closes, and LinuxBox leaves Online now 50 s after its last studio tab closes (the stand-in for quitting REAPER) |

The receiving side of rt-people 5 can't be reached from a page any more: the sender refuses first (p4), and the rules allow no real
ask outside the test studios and LinuxBox. That side is "an ask for project T to someone whose other computer is in T: no Join bar".

### L3 Follow: `ld3`

Reports: `ld3-20261129-194624.json` (f1, f4, f5), `-195042.json` (f2, f3), `-195436.json` (f6).

| Scenario | Result |
|---|---|
| f1 follow a person | **pass**: the desktop picks LinuxBox while LinuxBox plays at 5000 s. It says "Connecting to LinuxBox..." and Following 1.1 s later, playing at 5002.46 s against LinuxBox's 5002.82 s (read one after the other). LinuxBox stops; the desktop stops 0.6 s later, both cursors back at 5000 |
| f2 both of James's computers as one | **pass**: with the computers folded, the desktop's song behind and the laptop's in front, LinuxBox following "James" goes to the laptop. When the desktop plays, the follow moves to it in 2.1 s, and LinuxBox plays and stops with it. By design the follow stays on its computer until another of the person's computers plays (follow.active): the song tab coming to the front alone doesn't move it |
| f3 Record together | **pass**: LinuxBox records (track output only: silence, never an input). The desktop, following with a track armed, records on the same timeline: its take starts 2.15 s into LinuxBox's and ends within 0.07 s of LinuxBox's end. With "Record with them" off it plays along ("... 61 ms after the planned moment") and records nothing. Every recorded file was removed |
| f4 the exact view | **pass**, with the laptop following LinuxBox: the view (99.9-129.9 s), vertical zoom 8 and top track (V20 at 0 px) are all the same on the laptop. The MIDI item LinuxBox opens opens in the laptop's MIDI editor and closes with it |
| f5 pause on your own scroll | **pass**: a vertical scroll on the desktop pauses the follow ("Paused: LinuxBox"). LinuxBox's view is no longer followed, but its play and stop still come. After Resume it's Following again and back on LinuxBox's view |
| f6 the web | **pass**: the Play page's Follow list has LinuxBox (and the laptop), and there are no Start/Record/Stop together buttons. With Project page > Follow > Watch LinuxBox, LinuxBox reads the desktop's status `watch`, and the canvas follows two of LinuxBox's arrange views from the link within the hook call's round trip (under a second) |

About f3's 2.15 s: the leader pressed REAPER's own Record, so nothing was planned ahead, and a follower starts from where the leader's
playhead is when its cue lands. The follower's take therefore misses roughly the leader's first two seconds. That is as designed
(rt-follow 1), but worth knowing.

### L4 Borrow a plug-in: `ld4`

The desktop borrows; the laptop owns "VST3: VowelMorph (PortableWorkstation)", which only the laptop has installed. Reports:
`ld4-20261129-200851.json` (b1), `-201356.json` (b3, b5), `-201808.json` (b2, b4).

| Scenario | Result |
|---|---|
| b1 the ask: toast and bar, Deny, Allow | **pass**: the ask reached the laptop's page (tryask) and its panel's bar ExtState. Deny ended the desktop's try ("James-Laptop said no"); asked again, Allow loaded it, and 2,131 knobs reached the desktop's Try tab |
| b2 Add to track | **fail (bug 3).** Pressed while playing, nothing changed until Stop. Once stopped, VowelMorph was in the desktop's chain in front of the Hop, not loaded there. But the desktop then logged "vowelmorph (portableworkstation) wasn't added to the track: it didn't go into the chain": the try never became a borrowed hop |
| b3 a knob reaches the owner's copy | **fail**: stops at b2's bug, before the knob |
| b4 deleting the Hop is Stop | **pass**: the desktop removes its Hop by hand. The laptop's hidden track goes 0.8 s later, band_local_fx no longer names the Hop, no hop record is left, and the desktop says "... its StudioSync Hop was removed from ...". A new try whose hidden track the laptop deletes ends on the desktop with "James-Laptop stopped it" |
| b5 the band's chain change re-adds the Hop | **fail**: stops at b2's bug |
| b6 >48 KB state, print fallback, installed since | couldn't automate. None of the laptop-only plug-ins has a big state (none is a sampler). The print fallback needs a print made on the laptop, whose audio device is closed. "Installed since" needs a plug-in installed on the desktop |

## Product bugs found

1. **The load guard never sees a reload** (`lib/loadguard.lua`, L1 a1 + a2). The guard knows a tab loaded again only through `busy()`
   or the tab's name changing. a1 shows that no defer callback runs during a load on Windows or Linux, so `busy()` can't fire. Reloading
   the same file (File > Revert, opening the same .rpp again) keeps the name. So `loadguard.reloaded()` stays false, the "loaded again"
   line never comes, and rt-guard's "next look is a first look" never starts for a reload. In a2 no deletion went out anyway: the
   catch-up from the file's saved mirror state put everything back. Evidence: report `ld1-20261129-193234.json`; the laptop's log has no
   "was loaded again" line, only "1 change(s) went to the others" (the edit) and "57 changes from the others". A possible signal is
   `GetProjectStateChangeCount` going backwards or the track count jumping while not settling. Not fixed: it needs a design choice, in a
   file of rt-setup's.
2. **No waveform for a bandmate's new take while the audio device runs** (`StudioSync - Live sync.lua` ~line 1623, L1 a6). Live sync
   asks for peaks for landed media only when `reaper.Audio_IsRunning() ~= 1`, and otherwise leaves them to REAPER, which builds them
   when it draws the item. A take that isn't on screen in REAPER (off screen, or in a tab behind) then has no peak file, and the web
   Project page draws it flat for good. Evidence: the desktop had no peak file for the laptop's take after 120 s (media there, device
   running; report `ld1-20261129-193033.json`), and the same on LinuxBox after 180 s. With the device closed, the laptop built them in
   6 s. A likely fix is to drop the `Audio_IsRunning() ~= 1` condition (lib/peaks.lua builds a step a tick, one take at a time). Not
   done: Live sync.lua is a shared file other agents are in.
3. **Add to track left the try un-borrowed** (`lib/hops.lua` `put_block`, L4 b2). **Fixed here, one line, with a test.** The owner's
   block goes in front of the Hop without an FXID line, so that REAPER would give it one. REAPER doesn't: an FX with no FXID takes
   **the next FX's id**, so the new plug-in and the Hop shared one GUID. `borrow_in` then found the Hop at the plug-in's place, logged
   "wasn't added to the track: it didn't go into the chain", and never converted the try. Shown in a scratch tab on the desktop with a
   stand-in missing VST3 in front of a StudioSync Hop. Without an FXID, both FX read the Hop's GUID; with a fresh FXID, the two differ.
   The fix gives the block a new id (`reaper.genGuid`) before its WAK line. `tests/test_0_60_rt_borrow.lua` now expects that id: it
   fails on the old code (2 FXIDs, not 3) and passes on the new. Live re-check after the next release: `live.py run ld4 -k b2 -k b3 -k b5`.

## Harness fix (live.py)

A Lua chunk over about 8 KB never ran on LinuxBox: ssh's command line was cut at 8,094 characters, so the eval script got no dev folder
and waited 10 minutes on a lock it could never take (`/.evallock`). Chunks over `ARG_MAX` (6,000 base64 characters) now go on stdin to
LinuxBox and, for the laptop, as a file copied beside the hook (PowerShell's `-File` didn't read stdin over ssh). Short chunks go as
before, so a runner with the older eval scripts keeps working. The bash eval script also says no answer at once when its folder is
missing.

## Couldn't automate, and why

- L1 a3, REAPER's start with three tabs: needs a REAPER restart (the set may not restart one).
- L1 a2's ".rpp opened again" half: only the File > Revert style (the same file into the same tab) is run.
- L2 p1's "still 0 after a restart": no restarts. The receiving half of rt-people 5: the sender refuses first, and no other real ask is
  allowed.
- L4 b6: a >48 KB state (no laptop-only sampler); the print fallback (the laptop's audio device is closed, so no print is made there);
  "installed since" (needs installing a plug-in on the desktop). b3's new print on the owner, for the same reason.
- The "hear it" halves of L3 and L4 belong to tools/ears runs (Q2).

## Left on a computer, needs a person

- **LinuxBox is blocked by a REAPER box I caused**: "Save project lv_empty.rpp before closing?" (Yes / No / Cancel). A scratch-tab
  experiment for bug 3 added a track to this tool's empty tab, and `LV.close_empty` then closed it with 40860, which asks. The later
  experiment on the desktop loaded the empty file over the tab first and closed clean. **Press No** on LinuxBox's box: it closes the
  scratch tab without saving, and the close loop goes on. Cancel would ask again, up to 19 more times. I may not click or key on any
  screen, so this waits for James or the orchestrator.

## Review later (security)

- `_ld.fold` writes "my computers" on the desktop and the laptop for a scenario and puts back each list exactly as it was.
- ld1 a1 writes tools/bigproject.lua's project into `<resource>/StudioSync/tests/bigproject-ld1` and removes it after.

## Untested

- ld1 a2's assertions after the reload: the catch-up put the tracks back on the laptop, but only one file shape was tried (a song file
  with no tracks and a stale EXTSTATE).
- ld4 b2, b3, b5 can't pass until a release carries the put_block fix.

## Sweep: FX GUID lookups after a chain write (11-30)

REAPER gives plug-ins that arrive without an FXID line the old chain's ids by position (proven in a scratch tab: ReaComp + ReaEQ set
over ReaComp + Hop, and ReaEQ read the Hop's GUID). Mirror sets the band's chains that way. Every place in `lib/` and the top-level scripts
that finds a plug-in by its GUID:

| Lookup | Verdict |
|---|---|
| hops: `rec.hop` (tick's put-back and deleted-by-hand checks, `stop`, `long_link`) | **fixed** `f46f3b6`: `hops.hop_at` checks the name too |
| hops: `put_block` (a borrowed block) | **fixed** `83be99d`: its own FXID |
| hops offload: `rec.held` / `band_fx_held` after the band replaces the chain (`keep_offload` re-hold, hand back) | **fixed**: the old held states matched the band's new plug-ins by id. Re-held from the band's chain, and nothing put back over a changed chain (test in test_0_60_rt_borrow) |
| libraries: `state_paths`' cache (files a plug-in's state names, kept 2 s for prints, 10 min for Health) | **fixed**: keyed by id + name (test in test_0_60_rt_libraries) |
| hops: `rec.of`, `hops.of_fx`, `prints.hop_plays` (S.stand) | safe: `rec.of` is found again each tick by index + name (`find_fx`) and `stands` re-chooses a track whose set changed; at worst one choose in the 0.5 s before that tick, then put right |
| page_plugins translations and drum maps, controllers, webmixer (band_local_fx) | safe: mirror empties band_local_fx in the same call as the chain write, and the rest read the chain afresh each time |
| mirror `live_fx`, the master's live FX | safe: by name; mirror drops their FXID on purpose |
| hoptry's keep (`fx_blocks` on the hidden track) | safe: read at once, the owner's own track |
| plug-in claims, Undo, sync | no FX GUIDs: claims and undo are by track id |

Not GUID-related, seen on the way: `page_plugins.used` takes a song plug-in as "yours" when its GUID appears as a translation's `for=`
target in band_local_fx (`find(guid)` anywhere in the string), so a translated plug-in drops out of the used list. Left as it is.

**Mirror: should it write an FXID for each block it sets?** Recommendation: **yes, but not fresh ids for every block.** Keep the
plug-in's old id when the plug-in at that place has the same name (what REAPER does now, and what the knob memory, hops' `rec.of` and
offload rely on), and write a new `reaper.genGuid` id only where the name differs. A fresh id on every write would make every received
chain look like all-new plug-ins to anything keyed by id, at every knob change that rewrites a chain. Not done here: mirror's write
path is shared and needs `python tools/soak/soak.py --scenario all` before and after. The fixes above make the known readers safe either
way.
