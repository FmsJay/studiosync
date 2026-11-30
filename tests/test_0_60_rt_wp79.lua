-- rt-wp79 (WP7 and WP9 of docs/rt/rt-parity.md, docs/rt/rt-wp79.md). WP7: the Studio tab's Projects leftovers in the web view (New from
-- template, Keep every project, Remove this folder, Delete my local copy, Open a room) each go through the panel's own call (extras.open_template,
-- songsync.set_keep_all, weblobby.remove_folder, lib/localcopy.lua's job), and a page on another device is refused before any of them. WP9: the
-- SonoBus and NINJAM UI is gone from the panel's pages (decision D2), and a band whose settings still name SonoBus loads cleanly. The page itself
-- runs in tests/rt_wp7_browser.mjs. Lua 5.4, from the repo root. GPL-3.0-or-later.
package.path = "lib/?.lua;" .. package.path
local clock, T, ext, pext, logs, files, mbs = 1000, 1800000000, {}, {}, {}, {}, {}
local real_time = os.time
os.time = function(t) if t then return real_time(t) end return T end
local here, mb_answer = 1, 6
reaper = setmetatable({
  time_precise = function() return clock end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetProjExtState = function(p, s, k) return 1, pext[k] or "" end,
  SetProjExtState = function(p, s, k, v) pext[k] = v end,
  EnumProjects = function(i) if i == -1 or i == 0 then return "P1" end end,
  file_exists = function(p) return files[p] ~= nil end,
  RecursiveCreateDirectory = function() return 1 end,
  StudioSync_WebUIPollHere = function() return here end,
  MB = function(q) mbs[#mbs + 1] = q; return mb_answer end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() return "" end end end })
local band = require("band")
band.log = function(t) logs[#logs + 1] = t end
local folder_of = { ["Cross Test"] = "Demos", ["Night Drive"] = "Demos", ["Hidden"] = "Old" } -- (Hidden: a guest doesn't see it)
band.read_json = function(p)
  local song = p:match("^C:/Chilio/([^/]+)/folder%.json$")
  return song and folder_of[song] and { folder = folder_of[song] } or nil
end
band.write_json = function() end
band.song_dir = function(cfg, s) return cfg.root .. "/" .. s end
local folder_files = { "Demos.json", "Empty.json", "Old.json" }
band.files = function(dir) return dir == "C:/Chilio/_band/folders" and folder_files or {} end
local removed = {}
band.remove = function(p) removed[#removed + 1] = p; return true end
band.bands = function() return { { root = "C:/Chilio", name = "Chilio", id = "chilio-1" } } end
band.info = function() return { name = "Chilio", id = "chilio-1" } end
band.songs = function(cfg) return cfg.user == "" and { "Cross Test", "Night Drive", "Hidden" } or { "Cross Test", "Night Drive", "Solo" } end
local calls = {}
local function spy(name, ret, ret2) return function(...) calls[#calls + 1] = { name, ... }; return ret, ret2 end end
local function called(name) for _, c in ipairs(calls) do if c[1] == name then return c end end end
local function reset() for i = #calls, 1, -1 do calls[i] = nil end; for i = #logs, 1, -1 do logs[i] = nil end; for i = #mbs, 1, -1 do mbs[i] = nil end; removed = {} end

package.loaded.groups = { role = function() return "owner" end, may_manage = function() return true end, is_old = function() return false end,
  closed_ok = function() return false end, old = function() return {} end }
package.loaded.extras = { templates = function(cfg) return cfg.root == "C:/Chilio" and { "Band setup", "Drums only" } or {} end,
  open_template = function(cfg, name) calls[#calls + 1] = { "extras.open_template", cfg.root, name }; return true end, STAGES = {} }
package.loaded.services = { my_device_id = function() return nil end }
package.loaded.drive = nil
-- the real songsync, its ignore file written by a spy (no disk)
local ss = require("songsync")
ss.apply = spy("songsync.apply", true)
ext["BandSync/projects here"] = "Cross Test|Night Drive"
ext["BandSync/projects here checked"] = "2"
-- localcopy: a stand-in job that asks once, then finishes (the real one's steps: tests/reaper and test_0_58_*)
local job_plan
package.loaded.localcopy = { job = nil,
  start = function(root, user, songs)
    calls[#calls + 1] = { "localcopy.start", root, user, table.concat(songs, "|") }
    if songs[1] == "Night Drive" and #songs == 1 then return nil, "'Night Drive' is open in a tab here: close its tab first." end
    package.loaded.localcopy.job = { songs = songs, words = "Getting ready", done = {}, skipped = {}, n = 0 }
    return true
  end,
  tick = function()
    local j = package.loaded.localcopy.job
    j.n = j.n + 1
    if j.n == 1 then j.words = "Looking at '" .. j.songs[1] .. "'"
    elseif j.n == 2 then j.ask = "Delete this computer's copy of '" .. j.songs[1] .. "'?\n\n... with its project folder (C:/Users/james/Documents/REAPER Media/Cross Test)"
    elseif j.n >= 3 then j.finished = true end
  end,
  answer = function(yes)
    local j = package.loaded.localcopy.job
    calls[#calls + 1] = { "localcopy.answer", yes }
    j.ask = nil
    if yes then j.done[#j.done + 1] = j.songs[1] else j.skipped[#j.skipped + 1] = j.songs[1] .. " (you kept it)" end
  end,
  cancel = function() calls[#calls + 1] = { "localcopy.cancel" }; package.loaded.localcopy.job = nil end }
local copy = package.loaded.localcopy
local weblobby = require("weblobby")
ext["BandSync/user"], ext["BandSync/sync_root"] = "James", "C:/Chilio"
local cfg = { root = "C:/Chilio", user = "James" }
local function act(x) return weblobby.action(cfg, x) end

-- ---- from another device: every WP7 action refused before any call ---------------------------------------------------------------------------
here = 0
for _, x in ipairs({ { template = "Band setup" }, { keep_all = true }, { keep_all = false }, { rmfolder = "Empty", sure = true },
    { local_delete = { song = "Cross Test" } }, { local_delete = { folder = "Demos" } }, { local_stop = true } }) do
  reset()
  local said = act(x)
  local k = next(x)
  assert(said and said:find("on the computer itself", 1, true), "remote " .. tostring(k) .. ": refused (" .. tostring(said) .. ")")
  assert(#calls == 0 and #removed == 0 and copy.job == nil and ext["BandSync/projects keep all"] == nil, "remote " .. tostring(k) .. ": nothing called or changed")
end
here = 1

-- ---- New from template --------------------------------------------------------------------------------------------------------------------------
reset()
assert(act({ template = "Drums only" }):find("a new tab from the template Drums only", 1, true) and called("extras.open_template")[3] == "Drums only", "a template opens through extras.open_template")
reset()
assert(act({ template = "../../evil" }):find("doesn't have", 1, true) and not called("extras.open_template"), "only one the studio lists")

-- ---- Keep every project --------------------------------------------------------------------------------------------------------------------------
reset()
assert(act({ keep_all = true }):find("every project comes", 1, true) and ext["BandSync/projects keep all"] == "1" and called("songsync.apply"), "on: the setting and the ignore file")
assert(weblobby.build(cfg, T).keep_all == true, "the lobby says it's on")
reset()
assert(act({ keep_all = false }):find("once you open it", 1, true) and ext["BandSync/projects keep all"] == "" and called("songsync.apply"), "off again")
assert(weblobby.build(cfg, T).keep_all == nil, "and off in the lobby")
reset()
assert(ss.set_keep_all(cfg, true) == true and ext["BandSync/projects keep all"] == "1", "songsync.set_keep_all: the panel's box calls it too")
ss.set_keep_all(cfg, false)

-- ---- Remove this folder --------------------------------------------------------------------------------------------------------------------------
reset()
assert(act({ rmfolder = "Empty" }):find("wasn't sure", 1, true) and #removed == 0, "not sure: nothing removed")
reset()
assert(act({ rmfolder = "Empty", sure = true }) == "removed the folder Empty" and removed[1] == "C:/Chilio/_band/folders/Empty.json", "an empty folder's file goes, as the panel's band.remove")
reset()
assert(act({ rmfolder = "Demos", sure = true }):find("move its projects out first", 1, true) and #removed == 0, "a folder with projects stays")
reset()
assert(act({ rmfolder = "Old", sure = true }):find("move its projects out first", 1, true) and #removed == 0, "one with a project a guest doesn't see stays too")
for _, bad in ipairs({ "Nope", "../_band/band", "Empty.json", 5 }) do
  reset()
  assert(not act({ rmfolder = bad, sure = true }):find("^removed") and #removed == 0, "only a folder _band/folders lists: " .. tostring(bad))
end

-- ---- Delete my local copy -------------------------------------------------------------------------------------------------------------------------
reset()
assert(act({ local_delete = { song = "Nope" } }):find("doesn't have", 1, true) and not called("localcopy.start"), "a project the studio doesn't have")
reset()
assert(act({ local_delete = { song = "Solo" } }):find("only Solo's listing", 1, true) and not called("localcopy.start"), "only its listing here: nothing to delete")
reset()
assert(act({ local_delete = { song = "Night Drive" } }):find("close its tab first", 1, true) and copy.job == nil, "localcopy.start's refusal is said")
reset()
assert(act({ local_delete = {} }):find("didn't say", 1, true), "nothing named")
reset()
assert(act({ local_delete = { song = "Cross Test" } }):find("REAPER asks first", 1, true) and called("localcopy.start")[4] == "Cross Test" and copy.job, "a project: localcopy.start")
assert(weblobby.build(cfg, T).copy.words == "Getting ready", "the lobby shows it running")
reset()
assert(act({ local_delete = { folder = "Demos" } }):find("running already", 1, true) and not called("localcopy.start"), "one at a time")
-- the job's slices: words, then its question in REAPER's own box (it names local folders: never on the topic), then the result said
assert(weblobby.copy_step() == true and weblobby.build(cfg, T).copy.words == "Looking at 'Cross Test'", "a slice: new words")
weblobby.copy_step()
assert(#mbs == 1 and mbs[1]:find("Delete this computer's copy", 1, true) and called("localcopy.answer")[2] == true, "its question in REAPER's box, answered Yes")
local m = weblobby.build(cfg, T)
assert(not band.json_encode(m):find("REAPER Media", 1, true), "the question's local folder never reaches the lobby topic")
assert(weblobby.copy_step() == true and copy.job == nil and called("localcopy.cancel"), "finished: the job goes")
m = weblobby.build(cfg, T)
assert(m.copy == nil and m.said and m.said.ok and m.said.text:find("Deleted this computer's copy of Cross Test", 1, true), "and its result is said")
assert(weblobby.copy_step() == false, "nothing running: nothing to do")
-- a folder: what's in it and here in full; No keeps it
reset()
mb_answer = 7
assert(act({ local_delete = { folder = "Demos" } }) and called("localcopy.start")[4] == "Cross Test|Night Drive", "a folder: its projects here in full")
weblobby.copy_step(); weblobby.copy_step(); weblobby.copy_step()
assert(called("localcopy.answer")[2] == false and weblobby.build(cfg, T).said.text:find("Left as it was: Cross Test (you kept it)", 1, true), "No: kept, and said")
reset()
assert(act({ local_delete = { folder = "Empty" } }):find("nothing in that folder", 1, true) and not called("localcopy.start"), "a folder with nothing here in full")
-- Stop
reset()
act({ local_delete = { song = "Cross Test" } })
assert(act({ local_stop = true }):find("stopped", 1, true) and copy.job == nil, "Stop cancels the job")
assert(weblobby.copy_step() == true and weblobby.build(cfg, T).copy == nil, "and the page's line goes")
assert(act({ local_stop = true }):find("no delete is running", 1, true), "nothing to stop")
-- a job the panel started isn't the page's: not stepped, not stopped
reset()
copy.job = { songs = { "X" }, n = 0, done = {}, skipped = {} }
assert(weblobby.copy_step() == false and copy.job.n == 0, "the panel's own job: left to the panel")
assert(act({ local_stop = true }):find("no delete is running", 1, true) and copy.job, "and not stopped from the page")
copy.job = nil
mb_answer = 6

-- ---- the lobby: the studio's templates, this computer's only ------------------------------------------------------------------------------------
m = weblobby.build(cfg, T)
assert(m.templates and m.templates[1] == "Band setup" and m.templates[2] == "Drums only", "the lobby lists the templates")

-- ---- the panel and the server call the same model functions ---------------------------------------------------------------------------------------
local function src(p) local f = assert(io.open(p, "rb")); local s = f:read("a"); f:close(); return s end
local pg = src("lib/page_groups.lua")
assert(pg:find("if ch then ss.set_keep_all(cfg, v) end", 1, true), "the panel's Keep every project calls songsync.set_keep_all")
assert(pg:find('require("weblobby").remove_folder(cfg, f)', 1, true), "the panel's Remove this folder calls weblobby.remove_folder")
local wh = src("lib/webhome.lua")
assert(wh:find('if require("weblobby").copy_step() then S.at = -math.huge end', 1, true), "the page's delete is stepped each tick while a page looks")
assert(wh:find('full = require("songsync").is_here(cfg, song) or nil', 1, true), "each project says whether it's here in full")
local hj = src("lib/webui/home.js")
for _, k in ipairs({ "template: t", "keep_all: keepC.checked", "rmfolder: key, sure: true", "local_delete: x", "local_stop: true", "open(p.name, r, rb)" }) do
  assert(hj:find(k, 1, true), "home.js sends " .. k)
end

-- ---- Open's note reaches the page from whichever script answers it next (wc7 c2 on 0.66.10: the opened tab's own Live sync took over) ----
do
  local webhome = require("webhome")
  ext["BandSync/web opened"] = band.json_encode({ song = "Cross Test", room = "alt", said = "opening it", at = T - 5 })
  local o = webhome.opened()
  assert(o and o.song == "Cross Test" and o.room == "alt" and o.said == "opening it", "another script's Open: read from ExtState")
  ext["BandSync/web opened"] = band.json_encode({ song = "Cross Test", at = T - 61 })
  assert(webhome.opened() == nil, "gone after a minute")
  ext["BandSync/web opened"] = "{not json"
  assert(webhome.opened() == nil, "garbage: nothing")
  ext["BandSync/web opened"] = nil
  local whs = src("lib/webhome.lua")
  assert(whs:find("opened = webhome.opened(),", 1, true) and select(2, whs:gsub("set_opened%(", "")) == 3 and not whs:find("S.opened", 1, true),
    "Open writes the note to ExtState, and Home builds it from there")
end

-- ---- WP9: the SonoBus and NINJAM UI is gone, and old settings still load -------------------------------------------------------------------------
local pp_src, ph_src, panel = src("lib/page_play.lua"), src("lib/page_hear.lua"), src("StudioSync - Panel.lua")
for _, gone in ipairs({ "section_live", "LIVE_MODES", "Copy join link", "Host it here", "Stop server", "Send my audio", "NINJAM click on/off" }) do
  assert(not pp_src:find(gone, 1, true), "page_play: no " .. gone)
end
for _, gone in ipairs({ "function page.realtime", "function page.person", "SonoBus Guest", "Measure their delay", "Line up their takes", "Use a file they recorded" }) do
  assert(not ph_src:find(gone, 1, true), "page_hear: no " .. gone)
end
for _, gone in ipairs({ "studio_private_audio", "settings_buffer", "Invite a SonoBus guest", "section_live", 'require("page_hear").person', 'require("page_hear").realtime' }) do
  assert(not panel:find(gone, 1, true), "the panel: no " .. gone)
end
assert(not src("lib/groups.lua"):find("set_sonobus_server", 1, true) and not src("lib/live.lua"):find("function live.toggle_click", 1, true)
  and not src("lib/services.lua"):find("function services.stop_ninjam", 1, true) and not src("lib/guest.lua"):find("function guest.line_up", 1, true),
  "what only those controls reached is gone")
-- kept: what live audio, Time-sync's connect and the radial menu still use
package.loaded.page_play, package.loaded.page_hear = nil, nil
package.loaded.live = { ninjam_master = function() return true end, fx = function() return nil end }
local pp = require("page_play")
assert(type(pp.connect) == "function" and type(pp.time_sync) == "function" and type(pp.bars_behind) == "function" and type(pp.section_together) == "function"
  and type(pp.reset_server) == "function" and pp.section_live == nil, "page_play keeps Follow and Time-sync's connect")
pp.init({ proj = function() return "P1" end, same_room_on = function() return false end, set_same_room = function() end })
for _, v in ipairs({ "listen", "jam", "sonobus", "SonoBus" }) do -- (the old mode radio's values, or anything else left in live_mode)
  pext.live_mode = v
  local ok, on = pcall(pp.time_sync_on)
  assert(ok and not on, "live_mode " .. v .. ": not Time-sync, no error")
end
pext.live_mode = "synced"
assert(pp.time_sync_on(), "Time-sync still reads as on")
local ph = require("page_hear")
assert(ph.realtime == nil and ph.person == nil and type(ph.set_their_time) == "function" and type(ph.their_time_on) == "function" and type(ph.produce) == "function",
  "page_hear keeps My time / Their time and Produce")
-- a band.json still naming SonoBus: its private server (a leftover or a bad value) is read without error, the secret live audio needs kept
package.loaded.groups = nil
local groups = require("groups")
groups.trusted = function() return { sonobus_server = "sonobus", sonobus = "s3cret" } end
assert(groups.sonobus_server("C:/Chilio") == nil, "a leftover 'sonobus' value: ignored")
groups.trusted = function() return { sonobus_server = "james-main.tail1.ts.net:10999" } end
assert(groups.sonobus_server("C:/Chilio") == "james-main.tail1.ts.net", "a real one is still read (SonoBus left on until it's turned off)")
assert(type(groups.sonobus_secret) == "function", "the studio's SonoBus secret stays: live audio's password comes from it")
-- the Play/Jam setting and SonoBus's buffer settings left in ExtState: harmless
ext["BandSync/rt buffer"], ext["BandSync/rt quality"], ext["BandSync/show play"] = "sonobus", "sonobus", "1"
assert(pcall(weblobby.build, cfg, T), "the lobby builds with SonoBus's leftovers in ExtState")
assert(require("sonobus").use_buffer, "lib/sonobus.lua stays: setup.sonobus still uses it")

print("ok: rt-wp79 (WP7 Projects leftovers through the panel's calls, remote refused; WP9 SonoBus/NINJAM UI gone, old settings load)")
