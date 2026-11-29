# Link, hub, claims and merge checks on real REAPERs (rt-linkchecks, 2026-11-28/29)

Backlog section 2, groups R1 and R2 (2.1-2.3, 2.5-2.9), turned into live check sets for `tools/live/live.py` and run on the real
computers in a scratch song of their own, "LK Checks" (Smiley Studios; the desktop published it). StudioSync 0.66.3, deafened and muted
everywhere. Reports: `tools/live/reports/` (not committed). **Status: part run.** The desktop and LinuxBox runs are done for lkmerge,
lkclaims, lkcolour and lklink. The rest waits for the orchestrator's 0.66.4 release ("release done"). Sets: `tools/live/sets/_lk.py`,
`lkmerge.py`, `lkclaims.py`, `lkcolour.py`, `lklink.py`, `lkhub.py`, `lkjoin.py`, `lkfirst.py`.

## Results (0.66.3, desktop d + LinuxBox x; the bandmate is the laptop when it's in the run, else LinuxBox)

### 2.1 Merge (rt-merge section 8): `lkmerge`, reports `lkmerge-20261129-000950.json`, `-001540.json` (7b)

| Check | Result |
|---|---|
| 1 two notes at once | **pass**: both notes, one take, "... as you did, at the same time: both changes are kept" on both |
| 2 the same note's velocity | **pass**: one velocity on both; the loser's bar "theirs stands where you both changed it"; Use mine brings theirs back everywhere |
| 3 Undo after a merge | **pass**: each computer's Undo takes only its own note (each Undo asks, answered Yes) |
| 4 item move + volume, 5 track rename + fader, 6 two envelope points | **pass** |
| 7 the same setting at once (Open) | **pass**: one place on both, the bar on the loser only |
| 7b set back in Claims (c7eed9d) | **pass**: the set-back is asked for, not sent; Keep puts it back; a mute (untouched setting) goes straight out. The first run's fail was the test's: the item was the desktop's own, made minutes before, and an item the claimer made in the last 10 minutes is all theirs (rt-merge 3b), so the mute was a clash and was put back, quietly within SAID_GAP |
| 7c Driver only | **pass**: "Not sent: only the driver (James) edits in this room ...", never "claim it" |
| 8 delete vs trim | **pass**: gone on both |
| 9 no hold | **pass**: no bar, "James is editing that item ... too" |
| 10 web mute while a bandmate edits | **pass** |

### 2.2 Claims (rt-claims): `lkclaims`, reports `lkclaims-20261129-002413.json`, `-002758.json` (c4)

