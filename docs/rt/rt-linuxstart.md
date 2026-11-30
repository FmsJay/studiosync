# rt-linuxstart: REAPER on Linux held at "(loading)" when Autostart runs

Agent rt-linuxstart, 2026-11-30. StudioSync 0.67.1, extension 1.0.43, LinuxBox (Ubuntu VM, REAPER 7.86).

## What happened

On 2026-11-29 LinuxBox's REAPER was started with Autostart on. It sat at "REAPER (loading)" with an About box for over 9 minutes.
StudioSync's log stopped at "[autostart] REAPER didn't close cleanly last time ...".

## The cause (reproduced, then fixed and checked on LinuxBox)

The web view was **not** the cause. The cause is a **Project Load Warning box that nobody answers**.

- When REAPER quits, `lib/startup.lua` notes the band tabs (`reopen.json`) and sets REAPER to open a new project. At the next start,
  Autostart's first pass opens those tabs itself (`startup.on_start` -> `hand_over_tabs`).
- On Windows, a hidden helper answers REAPER's two load boxes, "Project Load Warning" and "Replace missing file...". A Mac hands each tab to
  REAPER with `-ignoreerrors`. **Linux had neither**, so each tab opened with a plain `Main_openProject` from inside Autostart's pass.
- At 06:10 LinuxBox had two band tabs open: WC Checks and LV Checks. LV Checks has a plug-in LinuxBox lacks (`VST3: VowelMorph
  (PortableWorkstation)`). At the next start, WC Checks opened first. One pass later, LV Checks opened and its Project Load Warning came up.
  The box was modal and opened from inside a script, so no script runs until it is answered: not the dev eval hook, not Autostart. Nothing
  answered it.
- The "REAPER (loading)" window is REAPER's own load progress window. It stays up until the load (the box) ends.
- The About box was REAPER's evaluation nag ("You have been evaluating REAPER for approximately 13 days"). It shows on some starts and
  can sit over the warning.
- `hrtimer_nanosleep` is the `usleep` in libSwell's modal dialog loop (`DialogBox`). gdb on the held REAPER shows libSwell's sleep at the
  top, under REAPER's project open, under the Lua interpreter, under a SWELL timer (the defer).
- The WebKit processes and the defunct `sh` show up on every start, held or not. The web view opens in Autostart's pass one second
  before the box, and it works.
- Without Autostart nothing reopens the tabs (REAPER opens a new project), so REAPER started fine. Earlier restarts with Autostart on
  happened to have no tab with a missing plug-in in the plan.

How it was confirmed on LinuxBox:

- 6 starts plus 10 starts with the nag forced. Plan: WC Checks only. Never held. The web view opened inside REAPER's load window every time.
- Plan: WC Checks + LV Checks, as at 06:10. Held every time, exactly as reported: the log stops at the same line, the WebKit processes and
  the `sh` start, and "Project Load Warning" + "REAPER (loading)" stay up for good. gdb installed with apt shows the stack above.
- Opening LV Checks from the hook (`live.py song`) brought the same box up and stopped the hook.

## The fix

