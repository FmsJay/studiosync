# rt-play2: How we play in the web view (WP4, 2026-11-29)

WP4 of `docs/rt/rt-parity.md`. The Session > Play page gets a **How we play** block under Who's here, and the top bar's live audio controls
get Hold to talk and Join. The panel keeps working until WP11; every press goes through the model function the panel uses.

## What it shows

| Control | Where | Goes through |
|---|---|---|
| Real time mode switch | Play page | `rtmode.switch` (via `paneldo.ready`, the same set-up as the radial menu); without the studio's own live audio it goes to In time, never SonoBus |
| Its ways (Their time, In time), "Pick a way" | Play page radios, each way's words on hover | `rtmode.set_kind`; the list is `rtmode.KINDS` through `livex.offered` |
| Their time extras: the measured line and the nudge | Play page, while built-in Their time is on | `livex.their_line`, `livex.set_nudge` |
| The lines under the switch (rt silent, rt trouble, who listens to you) | Play page | the same ExtState the panel reads |
| Join / Leave live audio | Play page; top bar shows **Join live audio** while left | new `liveaudio.set_joined` (the panel's Chat > Call has the same button) |
| Mute me, Deafen | Play page (top bar already had them) | `liveaudio.set` |
| Push-to-talk | Play page | `liveaudio.set("ptt")` |
| Hold to talk | Play page and top bar | `liveaudio.hold("talking", true / "tail")`: the page says "held" every 200 ms while pressed, the tail when let go anywhere |
| Talkback | **Talk** (hold) beside a person in the Play page's Who's here | `liveaudio.hold("talkback", ..., name)`; it also points the talkback key at them, as the panel's Talk does |
| Talk mic picker | Play page | Settings' own `talk_input` row (`websettings.action`, its checks), with its note and "Talk on … instead" fix |
| Solo | beside a person | `livex.set_solo` |
| Producer's seat: Produce / Producing | beside a person | new `page_hear.produce` (the panel's button calls it too) |
| Producing: lines, Talk (talkback latch), lag, Stop, who controls the transport, their Play / Record / Stop | Play page | `producer.lines`, `liveaudio.hold("talkback", "latch")`, `producer.set_lag`, `producer.stop`, `producer.set_ctl`, `producer.remote` |
| "X is producing you" | Play page | ExtState `produced by`, `producer.lets_for` |

State comes on the `play` topic (`webpages.play_model`: `rtm`, `la`, `mic`, `prod`, `produce`, `said`), built only while a page shows Play.
Presses: `play` with `rt`, `rt_kind`, `nudge`, `produce`, `prod_lag`, `prod_ctl`, `prod_go` (`webpages.play_action`), and `rtc` with
`{ t: "la", k: mute | deaf | ptt | join | hold | solo }` (`webcall.la_press`, which the top bar's Mute / Deafen already used).

**Decision D2 applied:** nothing SonoBus- or NINJAM-only is ported. The web offers Their time (built in) and In time; a SonoBus way that is
still on shows so it can be turned off. Their time's SonoBus extras (SonoBus Guest, Uncompressed from them, Measure their delay, Line up their
takes, Use a file they recorded) and the producer's SonoBus / NINJAM routes stay the panel's. Producing through one of those shows "its
controls are the panel's" with Stop.

**D5 note:** the parity doc recommended dropping the producer's seat ("unless someone uses it"); this task asked for it, so it is ported for
the studio's own live audio only. Drop the Play page's producer block if D5 stands.

## New model functions (the panel calls them too)

- `rtmode.KINDS`: the ways list moved out of the panel (`local RT_KINDS = rtmode.KINDS` there).
- `liveaudio.joined`, `liveaudio.set_joined`: leave or join on this computer (non-persistent ExtState `live audio left`, so a REAPER restart
  joins again). `liveaudio.tick` treats a computer that left like one where the studio has it off: the engine stops, its status says
  `la = "left"`, bandmates' Health reads "left live audio on their computer" (`liveaudio.THEM.left`), and `hub.NO_LA.left` keeps it from
  hosting the room's live mix. The panel's Chat > Call has Leave / Join live audio above the rest.
