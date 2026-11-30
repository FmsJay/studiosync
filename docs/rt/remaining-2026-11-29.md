# What is left before James's studio test, then the band test (rt-remaining, 2026-11-29)

Triage only: no code changed. Read at `c75bb9c` (realtime). Sources: `docs/rt/backlog.md` (11-21), `docs/rt/findings-2026-11-27.md`,
`docs/realtime-roadmap.md`, `docs/rt/rt-parity.md`, the tracker's open rows (exported JSON, ids below), `git log v0.60.1..realtime` (270
commits) and the "left / limits / recommendations" sections of every `docs/rt/rt-*.md` written since 11-22. Live-check results are from the
newest report of each set in `tools/live/reports/` (not committed).

Needs: **code**, **live** (a check on the real REAPERs only, no code expected), **human** (real sound, a real phone, real people, real
hardware), **James** (his decision). Size: S (an hour or two), M (one agent round), L (several rounds).

## 0. Where things stand, in five lines

- The 11-21 backlog's whole plan ran: packages P1-P14 (rt-p1, `3b2e739` P2, `9efb9c2` P3, `c91292d` P4, rt-p5, `954129d` P6, rt-p7,
  `a179130` P8, `7eafd6f` P9, rt-p10 to rt-p14), the harnesses T1-T3 (rt-ears, rt-lab, rt-soak), and the re-checks R0-R7 with their fix rounds
  (rt-fix6a, rt-fix6b, rt-fix7, rt-fix9, rt-converge, rt-audio3). Its open items are closed or carried below; the backlog itself is history now.
- James's 11-27 findings are all **built** (section 6 lists the commit for each), but several were never run in REAPER: section 1.
- The sync redesign (rt-sync2a to rt-sync2k, rt-sync3a) and the live-check fixes (rt-fixlive1 to 4) are in and every live set passes
  (sync2c-j, sync3a, floor, askweb, lk*, wc*, notes1, draw3, onepanel1, native8, ui11, wc5, wc7, wcset, lkrt, lkinvite), except `wchist` h1
  (a known limit, package C2).
- The web-only UI: WP1-WP10 released (0.66.3 to 0.66.12). WP11 (delete the panel and ReaImGui) is being built now by another agent.
- **Security review: held, left out here.** About 550 review-later lines sit in about 100 notes' "Review later" sections (backlog section 5
  alone: 87 items in 8 areas).

## 1. Built, never checked in REAPER, and the live harness can check it (turn each into a `tools/live/sets/*.py`)

Ordered by what James meets first. Each has a step list already written in its note; the set only has to script it.

