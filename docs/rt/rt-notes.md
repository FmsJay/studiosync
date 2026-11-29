# rt-notes: notifications and bars in the web view (WP2, 2026-11-29)

WP2 of `docs/rt/rt-parity.md`. The panel's top-of-page bars, its toasts, and Undo / Redo / Sync and exit now have a web form. The panel
keeps working until WP11 removes it.

## What it shows

New files are `lib/webnotes.lua` (server side) and `lib/webui/notes.js` + `notes.css` (page side). They use a `notes` topic and a `notes` action.

- **Strip** under the top bar: the first two notes that need an answer, each with its bar's buttons, plus "N more".
- **Bell** in the top bar: a count of the notes waiting on you, and a list of every note.
- **Toast** at the bottom: what StudioSync just did, shown for 6 s. It is picked by the panel's own rule (`tools.toast_pick`).
- **Top bar buttons** when a project is open on this computer: Undo ↶, Redo ↷, Sync and exit. Sync and exit opens a box that shows how far it has got, with that step's buttons.
- **REAPER window's small strip:** its words and count now include "N notes need you".

| Note kind | Shown from | Each answer goes through |
|---|---|---|
| `local`: StudioSync's Undo ask, a big deletion | `claimask.local_asks` | `claimask.web_action` (`web_local`), the same ExtState answer the bar writes |
| `claim`: someone asks for your claim (Release / Keep) | `claimask.model` | `claimask.web_action` |
| `claimwait`: your ask waiting | `claimask.model` | (words only) |
| `try`: a bandmate asks to try your plug-in (Allow / Deny) | `hoptry.asks` | `hoptry.allow` / `hoptry.refuse` |
| `join`: Let <device> in / Guest until / Not my collaborator | `tools.join_list` (Autostart's list) | `tools.join_answer` → `tools.join_press` → `let_in` |
| `suggest` / `suggestwait`: Accept / Decline / Withdraw | `suggest.rows` | `suggest.press` → `suggest.accept` / `suggest.answer` |
| `putback`: OK / Claim X / Use mine | `tools.put_back_note` | `tools.put_back_press` → `paneldo.claim`, `mirror.use_mine` (with the panel's options) |
| `print`: OK / Try again | `tools.print_problem_note` | `tools.print_problem_answer` |
| `double`: full-quality copy (Add it now / Hide) | `double.note` | `double.press` |
| `copied`: Open as a side room / Just look / Make this my project | `rooms.is_copy` + no Live sync | `webnotes.backup_room` (`rooms.from_backup`), `band.start_live` after the panel's question (`confirm`, `sure`) |
| `removed`: removed from the studio | ExtState `removed from` | (words only) |
| Undo / Redo | | `paneldo.run` (`undo` / `redo`, which asks; the ask shows as a `local` note) |
| Sync and exit | `leave.model` | `leave.start`, then `leave.press` for each button |

**New model functions.** Some bars had their logic only inside ImGui code. I moved that logic into model functions, and the panel's bars now call the same functions:

- `tools`: `join_press`, `join_guest_ends`, `join_words`, `join_tick`, `join_list`, `join_answer`, `print_problem_note`, `print_problem_answer`, `put_back_note`, `put_back_words`, `put_back_press`, `toast_routine`, `toast_pick`
- `suggest.press`
- `leave`: `buttons`, `press`, `model`
- `double`: `note`, `press`
- `webnotes.backup_room` (the panel's copied-project "Open as a side room")

**Where it runs.**

- **Studio project in front:** Live sync's tab in front builds and answers the notes, inside `webui.tick`. Sync and exit's steps (`leave.tick`) run there on every tick, whether or not a page is looking.
- **No studio project in front:** Autostart answers instead, through `weblobby.tick` and `webroute` (`notes` is in `webroute.FREE`). It has only the notes that need no project: join asks, print problem, full-quality copy, a copied project (a backup tab has no Live sync), removed, and toasts.

**Auto-let-in moved to Autostart.** Before, `tools.join_requests` did two things only while the panel ran: the second step of Let <device> in, and the `joins.tick` call. Now:

- The second step is `tools.join_tick`, called by Autostart every 2 s. When a computer was let connect and then asks for the studio it was invited to, it is let in with no second press, as a guest if the first press was Guest until.
- Autostart already called `joins.tick`, so I removed the panel's duplicate call.
- Who was just let in, and whose first press covers the studio, are now kept in ExtState `join lets` instead of the panel script's memory. That way a press in the panel or the web view (Live sync) is seen by Autostart.
- Autostart writes the asks still to answer to ExtState `join asks`. The web view's notes read that list.
- The panel no longer lets anyone in by itself. It hides an ask that Autostart is about to let in.

## Security

- Every answer is accepted from this computer's page only (`StudioSync_WebUIPollHere`, as `claimask.web_action` does). The check comes before any model call. A page on another device sees the notes without buttons and with "Answer this in REAPER on the computer itself". Anything it sends is refused and logged.
- Each kind accepts a fixed list of answers (`webnotes.ANSWERS`). An id must be a string of at most 200 bytes.
- A join answer is looked up by its key in the list Autostart read from Syncthing. A page can't name a device of its own.
- The old checks are kept:
  - Use mine is refused when `sync.authority`'s `can` says the change is someone else's (the panel greys the button for the same reason).
  - Accept is only for suggestions addressed to you, Withdraw only for your own.
  - Make this my project needs `sure` (the page asks the panel's question first).
  - Sync and exit's buttons are only those `leave.buttons` offers at that step.
- I changed no size limits or permissions.

## Shared files, small edits

- `lib/webui.lua`: one `ACTIONS` line, the action's dispatch block, and one `webnotes.tick` line.
- `lib/webui/index.html`: one `<link>` and one `<script>`.
- `lib/webui/shell.js`: the strip's words count the notes.
- `lib/webroute.lua`: `FREE.notes` and the dispatch line.
- `lib/weblobby.lua`: one tick line.
- `StudioSync - Autostart.lua`: one line.
- `StudioSync - Panel.lua`:
  - the toast now uses `tools.toast_pick` / `toast_routine`
  - the copied-project bar's Open as a side room calls `webnotes.backup_room`
  - an unused local is gone
- `tests/test_0_60_rt_webui.lua`: a stand-in `webnotes`, like the other stand-in modules there.

## Tests

- `tests/test_0_60_rt_notes.lua`:
  - every note kind is built from the state the bars read, with only the no-project kinds when there is no project
  - each answer goes through the call named above (spied), with its effects read back
  - from another device, or from a page whose origin can't be told: every kind is refused and nothing is called or written
  - answers that aren't offered do nothing
  - Let <device> in's second step is done by `tools.join_tick` from a press made in another script (ExtState `join lets`)
  - the toast's pick: the first look is silent, a routine count doesn't push out a line being said, the time prefix is dropped, an error is put in words
- `tests/rt_notes_browser.mjs` (stand-in server, headless Chromium, no media devices): 73 checks.
  - every kind renders in the bell's list with its words and buttons
  - the strip shows the first two, plus "N more"
  - the bell count is right
  - every button sends `{ kind, id, answer }`
  - Make this my project sends nothing on No and `sure` on Yes
  - Undo / Redo / Sync and exit, and the box's steps
  - a toast shows once and goes after 6 s
  - the REAPER window's strip words count the notes
  - with no project there is no Undo
  - another device gets no buttons
- `python tests/run.py --no-luals`: fails 0. I also re-ran `rt_ui1`, `rt_ui10b` and `rt_askweb` browser tests and they pass. rt_ui1 counts `header .ssico`, so the new header buttons use `.ssnico`.

## Live check (James)

```bash
python tools/live/live.py run notes1 --on d,l,x
```

`tools/live/sets/notes1.py` runs each scenario on every computer of the run, on that computer's own page (`sets/_web.py`). The panel is closed first and checked still closed after.

| Key | Checks |
|---|---|
| n1 | Print problem: the note and the bell count on the page. Try again writes `prints retry` and clears the note; OK hides it. |
| n2 | Edits put back: the note shows "OK \| Claim <track>", Claim makes the track yours (claims read back), and the note clears. |
| n3 | Undo / Redo in the top bar: Undo's ask shows as a note. No changes nothing. Yes undoes the scenario's track everywhere (and Yes to the big-deletion ask if it follows). Redo with Yes brings it back everywhere. |
| n4 | Sync and exit from the top bar: the box shows steps until "finished" (or Stop waiting after 90 s), what it said is noted, then Stay. The song stays open and syncing. This saves the test song: that is what Sync and exit does. |
| n5 | Autostart keeps the join list with the panel closed: a stale list is rewritten within its 2 s pass. A page naming a device that isn't in Syncthing's list is refused ("that ask has gone"). It skips the check if a real ask is waiting. |
| n6 | Desktop only. A page on another device (Tailscale address + phone-link token) sees the print-problem note with no buttons and no Undo / Sync and exit. Its answer is refused in the log and not carried out. |
| n7 | A log line shows as the toast on the page and goes after about 6 s. |

## Untested / left

- **No live run yet.** All checks so far are offline or with a stand-in server.
- **Not live-checked:**
  - **No safe way to trigger these:** a real Let <device> in from a new computer, a claim ask and a try ask between two computers, a suggestion, a full-quality copy, a copied-project tab. The offline test covers their answers, and live sets `askweb`, `lkclaims` and `lkjoin` cover the asks themselves.
  - **Would end the session:** Sync and exit's Close and Quit.
- **Sync and exit's state belongs to the script that started it.** If you start it from the panel, its box is the panel's; if you start it from the web view, the box is in the web view. Each side doesn't see the other's job.
- **Just look on a copied project is per script.** The panel's choice and the web's choice are separate.
- **Remote pages:** a page on another device shows countdowns by its own clock, which can be off. Only a page on the computer itself can answer.
- **Screen-control asks** (`webcall.bar`) stay on the call page (call.js). The strip doesn't show them.
- **Panel toast bug (fixed in the live fix below):** `tools.toast_show` passed the log line with its "HH:MM " still on to `tools.toast_words`, so a sync error was never put into words.

## Live fix: n7, the toast (0.66.6, 2026-11-29)

notes1 n7 timed out on every try on 0.66.6: always on the laptop's page, sometimes on the desktop's.

- **Cause (product).** The page judged a toast's age with its own clock against the serving computer's `os.time()`, and dropped any toast older than 6 s.
  - The laptop's clock is 6.6 s behind the desktop's. The live checks run the laptop's page in Chrome on the desktop, so every toast looked old.
  - A phone or another browser with a skewed clock would do the same.
  - The occasional desktop miss fits another line being logged within the half second between builds, replacing the toast before any page saw it.
- **Fix.**
  - `webnotes.toast_shown`: the server puts a toast on the topic only while it is being said, by its own clock. The page shows any toast id it hasn't shown yet, with no clock check.
  - A new toast is published at once instead of at the next build.
  - The panel's `tools.toast_show` now matches `toast_words` after the "HH:MM " prefix.
- **Tests.** `test_0_60_rt_notes.lua` covers `toast_shown`, the immediate publish, and the panel's error wording. `rt_notes_browser.mjs` checks that a toast with an `at` 2 minutes behind the browser still shows.
- **Check.** n7 now records every toast the page shows, and on a miss it notes what it saw.
- **Live result.** I ran `live.py run notes1 -k n7 --on d,l,x` twice, with `WC_LOCAL_PAGES=notes.js` serving this checkout's page file. It passed on all three computers both times. The server half (immediate publish, toast dropped after 6 s) needs the release to be live.

## Review later (security)

- `join asks` and `join lets` are non-persistent ExtState on this computer: any local script can already write ExtState. A page can only answer an ask by a key from that list. If a local script planted a fake entry, a page on this computer could share a studio folder with the planted device id. That is the same trust as any local script, which could call `services.share_folder` itself.
- Quit REAPER and Close this project can now be pressed from this computer's web page as well as the panel's box. They are still this-computer only.
- `paneldo.run("undo"/"redo")` from the page always asks first (the ask is answered on this computer only).
