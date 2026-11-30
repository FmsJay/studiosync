# rt-lease: the relay's lease stops flapping, and a deafened tap can be relayed (2026-11-30)

Fixes the lease flapping rt-l5 found on the real network (`docs/rt/rt-l5.md` "The lease on the real network: it flaps") and gives the
relay a test-only way to be measured while every listener stays deafened. Code: `extension/rtaudio.cpp` (`lease_tick`, `lease_say`,
`relay_ctl_l`, `relay_watch`, `rt_relay`, `rt_capture`), `extension/rtaudio.h`, `tools/ears/ears.lua`. Tests: `tests/rtaudio_test.cpp`
`lease_test` (`rtaudio_test lease`; also run by `rtaudio_test relay` and the full run). Not yet in a release (EXT_VERSION unchanged).

## The cause (confirmed on the simulated network)

rt-l5's reading holds. LinuxBox (X) and the laptop (L) didn't hear each other, so each held a lease; the desktop (D) and the Mac heard
both. L's order put D first, so 5 s after each claim L handed D the role: an `'L'` with the hand flag and a ttl of 0, which ended L's
lease everywhere at once. D took a handover only with no other valid lease (`claim = hand_to_me.exchange(false) && !best`), and X's was
valid, so D dropped it. L then saw no lease it could hear, claimed again at term + 1, handed over again, and so on. X never heard a higher
term, so it never yielded.

`lease_test` part 1 builds exactly that (four computers, L and X blocked both ways, X's order with itself first, the others first forced
to "L first" as `ears.lua relay` did, then back to "D first"). On the code before this change (HEAD f7ef5e2's `rtaudio.cpp` with the new
test) it fails as live: in 20 s L's claims went 4 -> 8, handovers 3 -> 7, the term at D 4 -> 8, two holders, and D never held.

## The fix

1. **A handover is an offer, and the holder keeps holding until it's taken.** The holder says its lease with the hand flag (every
   LEASE_EVERY, at once on the first) and a normal ttl; receivers no longer end its lease on the flag. The computer offered it claims
   when the offer's term is the highest valid lease it knows (`hand_term >= best term`), at `max_term + 1`: above the offer and above a
   lease the holder can't hear (X's), so X yields when it hears it, and so does the holder (counted as a handover, not a yield).
2. **An offer not taken within LEASE_OFFER (2 s)** isn't made to that computer again for LEASE_BACK (60 s) (`Slot::refused_at`); the
   next before it in the order may be offered meanwhile. If the one offered holds a valid lease itself (it holds too and can't hear this
   holder: a one-way path), the holder gives the lease up (ttl 0) and follows it. Otherwise it simply keeps holding: no gap, no re-claim,
   no new term. So a lost or refused offer can no longer start a claim/handover loop.
3. **No audio, no lease.** A computer whose audio callback hasn't run in AUDIO_S (1 s; `rt_capture` stamps `cb_at`) never claims, by
   rank or by handover, and a holder whose audio stops gives the lease up at once: an `'L'` with ttl 0 (the existing 7-byte form), so
   the next by rank claims within LEASE_STEP instead of waiting out LEASE_TTL. `lease_end` is now taken from each peer's newest lease each
   pass, so a lease given up ends where it was given up. With the audio back, a rank claim waits LEASE_WAIT first (`audio_since`), as at
   the relay's turn-on, so a computer coming back hears the room's lease before claiming.
4. `hand_to_me` is consumed every pass (an offer counts only while it's being made; before, a stale one could stay latched).

Unchanged: the `'L'` format (7 or 13 bytes, signed and tagged like every control message), the higher-term / lower-address rule, the
order, the Lua gate (`lib/liverelay.lua`: every computer says `lrelay`), the version gate, `relay_test`'s expectations. A computer on
1.0.45 and one with this change interoperate except that a 1.0.45 receiver still ends the holder's lease on an offer (as before): only
James's computers run it, and they update together.

**Why it settles.** A holder now changes only when a higher term is heard. Higher terms come only from a claim, and a claim needs either
no valid lease (rank) or an offer from the highest valid lease (handover). Two holders that can't hear each other each keep their term
(one holder per side, nothing climbs); a computer that hears both follows the higher, and if an order sends one of them to it, it takes
the role above both and both yield. When a partition heals, the higher term (or the lower address) wins at once, as before.

## The test-only want (ears_want)

The relay forwards to a listener only the streams it asks for (`'F'`: not muted, level above 0), and Deafen mutes everyone, so a
deafened test listener was never relayed (rt-l5 "Why the relay's audio path can't be measured").

`StudioSync_LiveAudioRelay`'s json takes `"ears_want":1`. With it, an armed ears tap (`StudioSync_LiveAudioEars`, a bandmate's `talk` or
`play`) counts as asking for that stream: in `'F'` to the holder, and in `'M'` (so in an `all` room the sender stops sending that listener
directly once the forwarded copy flows, and the tap hears the relayed copy). Nothing else changes: the listener's mute and levels stay as
they are, so it hears nothing (the test checks the output stays silent).

