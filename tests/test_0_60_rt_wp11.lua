-- rt-wp11 (docs/rt/rt-wp11.md, WP11 of docs/rt/rt-parity.md): the panel and ReaImGui are gone. Lua 5.4, from the repo root. Each part fails
-- without its piece:
--  1. The old panel's script is a stub: a key or toolbar bound to "StudioSync - Panel" opens StudioSync's window (Session in a studio
--     project, else Studio), or says what's wrong with the extension; no ReaImGui, no panel ExtState.
--  2. Draw starts from the web Chat page (the panel's Draw button went): this computer's page only; Stop clears "draw on".
--  3. Share an unprepared project: Health > Prepare this project in StudioSync's window (the Prepare session script went); a scan with
--     nothing to do, or Continue, marks it prepared so Share goes on.
--  4. The deleted files stay deleted.
--  5. No ReaImGui anywhere StudioSync ships; the installers don't put it in.
--  6. SonoBus and NINJAM are gone (part 3, James's Q1): their modules, Time-sync and the producer's seat; groups.sonobus_secret stays (the
--     studio's own live audio, the direct link and the connection without Tailscale derive from it); a band's old settings load without error.
package.path = "lib/?.lua;" .. package.path
local clock, ext, msgs, logged, docks, started = 1000, {}, {}, {}, {}, {}
local here, have_dock, front_bound = 1, true, true
local S = "BandSync"
reaper = setmetatable({
  time_precise = function() return clock end,
  GetOS = function() return "Win64" end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  MB = function(t) msgs[#msgs + 1] = t; return 1 end,
  EnumProjects = function() return "P1", "C:/s/P1.rpp" end,
  AddRemoveReaScript = function(_, _, path) started[#started + 1] = path; return 4242 end,
  GetToggleCommandState = function() return 0 end,
  Main_OnCommand = function() end,
  RecursiveCreateDirectory = function() return 1 end,
}, { __index = function(_, k)
  if k == "StudioSync_WebUIDock" then return have_dock and function(m) docks[#docks + 1] = m; return 1 end or nil end
  if k == "StudioSync_WebUIStart" then return have_dock and function() return 1 end or nil end
  if k == "StudioSync_WebUIPollHere" then return function() return here end end
  if tostring(k):find("^StudioSync_") or tostring(k):find("ImGui") then return nil end
  return function() return "" end
end })
local band = require("band")
band.log = function(t) logged[#logged + 1] = t end
band.settings = function() return { root = "C:/s", user = "James" } end
band.binding = function() return front_bound and { song = "Song", room = "main" } or nil end
package.loaded.webui = { start = function() return true end, status = function() return {} end }
package.loaded.fromfolder = { handoff = function() return false end }
local function read(p) local f = io.open(p, "rb"); if not f then return nil end; local s = f:read("a"); f:close(); return s end
local function nav() return band.json_decode(ext[S .. "/web nav"] or "null") end

-- ---- 1. the Panel stub ---------------------------------------------------------------------------------------------------------------------
dofile("./StudioSync - Panel.lua")
assert(#docks == 1 and docks[1] == 1 and nav().page == "session" and nav().wake, "a studio project in front: the web view on Session")
front_bound, docks = false, {}
dofile("./StudioSync - Panel.lua")
assert(#docks == 1 and nav().page == "studio", "no studio project: Studio")
have_dock, docks = false, {}
dofile("./StudioSync - Panel.lua")
assert(#docks == 0 and msgs[1] and msgs[1]:find("didn't load", 1, true), "no extension: what to do, in a box: " .. tostring(msgs[1]))
have_dock, msgs, front_bound = true, {}, true
local stub = read("StudioSync - Panel.lua")
assert(#stub < 1500 and not stub:find("ImGui", 1, true) and not stub:find("panel alive", 1, true) and not stub:find("panel do", 1, true), "a stub: no ImGui, no panel ExtState")
assert(not band.SHOWN.Panel and band.shown_action("Panel", false, true), "listed only where a key, toolbar or menu still runs it")

-- ---- 2. Draw from the web Chat page --------------------------------------------------------------------------------------------------------
local chat = require("page_chat")
started = {}
here = 0
assert(chat.web_action(band.settings(), band.binding(), { draw = true }):find("refused", 1, true) and ext[S .. "/draw on"] == nil and #started == 0,
  "another device's page: refused, nothing started")
here = 1
ext[S .. "/draw hidden"] = "1"
assert(chat.web_action(band.settings(), band.binding(), { draw = true }) == nil, "this computer's page: done")
assert(ext[S .. "/draw on"] == "1" and ext[S .. "/draw hidden"] == nil and started[1]:find("StudioSync %- Draw%.lua$"), "drawing on, shown, the overlay started")
assert(chat.web_action(band.settings(), band.binding(), { draw = false }) == nil and ext[S .. "/draw on"] == nil, "Stop: drawing off")
local cj = read("lib/webui/chat.js")
assert(cj:find("ssTabs.act('chat', { draw: true })", 1, true) and cj:find("drawB.hidden = !ONPC", 1, true), "chat.js: Draw in REAPER, on this computer only")

-- ---- 3. Share an unprepared project, and Prepare marks it --------------------------------------------------------------------------------
local pub = read("StudioSync - Publish session.lua")
assert(pub:find('require("webenv").open(cfg, "health", "prepare")', 1, true) and not pub:find("Prepare session.lua", 1, true), "Share opens Health > Prepare this project")
local ws = require("websettings")
local rows = { { key = "lanes", todo = true }, { key = "names" } }
package.loaded.prep = { scan = function() return rows end, apply = function() return { "done it" } end }
local said = function(t) return t end
ws.prep({ proj = "P1", cfg = band.settings(), b = { song = nil } }, "scan", said)
assert(ext[S .. "/prepared P1"] == nil, "something to do: not prepared yet")
ws.prep({ proj = "P1", cfg = band.settings(), b = { song = nil } }, { apply = { "lanes" } }, said)
assert(ext[S .. "/prepared P1"] == "1", "Continue done: prepared, so Share goes on")
ext[S .. "/prepared P1"] = nil
rows = { { key = "names" } }
ws.prep({ proj = "P1", cfg = band.settings(), b = { song = nil } }, "scan", said)
assert(ext[S .. "/prepared P1"] == "1", "nothing to do: prepared")

-- ---- 4. what went, and what lives on ---------------------------------------------------------------------------------------------------------
for _, f in ipairs({ "lib/page_groups.lua", "lib/page_rooms.lua", "lib/page_play.lua", "lib/page_hear.lua", "StudioSync - Prepare session.lua" }) do
  assert(not read(f), f .. " is gone")
end
assert(not read("lib/timesync.lua") and not read("lib/paneldo.lua"):find("panel_show", 1, true), "Time-sync went too (part 3); no panel fallback")
assert(not band.panel_show, "band.panel_show is gone")

-- ---- 5. no ReaImGui (every shipped file is gated by tools/compile_check.py; these are the ones that drew with it) ----------------------------
assert(not band.imgui, "band.imgui is gone")
for _, f in ipairs({ "StudioSync - Panel.lua", "StudioSync - Draw.lua", "StudioSync - Radial menu.lua", "StudioSync - Autostart.lua", "StudioSync - Live sync.lua",
    "lib/ablink.lua", "lib/ai.lua", "lib/band.lua", "lib/calibrate.lua", "lib/callapps.lua", "lib/chooser.lua", "lib/claimask.lua", "lib/cloudmodes.lua",
    "lib/colours.lua", "lib/compat.lua", "lib/content.lua", "lib/controllers.lua", "lib/direct.lua", "lib/double.lua", "lib/extras.lua", "lib/feedback.lua",
    "lib/fxpick.lua", "lib/grants.lua", "lib/hoptry.lua", "lib/hub.lua", "lib/invite.lua", "lib/jam.lua", "lib/joins.lua", "lib/leave.lua",
    "lib/liveaudio.lua", "lib/livex.lua", "lib/midiview.lua", "lib/nat.lua", "lib/pack.lua", "lib/page_chat.lua", "lib/page_health.lua",
    "lib/page_plugins.lua", "lib/page_restore.lua", "lib/people.lua", "lib/prints.lua", "lib/recap.lua", "lib/review.lua", "lib/services.lua",
    "lib/sharedprefs.lua", "lib/streams.lua", "lib/suggest.lua", "lib/tools.lua", "lib/webcall.lua", "installer/studiosync_setup.lua" }) do
  local s = assert(read(f), f)
  assert(not s:find("ImGui_", 1, true) and not s:find("ImGui.", 1, true) and not s:find("band.imgui", 1, true) and not s:find('require "imgui"', 1, true), f .. " still uses ReaImGui")
end
for _, f in ipairs({ "lib/theme.lua", "lib/callwin.lua", "lib/smooth.lua" }) do assert(not read(f), f .. " (panel-only) is gone") end
local cc = read("tools/compile_check.py")
assert(cc:find("ImGui_|require", 1, true), "tools/compile_check.py gates every shipped .lua on ReaImGui")
for _, f in ipairs({ "installer/install_windows.ps1", "installer/install_mac.sh", "installer/install_linux.sh" }) do
  local s = read(f)
  assert(not s:find("reaper_imgui", 1, true) and not s:find("imgui.lua", 1, true) and s:find("js_ReaScriptAPI", 1, true), f .. ": no ReaImGui, js_ReaScriptAPI stays")
end
-- ---- 6. SonoBus and NINJAM gone; the secret and old settings ---------------------------------------------------------------------------------------
for _, f in ipairs({ "lib/sonobus.lua", "lib/guest.lua", "lib/producer.lua", "lib/stamp.lua", "lib/latency.lua", "lib/timesync.lua",
    "StudioSync - Measure guest delay.lua", "lib/ninjam/ninjamsrv.exe", "lib/ninjam/bandsync.cfg" }) do assert(not read(f), f .. " is gone") end
for _, f in ipairs({ "lib/live.lua", "lib/rtmode.lua", "lib/hear.lua", "lib/setup.lua", "lib/services.lua", "lib/groups.lua", "lib/webpages.lua", "lib/prep.lua",
    "lib/page_health.lua", "StudioSync - Live sync.lua", "StudioSync - Autostart.lua", "StudioSync - Radial menu.lua" }) do
  local s = read(f)
  for _, gone in ipairs({ 'require("sonobus")', 'require("guest")', 'require("producer")', 'require("stamp")', 'require("latency")', 'require("timesync")',
      "ninjam_for", "setup.sonobus", "live.fx(", "live.SONOBUS", "realtime_on", "ninjam_master" }) do
    assert(not s:find(gone, 1, true), f .. " still has " .. gone)
  end
end
for _, f in ipairs({ "installer/install_windows.ps1", "installer/install_mac.sh", "installer/install_linux.sh", "tools/make_index.py", "tools/sign_release.py" }) do
  local s = read(f):lower()
  for _, w in ipairs({ "sonobus.net", "sonosaurus", "sonobus.vst3", "install sonobus", "lib/ninjam", "ninjamsrv", "njrelay" }) do
    assert(not s:find(w, 1, true), f .. " still installs or ships SonoBus or the NINJAM server: " .. w)
  end
end
-- the studio's secret stays: the built-in live audio's password, the direct link's and the NAT link's keys come from it
package.loaded.groups = nil
local groups = require("groups")
assert(type(groups.sonobus_secret) == "function" and type(groups.new_sonobus_secret) == "function", "the secret stays")
assert(read("lib/liveaudio.lua"):find("groups.sonobus_secret(cfg.root)", 1, true) and read("lib/direct.lua"):find("groups.sonobus_secret(root)", 1, true)
  and read("lib/nat.lua"):find("groups.sonobus_secret(root)", 1, true), "live audio, the direct link and the NAT link derive from it")
-- old settings: a leftover live_mode, "rt", "hear their time", rt kind my / timesync, ninjam keys: ignored, never an error
local pext = { live_mode = "synced", rt = "1", ["hear their time"] = "1", ["rt kind"] = "timesync", side = "0" }
local kinds = {}
reaper.GetProjExtState = function(_, _, k) return 1, pext[k] or "" end
reaper.SetProjExtState = function(_, _, k, v) pext[k] = v end
ext["BandSync/rt kind last"], ext["BandSync/ninjam host P1"], ext["BandSync/rt buffer"] = "my", "x:2049", "sonobus"
package.loaded.livex = { their_on = function() return false end, THEIR_TIP = "", set_their = function() end }
package.loaded.streams = { in_time_on = function() return kinds.intime == true end, set_in_time = function(_, v) kinds.intime = v end }
package.loaded.rtmode = nil
local rt = require("rtmode")
rt.init({ proj = function() return "P1" end, cfg = function() return { root = "R" } end, b = function() return { song = "S" } end })
assert(rt.kind() == nil, "an old Time-sync or SonoBus flag reads as off")
assert(rt.switch(true) and kinds.intime == true and pext["rt kind"] == "intime", "the switch with an old rt kind (timesync / my): In time")
package.loaded.live = nil
local live = require("live")
reaper.GetMasterTrack, reaper.CountTracks, reaper.TrackFX_GetCount = function() return {} end, function() return 0 end, function() return 0 end
assert(live.all_off ~= nil and pcall(live.all_off, "P1"), "an old project's flags cleared at open, no error")
assert(pext.rt == "0" and pext["hear their time"] == "", "the old flags go")
local api = require("api")
local has = false
for _, v in ipairs(api.VERBS) do has = has or v == "timesync" end
assert(has and read("lib/paneldo.lua"):find("Time-sync was removed", 1, true), "a script's or an old key's timesync: kept as a verb, only said")
print("ok")