| # | What | Recorded in | Needs | Size |
|---|---|---|---|---|
| L1 | **Loading and opening.** Load guard on a big song (load, then edits fired during the load from the hook), reload under Live sync (no deletions sent), REAPER start with three studio tabs, peak builder with the device closed, `.reapeaks` in `.stignore` and old peak files deleted, the Project page's waveform after a take, 24-bit WAV for new projects (`reccfg`), studios with no project open (now the web lobby, not the panel) | rt-setup "REAPER re-checks" 1-3, 5-8, 10 | live | M |
| L2 | **People.** Read stays read (and after a restart), "Your computers" fold (both `same` lists), Online now one entry a person and gone after close/quit, no Ask to join for someone already in the project | rt-people "Re-checks" 1-6 | live | M |
| L3 | **Follow.** Follow a person (start/stop at their spot), both of James's computers as one (follow moves to the active one), Record together (armed follower records in line; unarmed plays along; use a tone or MIDI source, never a mic input), the exact view (zoom, scroll, MIDI item open/close), pause on your own scroll, web Play page and Project > Watch | rt-follow "re-checks" 1-6 (7 dropped: section 5) | live | M |
| L4 | **Borrow a plug-in for real.** The ask's toast and bar (Allow/Deny), Add to track (lands at Stop, offline copy before the Hop, owner's song gets it), a knob turned on Try reaches the owner's copy and a new print, fallback to the print when the hop stops, a >48 KB state refused, deleting the Hop = Stop (both sides), the band replacing the chain re-adds the Hop, "installed since" stops the hop | rt-borrow "Check in REAPER" 1-7, 9 (8 dropped: section 5); tracker `findings-1127` | live (the "hear it" half goes through `tools/ears`) | M |
| L5 | **Live audio through the relay** (extension 1.0.41+ forwards instead of mixing; never run on a real network). Relay holds and rescues, `fwd_kbps` measured, Talk and Play streams, a hub restart, then the hour-long gate, by `tools/ears` (tone tracks, everyone deafened). Re-run rt-p11/rt-p12's Jam, full-quality copy and browser-guest ears checks on top, since they ran before the relay | rt-audio4 section 10 (its step 1, "the gate, mixed", dropped: section 5); tracker `audio3-robust`, `live-latency`, `r5-double`, `decision-jam-in-time` | live (ears), James's OK for a sound run (Q2) | M |
| L6 | **Screen share, pointer, Ask for control, Show its window.** Desktop shares REAPER to the laptop: arrow, control (click, fader, scroll, keys), every take-back path, other windows refused, plug-in window via Try, pop-out, mixed monitor scaling | rt-share second "To check in REAPER" 1-9 (10 is the Mac); findings 2 and 4 | live, but it injects input into the desktop: James's OK (Q3) | M |
| L7 | **Public guest links (no Tailscale).** Make a public link, open it on the S23 on mobile data through `tools/devices` (rt-t1's adb/CDP driver), Join, hear, be heard, record a take that lands in time, "used already" in a second browser, Public links off ends it, tailnet links unaffected | rt-guestnet "REAPER and phone checks" 1, 3-7 (2's chat-app preview is human, section 3) | live | M |
| L8 | **Sync scenarios the fix rounds asked for.** Timeline after a restart; a script-made plug-in parameter envelope through a tempo change; a take's own stretch markers at a rate other than 1; a same-tab reopen of a file older than a tempo change; delete a track and Ctrl+S inside a second on a big song; the laptop runs still owed (`sync2e -k e5`, `sync2c -k c2` with TONEX, one full `sync2c` on three computers) | rt-fixlive2 Recs 2-4, 6; rt-fixlive1 Recs 3-4; rt-live "laptop" | live (a fix if one fails) | M |
| L9 | **Web leftovers no set covers.** History's Bring into per-change ticks (needs a side room with changes) and a client link (needs the desktop's cloud folder); the radial `gfx.showmenu` once by screenshot on Windows and Linux; the strip's open on Windows (expected brief flash); the docked view on Linux (no strip there) | rt-chathist "Untested"; rt-native "Untested"; rt-ui11 "Untested" | live | S |
| L10 | **The Mac** (blocked: Windows-only testing). Docked view, Jam and full-quality copy on SWELL, history's background render, the cloud worker's `stat -f`, the handler applet and Gatekeeper, the share as a watcher | backlog 2.32; rt-share 10; tracker `macback`, `info-mac-paused` | live, James (Q4) | M |

## 2. Code packages (ordered by what matters for the studio test; files disjoint where they can be)

### First, before James's studio test

