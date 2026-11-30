-- rt-c5 (docs/rt/remaining-2026-11-29.md C5, findings 2026-11-27 item 15): the web Project page more like REAPER, on Live sync's side.
-- dawview.edit_refusal (the page's Edit greyed with why, from sync.authority's answer), dawview.lane_rows with a track's lanes expanded,
-- dawview.build's take lanes and the ruler's sample rate, frame rate and offset, dawview.ruler_mode's absolute frames, and a link check of the
-- page files (take lanes, fade shapes, time formats, the edit cursor, Edit greyed, the phone's flagged mixer move). The reader's expanded
-- lanes and takes are in tests/test_0_60_rt_dawview.lua; the Mixer's refusal without the edit flag in tests/test_0_60_rt_mixer.lua. (James, rt)
package.path = "lib/?.lua;" .. package.path
reaper = setmetatable({
  time_precise = function() return 1000 end,
  GetOS = function() return "Win64" end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  GetExePath = function() return "C:/REAPER" end,
  GetResourcePath = function() return "C:/res" end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() return "" end end end })
local band = require("band")
band.log = function() end
local dawview = require("dawview")

-- ---- Edit greyed, with why ------------------------------------------------------------------------------------------------------------
local R = dawview.edit_refusal
assert(R({ mode = "driver", driver = "Bo" }, "James") == "View only: Bo is in control", "a Driver room run by Bo")
assert(R({ mode = "driver", driver = "James" }, "James") == nil, "the driver may")
assert(R({ mode = "driver" }, "James"):find("nobody is in control", 1, true), "a Driver room with nobody driving")
assert(R({ mode = "open", driver = "Bo", tracks = {} }, "James") == nil, "Claims: what nobody claimed is anyone's, so not greyed")
assert(R({ mode = "everyone" }, "James") == nil, "Open")
local admins = { mode = "admins", driver = "Bo", tracks = {}, regions = {}, times = {}, granted = {} }
assert(R(admins, "James"):find("^View only in this room"), "Admins only, not an admin, nothing granted, nothing claimed")
assert(R(admins, "James", true) == nil, "an admin may")
admins.granted.James = { by = "Bo" }
assert(R(admins, "James") == nil, "let edit here by an admin")
admins.granted.James = nil
admins.tracks.gtr = { user = "James", time = "t" }
assert(R(admins, "James") == nil, "a track of theirs claimed: something is theirs")
admins.tracks.gtr = nil
admins.times[1] = { user = "James", from = 0, to = 4 }
assert(R(admins, "James") == nil, "a stretch of time claimed")
admins.times[1] = { user = "Bo", from = 0, to = 4 }
assert(R(admins, "James") ~= nil, "Bo's claim isn't James's")
assert(R(nil, "James") == nil, "no answer from sync.authority yet: not greyed (each edit is still checked)")

-- ---- fixed lanes expanded, take lanes, the ruler's numbers -----------------------------------------------------------------------------
local at, nl = dawview.lane_rows({ { lane = 2 } }, 4)
assert(nl == 4 and at[0] == 0 and at[3] == 3, "expanded: every lane a row, empty ones too")
assert(dawview.lane_rows({ { lane = 0 } }, 1) == nil, "one lane: a plain track")
local raw = { key = "S/main", len = 10, bars = {}, sigs = {}, tempo = {}, markers = {}, rf = 5, fps = 25, to = 3600, tl = true, tracks = {
  { name = "Vox", depth = 0, items = { { pos = 0, len = 2, name = "b", peaks = "11", ta = 1,
    takes = { { name = "a", peaks = "00" }, { name = "b", peaks = "11" }, { name = "", midi = true, notes = { 0, 100, 60 } } } } } },
  { name = "Comp", depth = 0, lanes = 2, items = { { pos = 0, len = 1, lane = 1, lane_off = true } } },
} }
local head, chunks = dawview.build(raw)
assert(head.tl == 1 and head.fps == 25 and head.to == 3600 and head.rf == 5 and head.sr == nil, "the header: takes in lanes, frame rate, offset")
local it = chunks[1].t.tr[1][1]
assert(#it.tk == 3 and it.ta == 1 and it.tk[1].n == "a" and it.tk[3].n == nil and it.tk[3].x == 1 and it.tk[3].nt[3] == 60, "each take: name, peaks or notes")
assert(head.tracks[2].nl == 2 and chunks[1].t.tr[2][1].ln == 1 and chunks[1].t.tr[2][1].lo == 1, "an expanded track's rows, a lane that doesn't play")
local sig = chunks[1].sig
raw.tracks[1].items[1].ta = 0
assert(select(2, dawview.build(raw))[1].sig ~= sig, "another active take resends the chunk")
raw.tracks[1].items[1].ta = 1
raw.tracks[1].items[1].takes[1].name = "a2"
assert(select(2, dawview.build(raw))[1].sig ~= sig, "a take renamed resends it")
raw.to, raw.tl = 0, nil
assert(dawview.build(raw).to == nil and dawview.build(raw).tl == nil, "no offset, takes not in lanes: not sent")
-- absolute frames (mode 8): a whole number none of modes 0-5 writes
local fmt = { [0] = "1:01.250", [1] = "31.1.00 / 1:01.250", [2] = "31.1.00", [3] = "61.250", [4] = "2940000", [5] = "0:01:01:07", [8] = "1531" }
reaper.format_timestr_pos = function(_, _, m) return m == -1 and fmt[8] or fmt[m] or fmt[0] end
assert(dawview.ruler_mode() == 8, "absolute frames")
reaper.format_timestr_pos = function(_, _, m) return m == -1 and "77" or "x" .. m end
assert(dawview.ruler_mode() == nil, "a whole number that mode 8 did not write: nil")
reaper.format_timestr_pos = nil

-- ---- the page files ---------------------------------------------------------------------------------------------------------------------
local function read(path) local f = assert(io.open(path, "rb"), path); local s = f:read("a"); f:close(); return s end
local daw, css, draw, phone, mixer = read("lib/webui/daw.js"), read("lib/webui/daw.css"), read("lib/webui/draw.js"), read("lib/webui/phonedaw.js"), read("lib/webmixer.lua")
for _, want in ipairs({ "function takeRows(it, h)", "head.tl && tk.length > 1", "function fadeGain(shape, u)", "fadeGain(shape, side ? 1 - u : u)",
    "[0, 3, 4, 5, 8].includes(head.rf)", "function tfmt(t, short)", "head.sr", "head.fps", "head.to", "function roWhy()", "m.e.disabled = !!why;",
    "if (on && roWhy()) { on = false;", "y - itemBox(lane, it)[0] < 12", "dim = it.m || tr.m || it.lo", "this REAPER's own edit cursor as REAPER draws it",
    "fadeGain, tfmt," }) do
  assert(daw:find(want, 1, true), "daw.js has " .. want)
end
assert(not daw:find("marks.push([cur.me.cur", 1, true), "your own edit cursor isn't a named pill any more")
assert(css:find(".dmode .dme:disabled", 1, true) and css:find(".dmwhy", 1, true), "Edit greyed, and its why")
assert(draw:find("S.laneH ? S.laneH(i) : V.LANE", 1, true), "a drawing anchored by the track's own lane height")
assert(phone:find("done: true, edit: true }", 1, true), "the phone's track volume and mute carry the flag")
assert(mixer:find('if not mine and not c.edit then return require("dawedit").VIEW_WHY end', 1, true), "the Mixer refuses a move without it")
print("ok rt c5")
