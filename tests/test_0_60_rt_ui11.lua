-- rt-ui11 (docs/rt/rt-ui11.md, WP10 of docs/rt/rt-parity.md): the switch. The web view is the UI by default; "panel" keeps the Classic
-- panel. Lua 5.4, from the repo root. Runs Autostart's own four open blocks (cut out of StudioSync - Autostart.lua, run with a stand-in
-- REAPER) for each setting (none, "web", "panel") and with no extension:
--  1. the installer's restart ("open panel at start"): the web view on Studio / the Classic panel
--  2. something stopped syncing (say_problem): the web view's strip on Health / the panel's tiny box
--  3. "panel reopen": the Classic panel's own, whatever the setting (only a running panel writes it)
--  4. a StudioSync session opens: the web view on Session / the panel
-- Then: the panel opens nowhere by default; an open window is left as it is; the window that can't open (the server not up yet: waits,
-- then the log; no WebView2: the reason and the browser, once, not while playing); Settings' row and its Classic panel button; Open page's
-- Classic panel item; the extension's default (webui_dock.cpp) and its Classic panel action (reaper_menu.cpp).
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
  reopen = cut('  local reopen = tonumber(reaper.GetExtState(band.SECTION, "panel reopen"))', "\n  end\n"),
  session = cut("  local opened = false", "  local helper = band.read(REQUEST)", true),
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

