# The Mac in the live checks (rt-mac, 2026-11-29)

James's Mac (`ssh mac`, user chilio, macOS 26.5.1 arm64, REAPER 7.86) is now computer `m` of `tools/live/live.py`. It is the only test
computer off James's home network, so it is the real remote bandmate. James OK'd it in the Smiley Studios test studio on 2026-11-29; his
Chilio studio is in no test. The Mac runs StudioSync 0.67.0 from `~/StudioSync Smiley Studios/_tools/studiosync` (its `__startup.lua`
tries that copy first) with extension 1.0.43.

## Setup on the Mac (done once)

- **Dev eval hook.** `Scripts/MIDI Control Center/MIDI Control Center - Dev eval.lua` was already there, byte for byte LinuxBox's (md5
  660ee34c...). As on LinuxBox, `Scripts/__startup.lua` now starts it, one line right after the BandSync render guard (so the hidden render
  REAPER doesn't). Dev folder: `~/Library/Application Support/REAPER/Scripts/MIDI Control Center/midi_control_center/dev`.
- **Live audio.** The Mac has a real microphone. `live audio deaf` = 1 was missing from `reaper-extstate.ini` (`live audio mute` was 1);
  both were set while REAPER was closed, and `restart_mac.sh` sets them again every time REAPER is closed for a restart. Both read 1 in
  REAPER before the first song opened, and every scenario's setup (`sets/_lv.py`) refuses to run unless both are on. No track was armed and
  nothing was recorded on the Mac.
- Backups of the two files before the change: `reaper-extstate.ini.before-rt-mac-20261129` and `Scripts/__startup.lua.before-rt-mac-20261129`
  beside them. Nothing else on the Mac changed (no Syncthing, Tailscale or firewall setting, no clicks).

## The harness

```bash
python tools/live/live.py restart --on m          # quits the Mac's REAPER without saving, deafens + mutes, starts it (open -g -a REAPER)
python tools/live/live.py up --on d,l,x,m         # X_IP=192.168.86.129 when tools/lab/lab.sh can't find LinuxBox from this shell
python tools/live/live.py song --on m             # LV Checks open on the Mac
python tools/live/live.py run mac1 --on d,m       # the edit trip times
python tools/live/live.py run lkclaims --on d,m   # any set: the Mac takes LinuxBox's place when x isn't in the run
```

- `live.py`: `NAMES["m"]`, `DEV_M`, `ORDER`; evals reach the Mac through `live_eval.sh` like LinuxBox (`_sh_host`), so the 8 KB command line
  limit is handled the same way (a chunk over `ARG_MAX` goes on stdin). `restart --on m` runs `_restart_mac`: the hook loads this tool's
  empty project into every tab (noprompt: nothing written) and quits REAPER, then `restart/restart_mac.sh` (piped over ssh) waits for it to go
  (SIGTERM after 45 s, never a save), writes deaf = 1 and mute = 1 into `reaper-extstate.ini`, refuses to start REAPER if they aren't there,
  starts it with `open -g -a REAPER` and checks there is exactly one REAPER.
- **The Mac stands in for LinuxBox**: in a run with `m` and without `x`, every scenario's `needs` / `wants` "x" means "m" (`live.STANDIN`).
  `sets/_lv.py` `B(ctx)` (the bandmate) is the laptop, else LinuxBox, else the Mac; `USER["m"]` = "Chilio-Mac". Scenarios that cut the
  bandmate off (`x_syncthing(True)`, `x_cut(True)`, so `sync2f.cross`, sync2d, sync2e, lklink, lkhub, lkfirst) skip in such a run: that cut
  would land on LinuxBox, and the Mac's Syncthing and network are never touched.
- `sets/_web.py`: the Mac's own web page through an ssh tunnel (proxy port 47295), as a page local to the Mac. Worked in lkclaims c4.
- `sets/sync3a.py`: the bandmate is `X(ctx)` (LinuxBox or the Mac), not a literal "x"; e reads each computer's own user.
- `sets/mac1.py` (new): `s1`, an edit's trip time between the desktop and the Mac. `lua/live.lua` `LV.watch` / `LV.seen` (new): the shared
  link clock time at which a track appears (or goes) on a computer, from a defer loop there.
- Harness fixes on the way: `sets/onepanel1.py` op5 called `live.realtime_on`, which WP11 removed with Time-sync (it errored on every
  computer); `sets/lkclaims.py` c6 now notes where each computer has the region and what it reads at 35 s / 15 s when it fails.

## Results (StudioSync 0.67.0, extension 1.0.43)

### Latency: the Mac is remote

Tailscale: direct (no relay) to the Mac's public address, 78 ms ping from the desktop. `mac1 s1`, times on the studio's shared link clock
(both ends had it), from just after the edit's undo block to the first defer pass on the other computer that shows it:

| Edit | Desktop -> Mac | Mac -> desktop |
|---|---|---|
| new track (5 each way) | median 0.25 s (0.22-0.29) | median 0.37 s (0.33-0.42) |
| track deleted | 0.27 s | 0.31 s |

So an edit reaches a bandmate across the internet in about a quarter to a third of a second, Live sync's look interval included.

### onepanel1 `--on m` (the Mac alone)

7 of 7 pass (op1 and op3 on a second run). First run: op1 "no answer" (the Mac read LV Checks' room as Claims for one setup, Open again
from the next scenario on: not seen again); op3 "no answer" (see bug 1); op5 a harness error (fixed above).

### lkclaims `--on d,m` (the desktop and the Mac in a Claims room)

c1-c5 pass: the hold and put-back after 30 s, the web page's Release and Keep, four web moves onto a claimed track (the Mac's own web page,
each put back in 33-34 s), a claim surviving a rename and reorder. **c6 and c7 fail**, exactly as they did on the desktop and the laptop at
21:34 today (`reports/lkclaims-20261129-214457.json`), so not the Mac's: c6 the region claim at 35 s reads as nobody's, and c7 the
desktop's claim on a deleted track reads as nobody's (`owner_of` None) instead of kept for a track on its way back. c6's new evidence
(rerun): the region sits at 30-40 s on both computers, the room is Claims on both, and **both, the claiming desktop included,** read 35 s
and 15 s as nobody's. That is the probe's Lua judging by names and session.json, which 580e885 ("claims by id in every Lua ... live
lkclaims c6, c7") fixes; it was committed after 0.67.0 and isn't deployed yet (the Mac's `lib/sync.lua` is 0.67.0's). Rerun both on the
next deployed build.

### sync3a `--on d,m` (markers and regions)

b, d, e, f pass: markers added at one shared moment on both (the two ran 39 ms and 19 ms apart on the shared clock) arrive once each on
both, StudioSync's Undo brings a deleted marker back on both, a minute of nobody editing sends no marker change, and both get the same
marker numbers. a and c cut the bandmate off, so they skip with the Mac (LinuxBox runs them).

### wp11 `--on m` (the web view as the only UI, on a Mac)

w1-w3 pass. w1: 161 StudioSync .lua files with no ReaImGui call; a session opening as Autostart sees it (its once-per-opening mark cleared)
opened StudioSync's docked web view (extension 1.0.43's `StudioSync_WebUIDock`), and no ReaImGui window appeared through that and a minute
of Live sync; the Panel stub, Open page and radial menu called none of 1,008 wrapped `ImGui_` functions. w2: all 29 web pages load on the
Mac's own web UI (through the ssh tunnel) with no page or console error and no "Coming here soon". w3: the old Panel action opens the web
view on Session; with an old `ui = panel` the toolbar's action opens it too.

