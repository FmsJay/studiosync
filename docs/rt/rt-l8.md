# rt-l8: the sync scenarios the fix rounds asked for (L8) and the web leftovers (L9), live (2026-11-30)

remaining-2026-11-29 rows L8 and L9, run on the real computers through `tools/live`. All four computers on StudioSync 0.67.5 (extension
1.0.46), REAPER 7.86. Every run had Deafen and Mute me on (the tool refuses otherwise) and armed nothing. James was using the desktop, so
nothing was injected into it: the desktop's REAPER was driven only through the dev eval hook, and its web page only through headless Chrome.

## Summary

- **Ran and passed:** the laptop's `sync2e -k e5`; `sync2c -k c2` with TONEX (parts 1-2; part 3 still needs a save); the plug-in parameter
  envelope (f11); own stretch markers at rate 1.5 (f12); the same-tab reopen of an older-tempo file (c13); delete + Ctrl+S on a big song in
  a scratch copy (c14); Bring into with a change unticked (k8); the docked view and the radial menu on Linux, by screenshot.
- **One product bug found and fixed (needs a release):** a Yes to a big deletion covered only the first pass's tracks. Live sync sends a big
  deletion over several passes, each pass's rest asked again, and the unanswered second ask put 44 of 79 deleted tracks back for everyone.
  `claimask.big_delete` now remembers the tracks a Yes covered for 15 s (4066f8d).
- **Not run because of the coordinator's pause (L6 needed the desktop):** the reworked f10 (its first form passed once, then its premise
  turned out unreliable), one full `sync2c` on three computers, the client link (k9, desktop) and the strip's open (ui4, laptop). Written
  and committed; the commands are under "Not covered".
