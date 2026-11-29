-- The web view's notes (lib/webnotes.lua, rt-notes; WP2 of docs/rt/rt-parity.md): what the bell and the strip show, built from what the panel's
-- bars read; each answer going through the panel bar's own call (tools.join_press, tools.put_back_press, tools.print_problem_answer,
-- suggest.press, claimask.web_action, hoptry.allow / refuse, double.press, paneldo.run, leave.start / leave.press); a page on another device
-- refused before any of them; Let <device> in's second step done by Autostart (tools.join_tick) from a press made elsewhere; the toast's pick.
package.path = "lib/?.lua;" .. package.path
local ext, pext, clock, T = {}, {}, 1000, 1800000000
local real_time = os.time
os.time = function(t) if t then return real_time(t) end return T end
local front = "PC"
reaper = setmetatable({
  time_precise = function() return clock end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetProjExtState = function(p, s, k) return 1, pext[tostring(p) .. "/" .. s .. "/" .. k] or "" end,
  EnumProjects = function(i) if i == -1 then return front end return nil end,
  GetOS = function() return "Win64" end,
  GetMousePosition = function() return 0, 0 end,
  GetTrack = function() return "track0" end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() end end end })
local band = require("band")
local logged = {}
band.log = function(s) logged[#logged + 1] = s end
band.read_json, band.write_json = function() return nil end, function() end
band.files, band.listing, band.bands = function() return {} end, function() return {} end, function() return {} end
band.activity = function() return {} end
package.loaded.alerts = { send = function() return true end }
-- (the studio's own modules the answers reach, stood in for: what they were asked is recorded)
local calls = {}
local function spy(name, ret) return function(...) calls[#calls + 1] = { name, ... }; return ret end end
package.loaded.services = { join_asks = function() return calls.asking or {} end, share_folder = spy("share_folder", true), add_device = spy("add_device", true),
  dismiss_pending = spy("dismiss_pending") }
package.loaded.removal = { invites = function() return {} end, invite_for = function() return nil end, DAY = 86400, when = function() return "tomorrow" end,
  let_in = spy("removal.let_in"), guest = spy("removal.guest"), who_was = function() return nil end }
package.loaded.access = { set = spy("access.set"), clear = spy("access.clear") }
package.loaded.groups = { edit = function() end, may_manage = function() return true end }
package.loaded.sync = { room_dir = function(_, s, r) return "R/" .. s .. "/rooms/" .. r end,
  authority = function() return function(_, name) return name ~= "Theirs" end, { mode = "everyone", driver = "Bo" } end }
local tools, webnotes, suggest, claimask, leave, double = require("tools"), require("webnotes"), require("suggest"), require("claimask"), require("leave"), require("double")
local hoptry = { asks = function() return calls.tries or {} end, clip = function(s) return s end, allow = spy("hoptry.allow", "allowed"), refuse = spy("hoptry.refuse", "refused") }
package.loaded.hoptry = hoptry
package.loaded.paneldo = { run = spy("paneldo.run"), claim = spy("paneldo.claim") }
package.loaded.mirror = { use_mine = spy("mirror.use_mine", "put yours back") }
package.loaded.rooms = { is_copy = function() return calls.copy == true end, file_of = function() return calls.file or "" end, from_backup = spy("rooms.from_backup", nil) }
local J, B, P = { root = "R", user = "James" }, { song = "S", room = "main" }, front
local function K(k) return band.SECTION .. "/" .. k end
local function called(name) for _, c in ipairs(calls) do if c[1] == name then return c end end end
local function reset() for i = #calls, 1, -1 do calls[i] = nil end end
local function kinds(m) local t = {} for _, n in ipairs(m.notes) do t[#t + 1] = n.kind end return table.concat(t, ",") end
local function find(m, kind) for _, n in ipairs(m.notes) do if n.kind == kind then return n end end end
local function answers(n) local t = {} for _, b in ipairs(n.buttons or {}) do t[#t + 1] = b.a end return table.concat(t, ",") end

-- ---- nothing to say: no notes; the topic says Undo / Redo and Sync and exit are there with a song ---------------------------------------------
local m = webnotes.model(P, J, B)
assert(#m.notes == 0 and m.undo == true and m.leave == nil, "nothing: no notes, Undo there, no Sync and exit box")
assert(webnotes.model(P, J, nil).undo == nil, "no project (Autostart's page): no Undo / Redo")

-- ---- every kind, from what the panel's bars read ------------------------------------------------------------------------------------------------
claimask.local_asks = function() return { { kind = "undo", id = "77", text = "Undo: Bee's Keys?", till = T + 20 } } end
claimask.model = function() return { incoming = { { id = "q1", from = "Bo", what = "Bass", till = T + 25 } }, waiting = { { to = "Ann", what = "Keys", till = T + 10 } } } end
calls.tries = { { token = 42, user = "Bo", key = "VST3: Pro-Q 3" } }
ext[K("join asks")] = band.json_encode({ { key = "DEV1chilio", id = "DEV1AAAAAAA", name = "Ann's PC", folder = "chilio", band = "Chilio", root = "R",
  text = "Ann's PC's computer wants to join Chilio.", guest = "tomorrow" } })
local sug = { id = "s1", from = "Bo", owner = "James", oids = { "o1" }, names = { "Bass" }, changes = 1, time = "2026-11-29T10:00:00Z" }
local mine_s = { id = "s2", from = "James", owner = "Ann", oids = { "o2" }, names = { "Keys" }, adds = 1 }
suggest.rows = function() return { sug }, { mine_s } end
band.set_ext_json(band.SECTION, "put back", { text = "your edit to Drums was put back", song = "S", at = T - 5, claim = "Drums", mine = { { name = "Drums" } } }, false)
band.set_ext_json(band.SECTION, "print problem", { text = "Bass's print failed", at = T - 60, n = 2 }, false)
band.set_ext_json(band.SECTION, double.STATE, { state = "recording", text = "Guitar, lossless" }, false)
ext[K("removed from")] = "You were taken out of Chilio."
m = webnotes.model(P, J, B)
assert(kinds(m) == "local,claim,try,claimwait,join,suggest,putback,suggestwait,print,double,removed", "every kind, asks that run out first: " .. kinds(m))
assert(answers(find(m, "local")) == "yes,no" and find(m, "local").id == "undo:77" and find(m, "local").till == T + 20, "Undo's ask: Yes / No, its time")
assert(answers(find(m, "claim")) == "release,keep" and find(m, "claim").text == "Bo wants to edit Bass", "a claim ask: Release / Keep")
assert(answers(find(m, "try")) == "allow,deny" and find(m, "try").id == "42", "a try ask: Allow / Deny, by its token")
assert(not find(m, "claimwait").buttons, "your own ask waiting: words only")
assert(answers(find(m, "join")) == "let,guest,skip" and find(m, "join").buttons[1].label == "Let Ann's PC in" and find(m, "join").buttons[2].label == "Guest until tomorrow", "Let <device> in, Guest until, Not my collaborator")
assert(answers(find(m, "suggest")) == "accept,decline" and find(m, "suggest").text:find("Bo's edit touches your parts", 1, true), "a suggestion: Accept / Decline")
assert(answers(find(m, "suggestwait")) == "withdraw", "yours waiting: Withdraw")
local pbn = find(m, "putback")
assert(answers(pbn) == "ok,claim,mine" and not pbn.buttons[3].off and pbn.text == "your edit to Drums was put back", "edits put back: OK, Claim, Use mine")
assert(find(m, "print").text == "Bass's print failed  (2 print problems lately)" and answers(find(m, "print")) == "ok,retry", "print problem: OK / Try again")
assert(find(m, "double").text == "Recording your part in full quality" and answers(find(m, "double")) == "press", "full-quality copy: its button")
assert(find(m, "removed").text == "You were taken out of Chilio." and not find(m, "removed").buttons, "removed from the studio: words only")
band.set_ext_json(band.SECTION, "put back", { text = "x", song = "S", at = T - 5, mine = { { name = "Theirs" } } }, false)
assert(find(webnotes.model(P, J, B), "putback").buttons[2].off == true, "Use mine greyed when it's theirs to change (sync.authority's can)")
band.set_ext_json(band.SECTION, "put back", { text = "other song", song = "Other", at = T - 5 }, false)
assert(not find(webnotes.model(P, J, B), "putback"), "another song's put-back isn't this tab's")
band.set_ext_json(band.SECTION, "put back", { text = "your edit to Drums was put back", song = "S", at = T - 5, claim = "Drums", mine = { { name = "Drums" } } }, false)
local lm = webnotes.model(P, J, nil)
assert(kinds(lm) == "join,print,double,removed", "no project in front (Autostart): only what needs none: " .. kinds(lm))

-- ---- a page on another device: refused, before any model call ----------------------------------------------------------------------------------
reset()
local before = ext[K("print problem")]
for _, a in ipairs({ { kind = "local", id = "undo:77", answer = "yes" }, { kind = "claim", id = "q1", answer = "release" }, { kind = "try", id = "42", answer = "allow" },
    { kind = "join", id = "DEV1chilio", answer = "let" }, { kind = "suggest", id = "s1", answer = "accept" }, { kind = "suggestwait", id = "s2", answer = "withdraw" },
    { kind = "putback", id = tostring(T - 5), answer = "mine" }, { kind = "print", id = "print", answer = "retry" }, { kind = "double", answer = "press" },
    { kind = "copied", id = "S", answer = "mine", sure = true }, { kind = "undo", answer = "undo" }, { kind = "leave", answer = "start" } }) do
  local said = webnotes.action(P, J, B, a, false)
  assert(said and said:find("on the computer itself", 1, true), a.kind .. " from another device: refused (" .. tostring(said) .. ")")
  assert(webnotes.action(P, J, B, a, nil):find("on the computer itself", 1, true), a.kind .. ": no way to tell where it came from, refused")
end
assert(#calls == 0 and ext[K("print problem")] == before and leave.job == nil and ext[K("join lets")] == nil, "nothing was called, written or started")

-- ---- not an answer a note offers: nil, nothing done -----------------------------------------------------------------------------------------------
for _, a in ipairs({ { kind = "print", answer = "delete" }, { kind = "nope", answer = "ok" }, { kind = "print" }, { kind = "join", id = 5, answer = "let" },
    { kind = "join", id = string.rep("x", 201), answer = "let" }, { kind = "leave", answer = "rm -rf" } }) do
  assert(webnotes.action(P, J, B, a, true) == nil, "not offered: " .. tostring(a.kind) .. "/" .. tostring(a.answer))
end
assert(#calls == 0, "and nothing called")
assert(webnotes.action(P, J, nil, { kind = "undo", answer = "undo" }, true):find("project in front", 1, true), "a project's answer with none in front: said, not done")

-- ---- each answer through the panel bar's own call ------------------------------------------------------------------------------------------------
-- claim and local asks: claimask.web_action, as the claimask topic and play.js send them
local real_web = claimask.web_action
claimask.web_action = function(cfg, b, o, proj, here) calls[#calls + 1] = { "claimask.web_action", o, here }; return "answered" end
assert(webnotes.action(P, J, B, { kind = "claim", id = "q1", answer = "keep" }, true) == "answered")
local c = called("claimask.web_action")
assert(c[2].id == "q1" and c[2].answer == "keep" and c[3] == true, "Keep: claimask.web_action { id, answer }, here")
reset()
webnotes.action(P, J, B, { kind = "local", id = "undo:77", answer = "yes" }, true)
c = called("claimask.web_action")
assert(c[2].ask == "undo" and c[2].id == "77" and c[2].yes == true, "Undo's Yes: claimask.web_action { ask, id, yes }")
claimask.web_action = real_web
-- try: hoptry.allow / refuse with the token
reset()
assert(webnotes.action(P, J, B, { kind = "try", id = "42", answer = "allow" }, true) == "allowed" and called("hoptry.allow")[2] == 42, "Allow: hoptry.allow(42)")
assert(webnotes.action(P, J, B, { kind = "try", id = "42", answer = "deny" }, true) == "refused" and called("hoptry.refuse")[3] == 42, "Deny: hoptry.refuse(cfg, 42)")
assert(webnotes.action(P, J, B, { kind = "try", id = "x", answer = "allow" }, true) == nil, "a token that isn't a number: nothing")
-- join: only an ask Autostart listed, through tools.join_press -> let_in
reset()
assert(webnotes.action(P, J, nil, { kind = "join", id = "SOMEONEELSE", answer = "let" }, true):find("gone", 1, true) and #calls == 0, "a device the list doesn't have: nothing shared")
ext[K("user")] = "James"
assert(webnotes.action(P, J, nil, { kind = "join", id = "DEV1chilio", answer = "let" }, true) == nil, "Let in, with no project in front")
c = called("share_folder")
assert(c and c[2] == "chilio" and c[3] == "DEV1AAAAAAA", "Let in: services.share_folder(folder, device), as the panel's button")
assert(#tools.join_list() == 0, "and the ask drops out of the list at once (just let in)")
clock = clock + 41
reset()
webnotes.action(P, J, nil, { kind = "join", id = "DEV1chilio", answer = "guest" }, true)
assert(called("share_folder") and called("removal.guest"), "Guest until: let in as a guest (removal.guest)")
clock = clock + 41
reset()
webnotes.action(P, J, nil, { kind = "join", id = "DEV1chilio", answer = "skip" }, true)
assert(called("dismiss_pending")[2] == "DEV1AAAAAAA" and not called("share_folder") and band.ext_json(band.SECTION, "join skipped").DEV1AAAAAAA, "Not my collaborator: skipped and dismissed, nothing shared")
assert(#tools.join_list() == 0, "a skipped device isn't listed")
ext[K("join skipped")] = nil
-- suggestions: suggest.press -> suggest.answer
local answered = {}
suggest.answer = function(_, h, me, ans) answered[#answered + 1] = h.id .. ":" .. ans .. ":" .. me end
suggest.accept = function() return 0, 0, 1, { "o1" }, 0 end
reset()
assert(webnotes.action(P, J, B, { kind = "suggest", id = "s1", answer = "accept" }, true):find("wasn't accepted", 1, true) and #answered == 0, "Accept that lands nothing: not answered, the reason said")
suggest.accept = function() return 1, 0, 0, {}, 0 end
assert(webnotes.action(P, J, B, { kind = "suggest", id = "s1", answer = "accept" }, true) == nil and answered[1] == "s1:accepted:James", "Accept: suggest.accept then answered accepted")
assert(webnotes.action(P, J, B, { kind = "suggest", id = "s1", answer = "decline" }, true) == nil and answered[2] == "s1:declined:James", "Decline")
assert(webnotes.action(P, J, B, { kind = "suggestwait", id = "s2", answer = "withdraw" }, true) == nil and answered[3] == "s2:withdrawn:James", "Withdraw yours")
assert(webnotes.action(P, J, B, { kind = "suggestwait", id = "s1", answer = "withdraw" }, true):find("already", 1, true) and #answered == 3, "Withdraw on one that isn't yours: not found")
assert(webnotes.action(P, J, B, { kind = "suggest", id = "s2", answer = "decline" }, true):find("already", 1, true), "Decline one waiting on someone else: not found")
-- put back: tools.put_back_press with mirror.use_mine and paneldo.claim
reset()
assert(webnotes.action(P, J, B, { kind = "putback", id = "old", answer = "ok" }, true):find("gone", 1, true) and ext[K("put back")], "an old note's answer: nothing")
assert(webnotes.action(P, J, B, { kind = "putback", id = tostring(T - 5), answer = "mine" }, true) == "put yours back", "Use mine")
c = called("mirror.use_mine")
assert(c and c[4] == "S" and c[6][1].name == "Drums" and c[7].driver == "Bo" and c[7].mode == "everyone" and ext[K("put back")] == nil, "mirror.use_mine with the panel's opts; the note cleared")
band.set_ext_json(band.SECTION, "put back", { text = "t", song = "S", at = T - 5, claim = "Drums", mine = { { name = "Theirs" } } }, false)
reset()
assert(webnotes.action(P, J, B, { kind = "putback", id = tostring(T - 5), answer = "mine" }, true):find("theirs to change", 1, true) and not called("mirror.use_mine") and ext[K("put back")], "Use mine on theirs: refused, as the greyed button")
assert(webnotes.action(P, J, B, { kind = "putback", id = tostring(T - 5), answer = "claim" }, true):find("Drums is yours now", 1, true), "Claim Drums")
assert(called("paneldo.claim")[4][1] == "Drums" and ext[K("put back")] == nil, "through paneldo.claim, the note cleared")
band.set_ext_json(band.SECTION, "put back", { text = "t", song = "S", at = T - 5 }, false)
webnotes.action(P, J, B, { kind = "putback", id = tostring(T - 5), answer = "ok" }, true)
assert(ext[K("put back")] == nil, "OK hides it")
-- print problem: tools.print_problem_answer
webnotes.action(P, J, nil, { kind = "print", id = "print", answer = "retry" }, true)
assert(ext[K("print problem")] == nil and ext[K("prints retry")] == tostring(T), "Try again: prints retry written, the note gone")
band.set_ext_json(band.SECTION, "print problem", { text = "x", at = T }, false)
ext[K("prints retry")] = nil
webnotes.action(P, J, nil, { kind = "print", id = "print", answer = "ok" }, true)
assert(ext[K("print problem")] == nil and ext[K("prints retry")] == nil, "OK: only hidden")
-- full-quality copy: double.press
webnotes.action(P, J, B, { kind = "double", id = "recording", answer = "press" }, true)
assert(ext[K(double.CMD)] == "1", "recording: Add it now writes the command Live sync takes")
band.set_ext_json(band.SECTION, double.STATE, { state = "done", text = "3 parts added (lined up)", till = T + 30 }, false)
assert(double.note().label == "3 parts added", "after: the summary's first words")
webnotes.action(P, J, B, { kind = "double", id = "done", answer = "press" }, true)
assert(double.note() == nil, "Hide: the summary goes")
-- Undo / Redo: paneldo.run, which asks (the ask is a "local" note)
reset()
webnotes.action(P, J, B, { kind = "undo", answer = "redo" }, true)
c = called("paneldo.run")
assert(c and c[2] == P and c[4] == B and c[5] == "redo", "Redo: paneldo.run(proj, cfg, b, 'redo')")
-- Sync and exit: leave.start, then the box's buttons through leave.press
leave.is_backup = function() return false end
band.synced_elsewhere = function() return false end
assert(webnotes.action(P, J, B, { kind = "leave", answer = "start" }, true):find("Sync and exit", 1, true) and leave.job and leave.job.step == "save", "Sync and exit: leave.start")
local lmod = webnotes.model(P, J, B).leave
assert(lmod and table.concat(lmod.buttons, ",") == "Stop waiting,Cancel" and lmod.words == "Saving", "its box: words and buttons")
assert(webnotes.action(P, J, B, { kind = "leave", answer = "Quit REAPER" }, true):find("isn't offered", 1, true) and leave.job, "Quit isn't offered while it runs: refused")
webnotes.action(P, J, B, { kind = "leave", answer = "Stop waiting" }, true)
assert(leave.job.finished and leave.job.stopped == "save" and table.concat(webnotes.model(P, J, B).leave.buttons, ",") == "Close this project,Quit REAPER,Stay", "Stop waiting: finished, Close / Quit / Stay")
webnotes.action(P, J, B, { kind = "leave", answer = "Stay" }, true)
assert(leave.job == nil and webnotes.model(P, J, B).leave == nil, "Stay: the box goes")
-- copied project: Open as a side room, Just look, Make this my project (asked first)
calls.copy = true
assert(not find(webnotes.model(P, J, nil), "copied"), "a tab that isn't a studio's: no note")
pext[P .. "/" .. band.SECTION .. "/song"] = "S"
local cm = find(webnotes.model(P, J, nil), "copied")
assert(cm and answers(cm) == "room,look", "a backup in front: Open as a side room / Just look")
assert(cm.text:find("backup or autosave of 'S'", 1, true), "its words: " .. tostring(cm.text))
ext[K("live " .. P)] = tostring(clock)
assert(not find(webnotes.model(P, J, nil), "copied"), "Live sync runs in it: not a backup's note")
ext[K("live " .. P)] = nil
reset()
assert(webnotes.action(P, J, nil, { kind = "copied", id = "S", answer = "room" }, true):find("couldn't open", 1, true) and called("rooms.from_backup"), "Open as a side room: rooms.from_backup (here it failed, and says so)")
webnotes.action(P, J, nil, { kind = "copied", id = "S", answer = "look" }, true)
cm = find(webnotes.model(P, J, nil), "copied")
assert(cm and #cm.buttons == 0 and cm.more:find("save it under a name", 1, true), "Just look: unsaved, only the words")
calls.file = "C:/x/S backup.rpp"
cm = find(webnotes.model(P, J, nil), "copied")
assert(answers(cm) == "mine" and cm.ask:find("Sync this copy", 1, true), "saved: Make this my project, with the panel's question")
local started
band.start_live = function(d) started = d end
assert(webnotes.action(P, J, nil, { kind = "copied", id = "S", answer = "mine" }, true):find("wasn't sure", 1, true) and not started, "without sure: nothing")
assert(webnotes.action(P, J, nil, { kind = "copied", id = "S", answer = "mine", sure = true }, true):find("syncing this copy", 1, true) and started, "sure: Live sync started for it")
calls.copy = false

-- ---- Let <device> in's second step: Autostart (tools.join_tick), from a press made in another script --------------------------------------------
ext[K("join lets")] = nil
reset()
calls.asking = { { id = "DEV2BBBBBBB", name = "Bo's Mac", address = "x" } } -- (a computer that isn't in Syncthing yet: Let in lets it connect)
tools.join_tick()
assert(#tools.join_list() == 1 and tools.join_list()[1].text:find("asking to join a studio of yours", 1, true), "Autostart lists the device ask for the web")
assert(tools.join_answer("DEV2BBBBBBB", "guest") and called("add_device"), "Guest until on the device ask: Syncthing adds the device")
assert(band.ext_json(band.SECTION, "join lets").dev.DEV2BBBBBBB == "guest", "and notes (in ExtState, for Autostart) that its studio follows as a guest")
reset()
clock = clock + 41
calls.asking = { { id = "DEV2BBBBBBB", name = "Bo's Mac", folder = "chilio", band = "Chilio", root = "R" } } -- (now it asks for the studio)
tools.join_tick()
assert(called("share_folder") and called("removal.guest"), "Autostart lets it into the studio by itself, as a guest, with no second press and no panel")
assert(band.ext_json(band.SECTION, "join lets").dev.DEV2BBBBBBB == nil and #tools.join_list() == 0, "the press is spent, nothing left to ask")

-- ---- the toast: the panel's pick (tools.toast_pick), the time off, an error in words -------------------------------------------------------------
assert(webnotes.toast_tick({ "10:00 old line" }, T) == nil, "the first look only notes where the log is")
local t = webnotes.toast_tick({ "10:01 claimed Bass", "10:00 old line" }, T)
assert(t and t.text == "claimed Bass" and t.at == T, "a new line: its words, without the time")
assert(webnotes.toast_tick({ "10:01 3 change(s) went to the others", "10:01 claimed Bass", "10:00 old line" }, T + 1).text == "claimed Bass", "a routine count doesn't push out what's being said")
t = webnotes.toast_tick({ "10:02 mirror sync: boom", "10:01 3 change(s) went to the others" }, T + 10)
assert(t.text:find("^Something went wrong while syncing"), "an error from inside the sync: in words (" .. t.text .. ")")

-- ---- the toast on the topic only while it's said, by the server's clock (a page's own clock is never asked: the laptop's page ran 6.6 s
-- ahead in the live checks and dropped every toast, 0.66.6); a new one goes at once, not at the next build ---------------------------------------
assert(webnotes.toast_shown({ id = 1, at = T }, T + 5).id == 1 and webnotes.toast_shown({ id = 1, at = T }, T + 6) == nil and webnotes.toast_shown(nil, T) == nil, "said for 6 s by this computer's clock")
webnotes._reset()
local pubs = {}
local function publish(topic, v) if topic == "notes" then pubs[#pubs + 1] = v end end
local logl = { "10:00 old" }
band.activity = function() return logl end
webnotes.tick(P, J, B, publish, clock, true)
local n0 = #pubs
assert(n0 == 1 and pubs[1].toast == nil, "the first build: no toast (where the log is, noted)")
logl = { "10:01 LV toast line", "10:00 old" }
webnotes.tick(P, J, B, publish, clock + 0.1, true) -- (well inside the half second between builds)
assert(#pubs == 2 and pubs[2].toast and pubs[2].toast.text == "LV toast line", "a new toast is published at once")
webnotes.tick(P, J, B, publish, clock + 0.2, true)
assert(#pubs == 2, "and the builds go back to their pace")
T = T + 7
webnotes.tick(P, J, B, publish, clock + 1, true)
assert(pubs[#pubs].toast == nil, "after 6 s the topic has no toast")

-- ---- the panel's toast: an error from the sync in words, past the log line's "HH:MM " (its patterns never matched before) -------------------------
local drawn
local ImGui = setmetatable({ GetContentRegionAvail = function() return 10000 end, CalcTextSize = function(_, s) return #s end, DrawList_AddText = function(_, _, _, _, s) drawn = s end },
  { __index = function() return function() return 0 end end })
package.loaded.theme = { TOAST = 0 }
tools.toast_show({}, ImGui, "10:02 mirror sync: boom")
assert(drawn and drawn:find("^Something went wrong while syncing"), "the panel's toast says it in words: " .. tostring(drawn))
tools.toast_show({}, ImGui, "10:03 claimed Bass")
assert(drawn == "claimed Bass", "an ordinary line as it was: " .. tostring(drawn))

print("ok rt-notes: every note kind built from the bars' state, each answer through the panel's own call, another device refused, join's second step in Autostart")