local SETTINGS = { { nil, "web" }, { "web", "web" }, { "panel", "panel" } }
for _, s in ipairs(SETTINGS) do
  local setting, want = s[1], s[2]
  local tag = "ui=" .. tostring(setting)
  reset(setting)
  assert(uiopen.which() == want, tag .. ": " .. want)

  -- 1. the installer's restart
  ext[S .. "/open panel at start"] = "1"
  run("start")
  assert(ext[S .. "/open panel at start"] == nil, tag .. ": the request is used up")
  if want == "web" then
    local n = nav()
    assert(n and n.page == "studio" and n.sub == nil and n.wake == true, tag .. ": start opens the web view on Studio")
    assert(#docks == 1 and docks[1] == 1 and #ran == 0, tag .. ": the docked view, full; no panel")
  else
    assert(#ran == 1 and ran[1] == "panel" and #docks == 0 and nav() == nil, tag .. ": start opens the Classic panel")
  end

  -- 2. something stopped syncing
  reset(setting)
  run("problem", "Syncthing isn't running")
  assert(ext[S .. "/sync problem"] == "Syncthing isn't running", tag .. ": the problem is noted (the toolbar's amber dot)")
  if want == "web" then
    local n = nav()
    assert(n and n.page == "health" and not n.wake, tag .. ": the problem opens Health without waking the strip")
    assert(#docks == 1 and docks[1] == 2 and #ran == 0, tag .. ": as the strip (Dock 2); no panel")
    assert(ext[S .. "/panel minimized"] == nil and ext[S .. "/panel start small"] == nil, tag .. ": the panel's box keys untouched")
  else
    assert(#ran == 1 and ran[1] == "panel" and ext[S .. "/panel minimized"] == "1" and ext[S .. "/panel start small"] == "1", tag .. ": the panel's tiny box")
    assert(#docks == 0, tag .. ": no web view")
  end
  docks, ran = {}, {}
  run("problem", "Syncthing isn't running")
  assert(#docks == 0 and #ran == 0, tag .. ": the same words again: nothing more")

  -- 3. panel reopen: the Classic panel's own
  reset(setting)
  run("reopen")
  assert(#ran == 0 and #docks == 0, tag .. ": no reopen asked: nothing")
  ext[S .. "/panel reopen"] = tostring(clock)
  run("reopen")
  assert(#ran == 1 and ran[1] == "panel" and #docks == 0, tag .. ": a running panel's reopen stays the panel's")

  -- 4. a StudioSync session opens
  reset(setting)
  open_session("Song")
  run("session")
  if want == "web" then
    local n = nav()
    assert(n and n.page == "session" and n.wake == true, tag .. ": a session opens the web view on Session")
    assert(#docks == 1 and docks[1] == 1 and #ran == 0, tag .. ": full; no panel")
  else
    assert(#ran == 1 and ran[1] == "panel" and #docks == 0 and nav() == nil, tag .. ": a session opens the Classic panel")
  end
  docks, ran = {}, {}
  run("session")
  assert(#docks == 0 and #ran == 0, tag .. ": once per opening")
end

-- ---- no extension (not loaded, too old): the Classic panel, as before ---------------------------------------------------------------------
reset(nil)
have_dock = false
assert(uiopen.which() == "panel", "no extension's web view: the Classic panel")
open_session("Song")
run("session")
assert(#ran == 1 and ran[1] == "panel", "no extension: a session opens the Classic panel")

-- ---- the panel opens nowhere by default ---------------------------------------------------------------------------------------------------
reset(nil)
ext[S .. "/open panel at start"] = "1"
run("start")
run("problem", "Live sync stopped")
open_session("A"); open_session("B")
run("session")
run("reopen")
assert(#ran == 0, "by default no Autostart block opens the panel: " .. table.concat(ran, ","))
assert(#docks == 3, "the web view three times instead (start, problem, the sessions together)")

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

-- ---- Settings: the row and the Classic panel button ---------------------------------------------------------------------------------------
reset(nil)
local ws = require("websettings")
local function row(id) for _, r in ipairs(ws.ROWS) do if r.id == id then return r end end end
local r = row("ui_web")
assert(r.get() == true, "no setting: on (the web view is the UI)")
ext[S .. "/ui"] = "web"; assert(r.get() == true, "web: on")
ext[S .. "/ui"] = "panel"; assert(r.get() == false, "panel: off")
assert(r.set(nil, true):find("its window", 1, true) and ext[S .. "/ui"] == "web", "on: web")
assert(r.set(nil, false):find("Classic panel", 1, true) and ext[S .. "/ui"] == "panel" and uiopen.which() == "panel", "off: the Classic panel, honoured")
assert(r.label:find("Classic panel", 1, true), "named the Classic panel: " .. r.label)
local cp = row("classic_panel")
assert(cp and cp.kind == "button" and cp.sec == "computer" and not cp.studio and cp.label == "Open the Classic panel", "Settings has Open the Classic panel")
ran = {}
assert(cp.set() == "the Classic panel opened" and ran[1] == "panel", "it opens the panel")
panel_running, ran = true, {}
assert(cp.set() and #ran == 0, "already running: left open (running it again would close it)")
for _, x in ipairs(ws.ROWS) do
  local l = type(x.label) == "string" and x.label or ""
  assert(not l:find("the panel", 1, true), "a Settings label still says the panel: " .. l)
end

-- ---- Open page's Classic panel item ----------------------------------------------------------------------------------------------------
reset(nil)
package.loaded.fromfolder = { handoff = function() return false end }
local menu
gfx = { init = function() end, quit = function() end, x = 0, y = 0, showmenu = function(s) menu = s; local n = 0; for _ in (s .. "|"):gmatch("(.-)|") do n = n + 1 end; return n end }
band.settings = function() error("Classic panel needs no studio settings") end
dofile("./StudioSync - Open page.lua")
assert(menu:match("Classic panel$"), "the last item: Classic panel: " .. tostring(menu))
assert(ran[1] == "panel" and #docks == 0 and nav() == nil, "it opens the Classic panel, not the web view")

-- ---- the names, and the extension ---------------------------------------------------------------------------------------------------------
for f, words in pairs({ ["lib/webui/ai.js"] = "turn it on in the Classic panel", ["lib/webui/chat.js"] = "(the Classic panel too)",
    ["lib/webui/daw.js"] = "Opened on the Classic panel’s Restore page", ["lib/webui/home.js"] = "Render stems on the Classic panel." }) do
  assert(read(f):find(words, 1, true), f .. " names the Classic panel: " .. words)
end
assert(not read("lib/webui/tabs.js"):find("'the panel’s", 1, true), "tabs.js's placeholders name the Classic panel")
assert(require("live").PLACES.sync_off:find("Classic panel", 1, true), "live.PLACES.sync_off names the Classic panel")
local dockc, menuc = read("extension/webui_dock.cpp"), read("extension/reaper_menu.cpp")
assert(dockc:find('bool webui_dock_is_ui() { return R.GetExtState && strcmp(get("ui"), "panel") != 0; }', 1, true), "the extension: the web view unless \"panel\"")
assert(dockc:find("if (strip && w.h) return 1;", 1, true) and dockc:find("w.pending = DOCK_WIN_STRIP", 1, true), "Dock 2: as the strip, left alone when open")
assert(menuc:find('"STUDIOSYNC_CLASSIC_PANEL"', 1, true) and menuc:find('"StudioSync: Classic panel"', 1, true), "the extension's Classic panel action")
assert(menuc:find("command == g_classic) { run_target(); return true; }", 1, true), "it runs the panel's script whichever UI is chosen")
assert(menuc:find("add_item(menu, false, CLASSIC_DESC, g_classic)", 1, true), "in Extensions, under StudioSync")
print("ok")
