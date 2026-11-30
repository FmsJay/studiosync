# rt-floormsg: "older than the studio's" for bandmates on the same version (2026-11-30)

On 11-30 all four computers ran 0.67.3, yet every computer's log kept saying "James's / LinuxBox's / James-Laptop's StudioSync is older
than the studio's: their changes wait, unapplied, until they update StudioSync and make them again", and each computer said it about
itself too. A wording and attribution bug, not a hole in the floor: the changes it held were rightly held. Fixed in `lib/sync.lua`. Nothing
here was run in REAPER; the logs were read read-only.

## Cause

The floor rose to 16 at 2026-11-30T04:00:29Z (`_band/floor/16-James.json`; 11 to 15 are there too, 11-28 to 11-29). Each raise leaves every
room full of changes made one or more levels lower **before** that raise, by computers that were at the floor when they made them:

| Room (Smiley Studios) | Held now (lv < 16), by sender: newest |
| --- | --- |
| LV Checks | James lv 11-15 (and no-lv history): 11-30 03:17Z; LinuxBox lv 11-15: 11-30 02:48Z; James-Laptop lv 15: 11-30 02:45Z |
| LK Checks | James lv 15: 11-29 09:43Z; LinuxBox lv 15: 11-29 07:34Z; James-Laptop lv 15: 11-29 08:01Z |
| WC Checks | James lv 15: 11-29 23:20Z; James-Laptop lv 15: 11-29 23:21Z |

Each is held for good (`sync.held_by_floor`: lower `lv`), so it's never marked applied and receive meets it on every pass. Receive logged
"<sender>'s StudioSync is older" the first time it met a held change of each sender, once per sender per **Lua state**. So the line came
back at every Live sync start, every autostart preload, every reload for a new version, and in each tab:

- Mac (`studiosync-2026-11-30.log`): 00:24:48 [script] and 00:24:54 [live WC Checks] James-Laptop, James; then at every start: 00:31, 02:45
  (reload for 0.67.2), 02:51, 04:36 (0.67.3), 04:42 [live LV Checks] James, LinuxBox, James-Laptop.
- LinuxBox (UTC): 02:17:45 "James's ..." and "**LinuxBox's** StudioSync is older" (itself); 04:06:26 below the floor on 0.66.12, level 15
  (true then); 04:06:34 reloaded for 0.67.0, and again "James's", "LinuxBox's"; 06:10:36 (reload for 0.67.1) James, LinuxBox, James-Laptop;
  then at every WC Checks start (06:26, 06:29, 06:31, 06:33, 06:37, 06:39).
- Desktop: 35 lines on 11-30, "James's" (itself) among them in every tab: LK Checks, LV Checks, SS Test Project 112326, autostart.

So the answer to the questions:

- **Old events, not old people.** Every held change behind those lines was made before the floor rose past its level. True about the
  events; wrong about the person. None of the four sent a change below the floor after a raise in these logs (LinuxBox, below at 04:06,
  sent nothing, as designed). The only "really older" one was LiveCheck, the live check's fake sender (Mac 04:59:52, desktop).
