-- rt-sync3a (docs/rt/rt-sync3a.md): markers and regions as objects (lib/marks.lua). Lua 5.4, from the repo root. Each part fails without its
-- piece:
--  1. (pure) a marker's state: its place in quarter notes where the project's timebase keeps it on its beats, its number hashed (rt-c2),
--     a bandmate's state checked field by field.
--  2. An existing song's markers get the same oids on two computers that convert at once (K-OLD<k>-<num>-<region>, k counting repeats), and
--     a marker made after that a new oid of its maker's.
--  3. marks.apply: a marker added (its number asked for), changed (moved and renamed) and deleted by its oid; a region's render row.
--  4. Two first versions of one converted marker (two computers converting at once) merge from nothing into one version, so a later rename
--     and a move made apart merge as any object's changes do (mirror.event_file, judge.settled's opt.root).
--  5. The timeline is the tempo map alone: its signature holds no markers, and a timeline change that still lists them doesn't touch them.
--  6. The look sends a new marker as an object, the conversion once, and nothing more after it.
package.path = "lib/?.lua;tests/fixtures/?.lua;" .. package.path
local T = 1800000000
local real_time, real_date = os.time, os.date
os.time = function(t) if t then return real_time(t) end return T end
os.date = function(fmt, t) return real_date(fmt, t or T) end
local E = require("editreaper")
local A = E.new("C:/A/Song.rpp")
reaper = A.reaper
local band = require("band")
local files = {}
band.read_json = function(path) local v = files[path]; if type(v) == "table" then return band.json_decode(band.json_encode(v)) end end
band.write_json = function(path, v) files[path] = band.json_decode(band.json_encode(v)); return true end
band.log = function() end
local function list(dir) local out = {}; for p in pairs(files) do local f = p:match("^" .. dir:gsub("%p", "%%%0") .. "/([^/]+%.json)$"); if f then out[#out + 1] = f end end; table.sort(out); return out end
band.files, band.listing = list, function(dir) return list(dir) end
package.loaded.trust = { claim_ok = function() return true end }
local marks = require("marks")
local mirror = require("mirror")
local sync = require("sync")
local judge = require("judge")
require("direct").send_live = function() return true end
require("prints").choose = function() end

-- ---- 1. pure ---------------------------------------------------------------------------------------------------------------------------------
do
  local m = { region = true, pos = 8, ["end"] = 16, name = "Chorus", color = 0, num = 2, render = { "T-1", "MASTER" } }
  local s0 = marks.state(A.proj, m, 0)
  assert(s0.at == "8.000000 16.000000" and s0.beat == nil and s0.region == 1 and s0.color == nil and s0.render == "T-1 MASTER", "time: its seconds")
  local s1 = marks.state(A.proj, m, 1)
  assert(s1.at == "16.000000 32.000000" and s1.beat == 1, "beats: quarter notes at 120 bpm (" .. s1.at .. ")")
  local n = {}
  for k, v in pairs(s1) do n[k] = v end
  n.num = 7
  assert(marks.hash(n) ~= marks.hash(s1), "its number is hashed: a renumbering travels (rt-c2)")
  n.num = s1.num
  n.name = "Bridge"
  assert(marks.hash(n) ~= marks.hash(s1), "its name is")
  local a, b = marks.place(A.proj, s1)
  assert(math.abs(a - 8) < 1e-9 and math.abs(b - 16) < 1e-9, "placed back in seconds on the map here")
  assert(marks.valid(s1) and marks.valid({ region = 0, at = "4.000000", name = "" }), "valid")
  for _, bad in ipairs({ { region = 2, at = "1", name = "" }, { region = 0, at = "x", name = "" }, { region = 0, at = "1", name = 5 },
      { region = 0, at = "1", name = "", extra = 1 }, { region = 0, at = "1e999", name = "" }, { region = 0, at = "1", name = string.rep("n", 2000) } }) do
    assert(not marks.valid(bad), "a bad state is refused: " .. band.json_encode(bad))
  end
  assert(sync.readable({ type = "obj", obj = "marker", oid = "K-X", rev = 1, state = s1 }) and not sync.readable({ type = "obj", obj = "marker", oid = "K-X", rev = 1, state = { region = 9 } }),
    "sync.readable checks a marker's state")
  print("rt-sync3a 1: a marker's state, in beats, its number hashed, checked as bandmate data")
end

-- ---- 2. conversion: the same oids on two computers --------------------------------------------------------------------------------------------
local function seed(F) F.add_marker(true, 0, 8, "Verse"); F.add_marker(true, 8, 16, "Chorus"); F.add_marker(false, 4, 4, "Cue") end
local B = E.new("C:/B/Song.rpp")
do
  seed(A.F or A); seed(B.F or B)
  reaper = A.reaper
  local la = marks.read(A.proj, "James")
  reaper = B.reaper
  local lb = marks.read(B.proj, "Bee")
  local ia, ib = {}, {}
  for _, x in ipairs(la) do ia[x.m.name] = x.oid end
  for _, x in ipairs(lb) do ib[x.m.name] = x.oid end
  assert(ia.Verse == "K-OLD-1-1" and ia.Chorus == "K-OLD-2-1" and ia.Cue == "K-OLD-1-0", "converted: " .. band.json_encode(ia))
  for k, v in pairs(ia) do assert(ib[k] == v, "the same oid on both: " .. k) end
  for _, x in ipairs(la) do for _, y in ipairs(lb) do if x.oid == y.oid then assert(x.hash == y.hash, "and the same hash: " .. x.oid) end end end
  -- after the first read: a new marker gets its maker's oid, and the old ones keep theirs
  reaper = A.reaper
  A.add_marker(false, 20, 20, "Hook")
  local again = {}
  for _, x in ipairs(marks.read(A.proj, "James")) do again[x.m.name] = x.oid end
  assert(again.Verse == ia.Verse and again.Hook and again.Hook:find("^K%-JAMES%-"), "a marker made since: a new oid of its maker's (" .. tostring(again.Hook) .. ")")
  -- two markers of one number and kind (an older song can have them): the second counts on
  local C = E.new("C:/C/Song.rpp")
  reaper = C.reaper
  C.add_marker(false, 1, 1, "a", 3); local m2 = C.add_marker(false, 2, 2, "b"); m2.num = 3
  local ic = {}
  for _, x in ipairs(marks.read(C.proj, "Cee")) do ic[x.m.name] = x.oid end
  assert(ic.a == "K-OLD-3-0" and ic.b == "K-OLD2-3-0", "a repeat counts on: " .. band.json_encode(ic))
  print("rt-sync3a 2: two computers converting at once give each marker the same oid; one made after gets its maker's")
end

-- ---- 3. marks.apply --------------------------------------------------------------------------------------------------------------------------
do
  reaper = B.reaper
  local function find(name) for _, m in ipairs(B.markers) do if m.name == name then return m end end end
  local ok, h = marks.apply(B.proj, { oid = "K-JAMES-1-1", state = { region = 0, at = "40.000000", beat = 1, name = "Hook", num = 9 } })
  local hook = find("Hook")
  assert(ok and hook and math.abs(hook.pos - 20) < 1e-9 and hook.num == 9, "added at quarter note 40 (20 s), its number as asked")
  assert(h == marks.hash({ region = 0, at = "40.000000", beat = 1, name = "Hook", num = 9 }), "the hash it reads as here")
  ok = marks.apply(B.proj, { oid = "K-JAMES-1-1", state = { region = 0, at = "44.000000", beat = 1, name = "Hook 2", num = 9 } })
  assert(ok and find("Hook 2") and math.abs(find("Hook 2").pos - 22) < 1e-9 and not find("Hook"), "moved and renamed: the same marker")
  -- a number taken here: never doubled; the lower oid keeps it (rt-c2: K-CEE < K-JAMES), the other takes the lowest free
  marks.apply(B.proj, { oid = "K-CEE-1-2", state = { region = 0, at = "50.000000", beat = 1, name = "Other", num = 9 } })
  assert(find("Other") and find("Other").num == 9 and find("Hook 2").num ~= 9, "a number asked for twice: the lower oid keeps it")
  -- a region's render row
  local tr = B.add_track("Keys")
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:band_oid", "T-KEYS", true)
  marks.apply(B.proj, { oid = "K-OLD-2-1", state = { region = 1, at = "16.000000 32.000000", beat = 1, name = "Chorus", render = "T-KEYS" } })
  local ch = find("Chorus")
  assert(ch and (B.matrix[ch.num] or {})[1] == tr, "the region's render row")
  ok = marks.apply(B.proj, { oid = "K-JAMES-1-1", gone = true })
  assert(ok and not find("Hook 2"), "deleted")
  print("rt-sync3a 3: marks.apply adds, changes and deletes a marker by its oid")
end

-- ---- 4. two conversions at once merge from nothing ---------------------------------------------------------------------------------------------
do
  local dir = "R/Song/rooms/main"
  local st = { region = 1, at = "16.000000 32.000000", beat = 1, name = "Chorus", num = 2 }
  local function put(id, user, rev, state, base, hlc)
    files[dir .. "/events/" .. id .. ".json"] = { type = "obj", obj = "marker", oid = "K-OLD-2-1", id = id, user = user, rev = rev, state = state, base_ev = base,
      hlc = hlc, time = "2027-01-15T07:00:00Z", format = band.FORMAT, lv = sync.LEVEL }
  end
  put("James-20270115-070000Z-00001-0001", "James", 1, st, nil, 1000)
  put("Bee-20270115-070000Z-00001-0002", "Bee", 1, st, nil, 1001)
  require("evindex").load(dir)
  local s = mirror.judge(nil, "K-OLD-2-1", dir, {})
  assert(s.complete and s.v and mirror.split_merge(s.v.id) and s.v.state.name == "Chorus" and #(s.v.clashed or {}) == 0,
    "two first versions of one converted marker are one merged version (" .. tostring(s.v and s.v.id) .. ")")
  -- a rename on one, a move on the other, both made on that merge: both stand
  local renamed, moved = {}, {}
  for k, v in pairs(st) do renamed[k], moved[k] = v, v end
  renamed.name, moved.at = "Bridge", "24.000000 40.000000"
  put("James-20270115-070100Z-00002-0003", "James", 2, renamed, s.v.id, 2000)
  put("Bee-20270115-070100Z-00002-0004", "Bee", 2, moved, s.v.id, 2001)
  require("evindex").forget(dir)
  require("evindex").load(dir)
  local s2 = mirror.judge(nil, "K-OLD-2-1", dir, {})
  assert(s2.complete and s2.v and s2.v.state.name == "Bridge" and s2.v.state.at == "24.000000 40.000000", "a rename and a move made apart: both ("
    .. tostring(s2.v and s2.v.state.name) .. " at " .. tostring(s2.v and s2.v.state.at) .. ")")
  assert(not marks.root({ obj = "marker", oid = "K-JAMES-1-1" }) and marks.root({ obj = "marker", oid = "K-OLD-2-1" }), "only a converted marker's first version merges from nothing")
  print("rt-sync3a 4: two conversions at once are one version; changes made on it merge")
end

-- ---- 5. the timeline is the tempo map alone ------------------------------------------------------------------------------------------------
do
  reaper = A.reaper
  local sig = band.json_decode(sync.timeline_sig(A.proj))
  assert(type(sig[2]) == "table" and #sig[2] == 0 and sig[4] == sync.TIMELINE_FORMAT and sync.TIMELINE_FORMAT == 7, "no markers in the timeline's signature")
  local before = #A.markers
  sync.apply(A.proj, { type = "timeline", user = "Bee", tempo = { { time = 0, bpm = 120, num = 4, denom = 4, linear = false } }, markers = {} }, "R/Song/rooms/main", nil, nil)
  assert(#A.markers == before, "a timeline change that still lists markers (none here) doesn't touch them")
  print("rt-sync3a 5: the timeline is the tempo map alone")
end

-- ---- 6. the look: a new marker goes as an object; conversion once, then nothing ----------------------------------------------------------------
do
  local D = E.new("C:/D/Look.rpp")
  reaper = D.reaper
  seed(D)
  local cfg = { user = "Dee", root = "R2" }
  local sent = {}
  local post = sync.post
  sync.post = function(c, song, room, ev, ...) sent[#sent + 1] = ev; return post(c, song, room, ev, ...) end
  local function look() D.clock = (D.clock or 0) + 1; mirror.watch(D.proj, cfg, "Look", "main", { can = function() return true end, mode = "everyone" }) end
  look()
  local n = 0
  for _, ev in ipairs(sent) do if ev.obj == "marker" then n = n + 1; assert(ev.oid:find("^K%-OLD") and type(ev.state) == "table", "a conversion: " .. ev.oid) end end
  assert(n == 3, "the conversion goes once: one change per marker (" .. n .. ")")
  sent = {}
  look(); look()
  assert(#sent == 0, "and nothing more after it (" .. #sent .. ")")
  D.add_marker(false, 30, 30, "New")
  look()
  assert(#sent == 1 and sent[1].obj == "marker" and sent[1].state.name == "New" and sent[1].type == "obj", "a new marker goes as an object")
  local timelines = 0
  for _, ev in ipairs(sent) do if ev.type == "timeline" then timelines = timelines + 1 end end
  assert(timelines == 0, "with no timeline change")
  sync.post = post
  print("rt-sync3a 6: the look sends the conversion once and each new marker as an object")
end
print("ok")
