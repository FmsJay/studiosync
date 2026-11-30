# rt-linuxext: why LinuxBox never swapped in a new menu extension

## Symptom

LinuxBox (`studio@192.168.86.129`, StudioSync from `/home/studio/StudioSync Smiley Studios/_tools/studiosync`) kept extension 1.0.39
loaded for days while 1.0.40, 1.0.41 and 1.0.42 sat in the folder's `extension/reaper_studiosync-x86_64.so`. Nothing was logged. The
desktop and laptop swapped normally.

## Cause (confirmed on LinuxBox, read-only)

**`fromfolder.extension_tick` never ran there: its only caller is Autostart, and LinuxBox's Autostart has been off since 2026-11-16.**

- `StudioSync - Autostart.lua:244` is the only call of `fromfolder.extension_tick` (and of `fromfolder.tick`, which moves a computer to its
  studio's copy).
- `~/REAPER/Scripts/__startup.lua` on LinuxBox (last changed 2026-11-16 12:16 UTC) has its Autostart line commented out by hand:
  `-- STRESS-OFF dofile([[/home/studio/REAPER/Scripts/StudioSync/StudioSync/StudioSync - Autostart.lua]])`. It also names the old ReaPack
  copy (0.58.75), not the studio's copy. `docs/rt/rt-invite.md` (Round 2 re-check, 3) noted this already as a rig matter.
- LinuxBox's Live sync runs from the studio folder through `Scripts/StudioSync tabs/StudioSync - Live sync (tab N).lua`, which `dofile` the
  studio copy directly. Live sync doesn't call `extension_tick`.
- In REAPER: the ExtState `autostart beat` is empty (Autostart writes it every 2 s) and `run from` was never set. No log file from 11-19 to
  11-30 has a single line that only Autostart writes.
- The rest of `extension_tick`'s path works there: run by hand (read-only) against LinuxBox's REAPER, the real-path `from` reads 2,185,576
  bytes, holds `1.0.42\0`, `StudioSync_VerifyFiles` says `ok 0.66.12`, and `uname -m` says `x86_64`. Had Autostart run, the swap would have
  happened.

**The lowercase lead is ruled out.** `band.norm` (`lib/band.lua:87`) only turns `\` into `/` and drops trailing slashes; it doesn't
lowercase. `extension_tick` builds `from` with `band.norm(dir)`, and `dir` is Autostart's own path from `debug.getinfo`, which keeps its
real case. The lowercased key in `approved code.json` comes from `code_key` (`lib/band.lua:1162`). That is a JSON key only, never opened.
`fromfolder`'s local `norm` (lowercased) is used only in comparisons. A sweep of every `:lower()` in `lib/*.lua` and the top-level scripts
found no lowercased path opened, read, written or renamed: they are all comparison keys, hashes (`mirror.hash(path:lower())` names a copy,
and the real path is what's read), or table keys whose values are real paths (`mirror.media_from`, `streams.streamed`). So nothing else on
Linux is broken by lowercasing: signed updates, `approved code` and `band.from_shared` only compare.

## What changed

- `lib/fromfolder.lua` `extension_tick`: every reason it gives up is now logged, once for each different reason (no line every 2 s):
  - no extension loaded (`menu extension` empty)
  - the build for this computer can't be read or is too short. The line names the full real path, so a missing build for this
    architecture shows up. It isn't final, because Syncthing may still be bringing the file, so it keeps looking.
  - the reasons that were already logged stay as they were: refused signature, not the wanted build, file held, write failed.
  - "Up to date" and "already in, waiting for a restart" stay quiet.
- File I/O was already done with the real path. No change was needed there.
- On Windows and Mac the only change is the new log lines. The control flow and return values are unchanged.

## Test

`tests/test_0_60_rt_linuxext.lua` uses a stubbed REAPER (`GetOS` "Other", `uname` stubbed) and an in-memory, case-sensitive disk that
replaces `io.open` / `os.rename` / `os.remove` / `reaper.file_exists`. The folder is `/home/studio/StudioSync Smiley Studios/_tools/studiosync`.
It checks:

1. the swap: the new build lands in UserPlugins, the old one becomes `.old-1.0.39`, it's logged, nothing is opened by a lowercased path,
   and a fresh script then sees "already in" and stays quiet.
2. an aarch64 machine with only the x86_64 build: one line naming the real path, not repeated; it swaps once the build arrives.
3. a short file: logged, and the loaded file is untouched.
4. the wrong build version: logged (as before), and the loaded file is untouched.
5. no extension loaded: logged once. Up to date: quiet.
6. a keyed studio: `signed_ok` gets the real-case folder, the swap happens, and a refusal is logged.

Against the old `fromfolder.lua` it fails on cases 2, 3 and 5 (the silent returns). With `from` built from a lowercased path it fails on case 1.

## For James

- **The fix for LinuxBox itself is on the rig, and I didn't touch it** (read-only probes only). Restore its Autostart: put the
  `-- BandSync autostart` block back to a live `dofile` of the studio copy, or turn on "Start with REAPER" in Settings, which writes the block
  through `tools.set_autostart`. Then restart REAPER. Until then, nothing that only Autostart does happens on LinuxBox: extension swaps, the
  move to the studio copy, `joins.tick` / invite pending files, `removal.tick`, the Tailscale guest sweep, and `save_last_good`.
- Health already flags this: its `autostart` row says "Autostart isn't running" while the block marker is in `__startup.lua`, and on LinuxBox
  it is, commented out.
- REAPER check after a restart with Autostart back: with an older extension loaded and a newer build in the folder, the log gets
  "StudioSync's menu extension X is in place of Y", or one line saying why not.

## Untested / review later

- Not run in a real REAPER: no writes or restarts on LinuxBox were allowed.
- `tools.autostart_on` (`lib/tools.lua:54`) counts the block as on when its marker is there, even if the `dofile` inside it is commented out,
  as on LinuxBox. It only affects Health's wording and when the safety net is put back. Left as is.
- Not changed: running `extension_tick` from Live sync when Autostart isn't beating would cover a computer without Autostart. But it would
  change behaviour on every OS (two scripts could race on the rename), so it's left for James to decide.
