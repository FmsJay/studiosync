# rt-l7fix: five fixes from the 11-30 live checks

A small fix package from rt-l7 (`docs/rt/rt-l7.md`), rt-l6 (`docs/rt/rt-l6.md`), rt-l8 (`docs/rt/rt-l8.md`) and rt-l5's "Cause" note.
Three items change the extension (1, 3, 4), so they need the next extension release. Items 2 and 5 are Lua only. EXT_VERSION was not
bumped and no DLL was committed. Nothing was run live.

## 1. Guest takes landed 25-27 ms early (extension + Lua)

**Cause (rt-l7 finding 1):** the guest page places a take at the link-clock stamp of the session-mix block it heard, plus the page's
`outlat`. The host turns that time into a song position using play readings taken with `GetPlayPositionEx`, which is the audible
position. The stamp is the audio hook's block, and on the desktop's ASIO that block runs about 40 ms ahead of the audible position. The
page only added `GetOutputLatency`, which is 14.5 ms.

**Fix: measure the lead and send it as `outlat`.** Two options were on the table. Stamping each block with its own play position would
change the wire format, the worklet, the page and the take path (`phonerec.place`). Measuring and reporting the offset fits the existing
link-clock path, so that's the one built:
- `extension/rtaudio.cpp`: the hook's pre call (before REAPER processes the block) reads `GetPlayPosition2Ex` and the play state, the way
  Jam's `on_jam_audio` does, and passes them to `webui_guest_pre` (`extension/webui.cpp`/`.h`).
