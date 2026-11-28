-- rt-converge (docs/rt/rt-converge.md): the sync core converging under concurrent edits, the soak's bugs (docs/rt/rt-soak.md). Lua 5.4, from
-- the repo root. Each part fails with its fix taken out (checked against a copy of lib/ without it).
--  1. A version lands on its beat whatever map is in place (the soak's bugs 1, 5 and 7). Since rt-sync2f an item's and automation's times
--     travel in beats (lib/beats.lua): put in place on another map a version lands on its beat (mirror.apply), versions made under different
--     maps merge as they are, a version from before that names its map (`tm`) is read into beats by it (mirror.legacy_beats), and what REAPER
--     moves for a map reads the same, so a hand edit after a bandmate's map is simply an edit.
--  2. A received change is judged by the claims as they stood when it was made (sync.authority's `at`): bug 3. (Since rt-sync2h that judgement
--     only decides the claimer's "didn't ask" word: every readable change lands.)
--  3. A track change moves its track only when its place is what it changes (mirror.receive): bug 6.
--  4. A track that comes back brings its items back on every computer (mirror.apply's note, mirror.heal): bug 4.
--  5. Two holders of one track, by its old name and its new, don't answer each other's rename for ever (sync.receive): bug 2.
--  6. An item's deletion lands though the item had moved off its deleted track here (mirror.receive).
--  7. What was refused doesn't stay on this computer alone, asked about every 90 s (W.put_back).
--  8. Undo then Redo brings the song back (mirror.revert, lib/undo.lua): bug 9 and the soak's undo probe.
--  9. The studio's track order is the order everyone landed: new tracks as they were made, and every move reaches the order list
--     (mirror.wanted_order, mirror.order_after_band, W.send).
-- 10. An edit beaten by a deletion stays beaten when the deletion is taken back, in whatever order they arrive (the judge's step 3).
-- 11. Undo and Redo of an act with a marker or tempo change go by the timeline's own order (sync.undo_timeline).
-- 12. No choice follows Lua's table order: heal and Undo work through their objects in one order (mirror.heal, mirror.revert): bug 8.
-- 13. A plug-in knob turned here that no look has seen holds the band's chain back (mirror.receive): rt-r2's P1-4 and P1-1.
-- 14. REAPER's own Undo of a track deletion brings the track back for everyone (mirror.watch, settle_ids): rt-r2's P1-6.
-- 15. (a pin) which plug-in changes ask the bandmate who holds the track while they edit: rt-r2's P1-5.
-- 16. A track's lanes that only read differently here, with no edit behind the look, don't go out (W.one): LinuxBox2's lane names.
-- 17. A merge isn't built while a version it rests on is still on its way (mirror.event_file; the judge says incomplete).
-- 18. An item moved onto a track a bandmate deleted that moment goes with the track on every computer (mirror.receive).
-- 19. Deleting an item goes out though a grey stand-in still carries its id here (mirror.local_copy_is_it, W.gone).
-- 20. A deletion of yours waiting for a claimer's answer doesn't hold the item's later versions back once the band has deleted it (mirror.receive).
-- 21. An item's version on a track deleted since stands though the item's earlier versions land after it (mirror.receive).
-- 22. Undo of a marker change made before a bandmate's tempo change compares the markers on the map in place (sync.undo_timeline).
-- 23. Undo of a timeline change goes back to the version it was made on, not the one before it by order (sync.post's built_on).
-- 24. A note the claimer moved is still theirs after your own change to it: a second move of it asks (mirror.clashes): rt-r3's P1-8, part two.
-- 25. A change sent past an auto-claim whose claimer the link can't reach says so, and lands at once elsewhere too (`unasked`): rt-r3. And
--     since rt-sync2h, so does one past a lasting claim.
-- 26. A track you deleted lets go of your auto-claim on it (lib/claimask.lua), and an edit held for the deleter's answer goes with the track: rt-r3.
-- 27. A deleted track comes back where it sat when it was deleted (its rank; `was_after` until rt-sync2i).
-- 28. An item's older versions don't wait for ever where its newest sits on a track deleted since (mirror.receive).
-- 29. Heal doesn't go over a version held here that it couldn't read and the settled one doesn't build on (mirror.heal).
-- 30. An item put in place anew (a put-back, a restore) keeps its id when it's copied before the next look (mirror.apply notes its GUID).
-- 31. A track's part changed just as the track was deleted comes back as it was changed when the track does (mirror.receive's record).
-- (rt-fix9, from the fifth REAPER re-check, rt-r4)
-- 32. A track's settings changed here and not sent yet stand through a bandmate's change to that track (mirror.receive): rt-r4's bug A, rt-r5.
-- 33. A tempo change made after a bandmate's claims nothing (rt-r4's bug B): it sends nothing, its moves reading the same in beats (rt-sync2f).
-- 34. A merge with a side that's only the tempo map's move (history from before rt-sync2f, `retimed`) takes the other side's (mirror.event_file),
--     and says nothing of it.
-- 35. An auto-claim on a name no track has lets go at once (sync.drop_gone_claims).
-- 36. StudioSync's Undo asks without a modal box (lib/undo.lua, claimask.tick, claimask.bar). And 22: the Undo's words for a marker change.
-- 37. A change of another setting than a bandmate's live preview shows goes out at once (W.past_preview): rt-r6's G.
-- 38. An item kept as new work when its track went is taken by its deleter's own deletion of it (mirror.kept_new): rt-r6's H.
-- 39. Nothing is refused on receive (rt-sync2h): a change past a claim, or a non-driver's timeline in Driver only, lands at once; the claimer
--     is told their StudioSync didn't ask (or couldn't reach them), once a minute per person and thing (sync.receive's past_mine).
package.path = "lib/?.lua;tests/fixtures/?.lua;" .. package.path
local T = 1800000000
local real_time, real_date = os.time, os.date
os.time = function(t) if t then return real_time(t) end return T end
os.date = function(fmt, t) return real_date(fmt, t or T) end
local E = require("editreaper")
local F0 = E.new("C:/A/Song.rpp")
reaper = F0.reaper
local band = require("band")
local files, logged = {}, {}
band.read_json = function(path) local v = files[path]; if type(v) == "table" then return band.json_decode(band.json_encode(v)) end end
band.write_json = function(path, v) files[path] = band.json_decode(band.json_encode(v)); return true end
band.log = function(s) logged[#logged + 1] = s end
local function list(dir) local out = {}; for p in pairs(files) do local f = p:match("^" .. dir:gsub("%p", "%%%0") .. "/([^/]+%.json)$"); if f then out[#out + 1] = f end end; table.sort(out); return out end
band.files, band.listing = list, function(dir) return list(dir) end
package.loaded.trust = { claim_ok = function() return true end }
local mirror = require("mirror")
local sync = require("sync")
require("prints").choose = function() end
local function iso(t) return os.date("!%Y-%m-%dT%H:%M:%SZ", t) end
local function near(a, b) return math.abs(a - b) < 1e-9 end
local function num(state, key) return tonumber(state:match("\n%s*" .. key .. " ([%d%.%-e]+)")) end
local function midi(pos, len, notes)
  return table.concat({ "<ITEM", "POSITION " .. pos, "SNAPOFFS 0", "LENGTH " .. len, "LOOP 0", "FADEIN 1 0 0 1 0 0 0", "FADEOUT 1 0 0 1 0 0 0", 'NAME "K"',
    "SOFFS 0", "PLAYRATE 1 1 0 -1 0 0.0025", "<SOURCE MIDI", "HASDATA 1 960 QN", notes or "E 0 90 3c 60\nE 480 80 3c 00", "E 960 b0 7b 00", ">", ">" }, "\n") .. "\n"
end
local M120 = { { time = 0, bpm = 120, num = 4, denom = 4, linear = false } }
local M106 = { { time = 0, bpm = 106, num = 4, denom = 4, linear = false } }

-- ---- 1a. pure: a version from before times went in beats, read into them by its map; what counts as a map --------------------------------
local beats = require("beats")
do
  local ev = mirror.legacy_beats({ obj = "item", state = midi(8, 4), tm = M120, tb = 1 })
  local st = beats.seconds_on("item", ev.state, M106)
  assert(beats.mark(ev.state) == 1 and near(num(st, "POSITION"), 8 * 120 / 106) and near(num(st, "LENGTH"), 4 * 120 / 106), "made at 120, placed at 106: the same beats")
  assert(near(num(beats.seconds_on("item", ev.state, M120), "POSITION"), 8), "on its own map: its seconds")
  assert(mirror.legacy_beats({ obj = "item", state = midi(8, 4) }).state == midi(8, 4), "a version from before maps were named: its seconds stand")
  assert(mirror.legacy_beats({ obj = "item", state = midi(8, 4), tm = M120, tb = 0 }).state == midi(8, 4), "the time timebase: its seconds stand")
  for _, bad in ipairs({ "x", {}, { "x" }, { { time = "0", bpm = 120 } }, { { time = 0, bpm = 0 } }, { { time = 0 } }, { { time = -1, bpm = 120 } } }) do
    assert(not beats.map_ok(bad) and mirror.legacy_beats({ obj = "item", state = midi(8, 4), tm = bad }).state == midi(8, 4), "not a map: taken as it is, never an error")
  end
  local long = {}
  for i = 1, 100 do long[i] = { time = i - 1, bpm = 120 } end
  assert(beats.map_ok(long), "a long map is a map (MAP_MAX's 64 went with rt-sync2f: nothing carries a map now)")
  local env = mirror.legacy_beats({ obj = "env", state = "<VOLENV2\nPT 0 1 0\nPT 8 0.5 0\n>", tm = M120, tb = 1 })
  assert(near(tonumber(beats.seconds_on("env", env.state, M106):match("PT (%S+) 0.5")), 8 * 120 / 106), "automation's points the same way")
  print("rt-converge 1a: a version from before onto another map (pure)")
end

-- ---- 1b. mirror.apply puts a version on the map in place; REAPER's move for a map is no change ---------------------------------------------
local R = "R/Song/rooms/main"
do
  local F = F0
  local tr = F.add_track("Keys")
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:band_oid", "T-A-1", true)
  -- (a version made at 120: its place and length in beats, 16 and 8 quarter notes)
  local ev = { type = "obj", obj = "item", oid = "I-A-1", track = "T-A-1", name = "Keys", rev = 1, id = "A-20270115-080000Z-00001-0001", user = "A",
    time = iso(T), state = beats.item(midi(8, 4), 1, function(t) return t * 2 end) }
  assert(ev.state:find("\nPOSITION 16.000000\n", 1, true) and ev.state:find("\nLENGTH 8.000000\n", 1, true), "in beats as it travels")
  -- the map changes here before the version lands (it was made just before the map reached its maker)
  reaper.SetTempoTimeSigMarker(F.proj, 0, 0, -1, -1, 106, 4, 4, false)
  local ok, h = mirror.apply(F.proj, ev, R .. "/media", false)
  assert(ok, "applied")
  local it = F.all_items()[1]
  assert(near(num(it.text, "POSITION"), 8 * 120 / 106) and near(num(it.text, "LENGTH"), 4 * 120 / 106),
    "a version made under the old map lands on its beat under the new one (was: at its old seconds, for good)")
  local media = R .. "/media"
  local read = mirror.item_state(it, media)
  assert(read:find("\nPOSITION 16.000000\n", 1, true) and read:find("\nLENGTH 8.000000\n", 1, true) and h == mirror.item_hash("T-A-1", read), "and reads back as it was sent")
  mirror.remember(F.proj, "I-A-1", 1, h, ev.id, mirror.order_of(ev))
  files[R .. "/events/" .. ev.id .. ".json"] = ev
  -- the same version put back (W.put_back applies the last event): still on its beat
  ok = mirror.apply(F.proj, ev, R .. "/media", false)
  assert(ok and near(num(F.all_items()[1].text, "POSITION"), 8 * 120 / 106), "a put-back of that version lands on today's map too (bug 5)")
  -- another map lands: REAPER moves the item, and what travels doesn't change, so a look finds nothing to send
  reaper.SetTempoTimeSigMarker(F.proj, 0, 0, -1, -1, 90, 4, 4, false)
  assert(math.abs(num(F.all_items()[1].text, "POSITION") - 8 * 120 / 90) < 1e-9 and mirror.item_state(F.all_items()[1], media) == read, "REAPER's move for the map: the same in beats, nobody's edit")
  -- moved by hand after it: an edit (bug 1)
  F.all_items()[1].text = F.all_items()[1].text:gsub("POSITION [^\n]+", "POSITION 15.98")
  assert(mirror.item_state(F.all_items()[1], media) ~= read, "moved by hand after a bandmate's map: an edit, not the map's move (bug 1)")
  reaper.SetTempoTimeSigMarker(F.proj, 0, 0, -1, -1, 106, 4, 4, false)
  print("rt-converge 1b: a version lands on its beat under the map in place; a hand edit after a map is an edit")
end

-- ---- 1c. versions made under different maps merge on one footing -----------------------------------------------------------------------------
do
  local hlc = math.floor(T * 1000)
  local function put(id, user, state, base, tm, n)
    local ev = { type = "obj", obj = "item", oid = "I-M", id = id, user = user, state = state, base_ev = base, rev = n, hlc = hlc + n, time = iso(T), tm = tm, tb = 1 }
    files[R .. "/events/" .. id .. ".json"] = ev
    return ev
  end
  -- (history from before rt-sync2f: versions in seconds, each naming its map)
  local base = put("A-20270115-080001Z-00001-0001", "A", midi(8, 4), nil, M120, 1)
  -- Cee set the tempo to 106: REAPER moved the item there, and it went out as only that
  local w = put("Cee-20270115-080003Z-00001-0002", "Cee", midi(string.format("%.14g", 8 * 120 / 106), string.format("%.14g", 4 * 120 / 106)), base.id, M106, 3)
  -- Bee, who hadn't the map yet, moved the item to 20 s
  local l = put("Bee-20270115-080002Z-00001-0003", "Bee", midi(20, 4), base.id, M120, 2)
  local m = mirror.event_file(R, mirror.merge_id(w.id, l.id))
  local on106 = m and beats.seconds_on("item", m.state, M106)
  assert(m and beats.mark(m.state) == 1 and near(num(on106, "POSITION"), 20 * 120 / 106) and near(num(on106, "LENGTH"), 4 * 120 / 106),
    "Bee's move stands, on its beat under the new map (was: lost to the map's own move, read as Cee's edit): " .. tostring(on106 and num(on106, "POSITION")))
  assert(#(m.clashed or {}) == 0, "and nobody 'changed the same thing'")
  -- the other way round: the hand edit wins the order, the map's move is the loser: the same version
  local m2 = mirror.event_file(R, mirror.merge_id(l.id, w.id))
  assert(m2 and m2.state == m.state and #(m2.clashed or {}) == 0, "the move alone, the same in beats whichever won")
  print("rt-converge 1c: versions made under different tempo maps merge on one footing")
end

-- ---- 2. a change is judged by the claims as they stood when it was made -----------------------------------------------------------------------
do
  local cfg = { root = "R", user = "Dee" }
  files["R/Song/rooms/main/mode.json"] = { mode = "open", by = "James" }
  files[R .. "/claims/Cee.json"] = { user = "Cee", time = iso(T), tracks = { "Bass" }, since = { ["tracks:bass"] = iso(T) },
    times = { { from = 10, to = 20, at = iso(T) } } }
  local can, who = sync.authority(cfg, "Song", "main", { host = "James", markers = {} })
  assert(who.mode == "open" and who.is_claimed("Bass"), "Claims mode; Cee holds Bass now")
  assert(can("James", "Bass") == false, "today, Bass isn't James's to change")
  assert(can("James", "Bass", nil, nil, nil, iso(T - 3600)) == true, "but his change from an hour before Cee's claim is judged by the claims then: allowed")
  assert(can("James", "Bass", nil, nil, nil, iso(T + 5)) == false, "one made after the claim: refused, as before")
  assert(can("James", "Bass", nil, nil, nil, iso(T)) == true, "one made in the claim's own second: the claim hadn't reached its maker, so it doesn't hold it back a minute (rt-r2's 61 s)")
  assert(can("James", "Keys", 12, nil, nil, iso(T - 5)) == true and can("James", "Keys", 12, nil, nil, iso(T + 5)) == false, "a claimed stretch of time the same way")
  assert(who.is_claimed("Bass", nil, iso(T - 1)) == nil and who.owner_of("Bass", nil, nil, iso(T + 1)) == "Cee", "is_claimed and owner_of take the time too")
  sync.room_mode = "open"
  local ev = { type = "obj", obj = "track", oid = "T-JAMES-1", user = "James", name = "Bass", time = iso(T - 3600), state = { name = "Bass" } }
  assert(sync.obj_allowed(ev, can) == true, "sync.receive's judgement of a change (obj_allowed) goes by its own time")
  ev.time = iso(T + 5)
  assert(sync.obj_allowed(ev, can) == false, "and one made under the claim is past it (since rt-sync2h, only the claimer's \"didn't ask\" word)")
  print("rt-converge 2: a received change is judged by the claims of its own time")
end

-- ---- computers: the chunk-faithful stand-in REAPER, each look and receive wired as Live sync wires them (one Lua: caches are shared) ----------
local claimask = require("claimask")
local wire = {}
require("direct").send_live = function(cfg, kind, d) wire[#wire + 1] = { kind = kind, d = d, from = cfg.user }; return true end
claimask.reachable = function() return nil end
local here_now = {}
claimask.present = function(_, _, u) return here_now[u] == true end
local function studio(song, mode)
  local S = { song = song, dir = "R/" .. song .. "/rooms/main", sess = { host = "James", markers = {} }, b = { song = song, room = "main" }, by_user = {} }
  files[S.dir .. "/mode.json"] = { mode = mode, by = "James" }
  local function as(c) reaper = c.F.reaper end
  S.as = as
  function S.computer(user)
    local c = { F = E.new("C:/" .. user .. "/" .. song .. ".rpp"), cfg = { user = user, root = "R" }, user = user }
    require("undo").confirm = function() return true end -- (Undo asks when a bandmate changed it since: yes, at once. lib/undo.lua, rt-fix9)
    c.F.reaper.GetMousePosition = function() return 0, 0 end
    c.F.reaper.file_exists = function(p) return not p:find("%.json$") or files[p] ~= nil end
    c.F.reaper.SetExtState(band.SECTION, "user", user, false)
    c.edited = -1
    S.by_user[user] = c
    return c
  end
  local function link()
    while #wire > 0 do
      local m = table.remove(wire, 1)
      if m.kind == "claim" then sync.live_claim(song, "main", m.d) end
    end
  end
  function S.look(c)
    as(c)
    c.F.clock = c.F.clock + 1
    local may, w = sync.authority(c.cfg, song, "main", S.sess)
    sync.driver_name, sync.room_mode = w.driver, w.mode
    if S.timeline then sync.watch_timeline(c.F.proj, c.cfg, song, "main", may) end -- (markers and tempo first, as Live sync looks)
    mirror.watch(c.F.proj, c.cfg, song, "main", { can = may, owner_can = may, mode = w.mode, is_claimed = w.is_claimed, owner_of = w.owner_of, quick = true,
      edited_at = c.edited, soft = function(name, pos) return claimask.soft(w, name, pos, c.cfg.user) end,
      ask = function(name, pos) return claimask.hold(c.cfg, S.b, w, name, pos) end, sent = claimask.on_sent })
    claimask.flush(c.cfg, S.b, w, false)
    link()
    as(c)
  end
  function S.settle(c)
    for _ = 1, 20 do
      local n = 0
      for _ in pairs(files) do n = n + 1 end
      S.look(c)
      local m = 0
      for _ in pairs(files) do m = m + 1 end
      if m == n and not mirror.more and not mirror.unsettled then return end
      mirror.unsettled = nil
    end
    error("never settled")
  end
  function S.edit(c, fn) as(c); c.F.clock = c.F.clock + 1; fn(c.F); c.edited = c.F.clock; S.settle(c) end
  function S.recv(c, no_look)
    as(c)
    sync.ev_cache = {} -- (the stand-in computers share one memory of the files read and still waiting)
    for _ = 1, 20 do
      c.F.clock = c.F.clock + 1
      local may, w = sync.authority(c.cfg, song, "main", S.sess)
      sync.room_mode = w.mode
      sync.soft = { room = "main", fn = function(name, pos, user) return claimask.soft(w, name, pos, user) end }
      local got = sync.receive(c.F.proj, c.cfg, song, "main", may)
      if (tonumber(got) or 0) == 0 and not sync.backlog and not sync.read_cut then break end
    end
    link()
    if not no_look then S.settle(c) end
  end
  function S.names(c) local t = {}; for _, tr in ipairs(c.F.tracks) do t[#t + 1] = tr.name end; return table.concat(t, ", ") end
  function S.track(c, name) for _, t in ipairs(c.F.tracks) do if t.name == name then return t end end end
  function S.items(c, name) local t = S.track(c, name); return t and #t.items or -1 end
  function S.events(pred) local out = {}; for p, v in pairs(files) do if p:find(S.dir .. "/events/", 1, true) and type(v) == "table" and pred(v) then out[#out + 1] = v end end; return out end
  return S
end
local function told(pattern) for _, l in ipairs(logged) do if l:find(pattern) then return l end end end

-- ---- 3. a track change moves its track only when its place is what it changes (the soak's bug 6) -----------------------------------------------
do
  local S = studio("Conv3", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) for _, n in ipairs({ "Drums", "Bass", "Keys", "Gtr" }) do F.add_track(n) end end)
  S.recv(B)
  assert(S.names(B) == "Drums, Bass, Keys, Gtr", "the song on both (" .. S.names(B) .. ")")
  -- Bee drags Gtr to the top; James, who hasn't that yet, renames Drums
  S.edit(B, function(F) reaper.SetOnlyTrackSelected(S.track(B, "Gtr")); reaper.ReorderSelectedTracks(0, 0) end)
  assert(S.names(B) == "Gtr, Drums, Bass, Keys", "moved on Bee's (" .. S.names(B) .. ")")
  S.edit(A, function(F) reaper.GetSetMediaTrackInfo_String(S.track(A, "Drums"), "P_NAME", "T108", true) end)
  S.recv(A); S.recv(B)
  assert(S.names(A) == "Gtr, T108, Bass, Keys", "James has Bee's move and his own rename (" .. S.names(A) .. ")")
  assert(S.names(B) == S.names(A), "and Bee the same: the rename, which says nothing of the track's place, didn't put Drums back on top there (" .. S.names(B) .. ")")
  -- a real move still lands, also one back under the track the record names
  S.edit(A, function(F) reaper.SetOnlyTrackSelected(S.track(A, "Keys")); reaper.ReorderSelectedTracks(0, 0) end)
  S.recv(B)
  assert(S.names(B) == "Keys, Gtr, T108, Bass" and S.names(A) == S.names(B), "a move lands (" .. S.names(B) .. ")")
  -- a computer whose order has drifted (an older file's order: nobody moved anything) changes a fader: the track's place there isn't news
  S.as(B)
  table.insert(B.F.tracks, table.remove(B.F.tracks, 1)) -- (Keys at the bottom on Bee's, by no move of hers)
  mirror.order_seen[tostring(B.F.proj)] = nil
  S.edit(B, function(F) reaper.SetMediaTrackInfo_Value(S.track(B, "Keys"), "D_VOL", 0.5) end)
  local sent = S.events(function(v) return v.obj == "track" and v.name == "Keys" and v.user == "Bee" end)
  assert(#sent == 1 and sent[1].moved == nil and sent[1].state.after ~= "", "Bee's fader change names the place Keys has on her computer, and says no move")
  S.recv(A)
  assert(S.names(A) == "Keys, Gtr, T108, Bass", "James's Keys stays where the studio has it (was: it went to the bottom, as the change's place said): " .. S.names(A))
  -- a move that's held for an ask isn't in the studio's order list (Claims: the track is James's while he edits; Cee renames and moves it)
  local S2 = studio("Conv3c", "open")
  local J, C = S2.computer("James"), S2.computer("Cee")
  here_now = { James = true, Cee = true }
  S2.edit(J, function(F) for _, n in ipairs({ "Drums", "Bass", "Keys" }) do F.add_track(n) end end)
  S2.recv(C)
  T = T + sync.AUTO_IDLE + 120
  S2.edit(J, function(F) reaper.SetMediaTrackInfo_Value(S2.track(J, "Keys"), "D_VOL", 0.5) end)
  S2.recv(C)
  files[S2.dir .. "/order/Cee.json"] = nil
  T = T + 2
  S2.as(C)
  C.F.clock = C.F.clock + 1
  reaper.GetSetMediaTrackInfo_String(S2.track(C, "Keys"), "P_NAME", "K2", true)
  reaper.SetOnlyTrackSelected(S2.track(C, "K2"))
  reaper.ReorderSelectedTracks(0, 0)
  C.edited = C.F.clock
  S2.look(C)
  assert(#S2.events(function(v) return v.obj == "track" and v.user == "Cee" end) == 0, "Cee's rename and move of James's track wait for his answer: nothing went out")
  assert(files[S2.dir .. "/order/Cee.json"] == nil, "and the studio's order list doesn't say a move nobody has (was: written before the move was judged)")
  mirror.unsettled = nil
  print("rt-converge 3: a rename doesn't move its track; a move does; a drifted place isn't a move; a held move isn't in the order list")
end

-- ---- 4. a returning track's items come back on every computer (the soak's bug 4) ----------------------------------------------------------------
do
  local S = studio("Conv4", "everyone")
  local A, B, C = S.computer("James"), S.computer("Bee"), S.computer("Cee")
  S.edit(A, function(F) F.add_track("Bass"); F.add_track("Keys") end)
  S.recv(B); S.recv(C)
  -- Bee records a take on Bass (nothing else is on it: no other change is skipped while the track is gone); it reaches Cee, not James, who
  -- deletes Bass that moment
  S.edit(B, function(F) F.add_item(S.track(B, "Bass"), midi(5, 2)) end)
  S.recv(C)
  assert(S.items(C, "Bass") == 1, "Bee's take is on Cee's")
  local seen = {}
  for p in pairs(files) do seen[p] = true end
  S.edit(A, function(F) reaper.DeleteTrack(S.track(A, "Bass")) end)
  local gone
  for p, v in pairs(files) do if not seen[p] and type(v) == "table" and v.obj == "track" and v.gone then gone = v end end
  assert(gone, "James's deletion of Bass went out")
  S.recv(B); S.recv(C); S.recv(A)
  assert(not S.track(A, "Bass") and not S.track(B, "Bass") and not S.track(C, "Bass"), "Bass is gone everywhere")
  assert(S.track(B, "Bass (yours, not sent)") and S.items(B, "Bass (yours, not sent)") == 1, "Bee's own fresh take is kept on a track of Bee's own, as before")
  -- the deletion is taken back (an Undo's or a Restore's version of the track, built on the deletion)
  local first = S.events(function(v) return v.oid == gone.oid and not v.gone end)[1]
  local back = band.json_decode(band.json_encode(first))
  back.id, back.rev, back.base, back.base_ev, back.hlc, back.user = "James-20270115-080000Z-00099-0099", gone.rev + 1, gone.rev, gone.id, gone.hlc + 5, "James"
  files[S.dir .. "/events/" .. back.id .. ".json"] = back
  for _, c in ipairs({ A, B, C }) do S.recv(c) end
  for _, c in ipairs({ A, B, C }) do S.recv(c) end
  assert(S.track(A, "Bass") and S.track(B, "Bass") and S.track(C, "Bass"), "Bass is back everywhere")
  assert(S.items(A, "Bass") == 1, "on James's, with Bee's take, whose change he had skipped while the track was gone (as before): " .. S.items(A, "Bass"))
  assert(S.items(C, "Bass") == 1, "on Cee's too, where the take had landed before the deletion and went with the track (was: gone for good): " .. S.items(C, "Bass"))
  assert(S.items(B, "Bass") == 1, "and on Bee's own, who recorded it (was: only on the track of Bee's own): " .. S.items(B, "Bass"))
  print("rt-converge 4: a track that comes back brings its items back on every computer")
end

-- ---- 5. two holders of one track don't answer each other's rename for ever (the soak's bug 2) ------------------------------------------------
do
  local S = studio("Conv5", "open")
  local A, C = S.computer("James"), S.computer("Cee")
  here_now = { James = true, Cee = true }
  S.edit(A, function(F) F.add_track("Gtr"); F.add_track("Keys") end)
  S.recv(C)
  T = T + sync.AUTO_IDLE + 120 -- (sharing the song is nobody's work in progress any more)
  local seen = {}
  for p in pairs(files) do seen[p] = true end
  local function new_events(c)
    local out = {}
    for p, v in pairs(files) do if not seen[p] and p:find(S.dir .. "/events/", 1, true) and type(v) == "table" then seen[p] = true; out[#out + 1] = v end end
    return out
  end
  -- James renames Gtr; Cee, who hasn't the rename yet, turns its fader down in the same second: each auto-claims the track, by another name
  S.edit(A, function(F) reaper.GetSetMediaTrackInfo_String(S.track(A, "Gtr"), "P_NAME", "T180", true) end)
  S.edit(C, function(F) reaper.SetMediaTrackInfo_Value(S.track(C, "Gtr"), "D_VOL", 0.25) end)
  local w = select(2, sync.authority(A.cfg, S.song, "main", S.sess))
  assert(w.tracks.t180 and w.tracks.t180.user == "James" and w.tracks.gtr and w.tracks.gtr.user == "Cee", "two holders of one track: James by T180, Cee by Gtr")
  new_events()
  logged = {}
  for round = 1, 6 do
    S.recv(A); S.recv(C)
    T = T + 61 -- (a refused change's minute)
    for _, c in ipairs({ A, C }) do c.F.clock = c.F.clock + 61 end
  end
  local sent = new_events()
  assert(#sent <= 2, "the two computers settle it in a round, not by answering each other for good (" .. #sent .. " more changes went out)")
  assert(S.track(A, "T180") and S.track(C, "T180") or S.track(A, "Gtr") and S.track(C, "Gtr"), "one name on both (" .. S.names(A) .. " / " .. S.names(C) .. ")")
  local ta, tc = S.track(A, "T180") or S.track(A, "Gtr"), S.track(C, "T180") or S.track(C, "Gtr")
  S.as(A); local va = reaper.GetMediaTrackInfo_Value(ta, "D_VOL")
  S.as(C); local vc = reaper.GetMediaTrackInfo_Value(tc, "D_VOL")
  assert(va == vc, "and one fader (" .. va .. " / " .. vc .. ")")
  assert(S.track(A, "T180") and va == 0.25, "James's rename and Cee's fader both: her change renamed nothing, so it's merged in (" .. S.names(A) .. ", " .. va .. ")")
  assert(not told("renamed T180, which you've claimed"), "and James isn't told Cee renamed his track, nor answers her: " .. (told("renamed T180") or ""))
  print("rt-converge 5: a rename and an edit that cross, each holder by another name: settled, no rename war")
end

-- ---- 6. an item moved off a track before the track was deleted elsewhere: its deletion lands (the soak's seed 37) ------------------------------
do
  local S = studio("Conv6", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_item(F.add_track("Gtr"), midi(1, 2)); F.add_track("Drums") end)
  S.recv(B)
  -- Bee moves the item to Drums; James, who hasn't that yet, deletes Gtr with the item on it
  S.edit(B, function(F) reaper.MoveMediaItemToTrack(S.track(B, "Gtr").items[1], S.track(B, "Drums")) end)
  assert(S.items(B, "Drums") == 1, "moved on Bee's")
  S.edit(A, function(F) reaper.DeleteTrack(S.track(A, "Gtr")) end)
  S.recv(A); S.recv(B); S.recv(A); S.recv(B)
  assert(not S.track(A, "Gtr") and not S.track(B, "Gtr"), "Gtr is gone on both")
  assert(S.items(A, "Drums") == 0, "James's deletion beats the move made without seeing it: no item on his Drums (" .. S.items(A, "Drums") .. ")")
  assert(S.items(B, "Drums") == 0, "nor on Bee's, where the item wasn't on the deleted track any more (was: recorded gone and left in the project): " .. S.items(B, "Drums"))
  print("rt-converge 6: an item's deletion lands though the item had moved off its deleted track here")
end

-- ---- 7. what was refused doesn't stay on this computer alone (the soak's seeds 26 and 37: asked about every 90 s for good) -----------------------
do
  local S = studio("Conv7", "open")
  local A = S.computer("James")
  here_now = { James = true } -- (Cee isn't here: an edit of her claim is put back at once, with why)
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)); F.add_track("Drums") end)
  T = T + sync.AUTO_IDLE + 120
  files[S.dir .. "/claims/Cee.json"] = { user = "Cee", time = iso(T), tracks = { "Keys" }, since = { ["tracks:keys"] = iso(T) } }
  T = T + 5
  -- automation drawn on Keys, which had none: not James's to add
  logged = {}
  local keys = S.track(A, "Keys")
  S.edit(A, function(F) keys.body = keys.body .. "<VOLENV2\nEGUID {E-1}\nACT 1 -1\nVIS 1 1 1\nLANEHEIGHT 0 0\nARM 0\nDEFSHAPE 0 -1 -1\nPT 0 1 0\nPT 4 0.5 0\n>\n"; F.changed() end)
  assert(told("Cee has claimed Keys and isn't here to release it"), "refused, with why")
  assert(not keys.body:find("VOLENV2", 1, true), "and taken off again: what you see is what the band has (was: it stayed on this computer, asked about every 90 s)")
  local n = 0
  for _, v in pairs(files) do if type(v) == "table" and v.obj == "env" then n = n + 1 end end
  assert(n == 0, "nothing went out")
  -- an item the band deleted, here again (REAPER's own Undo of the deletion landing): not James's to bring back
  local item = keys.items[1]
  local oid = item.ext.band_oid
  local rev, _, evid = mirror.known(A.F.proj, oid)
  local first = files[S.dir .. "/events/" .. evid .. ".json"]
  local gone = { type = "obj", obj = "item", oid = oid, gone = true, rev = rev + 1001, base = rev, base_ev = evid, user = "Cee", name = "Keys", track = first.track,
    id = "Cee-20270115-090000Z-00001-0007", time = iso(T), hlc = first.hlc + 5000, format = first.format }
  files[S.dir .. "/events/" .. gone.id .. ".json"] = gone
  local text = item.text
  S.recv(A)
  assert(#keys.items == 0, "Cee's deletion landed")
  logged = {}
  S.edit(A, function(F) local it = F.add_item(keys, text); it.ext.band_oid = oid end)
  assert(#keys.items == 0 and S.items(A, "Keys (yours, not sent)") == 1, "put back: off Keys, kept on a track of James's own (was: 'couldn't put back', and it stayed on Keys)")
  assert(not told("couldn't put back"), "and nothing says the studio's version hasn't arrived: " .. (told("couldn't put back") or ""))
  print("rt-converge 7: refused automation on a track that had none is taken off; a deleted item brought back here goes to a track of your own")
end

-- ---- 8. Undo then Redo brings the song back (the soak's bug 9 and its undo probe) ------------------------------------------------------------
do
  local undo = require("undo")
  local S = studio("Conv8", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) local k = F.add_track("Keys"); F.add_item(k, midi(1, 2)); F.add_item(k, midi(8, 2)) end)
  S.recv(B)
  local function step(c, redo)
    S.as(c)
    c.F.clock = c.F.clock + 1
    T = T + 2
    local res, why = undo.step(c.F.proj, c.cfg, S.b, redo, {})
    S.settle(c)
    return tostring(res or why)
  end
  local function pos_of(c, i) return num(S.track(c, "Keys").items[i].text, "POSITION") end
  -- a. Bee deletes James's item, undoes that, and redoes it: gone again
  T = T + 2
  S.edit(B, function(F) reaper.DeleteTrackMediaItem(S.track(B, "Keys"), S.track(B, "Keys").items[2]) end)
  assert(S.items(B, "Keys") == 1, "deleted on Bee's")
  local u = step(B, false)
  assert(S.items(B, "Keys") == 2, "Bee's Undo brought it back (" .. u .. ")")
  local r = step(B, true)
  assert(S.items(B, "Keys") == 1, "and her Redo took it away again (was: '0 change(s) brought back (kept what collaborators added since)'): " .. r)
  S.recv(A)
  assert(S.items(A, "Keys") == 1, "on James's too")
  -- b. James mutes the item while Bee moves it: merged on both. James then lengthens it, undoes that, and redoes it
  T = T + 2
  S.edit(A, function(F) reaper.SetMediaItemInfo_Value(S.track(A, "Keys").items[1], "B_MUTE", 1) end)
  S.edit(B, function(F) reaper.SetMediaItemInfo_Value(S.track(B, "Keys").items[1], "D_POSITION", 3) end)
  S.recv(A); S.recv(B)
  local function shape(c) local it = S.track(c, "Keys").items[1]; S.as(c); return string.format("%g %g %g", pos_of(c, 1), reaper.GetMediaItemInfo_Value(it, "B_MUTE"), num(it.text, "LENGTH")) end
  assert(shape(A) == "3 1 2" and shape(B) == "3 1 2", "both changes are in, on both (" .. shape(A) .. " / " .. shape(B) .. ")")
  T = T + 40 -- (another edit, not a nudge of the last)
  A.F.clock = A.F.clock + 40
  S.edit(A, function(F) reaper.SetMediaItemInfo_Value(S.track(A, "Keys").items[1], "D_LENGTH", 5) end)
  assert(shape(A) == "3 1 5", "lengthened (" .. shape(A) .. ")")
  u = step(A, false)
  assert(shape(A) == "3 1 2", "James's Undo takes back the length alone: Bee's move and his mute, merged in before it, stay (was: one of the two went too): " .. shape(A))
  r = step(A, true)
  assert(shape(A) == "3 1 5", "and his Redo brings the length back on top of both (" .. shape(A) .. ")")
  S.recv(B)
  assert(shape(B) == "3 1 5", "on Bee's too (" .. shape(B) .. ")")
  -- c. an Undo that takes nothing back leaves nothing to redo (Claims mode: the change it reaches isn't James's to change any more)
  local S2 = studio("Conv8c", "open")
  local J = S2.computer("James")
  here_now = { James = true }
  S2.edit(J, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)); F.add_track("Drums") end)
  local function step2(redo)
    S2.as(J)
    J.F.clock = J.F.clock + 1
    T = T + 2
    local res, why = undo.step(J.F.proj, J.cfg, S2.b, redo, {})
    S2.settle(J)
    return tostring(res or why)
  end
  T = T + 2
  S2.edit(J, function(F) reaper.SetMediaItemInfo_Value(S2.track(J, "Keys").items[1], "D_POSITION", 4) end)
  T = T + 40
  J.F.clock = J.F.clock + 40
  S2.edit(J, function(F) F.add_item(S2.track(J, "Drums"), midi(6, 2)) end)
  assert(S2.items(J, "Drums") == 1, "a new item on Drums")
  u = step2(false)
  assert(S2.items(J, "Drums") == 0, "undone (" .. u .. ")")
  T = T + 120
  files[S2.dir .. "/claims/Cee.json"] = { user = "Cee", time = iso(T), tracks = { "Keys" }, since = { ["tracks:keys"] = iso(T) } }
  T = T + 5
  u = step2(false)
  assert(u:find("^0 change") and u:find("not yours to change"), "the next Undo reaches the move on Keys, Cee's now: nothing taken back (" .. u .. ")")
  r = step2(true)
  assert(r:find("took nothing back") and S2.items(J, "Drums") == 0, "and the Redo after it redoes nothing (was: it redid the Undo before, and the item was back): " .. r)
  -- d. an Undo of your edit doesn't bring back what a bandmate deleted since
  local S4 = studio("Conv8d", "everyone")
  local P, Q = S4.computer("James"), S4.computer("Bee")
  S4.edit(P, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S4.recv(Q)
  T = T + 2
  S4.edit(Q, function(F) reaper.SetMediaItemInfo_Value(S4.track(Q, "Keys").items[1], "D_POSITION", 5) end)
  S4.recv(P)
  T = T + 2
  S4.edit(P, function(F) reaper.DeleteTrackMediaItem(S4.track(P, "Keys"), S4.track(P, "Keys").items[1]) end)
  S4.recv(Q)
  assert(S4.items(Q, "Keys") == 0, "James deleted the item Bee had moved: gone on Bee's")
  S4.as(Q)
  Q.F.clock = Q.F.clock + 1
  T = T + 2
  u = tostring(undo.step(Q.F.proj, Q.cfg, S4.b, false, {}))
  S4.settle(Q)
  assert(S4.items(Q, "Keys") == 0 and u:find("deleted by a bandmate since"), "Bee's Undo of her move leaves his deletion (was: the item came back for everyone, as it was before her move): " .. u)
  -- e. Bee deletes an item while James, who hasn't that yet, mutes it (her deletion beats his mute); she undoes her deletion, then redoes it
  local S5 = studio("Conv8e", "everyone")
  local P5, Q5 = S5.computer("James"), S5.computer("Bee")
  S5.edit(P5, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S5.recv(Q5)
  T = T + 2
  S5.edit(Q5, function(F) reaper.DeleteTrackMediaItem(S5.track(Q5, "Keys"), S5.track(Q5, "Keys").items[1]) end)
  P5.F.clock = math.max(P5.F.clock, Q5.F.clock) + 40 -- (his mute is another edit than the share, and by the clock the later of the two: History ranks it above her deletion)
  S5.edit(P5, function(F) reaper.SetMediaItemInfo_Value(S5.track(P5, "Keys").items[1], "B_MUTE", 1) end)
  S5.recv(P5); S5.recv(Q5)
  assert(S5.items(P5, "Keys") == 0 and S5.items(Q5, "Keys") == 0, "the deletion beat the mute made without seeing it: gone on both")
  local function step5(redo)
    S5.as(Q5)
    Q5.F.clock = Q5.F.clock + 1
    T = T + 2
    local res, why = undo.step(Q5.F.proj, Q5.cfg, S5.b, redo, {})
    S5.settle(Q5)
    return tostring(res or why)
  end
  u = step5(false)
  assert(S5.items(Q5, "Keys") == 1, "Bee's Undo of her deletion: the item is back (" .. u .. ")")
  r = step5(true)
  assert(S5.items(Q5, "Keys") == 0, "and her Redo deletes it again (was: it put James's beaten mute in its place, ranked above the deletion in History): " .. r)
  S5.recv(P5)
  assert(S5.items(P5, "Keys") == 0, "on James's too")
  print("rt-converge 8: a Redo takes away what your own Undo brought back; Undo and Redo of a change built on a merge keep the merge; no Redo after an Undo of nothing; an Undo doesn't revive what a bandmate deleted; a Redo of a deletion deletes")
end

-- ---- 9. the studio's track order is the order everyone landed (the soak's late joiner, "track order differs") ----------------------------------
do
  -- a. pure: of two tracks added under one, the later sits right under it, as it landed on every computer that was here
  local function w(list, here, after) return table.concat(mirror.wanted_order(list, here, after), " ") end
  local x, y, z = "T-BEE-20270101000001-10001", "T-CEE-20270101000002-10002", "T-BEE-20270101000003-20003"
  assert(w({ "A", "B" }, { "A", x, y, "B" }, { [x] = "A", [y] = "A" }) == "A " .. y .. " " .. x .. " B", "the later one first (was: by id, the earlier first)")
  assert(w({ "A", "B" }, { "B", y, x, "A" }, { [x] = "A", [y] = "A" }) == "A " .. y .. " " .. x .. " B", "whatever the order here")
  assert(w({ "A" }, { "A", x, y, z }, { [x] = "A", [y] = "A", [z] = x }) == "A " .. y .. " " .. x .. " " .. z, "and one under an earlier new one, where it landed")
  -- b. a track dragged just after a bandmate's new track landed is this person's move: it goes out as one, with the order list
  local S = studio("Conv9", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) for _, n in ipairs({ "Drums", "Bass", "Keys" }) do F.add_track(n) end end)
  S.recv(B)
  S.edit(A, function(F) F.add_track("New") end)
  S.recv(B, true) -- (James's track lands on Bee's; no look yet)
  T = T + 2
  S.edit(B, function(F) reaper.SetOnlyTrackSelected(S.track(B, "Keys")); reaper.ReorderSelectedTracks(0, 0) end)
  assert(S.names(B) == "Keys, Drums, Bass, New", "moved on Bee's (" .. S.names(B) .. ")")
  local moves = S.events(function(v) return v.obj == "track" and v.user == "Bee" and v.moved ~= nil end)
  assert(#moves == 1, "Bee's move went out as a move (was: taken for the band's doing, as a track of theirs had landed since the last look): " .. #moves)
  local ol = files[S.dir .. "/order/Bee.json"]
  assert(ol and ol.list[1] == moves[1].oid, "and the studio's order list has it")
  S.recv(A)
  assert(S.names(A) == S.names(B), "on James's too (" .. S.names(A) .. ")")
  -- c. a move of a bandmate's auto-claimed track goes out and merges (Claims): the order list follows that too
  local S3 = studio("Conv9c", "open")
  local J, C = S3.computer("James"), S3.computer("Cee")
  here_now = { James = true, Cee = true }
  S3.edit(J, function(F) for _, n in ipairs({ "Drums", "Bass", "Keys" }) do F.add_track(n) end end)
  S3.recv(C)
  T = T + sync.AUTO_IDLE + 120
  S3.edit(J, function(F) reaper.SetMediaTrackInfo_Value(S3.track(J, "Keys"), "D_VOL", 0.5) end) -- (James works on Keys: his while he edits)
  S3.recv(C)
  assert(select(2, sync.authority(C.cfg, S3.song, "main", S3.sess)).tracks.keys.user == "James", "Keys is James's auto-claim")
  T = T + 2
  files[S3.dir .. "/order/Cee.json"] = nil
  S3.edit(C, function(F) reaper.SetOnlyTrackSelected(S3.track(C, "Keys")); reaper.ReorderSelectedTracks(0, 0) end)
  assert(#S3.events(function(v) return v.obj == "track" and v.user == "Cee" and v.moved ~= nil end) == 1, "Cee's move of Keys went out (it merges with James's fader)")
  assert(files[S3.dir .. "/order/Cee.json"], "and the studio's order list follows it (was: only when every moved track was the mover's outright)")
  -- d. two moves made at once: the later mover's list hasn't the other's move, and a late joiner goes by the newest list
  local S4 = studio("Conv9d", "everyone")
  local P, Q, D = S4.computer("James"), S4.computer("Cee"), nil
  local Away = S4.computer("Bee") -- (has the song, then is away while the two move tracks)
  S4.edit(P, function(F) for _, n in ipairs({ "T1", "T2", "T3", "T4" }) do F.add_track(n) end end)
  S4.recv(Q); S4.recv(Away)
  T = T + 2
  S4.edit(P, function(F) reaper.SetOnlyTrackSelected(S4.track(P, "T1")); reaper.ReorderSelectedTracks(4, 0) end) -- (T1 to the bottom)
  T = T + 2
  S4.edit(Q, function(F) reaper.SetOnlyTrackSelected(S4.track(Q, "T3")); reaper.ReorderSelectedTracks(0, 0) end) -- (T3 to the top, without James's move)
  T = T + 2
  S4.recv(P); S4.recv(Q)
  assert(S4.names(P) == "T3, T2, T4, T1" and S4.names(Q) == S4.names(P), "both moves on both (" .. S4.names(P) .. " / " .. S4.names(Q) .. ")")
  T = T + 300 -- (minutes later)
  files[S4.dir .. "/order/Bee.json"] = nil
  S4.recv(Away)
  assert(S4.names(Away) == S4.names(P), "the one who was away catches up on both moves (" .. S4.names(Away) .. ")")
  assert(files[S4.dir .. "/order/Bee.json"] == nil, "and, catching up on old moves, says no order of its own (it would be the newest list, written half-way through them)")
  D = S4.computer("Dee")
  S4.recv(D)
  S4.as(D)
  mirror.keep_order(D.F.proj, D.cfg, S4.song, "main") -- (a project's first order heal: onto the studio's list)
  assert(S4.names(D) == S4.names(P), "a late joiner ends on the same order (was: on Cee's list, written before James's move reached her): " .. S4.names(D))
  print("rt-converge 9: new tracks in the order they landed; a move after a bandmate's track landed, or of an auto-claimed track, reaches the order list; so does a move that lands")
end

-- ---- 10. a computer catching up drops an edit that a deletion beat, as those that were here did -----------------------------------------------
do
  local undo = require("undo")
  local S = studio("Conv10", "everyone")
  local A, C = S.computer("James"), S.computer("Cee")
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S.recv(C)
  -- James deletes the item; Cee, who hasn't that yet, mutes it; James takes his deletion back
  T = T + 2
  S.edit(A, function(F) reaper.DeleteTrackMediaItem(S.track(A, "Keys"), S.track(A, "Keys").items[1]) end)
  T = T + 2
  S.edit(C, function(F) reaper.SetMediaItemInfo_Value(S.track(C, "Keys").items[1], "B_MUTE", 1) end)
  T = T + 2
  S.as(A)
  A.F.clock = A.F.clock + 1
  assert(tostring(undo.step(A.F.proj, A.cfg, S.b, false, {})):find("^1 change"), "James's Undo of the deletion")
  S.settle(A)
  S.recv(A); S.recv(C); S.recv(A); S.recv(C)
  local function muted(c) S.as(c); return reaper.GetMediaItemInfo_Value(S.track(c, "Keys").items[1], "B_MUTE") end
  assert(S.items(A, "Keys") == 1 and S.items(C, "Keys") == 1 and muted(A) == 0 and muted(C) == 0,
    "the item is back, as James had it: Cee's mute, made without seeing the deletion, went with it (on both, as before)")
  -- a late joiner reads all four changes at once
  local D = S.computer("Dee")
  S.recv(D)
  assert(S.items(D, "Keys") == 1 and muted(D) == 0, "and a late joiner ends the same (was: the mute merged back in, there alone): " .. muted(D))
  print("rt-converge 10: catching up, an edit a deletion beat stays dropped though a restore made the deletion older news")
end

-- ---- 11. Undo and Redo of an act with a marker go by the timeline's own order, not History's rows (the soak's seed 31) --------------------------
do
  local undo = require("undo")
  local S = studio("Conv11", "everyone")
  S.timeline = true
  local B, C = S.computer("Bee"), S.computer("Cee")
  S.edit(C, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S.recv(B)
  local function marks(c) S.as(c); local t = {}; for _, m in ipairs(band.capture_markers(c.F.proj)) do t[#t + 1] = m.name end; return table.concat(t, ",") end
  -- Cee adds a marker; Bee, in the same second by the clocks, has it land and then adds her own with a note (one act)
  S.edit(C, function(F) F.add_marker(false, 2, 2, "C1") end)
  S.recv(B)
  assert(marks(B) == "C1", "Cee's marker is on Bee's (" .. marks(B) .. ")")
  S.edit(B, function(F)
    F.add_marker(false, 7, 7, "B1")
    local it = S.track(B, "Keys").items[1]
    F.set_text(it, (it.text:gsub("E 960 b0 7b 00", "E 100 90 40 60\nE 100 80 40 00\nE 760 b0 7b 00")))
  end)
  assert(marks(B) == "C1,B1", "Bee's marker (" .. marks(B) .. ")")
  -- (the markers are objects since rt-sync3a, lib/marks.lua: no timeline change carries them, so the case of two timeline changes in
  -- History's rows is gone; what Bee's Undo and Redo do with her marker still holds)
  assert(#S.events(function(v) return v.type == "timeline" end) == 0, "no timeline change for a marker (rt-sync3a)")
  local function step(redo)
    S.as(B)
    B.F.clock = B.F.clock + 1
    T = T + 2
    local res, why = undo.step(B.F.proj, B.cfg, S.b, redo, {})
    S.settle(B)
    return tostring(res or why)
  end
  local u = step(false)
  assert(marks(B) == "C1", "Bee's Undo takes her marker back with the note (" .. u .. "; " .. marks(B) .. ")")
  local r = step(true)
  assert(marks(B) == "C1,B1", "and her Redo brings it back (was: compared against Cee's timeline, nothing to bring back): " .. r .. "; " .. marks(B))
  S.recv(C)
  assert(marks(C) == "C1,B1", "on Cee's too (" .. marks(C) .. ")")
  print("rt-converge 11: the Redo of an Undo brings its marker back though a bandmate's timeline change sorts after it in History")
end

-- ---- 12. no choice follows Lua's table order (the soak's bug 8: two runs of one seed wrote different things) -----------------------------------
do
  local undo = require("undo")
  local S = studio("Conv12", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  local names = { "T1", "T2", "T3", "T4", "T5", "T6", "T7", "T8" }
  S.edit(A, function(F) for i, n in ipairs(names) do F.add_item(F.add_track(n), midi(i, 1)) end end)
  -- a. heal lands a whole song in one go, in one order: tracks under the tracks they sit under, then what's on them
  S.as(B)
  local n = mirror.heal(B.F.proj, S.dir, false)
  assert(S.names(B) == table.concat(names, ", "), "every track where it belongs after one heal (was: as Lua walked its table, a track before the one above it went to the top): " .. S.names(B))
  for _, nm in ipairs(names) do assert(S.items(B, nm) == 1, "and its item on it (was: an item before its track waited for the next heal): " .. nm) end
  assert(n >= 16, "all of them: " .. n)
  -- b. an Undo's changes go out in one order: by id, whichever way Lua walks the plan
  T = T + 2
  local seen = {}
  for p in pairs(files) do seen[p] = true end
  S.edit(A, function(F) for _, t in ipairs(A.F.tracks) do reaper.SetMediaItemInfo_Value(t.items[1], "B_MUTE", 1) end end)
  for p in pairs(files) do seen[p] = true end
  S.as(A)
  A.F.clock = A.F.clock + 1
  T = T + 2
  assert(tostring(undo.step(A.F.proj, A.cfg, S.b, false, {})):find("^8 change"), "the eight mutes undone as one act")
  local sent = {}
  for p, v in pairs(files) do if not seen[p] and type(v) == "table" and v.obj == "item" then sent[#sent + 1] = v end end
  table.sort(sent, function(a, b) return a.id < b.id end) -- (ids count up as changes go out)
  assert(#sent == 8, "eight restores went out: " .. #sent)
  for i = 2, #sent do assert(sent[i - 1].oid < sent[i].oid, "in the order of their ids (was: the plan table's own order, another every run)") end
  print("rt-converge 12: heal and Undo work through their objects in one order on every computer and every run")
end

-- (plug-ins through the API, read from the chain's text as REAPER's would read: one knob per plug-in, the number in its state line. The
-- stand-in has none, and with no knobs mirror takes a chain edit for REAPER re-encoding the chain. As tools/soak/node.lua.)
local function fx_api(c)
  local function blocks(tr)
    local list, cur, d = {}, nil, 0
    for l in (tr.body or ""):gmatch("[^\n]+") do
      if l == "<FXCHAIN" then d = 1
      elseif d == 1 and l:match("^BYPASS ") then cur = { l }; list[#list + 1] = cur
      elseif d >= 1 then
        if cur and not (d == 1 and l == ">") then cur[#cur + 1] = l end
        if l:sub(1, 1) == "<" then d = d + 1 elseif l == ">" then d = d - 1 end
      end
    end
    return list
  end
  local R = c.F.reaper
  rawset(R, "TrackFX_GetCount", function(tr) return #blocks(tr) end)
  rawset(R, "TrackFX_GetNumParams", function(tr, i) return blocks(tr)[i + 1] and 1 or 0 end)
  rawset(R, "TrackFX_GetParamNormalized", function(tr, i) local b = blocks(tr)[i + 1]; return b and (tonumber((b[3] or ""):match("^QUFB(%d+)")) or 0) / 1000 or 0 end)
  rawset(R, "TrackFX_GetFXName", function(tr, i) local b = blocks(tr)[i + 1]; return b ~= nil, b and b[2]:match('^<%u+ "([^"]*)"') or "" end)
  rawset(R, "TrackFX_GetPreset", function() return false, "" end)
  rawset(R, "TrackFX_GetOpen", function() return false end)
  rawset(R, "TrackFX_GetEnabled", function(tr, i) return blocks(tr)[i + 1] ~= nil end)
  rawset(R, "TrackFX_GetOffline", function() return false end)
  rawset(R, "TrackFX_GetFXGUID", function(tr, i) for _, l in ipairs(blocks(tr)[i + 1] or {}) do local g = l:match("^FXID (%S+)"); if g then return g end end end)
end
local function chain(eq, comp, comp_first)
  local a = { "BYPASS 0 0 0", '<VST "VST: ReaEQ (Cockos)" reaeq.dll 0 "" 1919247729<56535472656571726561657100000000> ""', "QUFB" .. eq .. "AAAA", ">", "FLOATPOS 0 0 0 0", "FXID {EQ-1}", "WAK 0 0" }
  local b = { "BYPASS 0 0 0", '<VST "VST: ReaComp (Cockos)" reacomp.dll 0 "" 1919247213<56535472636D70726561636F6D7000> ""', "QUFB" .. comp .. "AAAA", ">", "FLOATPOS 0 0 0 0", "FXID {CO-1}", "WAK 0 0" }
  local first, second = comp_first and b or a, comp_first and a or b
  return "<FXCHAIN\nSHOW 0\nLASTSEL 0\nDOCKED 0\n" .. table.concat(first, "\n") .. "\n" .. table.concat(second, "\n") .. "\n>\n"
end

-- ---- 13. a knob turned here that no look has seen holds the band's chain back (rt-r2's P1-4 and P1-1: the edit gone everywhere, no line) --------
do
  local S = studio("Conv13", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  fx_api(A); fx_api(B)
  S.edit(A, function(F) F.add_track("Keys", nil, chain(100, 200)) end)
  A.F.clock = A.F.clock + 70
  S.settle(A)
  S.recv(B)
  B.F.clock = B.F.clock + 70 -- (past the minute a landed chain may still be loading)
  S.settle(B)
  local function knobs(c) local t = S.track(c, "Keys"); return (t.body:gsub("\n", " "):gsub(".-QUFB(%d+)AAAA", "%1 ", 2):match("^(%d+ %d+)")) end
  local function comp_first(c) local b = S.track(c, "Keys").body; return b:find("ReaComp", 1, true) < b:find("ReaEQ", 1, true) end
  assert(knobs(B) == "100 200", "the chain is on Bee's (" .. tostring(knobs(B)) .. ")")
  -- Bee turns the EQ's knob from a script: REAPER's change count doesn't move, so no look has seen it yet when James's reorder arrives
  T = T + 2
  S.as(B)
  S.track(B, "Keys").body = chain(150, 200)
  S.edit(A, function(F) S.track(A, "Keys").body = chain(100, 200, true); F.changed() end)
  A.F.clock = A.F.clock + 2
  S.settle(A)
  assert(#S.events(function(v) return v.obj == "fx" and v.user == "James" end) == 2, "James's reorder went out")
  S.recv(B, true) -- (it arrives; Bee's computer hasn't looked since her knob)
  assert(knobs(B) == "150 200" and not comp_first(B), "Bee's knob is still there: James's chain waits for her edit to go out (was: it replaced the chain, her value gone everywhere, no line)")
  B.edited = B.F.clock
  S.settle(B)
  assert(#S.events(function(v) return v.obj == "fx" and v.user == "Bee" end) == 1, "the look after it sends her knob")
  for _ = 1, 3 do B.F.clock = B.F.clock + 6; A.F.clock = A.F.clock + 6; S.recv(B); S.recv(A) end -- (two chains on one track land 5 s apart: FX_SET_GAP)
  assert(comp_first(A) and comp_first(B), "James's order on both")
  assert(knobs(A) == "200 150" and knobs(B) == "200 150", "with Bee's EQ value, merged by plug-in (" .. tostring(knobs(A)) .. " / " .. tostring(knobs(B)) .. ")")
  -- and the check doesn't hold a chain back for good: plug-ins Bee adds to a bare track in the project's first minute, then changed by James
  -- (the knobs it compares with are those the chain last went out or landed with, not the bare track's from the project's first look)
  local S2 = studio("Conv13b", "everyone")
  local J, Q = S2.computer("James"), S2.computer("Bee")
  fx_api(J); fx_api(Q)
  S2.edit(J, function(F) F.add_track("Keys") end)
  S2.recv(Q)
  T = T + 2
  S2.edit(Q, function(F) S2.track(Q, "Keys").body = chain(100, 200); F.changed() end)
  Q.F.clock = Q.F.clock + 2
  S2.settle(Q)
  S2.recv(J)
  assert(S2.track(J, "Keys").body:find("QUFB100AAAA", 1, true), "Bee's new plug-ins are on James's")
  T = T + 2
  S2.edit(J, function(F) S2.track(J, "Keys").body = chain(170, 200); F.changed() end)
  J.F.clock = J.F.clock + 2
  S2.settle(J)
  for _ = 1, 3 do Q.F.clock = Q.F.clock + 6; S2.recv(Q) end
  assert(S2.track(Q, "Keys").body:find("QUFB170AAAA", 1, true), "James's knob lands on Bee's (a check against the first look's knobs held it back for good)")
  -- a chain changed back to exactly what an earlier version of the band's was still goes out (not "the band's, as it reads here")
  local S3 = studio("Conv13c", "everyone")
  local J3, Q3 = S3.computer("James"), S3.computer("Bee")
  fx_api(J3); fx_api(Q3)
  S3.edit(J3, function(F) F.add_track("Keys", nil, chain(100, 200)) end)
  J3.F.clock = J3.F.clock + 70
  S3.settle(J3)
  S3.recv(Q3)
  Q3.F.clock = Q3.F.clock + 70
  S3.settle(Q3)
  local function eq_of(c) return S3.track(c, "Keys").body:match("QUFB(%d+)AAAA") end
  T = T + 2
  S3.edit(Q3, function(F) S3.track(Q3, "Keys").body = chain(150, 200); F.changed() end)
  Q3.F.clock = Q3.F.clock + 2
  S3.settle(Q3)
  for _ = 1, 2 do J3.F.clock = J3.F.clock + 6; S3.recv(J3) end
  assert(eq_of(J3) == "150", "Bee's knob is on James's (" .. tostring(eq_of(J3)) .. ")")
  T = T + 40
  Q3.F.clock = Q3.F.clock + 40
  S3.edit(Q3, function(F) S3.track(Q3, "Keys").body = chain(100, 200); F.changed() end) -- (turned back to where James had it)
  Q3.F.clock = Q3.F.clock + 2
  S3.settle(Q3)
  for _ = 1, 2 do J3.F.clock = J3.F.clock + 6; S3.recv(J3) end
  assert(eq_of(J3) == "100", "and when she turns it back, that goes out too (was: read as James's first version 'as it reads here', and kept on her computer alone): " .. tostring(eq_of(J3)))
  -- a chain the band deleted while its track was away here, then the track back and a new chain for it: that lands (no plug-in is here,
  -- so no knob can have been turned; the knobs noted when the old chain landed are from before the track went)
  local S4 = studio("Conv13d", "everyone")
  local J4, Q4 = S4.computer("James"), S4.computer("Bee")
  fx_api(J4); fx_api(Q4)
  S4.edit(J4, function(F) F.add_track("Drums"); F.add_track("Keys", nil, chain(100, 200)) end)
  J4.F.clock = J4.F.clock + 70
  S4.settle(J4)
  S4.recv(Q4)
  Q4.F.clock = Q4.F.clock + 70
  S4.settle(Q4)
  assert(S4.track(Q4, "Keys").body:find("QUFB100AAAA", 1, true), "the chain is on Bee's")
  local fx1 = S4.events(function(v) return v.obj == "fx" end)[1]
  local tr1 = S4.events(function(v) return v.obj == "track" and v.name == "Keys" end)[1]
  local function version(of, id, rev, more) -- (a later version of `of`, as Cee would send it)
    local ev = band.json_decode(band.json_encode(of))
    ev.id, ev.rev, ev.base, ev.base_ev, ev.hlc, ev.user, ev.time, ev.hash = id, rev, of.rev, of.id, math.floor(T * 1000) + rev, "Cee", iso(T), nil
    for k, v in pairs(more or {}) do ev[k] = v end
    files[S4.dir .. "/events/" .. id .. ".json"] = ev
    return ev
  end
  T = T + 2
  S4.edit(J4, function(F) reaper.DeleteTrack(S4.track(J4, "Keys")) end)
  S4.recv(Q4)
  assert(not S4.track(Q4, "Keys"), "James's deletion of the track landed on Bee's")
  local tgone = S4.events(function(v) return v.obj == "track" and v.gone end)[1]
  T = T + 2
  local fgone = version(fx1, "Cee-20270115-150000Z-00001-0134", fx1.rev + 1, { gone = true, state = false })
  fgone.state = nil
  files[S4.dir .. "/events/" .. fgone.id .. ".json"] = fgone
  S4.recv(Q4)
  T = T + 2
  version(tgone, "Cee-20270115-150002Z-00002-0134", tgone.rev + 1, { gone = false, state = tr1.state, restored = true })
  S4.recv(Q4)
  assert(S4.track(Q4, "Keys") and not S4.track(Q4, "Keys").body:find("QUFB", 1, true), "the track is back on Bee's, bare")
  T = T + 2
  version(fgone, "Cee-20270115-150004Z-00003-0134", fgone.rev + 1, { gone = false, state = fx1.state })
  for _ = 1, 3 do Q4.F.clock = Q4.F.clock + 6; S4.recv(Q4) end
  assert(S4.track(Q4, "Keys").body:find("QUFB100AAAA", 1, true),
    "the new chain lands on Bee's (was: the knobs noted before the track went read as a knob turned since, and the chain waited for good)")
  print("rt-converge 13: a knob turned from a script isn't lost to a bandmate's chain landing before the next look")
end

-- ---- 14. REAPER's own Undo of a track deletion brings the track back for everyone (rt-r2's P1-6: read as a reopen, deleted again, errors) ------
do
  local S = studio("Conv14", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  fx_api(A); fx_api(B)
  S.edit(A, function(F) F.add_item(F.add_track("Gtr", nil, chain(100, 200)), midi(1, 2)); F.add_track("Keys") end)
  A.F.clock = A.F.clock + 70
  S.settle(A)
  S.recv(B)
  local gtr = S.track(A, "Gtr")
  local guid, body, item_guid, item_text = gtr.guid, gtr.body, gtr.items[1].guid, gtr.items[1].text
  -- (REAPER brings a deleted track back as its undo point had it: the same GUIDs, and no StudioSync id on it or its item)
  local function undo_delete(c)
    local t = c.F.add_track("Gtr", 1, body)
    t.guid, t.ext = guid, {}
    local it = c.F.add_item(t, item_text)
    it.guid, it.ext = item_guid, {}
    return t
  end
  T = T + 2
  S.edit(A, function(F) reaper.DeleteTrack(gtr) end)
  S.recv(B)
  assert(not S.track(A, "Gtr") and not S.track(B, "Gtr"), "James deleted Gtr: gone on both")
  logged = {}
  T = T + 2
  S.edit(A, function(F) undo_delete(A) end)
  A.F.clock = A.F.clock + 2
  S.settle(A)
  assert(S.track(A, "Gtr") and S.items(A, "Gtr") == 1, "REAPER's Undo of the deletion: the track stays back on James's (was: deleted again as 'the band deleted it since')")
  assert(not told("opened without its last save"), "and isn't taken for a file opened without its last save: " .. (told("opened without") or ""))
  for _ = 1, 2 do B.F.clock = B.F.clock + 6; S.recv(B) end
  assert(S.track(B, "Gtr") and S.items(B, "Gtr") == 1, "it's back on Bee's too, with its item")
  assert(S.track(B, "Gtr").body:find("ReaComp", 1, true), "and its plug-ins")
  -- a file really opened without its last save, with a track the band deleted since: the track goes again, and what was on it is passed over
  T = T + 2
  S.edit(B, function(F) reaper.DeleteTrack(S.track(B, "Gtr")) end)
  S.recv(A)
  assert(not S.track(A, "Gtr"), "Bee deleted it: gone on James's")
  local dead = {}
  local count = A.F.reaper.TrackFX_GetCount
  rawset(A.F.reaper, "TrackFX_GetCount", function(tr) assert(not dead[tr], "bad argument #1 to 'TrackFX_GetCount' (MediaTrack expected)"); return count(tr) end)
  local del = A.F.reaper.DeleteTrack
  rawset(A.F.reaper, "DeleteTrack", function(tr) dead[tr] = true; return del(tr) end)
  S.as(A)
  mirror.order_seen[tostring(A.F.proj)] = nil -- (the project's first look again: it was opened afresh)
  logged = {}
  undo_delete(A)
  A.F.changed()
  S.settle(A)
  assert(told("opened without its last save") and not S.track(A, "Gtr"), "an older file's copy of a track the band deleted: gone again, as before")
  assert(not told("mirror sync skipped"), "and nothing of the track is looked at once it's gone (was: its plug-ins read through the dead track, an error each): " .. (told("mirror sync skipped") or ""))
  print("rt-converge 14: Ctrl+Z after a track delete sends the track back; a reopened file's deleted track goes without errors")
end

-- ---- 15. (a pin, no fix: rt-r2's P1-5) which plug-in changes ask a bandmate who holds the track while they edit --------------------------------
do
  local hlc = math.floor(T * 1000)
  local function put(id, user, state, base, age)
    local ev = { type = "obj", obj = "fx", oid = "F-P15", id = id, user = user, state = state, base_ev = base, hlc = hlc - age * 1000, time = iso(T - age), mg = 1 }
    files[R .. "/events/" .. id .. ".json"] = ev
    return ev
  end
  local function c(eq, comp) return (chain(eq, comp):gsub("\n$", "")) end
  -- the chain was Cee's, an hour ago; James changes the EQ now, which makes the track his while he edits
  local added = put("Cee-20270115-070000Z-00001-0151", "Cee", c(100, 200), nil, 3600)
  local eq = put("James-20270115-080000Z-00001-0152", "James", c(150, 200), added.id, 5)
  assert(mirror.clashes(R, "fx", c(150, 250), eq, "James") == false, "a change to another plug-in of the chain than James changed: no ask, it merges by plug-in")
  assert(mirror.clashes(R, "fx", c(170, 200), eq, "James") == true, "a change to the plug-in he changed: asked")
  -- as rt-r2 ran it: James added both plug-ins two minutes before
  local added2 = put("James-20270115-075800Z-00001-0153", "James", c(100, 200), nil, 120)
  local eq2 = put("James-20270115-080000Z-00002-0154", "James", c(150, 200), added2.id, 5)
  assert(mirror.clashes(R, "fx", c(150, 250), eq2, "James") == true,
    "the other plug-in is his recent work too when he added the chain within the claim's ten minutes: asked (why P1-5 asked in rt-r2)")
  print("rt-converge 15: (pin) another plug-in than the claimer changed merges without an ask; one they added lately asks")
end

-- ---- 16. lanes that only read differently here, with no edit behind the look, don't go out (LinuxBox2's lane names, left by rt-fix6a) -----------
do
  local S = studio("Conv16", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  local function lanes(c, names, plays)
    local tr = S.track(c, "Rec")
    reaper.SetMediaTrackInfo_Value(tr, "I_FREEMODE", 2)
    reaper.SetMediaTrackInfo_Value(tr, "I_NUMFIXEDLANES", #names)
    for i, n in ipairs(names) do
      reaper.GetSetMediaTrackInfo_String(tr, "P_LANENAME:" .. (i - 1), n, true)
      reaper.SetMediaTrackInfo_Value(tr, "C_LANEPLAYS:" .. (i - 1), plays[i])
    end
  end
  local function lanes_of(c) S.as(c); return mirror.track_state(c.F.proj, S.track(c, "Rec"), false).lanenames end
  S.edit(A, function(F) F.add_track("Rec"); lanes(A, { "1", "Verse take 2", "Verse take 3" }, { 0, 0, 1 }) end)
  S.recv(B)
  assert(lanes_of(B) == "1,Verse take 2,Verse take 3", "the band's lane names on Bee's (" .. lanes_of(B) .. ")")
  local function bee_sent() return #S.events(function(v) return v.obj == "track" and v.user == "Bee" end) end
  -- Bee's REAPER reads the lanes its own way, some seconds after opening: nobody edited
  T = T + 2
  S.as(B)
  logged = {}
  lanes(B, { "1", "2", "3" }, { 2, 0, 2 })
  S.settle(B)
  assert(bee_sent() == 0, "it doesn't go out (was: sent, and the band's lane names were replaced by 1, 2, 3 on every computer)")
  assert(told("lanes read differently here"), "and it's said once")
  S.recv(A)
  assert(lanes_of(A) == "1,Verse take 2,Verse take 3", "James keeps the band's lane names")
  -- a lane Bee renames herself has an edit behind it: that goes out
  T = T + 40
  B.F.clock = B.F.clock + 40
  S.edit(B, function(F) lanes(B, { "1", "2", "Chorus" }, { 2, 0, 2 }) end)
  assert(bee_sent() == 1, "Bee's own rename of a lane goes out")
  S.recv(A)
  assert(lanes_of(A) == "1,2,Chorus", "and lands on James's (" .. lanes_of(A) .. ")")
  print("rt-converge 16: lanes that read differently with nobody editing aren't sent; a lane renamed by hand is")
end

-- ---- 17. a merge isn't built while a version it rests on is still on its way (the soak's seed 43: one merge id, two contents) ------------------
do
  local hlc = math.floor(T * 1000)
  local function put(id, user, notes, base, n)
    local ev = { type = "obj", obj = "item", oid = "I-M17", id = id, user = user, state = midi(8, 4, notes), base_ev = base, rev = n, hlc = hlc + n, time = iso(T) }
    files[R .. "/events/" .. id .. ".json"] = ev
    return ev
  end
  local function events_of(st) local t = {}; for l in st:gmatch("[^\n]+") do if l:match("^E ") then t[#t + 1] = l end end; return table.concat(t, " / ") end
  local root = put("James-20270115-100000Z-00001-1701", "James", "E 0 90 43 60\nE 480 80 43 00\nE 0 b0 07 64", nil, 1)
  -- Bee draws a controller value, Cee changes it; James, apart from them, changes the first value and then undoes that
  local bee = put("Bee-20270115-100002Z-00001-1702", "Bee", "E 0 90 43 60\nE 480 80 43 00\nE 0 b0 07 64\nE 307 b0 07 70", root.id, 2)
  local cee = put("Cee-20270115-100006Z-00001-1703", "Cee", "E 0 90 43 60\nE 480 80 43 00\nE 0 b0 07 64\nE 307 b0 07 72", bee.id, 3)
  local j1 = put("James-20270115-100003Z-00002-1704", "James", "E 0 90 43 60\nE 480 80 43 00\nE 0 b0 07 6e", root.id, 2)
  local j2 = put("James-20270115-100004Z-00003-1705", "James", "E 0 90 43 60\nE 480 80 43 00\nE 0 b0 07 64", j1.id, 3)
  local mid = mirror.merge_id(cee.id, j2.id)
  -- James's first change hasn't reached this computer yet (his undo came over the link, ahead of Syncthing's copy of what it was built on)
  local j1_path = R .. "/events/" .. j1.id .. ".json"
  local held = files[j1_path]
  files[j1_path] = nil
  mirror.base_missing = nil
  local early = mirror.event_file(R, mid)
  assert(early == nil and mirror.base_missing == true, "no merge while a version one side rests on isn't here (was: put together from 'the older of their two bases', and kept)")
  files[j1_path] = held
  local m = mirror.event_file(R, mid)
  assert(m and events_of(m.state) == events_of(cee.state), "once it's here: the merge every computer builds, Cee's value over a base James's undo left as it was (" .. events_of(m and m.state or "") .. ")")
  print("rt-converge 17: a merge waits for the versions it rests on, and is the same on every computer")
end

-- ---- 18. an item moved onto a track a bandmate deleted that moment goes with the track on every computer (the soak's seed 103) ----------------
do
  local S = studio("Conv18", "everyone")
  local A, B, C = S.computer("James"), S.computer("Bee"), S.computer("Cee")
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)); F.add_track("Tmp") end)
  S.recv(B); S.recv(C)
  -- Bee deletes Tmp; Cee, who hasn't that yet, moves the item onto it
  T = T + 2
  local seen = {}
  for p in pairs(files) do seen[p] = true end
  S.edit(B, function(F) reaper.DeleteTrack(S.track(B, "Tmp")) end)
  local gone
  for p, v in pairs(files) do if not seen[p] and type(v) == "table" and v.obj == "track" and v.gone then gone = v end end
  S.edit(C, function(F) reaper.MoveMediaItemToTrack(S.track(C, "Keys").items[1], S.track(C, "Tmp")) end)
  assert(S.items(C, "Tmp") == 1, "moved on Cee's")
  for _ = 1, 2 do S.recv(A); S.recv(B); S.recv(C) end
  assert(not S.track(A, "Tmp") and not S.track(B, "Tmp") and not S.track(C, "Tmp"), "Tmp is gone everywhere")
  assert(S.items(C, "Keys") == 0, "on Cee's the item went with the track it was moved to, as before")
  assert(S.items(A, "Keys") == 0 and S.items(B, "Keys") == 0,
    "and on the others too (was: it stayed on Keys there, where Cee's move never landed): " .. S.items(A, "Keys") .. " / " .. S.items(B, "Keys"))
  -- the track comes back (its deletion undone): the item with it, where Cee put it, on all three
  local first = S.events(function(v) return v.oid == gone.oid and not v.gone end)[1]
  local back = band.json_decode(band.json_encode(first))
  back.id, back.rev, back.base, back.base_ev, back.hlc, back.user = "Bee-20270115-110000Z-00099-0018", gone.rev + 1, gone.rev, gone.id, gone.hlc + 5, "Bee"
  files[S.dir .. "/events/" .. back.id .. ".json"] = back
  for _ = 1, 2 do S.recv(A); S.recv(B); S.recv(C) end
  assert(S.items(A, "Tmp") == 1 and S.items(B, "Tmp") == 1 and S.items(C, "Tmp") == 1, "back with its track on all three: " .. S.items(A, "Tmp") .. S.items(B, "Tmp") .. S.items(C, "Tmp"))
  print("rt-converge 18: an item moved onto a track deleted that moment goes with it everywhere, and comes back with it")
end

-- ---- 19. deleting an item goes out though a copy of its grey stand-in is still here (the soak at 150 edits, seed 6042) -------------------------
do
  local S = studio("Conv19", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)); F.add_track("Gtr") end)
  S.recv(B)
  local item = S.track(B, "Keys").items[1]
  local oid = item.ext.band_oid
  -- (what duplicating a track or a stretch leaves while a take's audio is still arriving: a copy of the stand-in, with the take's id)
  S.as(B)
  mirror.placeholder(S.track(B, "Gtr"), oid, midi(1, 2), "Keys")
  S.settle(B)
  assert(S.items(B, "Gtr") == 1 and #S.events(function(v) return v.oid == oid end) == 1, "a stand-in is never sent")
  T = T + 2
  S.edit(B, function(F) F.remove_item(item) end)
  assert(#S.events(function(v) return v.oid == oid and v.gone end) == 1, "the item's deletion goes out (was: the stand-in read as the item still here, and nothing was sent)")
  assert(S.items(B, "Gtr") == 0, "and the stand-in for it goes with it")
  S.recv(A)
  assert(S.items(A, "Keys") == 0, "deleted on James's too")
  print("rt-converge 19: an item's deletion goes out past a stand-in carrying its id")
end

-- ---- 20. a deletion waiting for an answer, and the band deletes the item's track meanwhile: its return still lands (the soak, seed 5045) -------
do
  local S = studio("Conv20", "open")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_item(F.add_track("Gtr"), midi(1, 2)); F.add_track("Keys") end)
  S.recv(B)
  local oid = S.track(B, "Gtr").items[1].ext.band_oid
  local toid = S.track(B, "Gtr").ext.band_oid
  T = T + sync.AUTO_IDLE + 120
  files[S.dir .. "/claims/Cee.json"] = { user = "Cee", time = iso(T), tracks = { "Gtr" }, since = { ["tracks:gtr"] = iso(T) } }
  here_now = { James = true, Bee = true, Cee = true } -- (Cee is here: she's asked, and Bee's deletion waits for her answer)
  T = T + 5
  logged = {}
  S.as(B)
  B.F.remove_item(S.track(B, "Gtr").items[1])
  B.edited = B.F.clock + 1
  for _ = 1, 3 do S.look(B) end -- (a look that waits for an answer never settles: looked at as Live sync does)
  assert(told("asked Cee to release Gtr") and #S.events(function(v) return v.oid == oid and v.gone end) == 0, "Bee's deletion waits for Cee's answer: nothing sent")
  -- Cee deletes Gtr herself, with its item
  local function version(of, id, rev, more)
    local ev = band.json_decode(band.json_encode(of))
    ev.id, ev.rev, ev.base, ev.base_ev, ev.hlc, ev.user, ev.time = id, rev, of.rev, of.id, of.hlc + 5000, "Cee", iso(T)
    for k, v in pairs(more or {}) do ev[k] = v end
    files[S.dir .. "/events/" .. id .. ".json"] = ev
    return ev
  end
  local item1 = S.events(function(v) return v.oid == oid end)[1]
  local track1 = S.events(function(v) return v.oid == toid end)[1]
  T = T + 2
  local tgone = version(track1, "Cee-20270115-100000Z-00001-0020", track1.rev + 1001, { gone = true })
  local igone = version(item1, "Cee-20270115-100000Z-00002-0020", item1.rev + 1001, { gone = true })
  S.recv(B, true); S.look(B)
  assert(not S.track(B, "Gtr"), "Gtr is gone on Bee's")
  -- and takes that back: the track and its item return
  T = T + 2
  version(tgone, "Cee-20270115-100002Z-00003-0020", tgone.rev + 1, { gone = false, state = track1.state })
  version(igone, "Cee-20270115-100002Z-00004-0020", igone.rev + 1, { gone = false, state = item1.state })
  for _ = 1, 2 do S.recv(B, true); S.look(B) end
  assert(S.items(B, "Gtr") == 1, "the item is back with its track (was: held back for good behind Bee's deletion, which nothing was left to answer): " .. S.items(B, "Gtr"))
  here_now = {}
  print("rt-converge 20: a deletion waiting for an answer doesn't hold the item back once the band has deleted it")
end

-- ---- 21. an item moved onto a track deleted meanwhile, its versions arriving newest first: the older one doesn't bring it back (seed 5010) -----
do
  local S = studio("Conv21", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_track("Keys"); F.add_track("Tmp") end)
  S.recv(B)
  -- apart: Bee records an item on Keys and moves it to Tmp; James deletes Tmp
  T = T + 2
  local before = {}
  for p in pairs(files) do before[p] = true end
  S.edit(B, function(F) F.add_item(S.track(B, "Keys"), midi(1, 2)) end)
  local oid = S.track(B, "Keys").items[1].ext.band_oid
  T = T + mirror.SESSION_SECS + 5 -- (a second edit of it, not the same one going on)
  S.edit(B, function(F) reaper.MoveMediaItemToTrack(S.track(B, "Keys").items[1], S.track(B, "Tmp")) end)
  local bees = {}
  for p, v in pairs(files) do if not before[p] then bees[p] = v; files[p] = nil end end -- (Bee's changes haven't reached James)
  local made, moved
  for p, v in pairs(bees) do if type(v) == "table" and v.oid == oid then if v.track == S.track(B, "Tmp").ext.band_oid then moved = p else made = p end end end
  assert(made and moved, "Bee's two versions of the item: made on Keys, moved to Tmp")
  S.edit(A, function(F) reaper.DeleteTrack(S.track(A, "Tmp")) end)
  for p, v in pairs(bees) do if p ~= made then files[p] = v end end -- (Syncthing brings the later version first)
  S.recv(B)
  assert(not S.track(B, "Tmp") and S.items(B, "Keys") == 0, "on Bee's the item went with Tmp")
  S.recv(A)
  files[made] = bees[made] -- (and the version it was made with after)
  for _ = 1, 2 do S.recv(A); S.recv(B) end
  assert(S.items(A, "Keys") == 0, "on James's too: the older version doesn't land over the one that went with Tmp (was: the item on Keys here alone): " .. S.items(A, "Keys"))
  assert(S.items(B, "Keys") == 0, "and it stays gone on Bee's")
  -- Tmp comes back (its deletion taken back): the item with it, where Bee moved it, on both
  local gone = S.events(function(v) return v.obj == "track" and v.gone end)[1]
  local back = band.json_decode(band.json_encode(S.events(function(v) return v.oid == gone.oid and not v.gone end)[1]))
  back.id, back.rev, back.base, back.base_ev, back.hlc, back.user = "James-20270115-120000Z-00099-0021", gone.rev + 1, gone.rev, gone.id, gone.hlc + 5, "James"
  files[S.dir .. "/events/" .. back.id .. ".json"] = back
  for _ = 1, 2 do S.recv(A); S.recv(B) end
  assert(S.items(A, "Tmp") == 1 and S.items(B, "Tmp") == 1, "back with its track on both: " .. S.items(A, "Tmp") .. S.items(B, "Tmp"))
  print("rt-converge 21: an item's version on a deleted track stands though its earlier versions land later")
end

-- ---- 22. Undo of a marker change, a bandmate's tempo change since: the markers on the map in place (the soak's undo probe, seed 3003) ---------
do
  local undo = require("undo")
  local S = studio("Conv22", "everyone")
  S.timeline = true
  local B, C = S.computer("Bee"), S.computer("Cee")
  S.edit(C, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S.recv(B)
  S.edit(C, function(F) F.add_marker(false, 8, 8, "Cue"); F.add_marker(true, 12, 16, "Verse") end)
  S.recv(B)
  local function marks(c)
    S.as(c)
    local t = {}
    for _, m in ipairs(band.capture_markers(c.F.proj)) do t[#t + 1] = string.format("%s@%.3f", m.name, m.pos) .. (m.region and string.format("-%.3f", m["end"]) or "") end
    return table.concat(t, ",")
  end
  assert(marks(B) == "Cue@8.000,Verse@12.000-16.000", "the markers on Bee's (" .. marks(B) .. ")")
  -- Bee renames the marker and takes the region out (one act); then Cee sets the tempo from 120 to 100: REAPER moves the marker to 9.6 s
  T = T + 2
  S.edit(B, function(F)
    local m = F.markers[1]
    reaper.SetProjectMarker4(F.proj, m.num, m.region, m.pos, m.rend, "N1", 0)
    reaper.DeleteProjectMarker(F.proj, F.markers[2].num, true)
  end)
  S.recv(C)
  assert(marks(C) == "N1@8.000", "Bee's change on Cee's (" .. marks(C) .. ")")
  T = T + 2
  S.edit(C, function(F) reaper.SetTempoTimeSigMarker(F.proj, 0, 0, -1, -1, 100, 4, 4, false) end)
  S.recv(B)
  assert(marks(B) == "N1@9.600" and marks(C) == "N1@9.600", "Cee's tempo moved the marker on both (" .. marks(B) .. " / " .. marks(C) .. ")")
  local function step(redo)
    S.as(B)
    B.F.clock = B.F.clock + 1
    T = T + 2
    local res, why = undo.step(B.F.proj, B.cfg, S.b, redo, {})
    S.settle(B)
    return tostring(res or why)
  end
  local u = step(false)
  -- (the markers are objects since rt-sync3a: the Undo's words are an object Undo's, so "changed the markers" (sync.timeline_words) went)
  assert(not u:find("bpm", 1, true), "the Undo doesn't name the tempo it was made under (rt-r4): " .. u)
  assert(marks(B) == "Cue@9.600,Verse@14.400-19.200",
    "Bee's Undo: the old name on the marker where it is now, the region back on its beats (was: N1 stayed, with a second Cue at 8 s and the region at 12): " .. u .. "; " .. marks(B))
  local r = step(true)
  assert(marks(B) == "N1@9.600", "and her Redo: as before the Undo (" .. r .. "; " .. marks(B) .. ")")
  S.recv(C)
  assert(marks(C) == "N1@9.600", "on Cee's too (" .. marks(C) .. ")")
  print("rt-converge 22: Undo of a marker change compares markers on the map in place")
end

-- ---- 23. Undo of a marker change goes back to the version it was made on (the soak's undo probe, seed 6002) ------------------------------------
do
  local undo = require("undo")
  local S = studio("Conv23", "everyone")
  S.timeline = true
  local B, C = S.computer("Bee"), S.computer("Cee")
  S.edit(C, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S.recv(B)
  S.edit(C, function(F) F.add_marker(false, 8, 8, "Cue"); F.add_marker(true, 12, 16, "R") end)
  S.recv(B)
  local function marks(c)
    S.as(c)
    local t = {}
    for _, m in ipairs(band.capture_markers(c.F.proj)) do t[#t + 1] = string.format("%s@%g", m.name, m.pos) end
    return table.concat(t, ",")
  end
  local function rename(c, to) S.edit(c, function(F) local m = F.markers[1]; reaper.SetProjectMarker4(F.proj, m.num, m.region, m.pos, m.rend, to, 0) end) end
  T = T + 2
  rename(C, "N1")
  S.recv(B)
  assert(marks(B) == "N1@8,R@12", "Cee's rename on Bee's (" .. marks(B) .. ")")
  -- Cee renames it back; before that reaches Bee, she moves the region (her change is the later of the two, and wasn't made on Cee's)
  T = T + 2
  local snap = {}
  for p, v in pairs(files) do snap[p] = v end
  rename(C, "Cue")
  local cees = {}
  for p, v in pairs(files) do if snap[p] ~= v then cees[p] = v; files[p] = snap[p] end end
  T = T + 2
  S.edit(B, function(F) local m = F.markers[2]; reaper.SetProjectMarker4(F.proj, m.num, true, 13, 17, m.name, 0) end)
  for p, v in pairs(cees) do if files[p] == snap[p] then files[p] = v end end
  S.recv(B); S.recv(C)
  -- (markers are objects since rt-sync3a: Cee's rename back and Bee's move are changes to two objects, and both stand. The timeline, newest
  -- wins, kept Bee's whole list and lost Cee's rename: "N1@8,R@13")
  assert(marks(B) == "Cue@8,R@13" and marks(C) == "Cue@8,R@13", "Cee's rename and Bee's move, both, on both (" .. marks(B) .. " / " .. marks(C) .. ")")
  local function step(redo)
    S.as(B)
    B.F.clock = B.F.clock + 1
    T = T + 2
    local res, why = undo.step(B.F.proj, B.cfg, S.b, redo, {})
    S.settle(B)
    return tostring(res or why)
  end
  local u = step(false)
  assert(marks(B) == "Cue@8,R@12", "Bee's Undo takes back her move of the region and nothing else (was: Cee's rename too, which Bee's change was never made on): " .. u .. "; " .. marks(B))
  local r = step(true)
  assert(marks(B) == "Cue@8,R@13", "and her Redo: the region where she moved it (" .. r .. "; " .. marks(B) .. ")")
  -- a marker Bee renamed, renamed again by Cee since: Bee's Undo leaves it as Cee has it (the soak's undo probe, seed 6002 again)
  T = T + 2
  rename(B, "B1")
  S.recv(C)
  T = T + 2
  rename(C, "C1")
  S.recv(B)
  assert(marks(B) == "C1@8,R@13", "Cee's name on Bee's (" .. marks(B) .. ")")
  step(false)
  -- (a marker is an object since rt-sync3a, so this is Undo from ancestry's rule (rt-sync2i): where both changed one thing, going back wins,
  -- as for a track's name. One marker either way: the timeline's Undo once put the old name beside it, two markers on one place)
  assert(marks(B) == "Cue@8,R@13", "Bee's Undo of her rename: the name she renamed goes back, on the one marker: " .. marks(B))
  print("rt-converge 23: Undo of a timeline change goes back to the version it was made on")
  -- (rt-sync2i) Undo takes your newest act by your own clock: Bee moves Keys' item and then, in the same second, the cue marker. The marker
  -- goes back first. A timeline change carries the clock (`hlc`) as object changes do; by its second alone it sat before the item's move.
  T = T + 2
  S.as(B); reaper.SetExtState("BandSync", "hlc", string.format("%d", T * 1000 + 500), false) -- (half a second into it, as a real clock is)
  S.edit(B, function(F) reaper.SetMediaItemInfo_Value(S.track(B, "Keys").items[1], "D_POSITION", 3) end)
  S.edit(B, function(F) local m = F.markers[1]; reaper.SetProjectMarker4(F.proj, m.num, m.region, 9, m.rend, m.name, 0) end)
  -- (a marker is an object since rt-sync3a: its change carries its maker's clock as any object's does)
  assert(marks(B) == "Cue@9,R@13", "(the marker moved: " .. marks(B) .. ")")
  local u2 = step(false)
  assert(marks(B) == "Cue@8,R@13" and math.abs(reaper.GetMediaItemInfo_Value(S.track(B, "Keys").items[1], "D_POSITION") - 3) < 1e-9,
    "Bee's Undo takes the marker back first, her later act in that second (was: the item's move, by the timeline's second): " .. u2 .. "; " .. marks(B))
  print("rt-converge 23 (rt-sync2i): Undo goes by your own clock, a timeline change's too")
end

-- ---- 24. a note the claimer moved, transposed by you, then moved by you again: the second move asks (rt-r3's P1-8, second part) ----------------
do
  local function item(...) -- notes { tick, pitch, len } -> an item's state with one MIDI take (as tests/test_0_60_rt_fix6a.lua)
    local evs = {}
    for _, n in ipairs({ ... }) do
      evs[#evs + 1] = { n[1], string.format("90 %02x 60", n[2]) }
      evs[#evs + 1] = { n[1] + n[3], string.format("80 %02x 00", n[2]) }
    end
    table.sort(evs, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
    local lines, last = {}, 0
    for _, e in ipairs(evs) do lines[#lines + 1] = string.format("E %d %s", e[1] - last, e[2]); last = e[1] end
    lines[#lines + 1] = string.format("E %d b0 7b 00", 3840 - last)
    return "<ITEM\nPOSITION 0\nLENGTH 4\nTAKE\nNAME \"k\"\n<SOURCE MIDI\nHASDATA 1 960 QN\n" .. table.concat(lines, "\n") .. "\n>\n>\n"
  end
  local hlc = math.floor(T * 1000)
  local function put(id, user, state, base, age)
    local ev = { type = "obj", id = id, user = user, obj = "item", oid = "I-P24", state = state, base_ev = base, hlc = hlc - age * 1000, time = iso(T - age) }
    files[R .. "/events/" .. id .. ".json"] = ev
    return ev
  end
  -- the note was there for an hour; James moved it a beat later two minutes ago (his auto-claim is on); the laptop transposed it right after
  local first = put("Laptop-20270115-070000Z-00001-0241", "Laptop", item({ 0, 48, 960 }, { 1920, 55, 960 }), nil, 3600)
  local moved = put("James-20270115-075800Z-00001-0242", "James", item({ 960, 48, 960 }, { 1920, 55, 960 }), first.id, 120)
  local up = put("Laptop-20270115-075801Z-00002-0243", "Laptop", item({ 960, 50, 960 }, { 1920, 55, 960 }), moved.id, 119)
  assert(mirror.clashes(R, "item", up.state, moved, "James") == false, "the transposition of the note James moved: no ask (rt-fix6a, as before)")
  assert(mirror.clashes(R, "item", item({ 1920, 50, 960 }, { 1920, 55, 960 }), up, "James") == true,
    "the same note moved again, on top of the laptop's own transposition: its start is James's work, asked (was: not asked, it went out)")
  assert(mirror.clashes(R, "item", item({ 960, 52, 960 }, { 1920, 55, 960 }), up, "James") == false, "transposed again: its pitch was never James's, no ask")
  assert(mirror.clashes(R, "item", item({ 960, 50, 960 }, { 1920, 57, 960 }), up, "James") == false, "another note: no ask")
  assert(mirror.clashes(R, "item", item({ 1920, 55, 960 }), up, "James") == true, "the note taken away: asked")
  print("rt-converge 24: a note the claimer moved stays theirs through your own change to it")
end

-- ---- 25. an edit sent past an auto-claim whose claimer the link can't reach lands at once on the others too (rt-r3: 60-120 s) -----------------
do
  local S = studio("Conv25", "open")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S.recv(B)
  local oid = S.track(A, "Keys").items[1].ext.band_oid
  local first = S.events(function(v) return v.oid == oid end)[1]
  -- Cee, whom the link doesn't reach, moved the item a moment ago: her auto-claim is on Keys
  T = T + sync.AUTO_IDLE + 120
  files[S.dir .. "/claims/Cee.json"] = { user = "Cee", time = iso(T), tracks = { "Keys" }, since = { ["tracks:keys"] = iso(T) }, auto = { ["tracks:keys"] = iso(T) } }
  local cees = band.json_decode(band.json_encode(first))
  cees.id, cees.rev, cees.base, cees.base_ev, cees.hlc, cees.user, cees.time = "Cee-20270115-130000Z-00001-0025", first.rev + 1, first.rev, first.id, math.floor(T * 1000), "Cee", iso(T)
  cees.state, cees.hash, cees.pos = first.state:gsub("POSITION [^\n]+", "POSITION 6.000000"), nil, 3 -- (in beats as it travels: 3 s at 120 is quarter note 6. rt-sync2f)
  files[S.dir .. "/events/" .. cees.id .. ".json"] = cees
  T = T + 5
  S.recv(A); S.recv(B)
  local function pos_of(c) return num(S.track(c, "Keys").items[1].text, "POSITION") end
  assert(pos_of(A) == 3 and pos_of(B) == 3, "Cee's move on both (" .. pos_of(A) .. " / " .. pos_of(B) .. ")")
  here_now = { James = true, Bee = true, Cee = true }
  claimask.reachable = function(_, _, u) if u == "Cee" then return false end return nil end
  logged = {}
  T = T + 2
  S.edit(A, function(F) local it = S.track(A, "Keys").items[1]; F.set_text(it, (it.text:gsub("POSITION [^\n]+", "POSITION 5"))) end)
  assert(told("the direct link can't reach them to ask"), "James's move went out past Cee's auto-claim, and says why (rt-fix6a)")
  local sent = S.events(function(v) return v.oid == oid and v.user == "James" and v.rev > cees.rev end)[1]
  assert(sent and sent.unasked == true, "the change says its sender couldn't ask")
  S.recv(B)
  assert(pos_of(B) == 5, "and it lands on Bee's at once, as it went out (was: held back a minute for Cee's auto-claim): " .. pos_of(B))
  -- a lasting claim of Cee's, and a change past it (a modified StudioSync's, say): it lands on Bee's at once too. Nothing is refused on receive
  -- (rt-sync2h, option A): a lasting claim is held by the editor's own StudioSync (W.refuse), and the studio's floor keeps out one too old to ask
  files[S.dir .. "/claims/Cee.json"] = { user = "Cee", time = iso(T), tracks = { "Keys" }, since = { ["tracks:keys"] = iso(T - 60) } }
  local forged = band.json_decode(band.json_encode(sent))
  forged.id, forged.rev, forged.base, forged.base_ev, forged.hlc, forged.time = "James-20270115-130100Z-00009-0025", sent.rev + 1, sent.rev, sent.id, sent.hlc + 9000, iso(T + 1)
  forged.state, forged.hash, forged.pos = sent.state:gsub("POSITION [^\n]+", "POSITION 7"), nil, 7
  files[S.dir .. "/events/" .. forged.id .. ".json"] = forged
  T = T + 2
  S.recv(B, true)
  assert(pos_of(B) == 3.5, "a change past a claim made on purpose lands at once as well (was: held back a minute, then landed anyway): " .. pos_of(B))
  claimask.reachable = function() return nil end
  here_now = {}
  print("rt-converge 25: a change sent past an unreachable auto-claimer lands at once on the computers the link reaches")
end

-- ---- 26. deleting a track you'd auto-claimed lets the claim go; a bandmate's edit held for your answer goes with the track (rt-r3) -------------
do
  local S = studio("Conv26", "open")
  local A, B = S.computer("James"), S.computer("Bee")
  here_now = { James = true, Bee = true }
  S.look(A); S.look(B) -- (each project's first look: what's edited after it is an edit, mirror.user_edited)
  S.edit(A, function(F) F.add_item(F.add_track("Take"), midi(1, 2)); F.add_track("Keys") end)
  local function claims(user)
    for p, v in pairs(files) do
      if p:find(S.dir .. "/claims/", 1, true) and type(v) == "table" and v.user == user then return table.concat(v.tracks or {}, ",") end
    end
    return ""
  end
  assert(claims("James"):find("Take", 1, true), "James's auto-claim on the track he made (" .. claims("James") .. ")")
  S.recv(B)
  -- Bee moves the item: James is asked, and her move waits here
  T = T + 2
  logged = {}
  S.as(B)
  local it = S.track(B, "Take").items[1]
  B.F.set_text(it, (it.text:gsub("POSITION 1", "POSITION 4")))
  B.edited = B.F.clock + 1
  for _ = 1, 2 do S.look(B) end
  assert(told("asked James to release Take") and #S.events(function(v) return v.user == "Bee" end) == 0, "Bee's move is held for James's answer")
  -- James deletes the track
  T = T + 2
  logged = {}
  S.edit(A, function(F) reaper.DeleteTrack(S.track(A, "Take")) end)
  assert(not claims("James"):find("Take", 1, true), "his auto-claim goes with the track he deleted (was: on for ten more minutes): " .. claims("James"))
  assert(told("let go of your claim on Take: you deleted it"), "and the log says so")
  -- an ask about it that crossed with the deletion: answered Release at once, nobody is prompted
  logged = {}
  S.as(A)
  claimask.on_ask(A.cfg, S.b, { id = "ask-26", from = "Bee", to = "James", thing = { kind = "tracks", name = "Take" } })
  local answered
  for _, m in ipairs(wire) do if m.kind == "claim_answer" and m.d.id == "ask-26" then answered = m.d.answer end end
  assert(answered == "release" and not told("wants to edit Take"), "an ask about the deleted track isn't put to James (was: Release or Keep for a track he'd deleted): " .. tostring(answered))
  -- the deletion lands on Bee's: the track goes, and her held move of the band's item with it
  logged = {}
  S.recv(B, true); S.look(B)
  assert(not S.track(B, "Take"), "Take is gone on Bee's")
  assert(not S.track(B, "Take (yours, not sent)"), "with her held move of it: nothing is left to answer (was: kept as 'Take (yours, not sent)')")
  S.look(B)
  assert(S.names(B) == "Keys", "and it stays that way (" .. S.names(B) .. ")")
  here_now = {}
  print("rt-converge 26: a deleted track's auto-claim goes with it, and an edit held for its deleter's answer goes with the track")
end

-- ---- 27. a deleted track comes back where it sat when it was deleted (the soak's undo probe, seeds 6037 and 7055) -------------------------------
do
  local undo = require("undo")
  local S = studio("Conv27", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.settle(A); S.settle(B) -- (both have looked at the song before: its first tracks go out ranked, as a room's do (rt-rank 14). rt-sync2i)
  S.edit(A, function(F) F.add_track("Drums"); F.add_track("Bass") end)
  S.recv(B)
  local function step(c, redo)
    S.as(c)
    c.F.clock = c.F.clock + 1
    T = T + 2
    local res, why = undo.step(c.F.proj, c.cfg, S.b, redo, {})
    S.settle(c)
    return tostring(res or why)
  end
  -- James adds a track at the top; Bee then adds one above it, so James's sits second with no new version of its own
  T = T + 2
  S.edit(A, function(F) F.add_track("New", 1) end)
  S.recv(B)
  T = T + 2
  S.edit(B, function(F) F.add_track("Top", 1) end)
  S.recv(A)
  assert(S.names(A) == "Top, New, Drums, Bass" and S.names(B) == S.names(A), "the song on both (" .. S.names(A) .. " / " .. S.names(B) .. ")")
  -- James's Undo takes his track away, his Redo brings it back: second again
  local u = step(A, false)
  assert(S.names(A) == "Top, Drums, Bass", "James's Undo takes his track away (" .. u .. "; " .. S.names(A) .. ")")
  local gone = S.events(function(v) return v.obj == "track" and v.gone and v.name == "New" end)[1]
  assert(gone and gone.was_after == nil, "its deletion names no track it sat under: its rank says where it goes (rt-sync2i)")
  S.recv(B)
  local r = step(A, true)
  assert(S.names(A) == "Top, New, Drums, Bass", "and his Redo brings it back where it sat (was: at the top, where it was first made): " .. r .. "; " .. S.names(A))
  S.recv(B)
  assert(S.names(B) == "Top, New, Drums, Bass", "on Bee's too (" .. S.names(B) .. ")")
  -- two tracks made in one act and taken away by one Undo come back in their order (each deletion names where its track sat before the act)
  T = T + 2
  S.edit(A, function(F) F.add_track("P1"); F.add_track("P2") end)
  S.recv(B)
  assert(S.names(A) == "Top, New, Drums, Bass, P1, P2", "two more tracks (" .. S.names(A) .. ")")
  step(A, false)
  assert(S.names(A) == "Top, New, Drums, Bass", "one Undo takes both away (" .. S.names(A) .. ")")
  S.recv(B)
  step(A, true)
  assert(S.names(A) == "Top, New, Drums, Bass, P1, P2", "and the Redo brings them back in their order (" .. S.names(A) .. ")")
  S.recv(B)
  assert(S.names(B) == "Top, New, Drums, Bass, P1, P2", "on Bee's too (" .. S.names(B) .. ")")
  step(A, false)
  S.recv(B)
  assert(S.names(A) == "Top, New, Drums, Bass" and S.names(B) == S.names(A), "(taken away again for what follows)")
  -- the same for a track deleted by hand in REAPER (the look sends that deletion) and brought back by Undo
  T = T + 2
  S.edit(A, function(F) reaper.DeleteTrack(S.track(A, "New")) end)
  local by_hand = S.events(function(v) return v.obj == "track" and v.gone and v.name == "New" and not v.undoes and not v.redoes end)[1]
  assert(by_hand and by_hand.was_after == nil, "nor does a deletion made in REAPER")
  S.recv(B)
  step(A, false)
  assert(S.names(A) == "Top, New, Drums, Bass", "Undo of the deletion: back where it sat (" .. S.names(A) .. ")")
  S.recv(B)
  assert(S.names(B) == "Top, New, Drums, Bass", "on Bee's too (" .. S.names(B) .. ")")
  print("rt-converge 27: a deleted track comes back where it sat")
end

-- ---- 28. a computer catching up: an item's older versions don't wait for ever on a track deleted since (the soak's late joiner, seed 7051) ------
do
  -- a. two changes made apart, the newer a move onto a track that a third person deleted that moment: their merge has no track to land on
  local S = studio("Conv28", "everyone")
  local A, B, C = S.computer("James"), S.computer("Bee"), S.computer("Cee")
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)); F.add_track("Tmp") end)
  S.recv(B); S.recv(C)
  T = T + 2
  S.edit(C, function(F) local it = S.track(C, "Keys").items[1]; F.set_text(it, (it.text:gsub("FADEIN 1 0 ", "FADEIN 1 0.5 "))) end)
  T = T + 2
  S.edit(B, function(F) reaper.MoveMediaItemToTrack(S.track(B, "Keys").items[1], S.track(B, "Tmp")) end)
  S.edit(A, function(F) reaper.DeleteTrack(S.track(A, "Tmp")) end)
  for _ = 1, 3 do S.recv(A); S.recv(B); S.recv(C) end
  local D = S.computer("Dee") -- (opens the song now)
  for _ = 1, 3 do S.recv(D) end
  for _, c in ipairs({ A, B, C, D }) do
    S.as(c)
    assert(S.names(c) == "Keys" and S.items(c, "Keys") == 0, "Tmp and the item moved onto it are gone on " .. c.user .. "'s: " .. S.names(c) .. " / " .. S.items(c, "Keys"))
    assert(sync.pending_events(c.F.proj, c.cfg, "Conv28", "main") == 0,
      "and nothing is still to come there (was: the merge of the two changes waited for its track for good): " .. sync.pending_events(c.F.proj, c.cfg, "Conv28", "main"))
  end

  -- b. an edit a deletion had beaten, the item brought back, then moved onto a track deleted that moment
  local S2 = studio("Conv28b", "everyone")
  local A2, B2 = S2.computer("James"), S2.computer("Bee")
  S2.edit(A2, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)); F.add_track("Tmp") end)
  S2.recv(B2)
  local oid = S2.track(A2, "Keys").items[1].ext.band_oid
  local first = S2.events(function(v) return v.oid == oid end)[1]
  T = T + 2
  S2.edit(A2, function(F) F.remove_item(S2.track(A2, "Keys").items[1]) end)
  S2.edit(B2, function(F) local it = S2.track(B2, "Keys").items[1]; F.set_text(it, (it.text:gsub("FADEIN 1 0 ", "FADEIN 1 0.5 "))) end)
  for _ = 1, 2 do S2.recv(A2); S2.recv(B2) end
  assert(S2.items(A2, "Keys") == 0 and S2.items(B2, "Keys") == 0, "James's deletion beat Bee's edit, made without seeing it")
  local gone = S2.events(function(v) return v.oid == oid and v.gone end)[1]
  local back = band.json_decode(band.json_encode(first))
  back.id, back.rev, back.base, back.base_ev, back.hlc, back.user, back.restored = "Cee-20270115-140000Z-00098-0028", gone.rev + 1, gone.rev, gone.id, gone.hlc + 5, "Cee", true
  files[S2.dir .. "/events/" .. back.id .. ".json"] = back
  for _ = 1, 2 do S2.recv(A2); S2.recv(B2) end
  assert(S2.items(A2, "Keys") == 1 and S2.items(B2, "Keys") == 1, "brought back on both")
  -- apart: James deletes Tmp; Bee, who hasn't that yet, moves the item onto it: it goes with Tmp, with no deletion of its own
  T = T + 2
  S2.edit(A2, function(F) reaper.DeleteTrack(S2.track(A2, "Tmp")) end)
  S2.edit(B2, function(F) reaper.MoveMediaItemToTrack(S2.track(B2, "Keys").items[1], S2.track(B2, "Tmp")) end)
  for _ = 1, 2 do S2.recv(A2); S2.recv(B2) end
  local moved = S2.events(function(v) return v.oid == oid and v.user == "Bee" and not v.gone and v.rev > back.rev end)[1]
  assert(moved and S2.items(A2, "Keys") == 0 and S2.items(B2, "Keys") == 0 and not S2.track(B2, "Tmp"), "the item went with Tmp on both")
  assert(#S2.events(function(v) return v.oid == oid and v.gone and v.rev > back.rev end) == 0, "(the case: no deletion of the item itself went out)")
  -- a computer that joins now, Bee's beaten edit reaching it last (Syncthing brings files in any order)
  local beaten = S2.events(function(v) return v.oid == oid and v.user == "Bee" and v.rev <= gone.rev end)[1]
  local late = S2.dir .. "/events/" .. beaten.id .. ".json"
  files[late] = nil
  local D2 = S2.computer("Dee")
  for _ = 1, 2 do S2.recv(D2) end
  files[late] = beaten
  for _ = 1, 2 do S2.recv(D2) end
  S2.as(D2)
  assert(sync.pending_events(D2.F.proj, D2.cfg, "Conv28b", "main") == 0, "nothing still to come on the computer that joined")
  local _, kh, kev = mirror.known(D2.F.proj, oid)
  assert(kh == "" and kev == moved.id, "its record of the item is the version that went with Tmp (was: that merged with the edit the deletion had beaten): " .. tostring(kev))
  print("rt-converge 28: catching up, an item's older versions on a track deleted since are settled, not left waiting")
end

-- ---- 29. heal doesn't undo a deletion held here whose file isn't readable just now (the soak's seed 8059) ---------------------------------------
do
  local S = studio("Conv29", "everyone")
  local A, B, C = S.computer("James"), S.computer("Bee"), S.computer("Cee")
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S.recv(B); S.recv(C)
  local oid = S.track(A, "Keys").items[1].ext.band_oid
  -- James deletes the item; Cee, who hasn't that yet, changes it a moment later
  T = T + 2
  S.edit(A, function(F) F.remove_item(S.track(A, "Keys").items[1]) end)
  T = T + 1
  S.edit(C, function(F) local it = S.track(C, "Keys").items[1]; F.set_text(it, (it.text:gsub("FADEIN 1 0 ", "FADEIN 1 0.5 "))) end)
  S.recv(B)
  assert(S.items(B, "Keys") == 0, "on Bee's the deletion beat the edit made without seeing it")
  -- the deletion had come over the link: its file isn't in the folder yet when heal runs (Cee's edit is, and is the newer by the clock)
  local gone = S.events(function(v) return v.oid == oid and v.gone end)[1]
  local path = S.dir .. "/events/" .. gone.id .. ".json"
  files[path] = nil
  S.as(B)
  mirror.heal(B.F.proj, S.dir, false)
  assert(S.items(B, "Keys") == 0, "heal leaves it deleted: what's held here wasn't read, and Cee's edit doesn't build on it (was: the item came back, on Bee's alone)")
  files[path] = gone
  mirror.heal(B.F.proj, S.dir, false)
  assert(S.items(B, "Keys") == 0, "and with the deletion's file here, still deleted")
  print("rt-converge 29: heal doesn't undo a deletion whose file isn't readable just now")
end

-- ---- 30. an item put in place anew and copied before the next look keeps its id; the copy is the new item (the soak's seed 8023) ----------------
do
  local S = studio("Conv30", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_track("Drums"); F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S.recv(B)
  local oid = S.track(B, "Keys").items[1].ext.band_oid
  local first = S.events(function(v) return v.oid == oid end)[1]
  -- the band's version is put in place anew on Bee's, as a put-back or a restore does it: another item, another GUID
  S.as(B)
  B.F.remove_item(S.track(B, "Keys").items[1])
  assert(mirror.apply(B.F.proj, first, S.dir .. "/media", false), "put in place anew")
  -- and Bee copies it onto Drums, above it, before any look
  local copy = B.F.add_item(S.track(B, "Drums"), S.track(B, "Keys").items[1].text)
  copy.ext.band_oid = oid
  B.edited = B.F.clock + 1
  S.settle(B)
  assert(S.track(B, "Keys").items[1].ext.band_oid == oid, "the one on Keys is still the band's item")
  assert(S.track(B, "Drums").items[1].ext.band_oid ~= oid, "and the copy on Drums is the new one")
  local sent = S.events(function(v) return v.user == "Bee" end)
  assert(#sent == 1 and sent[1].oid ~= oid and sent[1].track == S.track(B, "Drums").ext.band_oid,
    "what went out is one new item on Drums (was: the band's item 'moved to Drums' and a new item where it had been)")
  print("rt-converge 30: an item put in place anew keeps its id when it's copied before the next look")
end

-- ---- 31. plug-ins taken off just as their track was deleted stay off when the track comes back (the soak's long run, seed 11013) ---------------
do
  local undo = require("undo")
  local S = studio("Conv31", "everyone")
  local A, B, C = S.computer("James"), S.computer("Bee"), S.computer("Cee")
  fx_api(A); fx_api(B); fx_api(C)
  S.edit(A, function(F) F.add_track("Drums"); F.add_track("Gtr", nil, chain(100, 200)) end)
  A.F.clock = A.F.clock + 70
  S.settle(A)
  for _, c in ipairs({ B, C }) do S.recv(c); c.F.clock = c.F.clock + 70; S.settle(c) end
  local function plugs(c) local t = S.track(c, "Gtr"); return t and (t.body:find("QUFB", 1, true) and "on" or "off") or "no track" end
  assert(plugs(B) == "on" and plugs(C) == "on", "the chain is on all three")
  -- James deletes Gtr; Bee, who hasn't that yet, takes its plug-ins off
  T = T + 2
  S.edit(A, function(F) reaper.DeleteTrack(S.track(A, "Gtr")) end)
  T = T + 1
  S.edit(B, function(F) S.track(B, "Gtr").body = ""; F.changed() end)
  B.F.clock = B.F.clock + 2
  S.settle(B)
  assert(#S.events(function(v) return v.obj == "fx" and v.user == "Bee" end) == 1, "Bee's change to the chain went out")
  for _ = 1, 2 do for _, c in ipairs({ A, B, C }) do c.F.clock = c.F.clock + 6; S.recv(c) end end
  assert(plugs(A) == "no track" and plugs(B) == "no track" and plugs(C) == "no track", "Gtr is gone on all three")
  -- James takes his deletion back: the track returns without the plug-ins Bee took off, on every computer
  S.as(A)
  A.F.clock = A.F.clock + 1
  T = T + 2
  undo.step(A.F.proj, A.cfg, S.b, false, {})
  S.settle(A)
  for _ = 1, 3 do for _, c in ipairs({ A, B, C }) do c.F.clock = c.F.clock + 6; S.recv(c) end end
  assert(plugs(A) == plugs(B) and plugs(B) == plugs(C) and plugs(C) == "off",
    "the same on all three, Bee's change standing (was: the plug-ins back on the computers her change reached after the deletion): " .. plugs(A) .. " / " .. plugs(B) .. " / " .. plugs(C))
  print("rt-converge 31: a track's part changed just as the track was deleted comes back as it was changed, everywhere")
end

-- ---- 32. a track's settings changed here and not sent yet stand through a bandmate's change to that track (rt-r4's bug A, rt-r5) ---------------
do
  local S = studio("Conv32", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_track("Drums"); F.add_track("Keys"); F.add_track("Bass") end)
  S.recv(B)
  local function vol(c, name) S.as(c); local t = S.track(c, name); return t and reaper.GetMediaTrackInfo_Value(t, "D_VOL") or -1 end
  local function james_sent(name) return #S.events(function(v) return v.obj == "track" and v.user == "James" and v.name == name end) end
  -- a. James renames Drums, and before a look of his has seen it, Bee's fader move of the same track, made that moment, arrives
  T = T + 2
  S.as(A)
  A.F.clock = A.F.clock + 1
  reaper.GetSetMediaTrackInfo_String(S.track(A, "Drums"), "P_NAME", "Drums R5", true)
  A.edited = A.F.clock
  S.edit(B, function(F) reaper.SetMediaTrackInfo_Value(S.track(B, "Drums"), "D_VOL", 0.5) end)
  S.recv(A, true)
  assert(S.track(A, "Drums R5") and vol(A, "Drums R5") == 0.5,
    "Bee's fader lands at once and James's rename stays on his track (was: her version, built on the old name, replaced it whole): " .. S.names(A) .. " " .. vol(A, "Drums R5"))
  S.settle(A)
  assert(james_sent("Drums R5") == 1, "James's next look sent his rename, built on Bee's change")
  for _ = 1, 2 do S.recv(A); S.recv(B) end
  assert(S.track(A, "Drums R5") and S.track(B, "Drums R5") and vol(A, "Drums R5") == 0.5 and vol(B, "Drums R5") == 0.5,
    "both have both: the rename and the fader (" .. S.names(A) .. " " .. vol(A, "Drums R5") .. " / " .. S.names(B) .. " " .. vol(B, "Drums R5") .. ")")
  -- b. rt-r5's order: James's look reads his rename but doesn't send it (Bee's fader move is showing on the track as a live preview, so the
  -- look leaves the track alone: mirror.previewing), and then Bee's change lands
  T = T + 2
  S.as(A)
  A.F.clock = A.F.clock + 1
  reaper.SetMediaTrackInfo_Value(S.track(A, "Keys"), "I_CUSTOMCOLOR", 0x1000000 + 255)
  A.edited = A.F.clock
  local key = tostring(A.F.proj) .. mirror.track_oid(S.track(A, "Keys"))
  S.edit(B, function(F) reaper.SetMediaTrackInfo_Value(S.track(B, "Keys"), "D_VOL", 0.7) end)
  S.as(A)
  reaper.SetMediaTrackInfo_Value(S.track(A, "Keys"), "D_VOL", 0.7) -- (the preview's value, as lib/controllers.lua sets it)
  mirror.previewing[key] = true
  local keys_sent = function() return #S.events(function(v) return v.obj == "track" and v.user == "James" and v.name == "Keys" end) end
  local before = keys_sent()
  S.look(A)
  assert(keys_sent() == before, "the look read the colour but sent nothing (the preview)")
  S.recv(A, true)
  S.as(A)
  assert(reaper.GetMediaTrackInfo_Value(S.track(A, "Keys"), "I_CUSTOMCOLOR") == 0x1000000 + 255 and vol(A, "Keys") == 0.7,
    "Bee's change lands and James's colour stays (was: the look had recorded it as seen, and her version replaced the track whole)")
  mirror.previewing[key] = nil -- (the band's change for the preview has landed: lib/controllers.lua ends it)
  S.settle(A)
  for _ = 1, 2 do S.recv(B); S.recv(A) end
  S.as(B)
  assert(reaper.GetMediaTrackInfo_Value(S.track(B, "Keys"), "I_CUSTOMCOLOR") == 0x1000000 + 255 and vol(B, "Keys") == 0.7, "Bee has James's colour and her fader")
  -- c. a bandmate's fader shown here as a live preview, then their change for it: it lands at once, not held behind the preview's own value
  -- (rt-r5: held, the preview gave up after 20 s and put the fader back, and the change landed 8 s after that: 0.9 -> 1.0 -> 0.9)
  S.as(A)
  local bkey = tostring(A.F.proj) .. mirror.track_oid(S.track(A, "Bass"))
  reaper.SetMediaTrackInfo_Value(S.track(A, "Bass"), "D_VOL", 0.9)
  mirror.previewing[bkey] = true
  local rev0 = mirror.known(A.F.proj, mirror.track_oid(S.track(A, "Bass")))
  S.edit(B, function(F) reaper.SetMediaTrackInfo_Value(S.track(B, "Bass"), "D_VOL", 0.9) end)
  S.recv(A, true)
  S.as(A)
  assert(mirror.known(A.F.proj, mirror.track_oid(S.track(A, "Bass"))) ~= rev0 and not mirror.unsent[bkey] and vol(A, "Bass") == 0.9,
    "Bee's change for the shown move landed at once (was: held behind the preview's value until the preview gave up)")
  mirror.previewing[bkey] = nil
  assert(require("controllers").CONFIRM >= 60, "and a shown move waits a minute for the band's change, which can come by Syncthing alone (was: 20 s)")
  -- d. a track whose settings went out or landed as they are holds nothing of its own over the band's change
  S.edit(B, function(F) reaper.GetSetMediaTrackInfo_String(S.track(B, "Bass"), "P_NAME", "Bass 2", true) end)
  S.recv(A, true)
  assert(S.track(A, "Bass 2") and vol(A, "Bass 2") == 0.9, "Bee's rename of a track James hasn't touched lands as it is: " .. S.names(A))
  print("rt-converge 32: a track's settings changed here and not sent yet stand through a bandmate's change to the track, whatever the look did")
end

-- ---- 33. a tempo change made after a bandmate's claims nothing (rt-r4's bug B) ----------------------------------------------------------------
do
  -- a. pure: automation and items as REAPER moves them for a map change read the same in beats; a hand's change doesn't (lib/beats.lua)
  local q120, q100, q106 = function(t) return t * 2 end, function(t) return t * 100 / 60 end, function(t) return t * 106 / 60 end
  local a = "<VOLENV2\nACT 1 -1\nPT 0 1 0\nPT 4 0.5 0\n>\nBANDAI 1 2 4 0 0\nBANDAIPT 1 0 2 0.5 0 0\n"
  local b = "<VOLENV2\nACT 1 -1\nPT 0 1 0\nPT 4.8 0.5 0\n>\nBANDAI 1 2.4 4.8 0 0\nBANDAIPT 1 0 2.4 0.5 0 0\n"
  assert(beats.env(a, 1, q120) == beats.env(b, 1, q100), "automation moved by a map change: alike")
  assert(beats.env(a, 1, q120) ~= beats.env((b:gsub("PT 4%.8 0%.5", "PT 4.8 0.6")), 1, q100), "a point's value changed: not alike")
  assert(beats.env(a, 1, q120) ~= beats.env(b:gsub(">\n", "PT 9 1 0\n>\n", 1), 1, q100), "a point added: not alike")
  local it = midi(8, 4)
  local moved = beats.seconds_on("item", beats.item(it, 1, q120), M106)
  assert(beats.item(it, 1, q120) == beats.item(moved, 1, q106), "an item REAPER moved for the map: alike")
  assert(beats.item(it, 1, q120) ~= beats.item((moved:gsub("POSITION [^\n]+", "POSITION 20")), 1, q106), "moved by hand as well: an edit")
  assert(beats.item(it, 1, q120) ~= beats.item((moved:gsub('NAME "K"', 'NAME "L"')), 1, q106), "renamed as well: an edit")
  -- b. a bandmate's REAPER writes the automation's points with trailing fields this one doesn't, and this one rewrites them its own way once
  -- its own tempo change moves them; and the band's text of an item isn't this computer's reading of it
  local S = studio("Conv33", "open")
  S.timeline = true
  local A, B = S.computer("James"), S.computer("Bee")
  here_now = { James = true, Bee = true }
  local ENV = "<VOLENV2\nEGUID {E1}\nACT 1 -1\nVIS 1 1 1\nLANEHEIGHT 0 0\nARM 0\nDEFSHAPE 0 -1 -1\nPT 0 1 0\nPT 4 0.5 0\nPT 8 1 0\n>\n"
  S.edit(A, function(F) local t = F.add_track("Rec", nil, ENV); F.add_item(t, midi(4, 2)); F.add_track("Keys") end)
  S.recv(B)
  T = T + sync.AUTO_IDLE + 120 -- (making the song is nobody's work in progress any more)
  local function claims(user)
    for p, v in pairs(files) do if p:find(S.dir .. "/claims/", 1, true) and type(v) == "table" and v.user == user then return table.concat(v.tracks or {}, ",") end end
    return ""
  end
  T = T + 5
  S.edit(B, function(F) reaper.SetTempoTimeSigMarker(F.proj, 0, 0, -1, -1, 100, 4, 4, false) end)
  assert(claims("Bee") == "", "Bee's tempo change claims nothing on hers: " .. claims("Bee"))
  for _, v in ipairs(S.events(function(v) return v.user == "Bee" and v.obj == "env" end)) do
    v.state = v.state:gsub("(PT %S+ %S+ %S+)", "%1 0 0") -- (Bee's REAPER writes each point with its trailing fields)
  end
  S.recv(A)
  local wrote_own = function(F) local t = S.track(A, "Rec"); t.body = t.body:gsub("(PT %S+ %S+ %S+) 0 0", "%1") end
  -- (and the band's text of Rec's item isn't James's reading of it: a line another REAPER writes its own way)
  local _, _, kev = mirror.known(A.F.proj, mirror.item_oid(S.track(A, "Rec").items[1]))
  local band_item = mirror.event_file(S.dir, kev)
  assert(band_item and band_item.user == "James", "the item's newest version on James's is still his: Bee's tempo change sent nothing for it (rt-sync2f)")
  band_item.state = band_item.state:gsub("LOOP 0", "LOOP 0\nCHANMODE 0")
  T = T + 5
  S.edit(A, function(F) reaper.SetTempoTimeSigMarker(F.proj, 0, 0, -1, -1, 90, 4, 4, false); wrote_own(F) end)
  assert(claims("James") == "",
    "James's tempo change, made after Bee's, claims nothing (was: Rec, by its automation's text and its item's): " .. claims("James"))
  -- a hand edit of the automation in the same look still claims
  T = T + 5
  S.edit(A, function(F) reaper.SetTempoTimeSigMarker(F.proj, 0, 0, -1, -1, 80, 4, 4, false); local t = S.track(A, "Rec"); t.body = t.body:gsub("PT (%S+) 0%.5 0", "PT %1 0.25 0"); F.changed() end)
  assert(claims("James") == "Rec", "a point changed with the tempo: claimed as an edit: " .. claims("James"))
  print("rt-converge 33: a tempo change made after a bandmate's claims nothing; one with a hand edit still does")
end

-- ---- 34. a merge with a side that's only the tempo map's move (rt-r4 check 1's "theirs stands") ---------------------------------------------
do
  local hlc = math.floor(T * 1000)
  local function put(id, user, state, base, tm, n, retimed)
    local ev = { type = "obj", obj = "item", oid = "I-R34", track = "T-R34", name = "Keys", id = id, user = user, state = state, base_ev = base, rev = n, hlc = hlc + n, time = iso(T), tm = tm, tb = tm and 1 or nil, retimed = retimed }
    files[R .. "/events/" .. id .. ".json"] = ev
    return ev
  end
  -- the version both came from is from before versions named their map (on 120 bpm)
  local base = put("A-20270116-080001Z-00001-0001", "A", midi(8, 4), nil, nil, 1)
  -- Cee set the tempo to 106: only the map moved the item, and it went out saying so
  local w = put("Cee-20270116-080003Z-00001-0002", "Cee", midi(string.format("%.14g", 8 * 120 / 106), string.format("%.14g", 4 * 120 / 106)), base.id, M106, 3, true)
  -- Bee, without the map yet, moved the item to 20 s
  local l = put("Bee-20270116-080002Z-00001-0003", "Bee", midi(20, 4), base.id, M120, 2)
  local m = mirror.event_file(R, mirror.merge_id(w.id, l.id))
  local m106 = m and beats.seconds_on("item", m.state, M106) -- (in beats since rt-sync2f: Bee's side, read by the map it names)
  assert(m and near(num(m106, "POSITION"), 20 * 120 / 106) and near(num(m106, "LENGTH"), 4 * 120 / 106) and #(m.clashed or {}) == 0,
    "the map's side won: Bee's move stands on the new map, nothing clashed (was: Cee's timing stood, Bee's move lost): " .. tostring(num(m106, "POSITION")))
  assert(m.retimed == nil and m.w_retimed == true, "the merge isn't the map's move alone; it says the winner's side was")
  local m2 = mirror.event_file(R, mirror.merge_id(l.id, w.id))
  assert(m2 and near(num(beats.seconds_on("item", m2.state, M120), "POSITION"), 20) and #(m2.clashed or {}) == 0, "the hand's side won: its move, nothing clashed (was: 'theirs stands where you both changed it')")
  -- a side that's the map's move of a change of its own made since keeps that change: only a side built straight on the shared version is
  -- the map's move alone
  local x = put("Cee-20270116-080004Z-00001-0004", "Cee", (midi(8, 4):gsub('NAME "K"', 'NAME "Cee"')), base.id, M120, 4)
  local w2 = put("Cee-20270116-080005Z-00001-0005", "Cee", (midi(string.format("%.14g", 8 * 120 / 106), string.format("%.14g", 4 * 120 / 106)):gsub('NAME "K"', 'NAME "Cee"')), x.id, M106, 5, true)
  local m3 = mirror.event_file(R, mirror.merge_id(w2.id, l.id))
  assert(m3 and m3.state:find('NAME "Cee"', 1, true) and m3.w_retimed == nil, "Cee's rename, made before her tempo change, stays in the merge")
  -- what Cee's computer says as the merge lands: nothing of "the same thing as you"
  local said = #logged
  local F = E.new("C:/Cee34/Song.rpp")
  reaper = F.reaper
  reaper.SetExtState(band.SECTION, "user", "Cee", false)
  local tr = F.add_track("Keys")
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:band_oid", "T-R34", true)
  reaper.SetTempoTimeSigMarker(F.proj, 0, 0, -1, -1, 106, 4, 4, false)
  assert(mirror.receive(F.proj, base, R .. "/media", false, "Cee") and mirror.receive(F.proj, w, R .. "/media", false, "Cee"), "Cee holds her re-sent version")
  mirror.receive(F.proj, l, R .. "/media", false, "Cee")
  local words = {}
  for k = said + 1, #logged do words[#words + 1] = logged[k] end
  assert(not table.concat(words, "\n"):find("as you", 1, true), "Cee is told nothing of 'the same thing as you' for her tempo change: " .. table.concat(words, " | "))
  reaper = F0.reaper
  print("rt-converge 34: a side that's only the tempo map's move brings nothing to a merge but the map")
end

-- ---- 35. an auto-claim on a name no track has lets go at once (rt-r4: a renamer's auto-claim outlived the track's return) -----------------------
do
  local F = E.new("C:/Dee35/Song.rpp")
  reaper = F.reaper
  F.add_track("Gtr")
  local cfg = { root = "R", user = "Dee" }
  local dir = "R/Conv35/rooms/main"
  files[dir .. "/claims/Dee.json"] = { user = "Dee", time = iso(T), tracks = { "Gtr renamed", "Bass", "Gtr" }, since = {}, auto = { ["tracks:gtr renamed"] = iso(T), ["tracks:gtr"] = iso(T) } }
  local n = sync.drop_gone_claims(F.proj, cfg, "Conv35", "main")
  local c = files[dir .. "/claims/Dee.json"]
  assert(n == 1 and table.concat(c.tracks, ",") == "Bass,Gtr" and c.auto["tracks:gtr renamed"] == nil,
    "the auto-claim on a name nothing has goes at once; one on a track that's here stays; a lasting one waits as before: " .. table.concat(c.tracks, ","))
  reaper = F0.reaper
  print("rt-converge 35: an auto-claim on a name no track has lets go at once")
end

-- ---- 36. StudioSync's Undo asks without a modal box (rt-r4: the laptop sat behind one for over an hour) ----------------------------------------
do
  local undo = require("undo")
  local S = studio("Conv36", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)) end)
  S.recv(B)
  T = T + 2
  S.edit(A, function(F) local it = S.track(A, "Keys").items[1]; F.set_text(it, (it.text:gsub("POSITION 1", "POSITION 3"))) end)
  S.recv(B)
  T = T + 2
  S.edit(B, function(F) local it = S.track(B, "Keys").items[1]; F.set_text(it, (it.text:gsub('NAME "K"', 'NAME "B"'))) end)
  S.recv(A)
  local boxes = 0
  A.F.reaper.MB = function() boxes = boxes + 1; return 6 end
  local was_confirm = undo.confirm
  undo.confirm = nil
  local function pos(c) S.as(c); return num(S.track(c, "Keys").items[1].text, "POSITION") end
  S.as(A)
  T = T + 2
  local res, why, asked = undo.step(A.F.proj, A.cfg, S.b, false, {})
  assert(res == nil and why == nil and type(asked) == "string" and asked:find("Bee changed it after that", 1, true) and boxes == 0,
    "Bee changed it since: asked in words, with no box: " .. tostring(asked))
  assert(undo.pending(A.F.proj) and pos(A) == 3, "the ask is noted for the panel's bar, and nothing changed yet")
  assert(told("again within"), "and said in the log")
  -- the same key again: yes
  local res2 = undo.step(A.F.proj, A.cfg, S.b, false, {})
  S.settle(A)
  assert(res2 and pos(A) == 1 and undo.pending(A.F.proj) == nil and boxes == 0, "pressed again: the Undo goes ahead (" .. tostring(res2) .. ")")
  -- the panel's Redo, which always asks: its bar's Yes answers it, through Live sync's claimask.tick
  T = T + 2
  local _, _, asked2 = undo.step(A.F.proj, A.cfg, S.b, true, { ask = true })
  assert(asked2 and pos(A) == 1 and boxes == 0, "the panel's Redo asks, with no box")
  local q = undo.pending(A.F.proj)
  reaper.SetExtState(band.SECTION, "undo answer " .. tostring(A.F.proj), band.json_encode({ id = q.id, yes = true }), false)
  claimask.tick(A.F.proj, A.cfg, S.b)
  S.settle(A)
  assert(pos(A) == 3 and undo.pending(A.F.proj) == nil and boxes == 0, "the bar's Yes carried it out: " .. tostring(pos(A)))
  -- no answer: nothing changes, and the ask runs out
  T = T + 2
  undo.step(A.F.proj, A.cfg, S.b, false, {})
  T = T + undo.ASK_WAIT + 1
  assert(undo.pending(A.F.proj) == nil and pos(A) == 3, "unanswered, it runs out and nothing changed")
  local _, _, again = undo.step(A.F.proj, A.cfg, S.b, false, {})
  assert(again and pos(A) == 3, "a press after it ran out asks again rather than going ahead")
  -- and nothing to undo or redo is said the same way, never in a box: the Ctrl+Z / Ctrl+Shift+Z scripts and the panel (rt-r5)
  local said_n = #logged
  undo.say("You haven't changed anything here yet.")
  assert(boxes == 0 and logged[#logged] == "You haven't changed anything here yet." and #logged == said_n + 1, "undo.say: the log, no box")
  for _, f in ipairs({ "StudioSync - Undo.lua", "StudioSync - Redo.lua" }) do
    local h = assert(io.open(f, "rb"))
    local text = h:read("a")
    h:close()
    assert(not text:find("band.msg(", 1, true) and not text:find("reaper.MB(", 1, true) and text:find("undo.say(why)", 1, true),
      f .. " says why it did nothing without a modal box (was: band.msg, a reaper.MB)")
  end
  undo.confirm = was_confirm
  print("rt-converge 36: StudioSync's Undo asks without a modal box: the key again or the panel's Yes, else nothing")
end

-- ---- 37. a change of another setting than a bandmate's live preview shows goes out at once (rt-r6's G) ------------------------------------------
do
  local S = studio("Conv37", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_track("Drums"); F.add_track("Keys") end)
  S.recv(B)
  local function sent(name) return #S.events(function(v) return v.obj == "track" and v.user == "James" and v.name == name end) end
  local function vol(c, name) S.as(c); return reaper.GetMediaTrackInfo_Value(S.track(c, name), "D_VOL") end
  -- Bee's fader move on Drums shows on James's (the preview: its volume), and James mutes Drums
  T = T + 2
  S.as(A)
  local key = tostring(A.F.proj) .. mirror.track_oid(S.track(A, "Drums"))
  reaper.SetMediaTrackInfo_Value(S.track(A, "Drums"), "D_VOL", 0.8)
  mirror.previewing[key] = { vol = true }
  local before = sent("Drums")
  S.edit(A, function(F) reaper.SetMediaTrackInfo_Value(S.track(A, "Drums"), "B_MUTE", 1) end)
  local mine = S.events(function(v) return v.obj == "track" and v.user == "James" and v.name == "Drums" and v.state.mute == 1 end)
  assert(sent("Drums") == before + 1 and #mine == 1, "James's mute went out at once (was: it waited for the preview to end, 61-63 s)")
  assert(math.abs(tonumber(mine[1].state.vol) - 1) < 1e-6, "with the volume as the band has it, not the preview's 0.8: " .. tostring(mine[1].state.vol))
  -- only the shown setting differing: nothing goes, as before
  local n = sent("Drums")
  S.look(A)
  assert(sent("Drums") == n and vol(A, "Drums") == 0.8, "the preview's own volume isn't sent as James's")
  -- Bee's change for her move lands; James's mute stays, and once the preview ends nothing more goes out
  S.edit(B, function(F) reaper.SetMediaTrackInfo_Value(S.track(B, "Drums"), "D_VOL", 0.8) end)
  S.recv(A, true)
  mirror.previewing[key] = nil
  S.settle(A)
  for _ = 1, 2 do S.recv(B); S.recv(A) end
  S.as(A); local ma = reaper.GetMediaTrackInfo_Value(S.track(A, "Drums"), "B_MUTE")
  S.as(B); local mb = reaper.GetMediaTrackInfo_Value(S.track(B, "Drums"), "B_MUTE")
  assert(ma == 1 and mb == 1 and vol(A, "Drums") == 0.8 and vol(B, "Drums") == 0.8, "both: muted, Bee's 0.8")
  print("rt-converge 37: a change of another setting than a bandmate's live preview shows goes out at once")
end

-- ---- 38. an item kept as new work when its track went is taken by its deleter's own deletion of it (rt-r6's H) ----------------------------------
do
  local undo = require("undo")
  local S = studio("Conv38", "everyone")
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) F.add_track("Keys") end)
  S.recv(B)
  local function names(c) return S.names(c) end
  -- James adds a track with an item, undoes it, redoes it (StudioSync's Undo and Redo); Bee has it, and deletes the track
  T = T + 2
  S.edit(A, function(F) local t = F.add_track("Tmp"); F.add_item(t, midi(4, 2)) end)
  S.recv(B)
  T = T + 2
  S.as(A); A.F.clock = A.F.clock + 1
  assert(tostring(undo.step(A.F.proj, A.cfg, S.b, false, {})):find("^2 change"), "James's Undo takes the track and its item back")
  S.settle(A)
  S.recv(B)
  T = T + 2
  S.as(A); A.F.clock = A.F.clock + 1
  assert(tostring(undo.step(A.F.proj, A.cfg, S.b, true, {})):find("^2 change"), "and his Redo brings them back")
  S.settle(A)
  S.recv(B)
  assert(S.items(B, "Tmp") == 1, "the redone item is on Bee's (" .. names(B) .. ")")
  T = T + 2
  S.edit(B, function(F) reaper.DeleteTrack(S.track(B, "Tmp")) end)
  S.recv(A)
  assert(not S.track(A, "Tmp") and not S.track(A, "Tmp (yours, not sent)"),
    "the track and its item are gone on James's too (was: the item on 'Tmp (yours, not sent)', kept as his new work): " .. names(A))
  -- a version the deleter never had stays kept: James adds an item to a track Bee deletes before it reaches her
  S.edit(A, function(F) F.add_track("Tmp2") end)
  S.recv(B)
  T = T + 2
  local snap = {}
  for p, v in pairs(files) do snap[p] = v end
  S.edit(A, function(F) F.add_item(S.track(A, "Tmp2"), midi(6, 2)) end)
  local held = {}
  for p, v in pairs(files) do if snap[p] ~= v then held[p] = v; files[p] = snap[p] end end
  S.edit(B, function(F) reaper.DeleteTrack(S.track(B, "Tmp2")) end)
  for p, v in pairs(held) do if files[p] == snap[p] then files[p] = v end end
  S.recv(A, true)
  assert(S.track(A, "Tmp2 (yours, not sent)") and S.items(A, "Tmp2 (yours, not sent)") == 1, "an item Bee never had stays James's: " .. names(A))
  print("rt-converge 38: an item kept as new work when its track went is taken by its deleter's own deletion of it")
end

-- ---- 39. nothing is refused on receive (rt-sync2h, rt-sync2 section 4 option A): a change past a claim lands at once on every computer, and
-- the claimer's log says the sender's StudioSync didn't ask ------------------------------------------------------------------------------------
do
  local S = studio("Conv39", "open")
  local A, B, C = S.computer("James"), S.computer("Bee"), S.computer("Cee")
  S.edit(A, function(F) F.add_item(F.add_track("Keys"), midi(1, 2)); F.add_item(F.add_track("Bass"), midi(1, 2)) end)
  S.recv(B); S.recv(C)
  T = T + sync.AUTO_IDLE + 120 -- (sharing the song is nobody's work in progress any more)
  local function pos_of(c, name) return num(S.track(c, name).items[1].text, "POSITION") end
  local n = 0
  local function bees(name, qn, extra) -- (Bee's move of the item on `name` as a StudioSync that didn't ask writes it: on the newest version)
    local oid = S.track(A, name).items[1].ext.band_oid
    local last
    for _, v in ipairs(S.events(function(v) return v.oid == oid end)) do if not last or v.rev > last.rev then last = v end end
    n = n + 1
    local ev = band.json_decode(band.json_encode(last))
    ev.id, ev.rev, ev.base, ev.base_ev, ev.hlc, ev.user, ev.time = string.format("Bee-20270115-14%04dZ-%05d-0039", n, n), last.rev + 1, last.rev, last.id,
      math.floor(T * 1000) + n, "Bee", iso(T)
    ev.state, ev.hash, ev.pos, ev.unasked = last.state:gsub("POSITION [^\n]+", string.format("POSITION %.6f", qn)), nil, qn / 2, nil
    for k, v in pairs(extra or {}) do ev[k] = v end
    files[S.dir .. "/events/" .. ev.id .. ".json"] = ev
    return ev
  end
  local function james_sent() return #S.events(function(v) return v.user == "James" and v.type == "obj" and v.time > iso(T - 1) end) end
  -- James claims Keys for good, and Bass by an auto-claim (his edit a moment ago); Bee's StudioSync hasn't the claims (they crossed)
  files[S.dir .. "/claims/James.json"] = { user = "James", time = iso(T), tracks = { "Keys", "Bass" },
    since = { ["tracks:keys"] = iso(T), ["tracks:bass"] = iso(T) }, auto = { ["tracks:bass"] = iso(T) } }
  T = T + 5
  -- a. past a lasting claim: lands at once on Cee's and on the claimer's, who is told; nothing goes back
  bees("Keys", 6)
  logged = {}
  S.recv(C, true)
  assert(pos_of(C, "Keys") == 3, "Bee's move lands on Cee's at once (was: held a minute, then landed anyway): " .. pos_of(C, "Keys"))
  assert(not told("which you've claimed"), "Cee isn't told: not her claim")
  local before = james_sent()
  S.recv(A)
  assert(pos_of(A, "Keys") == 3, "and on James's, the claimer's, at once: " .. pos_of(A, "Keys"))
  assert(told("^Bee changed Keys, which you've claimed: their StudioSync didn't ask$"), "James is told who didn't ask: " .. tostring(logged[#logged]))
  assert(james_sent() == before, "and his computer sends nothing back")
  -- said once a minute per person and thing
  T = T + 2
  bees("Keys", 8)
  logged = {}
  S.recv(A, true)
  assert(pos_of(A, "Keys") == 4 and not told("which you've claimed"), "a second move at once lands, said once already: " .. pos_of(A, "Keys"))
  A.F.clock = A.F.clock + 61
  T = T + 2
  bees("Keys", 10)
  S.recv(A, true)
  assert(pos_of(A, "Keys") == 5 and told("^Bee changed Keys, which you've claimed"), "a minute on, said again")
  -- b. an auto-claim of James's: an edit that merges goes out unasked by design, so nothing is said; one sent past it unasked (the link
  -- couldn't reach him) says so
  T = T + 2
  bees("Bass", 6)
  logged = {}
  S.recv(A, true)
  assert(pos_of(A, "Bass") == 3 and not told("which you've claimed"), "a merge past his auto-claim lands and isn't news: " .. pos_of(A, "Bass") .. " " .. table.concat(logged, " | "))
  T = T + 2
  bees("Bass", 8, { unasked = true })
  S.recv(A, true)
  assert(pos_of(A, "Bass") == 4 and told("^Bee changed Bass, which you've claimed: their StudioSync couldn't reach you to ask$"),
    "one sent past it unasked lands, and says the link couldn't reach him: " .. tostring(logged[#logged]))
  -- c. not a claim of his any more (released on an ask): lands, nothing said
  files[S.dir .. "/claims/James.json"] = { user = "James", time = iso(T + 1), tracks = {}, since = {} }
  T = T + 5
  bees("Keys", 12)
  logged = {}
  S.recv(A, true)
  assert(pos_of(A, "Keys") == 6 and not told("which you've claimed"), "an edit made after his release: nothing to say")
  -- d. a timeline change from someone who isn't driving, Driver only: lands at once (the older kinds of change waited the same minute)
  files[S.dir .. "/mode.json"] = { mode = "driver", by = "James" }
  files[S.dir .. "/driver.json"] = { driver = "James", since = iso(T - 60) }
  T = T + 2
  files[S.dir .. "/events/Bee-20270115-150000Z-00001-0039.json"] = { type = "timeline", id = "Bee-20270115-150000Z-00001-0039", user = "Bee",
    time = iso(T), format = band.FORMAT, lv = sync.LEVEL, tempo = { { time = 0, bpm = 100, num = 4, denom = 4, linear = false } }, markers = {} }
  S.recv(C, true)
  assert(band.capture_tempo(C.F.proj)[1].bpm == 100, "Bee's tempo lands on Cee's at once though James drives (was: a minute): " .. band.capture_tempo(C.F.proj)[1].bpm)
  files[S.dir .. "/mode.json"], files[S.dir .. "/driver.json"] = { mode = "open", by = "James" }, nil
  print("rt-converge 39: nothing refused on receive: a change past a claim lands at once everywhere; its claimer is told who didn't ask")
end

print("ok rt-converge")