- **Skipped by rule:** the radial menu on Windows (the only Windows computers are James's desktop, no input there, and the laptop, whose
  screen can't be photographed over ssh and whose open menu would need a key press there to close).

## L8: sync scenarios

| Item | Scenario | Result | Notes |
| --- | --- | --- | --- |
| Timeline after a restart | `sync2f -k f10` | **pass** once (first form); reworked, not re-run | See "f10" below |
| Script-made plug-in parameter envelope through a tempo change | `sync2f -k f11` | **pass** | REAPER counts a `GetFXEnvelope(..., create)` envelope as the track's; the points moved onto their beats everywhere; only the timeline went |
| A take's own stretch markers at rate 1.5 | `sync2f -k f12` | **pass** | Nothing but the timeline went at either tempo change; the item plays the same on all three |
| Same-tab reopen of a file older than a tempo change | `sync2c -k c13` | **pass** | LinuxBox back on the room's map 6 s after the older file loaded; no timeline event, no deletion |
| Delete a track and Ctrl+S within a second, big song | `sync2c -k c14` (scratch copy) | **pass** | Delete + save took 0.01 s; the deletion reached the desktop and the laptop; nothing came back. Its clean-up found the bug under "Fixes" |
| Laptop: `sync2e -k e5` | as is | **pass** | Byte order and locale C on all three |
| Laptop: `sync2c -k c2` with TONEX | as is | **pass (parts 1-2)**, part 3 couldn't be automated | After a harness fix (below). Part 3 ("save and reopen") still needs a save |
| One full `sync2c` on three computers | `sync2c --on d,l,x` | **not run** | The coordinator paused desktop and laptop runs for L6 |

### What each new scenario does

- **f10 the timeline after a restart** (`sync2f.py`, rt-fixlive2 Recommendation 2 / rt-sync2g Recommendation 7). LinuxBox makes the room's newest
  timeline change (a marker at 4 s, at a bpm picked per run from 101-119 so its file can't have it yet; the tool checks the file on disk
  lacks it), then its REAPER is closed without saving (SIGTERM) and started on a new project; StudioSync reopens the song by itself. It must
  come back on the room's map and send no timeline change. Only LinuxBox restarts: the desktop is James's.
- **f11 a script-made plug-in parameter envelope through a tempo change** (rt-fixlive2 Recommendation 3). ReaEQ on Drums, its first
  parameter's envelope made by `GetFXEnvelope(track, 0, 0, true)` and four points at 0/4/8/12 s, then a 110 bpm marker at 2 s: the points
  must sit on QN 0/8/16/24 on every computer and only the timeline may go out. `LV.fx_env_add` / `LV.fx_env_points` (lua/live.lua).
- **f12 a take's own stretch markers at rate 1.5 through tempo changes** (rt-fixlive2 Recommendation 4). Gtr's take at rate 1.5 with two
  markers of its own, then a 90 bpm marker inside the item and that marker to 80 bpm: only the timeline may go out and the item must play the
  same everywhere (f4's "as played" compare).
- **c13 same-tab reopen of a file older than a tempo change** (`sync2c.py`, rt-fixlive1 Recommendation 3). The desktop puts a 100 bpm marker at
  4 s; LinuxBox then opens, in the song's tab, a copy of its own file with one 120 bpm marker (`_copy_file(..., tempo120=True)`: the TEMPO line
  set, the tempo envelope left out). The old tempo must not go out; LinuxBox comes back on the room's map.
- **c14 delete a track and save within a second** (rt-fixlive1 Recommendation 4). The song made bigger first (80 tracks with a MIDI item
  each). LinuxBox's song tab loads a byte copy of its own file (`<file>.lv-save.rpp`); then, in one main-thread slice, LinuxBox deletes a
  track and runs REAPER's own File: Save project (40026, Ctrl+S). Live sync's next look can only see the deletion after the save, the worst
  case any song size gives. The step refuses to save unless the tab's file is the copy. The deletion must reach the desktop and the laptop
  and the track must not come back. After: the tab back on its own file, the copy and any backup REAPER made of it deleted.
- **c2's knob check** now knows a computer without the plug-in (TONEX is on the laptop and the desktop, not LinuxBox): REAPER keeps the
  plug-in's saved state there as text, so the knob counts as reached when that text changes after the turn.

### f10: what happened

The first form (LinuxBox restarted on a new project, StudioSync reopening the song) **passed**: LinuxBox was on the room's map 2 s after Live
sync started, and nothing went out. A check added afterwards showed its premise isn't guaranteed. Open session catches the song's file up
before it opens it ("'LV Checks' is ready: 87 change(s) from the others came in as it opened"), so after one run LinuxBox's file already had
the 100 bpm marker, and the next run proved nothing. A second form restarted REAPER on an older copy (as c1.1 does). That fails as a test,
not as a product: StudioSync's Autostart reopens the song from its own file in a tab of its own, and the older tab is "a second copy of
the project, and isn't synced". So REAPER reopening an older file by itself can't cause rt-sync2g's case on 0.67.5. The committed f10 is the
first form with a bpm picked per run (101-119). The tool checks the file on disk lacks that bpm before the restart, so every run proves
something. Not re-run yet (paused).

### c2: the harness fix

On LinuxBox the knob read 0 and the check timed out twice. LinuxBox has no TONEX, so REAPER shows no parameters and keeps the plug-in's
saved state as text. The state can't be compared with the sender's either: TONEX writes its state anew at every read (53,451 chars, then
53,450, on the laptop alone). A computer that lacks the plug-in (by its plug-in list) now counts the knob as reached when its saved state
changed after the turn. The desktop has TONEX and read the knob itself (123).

### Also seen

- **StudioSync saves the project by itself** when a lot of the others' changes come in at once ("saved the project: a lot of the others'
  changes came in, so the next open starts from here"). c14's 80 tracks made LinuxBox save the test song's own file this way (and the scratch
  copy while it was loaded). It's the test song only, but the README's "never saves a project" now says so.
- **Loading another file into the song's tab re-points the song** ("'LV Checks' is saved as LV Checks - LinuxBox.lv-save.rpp now: that file
  syncs from here on"). Every scenario that loads a copy puts its own file back, and the song points at it again ("... is saved as LV Checks
  - LinuxBox.rpp now").