**C1. WP11 checklist (the agent building WP11 now; nothing new to start).** Make sure WP11 also covers what the 11-29 notes handed to it:
Draw must start without the panel (the Chat page's Draw button sets `draw on` today: rt-draw3 "Not done"); `uiopen.panel`, the Classic panel
action, menu item, Settings button, Open page's item and the `ui_web` row (rt-ui11 "For WP11"); `live.PLACES`' panel places (rt-ui11); Sync
and exit's per-script state (rt-notes); `prints.hop_plays` read from the panel's Lua (rt-borrow "Left"). The SonoBus model code goes too if
James says so (Q1). Needs: code. Size: L (already sized in rt-parity).

**C2. Markers and History (sync core, timeline).** Items: History's preview and time lapse don't show marker objects (rt-sync3a "Known
limits"; `wchist` h1 fails on it); marker numbers are each computer's own, so "marker 3" here is not "marker 3" there (rt-sync3a: the rule is
designed, not built); History's ask reworded to say only what you both changed goes back (rt-sync2i Rec 4). Files: the marker object code in
`lib/mirror.lua` / `lib/sync.lua` (timeline part), `lib/histhear.lua`, `lib/prep.lua`, `lib/webhistory.lua`, `lib/webui/history.js`, tests;
live set `wchist` h1 plus a numbering scenario in `sync3a`. Needs: code + live. Size: M.

**C3. Claims (sync core, claims).** Items: claims by track id with the name for display (rt-sync2 Rec 4, rt-sync2h Rec 5: renames stop moving
claims); a claimed region's span still reads `session.json`'s marker list, which nothing keeps current since markers became objects
(rt-sync3a "Known limits"); the web Claims list shows a claim on a track no longer in the project (rt-ui6 "Left for later"). Files:
`lib/claimask.lua`, the claim part of `lib/sync.lua` (`sync.authority`), `lib/websession.lua`, `lib/webui/play.js` (claims list only),
tests; live sets `lkclaims`, `lkmerge` 7b-7c. Needs: code + live. Size: M. Runs after C2 if both must touch `lib/sync.lua`'s marker read.

**C4. Live audio after the relay re-check (extension).** Items, once L5 passes: delete the hub mix (about 600 lines; rt-audio4 Rec 2; now
allowed, no mixed versions since 11-27); a muted Talk pauses its stream and a weak-uplink sender sends only to the relay (Rec 3); latency
per stream on link-clock stamps (Rec 7); counters as atomics so the status doesn't take `stats_mx` (Rec 8). Files: `extension/rtaudio.cpp`,
`extension/pace.h`, `lib/liveaudio.lua`, `lib/liverelay.lua`, `lib/hub.lua` (`hub_plan`, `hub_budget`), `tests/rtaudio_test.cpp`,
`tests/relay_test*`. Needs: code + an extension release + live (L5 again). Size: L.

**C5. The web Project page like REAPER (findings 15).** Items: take lanes when REAPER shows all takes, fixed lanes when expanded, REAPER's
fade curves, its time formats (samples, h:m:s:f, frames), the edit cursor's and selection's look, fade handles on lower fixed-lane rows; Edit
greyed with the reason ("Bo is in control", "View only in this room") from a per-room answer of `sync.authority` + `maker_may`; a drawing
anchored by the track's own lane height (`ssDaw.laneH`); `lib/webmixer.lua` refuses a move without the edit flag. All from rt-ui7 "Left for
later". Files: `lib/webui/daw.js`, `daw.css`, `pianoroll.js`, `lib/webui/draw.js`, `lib/dawview.lua` (header only), `lib/webmixer.lua`,
`tests/rt_ui7_browser.mjs` and kin. Needs: code + live (`wcedit`). Size: L (one round per two or three items).

### Second: web polish after WP11 lands (WP11 owns `lib/webui.lua` and `index.html` right now)

**C6. Shell, strip and pop-outs.** Items: the claim, delete and Undo asks, a waiting Try ask and "View only: Bo is in control" on the strip and
top bar (rt-askweb "Not done"; rt-ui8, rt-ui10a: `stripWords`); screen-control asks there too (rt-notes); call.js's Pop out in the docked
view (rt-ui8, one line; rt-share "Not done"); the conn pill reads `env.front.live` instead of saying "live" while only Autostart answers
(rt-ui2); Chat with no project (Autostart builds the studio chat: rt-ui2); pages of one browser share one event stream, or pop-outs cap at five
(rt-ui9: a seventh page hangs); Try's knobs from another device (rt-ui10a). Files: `lib/webui/shell.js`, `app.js`, `tabs.js`, `call.js`,
`tryfx.js`, `lib/webroute.lua`, `lib/weblobby.lua`, browser tests. Needs: code. Size: M.

**C7. History, Chat and Studio pages.** Items: Restore this… opens the exact version row (a `version` field on the nav topic, read by
`history.js`: rt-onepanel1); a Close button for the tab "Open this point in REAPER" opens (rt-ui3); drawings in Chat's All with Go, and
since-last-here grouped by person (rt-chathist); Show folder names, and a delete started from another browser says the ask is in REAPER's
window (rt-wp79); the guests list's Projects / Longer and the "nobody online for N days" note (rt-people2); the words: "song" still in about 67
page strings where it means the project (tracker `idea-project-word`, findings 11). Files: `lib/webui/history.js`, `chat.js`, `home.js`,
`people.js`, `lib/webhistory.lua`, `lib/webhome.lua`, `lib/webenv.lua` (nav), the other page scripts for wording only. Needs: code. Size: M.

**C8. Small sync and Health items.** Items: retry a plug-in Undo after `FX_SET_GAP` instead of "do it again" (rt-sync2i Rec 2); a Health row
for held changes ("Cee's changes are held: they need to update": rt-floor Rec 5); read the inbox copy when the folder's copy of an event
doesn't read, so an ask by id heals at once (rt-sync2j Rec 2); `tools/release_check.py` refuses an `mirror.HV` / `band.FORMAT` change without
`sync.LEVEL` (rt-floor Rec 2); `LV.env_add` writes automation as a person does, keeping a separate script-made check (rt-fixlive2 Rec 1).
Files: `lib/undo.lua`, `lib/rthealth.lua`, `lib/page_health.lua` (rows), `mirror.light_event` in `lib/mirror.lua` (after C2), `tools/release_check.py`,
`tools/live/lua/*`. Needs: code. Size: M.

### After the studio test, before the band test

**C9. Guest links, Phase 2: Opus on the public socket** (rt-guestnet "Phased build plan"), once L7 measures what PCM over Funnel costs.
Files: `extension/webui.cpp` (guest slots), `lib/webui/guest.js`, `guestworklet.js`, `tests/audience_test.cpp`. Needs: code + release + live.
Size: M.

**C10. Borrow limits.** A plug-in state over 48 KB (paging or a file); window edits on the owner's hidden copy frozen into the song
(rt-borrow "Left"). Files: `lib/hops.lua`, `lib/hoptry.lua`, `lib/prints.lua`, `extension/hop*.cpp` if paging. Needs: code + live (L4). Size: M.

**C11. Screen share on Mac and Linux sharers** (pointer and control are Windows only), and the pointer drawn over the sharer's own REAPER
(rt-share "Not done"). Files: `extension/webcall*` / remote-control sources per OS, `lib/webcall.lua`. Needs: code + the Mac (Accessibility
permission). Size: L.

### Later (nice to have; none blocks a test)

- Our own jitter buffer with Opus PLC and WSOLA (rt-audio4 Rec 1, two to three weeks): only if L5 or the studio test hears gaps. L.
- Bucket lists over the link so Health names exactly what differs, and drift-here for tracks (rt-sync2j Recs 3, 4). M.
- The lease for the song's hub too (rt-audio4 Rec 5; `lib/hub.lua`'s election gets simpler). M.
- Drop depth from versions once rooms record "switched over" (rt-floor Rec 4). M.
- A per-writer append-only log (rt-sync2 Rec 7). L.
- Voice channels (backlog 3.1); snapshots plus changes, native hot paths, the Studio browser (3.16); one copy per file across songs (3.18). L each.
- Tracker ideas: storage modes beyond the cloud modes (`016jq5e6zv05xg42umjz`), drag and drop files to one person (`sdcsqabuh2jolxqjs5mm`),
  profile customisation (`mhnpfile1p135wuu0hx4`), virtual MIDI pads on the phone (`jujwfr6upu652phypiyv`: rt-vmidi built the first part),
  REAPER's video functions (`y7p4t4te99zs2jkx6e2s`: rt-video2 built the first part), fewer dependencies (`d2pv1tmrlr2cgk78gcet`: rt-lite C-E).
