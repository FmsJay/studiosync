-- rt-p1b (two sync-core leftovers from rt-p6, docs/rt/rt-history2.md round 2): (1) an item restored from a version made under another tempo
-- map is stretched as REAPER's "beats (position, length, rate)" timebase stretches it (snap offset, fades, an audio take's rate; a MIDI
-- take's rate stays), and an automation part's points and items go onto their beats the same way (mirror.retime, mirror.retime_env until
-- rt-sync2f; now a version from before is read into beats by the map it names and put in seconds on another: lib/beats.lua's upgrade and
-- seconds_on, the same numbers; the Restore end to end is in tests/test_0_60_rt_edits.lua); (2) a comp piece's change names the lane it came from (mirror.comp_from, the
-- change's from_lane), which the time lapse reads (lib/webhistory.lua, lib/webui/history.js). Lua 5.4, from the repo root.
package.path = "lib/?.lua;" .. package.path
reaper = setmetatable({}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() return 0 end end end })
local mirror = require("mirror")
local wh = require("webhistory")
local function num(s, pat) return tonumber(s:match(pat)) end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-9 end

-- (1. went in rt-sync3a: it pinned reading a version from before beats by its map (beats.upgrade), dropped in rt-sync3a)

-- (2. went in rt-sync3a: it pinned reading a version from before beats by its map (beats.upgrade), dropped in rt-sync3a)

-- ---- 3. a comp piece's source lane ---------------------------------------------------------------------------------------------------------
local function it(lane, pos, len, file, soffs, rate)
  return string.format("<ITEM\nPOSITION %s\nLENGTH %s\nSOFFS %s\nPLAYRATE %s 1 0 -1 0 0.0025\n<SOURCE WAVE\nFILE \"%s\"\n>\n>\nBANDLANE %d\n", pos, len, soffs or 0, rate or 1, file, lane)
end
local src1, src2 = it(1, 10, 8, "C:/m/take1.flac"), it(2, 10, 8, "media/take2.flac")
assert(mirror.comp_from(it(0, 12, 3, "media/take2.flac", 2), "1,0,0", { src1, src2 }) == 2, "a stretch of lane 2's take, in the lane that plays")
assert(mirror.comp_from(it(0, 12, 3, "J:/x/TAKE2.FLAC", 2), "1,0,0", { src1, src2 }) == 2, "the same file by its name (the studio's path or this computer's)")
assert(mirror.comp_from(it(0, 12, 3, "media/take2.flac", 1), "1,0,0", { src1, src2 }) == nil, "off the source's alignment: not a piece of it")
assert(mirror.comp_from(it(0, 16, 3, "media/take2.flac", 6), "1,0,0", { src1, src2 }) == nil, "running past the source's end: not a piece of it")
assert(mirror.comp_from(it(0, 12, 3, "media/take2.flac", 4, 2), "1,0,0", { src1, src2 }) == nil, "another rate: not a piece of it")
assert(mirror.comp_from(it(0, 12, 3, "media/take2.flac", 2), "1,0,0", { src1, src2, it(1, 10, 8, "x/take2.flac") }) == 1, "two lanes hold it: the lowest")
assert(mirror.comp_from(src2, "1,0,0", { src1, it(0, 10, 8, "media/take2.flac") }) == nil, "a source take in a lane that doesn't play names none (a whole-take comp)")
assert(mirror.comp_from(it(0, 10, 8, "media/take2.flac"), "1,0,0", { src1, src2 }) == 2, "and the whole-take piece names its lane")
assert(mirror.comp_from(it(0, 12, 3, "media/take2.flac", 2), nil, { src2 }) == 2, "the track's lanes unknown: still found")
assert(mirror.comp_from(it(0, 12, 3, "media/take2.flac", 2):gsub("BANDLANE 0\n", ""), "1,0,0", { src2 }) == nil, "not on a lane: none")
assert(mirror.comp_from("<ITEM\nPOSITION 12\nLENGTH 3\n<SOURCE MIDI\n>\n>\nBANDLANE 0\n", "1,0,0", { src2 }) == nil, "MIDI: none")

-- ---- 4. the time lapse: a frame's item carries it when its change says, and not otherwise -------------------------------------------------
assert(wh.detail('{"type":"obj","obj":"item","from_lane":2,"state":"<ITEM\\nLENGTH 3\\n>\\nBANDLANE 0\\n"}', { obj = "item", rev = 2 }).from == 2, "read from the change's text")
assert(wh.detail('{"type":"obj","obj":"item","state":"<ITEM\\nLENGTH 3\\n>\\nBANDLANE 0\\n"}', { obj = "item", rev = 2 }).from == nil, "an older change says nothing")
local evs = {
  { type = "obj", obj = "item", oid = "I-1", rev = 1, user = "Bee", time = "2026-11-21T10:00:00Z", track = "T-1", name = "Vox", pos = 12, id = "e1" },
  { type = "obj", obj = "item", oid = "I-2", rev = 1, user = "Bee", time = "2026-11-21T10:00:05Z", track = "T-1", name = "Vox", pos = 20, id = "e2" },
}
local d = { [evs[1]] = { lane = 0, len = 3, from = 2 }, [evs[2]] = { lane = 0, len = 2 } }
local h = wh.build(evs, function(x) return d[x] end, { places = { ["T-1"] = 0 } })
local rows = {}
for _, f in ipairs(h.frames) do for _, a in ipairs(f.i or {}) do rows[a[3]] = a end end
assert(rows[12] and rows[12][7] == 0 and rows[12][8] == 2 and rows[20] and rows[20][8] == nil, "a frame's item row: lane, then its source lane only when known")
local f = assert(io.open("lib/webui/history.js", "rb")); local hj = f:read("a"); f:close()
assert(hj:find("const src = (a) => (Number.isInteger(a[7]) && a[7] >= 0 ? a[7] : -1);", 1, true) and hj:find("if (src(a) >= 0) return true;", 1, true)
  and hj:find("'from lane ' : 'L') + (src(a) + 1)", 1, true), "history.js: a piece with a source lane is a comp piece, labelled with the lane (1-based)")
print("ok rt-p1b")
