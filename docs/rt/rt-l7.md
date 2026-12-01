# rt-l7: public guest links without Tailscale, live (2026-11-30)

Live check L7 of `docs/rt/remaining-2026-11-29.md`: rt-guestnet's "REAPER and phone checks" 1 and 3-7 (2, pasting the link into a chat
app first, is human). StudioSync 0.67.7, extension 1.0.46, song "LV Checks" (Smiley Studios), the desktop (d) and James's S23. The public
link, its code and the computer's name are redacted everywhere here and in the set's output.

**Short answer:** public guest links work end to end through Funnel on the internet path (desktop Chrome through Funnel's public
address): Join, hear, be heard, the take lands, "used already", Public links off, and tailnet links still work. Two product findings:
**takes land about 25 ms early** (the same on tailnet and public links, while the page says "in time to about 8 ms"), and **turning Public
links off doesn't always reach the page** (1 run in 3: a page that was reconnecting stays on "reconnecting"). On the S23 the public link
opened and Joined over Funnel on mobile data, but **hear, be heard and the take on the phone are still owed**: a desktop audio stall
spoiled those measures, and James took the phone back (Wi-Fi on) before the rerun.

## Results

| # | Item | Result |
|---|---|---|
| 1 | Make a public link on the desktop | **pass**: Public links on (Funnel `:10000` up), the link on `:10000`, the host lists the guest as public; the public code on `:8443` answered 403 and still worked afterwards |
| 2 | Chat-app preview first | not covered (human) |
| 3 | Join, hear the studio, be heard | **pass on the internet path** (desktop Chrome through Funnel's public address, 3 runs): joined in under 1 s, the page heard the source's bursts at -55.6 dB (sent at -60 dBFS), the host read the guest at 0.0003 (-70.5 dBFS, as predicted). **S23 on mobile data: Join passed** (redeem and socket over Funnel, live 0.3 s after Join, loopback test 41.6 ms); **hear and be heard still owed** (the desktop's audio had stalled during that run; see finding 5) |
| 4 | Record a take that lands in time | **fail against the page's own claim**: every take (tailnet and public, 6 runs) lands **25-27 ms early**, by the same amount every time, while the page says "in time to about 8 ms" (the design expected 10-30 ms). On the Funnel path, 2 of 4 takes also drifted 1.7-2.5 ms per second (45 ms over 18 s). S23: still owed |
| 5 | "Used already" in a second browser | **pass**: a fresh desktop Chrome through Funnel's public address got 403 "This guest link was used already, has run out, or was ended" (once redeemed, the code no longer even shows the page) |
| 6 | Public links off ends it | the guest and Funnel `:10000` were gone every time: **pass**. The page saying "Your session has ended": **2 runs of 3** (S23 rehearsal: yes; desktop: yes, in 1.27 s; desktop: no, the page stayed on "reconnecting") |
| 7 | Tailnet links still work | **pass**: a tailnet guest (`:8443`) after the public runs joined, heard, was heard and recorded a take (25-27 ms early, the same as on public links) |

How the S23's public run went (`L7_OFF_S=0`, the run before James took the phone back): the page opened at `:10000` through public DNS
over mobile data, "press Join to start" (the code not in the address, no cookie visible to scripts); Join at 32.5 s; live at 33.3 s;
loopback test 41.6 ms; the take started when the host played. The page then reported "The session's sound never reached this page"
because the desktop's REAPER audio had stalled (finding 5, found afterwards). Public links off: the page said "Your session has ended".
The page's socket also reconnected 4 times in 4 minutes (every 40-60 s) while there was no sound to send. That isn't explained yet; the
owed rerun should look at it.

## How it was run

`python tools/live/live.py run l7 --on d` (new set `tools/live/sets/l7.py`), three scenarios:

| Scenario | What |
|---|---|
| `l7 tailnet guest` | a tailnet guest link (`:8443`) in headless Chrome on the desktop: joins, hears, is heard, takes a take, measured against the source (check 7, and a dry run of everything the phone does) |
| `l7 public guest from the desktop` | Public links on, a public link, headless Chrome on the desktop reaching it as the internet does (`--host-resolver-rules` to the address public DNS gives: Funnel's relay); the same measures (checks 3-4 without the phone). `L7_DIRECT=1`: the public listener itself (`127.0.0.1:47320`), Funnel left out (diagnosis) |
| `l7 public guest` | the whole check on the S23 (below) |

### The phone

`tools/devices/guestnet.py` on top of rt-t1's `s23.py` (adb on its own server, port 5047; Chrome over CDP; new tabs only):
- **Mobile data:** the S23 was already on mobile data with Wi-Fi off when the check started (AT&T LTE), so Wi-Fi was left as found
  (the set turns it off and back on only if it was on).
- **No Tailscale on the path, without turning Tailscale off:** the S23's Chrome resolves names itself through public DNS: tailnet names
  don't resolve there at all (`ERR_NAME_NOT_RESOLVED` for the desktop's `:8443` and its short name, while the phone's own `ping` resolves
  them through MagicDNS), and the Tailscale VPN routes only tailnet addresses (12 routes, no default route; `vpn_routes()` checks this
  every run). So the public link goes to Funnel's relay over the phone's own mobile data, exactly as for a phone without Tailscale.
  `off_tailnet(secs)` (the phone's Tailscale off with the reconnect already scheduled on the phone) is built but off by default
  (`L7_OFF_S`): it wasn't needed, and it isn't in James's OK for this run.
- **The screen was off and locked.** With the screen off the phone dozes and Android blocks a background Chrome's network
  (`blocked=DOZE|APP_BACKGROUND`: every page answered `ERR_NAME_NOT_RESOLVED`). `allow_net()` puts Chrome on Android's temporary power
  allowlist for the test (`cmd deviceidle tempwhitelist -d ...`, what a push message does; it ends by itself). When Chrome's DevTools socket
  is missing (its process restarted in the background), `ensure_devtools()` starts Chrome's own main activity (no URL, behind the lock
  screen) and `home()` puts the home screen back afterwards. Nothing is tapped or typed; nothing outside Chrome is opened or read; no
  screenshots were taken.
- **The page runs by itself:** `open_guest()` opens the link in a new background tab with `guestfake.js` injected first, gives it a user's
  activation the way DevTools does (`Runtime.evaluate` with `userGesture`, so its own Join may start the AudioContext later), and starts
  the page's driver (`window.__l7.run`): Join, the loopback test, a take started once the host plays (the page stops it when the host stops,
  as it does for a person), and a log of everything the page shows. `reattach()` reads that log, removes the page's own `ss-guest*`
  localStorage keys, and closes the tab.
- **The second browser** (check 5) is headless Chrome on the desktop reaching the link through Funnel's public address.

### The fake audio source (no microphone or camera, anywhere)

`tools/devices/guestfake.js`, injected before the guest page's own scripts:
- `navigator.mediaDevices.getUserMedia` is replaced: a request for video, or one before the page has an AudioContext, is refused
  (`NotAllowedError`); an audio request is answered with a `MediaStream` made in the page's own AudioContext from **what the page plays**
  (the session mix, or the loopback test's clicks) through a `DelayNode` (20 ms) and a gain of 300 (+50 dB): a fake "cable from the output
  to the input". No device is opened, so no permission prompt appears; the desktop Chrome also had Chrome's fake-device flags.
- Nothing reaches the speaker: the guest worklet's connection to the destination is redirected through a gain of 0.
- A ScriptProcessor taps what the page plays: the 1 kHz level (Goertzel) and RMS per second ("the page hears the studio").
- The source: the desktop plays a track of 1 kHz bursts at uneven gaps (a generated WAV, -30 dBFS, track at -30 dB: -60 dBFS at the
  master; metronome off), so the guest hears -60 dBFS bursts and its cable sends them back at about -10 dBFS; the guest's volume at the host
  is 0.001 (-60 dB), so what it sends is about -70 dBFS on the desktop's output. Live audio stayed deafened and muted, nothing armed.
- In time: the guest's take (a loop of what it heard) lands on "<name> (guest)"; its bursts are found in the take's WAV as REAPER placed it
  (position, start offset, rate) and compared with the source's. The page's loopback test measures the cable (delay included), so a take
  that lands in time sits on the source. Varying the cable (20 ms, then 120 ms: round trip 41.6 / 141.6 ms) moved nothing in the result,
  so the cable cancels as designed and what remains is the product's.

## Findings

1. **Takes land 25-27 ms early (product; needs an extension change).** The offset is the same whatever the path (tailnet, Funnel, or the
   public listener directly), whatever the fake cable's delay (20 ms and 120 ms, measured round trips 41.6 and 141.6 ms, same result), and
   from run to run. How placement works: the page places a take at the link-clock stamp the mix carried, plus `outlat` (REAPER's
   `GetOutputLatency`, 14.5 ms here). The host turns that into a project position with play readings from `GetPlayPositionEx`, which is
   the audible position. But the stamp belongs to the audio hook's block, and on this computer (ASIO, 256 at 44.1 kHz) that block is about
   40 ms ahead of the audible position, not 14.5 ms. Lua can't supply the right figure: `GetPlayPosition2Ex - GetPlayPositionEx`, read
   from the main thread, is 67-72 ms and jitters. **Extension change needed (not made: no rebuilds here):** either stamp each guest mix
   block with the hook block's own play position (read in the pre call with `GetPlayPosition2Ex`, as Jam's `on_jam_audio` does in
   direct_audio.cpp), or report the measured hook-minus-audible offset (in `StudioSync_WebUIStatus`) so that `guestweb.lua` sends it as
   `outlat`. The page's "in time to about 8 ms" should then follow the real figure.
2. **Takes drift on the Funnel path (2 of 4 runs, 1.7-2.5 ms/s).** The page's pace control sets how fast the guest hears the session.
   After Funnel's jitter it read the session about 0.2 % fast for the whole take, so a take played along to it came out 45 ms short over
   18 s. On the tailnet the drift was 0.05 ms/s. For rt-audio3 or C9 (Opus on the public socket) to look at.
3. **Public links off doesn't always reach the page (Lua fix proposed, not made).** `audience.public_off` ends the guests and then closes
   Funnel straight away. The page shows "ended" only when it gets the socket's 1008 close or its event stream is refused. A page whose
   socket happens to be reconnecting at that moment gets neither before Funnel is gone, and then keeps reconnecting forever. Here the
   socket was reconnecting because it had dropped while the take uploaded (finding 4). Proposed fix: close Funnel a few seconds after
   the guests are ended (a deferred step, not a blocking wait), so a reconnect is refused with 403 and the page ends.
   `tests/test_0_60_rt_guestnet.lua` expects Funnel to be closed within the same call, so it needs the same change.
4. **The live socket dropped while a take uploaded through Funnel.** In the desktop public runs the 3.7 MB take took about 12 s to upload,
   and the socket reconnected once within 3 s. Over the tailnet it never dropped. The likely cause is the server's rule that a guest who
   takes nothing for 2 s is gone, while the upload fills the path. Harmless by itself, but it causes finding 3.
5. **The desktop's REAPER audio stalled twice** (15:57-16:20, and again some time before 16:54). `Audio_IsRunning` said 1, but the play
   position was frozen and the audio hook wasn't called, so every guest heard nothing ("The session's sound never reached this page").
   `Audio_Quit` + `Audio_Init` through the eval hook brought it back both times; deafen and mute stayed on. The set now refuses to run
   when the hook isn't being called (`audio_alive`). The cause wasn't looked into (L5 also saw the desktop's audio stop).
6. The page restarts its audio once when Join is pressed before the guest topic has arrived: `S.rate` falls back to 48000, then the first
   frame says 44100 ("The session's sample rate changed"). Harmless; seen on tailnet pages that were joined at once.
7. The product allows 12 guest links an hour (`guestweb.MAKE_HOUR`). Each scenario uses one, and this run hit the cap twice.

## Not covered

- Check 2 (the chat app's link preview) is human (rt-guestnet section 3); the offline tests cover a preview's GET using nothing.
- The phone was never off Tailscale (not needed: its Chrome doesn't use the tailnet, above), and no laptop off the tailnet was used.
- Hearing and being heard are measured as signals (the page's tap, the host row's level), not by ear.
- Opus on the public socket (C9) is not built; this run measured PCM over Funnel.

## Clean-up

- The desktop: every scenario's tracks deleted (live.py's clean-up), the source WAVs and the guests' takes deleted from the song's
  folder, Public links off and Funnel `:10000` gone (checked), no guests left. Live audio stayed deafened and muted throughout, nothing
  was armed, nothing was saved. Its audio device was reset twice (finding 5).
- The S23: left on mobile data as found (Wi-Fi was already off when the check started). James has since turned Wi-Fi back on himself and
  is using the phone, so the phone part stopped there. Its Tailscale was never touched. The set closed its guest tabs. Three blank error
  tabs (`chrome-error://`) left by the first attempts were closed too: at least two were this check's, and the third may have been an
  old error tab of James's. Chrome's temporary power allowlist ended by itself. The guest page's URL is in the phone's Chrome history (its
  code was used and has ended). No screenshots were taken.

## Owed (needs the S23 again: James's OK, and the phone idle)

`python tools/live/live.py run l7 -k "l7 public guest" --on d` runs the phone scenario (that `-k` also matches the desktop one): hear, be
heard and the take on mobile data, and item 6 on the phone again. The phone must be untouched for 10 minutes first (`s23.busy`).
