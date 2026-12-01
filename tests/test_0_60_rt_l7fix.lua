-- rt-l7fix (docs/rt/rt-l7fix.md): a guest's take placed by how far the audio hook's block runs ahead of the audible position (lib/guestweb.lua
-- lead_of / outlat, fed by StudioSync_WebUIStatus's "gblock"), and the audio watchdog's decisions (lib/liveaudio.lua watchdog). The deferred
-- Funnel close is in tests/test_0_60_rt_guestnet.lua and test_0_60_rt_audience.lua; the extension's half in tests/webui_test.cpp.
package.path = "lib/?.lua;" .. package.path
local clock, link, playpos, playing = 1000, 1.7e9, 8, 1
local ext, guests_set = {}, {}
local TMP = (os.getenv("TEMP") or "/tmp"):gsub("\\", "/")
local ext_status = { guests = {} }
reaper = setmetatable({
  time_precise = function() return clock end,
  GetOS = function() return "Win64" end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  genGuid = function() return string.format("{%08X-1234-5678-9ABC-%012X}", math.random(0, 0x7fffffff), math.random(0, 0x7fffffff)) end,
  CountTracks = function() return 0 end,
  GetCursorPositionEx = function() return playpos end,
  GetPlayStateEx = function() return playing end,
  GetPlayPositionEx = function() return playpos end,
  Master_GetPlayRate = function() return 1 end,
  GetOutputLatency = function() return 0.0145 end,
  GetAudioDeviceInfo = function(k) if k == "SRATE" then return true, "44100" end; return false, "" end,
  format_timestr_pos = function() return "5.1.00" end,
  StudioSync_DirectNow = function() return link end,
  StudioSync_WebUIGuest = function(gid, code, cs, ss) guests_set[#guests_set + 1] = { gid = gid, code = code }; return 1 end,
  StudioSync_WebUISaveUpload = function() return 0 end,
}, { __index = function() return function() return "" end end })
local band = require("band")
band.log = function() end
package.loaded.groups = { may_manage = function() return true end, role = function() return "owner" end,
  smart_take_names = function() return false end, smart_lane_names = function() return false end }
package.loaded.services = { my_tailscale_name = function() return "james-main.tail99.ts.net." end }
package.loaded.webui = { status = function() return ext_status end, folder = function() return TMP end }
package.loaded.audience = { public_on = function() return nil end, WARNING = "" }
local gw = require("guestweb")
require("phonerec").auto_on = function() return false end

-- ---- the lead, pure ----
local blk = { t = link, pos = 10.040, play = true }
assert(math.abs(gw.lead_of(blk, link, 10, 1)- 0.040) < 1e-6, "the hook's block at 10.040 while REAPER is heard at 10.000: 40 ms ahead")
assert(math.abs(gw.lead_of(blk, link + 0.1, 10.1, 1)- 0.040) < 1e-6, "a reading 0.1 s later: the block carried on, still 40 ms")
assert(math.abs(gw.lead_of({ t = link, pos = 10.080, play = true }, link, 10, 2)- 0.040) < 1e-6, "at rate 2: 80 ms of song is 40 ms of time")
assert(gw.lead_of({ t = link, pos = 10.04, play = false }, link, 10, 1) == nil, "stopped (or the block stopped): no reading")
assert(gw.lead_of(blk, link + 2, 12, 1) == nil, "a block 2 s old: stale")
assert(gw.lead_of({ t = link, pos = 2, play = true }, link, 30, 1) == nil and gw.lead_of({ t = link, pos = 30, play = true }, link, 2, 1) == nil,
  "a seek or a loop between the two: no reading")
assert(gw.lead_of(nil, link, 10, 1) == nil and gw.lead_of({ t = "x", pos = 1, play = true }, link, 10, 1) == nil, "nothing or junk: nil")
assert(gw.outlat({}, 0.0145) == 0.0145 and gw.outlat({ 0.04, 0.041 }, 0.0145) == 0.0145, "under three leads: REAPER's output latency")
assert(gw.outlat({ 0.040, 0.300, 0.041, 0.039, 0.040 }, 0.0145) == 0.040, "the median: one odd reading moves nothing")

-- ---- the guest's topic carries it ----
local cfg, b = { user = "James", root = TMP }, { song = "Song", room = "main" }
local pub = {}
local function publish(topic, t) pub[topic] = t end
gw.action("P", cfg, b, { make = { name = "Bo" } })
local gid = guests_set[1].gid
ext_status = { guests = { [gid] = { redeemed = true, on = true, live = true } } }
clock = clock + 1
gw.tick("P", cfg, b, publish, clock)
assert(pub["guest-" .. gid].outlat == 0.0145, "no block measured yet: GetOutputLatency, as before")
for i = 1, 5 do -- (REAPER plays: each status read, the hook's newest block 40 ms ahead of what's heard)
  clock, link, playpos = clock + gw.STATUS_EVERY, link + gw.STATUS_EVERY, playpos + gw.STATUS_EVERY
  ext_status.gblock = { t = link - 0.003, pos = playpos - 0.003 + 0.040, play = true }
  gw.tick("P", cfg, b, publish, clock)
end
assert(math.abs(pub["guest-" .. gid].outlat - 0.040) < 1e-4, "then the measured 40 ms: " .. tostring(pub["guest-" .. gid].outlat))
playing = 0
for i = 1, 3 do
  clock = clock + gw.STATUS_EVERY
  ext_status.gblock = { t = link, pos = playpos, play = false }
  gw.tick("P", cfg, b, publish, clock)
end
assert(math.abs(pub["guest-" .. gid].outlat - 0.040) < 1e-4, "stopped: the device's lead is kept (a take is placed after the stop)")
-- a take heard at stamp T lands at the block's play position: the readings hold the audible position, the page adds outlat
local phonerec = require("phonerec")
local reads = {}
for k = 0, 20 do phonerec.add_reading(reads, 5000 + k * 0.1, 100 + k * 0.1, 1, true) end -- (heard: song 100 at link 5000)
local T = 5001 -- (the hook processed the block at song 101.040 at link 5001; heard 40 ms later)
local p = phonerec.place(reads, T + 0.040, 0.5)
assert(math.abs(p.at - 101.040) < 1e-6, "placed at the block's own position, not 25 ms early: " .. p.at)

-- ---- the watchdog, pure ----
local la = require("liveaudio")
local W = la.WD
local m, t = {}, 0
local function step(dt, cb, running, busy) t = t + dt; return la.watchdog(m, t, cb, running ~= false, busy) end
assert(step(0, 100) == nil and step(1, 150) == nil and step(1, 200) == nil, "callbacks moving: nothing")
assert(step(1, 200) == nil and step(1, 200) == nil, "still for 2 s: not yet")
assert(step(1.1, 200) == "reset", "still past " .. W.STILL .. " s while REAPER says its audio runs: reset")
assert(step(1, 200) == nil and step(1, 260) == "back", "the callbacks come again after the reset: back")
assert(#m.fails == 0, "a reset that worked isn't a failure")
-- frozen again within the minute: no second reset until GAP
assert(step(W.STILL + 0.5, 260) == nil, "frozen again 4 s later: not within " .. W.GAP .. " s of the last reset")
t = m.last + W.GAP + 0.01
assert(step(0, 260) == "reset", "a minute after the last one: reset again")
assert(step(W.STILL + 0.1, 260) == nil and #m.fails == 1, "still frozen after it: one failure")
t = m.last + W.GAP + 0.01
assert(step(0, 260) == "reset" and step(W.STILL + 0.1, 260) == nil and #m.fails == 2, "a second failed reset")
t = m.last + W.GAP + 0.01
assert(step(0, 260) == "reset" and step(W.STILL + 0.1, 260) == "gave up" and m.gave_up, "the third failure in 10 minutes: it stops trying")
t = t + W.GAP * 3
assert(step(0, 260) == nil, "and stays stopped")
assert(step(1, 300) == "back" and not m.gave_up, "until the callbacks come again: back")
-- never while rendering, with no device, or with REAPER's audio (or live audio) off
local m2 = {}
local function s2(dt, cb, running, busy) t = t + dt; return la.watchdog(m2, t, cb, running, busy) end
assert(s2(0, 5, true, false) == nil and s2(10, 5, true, true) == nil, "rendering (or no device): frozen for 10 s, no reset")
assert(s2(1, 5, true, false) == nil, "the render over: it starts counting again from now")
assert(s2(10, 5, false, false) == nil, "Audio_IsRunning 0: not this watchdog's (live audio opens a closed device once a session)")
assert(s2(10, nil, true, false) == nil, "live audio not running: no callbacks to count")
assert(s2(1, 5, true, false) == nil and s2(W.STILL + 0.1, 5, true, false) == "reset", "running again, then frozen: reset")
-- ---- the watchdog acting (liveaudio.watch, called by liveaudio.tick) ----
local quits, inits, rendering, ident, logged = 0, 0, nil, "Focusrite USB ASIO", {}
band.log = function(s) logged[#logged + 1] = s end
reaper.Audio_Quit = function() quits = quits + 1 end
reaper.Audio_Init = function() inits = inits + 1 end
reaper.Audio_IsRunning = function() return 1 end
reaper.EnumProjects = function(i) if i == 0x40000000 then return rendering end end
reaper.GetAudioDeviceInfo = function(k) if k == "IDENT_OUT" or k == "IDENT_IN" then return ident ~= "", ident end; return false, "" end
local now = 50000
local function tick(cb, dt) now = now + (dt or 0.5); la.watch({ running = cb ~= nil, callbacks = cb }, now) end
tick(10); tick(20); tick(20)
rendering = "P" -- (a render: the callbacks may stand still meanwhile)
for _ = 1, 10 do tick(20) end
assert(quits == 0, "never while REAPER renders")
rendering = nil
ident = "" -- (no audio device)
for _ = 1, 10 do tick(20) end
assert(quits == 0, "never with no audio device")
ident = "Focusrite USB ASIO"
for _ = 1, 8 do tick(20) end
assert(quits == 1 and inits == 1 and logged[#logged]:find("REAPER's audio froze at") and logged[#logged]:find("reset the audio device"),
  "frozen 3 s with a device and no render: Audio_Quit + Audio_Init, said in plain words: " .. tostring(logged[#logged]))
tick(30)
assert(logged[#logged]:find("running again"), "the callbacks back: said")
for _ = 1, 10 do tick(30) end
assert(quits == 1, "frozen again within the minute: no second reset")

-- the Health words: the reset shown on the live audio row
local okh, text = pcall(function() return la.S.wd_said.text end)
assert(okh and text:find("came back"), "Health's note: the freeze and that it came back")

print("ok rt-l7fix: the guest take's lead, the audio watchdog")
