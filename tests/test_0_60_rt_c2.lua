-- rt-c2 (docs/rt/rt-c2.md): marker numbers by one rule on every computer, and History's preview with the marker objects then. Lua 5.4, from
-- the repo root. Each part fails without its piece:
--  1. (pure) marks.numbers: each marker its asked-for number; two asking for one, the lower oid keeps it and the other takes the lowest free;
--     regions apart; one with no oid keeps its own; the same numbers whatever order the list is in.
--  2. On a computer (the stand-in REAPER): a version asking for a number taken here puts both where the rule says; the move off it reads as
--     unchanged (the marker's hash is its asked-for number), a person's renumbering doesn't, and a deleted winner's number goes to the loser.
--  3. The look adopts a record made before numbers counted (hv 14): the version's number, nothing sent.
--  4. History's preview: histhear.markers_then (objects then: changed since, made since, gone since, untouched), the old timeline's list for
--     a point before any marker object, histhear.settle keeping markers in a plan, and prep placing a marker in beats on the map then.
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
local hh = require("histhear")
require("direct").send_live = function() return true end
require("prints").choose = function() end

-- ---- 1. the rule (pure) -----------------------------------------------------------------------------------------------------------------------
do
  local l = { { oid = "K-JAMES-2", ask = 2 }, { oid = "K-BEE-1", ask = 2 }, { oid = "K-CEE-1", ask = 1 }, { oid = "K-R1", region = true, ask = 2 },
    { ask = 3 }, { oid = "K-DEE-1", ask = 3 }, { oid = "K-EVE-1" } }
  local n = marks.numbers(l)
  assert(n[2] == 2 and n[3] == 1, "the lower oid keeps the number asked for twice (K-BEE before K-JAMES)")
  assert(n[5] == 3, "one with no oid yet keeps its own")
  assert(n[1] == 4 and n[6] == 5 and n[7] == 6, "the others take the lowest free, in the order they asked: " .. table.concat(n, ","))
  assert(n[4] == 2, "regions are numbered apart from markers")
  local r = {}
  for k = #l, 1, -1 do r[#r + 1] = l[k] end
  local m = marks.numbers(r)
  for k = 1, #l do assert(m[#l + 1 - k] == n[k], "the same numbers whatever the list's order") end
  local big = marks.numbers({ { oid = "K-X", ask = 5e11 }, { oid = "K-Y", ask = -3 } })
  assert(big[1] == 1 and big[2] == 2, "an ask no int holds is none: the lowest free")
  print("rt-c2 1: one numbering rule, the lower oid keeps a number asked for twice")
end

-- ---- 2. on a computer ---------------------------------------------------------------------------------------------------------------------------
local function find(F, name) for _, m in ipairs(F.markers) do if m.name == name then return m end end end
do
  reaper = A.reaper
  A.add_marker(false, 4, 4, "Cue") -- (number 1)
  A.add_marker(false, 10, 10, "Mine") -- (number 2: made here, a person's)
  marks.read(A.proj, "James") -- (the conversion: both have ids, and what they ask for is kept)
  local ok, h = marks.apply(A.proj, { oid = "K-ABE-1-1", state = { region = 0, at = "12.000000", name = "Theirs", num = 2 } })
  local mine, theirs = find(A, "Mine"), find(A, "Theirs")
  assert(ok and theirs.num == 2 and mine.num == 3, "a number asked for twice: the lower oid (K-ABE before K-OLD) keeps it, here as everywhere ("
    .. theirs.num .. ", " .. mine.num .. ")")
  local by = {}
  for _, x in ipairs(marks.read(A.proj, "James")) do by[x.m.name] = x end
  assert(h == by.Theirs.hash and by.Theirs.state.num == 2, "the landed version reads as it asks")
  assert(by.Mine.state.num == 2 and by.Mine.m.num == 3, "moved off its number by the rule, it still asks for 2: no change of anybody's")
  -- a person's renumbering: Cue to 7
  reaper.SetRegionOrMarkerInfo_Value(A.proj, reaper.GetRegionOrMarker(A.proj, -1, find(A, "Cue").guid), "I_NUMBER", 7)
  for _, x in ipairs(marks.read(A.proj, "James")) do by[x.m.name] = x end
  assert(by.Cue.state.num == 7 and find(A, "Cue").num == 7, "a person's renumbering is a change: it asks for 7 now")
  -- the winner goes: the loser gets the number it asked for, and still reads as unchanged
  marks.apply(A.proj, { oid = "K-ABE-1-1", gone = true })
  for _, x in ipairs(marks.read(A.proj, "James")) do by[x.m.name] = x end
  assert(not find(A, "Theirs") and find(A, "Mine").num == 2 and by.Mine.state.num == 2, "a number freed goes to the one that asked for it")
  print("rt-c2 2: numbers put by the rule here; the rule's moves aren't changes, a person's renumbering is")
end

-- ---- 3. a record from before numbers counted --------------------------------------------------------------------------------------------------
do
  local D = E.new("C:/D/Look.rpp")
  reaper = D.reaper
  D.add_marker(false, 4, 4, "Cue")
  local cfg = { user = "Dee", root = "R2" }
  local sent = {}
  local post = sync.post
  sync.post = function(c, song, room, ev, ...) sent[#sent + 1] = ev; return post(c, song, room, ev, ...) end
  local function look() D.clock = (D.clock or 0) + 1; mirror.watch(D.proj, cfg, "Look", "main", { can = function() return true end, mode = "everyone" }) end
  look()
  assert(#sent == 1 and sent[1].oid == "K-OLD-1-0" and sent[1].hv == 15, "the conversion goes, hv 15")
  -- the room's version as an older build made it: hv 14, a number this computer never had (its own was 1)
  local dir = sync.room_dir(cfg, "Look", "main")
  local old = band.json_decode(band.json_encode(sent[1]))
  old.id, old.hv, old.state.num, old.hash = "Bee-20270115-070000Z-00001-0009", 14, 4, "old-way"
  files[dir .. "/events/" .. old.id .. ".json"] = old
  mirror.remember(D.proj, old.oid, 1, "old-way", old.id, nil)
  sent = {}
  look(); look()
  assert(#sent == 0, "nothing goes out for it (" .. #sent .. ")")
  assert(find(D, "Cue").num == 4, "and it's numbered as the room's version says (" .. find(D, "Cue").num .. ")")
  local _, h = mirror.known(D.proj, old.oid)
  assert(h == marks.hash(old.state), "its record reads as that version now")
  -- an hv 15 record that differs is a change: sent
  reaper.SetRegionOrMarkerInfo_Value(D.proj, reaper.GetRegionOrMarker(D.proj, -1, find(D, "Cue").guid), "I_NUMBER", 9)
  look()
  assert(#sent == 1 and sent[1].state.num == 9, "a renumbering after it goes")
  sync.post = post
  print("rt-c2 3: a record from before numbers counted takes its version's number, nothing sent")
end

-- ---- 4. History's preview: the markers then -------------------------------------------------------------------------------------------------
do
  local function st(name, at, num, extra) local s = { region = 0, at = at, beat = 1, name = name, num = num }; for k, v in pairs(extra or {}) do s[k] = v end; return s end
  local today = { { oid = "K-A", state = st("Renamed", "8.000000", 1) }, { oid = "K-B", state = st("Made since", "12.000000", 2) },
    { oid = "K-C", state = st("Untouched", "16.000000", 3) } }
  local plan = { ["K-A"] = { state = st("Verse", "8.000000", 1) }, ["K-B"] = false, ["K-D"] = { state = st("Gone since", "20.000000", 1, { region = 1, at = "20.000000 24.000000" }) },
    ["K-E"] = { state = st("Asked 3 too", "30.000000", 3) } }
  local entries = { { kind = "obj", obj = "marker", oid = "K-A" } }
  local m = hh.markers_then(today, plan, entries, 1, { markers = { { name = "from the old timeline" } } })
  local names = {}
  for _, x in ipairs(m) do names[#names + 1] = x.name .. "=" .. x.num .. (x.region and "r" or "") end
  assert(table.concat(names, ",") == "Verse=1,Untouched=3,Gone since=1r,Asked 3 too=2", "the objects then, numbered by the rule: " .. table.concat(names, ","))
  assert(m[1].at == "8.000000" and m[1].beat == 1 and m[3].at == "20.000000 24.000000", "each by its place and kind")
  local older = hh.markers_then(today, {}, { { kind = "obj", obj = "item" } }, 1, { markers = { { name = "from the old timeline", pos = 2 } } })
  assert(#older == 1 and older[1].name == "from the old timeline", "before any marker object: the old timeline's list then")
  -- settle keeps a marker (it sits on no track): a Restore put back what changed since, the preview shows it
  local s = hh.settle({ ["K-A"] = { state = {} }, ["K-B"] = false }, function() return false end)
  assert(s["K-A"] and s["K-B"] == false, "histhear.settle keeps markers in the plan")
  -- prep: a marker in beats goes where its beats are on the map then (60 bpm: quarter note 8 is 8 s), its number as given
  local put = {}
  local P = setmetatable({
    CountProjectMarkers = function() return 1 end, DeleteProjectMarkerByIndex = function() end,
    TimeMap2_QNToTime = function(_, q) return q end,
    AddProjectMarker2 = function(_, rgn, pos, rend, name, num, col) put[#put + 1] = { rgn = rgn, pos = pos, rend = rend, name = name, num = num } end,
  }, { __index = function() return function() return 0 end end })
  local was = reaper
  reaper = P
  local ok, err = pcall(assert(load(hh.prep({ tl = { markers = m } }))), {})
  reaper = was
  assert(ok, err)
  assert(#put == 4 and put[1].name == "Verse" and put[1].pos == 8 and put[1].num == 1 and put[3].rgn == true and put[3].pos == 20 and put[3].rend == 24
    and put[4].num == 2, "prep puts each marker then where its beats are, numbered")
  print("rt-c2 4: History's preview has the marker objects as they were then")
end
print("ok")