- **Off by default and every call says it again**: `rt_relay` sets it from each call (`on && ears_want`). Live sync's own calls never
  carry it, so its next call turns it off; `ears.lua relay ... after=<json>` turns it off when the hold ends.
- **Not from the network**: it's a key of a ReaScript API call (local only). Nothing received sets it; the web UI never calls
  `StudioSync_LiveAudioRelay`. It lasts only while a tap is armed (60 s at most).
- `StudioSync_LiveAudioStatus`'s relay block says `ears_want`. An older extension ignores the key (unknown keys are skipped).

## Tests

`rtaudio_test lease` (simulated network, ~10 s), before -> after:

| Part | Before (HEAD's rtaudio.cpp) | After |
|---|---|---|
| 1. rt-l5: L/X apart, X first in its own order, others L first then D first | 2 holders, D never holds; L's claims +4 and the term +4 in 20 s | D holds, all follow, term 2, no claims/handovers in 20 s |
| 1b. L and X heal | term moves | nothing moves |
| 3. {A,B} \| {C,E} apart, then healed | pass | pass (one holder a side, steady; one after) |
| 4. one way (D deaf to L), L first then D first | pass | pass (L's offer can't reach D, L follows D) |
| 5. D's audio stops, 20 s, audio back | D keeps holding with no audio; L never takes it | D gives up at once, L holds, no re-claims (term 2), D takes the next offer 60 s on |
| 6. ears_want | (no such key) | a deafened listener's armed tap is forwarded (H 200 -> 399 pkt/s, 600 copies in 3 s), it plays nothing, off again with the next call |

All of `rtaudio_test` (incl. `relay_test`), `nat_audio_test` and `aoocrash_test` pass; `extension\build_windows.cmd` builds;
`python tests/run.py --no-luals` ends `fails 0` on a clean export.

## Re-running L5's relay steps (nothing run live here)

The relay leg needs a holder whose audio runs that isn't the sender (a holder never relays its own stream, and since this change a
computer with no audio can't hold): d sends, x (or l once its audio device opens) holds, m listens deafened.

1. On d, x (and l): `ears.lua relay json={"on":1,"all":1,"order":["<x>","<d>","<m>",...]} secs=N after=<Live sync's json>` (order: the
   holder first; each computer's own entry `""`).
2. On m, the same with `want=1`: `relay json=... secs=N want=1 after=...`. Its relay block should say `"ears_want":true` and x holding.
3. d: `live role=send volume=0 guard=...` as in rt-l5; m stays deafened. On m arm the tap (`tap peer=<d> stream=play secs=25 wait=25
   out=...`) and fire the pattern on d. m's entry for d should read `relayed:true` with a small `fwd_ago`, x's `fwd_pps` above 0, and once
   the forwarded copy flows (ENTER_S) d's `direct` to m goes false: the tap is then the relayed path.
4. Compare with `ears.py wav --stamps` as before. The `after` json ends the want; `live role=restore` on d.

## Untested / later

- Not run on the real computers (the fix needs a release; the live runs are James's).
- Orders that disagree (each computer ranks another first) still hand the role back and forth once per LEASE_BACK, as before; Lua's order
  is the same on every computer, so only a forced order does this.
- A holder that keeps a lease nobody else follows (one-way, its offer refused because the other side hears a higher holder) stays a
  holder for those that hear only it; that's the "one holder per side" outcome, not a flap.

## Review later (security)

- `ears_want` makes a deafened listener pull streams through the relay (bandwidth only; nothing is heard). Local API only, test-only,
  resets with any call without it; the holder's forwarding checks (`'F'` from a listed, signed peer) are unchanged.
- A member can still claim the lease at a high term (rt-audio4 section 11); now a refused offer can't make the room flap on its own.