- f12: with the take at rate 1.5, REAPER added one end marker at the tempo change (3 markers, not f5's 4 at rate 1). StudioSync sent
  nothing and all three agree as played, so rt-fixlive2 problem 4's "1:1 past the outer markers" assumption didn't bite here.

## L9: web leftovers

| Item | How | Result | Notes |
| --- | --- | --- | --- |
| History's Bring into per-change ticks | `wc5 -k k8 --on x --song "WC Checks"` | **pass** | One tick per change (3); after unticking Two the ask said "Bring 2 change(s)"; main got One and Three, Two stayed in the side room; the untick survived the page's redraws |
| A client link | `wc5 -k k9 --on d` | **not run** (paused) | The desktop's cloud folder **is** set up for Smiley Studios, so it's in scope; the laptop and LinuxBox have none |
| Radial `gfx.showmenu`, Linux | screenshot inside LinuxBox (`import`), closed with Escape there (`xdotool`, the VM's own display) | **pass** | Eight rows; "StudioSync: LV Checks" greyed and not pickable; a test menu showed `!#` as ticked and greyed together; REAPER answered after |
| Radial `gfx.showmenu`, Windows | none | **skipped** | Needs input on a Windows screen: the desktop is James's; the laptop can't be photographed over ssh, and a menu left open there needs a key to close |
| The strip's open, Windows | `ui11 -k ui4 --on l` | **not run** (paused) | Measures the window's size every tick for 8 s (js_ReaScriptAPI), no screenshot |
| The docked view, Linux | screenshot inside LinuxBox | **pass** | The web view draws in the bottom docker ("StudioSync" tab beside Mixer), no strip, as rt-ui11 expected |

### k8: control of main

On the first try the ticks were right but Bring into main was greyed out. Only whoever is in control of the parent room brings changes in
(`sync.driver`: main's driver.json, else the song's host), and main's driver was James-Laptop. That's by design. k8 now has the computer
take control of main the way Take control does (`sync.set_driver`) and puts main's driver.json back afterwards. It ran on LinuxBox, which
doesn't need the desktop: a side-room tab opened on the desktop's REAPER would have shown on James's screen.

### k9: why the page's Make isn't pressed

History > Mixes > Make a client link runs `review.make`, then `band.open_url(folder)`, which opens Explorer on the desktop: a window over
James's work. k9 makes the link through the hook instead (`review.make`, the same call, without the Explorer window). It writes a comment as
a client does, then presses the page's **Look for comments** (that press opens no window). It checks that the note came in with the client's
name and that studio-notes.txt lists it. It deletes the link's folder, its record, the generated test mix and the note afterwards.

Screenshots (not committed): `tools/live/reports/shots/20261130-l8_dock.png`, `20261130-l8_radial.png`, `20261130-l8_menu_flags.png`.

## Fixes

**A Yes to a big deletion covers the rest of its tracks** (`lib/claimask.lua`, 4066f8d; needs a release).

- **Seen:** c14's clean-up on the desktop. "Delete 79 of the project's 79 tracks for everyone?" was answered Yes, then "deleting 79 tracks for
  everyone", "35 change(s) went to the others". Then a second ask, "Delete 44 of the project's 44 tracks for everyone?", got no answer, and
  "kept the 44 tracks: they're back". Then a third, "Delete 26 of 44", went the same way. A person who said Yes once would see deleted tracks
  come back for everyone.
- **Cause:** `look.lua`'s deletion loop sends for 0.25 s a pass (`mirror.more`, the rest next pass). The next pass's deletions are a new set
  of tracks, so `claimask.big_delete` (keyed by the exact set) asked again, and its default (no answer: keep) put them back.
- **Fix:** a Yes is remembered with the tracks it covered for `claimask.BIG_YES_FOR` = 15 s. A later pass whose tracks are all covered goes
  without asking; a set with any other track asks as before. No still asks again: its default keeps the tracks anyway, and a remembered No
  would silently undo a deliberate second deletion.
- **Test:** `tests/test_0_60_rt_l8.lua`. With the fix taken out it fails at "the rest of the deletion said Yes to goes".
- **Live, after the release:** `live.py run sync2c -k c14 --on d,l,x`. Its clean-up should read "N test track(s) deleted on desktop (its
  big-deletion ask answered Yes)" with no "still on ... after 90 s" lines after it.

No extension (C++) change is needed for anything here.

## Gates

| Check | Result |
| --- | --- |
| `python tests/run.py --no-luals`, with the fix | 1 fail: `test_0_60_rt_bigproj` timing (32.0 ms against 30, `SS_TIMING_STRICT`, live runs going at the same time: the known flake). Run alone 3 times with `SS_TIMING_STRICT=1`: 3 of 3 pass. Everything else ok |
| knock-out | `test_0_60_rt_l8` against HEAD's claimask.lua: fails as quoted above |
| live | the tables above; reports in `tools/live/reports/` (not committed) |

## Not covered, and why

Held by the coordinator's pause, which was still on when this was written. Run them once desktop and laptop runs are allowed again:

```bash
export X_IP=192.168.86.129
python tools/live/live.py run sync2f -k f10 --on d,l,x        # the timeline after a restart (restarts LinuxBox only)
python tools/live/live.py run sync2c --on d,l,x               # the full set on three computers (rt-live's "laptop" item)
python tools/live/live.py run wc5 -k k9 --on d --song "WC Checks"   # the client link in the desktop's cloud folder
python tools/live/live.py run ui11 -k ui4 --on l              # the strip's open on Windows (window sizes, no screenshot)
```

- **The radial menu on Windows:** skipped. No Windows computer allows the screenshot plus close without input on its screen (above).
- **c2 part 3** ("turn a knob, save, and open the file again"): not in L8's list. c14's scratch-copy save could cover it the same way.
- **The client link's Make press and Open folder press** both open Explorer, so neither is pressed live. The offline and browser tests cover
  both presses.


## Second round, on 0.67.6 (2026-11-30 afternoon)

The coordinator released 0.67.6 (the `BIG_YES_FOR` fix) and ran the held runs: 18 passed, and four problems came back. Causes and fixes:

| Problem | Cause | Fix | Rerun |
| --- | --- | --- | --- |
| `sync2c` c4 "big deletion: Yes" failed: "the ask's words: Delete 2 of the project's 4 tracks for everyone?", then its tracks were still on every computer 90 s later | **Not a product regression.** The ask has said "project's" since 57fdbb8 (rt-c7, 11-30 00:23), and c4 last passed on 11-28. The check expected "song's", so it stopped before answering. The unanswered ask ran out and put A and B back: the 90 s clean-up lines are that, as designed | the check's words (`sync2c.py`) | **pass** |
| The laptop stopped answering from c8 on | Two boxes were open on the laptop, read through Invoke-InSession: "REAPER Query: Save project lv_empty.rpp before closing?" and the web view's own window. An empty tab of the tool's own had been changed after its load (Live sync still writing into a tab that had just left the song). Then setup's `LV.close_empty` ran File: Close project tab on it, and REAPER asked to save. `close_empty` loops, so after a Cancel (sent as WM_COMMAND, nothing clicked) the box came straight back. Answering No (the tool's empty project, nothing of a song's) closed it, and the laptop answered at once | `LV.close_empty` loads the empty project again (noprompt) right before closing, so the tab is always clean and the box can't come up | c8, c12, c13, c14 **pass** |
| `sync2f` f10: "unfinished string near '\"<TEMPOENVEX(.-)'" | The set's Lua pattern had `\n` where the Python string needed `\\n`, so Lua got a real line break inside a string (written through a bash heredoc, which halves backslashes) | the pattern's escapes | **pass**: the file had only 120 bpm before the restart, the room 120 then 103 at 4 s; LinuxBox was on the room's map 2 s after Live sync started, and nothing was sent |
| `wc5` k9: "0 new client comment(s)" | The set was wrong first: Live sync's own look (every 60 s while Mixes shows) brought the comment in at 13:18:14, before the press, so the press rightly found 0 new. On the retry the set also read the first try's leftover answer. Fixed in the set: it waits for this link's answer and accepts "0 new" when Live sync's look already brought it in. **The rerun then found a product bug**: studio-notes.txt said "No notes yet" with the client's note just in. `review.check` wrote it from `recall.notes`, which holds only what `recall.warm` has read. A History or Restore page drives that, so with only Mixes shown the list was empty, and a note posted a moment ago appears only at the next listing | `lib/review.lua`: `review.check` reads the room (`recall.warm`, `review.WARM_SECS` = 20 ms a look) and adds the notes it just posted. `tests/test_0_60_rt_l8.lua` part 2 fails without it | the comment comes into Notes (**pass**); studio-notes.txt **still fails on 0.67.6, needs the release** |

Also on this round:

- **ui4 the strip's open on Windows: pass.** On the laptop, `StudioSync_WebUIDock(2)` showed the window at 1673 x 912 at 30 ms and turned it into the 380 x 36 strip at 1,565 ms: a **1.5 s full-size flash**, as rt-ui11 expected. Removing it needs an extension change, not made here (no C++ rebuilds in this task). In `extension/webui_dock.cpp` `show()`, when `w.pending == DOCK_WIN_STRIP`, the window should be placed at the strip's rect (`want_rect(w, DOCK_WIN_STRIP)`), or kept hidden until `on_page` applies the pending mode, instead of `want_rect(w, DOCK_WIN_FULL)` then `SW_SHOW`.
- **The radial menu on Windows: partly checked.** Invoke-InSession can reach the laptop's desktop session, so it was tried there with no clicks. The radial ran from the hook; REAPER's popup menu window (`#32768`, 502 x 182: eight rows' worth) opened, and closed again on an Escape posted to that window as a message (no SendInput). Its pixels weren't captured: a plain screen copy leaves layered menus out, a CAPTUREBLT copy of its rect showed the page beneath it, and PrintWindow gave black. The menu likely isn't painted while REAPER isn't the foreground window, and making it the foreground needs input. A full-screen copy also showed James's other windows, so it was deleted at once. The menu's words and flags were checked on Linux.
- **c14's clean-up** deleted its 79 tracks with one Yes and nothing came back (the first round's clean-up asked twice more and put 44 back). That is 0.67.6's fix, seen live.

**Product fix needing a release:** `lib/review.lua` (studio-notes.txt lists a client's note at once). After it: `live.py run wc5 -k k9 --on d --song "WC Checks"`.