- **It repeats**: once per sender per Lua state, so at every start and in every tab, not once a session.
- **Health** (`sync.held_users`, rt-c8): from the code (not seen live), yes. Applied changes aren't read again, so in a new Lua state only
  the held ones of a sender were met. Health then named every bandmate with old held changes ("James-Laptop and LinuxBox's changes are
  held") until a **new** change of theirs at the level arrived. For a bandmate who sends nothing it stayed up indefinitely, because
  re-meeting the held change each pass keeps it fresh. It came back after every REAPER restart (the shared ExtState isn't kept). It never
  named this computer itself.

## The fix (`lib/sync.lua`)

- **`sync.floor_read`** also keeps `raised`: level -> when it was first recorded (the earliest `since` of that level's files).
- **`sync.held_stale(ev)`**: a held change with a level, made before the floor first went above that level. Its maker was at the floor then,
  so it says nothing about them now. It stays held exactly as before. (A change with no `lv`, made since the floor, came from a StudioSync
  with no floor code: never stale.)
- **receive**: a stale held change no longer counts for Health (`held_note` skips it). Who gets which words is decided once the whole pass
  is read, not at the first held change met, so a bandmate who updated mid-session has their newer changes in the same pass:
  - "<who>'s StudioSync is older than the studio's ..." only for a bandmate (never this computer) with a held change made below the floor
    **after** the raise, and whose newest change or status is still below the floor. Unchanged words, once per sender per Lua state.
  - Everything else held is named as changes, in one line: "Older changes by James, LinuxBox and you, made before the studio's StudioSync
    level rose to 16, stay held, unapplied (they can't be mixed with newer ones); what's changed since lands as usual". It's said once per
    sender per Lua state, and again when the floor rises (`sync.floor` clears `floor_held`, as before).
- **The status carries the level** (`write_status`: `lv = sync.LEVEL`, in the file and the direct link's presence message). This is
  `sync.status_updated`: for a bandmate who looks older, their status (file, or the newer live one) is read at most every 10 s. If it says
  the studio's level, they count as updated at the status's time (`held_note(..., false, status.time)`). This covers the next start after a
  real mid-session update, when their level changes have already landed and aren't read again. Statuses from 0.67.3 and before have no
  `lv`. Those fall back to the changes alone.

**The floor's protection is unchanged**: `held_by_floor` / `too_new` aren't touched. Every change made below the level stays held, never
applied, never marked done. The fix changes only what's said and who Health names.

## Tests

`tests/test_0_61_rt_floor.lua` part 10 (appended to the floor's own test, for its two-computer harness; nothing else there changed):

- changes by James, LinuxBox and Bee herself, at the level before, made before the raise: nobody called older; "Older changes by James,
  LinuxBox and you" said, once; still held (not applied, not marked done); Health names nobody.
- Cee, who hadn't got the new floor yet, sends a change below it after the raise: "Cee's StudioSync is older", Health names Cee. Cee then
  updates and sends at the level: it lands, Cee leaves Health, the change made below stays held.
- the next start (a new Lua state, ExtState cleared): Cee's level change is already applied, and Cee's status says the level, so Cee isn't
  called older and her held change is named as a change.
- Cee's status below the level plus a new change below the floor: "older" again, and on Health (the floor still says who's really below).
- Dee updates between two passes (one change below the floor, one at the level, in the same pass): not called older, not on Health.
- a status written here carries `lv`.

Knock-outs run (scratch copies): HEAD's `lib/sync.lua` fails at "nobody is called older ... James's StudioSync is older"; the status check
taken out fails at "Cee's status says the studio's level: not called older on the next start"; `held_stale` off fails at the first assert.

Gates, on a fresh export of HEAD plus this change (`git init`, `git add -A`):

- `python tests/run.py --no-luals`: **fails 0** on two of the three runs of the final code, and on the run before the live-status
  tweak. One run said fails 1. Its name wasn't captured (only the tail was kept), and the next two runs were clean. Most likely a
  load-sensitive timing test, the kind rt-floor's Gates describe.
- `python tools/soak/soak.py --scenario all`: **29 of 29 as they say**. `--quick` and detcheck inside run.py: ok.

## REAPER checks for James

1. After this is deployed and every computer has restarted Live sync once (so their statuses carry `lv`): open LV Checks on any computer.
   The log has no "older than the studio's" line, and one "Older changes by ... and you, made before the studio's StudioSync level rose to
   16 ..." line per Live sync start. Health has no `held ...` row.
2. `live.py run floor -k f4`: the fake LiveCheck sender (lv 10, made now) is still called older, and Health still names it.

## Known limits

- **Clocks**: stale vs fresh compares the change's time (the sender's clock) with the floor file's time (the raiser's clock). A change made
  below the floor in the seconds after a raise, by a computer whose clock runs behind the raiser's, reads as stale. It's still held; only
  the word "older" and the Health row are missed.
- A bandmate who really sent below the floor, updated, and whose status hasn't been rewritten by the new build since will still be called
  older at the next start until their status carries `lv` (a status file is rewritten at least every `presence.FILE_QUIET` s, and on
  every change of what it says).
- The held old changes stay in the rooms and are met on every pass, as before (rt-floor's "held, not dropped"). They go only when the room
  is trimmed.

## Review later (security)

- A status's `lv` is bandmate data, like an event's `lv`: a forged one only stops the word "older" and the Health row for that sender. It
  never lets a held change land (holding goes by the event's own `lv`).