- `webui_guest_audio` keeps that position and the play flag beside the block's link-clock stamp, under the same seqlock.
  `StudioSync_WebUIStatus` now says `"gblock":{"t":<link clock>,"pos":<play position>,"play":<bool>}` (only while guests are live,
  because that's when the stamp is written).
- `lib/guestweb.lua`: each status read (every 0.5 s) while REAPER plays, `guestweb.lead_of` compares that block with the play reading
  taken in the same tick: `lead = (blk.pos + (t - blk.t) * rate - pos) / rate`. Readings older than 0.5 s, and leads outside 0-0.5 s
  (a seek or a loop between the two readings), are dropped. The guest topic's `outlat` is the median of the last 21 leads
  (`guestweb.outlat`). With fewer than 3 leads it falls back to `GetOutputLatency`, as before.

**Transport states:** playing and recording both set play bit 1, so leads are measured in both. Stopped: no new leads are measured and the
last ones are kept. The lead belongs to the device, not the transport, and a take is placed after the host stops. Before the first play
since Live sync started there's no measurement, so `outlat` is the old `GetOutputLatency` figure. Takes only start when the host plays, so
by the time one is placed the lead has been measured.

**Why it's consistent:** the placement readings and the lead both use main-thread `GetPlayPositionEx` against `StudioSync_DirectNow`. The
lead measures how far the stamped block is from the line those readings draw. So the take lands at the block's own play position, which is
what the guest played along to. rt-l7 found that main-thread `GetPlayPosition2Ex - GetPlayPositionEx` jitters (67-72 ms). That figure
isn't used here, because the block's position is read in the hook, on the hook's own clock.

**Tests:** `tests/test_0_60_rt_l7fix.lua` covers `lead_of`, rate, stale and jump cases, the median, the topic's `outlat` before and after
measuring and while stopped, and `phonerec.place` landing on the block's position. `tests/webui_test.cpp` checks that the status carries
the pre call's position.

**Verify live (after the extension release):** `python tools/live/live.py run l7 -k "l7 tailnet guest" --on d`, then `-k "l7 public guest
from the desktop"`. The take's offset against the source should now be within a few ms, not -25 to -27 ms. Also read the guest topic's
`outlat` (about 0.040 on the desktop's ASIO, not 0.0145). Optional: rerun with the 120 ms fake cable to confirm the cable still cancels.
The Funnel drift (rt-l7 finding 2) is a separate issue and isn't touched here.

## 2. Public links off sometimes left a page on "reconnecting" (Lua)

**Cause (rt-l7 finding 3):** `audience.public_off` closed Funnel straight after ending the guests. A page whose socket was reconnecting at
that moment never got the 1008 close or a refused event stream, so it kept reconnecting. Shutting the public port at once (the `start()`
without a public port) would have caused the same thing.

**Fix (`lib/audience.lua`):** `public_off` still ends every public guest and revokes every public listening link at once, and Public links
read as off at once (`public_on()` is false, so no new public link can be made). It then writes `"audience public closing"` = now +
`CLOSE_AFTER` (5 s) to ExtState (persisted). Until then `start()` keeps the public port open, so a reconnecting page's request is refused
with 403 and the page says "Your session has ended". `audience.close_due()`, called from `audience.tick` (once a second), then closes Funnel
and shuts the port. The deadline is kept in ExtState, so a REAPER that quits within those 5 s closes Funnel at its next tick. Turning Public
links on again within those 5 s clears the pending close, so the new Funnel isn't closed under it.

**Tests:** `tests/test_0_60_rt_guestnet.lua` and `tests/test_0_60_rt_audience.lua` now expect Funnel kept and the port open right after
Public links off, both closed after `CLOSE_AFTER` (from the tick and from `close_due`), a close only once, and no close when Public links
came back on. `tools/live/sets/l7.py` waits up to 20 s for Funnel `:10000` to go (`funnel_gone()`) instead of checking at once.

**Verify live:** `python tools/live/live.py run l7 -k "l7 public guest from the desktop" --on d`, several runs. Check 6 should read "Your
session has ended" every time, including a run where the socket is reconnecting at Public links off (the take upload over Funnel causes
that, rt-l7 finding 4), and `funnel_gone` should be true.

## 3. The controller's first click only brought REAPER forward (extension, `remotectl.cpp`)

**Fix:** on a new Allow (`grant_at` changes while control is on), REAPER's timer brings the shared window forward once. It retries on each
tick until the window is found, and gives up when control ends. `bring_forward` restores the window if it's minimized, then briefly attaches
to the foreground window's input (`AttachThreadInput`), calls `BringWindowToTop` + `SetForegroundWindow`, and detaches. This is the usual way
round Windows' foreground lock for a background process. No input is injected: from REAPER's main thread that would wait on StudioSync's
own low-level mouse hook. Where Windows still refuses, it flashes REAPER's taskbar button and the first click raises REAPER, as before. The
call targets the window's root, so a plug-in window works too. The Mac and Linux paths are unchanged (`_WIN32` only).

**Verify live:** rt-l6's s3/s5 (`python tools/live/live.py run l6 -k s3 --on d`, and `-k s5`) with another program in front and without
the harness bringing REAPER forward first (its pre-step from 320e9a5): the first injected click should count. Watch for one thing: REAPER
now covers the sharer's browser on Allow. Check that the sharer's page keeps posting `status` every 50 ms, because an occluded Chrome window
can throttle timers (pages with an active WebRTC call usually aren't throttled).

## 4. The strip opened full size for 1.5 s first (extension, `webui_dock.cpp` `show()`)

**Fix:** when `show(2)` opens a new floating window with the strip pending, the window gets the strip's mode, frame (none), owner,
position and size (`want_rect(w, DOCK_WIN_STRIP)`) at once, and opens without taking focus (`SW_SHOWNA`), as `set_mode` does for the strip.
Because `w.mode` is already the strip's, `save_rect` never stores that small rect as the full window's place. When the page loads,
`on_ask` applies the pending strip as before, which tells the page. Until then the strip shows blank. A visible window was chosen over
"hidden until loaded" so that a page that never loads still shows something. A failed load still closes it and offers the browser, as
before. Full and docked opens are unchanged.

**Verify live:** `python tools/live/live.py run ui11 -k ui4 --on l` (the laptop). The window should measure about 380 x 36 from the first
sample, with no 1673 x 912 frame at 30 ms.

## 5. The audio watchdog (Lua)

**Why:** RTX 4080 driver fault bursts froze REAPER's ASIO callbacks three times on 11-30 while `Audio_IsRunning()` still said 1 (rt-l5
"Cause", rt-l7 finding 5). Every live-audio listener heard nothing until someone ran `Audio_Quit(); Audio_Init()` by hand.

**What (`lib/liveaudio.lua`):** `liveaudio.watchdog(mem, now, callbacks, running, busy)` is the pure decision. `liveaudio.watch`, called
from `liveaudio.tick` (every 0.5 s while live audio runs for the studio), feeds it and acts on what it says:
- `StudioSync_LiveAudioStatus.callbacks` hasn't moved for `WD.STILL` (3 s) while `Audio_IsRunning() == 1`: reset with `Audio_Quit()` +
  `Audio_Init()`.
- At most one reset every `WD.GAP` (60 s). A reset after which the callbacks still haven't come within 3 s counts as a failure. After
  `WD.FAILS` (3) failures within `WD.SPAN` (10 minutes) it stops trying until the callbacks move again.
- Never while REAPER renders (`EnumProjects(0x40000000)`, the project being rendered), with no audio device (`GetAudioDeviceInfo`
  IDENT_OUT and IDENT_IN both empty or not open), with REAPER's audio off (the existing once-a-session reopen covers that), or with live
  audio not running. Coming out of any of those, it counts from the start again.
- Plain words in the log: "REAPER's audio froze at HH:MM (its device stopped calling back though REAPER said it was running), so StudioSync
  reset the audio device...", then "REAPER's audio is running again", or the give-up message, which says how to restart the audio (Options >
  Preferences > Audio > Device, Apply, or restart REAPER).
