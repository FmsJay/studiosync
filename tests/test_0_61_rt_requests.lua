-- rt-onepanel1 (docs/rt/rt-onepanel1.md): the radial menu's, the bindable actions' ("panel do") and other scripts' (lib/api.lua) requests are
-- Live sync's (lib/paneldo.lua), the panel open or not. Lua 5.4, from the repo root. Each part fails without its piece:
--  1. Every verb runs from Live sync's tick with no panel running: undo, redo, realtime (lib/rtmode.lua on and off), timesync, chat (the page,
--     and a message), history, restore <file>, hold, localmix (on, and off with the whose-mix menu), claim, keeplocal, takecontrol; an API
--     request the same way.
--  2. A page shows in the web view (the nav, docked view opened); with no web view, the panel opens on it ("panel show"), as before.
--  3. Once only: the tick takes a request and clears it; a tab behind doesn't take it; the panel's source no longer reads "panel do" or the API.
--  4. Refusals kept: claim in Admins only for a member, nothing selected, a chat message cut to one 500-character line, an unknown API verb,
--     a request with no studio project in front dropped (Autostart), and the actions start Live sync only for a studio tab that has none.
package.path = "lib/?.lua;" .. package.path
local clock, ext, pext, logged, msgs, ran = 1000, {}, {}, {}, {}, {}
local FRONT, BACK = "P1", "P2"
local front = FRONT
local tracks = { { name = "Bass", sel = true }, { name = "Keys (studio)", sel = true }, { name = "Drums", sel = false } }
local dock -- reaper.StudioSync_WebUIDock while it's offered
reaper = setmetatable({
  time_precise = function() return clock end,
  GetOS = function() return "Win64" end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetProjExtState = function(p, s, k) local v = (pext[tostring(p)] or {})[s .. "/" .. k] or ""; return v ~= "" and 1 or 0, v end,
  SetProjExtState = function(p, s, k, v) pext[tostring(p)] = pext[tostring(p)] or {}; pext[tostring(p)][s .. "/" .. k] = v; return 1 end,
  EnumProjects = function(i) if i == -1 then return front end end,
  CountSelectedTracks = function() local n = 0; for _, t in ipairs(tracks) do if t.sel then n = n + 1 end end; return n end,
  GetSelectedTrack = function(_, i) local n = 0; for _, t in ipairs(tracks) do if t.sel then if n == i then return t end; n = n + 1 end end end,
  GetTrackName = function(t) return true, t.name end,
  GetSetMediaTrackInfo_String = function() return false, "" end,
  MB = function(text) msgs[#msgs + 1] = text; return 1 end,
  AddRemoveReaScript = function(_, _, path) ran[#ran + 1] = path; return 4242 end,
  Main_OnCommand = function() end,
  GetToggleCommandState = function() return 0 end,
  GetResourcePath = function() return "C:/res" end,
  format_timestr_pos = function(pos) return string.format("%d.1.00", math.floor(pos / 2) + 1) end,
}, { __index = function(_, k)
  if k == "StudioSync_WebUIDock" then return dock end
  if not tostring(k):find("^StudioSync_") then return function() return "" end end
end })
local band = require("band")
band.log = function(s) logged[#logged + 1] = tostring(s) end
band.track_ext = function() return "" end
local started_live = 0
band.start_live = function() started_live = started_live + 1; return true end
local picked
band.pick = function(items) return picked and items[picked] end
for _, p in ipairs({ FRONT, BACK }) do
  reaper.SetProjExtState(p, band.SECTION, "song", "Song")
  reaper.SetProjExtState(p, band.SECTION, "room", "main")
end
local cfg, b = { root = "R", user = "James" }, { song = "Song", room = "main" }

-- stand-ins for what each verb calls: each records it was called, and with what
local calls = {}
local function rec(name, ret) return function(...) calls[#calls + 1] = { name, ... }; return ret end end
local function called(name) for _, c in ipairs(calls) do if c[1] == name then return c end end end
local mode, manage = "claims", false
local claims_now = { tracks = {}, regions = {}, auto = { ["tracks:bass"] = true } }
package.loaded.sync = { base_name = function(n) return (n:gsub(" %(studio%)$", "")) end,
  authority = function() return function() end, { mode = mode } end,
  my_claims = function() return claims_now end, set_claims = rec("set_claims") }
package.loaded.groups = { may_manage = function() return manage end }
package.loaded.undo = { step = function(_, _, _, redo, opts) calls[#calls + 1] = { "undo.step", redo, opts }; return redo and "redid it" or nil, not redo and "nothing of yours to undo" or nil end,
  say = rec("undo.say") }
package.loaded.recall = { describe = function(e) return e.what .. " to 4.00 s" end }
package.loaded.mirror = { keep_local = function(_, list) calls[#calls + 1] = { "keep_local", list }; return #list, 0, true, 0 end,
  begin_local_mix = rec("begin_local_mix"), end_local_mix = rec("end_local_mix") }
package.loaded.page_chat = { post = rec("chat.post") }
package.loaded.webui = { start = function() return true end }
-- Real time mode's world: built-in live audio, so the switch's way is In time (lib/rtmode.lua)
local in_time, ts_on = false, false
package.loaded.live = { sonobus_online = function() return false end, rt_flag = function() return false end, builtin_audio = function() return true end,
  ninjam_master = function() return false end }
package.loaded.streams = { in_time_on = function() return in_time end, set_in_time = function(_, v) in_time = v; calls[#calls + 1] = { "set_in_time", v } end }
package.loaded.livex = { their_on = function() return false end }
package.loaded.page_hear = { their_time_on = function() return false end }
local pp_env
package.loaded.page_play = { init = function(env) pp_env = env end, time_sync_on = function() return ts_on end,
  time_sync = function(on) calls[#calls + 1] = { "time_sync", on }; ts_on = on; return true end }
local real_dofile = dofile
dofile = function(path) if path:find("Take control", 1, true) then calls[#calls + 1] = { "takecontrol", path } else return real_dofile(path) end end

local paneldo = require("paneldo")
local api = require("api")
local DIR = "C:/scripts"
local function ask(what) band.panel_do(DIR, what) end
local function tick() paneldo.tick(FRONT, cfg, b, DIR) end
local function fresh() calls, msgs, logged, ran = {}, {}, {}, {} end
reaper.SetExtState(band.SECTION, "live " .. FRONT, tostring(clock), false) -- (this tab's Live sync is running; no panel anywhere)

-- ---- 1. every verb, no panel ----------------------------------------------------------------------------------------------------------------
fresh(); ask("undo"); tick()
local u = called("undo.step")
assert(u and u[2] == false and u[3].ask == true and called("undo.say"), "undo: lib/undo.lua's step, asking first; why not said")
assert(u[3].describe({ what = "moved" }) == "moved to bar 3", "Undo's ask says positions as bars (the panel's describe): " .. u[3].describe({ what = "moved" }))
fresh(); ask("redo"); tick()
assert(called("undo.step")[2] == true and logged[1] == "redid it", "redo")
fresh(); ask("realtime"); tick()
assert(in_time == true and called("set_in_time")[2] == true, "realtime on: the way for the studio's own live audio (In time)")
assert(pext[FRONT][band.SECTION .. "/rt kind"] == "intime" and ext[band.SECTION .. "/rt kind last"] == "intime", "and kept as the way picked")
assert(pp_env and pp_env.proj() == FRONT and pp_env.b() == b and pp_env.set_same_room and pp_env.ui, "page_play set up by Live sync for Time-sync")
fresh(); ask("realtime"); tick()
assert(in_time == false and called("set_in_time")[2] == false, "realtime again: off")
fresh(); ask("timesync"); tick()
assert(called("time_sync")[2] == true and ts_on, "timesync flips it on")
fresh(); ask("timesync on"); tick()
assert(not called("time_sync"), "timesync on while on: nothing")
fresh(); ask("timesync off"); tick()
assert(called("time_sync")[2] == false, "timesync off")
fresh(); ask("hold"); tick()
assert(logged[1]:find("Hold my changes was removed", 1, true), "hold: only said")
fresh(); ask("localmix"); tick()
assert(pext[FRONT][band.SECTION .. "/local_mix"] == "1" and called("begin_local_mix"), "localmix on")
fresh(); picked = nil; ask("localmix"); tick()
assert(pext[FRONT][band.SECTION .. "/local_mix"] == "1" and not called("end_local_mix"), "localmix off, the menu dismissed: stays on")
fresh(); picked = 2; ask("localmix"); tick()
local e = called("end_local_mix")
assert(e and e[6] == true and pext[FRONT][band.SECTION .. "/local_mix"] == "", "localmix off: the studio's mix chosen")
fresh(); ask("claim"); tick()
local c = called("set_claims")
assert(c and table.concat(c[5].tracks, ",") == "Bass,Keys" and c[5].auto["tracks:bass"] == nil and logged[1] == "claimed Bass, Keys", "claim: the selected tracks by part name, by hand")
fresh(); ask("keeplocal"); tick()
assert(called("keep_local") and #called("keep_local")[2] == 2, "keeplocal: the selected tracks")
fresh(); ask("takecontrol"); tick()
assert(called("takecontrol")[2] == DIR .. "/StudioSync - Take control.lua", "takecontrol: its script, which asks as ever")
fresh(); ask("chat hello\tthere"); tick()
local cp = called("chat.post")
assert(cp and cp[3] == b and cp[4] == "hello there", "chat <text>: posted as you, control characters out")
-- an API request, the same way
fresh(); api.request("claim"); tick()
assert(called("set_claims") and ext[api.SECTION .. "/request"] == nil, "an API request: carried out, taken")
fresh(); reaper.SetExtState(api.SECTION, "request", "keeplocal", false); tick()
assert(called("keep_local"), "a request written straight to ExtState (EEL, Python) too")

-- ---- 2. pages: the web view, else the panel -------------------------------------------------------------------------------------------------
local function nav() return band.json_decode(ext[band.SECTION .. "/web nav"] or "null") end
local docked = 0
dock = function(m) assert(m == 1, "opened, never toggled"); docked = docked + 1; return 1 end
fresh(); ask("chat"); tick()
assert(nav().page == "chat" and nav().wake and docked == 1 and ext[band.SECTION .. "/panel show"] == nil, "chat: the web view's Chat")
fresh(); ask("history"); tick()
assert(nav().page == "history" and nav().sub == "changes" and docked == 2, "history: History > Changes")
fresh(); ask("restore v1.json"); tick()
assert(nav().page == "history" and nav().sub == "versions" and ext[band.SECTION .. "/panel show"] == nil, "restore: History > Versions, nothing restored")
dock = function() return -1 end -- (no WebView2 runtime, say)
fresh(); ask("restore v1.json"); tick()
assert(ext[band.SECTION .. "/panel show"] == "restore v1.json" and ran[1] == DIR .. "/StudioSync - Panel.lua", "no web view: the panel's Restore page, as before")
ext[band.SECTION .. "/panel show"] = nil
dock = nil -- (an older extension)
fresh(); ask("chat"); tick()
assert(ext[band.SECTION .. "/panel show"] == "chat" and #ran == 1, "no docked view at all: the panel's Chat")
ext[band.SECTION .. "/panel alive"] = tostring(clock)
fresh(); ask("history"); tick()
assert(ext[band.SECTION .. "/panel show"] == "history" and #ran == 0, "the panel running: told, not started again (that would close it)")
ext[band.SECTION .. "/panel show"], ext[band.SECTION .. "/panel alive"] = nil, nil

-- ---- 3. once only ---------------------------------------------------------------------------------------------------------------------------
fresh(); ask("undo")
paneldo.tick(BACK, cfg, b, DIR)
assert(not called("undo.step") and ext[band.SECTION .. "/panel do"] == "undo", "a tab behind doesn't take it")
tick(); tick()
local n = 0
for _, x in ipairs(calls) do if x[1] == "undo.step" then n = n + 1 end end
assert(n == 1 and ext[band.SECTION .. "/panel do"] == nil, "the tab in front: once, and cleared")
local fh = assert(io.open("StudioSync - Panel.lua", "rb"))
local panel_src = fh:read("a")
fh:close()
assert(not panel_src:find('"panel do"', 1, true) and not panel_src:find("take_request", 1, true) and not panel_src:find('api").pending', 1, true),
  "the panel no longer takes requests, so with it open each still runs once")
assert(panel_src:find('"panel show"', 1, true), "it only shows a page it's asked to")
assert(started_live == 0, "Live sync was running: never started again")

-- ---- 4. refusals ----------------------------------------------------------------------------------------------------------------------------
mode = "admins"
fresh(); ask("claim"); tick()
assert(not called("set_claims") and msgs[1]:find("Admins only here", 1, true), "claim in Admins only, a member: refused, as the panel's")
manage = true
fresh(); ask("claim"); tick()
assert(called("set_claims"), "an admin claims")
mode, manage = "claims", false
for _, t in ipairs(tracks) do t.sel = false end
fresh(); ask("claim"); tick()
assert(not called("set_claims") and msgs[1]:find("Select the tracks", 1, true), "claim with nothing selected: said")
fresh(); ask("keeplocal"); tick()
assert(not called("keep_local") and msgs[1]:find("Select the tracks", 1, true), "keeplocal with nothing selected: said")
fresh(); ask("chat " .. ("x"):rep(600) .. "\nmore"); tick()
assert(#called("chat.post")[4] == 500, "a script's chat: one line, 500 characters")
fresh(); reaper.SetExtState(api.SECTION, "request", "delete everything", false); tick()
assert(#calls == 0 and ext[api.SECTION .. "/request"] == nil and logged[1]:find("which it doesn't do", 1, true), "an unknown verb: refused and said")
-- no studio project in front: Autostart drops a script's request
front = "P9"
fresh(); reaper.SetExtState(api.SECTION, "request", "claim", false)
paneldo.unhomed()
assert(ext[api.SECTION .. "/request"] == nil and logged[1]:find("no studio project is in front", 1, true), "dropped with no studio project in front")
fresh(); reaper.SetExtState(api.SECTION, "request", "claim", false)
front = FRONT
paneldo.unhomed()
assert(ext[api.SECTION .. "/request"] == "claim", "kept for a studio tab in front (its Live sync takes it)")
ext[api.SECTION .. "/request"] = nil
-- the actions start Live sync for a studio tab that has none running, never for another project
ext[band.SECTION .. "/live " .. FRONT] = nil
ask("undo")
assert(started_live == 1, "no Live sync for this tab: started")
api.request("undo")
assert(started_live == 2, "the API's request too")
front = "P9"
ask("undo"); api.request("undo")
assert(started_live == 2, "not for a project that isn't a studio's")
print("ok test_0_61_rt_requests")
