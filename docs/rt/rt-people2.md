# rt-people2: onboarding and Studio > People in the web view (WP3, 2026-11-29)

WP3 of `docs/rt/rt-parity.md`. The panel's Studios page and its invite windows now have a web form. The panel keeps working until WP11
removes it. (`docs/rt/rt-people.md` is the earlier, unrelated rt-people work: unread counts, join asks, a person's computers.)

## What it shows

**Studio > People** (new `lib/webui/people.js`, a sub of the Studio tab; this computer's page only):

- **Invite a collaborator**: a collaborator or a guest; for a guest, when their time ends (the panel's choices, or a day typed as
  YYYY-MM-DD) and which projects they see (every one, or only those ticked); who it's for (New / Has StudioSync / Not sure). Make the
  invitation shows the message with Copy. It is also put on this computer's clipboard, as the panel's window does. Changing who it's for
  afterwards puts the same invitation again, with no new token (the panel's radio buttons).
- **Invitation links** (owner and admins, where the link can hear the ask): Make an invite link (member) / (guest), shown with Copy.
- **Invitations**: open ones and those used lately, with **Revoke** on the open ones (owner and admins).
- **Guests**: each guest and when their time ends, with **End now** (owner and admins; asks first).

**Studio > Your studios** (`lib/webui/home.js`), on this computer's page only:

- **Invite people** (opens Studio > People), **Rename** (owner and admins; asks the name), **Leave**, or **Close** for the owner (asks the
  panel's question first).
- **Closed or left**: each one with **Delete my copy** (asks first; greyed with the reason while it can't be deleted) and **Keep it, hide this**.
- **Getting started**: the panel's checklist, each step ticking itself, with **Hide this**.
- **Start a studio** has the panel's **Keep a copy on <drive>** box. **Paste a join code** shows **Also sign this computer in to their
  Tailscale network as a guest** when the message holds a Tailscale guest key (the panel's "Sign in?" box). Before, the web said to use the
  panel for that.

| Page action (`{ topic = "home", lobby = {...} }`) | Goes through |
|---|---|
| `invite = { kind = "member", who, id, pad }` | `tools.invite_token` (new: the token half of `tools.show_invite`) → `joins.make_for`; `services.invite_text` |
| `invite = { kind = "guest", days \| date, songs, who, id, pad }` | `tools.guest_invite` (new: the guest window's "Copy the invitation" body) → `removal.add_invite`, `services.guest_invite` (new: `copy_guest_invite` without the window) or the plain text, `tools.invite_token` |
| `invite = { again = true, who, id, pad }` | `services.invite_text` with the last invitation's parts (10 minutes) |
| `link = { role, id, pad }` | `invite.make_code` |
| `revoke = id` | `joins.revoke` (open, unused ones only; owner and admins) |
| `guest_end = device, sure` | `tools.guest_end` (new: the panel's End now loop) |
| `rename = { studio, name }` | `groups.rename` |
| `leave = studio, sure` | `groups.step_out` (new: the panel's Leave / Close after its question) |
| `delete = key, sure` / `keep = key` | `groups.copy_deletable` (new: the panel's greyed button's reasons) then `localcopy.delete_group` / `groups.forget_old` |
| `checklist = "hide"` | ExtState `checklist` = off, as the panel's Hide this |
| `start = name, drive` | ExtState `drive make` / `drive_root` as the panel's box, then `services.new_band` |
| `join = text, tailscale` | `services.join_band`, then `services.tailscale_join` when ticked |

**New model functions.** Wherever the logic lived only inside ImGui code, it is now a model function, and the panel calls it too:

- `groups.step_out`, `groups.copy_deletable` (panel: `page_groups` Leave / Close and Delete my copy).
- `weblobby.checklist_steps`, `weblobby.checklist` (panel: `page_groups.checklist`; `pg.checklist_steps` stays as an alias).
- `tools.invite_token`, `tools.guest_invite`, `tools.guests`, `tools.guest_end` (panel: `show_invite`, the guest window's Copy, the guests
  list and End now).
- `services.guest_invite` (panel: `services.copy_guest_invite` is now a wrapper over it).
- `joins.revoke` now clears its own 5-second list cache, so a revoked invitation leaves the list at once.

**The lobby topic** gains `people` (studio, may, my_id, links, guests, invites, guest_for, songs), `old` (closed or left, keyed by a hash of
the folder, never the path), `checklist`, `drive`, and `box` (below). It is built while a page wants Home. Studio > People sends `want`
every 10 s while it is shown, so it works through Live sync or, with no studio project in front, through Autostart (`webroute` → `webhome`).

## Security

- **This computer's page only.** Every action above except `use` is refused unless the page is on this computer
  (`StudioSync_WebUIPollHere`), before any model call (`weblobby.act`'s `LOCAL_ONLY`). A remote page doesn't get Studio > People (its
  tabs say it isn't there) and gets none of the buttons.
- **No join code on a shared topic.** An invitation carries the studio's Syncthing id, a signed token and possibly a Tailscale guest key. An
  invite link carries a one-use code. The extension has no reply channel to one page, so:
  - The asking page sends a fresh 6,000-byte one-time pad (`crypto.getRandomValues`, hex) with its action. That is a POST to 127.0.0.1,
    which no other device reads.
  - The server puts the text on the lobby topic only XORed with that pad (`box = { id, box, what, at }`), for 120 s.
  - The page opens it with its pad and forgets the pad.
  - A remote device reading `/api/state` sees only the boxed bytes. A pad shorter than the text, or one that isn't hex, gets nothing.
- **Not in the log either.** The words logged never hold the text. The log goes to Health > Log, which remote pages read. `band.copy`
  logs only "copied to the clipboard".
- **Existing checks kept:**
  - Revoke and End now are for the owner and admins.
  - Rename uses `groups.rename`'s own check.
  - Close uses `groups.close`'s owner check, and Leave uses `groups.leave`'s.
  - Making a signed invitation or link still needs `joins.can_make` (owner or admin, the link, Tailscale).
  - A guest's projects must be this studio's.
  - Leave, Delete my copy and End now need `sure`: the page asks the panel's question first.
  - Delete my copy keeps the panel's rules: not the studio this computer is set to, not while Syncthing lets it go.
  - Size limits are unchanged: the name is cut to 200 bytes, the join text to 8,000, the pad to 6,000 bytes, and ids to 40 word
    characters.

## Shared files, small edits

- `lib/webui/index.html`: one `<script>` (people.js).
- `lib/webui/tabs.js`: one line. Studio's overview is registered by name, not "if Studio has no subs yet". People registers first, which
  had hidden the overview.
- `lib/page_groups.lua` (panel): Leave / Close, Delete my copy and the checklist call the new functions.
- `lib/tools.lua`, `lib/services.lua`, `lib/groups.lua`, `lib/joins.lua`: the model functions above.
- `lib/webui/home.css`: rules for the new parts.
- `tests/test_0_60_rt_sonox.lua`: one assert reads the guest window's body where it is now (`tools.guest_invite`).
- Not touched: `lib/webui.lua` (actions go through the existing `home` topic) and the `StudioSync - Panel.lua` file.

## Tests

- `tests/test_0_60_rt_people2.lua`. I named it `people2` because `test_0_60_rt_people.lua` already exists. It covers:
  - the real `groups.step_out` (member leaves, owner closes, a refusal said) and `groups.copy_deletable` (each reason);
  - the box (round trip, short, bad or oversized pad);
  - from another device, every new action is refused with nothing called, copied or written, and no box;
  - each action through its model call (spied), with its checks: used invitations, a member's revoke and End now, `sure`, unknown studios,
    a guest's end and projects;
  - the invitation, the guest key and the invite link appear in no lobby topic and no log line, and the page's pad opens them;
  - the box goes after 120 s;
  - Start's drive box, Join's Tailscale tick;
  - the same through Autostart's route (`webroute`), refused remotely.
- `tests/rt_people_browser.mjs` (stand-in server, headless Chromium, no media devices): 48 checks.
  - Studio > People: wants Home; invitations, guests and links; Make the invitation sends a 12,000-hex pad, and the text shows only from
    the box with its id; again with a new pad; a guest's week or day and ticked projects; an invite link from its box; Revoke; End now
    asks first; a member sees no Revoke, End now or links.
  - The Studio tab: Getting started and Hide this; Rename; Close / Leave ask first; Invite people; closed or left with greyed Delete and
    its reason, Delete asks, Keep; Start's drive box; Join's Tailscale tick.
  - Another device: no People sub and none of the buttons.
- `python tests/run.py --no-luals`: my test passes. The run ends `fails 3` from rt-play's uncommitted WP4 work in the shared worktree:
  `test_0_60_rt_follow`, `follow2` and `nohold` fail on rt-play's `lib/webpages.lua` and `lib/webcall.lua` edits. None of them load a
  file of mine. Re-run once rt-play commits.
- I re-ran the `rt_ui1`, `rt_ui2` and `rt_notes` browser tests: they pass. Both `rt_ui1` and `rt_ui2` had failed before the `tabs.js` line.

## Live check (James)

```bash
python tools/live/live.py run lkinvite --on d,x
```

`tools/live/sets/lkinvite.py`, one scenario, in a scratch studio "LK Invite Test" made as lkfirst's is (a new Syncthing folder on the
desktop, the OK of 11-28). LinuxBox's page is answered by Live sync in "LK Join" (lkjoin's `ensure_join`: its Autostart is off).

| Key | Checks |
|---|---|
| k1 step 1 | The desktop's page, Studio > People: Make the invitation (collaborator, Has StudioSync) shows a signed invitation. The desktop's own `/api/state` holds no `studiosync-invite:`, `studiosync-join:`, `tskey-auth-` or `&c=`. The desktop's log has no invitation text. |
| k1 step 2 | LinuxBox's page, Studio > Paste a join code: Join says "joined". With LinuxBox's joins ticked (as Autostart would), the desktop lets it in by the invitation within 90 s, and its People page shows the invitation "used by LinuxBox". |
| k1 step 3 | An invite link (member) from the page is a code link, absent from `/api/state`, with its invitation listed open. Revoke from the page removes it from the list and its record from the studio. |
| k1 step 4 | LinuxBox is taken out of the scratch studio (`removal.remove`, as Who's here's Remove, once its devices file reached the desktop). Then the cleanups run: both tabs closed, the folder out of both computers' Syncthing, the folders to the bin and trash, each computer back in Smiley Studios. |

The set never prints the invitation, the link or a code: only their length and whether they hold the expected line.

## Untested / left

- **No live run yet.** Everything above is offline or uses a stand-in server.
- **Not built (named, not asked for in WP3):** the guests list's Projects and Longer, the "nobody online for N days" note on a studio card,
  the panel's Show folder names, and SonoBus's guest invitation (WP9 drops it).
- A guest invitation with a Tailscale token still asks its policy questions in REAPER's own boxes (`reaper.MB`), now inside Live sync's or
  Autostart's tick when started from the page, as WP1 did for Undo's ask. The page waits until they are answered.
- Rename asks the name with the browser's `prompt()` and Leave / Delete / End now with `confirm()`. These work in WebView2 and browsers;
  WebKitGTK on Linux was not checked.
- An invitation shown on the page stays there until the page reloads. The box on the topic goes after 120 s.

## Review later (security)

- The one-time pad is only as good as the page's `crypto.getRandomValues` and the loopback POST. The server doesn't refuse a pad it has seen
  before; only the page's own code makes pads, a fresh one per ask. A local program that can POST to 127.0.0.1 with `X-StudioSync` can ask
  for an invitation, as it could press the panel's button.
- The guest list on the lobby topic carries each guest's Syncthing device id (End now needs it). These ids are already in the studio's
  shared devices files.
- `again` re-texts the last invitation for 10 minutes. Its token sits in Live sync's or Autostart's memory, never on disk beyond what
  `joins.make` already writes.
