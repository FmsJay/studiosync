# rt-c6: the shell, the strip and pop-outs (package C6 of docs/rt/remaining-2026-11-29.md)

Built offline: Lua tests with a stand-in REAPER, headless Chromium against a stand-in server. Nothing ran in REAPER. No C++ changed, so no
extension release is needed; the page files and Lua go out with the next StudioSync release.

## What was built

| C6 item | What changed |
|---|---|
| The asks on the strip | The REAPER window's strip now names the first note that needs you, in its own words: "Delete 2 of the project's 3 tracks for everyone? (+2 more)", "Bo asks to try your Pro-Q 3 on this computer", the claim and Undo asks, a screen-control ask. Before, it said "N notes need you". The asks were already on the notes strip under the top bar and in the bell (rt-notes). |
| "View only: Bo is in control" | It was already in the strip's words. Now it also shows on the top bar, next to the status pill, on every tab, in amber. "View only: admins only here" for that mode. |
| Screen-control asks | A watcher's "Ask for control" is now a `ctl` note, so it shows on the strip and in the bell of every page with Allow / Deny. Before, it showed only in the sharing page's Video section. The answer goes the way the panel's bar used to send it: ExtState `share answer`, read by `webcall.asks_tick`, back to the sharer's page through the rtc model's `answers`. |
| Pop out in the docked view | rt-ui9 had already shown call.js's Pop out in REAPER once the window says `pop`. One gap is fixed: a share's Pop out was decided once, when its tile was built, so a share watched before the window's message never got the button. Now the button is always made, and shown or hidden on every redraw and on the window's message (`ss-win`, sent by shell.js). |
| The connection pill | It says "live" only while a Live sync answers for the project in front (`env.front.live`). While Autostart answers (no studio project in front) it says "Sync off: no studio project open here" in neutral grey. The strip's "Sync on" and its green dot follow the same rule. |
| Chat with no project | Autostart now answers Chat (rt-ui2's "Left for later"). It handles the studio's own chat, channels and DMs: `webroute.FREE.chat`, `weblobby.chat_action` / `chat_tick`, and the lobby's env names the studio, so the Chat tab shows. Studio's chat is built only while a page shows it, as in Live sync. With no project, `page_chat.web_action` refuses This project and This room: silently for a look, with a log line for a message. chat.js lists only Studio under Here then, and falls back to it without saving that as your choice. |
| One event stream per browser | See the next section. A seventh page no longer hangs. |
| Try's knobs from another device | Plug-ins > Try a bandmate's now shows on a phone or another device. It shows the knobs of what this computer tries and the asks for its plug-ins (Allow / Deny), and says where the rest is done. It hides Try, Add to track, Print, Show its window, Stop and the search. The server already refused those from there (`webplugins.try_refused`, rt-ui10a). |
| (for the live checks) A nav that pops out | The `nav` topic can carry `pop: true`: the docked view then opens that page in its own window instead of showing it (tabs.js). Only Lua on this computer publishes `nav`, and `webenv.nav_model` doesn't pass `pop` through, so today only the live set uses it. It is also the hook a "Pop out Chat" REAPER action would need. |

### One event stream per browser (app.js)

Chromium keeps at most six connections to one host, and every web page held its own `api/events` stream. The seventh page of one browser
(REAPER's main window and its pop-outs share one WebView2 profile, and a browser's tabs share theirs) waited forever for its files.
rt-uifix1 capped pop-outs at five pages.

Now a browser's pages share one stream:
- **Electing the page that keeps it.** The pages take turns at a Web Lock (`navigator.locks.request('studiosync-events')`). The page holding
  the lock keeps the only EventSource. It merges what comes in (`all`) and hands each message to the other pages over a BroadcastChannel
  (`studiosync-events`). The lock's promise never settles, so the page keeps the lock until it closes. Then the next waiting page gets it
  and opens a fresh stream, and the server's first message on a stream is everything.
- **A page that arrives late** says "hi". The page with the stream answers it alone (`to: pid`) with everything so far. Order holds because
  one page sends everything.
- **A page that hears nothing** from the stream's page for 25 s (`SOLO_AFTER`) opens a stream of its own and stays on it until reloaded. It
  pings every 8 s; the stream's page answers from a message handler, which Chrome doesn't throttle the way it throttles timers in hidden
  pages. This covers a frozen page that still holds the lock.
- **No Web Locks or no BroadcastChannel:** a stream per page, as before. Without EventSource: polling, as before.
- `window.ssStream` = `{ shared, leader, own, n }` for the tests and live checks.
- **The pop-out limit** (`tabs.js maxPages`) is seven pages with a shared stream: REAPER's main window plus its six pop-outs
  (`extension/webui_dock.cpp` POPS). Without a shared stream it stays five, and the note says "at most six" or "at most four".
- The server answers everything except streams with `Connection: close`, so with a shared stream a browser holds one connection plus
  whatever is in flight. This also keeps a studio with several browsers under the server's own `MAX_CLIENTS` (16).

### Live fix: e2, the seventh pop-out (0.67.2)

c6 e2 failed in REAPER: with the docked view and six pop-outs open, a seventh nav-pop loaded a page.
- **Cause (product).** `ssTabs.room()` counted pages by their answers on a BroadcastChannel within 250 ms. One of the six REAPER pop-outs
  (hidden behind a docker tab, or busy) answered late, so the count came out at six and the window opened. REAPER's window then has no slot
  left (`POPS`) and hands the window to the browser, where the page loaded: that is what e2's `served` count saw.
- **Fix.** Where Web Locks are, each page holds a lock of its own (`studiosync-page-<pid>`) for as long as it lives, and `room()` counts the
  held ones with `navigator.locks.query()`. That is the browser's own list, so no page has to answer in time. Without Web Locks the channel
  count stays as before (rt_uifix1_browser checks it).
- **The check.** The seventh pop now uses a route not popped yet (`plugins/find`). `chat/chat` again would name the first pop-out's window,
  which a let-through `window.open` would load afresh: the same symptom for another reason.
- **Test.** rt_c6_browser: seven pages with one page's channel muted still leave no room.
- **Then, on 0.67.3: "seven REAPER windows should hold one event stream, not -1" (the check).** The server's thread for a stream finds a
  closed page only when a write to it fails: a change, or its ping every 15 s. On Windows the first write after the close can even succeed.
  Until then the stream is still counted in `clients`, so e2's baseline, read 3 s after closing the docked view, still held that view's dead
  stream (and maybe another), and the count dropped once they were reaped. The counter is fine (1.0.45 gives `clients`). Every stream count
  in c6 now goes through `streams_now`: two changes to the checks' own `lvc6reap` topic, a second apart, so dead streams are reaped, then the
  lowest of a few reads.
- **Left (C++, not changed):** past six, REAPER hands a pop-out to the browser. Refusing it there too would need an extension release.

## Files

Mine:
- `lib/webui/app.js`: the shared stream and the pill.
- `lib/webui/tabs.js`: the Try env, the nav pop, `maxPages`.
- `lib/webui/shell.js`: `syncing`, `viewOnly`, the top bar's View only, `noteWords`, the `ss-win` event, `drawStrip` after the other files.
- `lib/webui/shell.css`: `.conn.ssviewonly`.
- `lib/webui/tryfx.js`: the remote mode.
- `lib/webroute.lua`: `FREE.chat` and its dispatch line.
- `tests/test_0_60_rt_c6.lua`, `tests/rt_c6_browser.mjs`, `tools/live/sets/c6.py`, this doc.

Small additive edits in other files:
- `lib/webui/notes.js`: `ssNotes.first`.
- `lib/webnotes.lua`: the `ctl` note kind, its answers, NEEDS_SONG.
- `lib/webui/call.js`: the share's Pop out button kept and redrawn, the `ss-win` listener.
- `lib/weblobby.lua`: `env(front, cfg)` names the studio, `chat_action`, `chat_tick`, and one tick line.
- `lib/page_chat.lua`: This project and This room refused with no project; the alert title with no project.
- `lib/webui/chat.js` (rt-c7's file; three lines): `noProject()` (the env's front tab has no project), Studio only under Here then, and
  the fallback scope.
- Tests:
  - `tests/test_0_60_rt_ui2.lua`: chat now runs with no project, and the lobby env names the studio.
  - `tests/test_0_60_rt_ui9.lua`: the Pop out source check.
  - `tests/rt_uifix1_browser.mjs`: runs with no `navigator.locks`, so it still checks the five-page limit that holds without a shared stream.

Not touched: `lib/webui.lua`, `lib/webui/index.html` (their uncommitted edits aren't mine), `lib/webenv.lua`, `history.js`, `home.js`,
`people.js`, `webrestore.lua`.

## Tests

- `tests/test_0_60_rt_c6.lua` (in `tests/run.py`):
  - **The `ctl` note:** built from `webcall.ctl_asks` with Allow / Deny; none with no project. Refused from another device with nothing
    written, and refused for an answer not offered or an ask no longer shown. Deny writes `share answer` `{ call, yes = false }`;
    `webcall.asks_tick` takes it, the ask goes, and the rtc model carries the answer. Allow writes `yes = true`. An ask that isn't renewed
    goes by itself.
  - **Chat with no project:** the route rule. The real page_chat refuses This project and This room and writes nothing, and says nothing for
    a look. A Studio message lands in `_band/chat/msgs`. The router hands the page's `here` on. `chat_tick` publishes `chat_index` always and
    `chat_band` only while wanted, at most every `CHAT_EVERY`. An error is logged once.
  - **The lobby's env** names the studio.
  - **The page files' wiring:** source checks.
- `node tests/rt_c6_browser.mjs` (needs Chrome or Edge), 52 checks:
  - **One stream:** eight pages of one browser (iframes of a blank page), each loaded with the state, one stream at the server, one leader.
    The eighth page's action goes through, and a change reaches all eight. When the leader closes, another takes over with one stream
    again, and the seven left get changes. A page opened later is told everything so far. Pop-outs stop at seven pages.
  - **The pill:** live, Sync off, live again.
  - **View only:** on the top bar on every tab and on the strip; the admins wording; gone again.
  - **The strip:** names the `ctl`, delete and Try asks, with "(+2 more)". The `ctl` note's Allow sends its answer.
  - **The nav:** a nav with pop opens `?pop=chat%2Fchat` and the view stays where it was; a plain nav still shows the tab.
  - **Chat with no project:** the Chat tab shows with no Project tab, Studio only under Here, its messages, `want: band`, and a message goes
    to the band scope without being saved as your choice.
  - **Try from another device:** knobs, no Add / Print / Show / Stop and no search, the "done in REAPER on James-Main" line, Allow / Deny
    for asks, and a knob turn is sent. This computer's page is unchanged.
- `python tests/run.py --no-luals`: see the report for the result on a clean export of HEAD plus this change.
- The other browser tests: see the report.

## Live set (James runs it): `python tools/live/live.py run c6 --on d,l`

| Key | Checks |
|---|---|
| e1 | Eight Playwright pages of one browser on the desktop's own page add exactly one connection at the server (`StudioSync_WebUIStatus` clients, the lowest of a few reads). Each loads and gets a topic published now (`lvc6`, set back to null after). One page holds the stream; when it closes, another takes over with one stream still. A page opened later has everything so far with no stream of its own. Skips (with the reason) if the deployed app.js has no shared stream yet. |
| e2 | REAPER's own windows. The docked view is closed, then opened again (`StudioSync_WebUIDock(1)`). Six pop-outs open one by one from a `nav` with `pop` published straight into the server. Each must load its page: the server's `served` count rises by more than 20 per window, because every answer is `no-store`. Seven windows must add one connection. A seventh pop-out must not open inside REAPER. If it is refused, that's noted. If REAPER hands it to the external browser (James accepts this, 11-30: its own browser and its own stream), it shows as a page load with a stream of its own; that's noted, and the browser tab stays open. A load with no new stream fails, because it means the page loaded inside REAPER. The view is closed and reopened if it was open before. |
| e3 | On each computer's own page, with the song in front, a page's own `{ t: "ctlask" }` (what a sharer's page sends) shows the `ctl` note. The strip's words name it. Deny reaches the rtc model's `answers`, the note goes, and Live sync takes `share answer`. |
| e4 | The desktop's pill says live with the song in front. The laptop with an empty tab of this tool's in front: Autostart's env names the studio, the pill says Sync off, the Chat tab shows Studio only, and `chat_index` and `chat_band` arrive. Nothing is posted. |
| e5 | The desktop's page from its tailnet address with the phone-link token: Plug-ins > Try a bandmate's opens with no search and no Add / Print / Stop. A hand-sent `{ try }` is refused in the log. |

`WC_LOCAL_PAGES=app.js,tabs.js,shell.js,notes.js,tryfx.js,chat.js` serves this checkout's page files in e1 and e3 to e5, before a release.
e2 is REAPER's own view, so it needs the release; e3 and e4 need the release's Lua too.

## Untested / left

- **Nothing ran in REAPER.** WebView2's Web Locks and BroadcastChannel across REAPER's windows are expected: one environment means one
  profile. e2 checks it.
- **WKWebView (the Mac) and WebKitGTK (Linux).** Web Locks are in WebKit from 15.4. Where they're missing, each page keeps its own stream,
  as before, with the five-page limit.
- **A watched share's Pop out in REAPER.** No live check: a share needs a picture from `getDisplayMedia`, which needs a click. The button's
  logic is checked offline (source check). The share pop-out itself is rt-share's, unchanged.
- **A page that went solo** (its stream's page frozen) stays on its own stream until reloaded. It would take the shared stream back if it
  later became the leader, and the old leader then hears nothing of it.
- **The strip's words** trim a note's text at 80 characters; the full words are in the strip's tooltip.
- **Chat with no project:** Notes and Likes in All, and files sent in a DM, go through the shared folder only (the direct link needs a
  project's room). The `chat` topic of the last Live sync stays in the server while the lobby answers, unused, since This project is hidden.
- **Not done:** a "Pop out Chat" REAPER action (the nav `pop` hook is there; `webenv.nav_model` would need to pass it through); the radial
  menu and Open page don't offer pop-outs.

## Review later (security)

- **The shared stream.** It carries what each page already gets. BroadcastChannel and Web Locks are same-origin, so only pages of the same
  origin and profile take part, which is the same reach a page already has. A page on the channel can post a fake state to the other pages.
  It could already change those pages' DOM directly (same origin). What comes in is still parsed as JSON and drawn as text.
- **The `ctl` answer** is taken only from this computer's page (`StudioSync_WebUIPollHere`), only yes or no, only for an ask still shown.
  It writes the ExtState that any local script, and before WP11 the panel, could write.
- **Chat with no project:** Autostart now writes chat messages (studio scope, channels, DMs). page_chat's checks are kept unchanged: DM
  membership, archived channels, the writer-only delete, file name and size and the program check, and notes and marks from this computer
  only.
- **Try from another device:** the server's allow list (`webplugins.try_refused`) is unchanged. The page only hides what the server refuses.
- **The `nav` `pop`:** a nav comes only from Lua on this computer. A pop-out opens only for the routes the shell allows (`canPop`), and the
  window only for this origin's `?pop=` pages (rt-ui8's rule).