| Check | Result |
|---|---|
| c1 a REAPER edit held for the ask | **pass**: held (on LinuxBox's B at 8 s and 20 s, nothing on the desktop), put back 31 s later with "didn't answer" |
| c2 web Release | **pass**: the desktop's Session > Who's here shows "LinuxBox wants to edit ... (28 s) Release Keep"; Release sends the edit and the claim goes to LinuxBox |
| c3 web Keep | **pass**: "Not sent: James kept ..." |
| c4 rt-webchecks e5's first run (`ok` with no ask) | **not reproduced**: 4 of 4 tries, each from Open switched to Claims, tracks made on the bandmate, answered `ask: James` and went back in 31 s (laptop repeat pending) |

### 2.3 Colour try (rt-nohold 2, 3; the Mac part skipped): `lkcolour`, reports `lkcolour-20261129-002952.json` and later

| Check | Result |
|---|---|
| k1 a try sends nothing; a move and a rename meanwhile go out with the old colour; Keep | **pass** (the look on the desktop 1.0 s after Keep) |
| k2 Put back | **pass**: colours back, nothing sent, "the look you tried is put back" |
| k3 REAPER stopped mid-try with the file saved | **pass**: emulated without saving the song (a copy of the song's file with the tried tracks and the try's project note, loaded into the tab with the try's memory gone): "a colour look was being tried when REAPER stopped: it's put back (3 things)", the desktop's colours unchanged |
| k3b control (the same copy, no try) | **finding**: loading such a copy re-sends its test tracks and item as new versions (`base 0`, `rev 1`, the band's own content: the desktop merges them, "also changed something ... while you were apart: theirs is in", nothing changes). k3 shows the same 3 sends, so they're the reopen's, not the try's. Possibly the emulation (a new file name, objects from chunks); worth a look by whoever owns rt-reopen. Loading an older file also logs every deleted test track's deletion again (71 lines) |

### 2.5 Signed studio files (rt-linkfirst) and 2.6 linkmove: `lklink`, report `lklink-20261129-003750.json`

| Check | Result |
|---|---|
| 1 keys published, 2 keys learnt | **pass** |
| 3 grant at once, 4 mode at once, 5 the record (LinuxBox's Syncthing paused) | **pass**: Admins only, no grant: put back; granted: out 3.2 s after the grant; revoked: put back; switched to Open: mode.json taken 0.5 s after, edit out; resumed: grants file + .sig arrive, no log errors |
| 8 no "direct link, signed:" errors | **pass** |
| 6 older StudioSync | **left**: no computer on main's version |
| 7 removal | **pending** (James's OK of 11-28: LinuxBox removed and re-invited, Smiley test folder only) |
| linkmove round 6 B (a file over 32 KB) | **pass**: a 71,643-byte session.json taken on LinuxBox 0.5 s after the write, its .linked copy the same size; the old one written back |
| round 6 F (need list off) | **pass** |
| round 3 "the panel" (L3) | **pending**: the first run errored in the test (fixed) |
| round 6 C (L6C, driver.json) | **pending**: needs the laptop |
| round 5 A-C, round 3 events and the delete hole | already checked (rt-r0, rt-r1, rt-r3) |

### 2.8 First copy over the link (rt-joinlink 1-5, 7): `lkfirst`, report `lkfirst-20261129-005004.json`

James's OK of 11-28: a scratch studio "LK Join Test" (a new Syncthing folder on the desktop), LinuxBox the joiner; afterwards the folder
is out of both computers' Syncthing (`cli config folders <id> delete`, from inside REAPER), out of each computer's studio list (ExtState
`bands`, `joining`, `join boots`), the desktop's folder in the Recycle Bin and LinuxBox's in its trash, both back in Smiley Studios.

| Check | Result |
|---|---|
| 1-2 invite, paste: the first copy over the link | **pass**: LinuxBox "the studio's first copy came over the link: 5 files, 'LK First' on its way (6 changes, 3 media files)", "'LK First' is ready to play 0.0 s after the welcome"; the desktop "came in with an invitation: no Let them in needed", "sent LinuxBox the studio and 'LK First' over the link (6 changes, 3 media files)", "the first copy ... went ... in 1.9 s". 19.2 s from the ask (2.9 s in another run): the wait is the ask reaching the desktop's Autostart tick |
| 3 before Syncthing (LinuxBox's paused from right after the folder was added) | **pass**: the studio not waiting, LK First on Projects, band.json in `.boot` only, 3 takes in the room's media; opened, the 3 takes are on their tracks and play (3 s each, files there) |
| 4 Syncthing finishes | **pass**: band.json arrives, no `sync-conflict` files. `.boot` emptying (10 min after band.json, GRACE) not waited for |
| 5 Live sync | **pass**: the desktop's move on LinuxBox 0.6 s later (after Syncthing). With LinuxBox's Syncthing still paused it didn't arrive in 30 s (an earlier run): the doc orders this after step 4, presumably as the desktop learns LinuxBox's computer from its devices file through Syncthing |
| 6 refusals | **left**: the used token from a third computer (laptop pending); the taken-out half is 2.5 step 7's |
| 7 an older extension | **left**: none here |

Test hygiene found on the way (not StudioSync bugs): a joined studio's folder binned while still in the computer's `bands` list was made
again by that computer's own writes (devices file, holds) and the next join went to "<name> 2"; joinboot's "ready to play" is said once per
folder path per Lua (the hook kept it across runs).

### 2.9 Ask to join, links (rt-invite 1-4, round 2 3-4, rt-fix7 3): `lkjoin`, reports `lkjoin-20261129-004159.json`, `-004337.json`

LinuxBox asked, with Live sync in a second scratch song "LK Join" so its page and link reading run while "LK Checks" is closed there.

| Check | Result |
|---|---|
| 1 the ask, the bar | **pass**: the desktop's Home > Ask... > LinuxBox > Ask to join: "asked LinuxBox to join LK Checks"; LinuxBox's Home "James asks you to join LK Checks [Join] [Decline]". Chat's buttons and the phone alert not checked; the panel's row can't be read |
| 2 Decline, twice, Join | **pass**: Decline opens nothing and the desktop's DM gets "can't join right now"; a second ask in the minute "you asked LinuxBox a moment ago: give them a minute"; Join opens LK Checks in a new tab with Live sync 1 s later |
| 3 the handler on LinuxBox (xdg-mime) | **pass**: ticked as Settings does; `xdg-open` a member link: one `reaper` process, "opening 'LK Checks', from the web page (a link)"; two links at once both read ("switched to 'LK Join'", "opening 'LK Checks'"); untick: no default, no .desktop file. The second link was read by the Live sync in LV Checks' tab there (another agent's song), which brought LK Join's tab to the front |
| 4 join.html without the handler | **pass**: "Open LK Checks in your studio"; Open in REAPER: open with Live sync 1 s later |
| 5-7 | **left**: a tailnet computer outside the studio; Windows without the firewall rule |

### Pending (after 0.66.4)

2.7 `lkhub` (h1, h2, h6, s1, s3, f3, h9 hour watch), lklink L3/L6C, lkclaims c4 on the laptop, 2.5 step 7.

**Left, not automatable here:** rt-hubrank 7 and 8 (sound, the Mac), rt-hubsmall 4 and 6 (talkback, mix host), rt-invite 5-7 (a tailnet
computer outside the studio, Windows without the firewall rule), rt-linkmove round 6 A (a side room).

## Commands

```bash
export X_IP=192.168.86.129
python tools/live/live.py song --on d,l,x --song "LK Checks"
python tools/live/live.py run lkmerge  --on d,x --song "LK Checks"
python tools/live/live.py run lkclaims --on d,l --song "LK Checks" -k c4
python tools/live/live.py run lkcolour --on d,x --song "LK Checks"
python tools/live/live.py run lklink   --on d,l,x --song "LK Checks" -k L3 -k L6C
python tools/live/live.py run lkjoin   --on d,x --song "LK Checks"
python tools/live/live.py run lkfirst  --on d,x --song "LK Checks"
python tools/live/live.py run lkhub    --on d,l,x --song "LK Checks"        # -k h9 alone for the hour watch
python tools/live/live.py song --on d,l,x --song "LK Checks" --close
```

## Bugs

None in StudioSync so far; the fails were the sets' own (fixed). The k3b re-send is open (above).

## Security, review later

- `_web.py`'s proxy (rt-webchecks) is reused; lklink reads LinuxBox's Syncthing API key inside the VM only (as `_lv.x_syncthing`).