- The livestream add-on: its own project (tracker `livestream-addon`, moved; backlog 3.20).
- AI add-on model runs (rt-ai): each run needs James's yes.
- Smaller web items: QR code for the phone link (rt-ui10b, needs an encoder), drum maps with a per-track picker (rt-ui10a), Draw's colour
  wheel and a wrapping bar (rt-draw3), a call that moves between windows (rt-ui9).

## 3. Only a real band or a person can check

| What | Recorded in | Needs |
|---|---|---|
| An hour of real playing in different places: feel, latency you can play on, the studio as the band uses it | backlog "Plan to finish" | human (the band) |
| Real instruments and a real interface in a browser guest (the UR22) | backlog 2.23 | human |
| James's own phone: phone recording's real mic and timing, the installable app, a page dying mid-take | tracker `needs-phone`, `bug-phone-stop`, `phone-stage2`, `idea-mobile-daw` | human |
| An iPhone and Safari (listening links, video thumbnails, history playback) | backlog 2.11, 2.14, 2.26 | human |
| A USB MIDI keyboard into a phone's Web MIDI | backlog 2.27 | human |
| A public guest link pasted into a chat app first (its preview must not use the code up) | rt-guestnet check 2 | human |
| The real home router and ISP (CGNAT) for "Connect without Tailscale" | backlog 2.29; tracker `nat-stage3` | human, James (Q6) |
| Driving another computer's plug-in window: does control feel usable | rt-share 7 | human |

