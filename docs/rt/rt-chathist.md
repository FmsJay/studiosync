# rt-chathist: Chat and History leftovers in the web view (WP5, 2026-11-29)

WP5 of `docs/rt/rt-parity.md` (§1.4 Rooms, §1.6 Chat, §1.7 Restore and Mixes, and decision D9's "Show who's away"). The panel keeps working
until WP11. Every press goes through the model function the panel uses; where that logic lived inside ImGui code it moved to a model
function and the panel now calls it too.

## What the web view has now

| Where | What | Goes through |
|---|---|---|
| Chat > All (This room, This project) | **Note at cursor** / **Note on selected take** (the label follows REAPER's selection), with the selected take's track and bar under it | new `chat.mark(proj, cfg, b, "note", text)` |
| Chat > All | **Like selected take** (greyed with no take selected) | `chat.mark(..., "like")` |
| Chat > All | a note's **resolved** tick (for everyone; a resolved note is greyed) | new `chat.resolve`, `chat.resolved` |
| Chat > All | **Go** on a note or like: the edit cursor to its spot (or its take's start) | new `chat.go` |
| Chat, beside Messages / To-do / Links / All | **Everyone / only <name>** box: filters messages, to-dos, links and notes | new `chat.set_only` (ExtState `show only`, the panel's box and the drawings read it) |
| History > Changes and Versions | **Open in side room** and **Fork from here…** (asks the fork's name) on a change or a saved version | new `R.open_at` in `lib/page_restore.lua` (the panel's `open_at` moved out) |
| History > Changes | **Since I was last here** box: only the others' changes since this computer last had the room open | `webrestore.rows`' `since` filter, reading ExtState `last here <song>/<room>` (the panel's `extras.away` time) |
| History > Versions | **Last session** fold: the room's newest recap, its lines | `recap.last`, `recap.lines` |
| History > Mixes | **Client review links**: Make a client link (pick a listed mix), Open folder, Look for comments (your own links), and the 60 s look for your links' comments while Mixes shows | `review.make`, `review.folder`, `review.check` |
| Session > Rooms (in a side room) | **Send selected (N) to <parent>**: the count, and the ask says how many; with nothing selected it says so and sends nothing | `reaper.CountSelectedMediaItems` in the rooms topic |
| Session > Rooms, after Bring into… / Compare | **a tick per change** (the first 200), unticks kept across redraws; all ticked brings them all as before | `forks.pick` with the ticked ids |
| Session > Who's here | **Show who's away (N)**, a fold under the list (closed at first): who and when they were last here | new `websession.offline` (presence.all minus who's here and who was taken out) |

Topic and action shapes:

- `chat` action: `mark = { kind = "note" | "like", text }`, `resolve = <note id>` with `on`, `go = <note or like id>`, `only = <name> | ""`.
  `chat_notes` carries each note's `resolved` and `sel = { track, bar }`; `chat_index` carries `only`.
- `history` action: `changes = { open = { to = <change id> | file = <version>, fork = <name> } }`, the filter's `since = true`;
  `hchanges` carries `since` (epoch) and `recap = { t, by, lines }`. `mixes = { review = { make = <mix> | open = <link> | check = <link> } }`;
  `hmixes` carries `review = { cloud, links = { name, mix, by, mine, from } }`.
- `session` action: `rooms = { bring = true, pick = { <ids> } }`; `rooms` carries `sel` and `merge.changes = { { id, words } }`.
- `session` topic carries `offline = { { user, ago } }`.

## New model functions (the panel calls them too)

- `lib/page_chat.lua`: `sel_take`, `mark`, `resolve`, `resolved`, `go`, `note_of`, `set_only`, `sel_model`. The panel's Notes / Likes tabs
  (`section_notes`) now call `sel_take`, `mark`, `resolved`, `resolve` and `go`; its Everyone box calls `set_only`.
- `lib/page_restore.lua`: `R.open_at(i, point, what, name, extra)`, which the panel's Open in side room / Fork from here call.
- `lib/webrooms.lua`: `changes` (pure). `lib/webmixes.lua`: `review_rows` (pure). `lib/websession.lua`: `offline` (pure).

## Security

- Every new action that changes anything or acts in REAPER is this-computer-only (`StudioSync_WebUIPollHere`), checked before any model call:
  mark, resolve, go and only (`chat.web_action` takes `here`, asking the extension when not given); Open in side room / Fork from here;
  every client-link action (`review` joins webmixes' `HERE_ONLY`); Bring into **with ticks**. Bring into with no ticks stays as it was (any
  page, the parent's driver only). A remote page draws the notes form, ticks and Go disabled or hidden; its Everyone box filters that device only.
- Kept rules: a note is one line through `webui.clean_text` (control characters become spaces, at most `TEXT_MAX` bytes: the chat's own
  limit); resolve and Go take only an id that's in the room's history (`chat.note_of` over `recall.notes`), and `chat.resolve` writes only an
  id of letters, digits, `-` and `_`; a like needs a selected take; a ticked id counts only if it's in the bring plan just built, and the
  driver / `mirror.allowed_into` rules apply as before; a client link's mix must be one of the listed mixes (`webmixes.pick`), and Look for
  comments stays the link maker's (`review.check`); the fork name goes through `rooms.create`'s own name check.
- No size limit or permission changed.

## Shared files, small edits

- `StudioSync - Panel.lua`: `sel_take`, `mark`, the resolved read, the resolved tick and Go now call `page_chat` (−35 lines).
- `lib/websession.lua`: `websession.offline` and one `offline` field in the topic.
- `lib/webui/play.js`: the Who's away fold (`awayFold`), one call in `presence()`.
- Not touched: `lib/webui.lua`, `lib/webui/index.html` (chat's web_action asks the extension for `here` itself), rt-settings2's files.

## Tests

- `tests/test_0_60_rt_chathist.lua`: from another device every chat action (mark, like, resolve, go, only) is refused with nothing called,
  written or moved; the Everyone filter; Note at cursor, Note on the selected take (a time selection covers its stretch), Like (refused with
  no take; at the take's start when the cursor is off it); resolve / reopen by id from the history only (a like or a made-up id refused, no
  path written); Go; `notes_model`'s resolved and selection; History's since filter and Open / Fork (remote refused, unknown change or
  version, a fork needs a name); client links (remote refused, an unlisted mix refused, make and check through `review`); Bring into's ticks
  (remote refused, an id outside the plan ignored, nothing ticked, no ticks = all); the rooms count; `websession.offline`; the panel's and
  pages' wiring.
- `tests/rt_chathist_browser.mjs` (stand-in server, headless Chromium, no media devices): 53 checks of every control above, on this computer
  and on another device.
- `tests/rt_ui3_browser.mjs`: a change's options now end with Open in side room / Fork from here. `rt_ui6`, `rt_ui9`, `rt_ui1`, `rt_play2`,
  `rt_notes` and `rt_people` browser tests still pass.
- `python tests/run.py --no-luals`: see the report (run on HEAD plus this package; the shared worktree has other agents' unfinished edits).

## Live check (James)

```bash
python tools/live/live.py run wc5 --on l --song "WC Checks"     # k1-k6 on the laptop's page
python tools/live/live.py run wc5 -k k7 --on d                   # the remote refusals
```

`tools/live/sets/wc5.py`:

| Key | Checks |
|---|---|
| k1 | Note at cursor from the page: the note event lands at the edit cursor; with a take selected the button says Note on selected take and the note sits on the take at the cursor; both show in All. |
| k2 | Like selected take makes a like on the take; a note's tick writes `<song>/chat/resolved/<id>.json` and greys it, untick removes it; Go puts REAPER's edit cursor at the note. |
| k3 | The Everyone box sets REAPER's `show only` and the page reads it back; Everyone clears it; the panel's value written in REAPER shows on the page. |
| k4 | History > Changes > Open in side room makes a `Check HHMMSS` side room of main (its tab opens); clean-up closes that tab without saving and archives the room. |
| k5 | Since I was last here (with `last here` set a week back): every row is someone else's and after that time; the Last session fold shows when there's a recap. |
| k6 | Who's away: the fold's count matches the topic and nobody here is listed; in a side room, Send selected's count is REAPER's. |
| k7 | Desktop only: a page at the Tailscale address with the phone-link token sends mark / only / go / resolve, Open, a review check and ticked Bring: all refused in the log; no note made, the filter unchanged. |

## Untested / left

- Not run live (James runs wc5). Bring into's ticks and a client link aren't in the live set: the first needs a side room with changes, the
  second a cloud folder; the offline and browser tests cover their presses.
- Drawings in All (the panel's All lists them with Go) aren't in the web All; the web's Draw is on Project / Mixer / History.
- Since-last-here's "grouping by person" (parity row P) isn't ported: the filtered list is flat, each row says who.
- A remote page's Everyone box is per device and not kept across reloads.
- Bring into's ticks list the first 200 changes; with more, unticking one leaves every unlisted one in the side room too (the page says so).

## Review later (security)

- `show only` is non-persistent ExtState; any local script can set it (same trust as the panel's box).
- Open in side room / Fork from here create a room and start its Live sync from this computer's page with no confirm (the panel doesn't ask
  either). Rooms are archivable, nothing is deleted.
- The 60 s client-comment look runs while any page (a remote one included) shows Mixes; it only reads the maker's own links' comments into
  Notes, as the panel's Mixes page does.
