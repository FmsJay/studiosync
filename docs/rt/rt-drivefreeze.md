# The cloud copy never freezes REAPER when its worker stops answering (rt-drivefreeze, 2026-11-29)

## What happened

On 2026-11-29, StudioSync 0.67.0 on the Mac, REAPER stopped answering for 2 min 44 s. The Mac's log
(`~/Library/Application Support/REAPER/BandSync/logs/studiosync-2026-11-29.log`, read over `ssh mac`):

```
22:59:00 the cloud copy's background worker stopped answering on events (the cloud drive stuck, or the worker gone)
22:59:32 the cloud copy's background worker stopped answering on events (the cloud drive stuck, or the worker gone)
23:00:04 the cloud copy's background worker stopped answering on events (the cloud drive stuck, or the worker gone): passes run in REAPER again for 10 minutes
23:00:42 James-Laptop: changed a track on LV a6thewebProjec Wave            <- the last line before the freeze
23:03:26 Google Drive: bringing the studio's copy of this room up to date (carries on between passes)
23:03:27 James: deleted a track on LV a6thewebProjec Wave                   <- the edits held up meanwhile, all at once
```

**Cause, confirmed:**
- "on events" is the step the worker was stuck on: a step's last path part, and only a listing step (`L`) ends in a folder name. So all
  three workers were stuck for over 30 s (`OP_WAIT`) listing the room's `events` folder in Google Drive. On a Mac that is a File Provider
  folder, which can hold one file call for minutes.
- After the third failure, `drivebg` turned itself off for 10 minutes (`rest_until`), so `bg.on()` was false. Live sync then took its old
  `elseif drive_due` branch, which runs `drive.mirror` on REAPER's own thread.
- That pass listed the same stuck folder and blocked REAPER's thread until it answered.
- The first line after the freeze is that very branch's log line, written as soon as `drive.mirror` came back with work left. Nothing was
  logged in between, though bandmates' changes kept arriving.

Windows has the same risk. Google Drive there is a virtual drive (G:, H:) whose calls can stall the same way.

## The fix

**`lib/drivebg.lua`:**
- **No fallback to REAPER's thread.** `bg.on()` no longer goes false after failures. Only ExtState `"drive bg"` = `"off"` turns the worker
  off, and only tests set it.
- **Restart with back-off, then pause.**
  - After the first and second failures in a row, the next job starts a new worker. That is the existing respawn: `owner` is revoked so a
    stuck worker stops before its next step, and every listing is dropped.
  - From the third failure, the copy pauses: 60 s, then doubling with each further failure (120, 240, 480 s), at most 600 s. During a
    pause `bg.ready()` is false and nothing is planned.
  - After a pause, the next pass starts a new worker.
  - Log: "...stopped answering on events (...) (3 times in a row): the cloud copy is paused for 60 s, then a new worker tries again;
    REAPER doesn't wait for it".
- **Recovery.** The first job a worker finishes resets the failures and the pause, clears the Health state, and logs "the cloud copy's
  background worker answers again: the cloud copy carries on".
- **`bg.paused()`**: while paused, why, in words; else nil.
- **`bg.hands_off(root)`**: true while a job is out in `root`, the worker is failing, or it answered within the last 5 minutes.
- **ExtState `"drive worker"`**: `{ at, fails, why, paused_until }` (os.time), written at each failure and cleared on recovery.

**`lib/drive.lua`:**
- `drive.bg_step`: with no round going and the copy paused, it returns `0, false, <why>` and plans nothing. Live sync records that as the
  pass's status, as for any pass.
- `drive.health_row`: reads `"drive worker"` (the last hour) before anything else. Paused, it shows a yellow row, "<service> copy paused:
  its worker keeps stopping". The detail says when the next worker tries, how many times in a row and the last reason, that this is usually
  the service's own folder not answering (stuck syncing, offline, signed out), that REAPER doesn't wait for it, and that everything still
  syncs between bandmates. Between failures it shows "restarting its worker".
