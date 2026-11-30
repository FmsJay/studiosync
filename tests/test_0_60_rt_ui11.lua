-- rt-ui11 (docs/rt/rt-ui11.md, WP10 of docs/rt/rt-parity.md), as WP11 left it (docs/rt/rt-wp11.md): the web view is StudioSync's only UI.
-- Lua 5.4, from the repo root. Runs Autostart's own three open blocks (cut out of StudioSync - Autostart.lua, run with a stand-in REAPER) for
-- each old setting (none, "web", "panel": all the web view now) and with no extension:
--  1. the installer's restart ("open panel at start"): the web view on Studio
--  2. something stopped syncing (say_problem): the web view's strip on Health
--  3. a StudioSync session opens: the web view on Session
-- Then: the panel opens nowhere; an open window is left as it is; the window that can't open (the server not up yet: waits, then the log;
-- no WebView2: the reason and the browser, once, not while playing); no Classic panel in Settings, Open page, the pages' words or the
-- extension; the old panel's settings cleaned from ExtState once.
package.path = "lib/?.lua;" .. package.path
local clock, ext, play = 1000, {}, 0
local ran, docks, msgs, urls, logs = {}, {}, {}, {}, {}
local PANEL_ID, DOCK_CMD = 77, 88
local panel_running, web_shown, have_dock, dock_ret, mb_answer, port = false, false, true, 1, 7, 47281
local function dock(mode) docks[#docks + 1] = mode; return dock_ret end
reaper = setmetatable({
  time_precise = function() return clock end,
  GetOS = function() return "Win64" end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetPlayState = function() return play end,
  GetResourcePath = function() return "C:/res" end,
  GetMousePosition = function() return 100, 200 end,
  AddRemoveReaScript = function(add, sec, path) assert(add and sec == 0); return path:find("StudioSync - Panel.lua", 1, true) and PANEL_ID or 0 end,
  GetToggleCommandState = function(id) if id == PANEL_ID then return panel_running and 1 or 0 end; if id == DOCK_CMD then return web_shown and 1 or 0 end; return -1 end,
  Main_OnCommand = function(id) ran[#ran + 1] = id == PANEL_ID and "panel" or tostring(id) end,
  NamedCommandLookup = function(n) return n == "_STUDIOSYNC_WEBUI_DOCK" and DOCK_CMD or 0 end,
  MB = function(text, _, kind) msgs[#msgs + 1] = text; return kind == 4 and mb_answer or 1 end,
  defer = function(fn) fn() end,
  EnumProjects = function() end,
}, { __index = function(_, k)
  if k == "StudioSync_WebUIDock" then return have_dock and dock or nil end
  if k == "StudioSync_WebUIStart" then return have_dock and function() return 1 end or nil end
end })

local band = require("band")
band.log = function(t) logs[#logs + 1] = t end
band.msg = function(t) msgs[#msgs + 1] = t end
band.open_url = function(u) urls[#urls + 1] = u end
band.try = function(_, fn, ...) return pcall(fn, ...) end
package.loaded.webui = { start = function() return true end, status = function() return { port = port } end,
  local_url = function(p) return "http://127.0.0.1:" .. p .. "/" end }
local webenv, uiopen = require("webenv"), require("uiopen")
local S = band.SECTION
local function nav() local s = ext[S .. "/web nav"]; return s and webenv.nav_model(s) or nil end

-- ---- Autostart's own blocks -------------------------------------------------------------------------------------------------------------
local function read(p) local f = assert(io.open(p, "rb")); local s = f:read("a"); f:close(); return (s:gsub("\r\n", "\n")) end
local auto = read("StudioSync - Autostart.lua")
local function cut(from, to, plain_end)
  local i = assert(auto:find(from, 1, true), "Autostart has: " .. from)
  local j = assert(auto:find(to, i + #from, true), "and after it: " .. to)
  return auto:sub(i, plain_end and j - 1 or j + #to - 1)
end
local BLOCKS = {
  start = cut('if reaper.GetExtState(band.SECTION, "open panel at start") == "1" then', "\nend\n"),
  problem = cut("local function say_problem(words)", "\nend\n") .. "\nsay_problem(...)",
  session = cut("  local opened = false", "  local helper = band.read(REQUEST)", true),
  clean = cut('for _, k in ipairs({ "panel minimized"', "\nend\n"),
}
local bound = {}
local env = setmetatable({ band = band, dir = "D" }, { __index = _G })
band.binding = function(p) return bound[p] end
local projects = {}
reaper.EnumProjects = function(i) local p = projects[i + 1]; if p then return p, p .. ".rpp" end end
local function run(name, ...)
  local f = assert(load(BLOCKS[name], "=Autostart " .. name, "t", env))
  return f(...)
end
local function reset(setting)
  clock = clock + 1000
  uiopen.tick() -- (nothing left waiting from the case before)
  ext, ran, docks, msgs, urls, logs = {}, {}, {}, {}, {}, {}
  ext[S .. "/ui"] = setting
  panel_running, web_shown, have_dock, dock_ret, port, play = false, false, true, 1, 47281, 0
  projects, bound = {}, {}
end
local function open_session(name)
  projects[#projects + 1] = name
  bound[name] = { song = name }
end

local SETTINGS = { nil, "web", "panel" } -- (an old "panel" means the web view now: WP11)
for i = 1, 3 do
  local setting = SETTINGS[i]
  local tag = "ui=" .. tostring(setting)

  -- 1. the installer's restart
  reset(setting)
  ext[S .. "/open panel at start"] = "1"
  run("start")
  assert(ext[S .. "/open panel at start"] == nil, tag .. ": the request is used up")
  local n = nav()
  assert(n and n.page == "studio" and n.sub == nil and n.wake == true, tag .. ": start opens the web view on Studio")
  assert(#docks == 1 and docks[1] == 1 and #ran == 0, tag .. ": the docked view, full; no panel")

  -- 2. something stopped syncing
  reset(setting)
  run("problem", "Syncthing isn't running")
  assert(ext[S .. "/sync problem"] == "Syncthing isn't running", tag .. ": the problem is noted (the toolbar's amber dot)")
  n = nav()
  assert(n and n.page == "health" and not n.wake, tag .. ": the problem opens Health without waking the strip")
  assert(#docks == 1 and docks[1] == 2 and #ran == 0, tag .. ": as the strip (Dock 2); no panel")
  docks, ran = {}, {}
  run("problem", "Syncthing isn't running")
  assert(#docks == 0 and #ran == 0, tag .. ": the same words again: nothing more")

  -- 3. a StudioSync session opens
  reset(setting)
  open_session("Song")
  run("session")
  n = nav()
  assert(n and n.page == "session" and n.wake == true, tag .. ": a session opens the web view on Session")
  assert(#docks == 1 and docks[1] == 1 and #ran == 0, tag .. ": full; no panel")
  docks, ran = {}, {}
  run("session")
  assert(#docks == 0 and #ran == 0, tag .. ": once per opening")
end

-- ---- no extension (not loaded, too old): no panel to fall back to; it waits, then the log (Autostart's own box says why) -----------------
reset(nil)
have_dock = false
open_session("Song")
run("session")
assert(#ran == 0 and #docks == 0 and #msgs == 0, "no extension: no panel, no box from the open")
clock = clock + uiopen.WAIT + 1
assert(uiopen.tick() == "failed" and logs[#logs]:find("couldn't open by itself", 1, true), "then the log")

-- ---- the old panel's settings go once; others stay --------------------------------------------------------------------------------------
reset("panel")
local persisted = {}
local real_delete = reaper.DeleteExtState
reaper.HasExtState = function(s2, k) return ext[s2 .. "/" .. k] ~= nil end
reaper.DeleteExtState = function(s2, k, p2) persisted[k] = p2; ext[s2 .. "/" .. k] = nil end
ext[S .. "/panel minimized"], ext[S .. "/show advanced"], ext[S .. "/theme"], ext[S .. "/web ui focus"] = "1", "1", "Warm", "strip"
run("clean")
assert(ext[S .. "/ui"] == nil and ext[S .. "/panel minimized"] == nil and ext[S .. "/show advanced"] == nil and ext[S .. "/theme"] == nil, "the panel's keys gone")
assert(persisted.ui == true and ext[S .. "/web ui focus"] == "strip", "from the saved ExtState too; the web view's own kept")
reaper.DeleteExtState, reaper.HasExtState = real_delete, nil

-- ---- the panel opens nowhere ------------------------------------------------------------------------------------------------------------
reset(nil)
ext[S .. "/open panel at start"] = "1"
run("start")
run("problem", "Live sync stopped")
open_session("A"); open_session("B")
run("session")
assert(#ran == 0, "no Autostart block opens the panel: " .. table.concat(ran, ","))
assert(#docks == 3, "the web view three times (start, problem, the sessions together)")
assert(not auto:find("Panel.lua", 1, true) and not auto:find("panel alive", 1, true) and not auto:find("panel reopen", 1, true), "Autostart has no panel left")

-- ---- an open window is left as it is (as the panel's opens did nothing while it ran) ------------------------------------------------------
reset(nil)
web_shown = true
open_session("Song")
run("session")
run("problem", "Live sync stopped")
assert(#docks == 0 and nav() == nil, "the window open (any shape): no nav, no reshaping; its strip and Health say it")

-- ---- the window can't open ----------------------------------------------------------------------------------------------------------------
-- (a) the server isn't up yet (REAPER just started): tried again each pass, then the log
reset(nil)
dock_ret, port = -1, nil
assert(uiopen.show("session") == "wait" and #msgs == 0, "no server yet: waits, no box")
clock = clock + 5
assert(uiopen.tick() == "wait" and #docks == 2, "tried again on the next pass")
dock_ret, port = 1, 47281
assert(uiopen.tick() == "web" and #docks == 3 and nav().page == "session", "the server up: opened, on Session")
assert(uiopen.tick() == nil, "nothing left waiting")
dock_ret, port = -1, nil
uiopen.show("session")
clock = clock + uiopen.WAIT + 1
assert(uiopen.tick() == "failed" and #msgs == 0 and logs[#logs]:find("couldn't open by itself", 1, true), "still no server after WAIT: the log, no box")
-- (b) no WebView2: the reason and the page in the browser, once per run, only while nothing plays
reset(nil)
dock_ret, mb_answer = -1, 6
ext[S .. "/web ui dock error"] = "StudioSync's window needs Microsoft's WebView2 Runtime"
play = 1
assert(uiopen.show("session") == "failed" and #msgs == 0, "while playing: no box (it would hold every script)")
play = 0
assert(uiopen.show("session") == "failed", "failed")
assert(#msgs == 1 and msgs[1]:find("WebView2 Runtime", 1, true) and msgs[1]:find("browser instead", 1, true), "the reason and the browser offered: " .. tostring(msgs[1]))
assert(urls[1] == "http://127.0.0.1:47281/#session", "Yes: the same page in the browser: " .. tostring(urls[1]))
uiopen.show("health", nil, true)
assert(#msgs == 1 and #urls == 1, "asked once per run; after that the log")
-- through Autostart's own session block
reset(nil)
dock_ret = -1
ext[S .. "/web ui dock error"] = "no WebView2"
open_session("Song")
run("session")
assert(#ran == 0 and #docks == 1, "a session whose window can't open: no panel instead (the browser was offered)")

-- ---- Settings, Open page, the pages' words and the extension: no Classic panel ------------------------------------------------------------
reset(nil)
local ws = require("websettings")
for _, x in ipairs(ws.ROWS) do
  assert(x.id ~= "ui_web" and x.id ~= "classic_panel" and x.id ~= "show_advanced" and x.id ~= "show_play", "a panel-only Settings row is left: " .. x.id)
  local l = type(x.label) == "string" and x.label or ""
  assert(not l:find("the panel", 1, true) and not l:find("Classic panel", 1, true), "a Settings label still says the panel: " .. l)
end
assert(uiopen.which == nil and uiopen.panel == nil, "uiopen has no panel choice")
package.loaded.fromfolder = { handoff = function() return false end }
local menu
gfx = { init = function() end, quit = function() end, x = 0, y = 0, showmenu = function(s2) menu = s2; return 0 end }
dofile("./StudioSync - Open page.lua")
assert(menu and not menu:find("panel", 1, true), "Open page has no Classic panel item: " .. tostring(menu))
for _, f in ipairs({ "lib/webui/ai.js", "lib/webui/chat.js", "lib/webui/daw.js", "lib/webui/home.js", "lib/webui/tabs.js", "lib/live.lua", "StudioSync - Autostart.lua" }) do
  assert(not read(f):find("Classic panel", 1, true), f .. " still names the Classic panel")
end
for k, v in pairs(require("live").PLACES) do assert(not v:find("panel", 1, true), "live.PLACES." .. k .. " names the panel: " .. v) end
local dockc, menuc = read("extension/webui_dock.cpp"), (read("extension/reaper_menu.cpp"):gsub("#define EXT_VERSION[^\n]*", "")) -- (its history line names old versions)
assert(not dockc:find("webui_dock_is_ui", 1, true) and not menuc:find("webui_dock_is_ui", 1, true), "the extension has no UI choice")
assert(dockc:find("if (strip && w.h) return 1;", 1, true) and dockc:find("w.pending = DOCK_WIN_STRIP", 1, true), "Dock 2: as the strip, left alone when open")
assert(not menuc:find("CLASSIC", 1, true) and not menuc:find("Classic panel", 1, true) and not menuc:find("StudioSync - Panel.lua", 1, true), "no Classic panel action or panel script")
local cmd = menuc:match("static bool on_command%(int command, int flag%)(.-)\n}")
assert(cmd and cmd:find("webui_dock_button();", 1, true), "the StudioSync action opens the web view")
print("ok")