## Product bugs

1. **The Mac's REAPER stopped answering for about 2 minutes 45 seconds while the cloud copy ran in REAPER** (onepanel1 op3, first run).
   The Mac's log (`~/Library/Application Support/REAPER/BandSync/logs/studiosync-2026-11-29.log`): 22:59:00 and 22:59:32 "the cloud copy's
   background worker stopped answering on events (the cloud drive stuck, or the worker gone)", 23:00:04 "... passes run in REAPER again for
   10 minutes", then nothing at all logged from 23:00:42 to 23:03:26, when "Google Drive: bringing the studio's copy of this room up to
   date" appears, then "Google Drive copy up to date (8 files this pass)" at 23:03:58. During that gap the dev hook answered nothing for
   two 30 s waits (the step and the clean-up). Likely cause (not proven): with the worker gone, the cloud copy's passes ran on REAPER's
   thread against Google Drive, which on this Mac is a File Provider folder (`~/Library/CloudStorage/GoogleDrive-*`) that can block a file
   call for minutes; that holds REAPER and Live sync far past the 16 ms per pass budget. Not seen again in the later runs.

## Not done / untested

- No sound or microphone checks on the Mac (by rule): no `lkrt`, no recording sets.
- Scenarios that cut the bandmate off can't run with the Mac (skip by design).
- `up` doesn't start the Mac's REAPER; `restart --on m` does.
- The Mac is reached by `ssh mac`; if its network or Tailscale is down every Mac step reads "no answer", never a pass.

## Review later (security)

- The dev eval hook on the Mac runs any Lua dropped in its dev folder, as on the other computers: anyone who can write there (ssh as
  chilio) runs code in REAPER. It is a test-only hook; take it out of `__startup.lua` when the Mac stops being a test computer.
