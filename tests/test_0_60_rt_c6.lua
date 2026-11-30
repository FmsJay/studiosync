-- rt-c6 (docs/rt/rt-c6.md; package C6 of docs/rt/remaining-2026-11-29.md): screen-control asks on the strip and the bell (lib/webnotes.lua's
-- "ctl" note, answered the way the panel's bar was: ExtState "share answer", read by lib/webcall.lua asks_tick), Chat with no project open
-- (lib/webroute.lua, lib/weblobby.lua chat_action / chat_tick, lib/page_chat.lua refusing This project and This room there), the lobby's env
-- naming the studio, and the page files' wiring (one event stream per browser, the pill, View only on the top bar, the strip naming the first
-- note, Try from another device, the call's Pop out, a nav that pops a page out). The pages themselves run in tests/rt_c6_browser.mjs.
-- Lua 5.4, from the repo root.
package.path = "lib/?.lua;" .. package.path
local ext, clock, here, front = {}, 1000, 1, "PC"
local published, polls = {}, {}
reaper = setmetatable({
  time_precise = function() return clock end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetProjExtState = function() return 0, "" end,
  EnumProjects = function(i) if i == -1 or i == 0 then return front end end,
  GetProjectName = function() return "Untitled.rpp" end,
  GetPlayStateEx = function() return 0 end,
  CountTracks = function() return 0 end,
  GetOS = function() return "Win64" end,
  RecursiveCreateDirectory = function() return 1 end,
  StudioSync_WebUIPollHere = function() return here end,
  StudioSync_WebUIPublish = function(t, s) published[#published + 1] = { t, s } end,
  StudioSync_WebUIPoll = function() return table.remove(polls, 1) or "" end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() end end end })
local band = require("band")
local logged = {}
band.log = function(s) logged[#logged + 1] = s end
local files = {}
band.read_json = function(p) return files[p] end
band.write_json = function(p, t) files[p] = t end
band.files, band.subdirs, band.bands, band.activity = function() return {} end, function() return {} end, function() return {} end, function() return {} end
band.info = function(root) return { name = root == "C:/Chilio" and "Chilio" or "?", id = "chilio-1" } end
band.songs = function() return {} end
package.loaded.alerts = { send = function() return true end }
package.loaded.api = { event = function() end }
local function K(k) return band.SECTION .. "/" .. k end
local function logged_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end

-- ---- a watcher's ask for control: a note with Allow / Deny, answered through "share answer" ------------------------------------------------
do
  local calls = {}
  package.loaded.claimask = { local_asks = function() return {} end, model = function() return { incoming = {}, waiting = {} } end, web_action = function() end }
  package.loaded.hoptry = { asks = function() return {} end, clip = function(s) return s end }
  package.loaded.suggest = { rows = function() return {}, {} end }
  package.loaded.sync = { room_dir = function() return "R" end, authority = function() return function() return true end, {} end }
  package.loaded.leave = { model = function() return nil end }
  package.loaded.double = { note = function() return nil end }
  package.loaded.rooms = { is_copy = function() return false end, file_of = function() return "" end }
  local tools = require("tools")
  tools.join_list, tools.put_back_note, tools.print_problem_note = function() return {} end, function() return nil end, function() return nil end
  local webcall, webnotes = require("webcall"), require("webnotes")
  local P, J, B = front, { root = "C:/Chilio", user = "James" }, { song = "S", room = "main" }
  local function ctl(m) for _, n in ipairs(m.notes) do if n.kind == "ctl" then return n end end end
  assert(not ctl(webnotes.model(P, J, B)), "no ask: no note")
  assert(webcall.ctl_ask({ call = "ask-0001-abcd", user = "Bo", on = true }, clock), "the sharer's page says it shows an ask")
  local n = ctl(webnotes.model(P, J, B))
  assert(n and n.id == "ask-0001-abcd" and n.text == "Bo asks to control the window you're sharing", "a note on the strip and the bell: " .. tostring(n and n.text))
  assert(#n.buttons == 2 and n.buttons[1].a == "yes" and n.buttons[1].label == "Allow" and n.buttons[2].a == "no" and n.buttons[2].label == "Deny", "Allow / Deny")
  assert(not ctl(webnotes.model(P, J, nil)), "no project in front (Autostart's page): none")
  -- (another device: refused before anything is written)
  assert(webnotes.action(P, J, B, { kind = "ctl", id = "ask-0001-abcd", answer = "yes" }, false):find("on the computer itself", 1, true), "a page on another device is refused")
  assert(ext[K("share answer")] == nil, "and nothing is written")
  assert(webnotes.action(P, J, B, { kind = "ctl", id = "ask-0001-abcd", answer = "maybe" }, true) == nil and ext[K("share answer")] == nil, "an answer not offered: nothing")
  assert(webnotes.action(P, J, B, { kind = "ctl", id = "ask-9999-zzzz", answer = "yes" }, true):find("has gone", 1, true) and ext[K("share answer")] == nil, "an ask that isn't shown: nothing")
  assert(webnotes.action(P, J, nil, { kind = "ctl", id = "ask-0001-abcd", answer = "yes" }, true):find("needs this studio project", 1, true), "it needs Live sync's project")
  assert(webnotes.action(P, J, B, { kind = "ctl", id = "ask-0001-abcd", answer = "no" }, true) == nil, "Deny from this computer's page")
  local a = band.json_decode(ext[K("share answer")])
  assert(a.call == "ask-0001-abcd" and a.yes == false, "written where the panel's bar wrote it: { call, yes = false }")
  webcall.asks_tick(clock, 1800000000)
  assert(ext[K("share answer")] == nil and #webcall.ctl_asks(clock) == 0, "Live sync takes the answer and the ask goes")
  local model = webcall.model({ user = "James", dev = "DEV" }, 1800000000, false)
  local found
  for _, x in ipairs(model.answers or {}) do if x.call == "ask-0001-abcd" then found = x end end
  assert(found and found.yes == false, "the sharer's page gets the answer in the rtc model (call.js acts on it)")
  webcall.ctl_ask({ call = "ask-0002-abcd", user = "Bo", on = true }, clock)
  assert(webnotes.action(P, J, B, { kind = "ctl", id = "ask-0002-abcd", answer = "yes" }, true) == nil and band.json_decode(ext[K("share answer")]).yes == true, "Allow: yes = true")
  clock = clock + webcall.ASK_FOR + 1
  assert(not ctl(webnotes.model(P, J, B)), "an ask the page stopped renewing goes by itself")
  ext[K("share answer")] = nil
  for _, m in ipairs({ "claimask", "hoptry", "suggest", "sync", "leave", "double", "rooms", "tools", "webnotes" }) do package.loaded[m] = nil end
end

-- ---- Chat with no project: the route, the refusals, the studio's chat built while it's shown ------------------------------------------------
local webroute, weblobby = require("webroute"), require("weblobby")
local cfg = { root = "C:/Chilio", user = "James" }
do
  assert(webroute.rule("chat", false) == "run" and webroute.rule("chat", true) == "run", "chat runs with no project")
  -- the real page_chat: This project and This room refused with no project, Studio's chat written
  package.loaded.groups = { may_manage = function() return false end, role = function() return "owner" end }
  local chat = require("page_chat")
  local b = { room = "main" }
  assert(chat.web_action(cfg, b, { scope = "song", text = "hello" }, true):find("need a studio project open", 1, true), "This project: refused with no project")
  assert(chat.web_action(cfg, b, { scope = "room", todo = "tune it" }, true):find("need a studio project open", 1, true), "This room: refused")
  assert(chat.web_action(cfg, b, { scope = "song", want = "song", seen = true }, true) == nil, "a look at This project: nothing said, nothing done")
  local n = 0
  for _ in pairs(files) do n = n + 1 end
  assert(n == 0, "nothing written for any of those")
  assert(chat.web_action(cfg, b, { scope = "band", text = "studio hello" }, true) == nil, "Studio's chat takes a message")
  local wrote
  for p, t in pairs(files) do if p:find("C:/Chilio/_band/chat/msgs/", 1, true) and t.text == "studio hello" then wrote = t end end
  assert(wrote and wrote.user == "James" and wrote.room == "main", "into the studio's own chat folder")
  -- through the router, with the want noted for Autostart's tick
  local acted
  package.loaded.page_chat = { web_action = function(c, bb, a, h) acted = { c = c, b = bb, a = a, here = h }; return nil end,
    web_tick = function(c, bb, publish) publish("chat_index", { me = c.user }) end,
    read = function(_, _, sc) return { msgs = { { text = "hi " .. sc, user = "Bo", time = "t", file = "C:/x/20261130-101010-Bo-1.json" } }, todo = {}, links = {} } end,
    where_label = function() return nil end }
  local c = { proj = front, cfg = cfg, b = b, url = "http://127.0.0.1:47281/" }
  here = 0
  webroute.run('{"topic":"chat","want":"band","scope":"band"}', c)
  assert(acted and acted.c == cfg and acted.b == b and acted.a.want == "band" and acted.here == false, "the router hands it to page_chat with the page's here")
  here = 1
  published = {}
  local function pub(t, v) published[#published + 1] = { t, v } end
  weblobby.chat_tick(cfg, b, pub, clock)
  local got = {}
  for _, x in ipairs(published) do got[x[1]] = x[2] end
  assert(got.chat_index and got.chat_band and got.chat_band.msgs[1].text == "hi band", "while Studio is shown: the conversation list and the studio's chat")
  published = {}
  weblobby.chat_tick(cfg, b, pub, clock + 0.5)
  assert(#published == 1 and published[1][1] == "chat_index", "not again within CHAT_EVERY")
  published = {}
  weblobby.chat_tick(cfg, b, pub, clock + weblobby.LOOK_GRACE + 5)
  for _, x in ipairs(published) do assert(x[1] ~= "chat_band", "nobody shows it any more: not built") end
  -- a failure is said once, not every second
  package.loaded.page_chat.web_tick = function() error("boom") end
  logged = {}
  weblobby.chat_tick(cfg, b, pub, clock + 100)
  weblobby.chat_tick(cfg, b, pub, clock + 101)
  local said = 0
  for _, l in ipairs(logged) do if l:find("boom", 1, true) then said = said + 1 end end
  assert(said == 1, "a chat error in the lobby is said once")
  package.loaded.page_chat = nil
end

-- ---- the lobby's env names the studio (Chat's tab shows) ------------------------------------------------------------------------------------
do
  package.loaded.groups = { role = function() return "owner" end }
  package.loaded.loadguard = { busy = function() return false end }
  package.loaded.histhear = { is_point = function() return false end }
  weblobby.live_studios = function() return { { root = "C:/Chilio", name = "Chilio" } } end
  local env = weblobby.env(front, cfg)
  assert(env.studio == "Chilio" and env.front and env.front.project == nil and not env.front.live, "env: the studio shown, no project, not live")
  assert(weblobby.env(front, nil).studio == nil, "no studio known: none")
end

-- ---- the page files' wiring --------------------------------------------------------------------------------------------------------------
do
  local function read(p) local f = assert(io.open(p, "rb")); local s = f:read("a"); f:close(); return s end
  local app, tabs, shell, notes, call, tryfx, chatjs = read("lib/webui/app.js"), read("lib/webui/tabs.js"), read("lib/webui/shell.js"), read("lib/webui/notes.js"),
    read("lib/webui/call.js"), read("lib/webui/tryfx.js"), read("lib/webui/chat.js")
  assert(app:find("navigator.locks.request('studiosync-events'", 1, true) and app:find("new BroadcastChannel('studiosync-events')", 1, true), "app.js: one stream per browser, elected by a Web Lock, shared over a channel")
  assert(app:find("m.t === 'hi'", 1, true) and app:find("SOLO_AFTER", 1, true) and app:find("} else if (window.EventSource) {", 1, true), "app.js: a new page asks for everything, a quiet stream page is replaced, no locks: a stream per page")
  assert(app:find("Sync off: no studio project open here", 1, true) and app:find("t.env.front.live", 1, true), "app.js: the pill reads env.front.live")
  assert(tabs:find("ssStream.shared ? 7 : 5", 1, true) and not tabs:find("'plugins/try': HERE", 1, true), "tabs.js: seven pages with a shared stream; Try shows on another device")
  assert(tabs:find("n.pop === true && canPop(r)", 1, true), "tabs.js: a nav can pop a page out")
  assert(tabs:find("locks.request('studiosync-page-' + pid", 1, true) and tabs:find("locks.query()", 1, true), "tabs.js: pages counted by their held locks, not by answers in time (c6 e2)")
  assert(shell:find("function viewOnly()", 1, true) and shell:find("ssviewonly", 1, true) and shell:find("ssNotes.first", 1, true) and shell:find("T.env.front.live", 1, true), "shell.js: View only on the top bar, the strip names the first note, Sync on only while a Live sync answers")
  assert(notes:find("first: () => asks().find(answerable)", 1, true), "notes.js: the first note that needs an answer")
  assert(call:find("f.popB.hidden = !canPop()", 1, true) and call:find("addEventListener('ss-win'", 1, true) and shell:find("new CustomEvent('ss-win')", 1, true), "call.js: a watched share's Pop out shows once the REAPER window says it opens pop-outs")
  assert(tryfx:find("const remote = (window.ssEnv || {}).where === 'remote'", 1, true) and tryfx:find("...(remote ? [] : [", 1, true), "tryfx.js: another device gets the knobs, not Try, Add, Print or Stop")
  assert(chatjs:find("sc === 'band' || !noProject()", 1, true) and chatjs:find("e.front && !e.front.project", 1, true), "chat.js: Studio only with no project")
end

print("ok")
