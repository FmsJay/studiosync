-- rt-onepanel1 (docs/rt/rt-onepanel1.md, "History's first build"): History's rows on a long room. lib/recall.lua keeps events without their
-- state and reads it from the file at each ask; mirror.entry_lane asked for it at every step of its walk back, so a deleted track's walk read
-- its last event's file thousands of times (the web History page's first build held the laptop's REAPER 295 s on LV Checks, 3,927 changes).
-- Lua 5.4, from the repo root. Fails without the fix:
--  1. entry_lane reads each event's state at most once (a deleted track behind 3,000 other changes), and answers as before.
--  2. same_moment through its act index gives exactly what the whole-list scan gave, also after the list grows.
package.path = "lib/?.lua;" .. package.path
reaper = setmetatable({}, { __index = function() return function() return "" end end })
local mirror = require("mirror")

local reads = 0
local function lazy(ev, state) -- (recall.lua's lazy event: the state comes from "the file" at each ask)
  return setmetatable(ev, { __index = function(_, k) if k == "state" then reads = reads + 1; return state end end })
end

-- ---- 1. one read per event ----------------------------------------------------------------------------------------------------------------
local es = {}
for n = 1, 3001 do es[n] = lazy({ kind = "obj", obj = "item", oid = "I" .. n, time = string.format("2026-11-01T01:%02d:%02dZ", n // 60 % 60, n % 60), id = "b" .. n }, "<ITEM\nBANDLANE 1\n>") end
es[1501] = lazy({ kind = "obj", obj = "track", oid = "T1", time = "2026-11-01T00:00:00Z", id = "a" }, { lanes = 2 }) -- (its track state: a table, so the walk goes on past it)
es[3002] = { kind = "obj", obj = "track", oid = "T1", gone = true, time = "2026-11-02T00:00:00Z", id = "z" }
reads = 0
assert(mirror.entry_lane(es, 3002) == nil and es[3002].lane_time == es[1501].time, "a deleted track: no lane, its last event's time")
assert(reads <= 2, "its last event's state read once, not at every step back: " .. reads)
reads = 0
assert(mirror.entry_lane(es, 3001) == 1 and reads == 1, "an item on lane 1: its own state, read once")
-- a deleted item: the lane its item had last
local del = { es[1], lazy({ kind = "obj", obj = "item", oid = "IX", time = "t1", id = "c" }, "<ITEM\nBANDLANE 3\n>"), { kind = "obj", obj = "item", oid = "IY", time = "t2", id = "d" },
  { kind = "obj", obj = "item", oid = "IX", gone = true, time = "t3", id = "e" } }
assert(mirror.entry_lane(del, 4) == 3 and del[4].lane_time == "t1", "a deleted item: its last lane")

-- ---- 2. same_moment: the act index gives what the scan gave -------------------------------------------------------------------------------
local function scan(entries, i) -- (the whole-list scan as it was, for the act part)
  local e, out, had = entries[i], {}, { [i] = true }
  for j, p in ipairs(entries) do
    if not had[j] and p.act == e.act and p.kind == "obj" and p.oid ~= e.oid and p.user == e.user and (not p.restored) == (not e.restored)
      and not (e.gone and p.gone and mirror.entry_lane(entries, j) ~= mirror.entry_lane(entries, i)) then out[#out + 1] = j end
  end
  return out
end
math.randomseed(7)
local list = {}
local function add(n)
  for _ = 1, n do
    local k = #list + 1
    list[k] = { kind = "obj", obj = math.random(2) == 1 and "item" or "track", oid = "O" .. math.random(40), user = math.random(2) == 1 and "A" or "B",
      act = math.random(4) > 1 and ("act" .. math.random(15)) or nil, gone = math.random(5) == 1 or nil, restored = math.random(9) == 1 or nil,
      time = string.format("2026-11-01T00:%02d:%02dZ", k // 60 % 60, k % 60), id = "e" .. k, state = "<ITEM\nBANDLANE " .. math.random(0, 2) .. "\n>" }
  end
end
local function check(what)
  for i, e in ipairs(list) do
    if e.act then
      local got, want = mirror.same_moment(list, i), scan(list, i)
      local g = {}
      for x = 2, #got do g[#g + 1] = got[x] end -- (got[1] is i; same-second neighbours come next: none here, every entry its own second)
      assert(table.concat(g, ",") == table.concat(want, ","), what .. ": entry " .. i .. " " .. table.concat(g, ",") .. " vs " .. table.concat(want, ","))
    end
  end
end
add(300); check("first")
add(50); check("after the list grew")
print("ok test_0_61_rt_lazylane")
