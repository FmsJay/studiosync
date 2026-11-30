-- rt-tidy (docs/rt/rt-tidy.md): page_plugins.used leaves out this computer's own FX (band_local_fx "<id>for=...") but not a song plug-in
-- that is only named there as a translation's target ("for=<id>;"), as rt-livechk's FX GUID sweep found. No REAPER: a stand-in. Lupa, repo root.
package.path = "lib/?.lua;" .. package.path
local MASTER = { name = "MASTER", ext = {}, fx = {} }
local KEYS = { name = "Keys", ext = {}, fx = {
  { name = "VST3: Serum (Xfer Records)", guid = "{SERUM}" },           -- the song's plug-in, missing here
  { name = "VSTi: Surge XT (Surge Synth Team)", guid = "{SURGE}" },    -- this computer's stand-in for it
  { name = "JS: StudioSync drum map 1", guid = "{DRUM}" },             -- this computer's drum map
  { name = "VST3: ReaEQ (Cockos)", guid = "{EQ}" },                    -- the song's, untouched
} }
KEYS.ext.band_local_fx = "{SURGE}for={SERUM};{DRUM}for=drummap;"
local TR = { KEYS }
reaper = setmetatable({
  GetMasterTrack = function() return MASTER end,
  CountTracks = function() return #TR end,
  GetTrack = function(_, i) return TR[i + 1] end,
  GetTrackName = function(tr) return true, tr.name end,
  TrackFX_GetCount = function(tr) return #tr.fx end,
  TrackFX_GetNamedConfigParm = function(tr, i) return true, tr.fx[i + 1].name end,
  TrackFX_GetFXName = function(tr, i) return true, tr.fx[i + 1].name end,
  TrackFX_GetFXGUID = function(tr, i) return tr.fx[i + 1].guid end,
  GetSetMediaTrackInfo_String = function(tr, key) return true, tr.ext[key:gsub("^P_EXT:", "")] or "" end,
}, { __index = function() return function() end end })
package.loaded.mirror = { live_fx = function() return {} end }

local used = require("page_plugins").used(0)
local keys = {}
for _, u in ipairs(used) do keys[#keys + 1] = u.key end
local list = table.concat(keys, ", ")
assert(list:find("serum (xfer records)", 1, true), "a translated plug-in stays in the used list: " .. list)
assert(list:find("reaeq (cockos)", 1, true), "an untouched plug-in is listed: " .. list)
assert(not list:find("surge", 1, true), "the stand-in itself is this computer's own: " .. list)
assert(not list:find("drum map", 1, true), "the drum map is this computer's own: " .. list)
assert(#used == 2, "two song plug-ins: " .. list)

-- ---- The Mac's reopen (docs/rt/rt-linuxstart.md "Windows and Mac"): a band tab REAPER doesn't take is handed over again with
-- -ignoreerrors, never opened plainly (its load box would wait on a Mac nobody is at, and StudioSync_AnswerLoadBoxes is Linux only).
local band = require("band")
local plan, logs, execs, opened, clock = nil, {}, {}, {}, 0
local tabs, front = { { fn = "" } }, 1
local arrive_on = nil -- which hand-over REAPER takes (nil: none)
band.read_json = function(p) return p:find("reopen.json", 1, true) and plan or nil end
band.write_atomic, band.read, band.write_json = function() end, function() return nil end, function() end
band.log = function(s) logs[#logs + 1] = s end
band.binding = function() return nil end
reaper = setmetatable({
  SNM_GetIntConfigVar = function() return 1 end, SNM_SetIntConfigVar = function() end, BR_Win32_WritePrivateProfileString = function() end,
  GetOS = function() return "macOS-arm64" end, GetResourcePath = function() return "/Users/s/REAPER" end, GetExePath = function() return "/Applications" end, file_exists = function() return true end,
  EnumProjects = function(i) local t = tabs[i == -1 and front or i + 1]; if t then return t, t.fn end end,
  CountTracks = function() return 0 end,
  Main_OnCommand = function(id) if id == 40859 then tabs[#tabs + 1] = { fn = "" }; front = #tabs end end,
  Main_openProject = function(path) opened[#opened + 1] = path; tabs[front].fn = path end,
  ExecProcess = function(cmd)
    execs[#execs + 1] = cmd
    if #execs == arrive_on then tabs[front].fn = cmd:match('"([^"]+%.rpp)"$') end
  end,
  time_precise = function() return clock end,
  defer = function(fn) clock = clock + 5; fn() end,
}, { __index = function() return function() end end })
package.loaded.startup = nil
local startup = require("startup")
local function run(arrive)
  tabs, front, execs, opened, logs, arrive_on = { { fn = "" } }, 1, {}, {}, {}, arrive
  plan = { tabs = { { path = "/s/Missing.rpp", band = true, front = true }, { path = "/Users/s/Mine.rpp" } } }
  startup.on_start()
end

run(nil) -- REAPER never takes it
assert(#execs == startup.HAND_OVER_TRIES and execs[1]:find("-nonewinst -ignoreerrors", 1, true), "handed over again: " .. #execs)
assert(#opened == 1 and opened[1] == "/Users/s/Mine.rpp", "the band song is never opened plainly; your own project opens as always")
assert(#tabs == 1, "the empty tab left by the band song is used for the next one, not a second empty tab")
assert(table.concat(logs, "\n"):find("left closed", 1, true), "the log says the song was left closed")

run(2) -- the second hand-over arrives
assert(#execs == 2 and #opened == 1 and opened[1] == "/Users/s/Mine.rpp" and tabs[1].fn == "/s/Missing.rpp" and #tabs == 2, "the retry opens it quietly")

run(1) -- the first arrives: one hand-over, as before
assert(#execs == 1 and tabs[1].fn == "/s/Missing.rpp", "one hand-over when REAPER takes it")
print("ok rt-tidy: page_plugins.used keeps translated plug-ins; the Mac's reopen never opens a band song plainly")
