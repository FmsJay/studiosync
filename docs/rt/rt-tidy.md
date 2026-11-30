# rt-tidy: three loose ends after WP11 (2026-11-30)

Offline only. Committed on `realtime` through a private index, not pushed.

## 1. README matches what ships

`README.md` is rewritten for the web-view-only StudioSync (WP11, `docs/rt/rt-wp11.md`): 718 lines down to about 380.

- Gone: the ImGui panel and its pages, ReaImGui, SonoBus (Real time buffer, What you send's PCM choices, the SonoBus guest, private live
  audio), NINJAM and Time-sync, the producer's seat (Produce), the Play/Jam tab, Minimize and Themes, Prepare session as a script.
- New or rewritten: what StudioSync is (scripts plus the extension that draws the window and carries the link and live audio); Install
  (what each installer puts in: no ReaImGui, js_ReaScriptAPI and SWS stay, the Hop plug-in); a Requirements table per OS (WebView2,
  WebKit, WebKitGTK 4.1/4.0, js_ReaScriptAPI x86_64-only on Linux, Tailscale, Drive); StudioSync's window (how to open it, the nine tabs
  and their sub-tabs, the top bar and notes); Live audio and playing together (built in: Mute me, Deafen, Hold to talk, Talkback, the talk
  mic, Real time mode's Their time and In time, Jam, Follow, calls, browser guests, listening links); Actions (`band.SHOWN` and the rest);
  Drawing (Chat > Draw in REAPER); Share opening Health > Prepare this project.
- Kept, with places renamed to the web view's (Settings > This computer / Studio / Devices / Advanced, History > Changes / Versions /
  Mixes, Session > Who's here / Play together / Rooms): how sync works, who may change what, studios and projects, plug-ins everyone has,
  the pack, the API, backups, limits.
- Each place name and feature was checked against `lib/webui/shell.js` (labels), `tabs.js` (tabs), `lib/websettings.lua` (rows and their
  sections), the page files' headers and strings, `band.SHOWN`, the scripts' `@description`s, the installers and `extension/webui_dock.cpp`
  (WebView2 / WebKitGTK words). Where I couldn't confirm a detail cheaply (exact counts, timings of features I didn't trace), I left it out
  rather than keep the old wording.

`extension/direct.cpp`'s header comment no longer names the deleted `tools/ninjam-relay/njrelay.c` (comment only; no build).

## 2. Translated plug-ins stay on the Plugins page

`page_plugins.used` took a song plug-in as this computer's own when its GUID appeared anywhere in the track's `band_local_fx`, so a plug-in
with a stand-in (`{stand-in}for={original};`) dropped out of the used list. Now it matches only an entry's own id, `<id>for=`, the form
every writer uses (translations, drum maps, hops) and that `mirror` and `hops` already match. One line in `lib/page_plugins.lua`.

Test: `tests/test_0_60_rt_tidy.lua` part 1: a track with the original, its stand-in, a drum map and an untouched plug-in lists the original
and the untouched one only. It failed before the fix.

## 3. The Mac's reopen gap: no plain open of a band song

On a Mac, Autostart hands each reopened band tab to REAPER with `-ignoreerrors`. If it didn't arrive in `HAND_OVER_WAIT` (20 s), the tab
was opened with a plain `Main_openProject`, whose Project Load Warning could wait on a Mac nobody is at, holding every script (the Linux
answerer `StudioSync_AnswerLoadBoxes` isn't built for Cocoa SWELL). No C++ was needed:

- `lib/startup.lua` `hand_over_tabs`: after the wait it hands the tab over again, up to `startup.HAND_OVER_TRIES` (2) in all, each with a
  fresh 20 s.
- Still not there on a Mac: the tab is **left closed** and the log says so ("left closed so no load box waits; open it from Projects").
  The empty tab made for it is reused for the next one.
- The plain fallback stays only where `hand_over_tabs` runs on Windows (a test's `by_hand_over`; the Windows start has its helper). Linux
  never hands over (`startup.hand_over` returns nil) and opens through `open_tab`, answered, as before.
- Test: `tests/test_0_60_rt_tidy.lua` part 2, as a Mac: never arrives (2 hand-overs, the band song never opened plainly, your own project
  opened in the empty tab, the log line), the second arrives, the first arrives (one hand-over). `test_0_60_rt_linuxstart`'s wiring check
  (two `open_tab` calls in `hand_over_tabs`) still holds.

Trade-off: a Mac whose REAPER takes over 40 s to accept a hand-over now opens without that tab instead of with it (and perhaps a box). A
hand-over that arrives later still opens it.

## Checks

- `python tests/run.py --no-luals` on a clean export of HEAD plus this change (`git init`, `git add -A`): see the report.

## Untested / for James

- Never on a real Mac: a hand-over that times out (hard to force; the stand-in test covers the logic).
- README: read it once as a newcomer; it's shorter on purpose. `docs/rt/install-realtime.md` section 4 still lists SonoBus and ReaImGui
  (an internal note, not changed here).

## Review later (security)

- None new. The README states the existing trust model (shared folder trusts its members, studio roles are a shared file, guests hidden not
  locked, ntfy channel readable by anyone who knows it).
