# rt-l5: live audio through the relay, on the real network (2026-11-30)

Live check L5 of `docs/rt/remaining-2026-11-29.md`: extension 1.0.41+ forwards live audio through a relay (rt-audio4) instead of mixing
it at a hub, and that had never run on a real network. Measured with `tools/ears` (tone tracks only) on StudioSync 0.67.3, extension
1.0.45, song "LV Checks" (Smiley Studios), computers d (desktop), l (laptop) and m (the Mac). LinuxBox (x) was in the room's live audio
(another agent's runs) but was never driven or read.

**Short answer (first round, 0.67.3): the relay's audio path could not be measured, and the relay's lease misbehaves on the real network.
C4's "delete the hub mix" is not safe yet.** The direct path to the Mac over the internet passed an hour of checks (below).

**Second round (0.67.4, extension 1.0.46, rt-lease's fix and `ears_want`): the relay carried sound on the real network for the first
time**, desktop -> laptop (relay) -> Mac: 12 of 13 relayed minutes pass against 13 of 13 direct ones in the same half hour, same latency
(median 213 vs 210 ms), one 10 ms hole. The 5 s flap is gone, but the lease still moved about 50 times in 26 minutes, following the
laptop's audio stalls; then the desktop's REAPER audio stopped (08:16, not recovered) and ended the run at minute 26. C4: still not yet.
See "Second round" at the end.

## The computers as found

| | Audio device | Network path from d | Live audio |
|---|---|---|---|
| d | Focusrite USB ASIO, **44.1 kHz**, 256 | | deafened, muted |
| l | **not running**: REAPER's audio device doesn't open (WASAPI, Voicemeeter In 5 / Out A5; its Yamaha ASIO interface isn't connected). StudioSync's own Audio_Init retries all failed since 02:07 ("it didn't start: look at Options > Preferences > Audio > Device"), and so did one more `Audio_Init` from this check | Tailscale direct, LAN, 1 ms | deafened, muted; `callbacks` 0, `srate` 0 |
| m | CoreAudio Universal Audio Thunderbolt, 48 kHz, 512 | Tailscale **direct** to its public address (no DERP), 80-82 ms ping | deafened, muted throughout |

The laptop's device was left as it was: changing REAPER's audio preferences on James's laptop isn't this check's to do. With no audio
callbacks it can't send, and it decodes nothing (AOO's sinks run in the audio callback), so **the laptop could take no part in any sound
run**. That left one sender (d, the only computer allowed to send besides l) and one listener (m).

## How the relay is chosen, and how this check forced it

- Lua (`lib/liverelay.lua`) turns the relay on when every computer on the live-audio list says `lrelay` for 10 s (all four did), tells the
  extension `{"on":1,"all":A,"order":[...]}` with `StudioSync_LiveAudioRelay`, and only when its own answer changes. `all` is hub_plan's
  answer (room of 4+ with two or more sending); otherwise the relay only carries a bandmate a listener gets nothing from directly
  ("gaps"). The order: the song's hub, then wired computers, then by name. The extension keeps the lease (term, then lower address wins).
- Found: relay on, `all` false, the desktop holding (term 56) on d, l and m.
- Forced: `ears.lua relay json=... secs=N after=...` (new) tells the extension directly and again every second for N s (Live sync would
  otherwise only re-send on its own change), then the `after` json. With `{"on":1,"all":1,"order":[laptop first]}` on d, l and m the laptop
  took the lease at term 57 within a few seconds on all three.

## Why the relay's audio path can't be measured under the rules (a design finding)

The relay forwards a stream only to listeners that ask for it, and a listener asks only for streams it would hear:
`relay_watch` builds the `'F'` want bits from `!mute && gain > 0` (Talk) and `!mute && pgain > 0` (Play), and `relay_forward` skips any
listener without that bit. **Deafen mutes every bandmate** (`liveaudio.hear_plan`), so a deafened listener asks for nothing and is never
relayed: it keeps hearing every sender directly (`'M'` stays 0). Volume 0 does the same. James's limits for this run keep Deafen on at
every listener (only a *sending* computer may turn it off for a step), so no listener here can ever be sent a relayed copy.

Seen live, with the relay forced to `all` and the laptop holding: on the Mac the desktop's entry stayed `relayed=false`, `fwd_ago`
1e6, and the laptop forwarded nothing (`fwd_pps` 0, `fwd_kbps` 0). (Here a second reason stacked on it: a holder only offers bandmates it
hears itself, its `'H'`, and the laptop with no audio callbacks never saw anyone's stream start: `streaming=false` for all.)

The ears run under that forced relay (a2) is therefore one more direct run, and says nothing about the relay's sound.

What would make it measurable (for James to choose; none done here):
1. **His OK for a listener to want the stream at an inaudible level**: Deafen off on one listener with live audio volume 1e-6
   (-120 dB; `ears.lua` formats volume with `%.4f`, so it needs a small change to pass 1e-6), or the per-bandmate gain set straight in the
   extension while Deafen stays on in the UI. Either is, functionally, Deafen off on a receiver.
2. **A test-only want** in the extension: an armed ears tap (`StudioSync_LiveAudioEars`, a local call) counts as a want for its stream,
   so a deafened listener is relayed for the tap and hears nothing. Product code: not done here (rule 3).
3. A second working sender: the laptop's audio device back (James), then d and l both send tone with Deafen off for the step, each the
   other's listener at volume 1e-6 (1. again for the listener side).

## The lease on the real network: it flaps (product bug)

**Before anything was forced** the Mac's relay block said `claims 46, handovers 44, yields 1` after about 46 minutes of live audio: it had
claimed and handed the lease on about once a minute. The desktop then held at term 56.

**After the forced hold ended** (its `after` json put the desktop first in every order again) the room never settled. l5_mon.py, every 5 s
(times MST): the laptop claims and hands over every ~5 s, the term climbs about 12 a minute (61 at 04:37:13, 88 at 04:39:38, 114 at
04:41:53; 149 two minutes into the gate; the gate's numbers below), the desktop's `claims` stay at 2, and every few looks the desktop and
the Mac name **LinuxBox at term 57** as the holder (first column: seconds, the clock's last four digits):

```
8638 d:linuxbox.tai t57 c2 h2 y0 | l:me           t62 c6 h5 y0 | m:james-laptop t62 c46 h44 y1
8643 d:james-laptop t62 c2 h2 y0 | l:me           t63 c7 h6 y0 | m:james-laptop t63 c46 h44 y1
8653 d:james-laptop t64 c2 h2 y0 | l:me           t65 c9 h8 y0 | m:linuxbox.tai t57 c46 h44 y1
```

The mechanism, from `extension/rtaudio.cpp` `lease_tick` / `relay_ctl_l`:
- When the desktop's lease ended (handed to the laptop by the forced order), LinuxBox claimed too (term 57). LinuxBox and the laptop don't
  hear each other's live audio: the laptop's entry for LinuxBox said `heard_ago` 3107 s (nothing from it since about 03:55), while
  Tailscale between them is direct and 1 ms, so it's StudioSync's peer lists or the other agent's VM network rules (x wasn't looked at).
  So each holds its own lease. The desktop and the Mac hear both.
- The laptop's order has the desktop first; after `LEASE_HANDBACK` (5 s) it hands over: `'L'` with the flag and ttl 0.
- The desktop takes a handover only when no other lease is valid: `claim = hand_to_me.exchange(false) && !best`. LinuxBox's term-57 lease
  is valid (it renews every 0.5 s), so the handover is dropped (and `hand_to_me` consumed). The desktop's rank claim has the same `!best`.
- The laptop, with no valid lease it can hear, claims again `LEASE_STEP` later (term + 1) and hands over again 5 s after. Forever.
- LinuxBox never yields: it never hears a higher term. It doesn't hand over to the desktop either (its own order, not read).

Effects: for as long as two holders can't hear each other and a third, ranked before both, hears both, (1) the term climbs without end and
one computer re-claims every ~5.3 s, (2) the listeners in between switch holders every few seconds (here: between the laptop's current term
and LinuxBox's 57, whenever the laptop's lease has lapsed), so in an `all` room every relayed stream would change relay every few seconds,
and (3) the computer the order wants never gets the role. The rt-audio4 design says two holders "can exist only where they can't hear
each other; a listener that hears both follows the higher term": true, but nothing makes the lower holder learn of the higher term, and the
preferred computer in the middle is locked out. relay_test's partition case heals because its two holders hear each other again.

Possible fixes (not built): take a handover whose sender's term is above every valid lease (`claim = hand_to_me && (!best || bt < handed
term)`, claiming above both); have a computer that hears two holders tell the lower one (or relay the higher `'L'` to it); never hand over
to a computer whose own view shows another holder; and don't let a computer whose audio isn't running hold the lease (the laptop held for
minutes with no audio: a holder that hears nobody relays nothing).

It ran from about 04:35 until 05:40, when the desktop took the role (term 771) and the room settled on its own, presumably once LinuxBox
heard the laptop again or changed its own relay settings. This check's forced order is what split the lease, but the Mac's 46 claims
before it show the same thing happens without help.

## Ears: the desktop to the Mac, direct over the internet

Setup (rig.sh, new `RIG`/`SONG`): the pattern loaded into the desktop's gmem; the test track "XT Ears" on the desktop (band_local
"yours": never sent; armed, no input, no master send); the desktop `live role=send volume=0 guard=...` (Play only, so never the
call mic; Deafen and Mute me off for the run, volume 0 so nothing is heard there; a guard puts Deafen back by itself if the runner dies).
The Mac untouched: Deafen and Mute me on, nothing armed, its tap is the extension's own (`StudioSync_LiveAudioEars`, before any level).

| Run | Path | Latency (stamped) | Gaps | Level | Speed error | Steady (lag spread in the run) | Verdict |
|---|---|---|---|---|---|---|---|
| a1 | d -> m, relay as Live sync had it (desktop holding, gaps mode) | 170.9 ms | 0 | -0.00 dB | 0.99979 | 38.4-41.2 ms (one lone window dropped) | pass |
| a2 | d -> m, relay forced `all`, laptop holding (m not relayed: deafened) | 241.2 ms | 0 | -0.01 dB | 1.00004 | 3.0-4.4 ms | pass |

The Mac's status for the desktop's Play: buffer 90 -> 150 ms between a1 and a2 (`play_latency_ms` 245 -> 191 as it settled),
`play_underruns` / `play_resyncs` 2 -> 3 -> 7 over a1, a2 and the minutes before the gate, `loss` 0. Neither tap caught one inside
the pattern's loud part; the gate did (below).

### The hour-long gate (04:43-05:43 MST): direct, d -> m

Run unattended (`l5_gate.py`, scratch): every minute the Mac's tap armed (25 s, waiting for sound), the desktop's own tap armed, the
pattern fired, both WAVs compared with `ears.py wav --stamps`; `l5_mon.py` read all three statuses every 30 s. The relay stayed as Live sync
had it (gaps mode; the Mac, deafened, never relayed), so this is the direct internet path with the lease flapping in the background. The
desktop sent with a 72-minute guard; Deafen went back on right after.

| | Result |
|---|---|
| Runs | 60, **46 pass, 14 fail** |
| Latency (stamped, sender's block out to the Mac's ears) | median **204 ms**, 155-358 |
| Gaps | **5 runs** with a hole: g03 30 ms, g13 130, g17 140, g18 160, g58 30 (490 ms in the hour) |
| A latency step inside a run (sound dropped or repeated) | g03 +123 ms (with its gap), g13 +50, g15 +56, g17 +100, g42 -39, g50 +55 |
| Pitch off by more than 0.2 % (speed only) | g11 1.00245, g21 0.99782, g29 1.00289, g34 1.00325, g38 1.00258, g42 0.9979, g59 1.00282 |
| Level | -0.02 to +0.04 dB in every run; spectrum (chirp, band) within limits in every run |
| The Mac's counters for the desktop over the hour | `play_underruns` 7 -> 28 and `play_resyncs` 7 -> 28 (21 each), Talk `underruns` 40 -> 63, `play_trims` 0 -> 1, `loss` 0 |
| The path | `rtt_ms` median 86 (78-172); `hold_ms` (the longest wait between datagrams lately) mostly 100-130, up to 152; Play's buffer median 152 ms (57-320), `play_latency_ms` median 206 (116-380) |

Reading it:
- **Nothing is lost on the wire** (`loss` 0): every fault is a **hold**, the internet path pausing longer than the jitter buffer. At g03
  the 30 s look shows it: `rtt_ms` 147, `hold_ms` 152, Talk underruns +1, Play underrun and resync +1, and in the tap a 30 ms hole, then the
  rest of the pattern **123 ms later** than before (`l5_steady.py`: 0.4 ms -> 123 ms at 1.0-1.5 s into the tap, steady after). A Play
  resync re-buffers and keeps the extra delay until the stream next falls silent. About one such hold every 3 minutes.
- **The pitch moves 0.2-0.3 %** for part of a run in 7 of 60: the read-rate control (`pace.h`) speeding up or slowing down a stream to
  bring its buffer back after a hold, during the pattern's tone ladder. 4-5 cents: not something a listener would call out of tune,
  but it is the rate control bending pitch, which rt-audio3 already named.
- Between bursts the buffer comes back down (latency 155-200 ms again by the next run), so a hold costs one hole plus up to ~120 ms more
  delay for the rest of that phrase.
- This is the case rt-audio4's recommendation 1 (our own jitter buffer with Opus PLC and WSOLA) is for: a lone hold becomes a soft patch
  instead of a hole and a resync, and the size moves by setpoint instead of re-buffering. Relay or not doesn't change it: a relay adds a
  second internet leg, so on this path it would add holds, not remove them.

The lease during the gate (from the same looks): the term went 126 -> 771 (about 10.7 a minute); the laptop claimed 643 times and handed
over 643 times; the desktop claimed once, at 05:40, when it finally took the role (the laptop's `yields` 0 -> 1) and the room settled at
term 771 with the desktop holding everywhere. So the flapping lasted from about 04:35 to 05:40 and ended on its own; what changed at
LinuxBox at 05:40 wasn't looked at.

## Harness fixes (tools/ears)

- `ears.py wav`: with two different nominal rates (the desktop at 44.1 kHz, the Mac at 48) the receiver was resampled to the sender's
  rate and then stretched again by the devices' rates: a receiver in step read `speed_error 1.088`, `aligned false`, 1000 ms of gaps.
  The receiver's device rate is now taken in the sender's samples. Test: `test_wav_two_nominal_rates`.
- `ears.py`: `steady` left out a lone window (off from both neighbours, which agree): the click train matched a click off (132 ms between
  41 ms windows failed a1, which had no gap). A real step moves every later window and still fails. `drop_lone`, `steady.outliers`;
  test `test_drop_lone`.
- `ears.lua`: `song=` (default "Cross Test"; it only ever worked there); `relay` mode (the relay straight to the extension, held for N s,
  then an `after` json); `live role=send guard=N` (a watchdog in REAPER that restores Deafen and Mute me by itself after N s, unless a
  later send or restore stands it down: an unattended run can't leave Deafen off).
- `rig.sh`: the Mac (m: a scratch folder only, never the jsfx or a track), `RIG` (which computers; default d l x as before), `SONG`,
  `POLL=0` (taps only), and every call through `tools/live/live.py`'s transport, which takes each hook's `.evallock` (the laptop's path
  didn't: rt-ears "Left").

## Not done

- **The relay's sound** (holds, rescues, `fwd_kbps`, a relay stall or restart heard in a tap, rt-audio4 section 10 steps 3-8): needs a
  listener that asks for the stream (above) and a working laptop or LinuxBox as the second leg.
- **The holder going and coming back**: with the lease split between LinuxBox and the laptop it would have measured that bug again, not a
  handover; and a `kill -STOP` of a REAPER isn't in this run's limits.
- **Talk streams**: Talk is a hardware input, so tone tracks can't feed it.
- **The hub restart** of L5: the mix isn't used in this room (the relay gate is open on all four), and no REAPER restart was allowed.
- **rt-p11/rt-p12's Jam, full-quality copy and browser-guest re-runs**: not reached; Jam and the copy need a second computer with audio.

## Clean-up

- The desktop: `live role=restore` (Deafen and Mute me on, source and volume as they were), "XT Ears" deleted (an undo block; nothing
  saved), ears.jsfx removed from Effects. Read back: Deafen 1, Mute me 1 and no armed track on d, l and m. The pattern stays in gmem
  `StudioSyncEars` on the desktop until REAPER restarts (memory only).
- The Mac: Deafen and Mute me were never changed, nothing armed, nothing installed; its scratch folder `/tmp/rt-ears` removed.
- The laptop: nothing changed (one `Audio_Init`, as StudioSync's own retry does; its audio still doesn't run).
- The relay: every forced setting ended with its `after` json (the desktop first, gaps mode); at the end all three show the desktop holding
  at term 771, with Live sync's own settings in charge again whenever its answer next changes.
- No project saved; no REAPER restarted; LinuxBox never driven or read.

## C4: is "delete the hub mix" safe?

**Not yet.** C4 was to run "once L5 passes", and L5 didn't run the relay's sound at all:
1. The relay's audio path has still never carried sound on a real network: under these limits no listener asks for a relayed copy
   (Deafen), and the second computer that could send or listen (the laptop) has no running audio device.
2. The lease, which decides who relays, flapped for an hour on the real network (the claim rule above), and had flapped on the Mac before
   this check touched anything. In an `all` room every relayed stream would have changed relay every ~5 s.
3. Deleting the mix removes the only fallback that has been heard working over the internet (rt-ears h1/h2), while what replaces it is
   proven only on the simulated network.

The direct path itself is sound enough to build on (level, spectrum, speed and timing right when the path behaves; faults are holds),
so the order I'd take: fix the lease claim rule (a native test with a one-way partition: two holders that can't hear each other and a
preferred computer that hears both), give the relay a way to be measured by a deafened tap (or James's OK for an inaudible listener),
bring the laptop's audio back, run L5's relay steps then, and only then delete the mix. rt-audio4 recommendation 1 (our own jitter buffer)
matters more for what James will hear over the internet than the mix's deletion does.

## Second round: StudioSync 0.67.4, extension 1.0.46 (07:35-08:55 MST)

After rt-lease (`docs/rt/rt-lease.md`: a handover is an offer; no audio, no lease; the test-only `ears_want`) and James switching the
laptop's device (WASAPI Voicemeeter Out A5 / In 5, 48 kHz, running). LinuxBox was suspended and left so; the laptop held the relay.
Found: d holding at term 4 on all three, gaps mode.

Setup as round one (the desktop sends the pattern, Play only, volume 0, guard; the Mac deafened and muted, nothing armed). The relay
forced on d, l and m: `{"on":1,"all":1,"order":[laptop, ...]}`, held, `after` = the desktop first in gaps mode; on the Mac the same with
`want=1` for relayed runs. The laptop took the lease within seconds (term 5).

### Single runs

| Run | Path | Latency | Gaps | Steady | Verdict |
|---|---|---|---|---|---|
| b1 | d -> m direct (Live sync's state) | 189.3 ms | 0 | -4.6 to -1.8 ms | pass |
| r1 | d -> l (relay) -> m | 187.5 ms | 0 | -13.4 to -7.3 ms | pass |
| r2 | d -> l (relay) -> m | 355.8 ms | 0 | -5.9 to -3.1 ms | pass (the Mac's buffer had grown to ~300 ms after an underrun at the end of r1) |

During r1/r2: the Mac's entry for the desktop `relayed: true`, `fwd_ago` 0.00-0.02 s; the laptop forwarding **~200 packets/s, 226 kbit/s**
for one Play stream (104 kbit/s while the stream was quiet); level and spectrum as direct. The desktop's `direct` to the Mac (`'M'`)
**flickered** true/false every few seconds while relayed (the forwarded copy's flow check failing now and then), so the direct copy came
back and went again: harmless by the merge's design, but a relayed tap isn't purely relayed all the time. The Mac's `hold_ms` read 233-241
ms while relayed against 96-106 direct.

### The relay gate (07:49-08:49, alternate minutes; minutes 0-25 usable)

Even minutes the Mac's tap asked the relay (`want=1`), odd minutes it didn't (direct, the relay still on with the laptop holding): paired,
same half hour, same network. At minute 26 (08:16) **the desktop's REAPER audio stopped** (below), so g26-g59 have no sender: 26 minutes.

| | Relayed (13) | Direct (13) |
|---|---|---|
| Pass | **12** | **13** |
| Latency median (range) | **213 ms** (160-446) | **210 ms** (157-415) |
| Gaps | 1 run, 10 ms (g20, with a +107 ms step) | none |
| Level, spectrum, speed | within limits in every run | within limits in every run |

Over those 26 minutes the Mac counted for the desktop `play_underruns` and `play_resyncs` 3 -> 14, `play_trims` 2 -> 8, `loss` 0;
`hold_ms` median 106, max 752. So the relay leg added nothing measurable in latency or faults over the direct path here (both legs of the
relay ride the same uplink to the Mac's side; the laptop is on the desktop's LAN).

### The lease with the fix

- **No 5 s flap**: no claim/handover loop at any point, and after 08:16 the term stayed at 69 for 40 minutes.
- **But it moved about 50 times in the 26 minutes** (term 5 -> 59): the laptop claimed 23 times and yielded 22; the desktop claimed 24,
  handed over 14, yielded 9; the Mac claimed 5 times (held once, briefly, at 08:20). The laptop's audio was stalling: 1400-2500 callbacks
  per 30 s against the 2810 its 48 kHz / 512 should make, its hook missing 30 s answers several times, ssh to it timing out at 07:52.
  rt-lease's "no audio, no lease" (AUDIO_S 1 s) gives the lease up at each stall, the desktop claims, and the forced order (laptop first)
  offers it back once the laptop's audio returns. That's the rule working as written, on a flaky holder; each move shifts the relayed path,
  and the relayed minutes still held (one 10 ms hole).
- Suggested (not built): hysteresis for audio-flaky holders, e.g. don't offer the role to a computer whose audio stalled in the last
  minute (as LEASE_BACK does for a refused offer), or require some seconds of steady audio before an offer.
- After the desktop's audio died, the laptop kept the lease and the desktop never claimed: "no audio, no lease" right.

### The desktop's REAPER audio stopped at 08:16 (unexplained; left for James)

StudioSync's audio hook counters on the desktop (`callbacks`, `hook.pre`, `hook.post`) froze at 358087 from 08:16:21 and were still frozen
at 08:53; `Audio_IsRunning` still 1; REAPER answers (the eval hook works; it had restarted at 07:40:43 for 1.0.46); its TimeCritical
thread idle (10.5 s of CPU, unchanged over 5 s) while the main thread works. Nothing in StudioSync's log from 08:13 to 08:18. The desktop's
own Play tap then sat in "writing" with 0 frames (later "failed"), which is why every later run had no sender WAV. Whether the Focusrite
ASIO driver stopped or something holds REAPER's audio thread (REAPER's or the extension's) can't be told from here; **the desktop's REAPER
audio is still stopped** and needs a look (an audio reset or a restart; this check didn't restart James's main REAPER).

**Cause (orchestrator, 11-30 09:0x):** the System log has an RTX 4080 fault burst (nvlddmkm 13, with 153 GPU resets at 08:16:00, 08:16:15,
08:16:36 and 08:18:15) from 08:15:47 to 08:20:19, the known FECS faults; the audio stopped inside it (08:16:21). The Focusrite device
stayed OK. `Audio_Quit()` + `Audio_Init()` brought the callbacks back at once (~172/s); `max_us` 222407 is the stalled callback.
So the GPU driver's resets stalled the ASIO stream, not the extension. Item 1 below is answered; a long relay run should watch
the GPU fault log (a reset mid-run is not a product fault).

### Second round's harness fixes
- `ears.py read_wav`: a tap copied before its header was finished (RIFF and data sizes 0; relay gate g02) is read to the file's end
  (it read as empty and the compare crashed). Test `test_read_unfinished_tap`. The gate script (scratch) also fetched the WAV before the
  stamp said "done"; fetch the `.json` first next time.

### Second round's clean-up
- The desktop: `live role=restore` (Deafen 1, Mute me 1), XT Ears deleted, ears.jsfx removed; read back on d, l, m: Deafen 1, Mute me 1,
  nothing armed. The Mac: never changed; `/tmp/rt-ears` removed. Nothing saved, no restart, LinuxBox not started.
- The relay: the holds' `after` put the desktop and the laptop back in gaps mode; the Mac set to gaps mode directly (its last per-minute
  hold had the forced json as its `after`). At the end all three read `all: false`, `ears_want: false`, the laptop holding at term 69 (the
  desktop can't while its audio is stopped).

### C4, again

**Still not yet, but the relay itself is no longer the reason.** Its sound works on the real network and matched the direct path minute
for minute. Before deleting the hub mix:
1. Diagnose the desktop's audio stop (if it's the extension, it matters more than C4).
2. One full relayed hour without an audio failure (this run got 26 minutes).
3. Lease hysteresis for a holder with flaky audio (50 moves in 26 minutes here), or keep holders to computers with steady audio.
4. rt-audio4 steps 4 and 7: a relay stall / holder loss heard in a tap, and two senders through the relay (`fwd_kbps` at about 2 x 226).

## Review later (security)

- `ears.lua relay` changes who relays a room's live audio from a local eval hook; test-only, like the rest of `ears.lua`.
- The lease flapping above is also an availability problem: one computer that hears a holder its peers can't makes the room's relay
  change hands every few seconds. rt-audio4 section 11's "a member can take the lease" applies with no ill will at all.
