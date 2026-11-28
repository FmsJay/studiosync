-- rt-sync2k: phase 9 of rt-sync2 (docs/rt/rt-sync2.md 5d), lib/objrec.lua. Lua 5.4, from the repo root.
--  1. A view is its field's plain table: reads, writes, pairs and next as before.
--  2. An object's record is its row across the views; recs.drop takes every field of it, recs.drop_project every field of each of the
--     project's objects, and leaves a project whose name only starts the same.
--  3. A store per mirror: mirror's per-object tables are its views, and the look's sweep drops the record of an object that left.
--  4. A project's tab closed: the look's sweep of closed tabs drops every record of it.
package.path = "lib/?.lua;tests/fixtures/?.lua;" .. package.path
local objrec = require("objrec")

-- 1
local recs = objrec.new()
local unsent, quiet = recs.view("unsent"), recs.view("quiet")
assert(recs.view("unsent") == unsent and getmetatable(unsent) == nil, "one plain table per field")
unsent["P1I-1"], quiet["P1I-1"], quiet["P1F-2"] = true, { key = "k" }, false
local n = 0
for k, v in pairs(unsent) do n = n + 1; assert(k == "P1I-1" and v == true) end
assert(n == 1 and next(recs.view("other")) == nil, "pairs and next as a plain table's")

-- 2
local r = recs.get("P1", "I-1")
assert(r.unsent == true and r.quiet.key == "k" and recs.get("P1", "F-2").quiet == false and recs.get("P1", "I-9") == nil, "the row across the views")
unsent["P10I-1"], unsent["P1I-3"], quiet["P2I-1"] = true, true, 1
recs.drop("P1", "I-1")
assert(unsent["P1I-1"] == nil and quiet["P1I-1"] == nil and unsent["P1I-3"], "drop: every field of that object, nothing else")
recs.drop_project("P1")
assert(unsent["P1I-3"] == nil and quiet["P1F-2"] == nil, "drop_project: every object of the project")
assert(unsent["P10I-1"] and quiet["P2I-1"] == 1, "a project whose name only starts the same is left")

-- 3
local E = require("editreaper")
reaper = E.new("C:/A/Song.rpp").reaper
local mirror = require("mirror")
assert(mirror.objrec and mirror.unsent == mirror.objrec.view("unsent"), "mirror's per-object tables are its store's views")
assert(objrec.new().view("unsent") ~= mirror.unsent, "a store per mirror")
mirror.unsent["P1I-9"], mirror.unsent["P1I-7"], mirror.objrec.view("test")["P1I-9"] = true, true, 1
for name in pairs(mirror.objrec.V) do mirror.objrec.view(name)["P1I-9"] = mirror.objrec.view(name)["P1I-9"] or "x" end
mirror.sweep_unsent("P1", { ["I-7"] = true })
assert(mirror.objrec.get("P1", "I-9") == nil and mirror.unsent["P1I-7"], "an object neither here nor known: its whole record goes")

-- 4. A project's tab closed (the look's sweep of its closed tabs): every per-object flag of it goes, another project's stay
local F = E.new("C:/A/Song.rpp")
reaper = F.reaper
local gone, here = F.proj, E.new("C:/B/Other.rpp")
mirror.item_states(gone, {}, {}, "", {})
mirror.unsent[tostring(gone) .. "I-1"], mirror.fx_quiet[tostring(gone) .. "F-1"], mirror.unsent[tostring(here.proj) .. "I-1"] = true, "k", true
local valid = reaper.ValidatePtr
reaper.ValidatePtr = function(p, t) if p == gone then return false end return valid(p, t) end
mirror.item_states(here.proj, {}, {}, "", {})
reaper.ValidatePtr = valid
assert(mirror.objrec.get(gone, "I-1") == nil and mirror.objrec.get(gone, "F-1") == nil and mirror.unsent[tostring(here.proj) .. "I-1"], "a closed tab's records go")
print("ok objrec")