- Web Health: the live audio row (`liveaudio.health_row`, which reaches web Health through `direct.health_rows`) adds the last reset for
  10 minutes. After a give-up the row turns yellow with that message until the audio comes back.
- No extension change: the counter, `Audio_IsRunning`, `Audio_Quit`/`Audio_Init` and the render check are all available to Lua.

**Tests:** `tests/test_0_60_rt_l7fix.lua` covers moving and still callbacks, the 3 s threshold, a reset that works ("back", not a
failure), the 60 s gap, three failed resets leading to "gave up", staying stopped, coming back, and no reset while rendering, without a
device, with REAPER's audio off, or with live audio stopped. It also runs `liveaudio.watch` against stubs: no reset during a render or
without a device, then one `Audio_Quit` + `Audio_Init` with the log line, "running again", and no second reset within the minute.

**Verify live:** a frozen ASIO stream can't be produced on purpose. Two options:
- **Read only:** run Live sync with live audio on (deafened and muted) and confirm the log and Health show nothing unusual for 10 minutes,
  including while rendering a print and with the transport stopped.
- **The real thing:** when the next GPU fault burst happens (`gpu-faults.log`), the log should show the reset within about 3-4 s of the
  freeze, and callbacks should resume, with no manual reset needed.

A direct test is to make `callbacks` stand still: stop live audio's hook through the eval hook without stopping the engine. There's no clean
API for that, so it isn't recommended on James's REAPER.

## Files

- Extension: `extension/webui.cpp`, `extension/webui.h`, `extension/rtaudio.cpp` (pre call only, inside the REAPER-only part),
  `extension/remotectl.cpp`, `extension/webui_dock.cpp`
- Lua: `lib/guestweb.lua`, `lib/audience.lua`, `lib/liveaudio.lua`
- Tests: `tests/test_0_60_rt_l7fix.lua` (new), `tests/test_0_60_rt_guestnet.lua`, `tests/test_0_60_rt_audience.lua`,
  `tests/webui_test.cpp`
- Live set: `tools/live/sets/l7.py` (waits for the deferred Funnel close)

## Review-later (security)

- For `CLOSE_AFTER` (5 s) after Public links off, the public port and Funnel stay up. Every public guest is already ended and every public
  listening link revoked, so the port only answers 403. A redeem of a public code that hadn't been used yet is refused because the guest
  was ended (code ""). Worth confirming in the security pass.
- `bring_forward` uses `AttachThreadInput` with the foreground window's thread for one call. If that thread is hung, the attach is
  undone at once, but a review should confirm that REAPER's main thread can't stall there.
- The watchdog calls `Audio_Quit`/`Audio_Init` by itself. It's rate-limited (1/min, gives up after 3 failures in 10 minutes) and never runs
  while rendering. A reset during a recording would drop the take in progress, but a frozen device records nothing anyway.