- `page_hear.produce(proj, cfg, b, name)`: Produce / stop, as the panel's button did inline.
- `paneldo.ready` exported (Real time mode's getters for the tab in front).
- `webcall.la_press`, `webcall.la_shown`; `webcall.la_model` carries talking, talkback, gate, left, solo, tb_to, peers.

## Security

- Every How we play press is this-computer-only: `play_action` and `la_press` refuse unless `StudioSync_WebUIPollHere() == 1`, before any
  model call (a remote page's `play` press is logged as refused; its `la` press is dropped, as rt-ui9's Mute / Deafen were). A page on
  another device draws the block with every control disabled and "change it on the computer itself".
- Kept rules: hold, talkback and push-to-talk on need the extension's gate; Solo and talkback only to a bandmate live audio knows here
  (`liveaudio.names`); Their time on the web needs the studio's own live audio; In time is refused without Tailscale (the panel greys it);
  Produce only someone in this room, never yourself, only on the studio's own live audio; their transport only after their status says they
  handed it to you (`producer.has(them.lets, me)`, the panel's check; their computer checks again with `producer.remote_ok`); `prod_ctl` only
  `producer` / `them`; the nudge and lag clamp in `livex.set_nudge` / `producer.set_lag`; the mic picker is Settings' row with its checks.
- No size limit or permission changed.

## Shared files, small edits

- `StudioSync - Panel.lua`: `RT_KINDS` now `rtmode.KINDS` (−9 lines).
- `lib/hub.lua`: `left = true` in `NO_LA`.
- `lib/paneldo.lua`: one line, `paneldo.ready = ready`.
- `lib/webui/call.js`: the top bar's Join (while left) and Hold to talk.
- `tests/test_0_60_rt_sonox.lua`, `tests/test_0_60_rt_prune.lua`: read the ways from `lib/rtmode.lua`; `tests/test_0_60_rt_nohold.lua`: one allowed line.
- Not touched: `lib/webui.lua`, `lib/webui/index.html`, rt-people's files.

## Tests

- `tests/test_0_60_rt_play2.lua`: every `la` kind and every How we play press refused from another device with no call made; from this
  computer each goes through its call (spied) with its arguments; refusals (unknown bandmate, bad values, no gate, SonoBus's My time,
  Their time without built-in audio, In time without Tailscale, Produce someone absent or yourself, transport not handed over, nobody
  produced); the models (`rt_model`, `producer_model`, `la_model`, `la_shown`); `play_more` read from the modules; `liveaudio.set_joined`,
  `page_hear.produce`, `hub.NO_LA.left`; the panel's and pages' wiring.
- `tests/rt_play2_browser.mjs` (stand-in server, headless Chromium, fake media devices only): 49 checks, every control above renders and
  sends its press; Hold to talk sends "held" while pressed and the tail after, also when the list is redrawn mid-hold; left shows Join in the
  page and the top bar; an older extension hides Hold to talk; another device's page has every control disabled. `rt_ui6`, `rt_ui9`,
  `rt_askweb` and `rt_ui1` browser tests still pass.
- `tests/test_0_60_rt_nohold.lua` allows webcall's `a.k == "hold"` (live audio's Hold to talk, not Hold my changes).
- `python tests/run.py --no-luals`: fails 0.

## Live check (James)

```bash
python tools/live/live.py run lkrt --on d,l        # or d,l,x
```

`tools/live/sets/lkrt.py` (LK Checks song; Mute me and Deafen checked on, everywhere, before, after each press and at the end; Hold to talk and
talkback are never pressed live, since a held talk opens the mic even while muted):

| Key | Checks |
|---|---|
| rt1 | Real time on from each computer's own page (In time): REAPER reads In time on, the page's switch reads on, every other computer sees `live = "ts"` in its status; off again, and the others see it go. Skips without the studio's own live audio or Tailscale. |
| rt2 | Leave live audio from each computer's page while muted and deafened: `live audio left` set, the engine stops, the page and the top bar offer Join, the others see `la = "left"`; Join clears it and the engine runs again (where it ran before), the others see it back. |
| rt3 | Desktop only: a page at the Tailscale address with the phone-link token presses Real time and Leave: refused in the log, nothing changes. |

## Untested / left

- Not run live (James runs lkrt). Hold to talk, talkback, Solo and Produce aren't live-checked: they need a real voice path or a second
  person recording; offline and browser tests cover their presses.
- Talk mic: a page pick goes through Settings, so its "said" line shows on Settings, not the Play page (the Play page redraws with the new pick).
- The panel's per-person **volume / mute** and the jitter buffer stay in mixer.js / the panel (not part of WP4).
- Show who's away, dry/wet takes: other packages.

## Review later (security)

- Hold to talk from a page opens the mic even while muted (the panel's rule: "holding is asking"). It needs this computer's own page and is
  refreshed every 200 ms; the computer lets go 0.6 s after the last refresh, so a page that dies can't leave the mic open.
- `live audio left` is non-persistent ExtState: any local script could set it (same trust as Mute me).
