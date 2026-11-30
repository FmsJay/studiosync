-- rt-linuxstart (docs/rt/rt-linuxstart.md): REAPER on Linux sat at "(loading)" for good when Autostart reopened a band song with a plug-in or
-- file the computer lacks: the Project Load Warning came up inside Autostart's own pass, where no script runs, and Linux had nothing to answer
-- it (Windows has the helper, a Mac the -ignoreerrors hand-over). Now lib/startup.lua has the extension answer the load boxes
-- (StudioSync_AnswerLoadBoxes, Linux only) while it opens a band song, and only then: never around a project of your own, never left on.
-- 0.67.2's live run found the same box outside the start (LV.open_song's Open session): every open of a band song StudioSync makes is
-- answered now (startup.answered: open_quietly, History's Open this point, the studio's template; the live harness too).
package.path = "lib/?.lua;" .. package.path
local band = require("band")
local plan
local tabs, front = { { p = { 1 }, fn = "" } }, 1
local answering, calls, opened = false, {}, {}
band.read_json = function(p) return p:find("reopen.json", 1, true) and plan or nil end
band.write_atomic, band.read, band.log, band.write_json = function() end, function() return nil end, function() end, function() end
band.binding = function() return nil end
local have_answer = true
local function answer(on) calls[#calls + 1] = on; answering = on == 1; return answering and 1 or 0 end
reaper = setmetatable({
  SNM_GetIntConfigVar = function() return 1 end, SNM_SetIntConfigVar = function() end, BR_Win32_WritePrivateProfileString = function() end,
  get_ini_file = function() return "x.ini" end, GetResourcePath = function() return "/home/s/REAPER" end, GetExtState = function() return "" end,
  GetOS = function() return "Other" end, GetExePath = function() return "/home/s/REAPER" end, file_exists = function() return true end,
  EnumProjects = function(i) local t = tabs[i == -1 and front or i + 1]; if t then return t.p, t.fn end end,
  CountTracks = function() return 0 end,
  Main_OnCommand = function(id) if id == 40859 then tabs[#tabs + 1] = { p = { #tabs + 1 }, fn = "" }; front = #tabs end end,
  -- (the box REAPER shows for a song with a missing plug-in: it ends only when something answers it; here, while answering is on)
  Main_openProject = function(path)
    opened[#opened + 1] = { path = path, answered = answering }
    if path:find("Missing", 1, true) and not answering then error("REAPER held at (loading): nobody answered the Project Load Warning") end
    tabs[front].fn = path
  end,
  SelectProjectInstance = function() end, time_precise = function() return 0 end,
  defer = function(fn) fn() end,
}, { __index = function(_, k) if k == "StudioSync_AnswerLoadBoxes" then return have_answer and answer or nil end; return function() end end })
local startup = require("startup")

-- REAPER's start on Linux: a band song with a plug-in this computer lacks, then a project of your own
plan = { loadlastproj = 1, tabs = { { path = "/s/Missing.rpp", band = true, front = true }, { path = "/home/s/Mine.rpp" } } }
startup.on_start()
assert(#opened == 2 and opened[1].path == "/s/Missing.rpp" and opened[1].answered, "the band song opens with its boxes answered (REAPER not held)")
assert(opened[2].path == "/home/s/Mine.rpp" and not opened[2].answered, "a project of your own: its boxes are yours, as always")
assert(#calls == 2 and calls[1] == 1 and calls[2] == 0 and not answering, "answering on around the band song only, and off after it")

-- a failed open still turns answering off
calls, answering = {}, false
local real = reaper.Main_openProject
rawset(reaper, "Main_openProject", function() error("boom") end)
assert(not pcall(startup.open_tab, { path = "/s/X.rpp", band = true }) and calls[2] == 0 and not answering, "an error in the open: answering off, the error goes on")
rawset(reaper, "Main_openProject", nil)
reaper.Main_openProject = real

-- an extension without it (Windows, a Mac, an older Linux one): opened as before, nothing called
have_answer, calls, opened = false, {}, {}
startup.open_tab({ path = "/s/Song.rpp", band = true })
assert(#opened == 1 and #calls == 0, "no StudioSync_AnswerLoadBoxes: the plain open")

-- an open while REAPER runs (Open session, the web page's Open, a room, a join: startup.open_quietly) on Linux: answered, then off
-- (0.67.2's live run: LV.open_song's Open session held LinuxBox at the box till someone clicked OK)
have_answer, calls, opened = true, {}, {}
local got = startup.open_quietly(function() reaper.Main_openProject("/s/Missing.rpp"); return "tab" end)
assert(got == "tab" and #opened == 1 and opened[1].answered and calls[1] == 1 and calls[2] == 0 and not answering, "open_quietly answers the band song's box, then stops")
calls = {}
assert(not pcall(startup.open_quietly, function() error("boom") end) and calls[2] == 0 and not answering, "an error inside: answering off")

-- the wiring: both ordinary opens in hand_over_tabs go through open_tab; the extension registers it on Linux only
local function read(p) local f = assert(io.open(p, "rb")); local s = f:read("a"); f:close(); return (s:gsub("\r\n", "\n")) end
-- every Main_openProject StudioSync makes is answered (answered, open_tab, open_quietly), but for the few that aren't a band song's
local plain = { -- file -> how many plain opens it keeps, and why
  ["lib/startup.lua"] = 2, -- (open_tab's for a project of yours; the Windows start, where the helper answers)
  ["lib/webrestore.lua"] = 1, -- (the copy from before StudioSync: your own project)
}
local files = { "StudioSync - Open session.lua" }
for _, f in ipairs({ "startup", "histhear", "extras", "rooms", "webrestore", "webhome", "weblobby", "joins", "invite", "export", "calibrate", "sync" }) do files[#files + 1] = "lib/" .. f .. ".lua" end
for _, f in ipairs(files) do
  local n = 0
  for line in read(f):gmatch("[^\n]+") do
    if line:find("Main_openProject", 1, true) and not line:match("^%s*%-%-") and not line:find("answered(", 1, true) and not line:find("open_quietly(", 1, true) then n = n + 1 end
  end
  assert(n == (plain[f] or 0), f .. ": " .. n .. " plain Main_openProject (want " .. (plain[f] or 0) .. ")")
end
local lv = read("tools/live/lua/live.lua")
assert(lv:find('LV.answered(LV.run_script, "StudioSync - Open session.lua")', 1, true) and lv:find('LV.answered(reaper.Main_openProject, "noprompt:" .. file)', 1, true),
  "the live harness answers too: LV.open_song and LV.load_into")
local src = read("lib/startup.lua")
local hot = src:match("local function hand_over_tabs.-\nend\n")
assert(hot and not hot:find("Main_openProject", 1, true) and select(2, hot:gsub("startup%.open_tab%(t%)", "")) == 2, "hand_over_tabs opens only through open_tab")
local dock = read("extension/webui_dock.cpp")
local reg = dock:match('#if !defined%(_WIN32%) && !defined%(__APPLE__%)\n  rec%->Register%("API_StudioSync_AnswerLoadBoxes"')
assert(reg, "StudioSync_AnswerLoadBoxes is registered on Linux only")
print("ok")
