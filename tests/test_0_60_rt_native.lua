-- rt-native (docs/rt/rt-native.md, WP8 of docs/rt/rt-parity.md): the native leftovers with no ReaImGui. Lua 5.4, from the repo root.
--  1. StudioSync - Radial menu.lua is REAPER's own menu (gfx.showmenu) at the mouse: each item runs the verb the wheel ran (band.panel_do's
--     undo, redo, history, realtime, chat; Take control's script; a ping), switches show ticked, and nothing in it reaches ReaImGui.
--  2. StudioSync - Open page.lua: the page picked is written as the web view's nav and the docked view opened; where it can't open, the
--     browser is offered on that page; with no extension, Autostart's words.
--  3. Autostart's extension box (compat.ext_box): missing, too old, current; once per REAPER start, while nothing plays.
package.path = "lib/?.lua;" .. package.path
local ext, imgui_seen, msgs, menus = {}, {}, {}, {}
local pick_index = 0 -- what gfx.showmenu answers
local dock_ret, dock_calls, play_state = 1, {}, 0
local dock_fn = function(mode) dock_calls[#dock_calls + 1] = mode; return dock_ret end
local have_dock, mb_answer = true, 7
reaper = setmetatable({
  time_precise = function() return 1000 end,
  GetOS = function() return "Win64" end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  EnumProjects = function(i) if i == -1 then return "P1" end end,
  GetMousePosition = function() return 100, 200 end,
  GetCursorPositionEx = function() return 12.5 end,
  GetPlayState = function() return play_state end,
  GetResourcePath = function() return "C:/res" end,
  MB = function(text, _, kind) msgs[#msgs + 1] = text; return kind == 4 and mb_answer or 1 end,
}, { __index = function(_, k)
  k = tostring(k)
  if k:find("ImGui", 1, true) then imgui_seen[#imgui_seen + 1] = k; error("ReaImGui reached: " .. k) end
  if k == "StudioSync_WebUIDock" then return have_dock and dock_fn or nil end
  if k == "StudioSync_WebUIStart" then return have_dock and function() return 1 end or nil end
end })
gfx = { init = function() end, quit = function() end, x = 0, y = 0,
  showmenu = function(s) menus[#menus + 1] = s; return pick_index end }

local band = require("band")
local done = {}
band.log = function() end
band.msg = function(t) msgs[#msgs + 1] = t end
band.imgui = function() error("band.imgui reached") end
local cfg, b = { root = "R", user = "James" }, { song = "Song", room = "main" }
band.settings = function() return cfg end
band.binding = function() return b end
band.panel_do = function(_, verb) done[#done + 1] = verb end
band.read_json = function() return {} end
band.session_path = function() return "x" end
band.open_url = function(u) done[#done + 1] = "url " .. u end
local driver, rt_on = "Ann", false
package.loaded.fromfolder = { handoff = function() return false end }
package.loaded.sync = { driver = function() return driver end }
package.loaded.streams = { in_time_on = function() return rt_on end } -- (Real time mode: In time or built-in Their time, WP11)
package.loaded.livex = { their_on = function() return false end }
package.loaded.presence = { PING_SHOWN = 30, ping_here = function(_, pos) done[#done + 1] = "ping " .. pos end }
local started = 0
package.loaded.webui = { start = function() started = started + 1; return true end, status = function() return { port = 47281 } end,
  local_url = function(port) return "http://127.0.0.1:" .. port .. "/" end }
local real_dofile = dofile
dofile = function(p) if p:find("Take control", 1, true) then done[#done + 1] = "script Take control" else return real_dofile(p) end end

local function run(script, idx)
  done, menus, msgs, pick_index = {}, {}, {}, idx
  real_dofile("./StudioSync - " .. script .. ".lua")
  return done[1]
end
local function fields(s) local t = {}; for f in (s .. "|"):gmatch("(.-)|") do t[#t + 1] = f end; return t end

-- 1. the radial menu
local WANT = { [0] = nil, [1] = nil, [2] = "undo", [3] = "redo", [4] = "history", [5] = "script Take control", [6] = "realtime", [7] = "chat", [8] = "ping 12.5" }
for i = 0, 8 do
  local got = run("Radial menu", i)
  assert(got == WANT[i], ("radial item %d runs %s, not %s"):format(i, tostring(WANT[i]), tostring(got)))
  assert(#done <= 1, "one item, one move")
end
local items = fields(menus[1])
assert(#items == 8 and items[1] == "#StudioSync: Song", "eight fields, the first a greyed title naming the song: " .. menus[1])
for i = 2, 8 do assert(not items[i]:find("^[#!<>]"), "a live item, not greyed or ticked: " .. items[i]) end
assert(items[5]:find("^Take control"), "Take control while someone else drives")
driver, rt_on = "James", true
assert(run("Radial menu", 5) == nil, "You're driving: greyed, it does nothing")
items = fields(menus[1])
assert(items[5]:find("^!#You're driving"), "You're driving, ticked and greyed: " .. items[5])
assert(items[6]:find("^!Real time mode"), "Real time mode ticked while it's on: " .. items[6])
assert(run("Radial menu", 6) == "realtime", "and still switches it")
driver, rt_on = "Ann", false
b = nil
assert(run("Radial menu", 2) == nil and #menus == 0 and msgs[1]:find("isn't shared", 1, true), "no studio project: said, no menu")
b = { song = "Song", room = "main" }

-- 2. Open page
local function nav() local s = ext[band.SECTION .. "/web nav"]; return s and band.json_decode(s) or nil end
local PAGES = { [2] = { "studio" }, [3] = { "session" }, [4] = { "project" }, [5] = { "project", "mixer" }, [6] = { "chat" },
  [7] = { "history", "changes" }, [8] = { "history", "versions" }, [9] = { "plugins" }, [10] = { "ai" }, [11] = { "health" }, [12] = { "settings" } }
local webenv = require("webenv")
for i, p in pairs(PAGES) do
  ext[band.SECTION .. "/web nav"], dock_calls = nil, {}
  run("Open page", i)
  local n = nav()
  assert(n and n.page == p[1] and n.sub == p[2] and n.wake == true, ("item %d opens %s/%s: %s"):format(i, p[1], tostring(p[2]), tostring(ext[band.SECTION .. "/web nav"])))
  assert(webenv.nav_model(ext[band.SECTION .. "/web nav"]), "a nav the web view takes")
  assert(#dock_calls == 1 and dock_calls[1] == 1 and #msgs == 0, "the docked view opened, no box")
end
assert(#fields(menus[1]) == 12 and fields(menus[1])[1]:find("^#") and fields(menus[1])[12] == "Settings", "a greyed title and eleven pages (the Classic panel went: WP11)")
ext[band.SECTION .. "/web nav"] = nil
run("Open page", 0)
assert(nav() == nil and #msgs == 0, "nothing picked: nothing opened")
-- the docked view can't open here: why, and the page in the browser
dock_ret, mb_answer = -1, 6
ext[band.SECTION .. "/web ui dock error"] = "StudioSync's window needs Microsoft's WebView2 Runtime"
run("Open page", 6)
assert(msgs[1]:find("WebView2 Runtime", 1, true) and msgs[1]:find("browser instead", 1, true), "why, and the browser offered: " .. tostring(msgs[1]))
assert(done[1] == "url http://127.0.0.1:47281/#chat", "the same page in the browser: " .. tostring(done[1]))
mb_answer = 7
run("Open page", 6)
assert(#done == 0, "No: nothing opened")
dock_ret = 1
-- no extension: the box says what to do
have_dock = false
run("Open page", 6)
assert(msgs[1] and msgs[1]:find("didn't load", 1, true), "no extension: Autostart's words: " .. tostring(msgs[1]))
have_dock = true

-- no ReaImGui anywhere in either script
assert(#imgui_seen == 0, "ReaImGui reached: " .. table.concat(imgui_seen, ", "))
for _, s in ipairs({ "Radial menu", "Open page" }) do
  local f = io.open("StudioSync - " .. s .. ".lua", "r"); local src = f:read("a"); f:close()
  assert(not src:find("ImGui", 1, true) and not src:find("band.imgui", 1, true), s .. " mentions ReaImGui")
  assert(src:find("band.pick(", 1, true), s .. " uses REAPER's own menu (band.pick: gfx.showmenu)")
end
do -- (the old panel's script: a stub that opens StudioSync's window, for keys and toolbars bound to it. WP11)
  local f = io.open("StudioSync - Panel.lua", "r"); local src = f:read("a"); f:close()
  assert(not src:find("ImGui", 1, true) and src:find('require("webenv").open(', 1, true), "the Panel stub opens the web view")
end
assert(band.shown_action("Open page", false, false), "Open page is in the Actions list, to get a key")

-- 3. Autostart's extension box
local compat = require("compat")
local miss = compat.ext_box(false, "", "1.0.41", "Win64")
assert(miss:find("didn't load", 1, true) and miss:find("Quit REAPER and start it again", 1, true) and miss:find("installer again", 1, true)
  and miss:find("Synchronize packages", 1, true) and miss:find("antivirus", 1, true), "missing: what and what to do (Windows): " .. miss)
assert(compat.ext_box(true, "", "1.0.41", "Win64"):find("didn't load", 1, true), "functions but no version said: missing too")
local mac = compat.ext_box(false, "", "1.0.41", "OSX64")
assert(mac:find("macOS", 1, true) and not mac:find("antivirus", 1, true), "a Mac's hint")
assert(not compat.ext_box(false, "", "1.0.41", "Other"):find("antivirus", 1, true), "Linux: no other OS's hint")
local old = compat.ext_box(true, "1.0.30", "1.0.41", "Win64")
assert(old:find("1.0.30", 1, true) and old:find("1.0.41", 1, true) and old:find("Quit REAPER and start it again", 1, true), "too old: both versions and what to do: " .. old)
assert(compat.ext_box(true, "1.0.41", "1.0.41", "Win64") == nil and compat.ext_box(true, "1.0.42", "1.0.41", "Win64") == nil, "current or newer: no box")
local f = io.open("StudioSync - Autostart.lua", "r"); local auto = f:read("a"); f:close()
assert(not auto:find("ImGui", 1, true), "Autostart has no ReaImGui")
local i_box = auto:find('require("compat").ext_box(', 1, true)
assert(i_box and auto:find("local ext_said = BANDSYNC_AUTOSTART_STARTED == true", 1, true), "Autostart asks compat.ext_box, once per REAPER start (not on a reload)")
assert(auto:find("if not ext_said and reaper.GetPlayState() == 0 then", 1, true) < i_box, "only while nothing plays")
assert(auto:find("lobby_ok = true", 1, true) < i_box, "not in the hidden renderer")
print("ok")
