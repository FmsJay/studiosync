-- What Live sync and the others share about playing together: where things are in StudioSync's window, what each room mode means, the
-- reload, the placeholders a real take replaces (live MIDI parts: lib/livemidi.lua), and the studio's own live audio switch. SonoBus and
-- ReaNINJAM went with WP11 (docs/rt/rt-wp11.md): the built-in live audio (lib/liveaudio.lua), In time (lib/streams.lua) and Jam
-- (lib/jam.lua) replaced them. An old project may still carry their plug-ins: they're named here so they're kept off and never sent.
local band = require("band")
local live = {}

-- Where things are in StudioSync's window (the web view; the panel's places went with it, WP11), for the messages that send people there:
-- written once, so a move can't leave a dozen directions pointing at the old place. (Round 1 review, 0.59.45)
live.PLACES = {
  sync_off = "StudioSync - Live sync in REAPER's Actions list (or open the project again)",
  health = "Health > Checks",
  setup_all = "Health > Checks > Set up everything I can",
  cant_hear = "Health > Can't hear?",
  calls = "Health > Can't hear? (Discord and other call apps)",
  update = "Health > Updates > Update StudioSync",
  cloud = "Settings > This computer > Cloud copy",
  token_admin = "Settings > Advanced > Tailscale", -- (the owner and admins; everyone else: token_member)
  token_member = "Settings > Advanced > Tailscale",
}
-- Who controls: the modes, and what driving means in each, said one way everywhere (the panel, Take control, Live sync's log, README).
-- (Moved from the panel, whose main chunk is at Lua's 200 locals. The names on disk are older than these: sync.MODES.)
live.MODE_INFO = {
  { "open", "Claims", "Anyone changes anything nobody else has claimed, the tempo map and markers too. What you edit becomes your claim while\n" ..
    "you work on it (it lets go after 10 minutes without an edit, when you leave, or with Release). Editing what someone else has claimed\n" ..
    "asks them: Release gives it to you and your edit goes to everyone; Keep, or no answer in 30 s, puts it back." },
  { "everyone", "Open", "Claims off: anyone changes anything. If two change one thing at once, whoever changed it more wins,\n" ..
    "and the other person gets a Use mine button to put theirs back." },
  { "driver", "Driver only", "Only the driver changes what the studio has. Everyone else's changes are put back (record as usual)." },
  { "admins", "Admins only", "Only the studio's owner and admins change what the studio has, whoever an admin lets edit in this room (a guest or a member:\n" ..
    "Let someone edit here, below), and anyone on what an admin gave them (right-click their name). Other changes are put back." },
}
-- What driving means, by mode: take = what taking control does; away = straight after "X is driving but isn't here"; lost = after "you're no
-- longer driving". In Claims, Open and Admins only the driver only leads play and stop for whoever follows the driver: it was described everywhere
-- as the old Driver + claims, with a yellow "only claimed tracks can change" that was false by default. (Round 1 review, 0.59.45; four modes
-- since rt, sync.MODES)
local LEADS = "play and stop follow you for whoever follows the driver"
live.DRIVING = {
  open = { take = LEADS .. " (everyone already changes what nobody has claimed)",
    away = ": play and stop don't follow anyone until someone takes control. Everyone can still edit.", lost = "you still change what nobody has claimed" },
  everyone = { take = LEADS .. " (everyone already changes anything)",
    away = ": play and stop don't follow anyone until someone takes control. Everyone can still edit.", lost = "you still change anything" },
  driver = { take = "only your changes reach everyone",
    away = ", so nothing can change. Take control to carry on (they can take it back when they return).", lost = "your changes are put back now" },
  admins = { take = LEADS .. " (what changes is still up to the owner and admins)",
    away = ": play and stop don't follow anyone until someone takes control. The owner and admins can still edit.", lost = "what you may change stays as it was" },
}
function live.driving(mode) return live.DRIVING[mode] or live.DRIVING.open end

-- Is any project recording? Nothing reloads then (band.reload says "busy"), and the scripts behind the take do no full passes. (Round 2 review, 0.59.46)
-- (band's one copy: this was a second, the same. False with an older band.lua beside this file, as band.reload doesn't wait then either.
-- Round 3 review, 0.59.48)
function live.recording_anywhere() return band.recording_anywhere ~= nil and band.recording_anywhere() end
-- The song's "local work" mark (band.local_work_key) lists the rooms that have work only here, "|" between them; each Live sync tab adds or
-- takes away only its own room. A mark from before 0.59.48 ("1") counts as the main room's: its tab takes it away when it stops with none (it
-- never cleared, and Delete my copy kept those folders for good. James, Round 4 review, 0.59.49). v: the mark now; on: this room has some.
-- -> the new mark ("" for none), or nil when it stays as it is. Pure. (One mark per song: the main room's tab cleared it over a side room's
-- kept work. Round 3 review, 0.59.48)
function live.mark_room(v, room, on)
  local me, list, had = tostring(room):gsub("|", "/"), {}, false
  for r in tostring(v or ""):gmatch("[^|]+") do
    if r == me or (r == "1" and me == "main") then had = true else list[#list + 1] = r end
  end
  if had == (on == true) then return nil end
  if on then list[#list + 1] = me end
  return table.concat(list, "|")
end
-- At Live sync's Stop: which of the tab's unsent objects (ids: "oid,oid", as in "unsent <proj>") still differ from their known state. An item or
-- a track that's here with a known hash is compared with it; anything else (plug-ins, automation, one gone here or never sent) is kept, as
-- nothing says it went. mirror: lib/mirror.lua; its own unsent flags for these are cleared first (they'd answer yes), so call it with
-- "unsent <proj>" already deleted. -> the ids kept, comma-separated. Cost: one hash per held item or track, at Stop only. (James, Round 4
-- review, 0.59.49)
function live.still_unsent(proj, ids, mirror, media, local_mix)
  local pk, kept = tostring(proj), {}
  for oid in ids:gmatch("[^,]+") do mirror.unsent[pk .. oid] = nil end
  for oid in ids:gmatch("[^,]+") do
    local kind, keep = oid:sub(1, 1), true
    local _, h = mirror.known(proj, oid)
    if (kind == "I" or kind == "T") and (h or "") ~= "" and mirror.find(proj, kind == "I" and "item" or "track", oid) then
      keep = mirror.edited_here(proj, oid, h, nil, media, local_mix)
    end
    if keep then kept[#kept + 1] = oid end
  end
  return table.concat(kept, ",")
end
-- A file name REAPER gives a backup or an autosave: not .rpp, in a Backups folder, "-autosave", or a timestamp tail. Live sync's follow_file
-- never adopts one. Pure. (Round 4 review, 0.59.49)
function live.backup_name(f)
  local low = (tostring(f or ""):gsub("\\", "/"):lower())
  local stem = low:match("([^/]*)%.rpp$")
  return not stem or low:find("/backups/", 1, true) ~= nil or stem:find("-autosave", 1, true) ~= nil
    or stem:find("%d%d%d%d%-%d%d%-%d%d[_ ]%d%d%d%d") ~= nil or stem:find("_%d%d%d%d+$") ~= nil
end
-- A script's reload in place to the code on disk (band.reload_or_say), for the panel and Live sync. While anything records it isn't tried and
-- nothing is said or done: `before` (the hand-over's side effects) runs only when it's tried, `said` is logged only once the new code took over,
-- `undo` runs when it couldn't start. They logged "reloaded" and did the hand-over every 3-5 s through a take, though nothing reloaded.
-- -> true when the new code took over, false (and "busy" while recording). (Round 2 review, 0.59.46)
function live.reload(dir, script, version, suffix, before, said, undo)
  if live.recording_anywhere() then return false, "busy" end
  if before then before() end
  if band.reload_or_say(dir, script, version, suffix) then
    if said then band.log(said) end
    return true
  end
  if undo then undo() end
  return false
end
-- The status a Live sync writes for the others, as one string to tell when it changed: every field, keys sorted (a hand-made list missed the mix
-- and who you produce). Pure. (Round 1 review, 0.59.45; extracted to be tested, Round 2)
function live.status_fingerprint(info) return band.json_encode(info) end


-- An old project's live-link plug-in (a name, or a chunk's line): this machine's own, never sent, never doubled in another tab, taken off
-- when the project opens (live.all_off). StudioSync no longer adds either (WP11). Pure.
local OLD_LINKS = { "SonoBus", "ReaNINJAM" }
function live.is_live_fx(name)
  for _, n in ipairs(OLD_LINKS) do if tostring(name):find(n, 1, true) then return true end end
  return false
end
live.TRACK_SUFFIX = " (live)"

-- Armed to record (the talk track is armed while you talk, and never records: not counted). Pure but for reading the track.
function live.armed(tr)
  local tag = select(2, reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:band_local", "", false))
  return reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") == 1 and tag ~= "talk" and tag ~= "talkback"
end

-- A project just opened: an old project's SonoBus or ReaNINJAM (from before WP11) is taken out, and the flags they left go, with the bars
-- behind back as they were. Only what differs is written. -> true when it took a plug-in out.
function live.all_off(proj)
  local px = function(k) return select(2, reaper.GetProjExtState(proj, band.SECTION, k)) end
  local set = function(k, v) if px(k) ~= v then reaper.SetProjExtState(proj, band.SECTION, k, v) end end
  local took = false
  for t = -1, reaper.CountTracks(proj) - 1 do
    local tr = t < 0 and reaper.GetMasterTrack(proj) or reaper.GetTrack(proj, t)
    local helper = t < 0 or band.track_ext(tr, "band_local") ~= "" or select(2, reaper.GetTrackName(tr)) == "StudioSync Real time"
    if helper then -- (StudioSync's own: the master's, the Real time track's; one on a track of someone's own stays)
      for i = reaper.TrackFX_GetCount(tr) - 1, 0, -1 do
        if live.is_live_fx(select(2, reaper.TrackFX_GetFXName(tr, i))) then reaper.TrackFX_Delete(tr, i); took = true end
      end
    end
  end
  local was = px("side before timesync")
  if was ~= "" then set("side", was == "none" and "" or was); set("side before timesync", "")
  elseif px("rt") == "1" or (px("rt") == "" and px("side") == "0") then set("side", "") end -- (Real time's 0 bars; before 0.59.8 too)
  if px("rt") == "1" then set("rt", "0") end
  set("call", ""); set("rt talk only", ""); set("hear their time", "")
  return took
end

-- The studio's own live audio runs here: on for the studio, and this extension has it (Their time needs it; In time doesn't).
function live.builtin_audio(root)
  local la = require("liveaudio")
  return root ~= nil and la.enabled(root) and la.available()
end

local function secs(stamp) -- "20261027-054500Z" -> seconds (only differences are used)
  local y, mo, d, h, mi, s = (stamp or ""):match("^(%d%d%d%d)(%d%d)(%d%d)%-(%d%d)(%d%d)(%d%d)Z$")
  return y and os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h), min = tonumber(mi), sec = tonumber(s) })
end

-- Whether take `id` (from <user>-YYYYMMDD-HHMMSSZ-n, stamped when it was sent) replaces a placeholder of `user`.
-- With `heard` (when that clip arrived here) and the take's length: the take must have been recording when the
-- clip was heard, i.e. the clip arrived within the take's length (+ slack for pre-roll and the send delay) before
-- it was sent. Without `heard` (Live sync wasn't watching then): any take of theirs sent after the session began
-- at `since`. Pure.
function live.replaces(id, user, since, heard, take_len)
  local who, stamp = (id or ""):match("^(.-)%-(%d+%-%d+Z)")
  -- (letters and digits only: ids carry the name as sync.id_user writes it, "JAMES_LAPTOP" for "James-Laptop", and the dash never matched,
  -- so a live MIDI part of hers stayed "take on its way" by its take. Laptop UR22 MIDI test, rt)
  local function key(s) return (tostring(s or ""):lower():gsub("[^%w]", "")) end
  if not who or key(who) ~= key(user) then return false end
  local t, h = secs(stamp), secs(heard)
  if t and h then return h <= t + 5 and h >= t - (take_len or 0) - 30 end
  return since ~= "" and stamp >= since
end

-- Remove placeholders that a real take now covers: the same person's take, overlapping in song position, that was
-- being recorded when the clip was heard (live.replaces).
-- A mirror sync item's oid ("I-JAMES-20261120024310-32070": who made it, and when, UTC) as a take id live.replaces reads
-- ("JAMES-20261120-024310Z"), or nil. Pure.
function live.oid_take_id(oid)
  local who, d = tostring(oid or ""):match("^I%-(.+)%-(%d%d%d%d%d%d%d%d%d%d%d%d%d%d)%-%d+$")
  return who and (who .. "-" .. d:sub(1, 8) .. "-" .. d:sub(9) .. "Z") or nil
end

-- The track a live MIDI part shows ("midi:<since>:<track>", a second track of the same name "<track> (<n>)", lib/livemidi.lua), or nil. Pure.
function live.part_track(band_live)
  local name = tostring(band_live or ""):match("^midi:[^:]*:(.+)$")
  return name and (name:gsub(" %(%d+%)$", "")) or nil
end

function live.retire(proj)
  local takes = {}
  for i = 0, reaper.CountMediaItems(proj) - 1 do
    local it = reaper.GetMediaItem(proj, i)
    local tk = reaper.GetActiveTake(it)
    -- (or a mirror sync item's oid: those carry no take id, so live MIDI parts never went: "XT Midi K (recorded, take on its way)" stayed
    -- beside its real take. Desktop + laptop, rt)
    local id = tk and (band.take_id(tk) or live.oid_take_id(band.item_ext(it, "band_oid")))
    if id then
      local p, l = reaper.GetMediaItemInfo_Value(it, "D_POSITION"), reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
      takes[#takes + 1] = { id, p, p + l, l, select(2, reaper.GetTrackName(reaper.GetMediaItem_Track(it))) }
    end
  end
  local n = 0
  for i = reaper.CountMediaItems(proj) - 1, 0, -1 do
    local it = reaper.GetMediaItem(proj, i)
    if band.item_ext(it, "band_live") ~= "" then
      local tr = reaper.GetMediaItem_Track(it)
      local user = select(2, reaper.GetTrackName(tr)):gsub(" %(live%)$", "")
      local since, heard = band.item_ext(it, "band_live_since"), band.item_ext(it, "band_live_heard")
      local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
      local e = p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
      local part = live.part_track(band.item_ext(it, "band_live")) -- (a MIDI part goes only with its own track's take, not a bandmate's other track)
      for _, t in ipairs(takes) do
        if t[2] < e and t[3] > p and (not part or t[5] == part) and live.replaces(t[1], user, since, heard, t[4]) then
          reaper.DeleteTrackMediaItem(tr, it)
          n = n + 1
          break
        end
      end
    end
  end
  return n
end

return live