## 4. Questions only James can answer (each with a recommended default)

| # | Question | Default |
|---|---|---|
| Q1 | Drop SonoBus and ReaNINJAM entirely (model code: rtmode's SonoBus ways, Chat > Call's SonoBus, `hear`/`guest`/`sonobus`/`setup.sonobus`), now that their UI is gone (D2)? | **Yes, with WP11** (rt-wp79 "Not done") |
| Q2 | Standing OK for `tools/ears` sound runs (tone tracks only, every computer deafened, Mute me on) for L4, L5 and after C4? | **Yes**, same rules as the 11-21 sound test |
| Q3 | OK for the screen-share live set (L6) to inject clicks and keys into the desktop's REAPER from the laptop? | **Yes, test song only**, while James isn't using the desktop |
| Q4 | When does the Mac (Chilio) come back into testing? The band test needs it. | **After James's studio test, before the band's** |
| Q5 | D3 says the Classic panel stays one release after a band test passes on the web view, but WP11 is being built now. Release WP11 before James's studio test? | **Build now, release after the studio test passes on 0.66.x** |
| Q6 | Forward UDP 47298-47314 on the home router for the relay (Connect without Tailscale)? | **No**: public guest links over Funnel cover outsiders; the router VM covers the logic |
| Q7 | OK to restore LinuxBox's Autostart (its `__startup.lua` block is commented out, so it never swaps extensions), rather than running `extension_tick` from Live sync? | **Yes, restore it**; no code change (rt-linuxext "For James") |
| Q8 | Should the Sheet follow the Project page's View/Edit switch? | **No**: it's typed text, editable as now (rt-ui7) |
| Q9 | Cross Test: restore the 11-22 20:47 backup, and delete its old Syncthing conflict copy? | **Yes to both** (findings "still open"; tracker `info-conflict`) |
| Q10 | Tailscale device sharing for the band PC: James's account step | **James does it before the band test** (findings "still open") |

Not re-asked: Public links/Funnel (James accepted all seven rt-guestnet decisions on 11-27), the Follow words (rt-follow folded them), the
panel's retirement order (WP1-WP11), the BandSync rename shims (backlog Q11: keep; projects, not versions), Minimal mode (backlog Q7: no), AI
runs (each asks).

## 5. Dropped, and how I know

- **Done, checked live:** backlog section 2's R1/R2 groups (merge, claims, colour try, signed files, link, hub, joining, first copy, invite)
  by the `lk*` sets, all pass (rt-linkchecks); R3's web items by `wcedit`, `wcsheet`, `wcdraw`, `wchist` (h1 kept in C2), `wcchat`
  (rt-webchecks); the track-deletion bug (rt-reopen) by rt-guard `b34f25e` and rt-sync2c phase 3 `e43a7f1` / `2f1f835` (deletion needs the
  object to have been here; half the tracks asks), the 2-track floor `ddb6582`, live sets `sync2c`/`sync2d` pass; rt-live's six bugs
  (rt-fixlive1, released 0.63.1); the same-tab reopen and automation in seconds (rt-fixlive2, tracker `sync-fixlive2`); the rejoin bug
  `b7c2f05` (lklink s7).
