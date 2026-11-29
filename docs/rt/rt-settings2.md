# rt-settings2: the Settings leftovers in the web view (WP6)

Plan: `docs/rt/rt-parity.md` §1.9 (every Settings row marked X or P), §4 row WP6, and §5's decisions as James answered them on 2026-11-28.
It builds on rt-ui10b (`docs/rt/rt-ui10b.md`): same topic, same rows, same rules.

## What was built

Every Settings row the panel has and the web view lacked is now a row in `lib/websettings.lua`, except the ones the decisions drop. Each row
reads and writes through a small getter and setter in its own module. Where the logic lived inside the panel's ImGui code, it moved into a
module function, and the panel now calls that same function.

| Where (web) | Rows | Module functions (the panel calls them too) |
|---|---|---|
| This computer > Sync | Keep a full-quality copy of my part; Open collaborators' MIDI edits as they happen | `double.set` / `double.status_lines` (new); `midiview.set` (new) |
| This computer > Prints | background renders' state (words), Try in the background again, Print selected tracks here, Stop printing them (with "You print: …") | `prints.bg_words`, `prints.print_here`, `prints.stop_printing`, `prints.mine_printing` (new; `printing_ui` and `options` use them) |
| This computer > Track colours you see | Tracks show (Studio colours / Track owner), Show who's working, Show what's new; with colour parity on, the note instead | `people.set_mode`, `people.set_shows` (new) |
| This computer > Cloud copy | Cloud drive (Whichever is here, or one of drive.SERVICES), Keep the studio's copy (with where it copies to), Make a cloud folder for each studio I start, the "no folder" note and Make it now (**the owner only**) | `drive.set_service`, `drive.keep_on`, `drive.set_keep`, `drive.set_make`, `drive.make_now` (new) |
| This computer > Coming from another DAW? | Open ReaPersona / Get ReaPersona / the "install ReaPack first" note | `tools.persona_file`, `tools.open_persona`, `tools.get_persona` (new) |
| This computer > AI tools on this computer (only while the studio has AI on) | A yes from a phone counts here; one text row per tool the AI tab offers (`ai.key_shown`): the chat model's address and name, and the program paths | `ai.FIELDS` (moved out of `studio_ui`), `ai.conf_ok` (new: the web's check) |
| Studio > Cloud storage (where this computer has the studio's cloud copy, as the panel) | The cloud copy keeps (Essentials / Standard / Everything), Days of history (Standard), Size limit, the sweep's readout | `cloudmodes.set`, `drop_words`, `limit_words`, `health_row` (existing) |
| Studio > Shared controllers | the switch | `controllers.set` (new) |
| Studio > Shared preferences | one switch per preference (with the studio's value), Use mine as the studio's | `sharedprefs.share`, `sharedprefs.use_mine` (new; `rows_ui` uses them) |
| Studio > Look | Colour parity (now through `colours.set_parity`, which shares this computer's colour settings when turned on, as the panel always did); the colour preferences, Use mine, Share this computer's colour settings; the theme's colour settings in words, Share my theme's, Stop | `colours.set_parity`, `share_mine`, `theme_words`, `share_theme` (new) |
| Studio > Presets and small content | the switch | `content.set` (existing) |
| Studio > Hub | Preferred studio hub (studio members, or none); '<project>' hub (hand it on: **its own rule**, see below) with the refused-handover note | `hub.members` (exported), `hub.pref`, `hub.set_pref` (new); `hub.home`, `may_hand`, `hand_song` (existing) |
| Studio > Connection | Use <network> for this studio (asks first when the studio already has a network) | `groups.set_tailnet` (existing) |
| Studio > Phone alerts | Copy beside the channel; Send a test (anyone, as the panel) | `alerts.test` (new) |
| Studio > Debug and updates | Open the _debug folder (this computer's) | |
| Advanced > Advanced | Keep selected tracks local (a button now; the "use REAPER's action" line is gone) | `paneldo.keep_local_words` (new: the web shows "Select the tracks first" on the page, not in a box) |
| Advanced > Recording latency | the interface and the last check in words, The input it comes back on, Measure my latency (asks first: the bursts are loud), Forget beside each interface kept | `calibrate.model`, `set_input`, `measure_now`, `LOUD` (new; `cal.ui` uses them) |
| Advanced > Tailscale | Forget beside each network's token, Add a token (a password box; Make a token links to Tailscale's Keys page), Set up the tags | `services.token_add`, `token_forget`, `setup_tags`, `TAGS_ASK` (new) |
| Health > Log | Clear | `weblog.clear` (new), `weblog.action("clear")` (this computer only) |
| Health > Can't hear? | Get Tailscale (REAPER opens tailscale.com/download in the browser) | `page_health.web_act("@get tailscale")` (one added line) |
| Health > Prepare this project (this computer only) | The old Prepare session script's checklist, Health-style (decision D4): what it would change, each a tick, notes it can't change, the "already shared" warning, Continue (a backup copy, then one undo), what it did, Close, Look again | `websettings.prep` (new) over `lib/prep.lua`'s `scan` / `apply` (unchanged) |

### Left out, by decision
- **D2**: the SonoBus buffer and what you send, NINJAM, and **Private live audio** (Host it here / Turn off). That card only sets the studio's
  SonoBus server (`groups.sonobus_server`, read only by `lib/setup.lua`'s SonoBus setup), so it is a SonoBus setting.
- **D7**: the panel's own themes and the Colours editor. The theme stays System / Light / Dark under You.

### Not in WP6 (other packages' rows in §1.9)
- Invitation links, revoke, the studiosync:// handler, and the Tailscale guests list: WP3's (Studio > People).
- Show advanced / Show the Play/Jam tab: kept as they were. They're panel-only and go with WP10/11.

## New kinds of row (`lib/websettings.lua`, `lib/webui/settings.js`)

- `note`: words only (`label_of`), with no control.
- `buttons`: one line per choice, with a button labelled `label` beside its words. Used for Forget per token or per interface.
- `secret`: a password box with Save. It's sent once, the box is emptied, and the topic's `value` is only whether one is set.
- `input` on a text row: `url`, `text` or `path`, which sets the box type and placeholder. A row's `valid` can say why a value was refused.
- `may(c)` / `may_why`: who else may change the row (the hub's own rule). It's checked in the topic and again on every set.
- `confirm(c, v)`: the page asks first for that value; the topic carries `asks = [[value, words]]`. Without `sure`, the set is refused.
  `confirm_on` may now return nil when there's nothing to ask (Use <network> with no network yet).
- `ask`: a button whose question's yes or no is the value sent. Set up the tags asks "Limit what guests can reach?"; No still adds the tags.
- `copy(c)`: a Copy button. `link = { label, url }`: a link out.
- `label_of(c)`: a label built per computer, such as "Use Smiley for this studio" or "'Cross Test' hub".

## Who may change what (unchanged rules, applied to every new row)

- **Nothing from another device or a phone.** Every set, and Prepare (scan, Continue and Close), is refused unless the page is on this
  computer (`StudioSync_WebUIPollHere`). Log Clear and Get Tailscale are refused from another device too.
- **Studio rows** (cloud storage, shared controllers, shared preferences, the colour rows, content, the preferred hub, Use <network>): the owner
  and admins only.
- **Make it now** (the cloud folder): the owner only, as the panel.
- **'<project>' hub**: `hub.may_hand`, i.e. whoever shared the project, its hub now, the owner or an admin. `hub.hand_song` checks it again.
- **Send a test, Open the _debug folder, and This computer / Advanced rows**: anyone, on their own computer.
- **Values are checked against their row before anything is written:**
  - choices must be in the list (services, modes, limits, members, kept interfaces, kept networks)
  - numbers are clamped
  - AI program paths must be files on this computer, with no quotes or control characters, at most 500 bytes
  - the AI address must be plain http(s)
  - the token must look like `tskey-api-…` and be at most 200 bytes
  - every text is at most 300 bytes
- **No secret on the topic.** The token's value never goes out: not in the topic, the log, or the page after Save. The AI address shows
  through `ai.redact`, so a name and password in it stay out of the topic. The studio's secret was never read. The test checks all three.

## The topic and action (additions to rt-ui10b's)

```
settings.rows[i] += { input, ask, link, copy, asks = { {value, words} } }   -- kinds also "note", "buttons", "secret" (value: set or not)
settings.prep = { rows = { { key, title, detail, todo, on } }, shared, done = { lines } }   -- while this computer's page has scanned
page -> { topic = "settings", prep = "scan" | { apply = { key, ... } } | "close" }
page -> { topic = "health", log = "clear" } | { topic = "health", act = "@get tailscale" }
```

A Prepare scan stands for 10 minutes (`websettings.PREP_FOR`) and one Continue. After either, the page has to look again.

## Shared files touched (small, additive)
- `StudioSync - Panel.lua`: the drive, persona, alerts-test and Tailscale-token code now calls the new module functions (same behaviour). The
  tags question is asked only when Tailscale's starting policy can be limited, as before.
- `lib/page_health.lua`: one line (`@get tailscale`).
- `lib/webui.lua` and `lib/webui/index.html`: **not touched**. Everything goes through the existing `settings` and `health` topics.
- Tests: `tests/test_0_60_rt_ui10b.lua` leaves WP6's rows to the new test (one line). `tests/rt_ui4_browser.mjs` expects the Prepare sub-tab
  (one line).

## Tests
- `tests/test_0_60_rt_settings2.lua` (in `python tests/run.py`):
  - every WP6 row's get and set through its own module. It fails if a WP6 row isn't covered.
  - rows that ask first: refused without the yes
  - a page on another device: refused for every WP6 row, and for Prepare
  - members refused on studio rows, an admin allowed; the hub's own rule; Make it now for the owner only
  - values refused: an unknown service, a program that isn't here, quotes, a non-http address, a non-token, an over-long token, an interface or
    network that isn't kept
  - no secret on the topic or in the log
  - Prepare: no Continue without a look, notes can't be ticked, only the ticked rows, done, a stale look, Close, a Solo copy
  - Log Clear here and from another device
  - the panel's calls; the pages' hooks
- `tests/rt_settings2_browser.mjs` (by hand: `node tests/rt_settings2_browser.mjs`; Chromium, no media):
  - each new kind of row
  - a value that asks first (No sends nothing; Yes sends `sure` with that value's own words)
  - the token box: a password field, emptied after Save, not on the page
  - the tags' yes and no
  - Forget per network
  - the hub row greyed with why
  - Keep selected tracks local as a button
  - Health: Clear, Get Tailscale, Prepare (scan, untick, Continue, done, Close); no Prepare on another device
- `rt_ui10b`, `rt_ui4`, `rt_ui1`, `rt_ui3`, `rt_play2`, `rt_uifix1` browser tests pass with these files.

## Live set: `tools/live/sets/wcset.py` (not run here; `python tools/live/live.py run wcset --on d,l`)

| Scenario | What it checks | Keys |
|---|---|---|
| `settings2: this computer's rows from its own page` | On each computer's own page, each row is pressed as a person would, read back in that REAPER through its module, shown in the topic, then put back (also in cleanups after a failure) | `midi_view` (`midiview.on`, ExtState `show midi edits`), `drive_make` (`drive.wanted`, `drive make`), `track_new` when shown (`people.shows("new")`, `colour new`), `latency_input` (`calibrate.model().input`: only which input; nothing plays) |
| `settings2: no token on the topic; Prepare reads, never changes` | No `tskey-api-` / `tskey-auth-` key in the settings topic, and the token row says only whether one is set; a bad value's refusal is shown on the page; Prepare's checklist arrives (row counts noted), then Close, never Continue | `ts_add`, `latency_input`, `prep` |

It never toggles network, Tailscale, Syncthing, cloud-copy or studio-wide settings.

### Live run on 0.66.9 (fix after it)
- The first run failed once, on the laptop's `drive_make` (False -> True never read back). The laptop keeps no cloud copy (`drive_root` =
  "off"), and `drive.wanted()` is false whatever "drive make" says, so the switch could never turn on.
- The product fix: "Make a cloud folder for each studio I start" shows only while this computer keeps the copy. With the copy off, the "Keep the
  studio's copy" row says why ("Off on this computer: …"). A set for a row that isn't shown now is refused. All three are tested in
  `test_0_60_rt_settings2.lua`.
- The check now snapshots each row's ExtState key (its text, or that it isn't set) and puts it back exactly. It skips `drive_make` where no copy
  is kept, since the deployed 0.66.9 still shows the row there.
- The re-run passed on d and l: `tools/live/reports/wcset-20261129-162744.json`.
- The failed run left the laptop's "drive make" as "" (set). Its value before is unknown: it was set but empty, and no log line says otherwise.
  It changes nothing while the laptop's `drive_root` is off.

## Untested (needs REAPER)
- Every row was checked against stand-ins only. Things to watch:
  - Measure my latency running from Live sync's defer, not the panel's. `cal.start` uses `reaper.defer` and `atexit` in whatever script calls
    it, which is now Live sync.
  - `prep.apply` run from Live sync, including FLAC conversion of a real project.
  - Get ReaPersona's ReaPack calls from Live sync.
- `drive.root` is consulted on each build while Settings shows (every 2 s). It keeps its 5-minute cache, as the panel's 30-second look did, but
  after a service change (`drive.forget`) the next build does the folder search.

## Left
- Nothing in WP6's list is left undone. Dropped by decision: Private live audio, SonoBus/NINJAM, panel themes.
- Saving the AI address field unchanged when it holds a name and password saves the redacted form (the topic never has the password). Retype
  the whole address to change it.
- Set up the tags from the web always asks the limit question first. The page can't tell beforehand whether the policy is Tailscale's starting
  one. The panel still asks only when it applies.

## Review later (security)
- **AI program paths are settable from this computer's page now** (they were panel-only). Any process on this computer that has the web token
  could point demucs/whisper/basic-pitch at another program that already exists on disk. That program would run at the next AI yes. Paths
  must exist and carry no quotes. Consider an allow-list by file name (`demucs`, `whisper-cli`, `basic-pitch`) or a confirm in REAPER.
- **The Tailscale token travels once** in the action POST from this computer's page to the extension (localhost). It's never echoed, logged or
  published. The extension's action queue holds it until Live sync polls it.
- **Prepare's rows** (titles and details, which can name files in the project folder) go into the settings topic while this computer's page has
  a scan open. Topics reach any page holding the web token (phones on the tailnet).
- **Make it now / Use <network> / Shared preferences / Cloud storage** write band.json through `groups.edit`, trusted only from the owner's or an
  admin's computer, as from the panel.
