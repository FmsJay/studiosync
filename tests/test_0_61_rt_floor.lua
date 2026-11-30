-- rt-floor (docs/rt/rt-floor.md): the studio's version floor, and what went with it. Lua 5.4, from the repo root. Each part fails without
-- its piece (the doc's knock-out table):
--  1. (pure) sync.held_by_floor / sync.too_new: a change made below the floor (a lower `lv`, or none since the floor was first recorded) is
--     held; at or above it, or history from before floors, isn't; with no floor read, nothing is.
--  2. sync.floor: the first read records this computer's level in <root>/_band/floor; a higher level recorded there is the floor (and this
--     computer is below it, and writes nothing); a computer with a lower level never lowers it (only goes up); `since` is the first record's.
--  3. Below the floor: an edit or a deletion sends nothing (no event file, sync.post refuses), says "update StudioSync", and is kept as unsent, so the
--     band's change to that track waits; another track's change still lands (it keeps receiving); Undo is refused.
--  4. Updated (its level reaches the floor): the edit kept unsent goes out on the next look, at the new level. No work lost.
--  5. At the floor: an edit goes out as ever, carrying `lv`.
--  6. A change made below the floor (lv 10; or no lv since the floor) is held on a computer at the floor: not applied, not marked done, not
--     counted as still to come; a change from before floors (no lv, older than the floor) lands.
--  7. hv 11: a ranked track's hashed line has no depth (the tree decides it); a track with no rank keeps it.
--  8. The "older than the studio's" line is said once each time this computer drops below the floor, and again when the floor rises (and a
--     bandmate's hold again then); Health reads the floor afresh (rt-fixlive1).
--  9. A timeline change made a level lower isn't held (it has no hash), and a map this version can't read isn't picked as the newest: a
--     computer that starts takes the room's newest tempo map at once (rt-sync2h task 2).
-- 10. Changes held since before the floor rose are named as changes, not their maker "older"; a bandmate who updates mid-session isn't
--     called older, on this start or the next (their status carries the level) (rt-floormsg).
package.path = "lib/?.lua;tests/fixtures/?.lua;" .. package.path
local rank = require("rank")

-- ---- computers (as tests/test_0_60_rt_reopen.lua) ------------------------------------------------------------------------------------------
local T = 1800000000
local real_time, real_date = os.time, os.date
os.time = function(t) if t then return real_time(t) end return T end
os.date = function(fmt, t) return real_date(fmt, t or T) end
local E = require("editreaper")
local F0 = E.new("C:/A/Song.rpp")
reaper = F0.reaper
local band = require("band")
local files, logged = {}, {}
local function told(pattern) for _, l in ipairs(logged) do if l:find(pattern) then return l end end end
band.read_json = function(path) local v = files[path]; if type(v) == "table" then return band.json_decode(band.json_encode(v)) end end
band.write_json = function(path, v) files[path] = band.json_decode(band.json_encode(v)); return true end
band.log = function(s) logged[#logged + 1] = s end
local function list(dir) local out = {}; for p in pairs(files) do local f = p:match("^" .. dir:gsub("%p", "%%%0") .. "/([^/]+%.json)$"); if f then out[#out + 1] = f end end; table.sort(out); return out end
band.files, band.listing = list, function(dir) return list(dir) end
package.loaded.trust = { claim_ok = function() return true end }
local mirror = require("mirror")
local sync = require("sync")
require("prints").choose = function() end
local claimask = require("claimask")
require("direct").send_live = function() return true end
claimask.reachable = function() return nil end
claimask.present = function() return false end
local function studio(song)
  local S = { song = song, dir = "R/" .. song .. "/rooms/main", sess = { host = "James", markers = {} }, b = { song = song, room = "main" } }
  files[S.dir .. "/mode.json"] = { mode = "everyone", by = "James" }
  local function as(c) reaper = c.F.reaper end
  S.as = as
  function S.computer(user)
    local c = { F = E.new("C:/" .. user .. "/" .. song .. ".rpp"), cfg = { user = user, root = "R" }, user = user }
    require("undo").confirm = function() return true end
    c.F.reaper.GetMousePosition = function() return 0, 0 end
    c.F.reaper.file_exists = function(p) return not p:find("%.json$") or files[p] ~= nil end
    c.F.reaper.SetExtState(band.SECTION, "user", user, false)
    c.edited = -1
    return c
  end
  function S.look(c)
    as(c)
    c.F.clock = c.F.clock + 1
    local may, w = sync.authority(c.cfg, song, "main", S.sess)
    sync.driver_name, sync.room_mode = w.driver, w.mode
    mirror.watch(c.F.proj, c.cfg, song, "main", { can = may, owner_can = may, mode = w.mode, is_claimed = w.is_claimed, owner_of = w.owner_of, quick = true,
      edited_at = c.edited, sent = claimask.on_sent })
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
  function S.recv(c)
    as(c)
    sync.ev_cache = {}
    for _ = 1, 20 do
      c.F.clock = c.F.clock + 1
      local may, w = sync.authority(c.cfg, song, "main", S.sess)
      sync.room_mode = w.mode
      local got = sync.receive(c.F.proj, c.cfg, song, "main", may)
      if (tonumber(got) or 0) == 0 and not sync.backlog and not sync.read_cut then break end
    end
    S.settle(c)
  end
  function S.keep(c) as(c); local n = mirror.keep_order(c.F.proj, c.cfg, song, "main"); S.settle(c); return n end
  function S.names(c) local t = {}; for _, tr in ipairs(c.F.tracks) do t[#t + 1] = tr.name end; return table.concat(t, ", ") end
  function S.track(c, name) for _, t in ipairs(c.F.tracks) do if t.name == name then return t end end end
  function S.rank(c, name) as(c); local t = S.track(c, name); return t and mirror.rank_of(t) end
  function S.events(pred) local out = {}; for p, v in pairs(files) do if p:find(S.dir .. "/events/", 1, true) and type(v) == "table" and pred(v) then out[#out + 1] = v end end; return out end
  function S.move(c, name, to) -- (the track dragged to just above the track at `to`, 0-based, as REAPER's ReorderSelectedTracks)
    S.edit(c, function() reaper.SetOnlyTrackSelected(S.track(c, name)); reaper.ReorderSelectedTracks(to, 0); reaper.SetTrackSelected(S.track(c, name), false) end)
  end
  return S
end
-- James and Bee with Drums, Bass, Gtr, Keys, ranked on the studio's order, and each track saying its folder (unsaid: not yet)
local function song(name, unsaid)
  local S = studio(name)
  local A, B = S.computer("James"), S.computer("Bee")
  S.edit(A, function(F) for _, n in ipairs({ "Drums", "Bass", "Gtr", "Keys" }) do F.add_track(n) end end)
  S.keep(A); S.recv(B); S.keep(A); S.recv(B)
  if not unsaid then S.keep(A); S.recv(B) end
  return S, A, B
end
-- each track's depth and parent here, as "Drums 0, Bass 1, Gtr -1 <Bass, Keys 0"
local function tree(S, c)
  S.as(c)
  local t = {}
  for _, tr in ipairs(c.F.tracks) do
    local p = reaper.GetParentTrack(tr)
    t[#t + 1] = tr.name .. " " .. tostring(math.floor(tr.depth or 0)) .. (p and " <" .. p.name or "")
  end
  return table.concat(t, ", ")
end
-- the tracks as REAPER leaves them after a drag: names in order with their depths
local function arrange(F, spec)
  local by = {}
  for _, t in ipairs(F.tracks) do by[t.name] = t end
  for i, x in ipairs(spec) do F.tracks[i] = by[x[1]]; by[x[1]].depth = x[2] end
  F.changed()
end


local function track_events(S, pred) return S.events(function(v) return v.obj == "track" and pred(v) end) end
local function level(n, c) sync.LEVEL = n; return sync.floor(c.cfg, true) end -- (this computer runs a StudioSync of level n)
local LEVEL = sync.LEVEL

-- ---- 1. pure ---------------------------------------------------------------------------------------------------------------------------------
do
  local was = sync.floor_now
  sync.floor_now = nil
  assert(not sync.held_by_floor({ type = "obj", lv = 1, time = "2030-01-01T00:00:00Z" }), "no floor read: nothing held")
  sync.floor_now = { level = 11, since = "2026-11-27T12:00:00Z", below = false }
  assert(sync.held_by_floor({ type = "obj", lv = 10 }) and sync.too_new({ type = "obj", lv = 10, format = 1 }), "a lower level: held (and too_new says so)")
  assert(not sync.held_by_floor({ type = "obj", lv = 11 }) and not sync.held_by_floor({ type = "obj", lv = 12 }), "at or above: not held")
  assert(sync.held_by_floor({ type = "timeline", time = "2026-11-27T12:00:00Z" }), "no level, made since the floor: held")
  assert(not sync.held_by_floor({ type = "obj", time = "2026-11-27T11:59:59Z" }) and not sync.too_new({ type = "obj", time = "2026-11-27T11:59:59Z", format = 1 }),
    "no level, made before the floor (history): lands")
  sync.floor_now = was
  print("rt-floor 1: what's held: a lower level, or none since the floor")
end

-- ---- 2. the floor in the studio's folder: recorded, raised, only up ---------------------------------------------------------------------------
do
  local S = studio("Floor2")
  local A, B = S.computer("James"), S.computer("Bee")
  local dir = sync.floor_dir(A.cfg)
  for p in pairs(files) do if p:find(dir, 1, true) then files[p] = nil end end
  local f = level(11, A)
  assert(f.level == 11 and not f.below and files[dir .. "/11-James.json"] and files[dir .. "/11-James.json"].since == os.date("!%Y-%m-%dT%H:%M:%SZ"), "James's level recorded")
  local first = f.since
  T = T + 60
  f = level(11, B)
  assert(f.level == 11 and not f.below and not files[dir .. "/11-Bee.json"] and f.since == first, "Bee at the same level: nothing more written, the same since")
  f = level(12, B)
  assert(f.level == 12 and not f.below and files[dir .. "/12-Bee.json"] and f.since == first, "Bee updated: the floor goes up to 12; since stays the first floor's")
  f = level(11, A)
  assert(f.level == 12 and f.below, "James at 11 is below it now")
  f = level(10, A)
  assert(f.level == 12 and f.below, "a lower level never lowers it")
  local n = 0
  for p in pairs(files) do if p:find(dir, 1, true) then n = n + 1 end end
  assert(n == 2, "and writes nothing: " .. n)
  for p in pairs(files) do if p:find(dir, 1, true) then files[p] = nil end end
  sync.LEVEL = LEVEL
  print("rt-floor 2: the floor is recorded in the studio's folder, goes up with the newest level, and never down")
end

-- ---- 3, 4. below the floor: nothing goes out, the edit is kept; updated: it goes -------------------------------------------------------------
do
  local S = studio("Floor3")
  local A, B = S.computer("James"), S.computer("Bee")
  level(11, A)
  S.edit(A, function(F) for _, n in ipairs({ "Drums", "Bass", "Gtr", "Keys" }) do F.add_track(n) end end)
  S.keep(A); S.recv(B); S.keep(A); S.recv(B); S.keep(A); S.recv(B)
  assert(S.names(B) == "Drums, Bass, Gtr, Keys", "the song on Bee's: " .. S.names(B))
  -- the studio's floor goes to 12 (Bee updated); James's StudioSync is still 11
  level(12, B)
  level(11, A)
  assert(sync.below_floor(), "James is below the floor")
  local before = #S.events(function() return true end)
  logged = {}
  T = T + 5
  S.edit(A, function() reaper.GetSetMediaTrackInfo_String(S.track(A, "Gtr"), "P_NAME", "Lead", true) end)
  assert(#S.events(function() return true end) == before, "James's rename sends nothing")
  assert(told("update StudioSync") and told("older than the studio"), "and says why: update StudioSync")
  S.as(A)
  assert(mirror.unsent[tostring(A.F.proj) .. S.track(A, "Lead").ext.band_oid], "the rename is kept as a change of James's not sent yet")
  assert(sync.post(A.cfg, "Floor3", "main", { type = "note", text = "x" }) == nil and #S.events(function() return true end) == before, "sync.post refuses")
  local drums = S.track(A, "Drums").ext.band_oid
  T = T + 5
  S.edit(A, function() reaper.DeleteTrack(S.track(A, "Drums")) end)
  assert(#S.events(function() return true end) == before and mirror.unsent[tostring(A.F.proj) .. drums], "a deletion too: nothing sent, kept unsent")
  local said = mirror.revert(A.F.proj, A.cfg, "Floor3", "main", {}, {})
  assert(tostring(said):find("update StudioSync"), "Undo is refused: " .. tostring(said))
  -- Bee (at the floor) renames Gtr too, and renames Keys: Keys lands on James's; Gtr waits behind James's unsent rename
  level(12, B)
  T = T + 5
  S.edit(B, function()
    reaper.GetSetMediaTrackInfo_String(S.track(B, "Gtr"), "P_NAME", "Gtr 2", true)
    reaper.GetSetMediaTrackInfo_String(S.track(B, "Keys"), "P_NAME", "Keys 2", true)
  end)
  local k = track_events(S, function(v) return v.user == "Bee" and v.name == "Keys 2" end)[1]
  assert(k and k.lv == 12, "Bee's change goes out at level 12")
  level(11, A)
  S.recv(A)
  assert(S.track(A, "Keys 2"), "Bee's rename of Keys lands on James's: below the floor it still receives: " .. S.names(A))
  assert(S.track(A, "Lead") and not S.track(A, "Gtr 2"), "James's own rename stays (Bee's change to that track waits behind it): " .. S.names(A))
  print("rt-floor 3: below the floor nothing goes out, the edit is kept unsent and said, and the band's other changes still land")
  -- James updates: his kept rename goes out on the next look, at level 12
  level(12, A)
  assert(not sync.below_floor(), "James at the floor")
  T = T + 5
  S.settle(A)
  local g = track_events(S, function(v) return v.user == "James" and type(v.state) == "table" and v.state.name == "Lead" end)[1]
  assert(g and g.lv == 12, "the rename goes out once James updates, at level 12")
  assert(track_events(S, function(v) return v.user == "James" and v.oid == drums and v.gone and v.lv == 12 end)[1], "and the deletion")
  print("rt-floor 4: updated, the change kept below the floor goes out: no work lost")
  sync.LEVEL = LEVEL
end

-- ---- 5, 6. at the floor: as ever; a change made below it is held, history lands ----------------------------------------------------------------
do
  local S = studio("Floor5")
  local A, B = S.computer("James"), S.computer("Bee")
  for p in pairs(files) do if p:find(sync.floor_dir(A.cfg), 1, true) then files[p] = nil end end
  level(11, A)
  S.edit(A, function(F) for _, n in ipairs({ "Drums", "Bass", "Gtr", "Keys" }) do F.add_track(n) end end)
  S.keep(A); S.recv(B); S.keep(A); S.recv(B)
  local e = S.events(function(v) return v.user == "James" end)
  assert(#e > 0, "James's tracks went out")
  for _, v in ipairs(e) do assert(v.lv == 11, "each change carries its level") end
  print("rt-floor 5: at the floor an edit goes out as ever, with its level")
  level(11, B)
  local function last(name) local best; for _, v in ipairs(track_events(S, function(v) return v.name == name end)) do if not best or v.rev > best.rev then best = v end end; return best end
  -- Cee (below the floor: lv 10) renames Keys; Old (a StudioSync before floors: no lv) renames Bass now; and a change of Drums from before the floor
  local function put(user, name, newname, lv, time)
    local v = last(name)
    local st = band.json_decode(band.json_encode(v.state))
    st.name = newname
    local id = user .. "-20270101-000001Z-00001-00" .. #newname
    files[S.dir .. "/events/" .. id .. ".json"] = { type = "obj", obj = "track", oid = v.oid, id = id, user = user, name = newname, rev = v.rev + 1, base = v.rev,
      base_ev = v.id, state = st, time = time, hlc = (v.hlc or 0) + 1000, rk = 1, pk = 1, hv = 11, lv = lv, format = 1 }
    return id
  end
  local now = os.date("!%Y-%m-%dT%H:%M:%SZ")
  local c = put("Cee", "Keys", "Keys C", 10, now)
  local o = put("Old", "Bass", "Bass Old", nil, now)
  put("Hist", "Drums", "Drums H", nil, "2001-01-01T00:00:00Z")
  logged = {}
  S.recv(B)
  S.as(B)
  assert(S.track(B, "Keys") and not S.track(B, "Keys C"), "Cee's change (below the floor) isn't applied: " .. S.names(B))
  assert(S.track(B, "Bass") and not S.track(B, "Bass Old"), "nor Old's (no level, made since the floor): " .. S.names(B))
  assert(S.track(B, "Drums H"), "a change from before the floor lands: " .. S.names(B))
  assert(select(2, reaper.GetProjExtState(B.F.proj, sync.APPLIED, c)) == "" and select(2, reaper.GetProjExtState(B.F.proj, sync.APPLIED, o)) == "",
    "held, not dropped: neither is marked done")
  assert(sync.pending_events(B.F.proj, B.cfg, "Floor5", "main") == 0, "and not counted as still to come")
  assert(told("their changes wait"), "and the log says whose wait")
  print("rt-floor 6: a change made below the floor is held at the floor; history from before it lands")
  -- Health's row (rt-floor Recommendation 5, rt-c8): whose changes are held here, until a change of theirs at the floor lands
  local function held_now() return table.concat(sync.held_users("Bee", B.cfg.root), ",") end
  assert(held_now() == "Cee,Old", "Health names Cee and Old: " .. held_now())
  local mine = sync.held_seen
  sync.held_seen = {} -- (the tab in front is another Live sync, a Lua state of its own: it reads what this one shared. Live floor f4, 0.67.3)
  assert(held_now() == "Cee,Old", "the tab in front's Health names them too: " .. held_now())
  sync.held_seen = mine
  put("Cee", "Gtr", "Gtr by Cee", 11, "2099-01-01T00:00:00Z") -- (Cee updated)
  S.recv(B)
  S.as(B)
  assert(S.track(B, "Gtr by Cee"), "Cee's change at the floor lands: " .. S.names(B))
  assert(held_now() == "Old", "Cee's gone from the row once theirs land again: " .. held_now())
  sync.held_seen = {}
  assert(held_now() == "Old", "in every tab's Health: " .. held_now())
  sync.held_seen = mine
  assert(#sync.held_users("Old", B.cfg.root) == 0, "never yourself")
  local fresh = sync.HELD_FRESH
  sync.HELD_FRESH = 0
  assert(held_now() == "", "a held change not met for HELD_FRESH s has left the room")
  sync.HELD_FRESH = fresh
  print("rt-c8 floor: Health names whose changes are held, until theirs land again")
  sync.LEVEL = LEVEL
end

-- ---- 7. hv 11: no depth in a ranked track's line ------------------------------------------------------------------------------------------------
do
  assert(mirror.HV >= 11 and sync.LEVEL >= mirror.HV, "hv 11 or later, and the level not below it")
  local t = { name = "Gtr", parent = "B", depth = -1, rank = "V" }
  local u = { name = "Gtr", parent = "B", depth = 0, rank = "V" }
  assert(mirror.track_hash(t) == mirror.track_hash(u), "a ranked track's depth isn't in its hash")
  t.rank, u.rank = nil, nil
  assert(mirror.track_hash(t) ~= mirror.track_hash(u), "an unranked track's still is")
  print("rt-floor 7: a ranked track's hash leaves its depth to the tree")
end

-- ---- 8. said once each time it drops below, not once a session; Health reads the floor afresh (live check floor f3, rt-fixlive1) -----------
-- Fails on 52ce885: sync.floor_said was set once per Lua state, so a second drop below the floor said nothing.
do
  local S = studio("Floor8")
  local A, B = S.computer("James"), S.computer("Bee")
  local dir = sync.floor_dir(A.cfg)
  for p in pairs(files) do if p:find(dir, 1, true) then files[p] = nil end end
  local function says()
    local n = 0
    for _, l in ipairs(logged) do if l:find("older than the studio's", 1, true) then n = n + 1 end end
    return n
  end
  local function post() sync.post(A.cfg, "Floor8", "main", { type = "note", text = "x" }) end
  level(12, B)
  level(11, A)
  logged = {}
  post(); post()
  assert(says() == 1, "below the floor: said once (" .. says() .. ")")
  level(12, A) -- (James updates)
  level(11, A) -- (and runs the older one again)
  post(); post()
  assert(says() == 2, "dropped below again: said again, once (" .. says() .. ")")
  level(13, B) -- (the floor rises while James is below it)
  level(11, A)
  post()
  assert(says() == 3, "the floor rose: said again (" .. says() .. ")")
  sync.floor_held = { Cee = true }
  level(14, B); level(11, A)
  assert(sync.floor_held == nil, "a bandmate's hold is said again once the floor rises")
  local src = io.open("lib/page_health.lua"):read("a")
  assert(src:find("pcall(sync.floor_read, cfg, true)", 1, true), "Health reads the floor afresh at each build (was: up to FLOOR_EVERY late)")
  for p in pairs(files) do if p:find(dir, 1, true) then files[p] = nil end end
  sync.LEVEL = LEVEL
  sync.floor(A.cfg, true)
  print("rt-floor 8: \"older than the studio's\" is said each time this computer drops below the floor, and again when it rises")
end

-- ---- 9. a computer that starts takes the room's newest tempo map at once (rt-sync2h task 2) ------------------------------------------------
-- After a deploy that raised the level, the room's newest timeline change had been made at the level before: held by the floor, and still
-- picked as the newest map, so every older map was marked superseded and nothing landed. A computer that opened an older file (LinuxBox after
-- the 0.65.0 restart, rt-fixlive2's f4 prep; the desktop after 0.63.1, rt-sync2g) kept that file's map until someone changed the tempo again.
do
  local S = studio("Floor9")
  local A, B, C = S.computer("James"), S.computer("Bee"), S.computer("Cee")
  for p in pairs(files) do if p:find(sync.floor_dir(A.cfg), 1, true) then files[p] = nil end end
  level(LEVEL, A)
  local function map(n, bpm, lv, format)
    local id = string.format("James-20270101-00000%dZ-0000%d-000%d", n, n, n)
    files[S.dir .. "/events/" .. id .. ".json"] = { type = "timeline", id = id, user = "James", time = string.format("2027-01-01T00:00:0%dZ", n),
      format = format or band.FORMAT, lv = lv, tempo = { { time = 0, bpm = bpm, num = 4, denom = 4, linear = false } }, markers = {} }
    return id
  end
  local function bpm(c) S.as(c); return band.capture_tempo(c.F.proj)[1].bpm end
  map(1, 100, LEVEL)
  map(2, 113, LEVEL - 1) -- (the newest: made at the level before, as every map is right after a deploy that raises it)
  S.recv(B)
  assert(bpm(B) == 113, "the room's newest map lands though it was made a level lower: the floor guards what's hashed, and a timeline isn't (" .. bpm(B) .. ")")
  assert(sync.held_by_floor({ type = "obj", lv = LEVEL - 1 }) and not sync.held_by_floor({ type = "timeline", lv = LEVEL - 1 }),
    "an object change made a level lower is still held")
  assert(sync.held_by_floor({ type = "timeline", time = "2099-01-01T00:00:00Z" }), "and a timeline from a StudioSync before floors (no level), made since the floor, too")
  -- a newest map this version can't read (a newer format) doesn't keep the newest readable one out: it waits for the update, the rest land
  local newer = map(3, 90, LEVEL, band.FORMAT + 1)
  S.recv(C)
  assert(bpm(C) == 113, "a map this version can't read isn't picked as the newest: the newest readable lands (" .. bpm(C) .. ")")
  S.as(C)
  assert(select(2, reaper.GetProjExtState(C.F.proj, sync.APPLIED, newer)) == "" and sync.deferred[newer], "the unreadable one waits for the update, not marked done")
  print("rt-floor 9: a computer that starts takes the room's newest tempo map at once, one made a level lower too")
end

-- ---- 10. older changes from before a raise name the changes, not the person; a bandmate who updates mid-session (rt-floormsg) ----------------
-- Fails before rt-floormsg: every Live sync start on 0.67.3 said "James's / LinuxBox's / James-Laptop's StudioSync is older than the studio's"
-- on all four computers (each about itself too) for changes made before the floor rose to 16, and Health named them while no newer change of
-- theirs was read in that Lua state.
do
  local S = studio("Floor10")
  local A, B = S.computer("James"), S.computer("Bee")
  local dir = sync.floor_dir(A.cfg)
  for p in pairs(files) do if p:find(dir, 1, true) then files[p] = nil end end
  local function new_state() -- (a Live sync start: a Lua state of its own, and REAPER's ExtState gone with a restart)
    S.as(B)
    sync.held_seen, sync.floor_held, sync.status_at = {}, nil, {}
    reaper.DeleteExtState(band.SECTION, "floor held R", false)
  end
  new_state()
  level(LEVEL - 1, A)
  S.edit(A, function(F) for _, n in ipairs({ "Drums", "Bass", "Gtr", "Keys" }) do F.add_track(n) end end)
  S.recv(B)
  T = T + 60
  level(LEVEL, B) -- (the floor rises: James's and Bee's StudioSync updated)
  local function at(dt) return os.date("!%Y-%m-%dT%H:%M:%SZ", T + dt) end
  local n = 0
  local function put(user, name, newname, lv, time)
    local best
    for _, v in ipairs(track_events(S, function(v) return v.name == name or (v.state and v.state.name == name) end)) do if not best or v.rev > best.rev then best = v end end
    local st = band.json_decode(band.json_encode(best.state))
    st.name = newname
    n = n + 1
    local id = string.format("%s-20270101-0000%02dZ-00001-0001", user, n)
    files[S.dir .. "/events/" .. id .. ".json"] = { type = "obj", obj = "track", oid = best.oid, id = id, user = user, name = newname, rev = best.rev + 1,
      base = best.rev, base_ev = best.id, state = st, time = time, hlc = (best.hlc or 0) + 1000 * n, rk = 1, pk = 1, hv = mirror.HV, lv = lv, format = band.FORMAT }
    return id
  end
  -- changes made at the level before, before the raise: James's, LinuxBox's and Bee's own (the rooms on 11-30 were full of them)
  local olds = { put("James", "Drums", "Drums J", LEVEL - 1, at(-30)), put("LinuxBox", "Gtr", "Gtr L", LEVEL - 1, at(-20)), put("Bee", "Keys", "Keys B", LEVEL - 1, at(-10)) }
  local function held_now() return table.concat(sync.held_users("Bee", B.cfg.root), ",") end
  logged = {}
  S.recv(B)
  S.as(B)
  assert(not told("older than the studio"), "nobody is called older for changes made before the raise: " .. (told("older than the studio") or ""))
  assert(told("Older changes by James, LinuxBox and you, made before"), "the changes are named instead: " .. table.concat(logged, " | "))
  for _, id in ipairs(olds) do assert(select(2, reaper.GetProjExtState(B.F.proj, sync.APPLIED, id)) == "", "still held, not marked done: " .. id) end
  assert(S.track(B, "Drums") and S.track(B, "Gtr") and S.track(B, "Keys"), "and not applied: " .. S.names(B))
  assert(held_now() == "", "Health names nobody: " .. held_now())
  logged = {}
  S.recv(B)
  assert(#logged == 0 or not told("Older changes"), "said once per Live sync, not every pass")
  -- Cee hadn't got the new floor yet: a change at the level before, after the raise. Then Cee updates, mid-session
  put("Cee", "Bass", "Bass C", LEVEL - 1, at(30))
  logged = {}
  S.recv(B)
  S.as(B)
  assert(told("Cee's StudioSync is older than the studio's"), "a change made below the floor after the raise: Cee is older")
  assert(held_now() == "Cee", "Health names Cee: " .. held_now())
  assert(S.track(B, "Bass"), "Cee's change is held: " .. S.names(B))
  local cee_new = put("Cee", "Drums", "Drums C", LEVEL, at(60))
  S.recv(B)
  S.as(B)
  assert(S.track(B, "Drums C"), "Cee's change at the level lands: " .. S.names(B))
  assert(held_now() == "", "and Cee's gone from Health: " .. held_now())
  assert(S.track(B, "Bass"), "the change Cee made below it stays held: " .. S.names(B))
  -- the next Live sync start: Cee's change at the level is already applied here (not read again), only the held one is met
  assert(select(2, reaper.GetProjExtState(B.F.proj, sync.APPLIED, cee_new)) == "1", "(Cee's change at the level is done here)")
  files[S.dir .. "/status/Cee.json"] = { user = "Cee", lv = LEVEL, version = band.VERSION, time = at(90) }
  new_state()
  logged = {}
  S.recv(B)
  S.as(B)
  assert(not told("older than the studio"), "Cee's status says the studio's level: not called older on the next start: " .. (told("older than the studio") or ""))
  assert(told("Older changes by Cee, James, LinuxBox and you"), "Cee's held change is named as a change: " .. table.concat(logged, " | "))
  assert(held_now() == "", "Health names nobody: " .. held_now())
  -- a status below the level (Cee running the old one again) and a change made below the floor since: older again
  files[S.dir .. "/status/Cee.json"] = { user = "Cee", lv = LEVEL - 1, version = "old", time = at(150) }
  put("Cee", "Gtr", "Gtr C", LEVEL - 1, at(120))
  new_state()
  logged = {}
  S.recv(B)
  assert(told("Cee's StudioSync is older than the studio's"), "the floor still says who's really below it")
  assert(held_now() == "Cee", "and Health: " .. held_now())
  -- Dee updates between two passes here: a change below the floor and a newer one at the level arrive in the same pass
  put("Dee", "Keys", "Keys D", LEVEL - 1, at(200))
  put("Dee", "Drums C", "Drums D", LEVEL, at(210))
  logged = {}
  S.recv(B)
  assert(not told("Dee's StudioSync is older"), "said once the pass is read: Dee's newest change is at the level")
  assert(not held_now():find("Dee"), "nor on Health: " .. held_now())
  assert(told("Older changes by Dee"), "Dee's held change is named as a change: " .. table.concat(logged, " | "))
  -- what goes into a status file carries the level
  S.as(B)
  sync.write_status(B.F.proj, B.cfg, "Floor10", "main", {}, false)
  assert(files[S.dir .. "/status/Bee.json"].lv == sync.LEVEL, "a status carries this computer's level")
  for p in pairs(files) do if p:find(dir, 1, true) then files[p] = nil end end
  sync.LEVEL = LEVEL
  sync.floor(A.cfg, true)
  print("rt-floormsg 10: changes from before a raise are named as changes; a bandmate who updates mid-session isn't called older")
end

print("ok rt-floor")