- **Done, built (live checks in section 1):** findings 1 (WP1-WP10), 2 and 4 (`6fbe7fa`, `5aec731`), 3, 8, 10 and the Try notification
  (`508cf43`, `576ef86`), 5 and 12 and "said following" (`78500f5`), 6 and 16 (`f4581bb`), 7 and question 1 (`0a1ce8d`, rt-ui3 answers it),
  9 and the three people bugs (`9e49444`), 11 and 13 (`c68a293`, `3da398a`, ui-web-plan names), 14 and the talk mic, waveforms, WAV 24,
  ReaPersona templates, switching studio with no project (`aedf91d`, `f111f9d`, `0fa287a`), 15's Edit switch (`286c280`; the REAPER look is C5),
  "editing while moving windows" (`b34f25e`), guest links without Tailscale phase 1 (`21f1336`), question 2 (rt-borrow section 5),
  the StudioSync icon and pop-outs (rt-ui1 `icon.svg`, rt-ui8, rt-ui9). Settings with no project open: `0fa287a`.
- **Done by the 11-21 plan:** backlog 1.1-1.37 and 3.2-3.19's buildable items, by the packages and fix rounds in section 0 (each note says
  which items it closed). Old roadmap "Web UI: what remains" is superseded by ui-web-plan and rt-parity.
- **Obsolete with the web-only UI and D1-D9:** backlog 3.6 (no panel UI for listening links), 4.4 (retirement order), 3.11's panel duplicate
  pages; rt-ui4's panel Health switch; rt-people's per-computer panel cards; rt-ui8's Window menu (D8); producer's seat (D5, rt-ui6); panel
  themes and Colours editor (D7); SonoBus/NINJAM UI and Private live audio (D2, rt-settings2); dry/wet takes (D9; removed by rt-borrow);
  Draw over REAPER kept but rebuilt without ReaImGui (D1, `6fdbc55`, live `draw3` passes); tracker `hold-left-on` (Hold removed 11-20).
- **Obsolete with no old-version compatibility (James, 11-27):** `sync2c` c9 and `sync2d` d8 (marked not applicable in their reports);
  rt-follow check 7 and rt-borrow check 8 (older computer / old project's Wet key); rt-audio4 check 1 ("the gate, mixed") and "the mix stays
  for 1.0.40 rooms" (C4 deletes it); rt-linkchecks "older StudioSync" and "older extension"; backlog 1.1 and 1.13's pre-0.59.49.77 cases,
  2.4's W; rt-fixlive2 Rec 5 (a level rise with real history: every computer updates together).
- **Tracker rows to close or relabel** (no work left in them): `edits5`, `audio3-robust`, `live-latency` (superseded by rt-sync2 and
  rt-audio4; checked again by L5/L8), `plan-to-finish` and `backlog` (superseded by this file), `info-agents-restarted`, `drive-main-thread`
  and `dynbudget` (rt-drivebg, rt-drive2 checked), `hub-2`, `r5-history`, `r5-joinlink`, `project-edits`, `vmtests-1121` (`lkhub`, `wchist`,
  `lkfirst`, `wcedit`, `lklink` pass), `soak-convergence` (rt-soak), `bug-phonedaw-parse`, `bug-socket-inherit`, `refused-asks-log`,
  `natlocks`, `ci-mac-timing` (shipped), `findings-1127` (built; live in section 1), the idea rows already built (`4kxnmy4v5wqkj0yuwuiu`
  screen share sound, `e6i8b43htxtdn9virawg` share like your own timeline, `nff1uhhauywi0hqkp9mf` borrow, `pcsi0wjhr7y66fq8p5j6`
  collaborative editing, `t3ni9vca7t3wiwhehryp` invite links, `z9x4de5t2uxqqp9cgdw0` browser guests), and the decision rows (decisions,
  not work).

## Not checked by this triage

- Whether Cross Test was already restored and the band PC's Tailscale sharing done (no record in git or the notes: Q9, Q10).
- File lists in section 2 are from the notes, not from reading the code; a package agent should confirm them with `grep` first.
- Live results are the newest report per set; some newest reports are `-k` partial runs of a set whose full run passed earlier.
