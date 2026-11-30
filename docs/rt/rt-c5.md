# rt-c5: the web Project page more like REAPER (package C5)

Plan: `docs/rt/remaining-2026-11-29.md` C5, from rt-ui7's "Left for later" (`docs/rt/rt-ui7.md`). Findings served
(`docs/rt/findings-2026-11-27.md`): item 15, "look, feel and edit exactly like the real project".

## What was built

**Fixed lanes, expanded** (`lib/dawview.lua`, `daw.js`). A track in fixed-lane mode whose lanes are expanded in REAPER
(`C_LANESCOLLAPSED` 0, REAPER's default for fixed lanes) shows every lane as a row, the empty ones too (`nl` = `I_NUMFIXEDLANES`). A lane
that doesn't play is drawn dim (`lo` on its items), as REAPER greys it. Collapsed, the page shows only the lanes that play, as before.
`dawview.items_of` follows the same rule, so an edit names the same item the page drew (dawedit, dawmidi and phonedaw all ask it).

**Take lanes.** While REAPER's "Options: Show all takes in lanes (when room)" is on (action 40435, `tl` in the header), an item with more
than one take carries each take's name, colour and peaks or notes (`tk`) and which one is active (`ta`). The page draws one row per take,
the active one brighter, and the take names. "When room" works as rows of at least 10 px; under that the active take is drawn alone. When
the option changes, the next look reads every track again. An empty take lane (REAPER's TAKE NULL, no take pointer) is an empty row, and
`ta` is REAPER's own `I_CURTAKE`. Before that fix, the rows after an empty take moved up one and `ta` named the wrong take. In a studio with
"takes become lanes" on (`lib/prints.lua`, the default), your items with several filled takes become fixed lanes within a pass. So take
lanes show on tracks that keep their takes (`band_keep_takes`), on bandmates' items, and in studios with that setting off.

Live run 11-29 (0.67.0): e8 failed because its set-up let "takes become lanes" split B's two-take item before the page could see it. The
check now sets `band_keep_takes` on B, and fails with a clear set-up message if REAPER doesn't hold two takes.

**Fade curves.** REAPER's seven fade shapes (0-6, `C_FADEINSHAPE` / `C_FADEOUTSHAPE`) are drawn as curves: linear, fast start, fast end,
fast start steep, fast end steep, slow start and end, and the steep S-curve. A fade-out is the fade-in shape mirrored. These are close to
REAPER's curves but not sample-exact, and the curvature (`D_FADEINDIR`) isn't drawn. **Fade handles on a lower fixed-lane row** now sit at
that row's top. Before, they were looked for at the track's top.

**REAPER's time formats.** The ruler and the time readout follow REAPER's ruler unit: m:ss (0), seconds (3, `61.250`), samples (4, at the
project's rate: `sr`), h:m:s:f (5, `0:01:01:06` at `fps`) and absolute frames (8, new in `dawview.ruler_mode`). Each is offset by the
project's start time (`to`), as REAPER's are. Bars.beats (2) and both (1) work as before. Labels in samples and h:m:s:f are spaced 80 px apart.

**The edit cursor and the selection.** This REAPER's own edit cursor is a thin line in the theme's text colour, through the ruler and the
tracks, with a small flag on the ruler and no name pill. Bandmates' cursors keep their colours and names. A selected item is lit up with a
light frame, as REAPER does, instead of the orange accent outline.

**Edit greyed, with why** (`dawview.edit_refusal`, the header's `ro`). When this computer may change nothing at all in the room, the Edit
switch is greyed on Arrange and on the Mixer. The reason shows beside it, in its tooltip and in the edit row:
- A Driver room you aren't driving: "View only: Bo is in control".
- An Admins room where you aren't an admin, weren't granted editing and have no claims: "View only in this room: only admins, and whoever an
  admin lets edit here, change things".

If the page is in Edit when that arrives, it goes back to View and says why. Neither a click nor `ssDaw.setEdit(true)` can turn it on. A
room where some things are yours isn't greyed: in Claims, that's what nobody claimed and what you made; in Admins, that's what you claimed.
There, refusals still come per edit with their reason, as before. The answer comes from sync.authority's answer, which webui already passes
to `dawview.tick`, so it costs nothing new.

**The Mixer refuses a move without the edit flag** (`lib/webmixer.lua`). Volume, pan, mute, plug-in bypass and send levels need
`edit: true`, as dawedit's edits do. Without it the answer is dawedit's words, "the Project page is in View: switch to Edit to change things
there", and nothing changes. Solo, Local mixing's own faders and pan, and the monitor mix are only yours, so they need no flag. The phone
app's track panel (`phonedaw.js`) now sends the flag with its volume and mute: those are deliberate taps, and the phone has no switch.

**A drawing anchored by the track's own lane height** (`lib/webui/draw.js`, one line). On a tall or short track, a mark keeps its place
down the track.

## Files

- Mine: `lib/dawview.lua` (the take, lane, ruler and `ro` fields in the daw topic, `edit_refusal`, `lanes_expanded`, `takes_sig`),
  `lib/webui/daw.js`, `daw.css`, `lib/webmixer.lua` (the flag: four lines).
- Small edits to files shared with other work: `lib/webui/draw.js` (one line), `lib/webui/phonedaw.js` (one flag and a comment).
- Tests: new `tests/test_0_60_rt_c5.lua` and `tests/rt_c5_browser.mjs`. Added to: `tests/test_0_60_rt_dawview.lua` (the stand-in answers
  `C_LANESCOLLAPSED` / `I_NUMFIXEDLANES`, plus a block for the reader's expanded lanes and takes), `tests/test_0_60_rt_mixer.lua` (its
  moves carry the flag, plus a block for refusals without it).
- Live set: `tools/live/sets/wcedit.py` scenarios e7 to e11 (below).
- Not touched: `lib/webui.lua`, `index.html` (no new topic, action or file), `lib/sync.lua`, `mirror.lua`.

## Tests

- `tests/test_0_60_rt_c5.lua` covers `edit_refusal` in each room mode (Driver driven by you or by someone else; nobody driving; Claims;
  Open; Admins as an admin, granted, with a track or time claim, or with someone else's claim; no answer yet). It also covers `lane_rows`
  for expanded lanes, `build`'s takes (names, peaks or notes, the active one, a resend when the active take or a name changes), a lane that
  doesn't play, `fps` / `to` / `tl` in the header, `ruler_mode`'s frames, and a link check of the page files.
- `tests/test_0_60_rt_dawview.lua` runs the reader against the stand-in: expanded lanes (every item, the lane count, the lane that doesn't
  play marked, three rows), collapsed again (only the lane that plays), takes shown or not.
- `tests/test_0_60_rt_mixer.lua`: without the flag, a fader, a mute (also the string `"true"`), a bypass and a send level are refused with
  View's words and nothing changes; solo and Local mixing's faders still work; a Local mixing mute is still refused; `parse` keeps the flag.
- `tests/rt_c5_browser.mjs` (by hand: `node tests/rt_c5_browser.mjs`; Chrome or Edge, a stand-in server, no devices) reads pixels off the
  canvas. It checks take rows (the active one brighter, lines between rows, one row with the option off), the dim lane that doesn't play,
  the seven fade shapes' values, a fade's shape changing what it dims, the time readout in seconds, samples, h:m:s:f with an offset, frames
  and m:ss with an offset, the edit cursor and a selected item's frame in the theme's text colour, the fade handle on a lower row sending
  `fade` with `edit: true`, and Edit greyed on Arrange and the Mixer, coming back when the room allows edits again. Run against HEAD without
  these changes, it fails as it should.
- Results are in the report.

## Live checks (`tools/live/sets/wcedit.py`, after a release)

- `e7` fixed lanes expanded, and a fade handle on the lower lane (laptop).
- `e8` take lanes and fade shapes on the page (laptop; it turns REAPER's "Show all takes in lanes" back to how it was).
- `e9` the ruler's time formats on the page (laptop; the ruler goes back to how it was).
- `e10` Edit greyed in a Driver room, with why (desktop and laptop; the room goes back to Open).
- `e11` the Mixer refuses a move without the edit flag (laptop).

## Not done

- Time selection: the daw topic has none, so it isn't drawn.
- The fade curvature (`D_FADEINDIR`), and exact REAPER curve math. The shapes are close, not sample-exact.
- REAPER's "when room" threshold for take lanes isn't known; the page uses 10 px rows.
- Drop-frame timecode is shown as plain h:m:s:f.
- Track heights still update only at a look (rt-ui7's note).

## Review later (security)

- `edit_refusal` greys the switch only. It's a UI hint, not a check: dawedit, dawmidi and webmixer still check every edit against claims,
  grants and `sync.authority`, as before. Nothing new is allowed from any page.
- The Mixer's `edit` flag is a UI safety like dawedit's. Anyone who can post to `api/action` can set it, and the room's rules still decide.
- An older phone app cached before this release sends its volume and mute without the flag, so they're refused until it reloads. The
  phone's service worker fetches the network copy first, so this only lasts until the next reload.