- `drive.root`: its 5-minute check that the folder is still there (an `EnumerateSubdirectories` / `EnumerateFiles` of the cloud folder on
  REAPER's thread) is skipped while `bg.hands_off(seen)`. That covers both cases: the worker vouches for the folder, or it is stuck in it.

**`StudioSync - Live sync.lua`** (shared file): two comment lines only. The `elseif drive_due` branch stays, reachable only with
`"drive bg"` = `"off"`, which `test_0_59_46_engine`, `test_0_60_rt_catchup` and drivebg's 3u use. `sessionfile.catch_up` and `streams.lua`'s
cloud size check already stay off the cloud folder while `bg.on()`, so with `bg.on()` now always true they never touch it here.

**Platforms:**
- Windows: the PowerShell worker.
- macOS and Linux: the `/bin/sh` worker.
- The failure handling (heartbeat timeout, revoke, respawn, pause) is in Lua and is the same on all three.
- A worker blocked in the kernel on a File Provider or G: call can't always be killed. It is left alone: `owner` is revoked, so when the
  call returns it exits before its next step. Each try costs one such stuck process at most, and the back-off keeps that to a few.

## Tests

- **`tests/test_0_60_rt_drivefreeze.lua` (new).** A stand-in worker starts, beats once on its job's first step and never again (a folder
  holding its call). Each pass is made as Live sync makes it: `drive.bg_step` while `drive.bg_on()`, else the old `drive.mirror` here. It
  checks that:
  - no cloud call reaches REAPER's thread;
  - three "stopped answering" lines are logged, then "paused for 60 s" once;
  - `bg_on()` stays true, and "passes run in REAPER again" is never logged;
  - while paused, no worker starts and nothing is planned, and the pass's status says "paused";
  - Health's row is yellow, says "paused", and gives the reason and "3 times in a row";
  - `drive.root` answers without listing the cloud folder;
  - after the pause a new worker starts, fails again, and the pause doubles to 120 s;
  - a worker that answers clears it all: "answers again", ExtState cleared, the change reaches the cloud copy, and Health is green.

  **On the old code it fails at the first check: 228 cloud calls on REAPER's thread.**
- **`tests/test_0_60_rt_drivebg.lua`:** the real-worker suite's "three failures" check now expects the pause, with `on()` still true.
  Comments are updated.
- **`python tests/run.py --no-luals`** on a clean export of HEAD plus this change: see the commit report.

## Live set (for James to run): `tools/live/sets/drivefreeze.py`

```bash
python tools/live/live.py run drivefreeze --on d          # or --on d,m (the Mac); -k k1 / -k k2 for one
```

Each scenario runs on every computer of the run that has a cloud copy, meaning a worker folder in its temp folder and a pass recorded. Any
other computer is noted and skipped.

**How it measures REAPER's pauses:** a defer loop in the hook's Lua records the longest gap between two of REAPER's defer ticks. It must stay
under 1 s; the Mac's freeze was 165 s. The hook round trips are noted too (ssh included).

**k1, the worker killed:**
1. Kills the worker process: `powershell` with `worker.ps1` on Windows, `pkill -f bandsync-drive-*/worker.sh` on the Mac and Linux.
2. Adds a track every 15 s until a new worker token beats.
3. Checks the longest pause is under 1 s, and that no "passes run in REAPER again" line was logged.

**k2, a stuck drive:**
1. Writes the worker's own test hook `slow` = `600` (seconds a step) into the local job folder, and kills the worker so the next one reads
   it. Google Drive itself is never touched.
2. Adds a track every 35 s until "the cloud copy is paused" (8 minutes at most).
3. Checks: no fallback logged; Health's cloud copy row says "paused" and "stopped answering"; longest pause under 1 s.
4. Removes the hook and kills the sleeping workers. That step is also a registered cleanup, so it runs if the scenario fails.
5. Adds a track every 30 s until "answers again" (5 minutes at most).
6. Checks: Health is no longer paused, `"drive worker"` is cleared, and the pause is still under 1 s.

**Note:** it needs the deployed build with this change. On 0.67.0, k2 fails on the fallback line, which is the bug.

## Not done / left

- **`drive.root`'s other looks are still on REAPER's thread:**
  - the first look after REAPER starts;
  - any look when the worker hasn't answered for over 5 minutes (a long playback, or a copy that isn't running);
  - the drive-letter / CloudStorage sweep when the studio's folder isn't found. On Windows that sweep is G: only after a sweep found
    nothing.

  A stuck provider could hold any of these. Moving them off the thread needs an asynchronous existence check (the extension's thread, or a
  worker step that runs before there is a job folder); there is no such API today.
- **`drive.make_now`** (the user's "make the studio folder" button) still writes in My Drive on REAPER's thread. It is user-initiated and
  rare.
- **Not run in real REAPER:** the live set above is for James.
- **A pause can last up to 10 minutes after the drive is back.** Back-off doubles to 600 s and only a finished job resets it. A drive that
  recovers mid-pause waits out the rest. Bandmates still sync directly meanwhile.

## Review-later (security)

- None new. The `slow` test hook the live set uses already existed (rt-drivebg's review-later list). It is read from the per-user temp job
  folder, so anything that can write there can already rewrite the plans or the worker script.
