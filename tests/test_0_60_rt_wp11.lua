-- rt-wp11 (docs/rt/rt-wp11.md, WP11 of docs/rt/rt-parity.md): the panel and ReaImGui are gone. Lua 5.4, from the repo root. Each part fails
-- without its piece:
--  1. The old panel's script is a stub: a key or toolbar bound to "StudioSync - Panel" opens StudioSync's window (Session in a studio
--     project, else Studio), or says what's wrong with the extension; no ReaImGui, no panel ExtState.
--  2. Draw starts from the web Chat page (the panel's Draw button went): this computer's page only; Stop clears "draw on".
--  3. Share an unprepared project: Health > Prepare this project in StudioSync's window (the Prepare session script went); a scan with
--     nothing to do, or Continue, marks it prepared so Share goes on.
--  4. The deleted files stay deleted, and their models live on (lib/timesync.lua, lib/rtmode.lua's Their time).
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
local ts = require("timesync")
assert(ts.bars_behind(100, 4, 120, 4) == 2 and type(ts.time_sync) == "function" and type(ts.init) == "function", "Time-sync's connect in lib/timesync.lua")
assert(read("lib/paneldo.lua"):find('require("timesync").init(env)', 1, true) and not read("lib/paneldo.lua"):find("panel_show", 1, true), "Live sync sets it up; no panel fallback")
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
print("ok")
