-- rt-c7 (package C7 of docs/rt/remaining-2026-11-29.md, docs/rt/rt-c7.md): History, Chat and Studio pages. Restore this… opens its version's
-- row (the nav topic's `version`, through paneldo and webenv); the tab "Open this point in REAPER" opens gets a Close (histhear.is_point /
-- close_point, env front.point, the lobby's close_point); drawings in Chat's All with Go (chat.notes_model's draws, web_action go_draw); the
-- studio cards' folder names and "nobody online for N days" (weblobby.model); a guest's Longer and Projects (weblobby.people_act through
-- tools.guest_longer and lib/access.lua). Every action that acts is refused from another device (StudioSync_WebUIPollHere ~= 1) before any
-- call, and keeps its permission and size checks. The pages themselves: tests/rt_chathist_browser.mjs and tests/rt_people_browser.mjs.
-- Lua 5.4, from the repo root. GPL-3.0-or-later.
package.path = "lib/?.lua;" .. package.path
local ext, here, clock, T = {}, 1, 1000, 1800000000
local real_time = os.time
os.time = function(t) if t then return real_time(t) end return T end
local front_fn, dirty, cmds, saved, cursor, selected = "", 0, {}, 0, nil, nil
reaper = setmetatable({
  time_precise = function() return clock end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetProjExtState = function() return 0, "" end,
  EnumProjects = function(i) if i == -1 or i == 0 then return "PROJ", front_fn end end,
  StudioSync_WebUIPollHere = function() return here end,
  IsProjectDirty = function() return dirty end,
  Main_SaveProject = function() saved = saved + 1 end,
  Main_OnCommand = function(c) cmds[#cmds + 1] = c end,
  SetEditCurPos2 = function(_, pos) cursor = pos end,
  SetOnlyTrackSelected = function(tr) selected = tr end,
  file_exists = function() return false end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() end end end })
local band = require("band")
local logged = {}
band.log = function(s) logged[#logged + 1] = s end
band.binding = function() return nil end

-- ---- Restore this… opens that version's row: the nav topic's version -------------------------------------------------------------------------
local webenv = require("webenv")
assert(webenv.version_ok("v 2026-11-29 1530.json") and not webenv.version_ok("../x.json") and not webenv.version_ok("a/b.json")
  and not webenv.version_ok("x.rpp") and not webenv.version_ok(string.rep("a", 200) .. ".json") and not webenv.version_ok(7), "a version: a plain .json name only")
assert(webenv.nav_request("history", "versions", true, "v1.json"), "asked")
local nav = webenv.nav_topic()
assert(nav and nav.page == "history" and nav.sub == "versions" and nav.version == "v1.json" and nav.wake, "the nav topic names the version")
webenv.nav_request("history", "versions", true, "../../evil.json")
assert(webenv.nav_topic().version == nil, "a version that isn't a plain name is left out (the page shows Versions, no row)")
webenv.nav_request("chat")
assert(webenv.nav_topic().version == nil and webenv.nav_topic().page == "chat", "no version: as before")
ext[band.SECTION .. "/web nav"] = band.json_encode({ page = "history", sub = "versions", at = T, id = "abc", version = "a/../b.json" })
assert(webenv.nav_topic().version == nil, "the topic checks what it reads back too")
-- paneldo's "restore <file>" (dawview.action checked the file is one of the song's versions) reaches webenv.open with it
do
  local seen
  local real_open = webenv.open
  webenv.open = function(cfg, page, sub, version) seen = { page, sub, version }; return true end
  local paneldo = require("paneldo")
  paneldo.run("PROJ", { root = "C:/S", user = "James" }, { song = "S", room = "main" }, "restore v 2026-11-29 1530.json", ".")
  assert(seen and seen[1] == "history" and seen[2] == "versions" and seen[3] == "v 2026-11-29 1530.json", "Restore this… asks History > Versions at that row")
  webenv.open = real_open
end

-- ---- the tab "Open this point in REAPER" opens: Close ------------------------------------------------------------------------------------
local histhear = require("histhear")
local POINT = "C:\\Users\\J\\AppData\\Local\\Temp\\bandsync-hear\\ab12cd\\look-9f8e\\Cross Test (as it was 2026-11-29 1530, not synced).rpp"
assert(histhear.is_point(POINT) and histhear.is_point(POINT:gsub("\\", "/")), "a point's tab, either slash")
assert(not histhear.is_point("C:/Studio/Cross Test/Cross Test.rpp") and not histhear.is_point("C:/x/look-1/A (as it was, not synced).rpp")
  and not histhear.is_point("C:/bandsync-hear/ab/look-1/A, not synced).rpp.bak") and not histhear.is_point(nil), "never a studio project or any other file")
front_fn = "C:/Studio/Cross Test/Cross Test.rpp"
local said, ok = histhear.close_point()
assert(not ok and said:find("isn't a point", 1, true) and #cmds == 0, "a studio project in front: nothing closed")
front_fn, dirty = POINT, 1
said, ok = histhear.close_point()
assert(ok and saved == 1 and cmds[1] == 40860, "a point in front: saved over its own copy (no question), then closed")
band.binding = function() return { song = "S" } end
cmds = {}
assert(select(2, histhear.close_point()) == false and #cmds == 0, "a tab with a studio binding never closes, whatever its name")
band.binding = function() return nil end
local env = webenv.model({ front = { name = "x", point = true } })
assert(env.front.point == true and webenv.model({ front = { name = "x", point = false } }).front.point == nil, "env's front.point")

-- the lobby's close_point: this computer's page only, through histhear.close_point
package.loaded.groups = { role = function() return "member" end, may_manage = function() return false end, is_old = function() return false end,
  closed_ok = function() return false end, old = function() return {} end, QUIET_DAYS = 7 }
local weblobby = require("weblobby")
local CFG = { root = "C:/Chilio", user = "James" }
cmds = {}
local okv, words = weblobby.act(CFG, { close_point = true }, false)
assert(not okv and words:find("closing a tab", 1, true) and #cmds == 0, "from another device: refused, nothing closed")
okv, words = weblobby.act(CFG, { close_point = true }, true)
assert(okv and cmds[1] == 40860 and words:find("closed the History point", 1, true), "from this computer's page: closed")

-- ---- drawings in Chat's All, with Go ------------------------------------------------------------------------------------------------------
local DRAWS = {
  { id = "Bo-20261129-101500-1", user = "Bo", time = "2026-11-29T10:15:00Z", kind = "arrow", points = { { 42.5, "T-bass", 0.5 }, { 44, "T-bass", 0.6 } } },
  { id = "Bo-20261129-101600-2", user = "Bo", time = "2026-11-29T10:16:00Z", kind = "text", text = "louder here", points = { { 8, false, 0.2 } } },
  { id = "Ann-20261129-101700-3", user = "Ann", time = "2026-11-29T10:17:00Z", kind = "pen", view = "mixer", points = { { 0.3, "T-bass", 0.1 } } },
}
local real_webdraw = dofile("lib/webdraw.lua")
package.loaded.webdraw = { read = function() return DRAWS end, id_ok = real_webdraw.id_ok }
package.loaded.recall = { notes = function() return {} end }
package.loaded.mirror = { find = function(_, kind, oid) return kind == "track" and oid == "T-bass" and "TR-BASS" or nil end }
local chat = require("page_chat")
local m = chat.notes_model("S", "main", {}, nil, nil, DRAWS)
assert(#m.draws == 3 and m.draws[1].id == "Ann-20261129-101700-3", "the room's drawings, newest first")
assert(m.draws[1].mixer and m.draws[1].pos == nil, "a Mixer drawing: no place on the timeline")
assert(m.draws[2].kind == "text" and m.draws[2].text == "louder here" and m.draws[2].pos == 8, "a text drawing: its words and where")
assert(m.draws[3].kind == "arrow" and m.draws[3].pos == 42.5 and m.draws[3].text == nil and m.draws[3].points == nil, "only what the page needs")
local many = {}
for i = 1, chat.NOTES_MAX + 20 do many[i] = { id = "Bo-20261129-101500-" .. i, user = "Bo", points = { { i, false, 0 } } } end
assert(#chat.notes_model("S", "main", {}, nil, nil, many).draws == chat.NOTES_MAX and chat.notes_model("S", "main", {}, nil, nil, many).draws[1].pos == chat.NOTES_MAX + 20,
  "at most NOTES_MAX, the newest")
assert(#chat.notes_model("S", "main", {}).draws == 0, "no drawings read: none")
local B = { song = "S", room = "main" }
here, cursor, selected = 0, nil, nil
assert(chat.web_action(CFG, B, { go_draw = "Bo-20261129-101500-1" }):find("refused", 1, true) and cursor == nil, "Go on a drawing from another device: refused, nothing moved")
here = 1
assert(chat.web_action(CFG, B, { go_draw = "Bo-20261129-101500-1" }) == nil and cursor == 42.5 and selected == "TR-BASS", "Go: the cursor where it starts, its track selected")
cursor = nil
assert(chat.web_action(CFG, B, { go_draw = "Ann-20261129-101700-3" }):find("Mixer", 1, true) and cursor == nil, "a Mixer drawing: no Go")
assert(chat.web_action(CFG, B, { go_draw = "Bo-20261129-999999-9" }):find("isn't in this room", 1, true) and cursor == nil, "an id the room hasn't: refused")
assert(chat.web_action(CFG, B, { go_draw = "../x" }):find("isn't in this room", 1, true), "not an id: refused")
assert(chat.web_action(CFG, B, { go_draw = "Bo-20261129-101600-2" }) == nil and cursor == 8, "a text drawing on a time with no track: Go")

-- ---- studio cards: folder names and "nobody online for N days" -------------------------------------------------------------------------------
local list = { { root = "D:\\Studios\\StudioSync Chilio\\", name = "Chilio", id = "c1", drive = "StudioSync - Chilio" }, { root = "D:/Other", name = "Other", id = "o2" } }
local lm = weblobby.model(list, "D:/Other", "James", function(root) return root == "D:/Other" and { quiet = 12, projects = 1 } or { quiet = 3 } end)
assert(lm.studios[1].folder == "StudioSync Chilio" and lm.studios[1].drive == "StudioSync - Chilio", "the folder's own name, and the cloud folder's")
assert(not band.json_encode(lm):find("Studios", 1, true), "never the folder's path")
assert(lm.studios[1].quiet == nil and lm.studios[2].quiet == 12, "nobody online for 7 days or more: said")

-- ---- a guest's Longer and Projects (owner and admins, this computer's page) -------------------------------------------------------------------
local tools = require("tools")
local GUEST = { user = "Zed", device = "ZZZZZZZ-1", ends = T + 86400 }
local ends_set, acc = {}, {}
package.loaded.removal = { GUEST_FOR = { { "1 day", 1 }, { "3 days", 3 }, { "1 week", 7 }, { "2 weeks", 14 }, { "1 month", 30 } }, DAY = 86400,
  guests = function() return { GUEST } end, when = function(t) return "t" .. tostring(t) end,
  guest_ends = function(root, device, ends) ends_set[#ends_set + 1] = { root, device, ends } end }
package.loaded.access = { read = function() return nil end, set = function(root, device, songs, by) acc[#acc + 1] = { "set", device, songs, by } end,
  clear = function(root, device, by) acc[#acc + 1] = { "clear", device, by } end }
band.songs = function() return { "Cross Test", "Night Drive" } end
local manage = false
package.loaded.groups.may_manage = function() return manage end
okv, words = weblobby.act(CFG, { guest_longer = { device = GUEST.device, days = 7 } }, false)
assert(not okv and words:find("computer itself", 1, true) and #ends_set == 0, "Longer from another device: refused")
okv, words = weblobby.act(CFG, { guest_longer = { device = GUEST.device, days = 7 } }, true)
assert(not okv and words:find("only the owner or an admin", 1, true) and #ends_set == 0, "a member: refused")
manage = true
okv, words = weblobby.act(CFG, { guest_longer = { device = GUEST.device, days = 5 } }, true)
assert(not okv and words:find("one of the choices", 1, true) and #ends_set == 0, "only the invitation's choices")
okv, words = weblobby.act(CFG, { guest_longer = { device = "NOPE", days = 7 } }, true)
assert(not okv and words:find("over already", 1, true) and #ends_set == 0, "a device that isn't a guest: refused")
okv, words = weblobby.act(CFG, { guest_longer = { device = GUEST.device, days = 7 } }, true)
assert(okv and ends_set[1][3] == T + 86400 + 7 * 86400 and words:find("Zed is a guest until", 1, true), "Longer: a week on from their end")
GUEST.ends = T - 100
weblobby.act(CFG, { guest_longer = { device = GUEST.device, days = 1 } }, true)
assert(ends_set[2][3] == T + 86400, "their time was up: from now")
okv = weblobby.act(CFG, { guest_songs = { device = GUEST.device, songs = { "Night Drive", "Not Ours", 7 } } }, true)
assert(okv and acc[1][1] == "set" and #acc[1][3] == 1 and acc[1][3][1] == "Night Drive" and acc[1][4] == "James", "Projects: only this studio's projects are kept")
okv = weblobby.act(CFG, { guest_songs = { device = GUEST.device, all = true } }, true)
assert(okv and acc[2][1] == "clear", "Every project: the explicit all")
assert(not weblobby.act(CFG, { guest_songs = { device = GUEST.device } }, true), "no list, no all: nothing")
assert(not weblobby.act(CFG, { guest_songs = { device = GUEST.device, all = true } }, false) and #acc == 2, "Projects from another device: refused")
-- the People topic says what each guest sees
package.loaded.access.read = function() return { ["Night Drive"] = true } end
package.loaded.joins = { list = function() return {} end, can_make = function() return nil end }
package.loaded.services = { my_device_id = function() return nil end }
local p = weblobby.people(CFG, T)
assert(p.guests[1].sees and #p.guests[1].sees == 1 and p.guests[1].sees[1] == "Night Drive", "a guest's projects")
package.loaded.access.read = function() return nil end
assert(weblobby.people(CFG, T).guests[1].sees == nil, "no list: every project")

print("ok")