- **Extension, Linux only: `StudioSync_AnswerLoadBoxes(on)`** (`extension/webui_dock.cpp`, the Linux view's section).
  - 1 starts a SWELL timer (250 ms). It looks for REAPER's top-level "Project Load Warning" and "Replace missing file..." windows and
    clicks "OK" or "Ignore all missing files", the same buttons the Windows helper clicks. 0 stops it.
  - SWELL runs every timer inside a modal box's own loop, where no script can run, so this answers boxes that Lua can't reach.
  - The titles and buttons come from the pure function `webui_dock_load_box_button`, which `tests/webui_dock_test.cpp` tests.
  - It is registered only on Linux. Windows and Mac don't register it and behave as before.
- **Lua: `startup.open_tab(t)`** (`lib/startup.lua`). Both ordinary opens in `hand_over_tabs` go through it.
  - For a band song it turns answering on just for the `Main_openProject` call, and off afterwards, even if the open fails (pcall).
  - A project of your own is opened plainly and keeps its boxes, as before.
  - With an extension that lacks the function (an older Linux build, Windows, a Mac), it opens plainly, as before.
- C++ changed. The Windows build and the native dock test pass. The Linux build comes from CI. EXT_VERSION is not bumped.

## Follow-up: every open of a band song (0.67.2 live run)

With 0.67.2 / extension 1.0.44 LinuxBox started cleanly, but `live.py song` opened LV Checks through `LV.open_song` (Open session) and the
Project Load Warning held REAPER until someone clicked OK. A Linux user opening a band song any other way hit the same box. Now every open
of a band song StudioSync makes goes through `startup.answered(fn, ...)` (answering on, fn, answering off, an error too):

- `startup.open_quietly`, on every system but Windows (whose helper answers): Open session (the web page's Open, Home, invites and joins
  that open a song, `LV.open_song`) and Open a room (`lib/rooms.lua`).
- `startup.open_tab` (Autostart's reopen), as before, now built on `startup.answered`.
- History's Open this point (`histhear.open_point`): the band's song as it was.
- New from the studio's template (`extras.open_template`): it carries the band's plug-ins.
- The live harness: `LV.open_song` brackets its Open session run and `LV.load_into` its loads (`LV.answered` in `tools/live/lua/live.lua`),
  so live sets don't hang LinuxBox on the Lua the computers run now.

Left plain, on purpose: a project of your own (`open_tab` without `band`), the copy from before StudioSync (`webrestore`, yours), and the
Windows start (its helper). `tests/test_0_60_rt_linuxstart.lua` counts the plain `Main_openProject` calls in each file that opens projects,
so a new unanswered open of a band song fails the test.

## Checks

- `tests/test_0_60_rt_linuxstart.lua`:
  - REAPER's start on Linux: a band song whose open "holds" unless answering is on, then a project of your own. The band song opens
    answered, yours doesn't, and answering is on only around the band song.
  - A failing open still turns answering off.
  - No function in the extension: the plain open.
  - Wiring: `hand_over_tabs` opens only through `open_tab`, and the API is registered under the Linux guard only.
- `python tests/run.py --no-luals` on a clean export of HEAD plus this change: `fails 0`.
- `tests\build_webui_dock_test.cmd`: all ok, including the 3 new load-box checks. `extension\build_windows.cmd` builds.
- **LinuxBox, live:**
  - A Linux `.so` of this source, built on LinuxBox with CI's g++ line, was put in UserPlugins for the test only.
  - From the hook, `open_tab` on LV Checks opened it in 0.3 s with its warning answered. Answering was off afterwards.
  - Then a full start with Autostart on, from a local test copy of 0.67.1 with this `startup.lua`, and the plan WC Checks + LV Checks
    (the case that held). "(loading)" closed at +8 s, both tabs opened and Live sync started in both. The hook answered: deafened and
    muted, the web view open.
  - Afterwards LinuxBox was put back: the 1.0.43 `.so` (same md5), `__startup.lua` with the `-- STRESS-OFF` line (Autostart off, since the
    fix isn't released yet), the old `reopen.json`, test copy and temp files removed, and REAPER running. gdb stays installed there.

## Windows and Mac

- **The web view never waits, on any OS.**
  - Windows: WebView2 is created asynchronously (completion callbacks).
  - macOS: WKWebView is created synchronously, with no wait loop.
  - Linux: `dock_view_create` makes the XBridge, plug and view and returns.
  - Opening the dock early isn't a problem: it opened inside REAPER's load window on every LinuxBox start, with no harm.
- **Load boxes at start:**
  - Windows has the helper (`start_helper` in `lib/startup.lua`). The desktop started fine today.
  - The Mac hands tabs over with `-ignoreerrors`, and the Mac started fine. One gap is left: if the hand-over doesn't arrive within
    `HAND_OVER_WAIT` (20 s), the tab is opened the ordinary way, and its box could wait on a Mac nobody is at. The Mac's SWELL is Cocoa, so
    this answerer isn't built there.

## Not done / review later

- **Security (review later):** the answerer clicks only two REAPER-owned boxes, by exact title, and only while `open_tab` has it on for a
  band song. Like the Windows helper, it leaves missing files offline and changes nothing in the project.
- The Windows helper also writes the warning's text to `reopen-said.txt` for an Activity line. The Linux path doesn't (the quiet path never
  logged it on a Mac either).
- No change to the dock's open timing (`lib/uiopen.lua`). The proposed "no dock before the first defer pass" guard wasn't needed: the dock
  wasn't the cause, and it never blocks.
- To check after release on LinuxBox: switch Autostart back on, then restart with a band tab that lacks a plug-in (LV Checks). REAPER
  should open with no box left up.
