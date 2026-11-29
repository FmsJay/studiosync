-- Chat and History leftovers in the web view (rt-chathist, WP5 of docs/rt/rt-parity.md): Note at cursor / on the selected take, Like, resolve,
-- Go and the Everyone filter (lib/page_chat.lua web_action, through chat.mark / resolve / go / set_only, which the panel calls too); History's
-- Open in side room / Fork from here (lib/webrestore.lua through page_restore's R.open_at), since-last-here and the last session; Mixes'
-- client review links (lib/webmixes.lua); Rooms' per-change Bring into ticks and Send selected's count (lib/webrooms.lua); Who's away
-- (lib/websession.lua offline, decision D9). Every new action that changes anything is refused from another device (StudioSync_WebUIPollHere
-- ~= 1) before any call; the rest go through the spied model functions. Then the panel's and the pages' wiring. GPL-3.0-or-later.
package.path = "lib/?.lua;" .. package.path
local ext, here, clock = {}, 1, 1000
local cursor, sel_item, edit_at = 12.5, nil, nil
local loop = { 0, 0 }
reaper = setmetatable({
  time_precise = function() return clock end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetProjExtState = function() return 1, "" end,
  EnumProjects = function(i) if i == -1 then return "PROJ" end end,
  GetOS = function() return "Win64" end,
  StudioSync_WebUIPollHere = function() return here end,
  GetCursorPositionEx = function() return cursor end,
  GetSet_LoopTimeRange2 = function() return loop[1], loop[2] end,
  GetSelectedMediaItem = function() return sel_item end,
  GetActiveTake = function(it) return it and "TK" or nil end,
  GetMediaItemInfo_Value = function(_, k) if k == "D_POSITION" then return 10 end if k == "D_LENGTH" then return 8 end return 0 end,
  GetMediaItem_Track = function() return "TR" end,
  GetTrackName = function() return true, "Bass" end,
  SetEditCurPos2 = function(_, pos) edit_at = pos end,
  CountSelectedMediaItems = function() return 3 end,
  format_timestr_pos = function(pos) return string.format("%d.1.00", math.floor(pos / 2) + 1) end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() end end end })
local band = require("band")
local logged, files, written, removed = {}, {}, {}, {}
band.log = function(s) logged[#logged + 1] = s end
band.msg = function(s) logged[#logged + 1] = "MSG " .. s end
band.write_json = function(p, t) written[#written + 1] = { p, t }; files[p] = t end
band.read_json = function(p) return files[p] end
band.files = function(dir) local out = {} for p in pairs(files) do local d, f = p:match("^(.*)/([^/]+)$"); if d == dir then out[#out + 1] = f end end table.sort(out); return out end
band.take_id = function(tk) return tk == "TK" and "James-20261129-120000Z-1" or nil end
band.take_ext = function() return "" end
band.find_take = function(_, id) return id == "James-20261129-120000Z-1" and "IT" or nil end
local real_remove = os.remove
os.remove = function(p) removed[#removed + 1] = p; return nil end
local function K(k) return band.SECTION .. "/" .. k end

-- (the modules the actions reach, stood in for: what each was asked is recorded)
local calls = {}
local function spy(name, ret) return function(...) calls[#calls + 1] = { name, ... }; return ret end end
local function called(name) for _, c in ipairs(calls) do if c[1] == name then return c end end end
local function reset() for i = #calls, 1, -1 do calls[i] = nil end for i = #written, 1, -1 do written[i] = nil end for i = #removed, 1, -1 do removed[i] = nil end end
local NOTES = { { id = "n1", type = "note", user = "Bo", text = "louder", pos = 30 }, { id = "l1", type = "like", user = "Bo", take = "James-20261129-120000Z-1" } }
local ENTRIES = {
  { id = "e1", time = "2026-11-28T10:00:00Z", user = "Bo", kind = "obj", obj = "item", oid = "I1", name = "Bass" },
  { id = "e2", time = "2026-11-29T10:00:00Z", user = "James", kind = "obj", obj = "item", oid = "I2", name = "Keys" },
  { id = "e3", time = "2026-11-29T11:00:00Z", user = "Bo", kind = "obj", obj = "track", oid = "T-1", name = "Drums" },
}
local VERSIONS = { { file = "v1.rpp", time = "2026-11-29T10:30:00Z", label = "chorus", by = "Bo" } }
package.loaded.recall = { notes = function() return NOTES end, list = function() return VERSIONS end, entries = function() return { table.unpack(ENTRIES) } end,
  describe = function(e) return tostring(e.obj) .. " " .. tostring(e.name) end, warm = function() return true, 0, 0 end }
package.loaded.review = { stamp = spy("review.stamp"), version_n = function(_, n) return n.ver == "v1.rpp" and 1 or 0 end,
  links = function() return { { name = "S - mix1.wav", mix = "mix1.wav", by = "James", room = "main", ver = "v1.rpp" }, { name = "S - old.wav", mix = "old.wav", by = "Bo", room = "side" } } end,
  make = spy("review.make", "C:/Drive/_Client review/S - mix1.wav"), folder = function() return "C:/Drive/_Client review/x" end, check = spy("review.check", 2) }
package.loaded.mirror = { item_oid = function() return "" end, same_moment = function(_, i) return { i } end, lane_words = function() return "" end,
  find = function() return nil end }
package.loaded.webui = { TEXT_MAX = 2000, clean_text = function(t)
  if type(t) ~= "string" then return nil end
  t = t:gsub("%c", " "):match("^%s*(.-)%s*$")
  if t == "" or #t > 2000 then return nil end
  return t
end }
local sync = require("sync")
sync.post = spy("sync.post")
sync.mark_item = spy("sync.mark_item")
sync.authority = function() return function() return true end, { mode = "everyone", driver = "James" } end
local chat = require("page_chat")
local cfg, b = { root = "R", user = "James" }, { song = "S", room = "main" }

-- ---- Chat: from another device, every new action is refused before any call ----------------------------------------------------------
here = 0
for _, a in ipairs({ { mark = { kind = "note", text = "hi" } }, { mark = { kind = "like" } }, { resolve = "n1", on = true }, { go = "n1" }, { only = "Bo" } }) do
  reset(); edit_at = nil
  local said = chat.web_action(cfg, b, a)
  assert(said and said:find("only from this computer's own page", 1, true), "remote refused: " .. tostring(said))
  assert(#calls == 0 and #written == 0 and edit_at == nil and ext[K("show only")] == nil, "remote: nothing called, written or moved")
end
reset()
assert(chat.web_action(cfg, b, { only = "Bo" }, false):find("refused", 1, true) and ext[K("show only")] == nil, "here passed as false: refused too")
here = 1

-- ---- the Everyone filter: REAPER's own (the panel's box goes by it) -------------------------------------------------------------------
assert(chat.web_action(cfg, b, { only = "Bo" }) == nil and chat.only() == "Bo", "only Bo")
assert(chat.web_action(cfg, b, { only = "" }) == nil and chat.only() == "", "Everyone again")
assert(chat.web_action(cfg, b, { only = ("x"):rep(65) }):find("not a name", 1, true) and chat.only() == "", "a long name refused")
chat.set_only("Ann"); assert(chat.only() == "Ann"); chat.set_only(nil); assert(chat.only() == "", "set_only (the panel's box)")

-- ---- Note at cursor, Note on the selected take, Like --------------------------------------------------------------------------------
reset()
assert(chat.web_action(cfg, b, { mark = { kind = "note", text = "try it\nan octave up" } }) == nil, "a note")
local post = called("sync.post")
assert(post and post[5].type == "note" and post[5].text == "try it an octave up" and post[5].pos == 12.5 and post[5].take == nil, "no take: at the edit cursor, one line")
assert(called("review.stamp") and not called("sync.mark_item"), "stamped with its version; no take marked")
reset()
assert(chat.web_action(cfg, b, { mark = { kind = "note", text = "   " } }):find("needs one line", 1, true) and #calls == 0, "an empty note refused")
assert(chat.web_action(cfg, b, { mark = { kind = "note", text = ("x"):rep(2001) } }):find("needs one line", 1, true) and #calls == 0, "an over-long note refused")
assert(chat.web_action(cfg, b, { mark = { kind = "like" } }):find("select a take", 1, true) and #calls == 0, "Like with no take selected refused")
assert(chat.web_action(cfg, b, { mark = { kind = "draw" } }) and #calls == 0, "not a note or a like")
sel_item = "IT"
reset()
assert(chat.web_action(cfg, b, { mark = { kind = "like" } }) == nil, "Like selected take")
post = called("sync.post")
assert(post[5].type == "like" and post[5].take == "James-20261129-120000Z-1" and post[5].track == "Bass" and post[5].pos == 12.5, "a like on the take, at the cursor over it")
assert(called("sync.mark_item")[4]:find("^%+1 James"), "the take marked +1, as everyone gets it")
cursor, loop = 40, { 12, 14 }
reset()
chat.web_action(cfg, b, { mark = { kind = "note", text = "here" } })
post = called("sync.post")
assert(post[5].pos == 12 and math.abs(post[5].len - 2) < 1e-9, "a time selection over the take: the note covers it")
cursor, loop = 40, { 0, 0 }
reset()
chat.web_action(cfg, b, { mark = { kind = "like" } })
assert(called("sync.post")[5].pos == 10, "the cursor off the part: a like at its start")
sel_item, cursor = nil, 12.5
local sm = chat.sel_model("PROJ")
assert(sm == nil, "no take: no sel")
sel_item = "IT"
sm = chat.sel_model("PROJ")
assert(sm.track == "Bass" and sm.bar == "6", "the selected take for the page: its track and bar (" .. tostring(sm.bar) .. ")")
sel_item = nil

-- ---- resolve and Go: by an id from the room's history only --------------------------------------------------------------------------
reset()
assert(chat.web_action(cfg, b, { resolve = "n1", on = true }) == nil, "resolve")
assert(written[1][1] == "R/S/chat/resolved/n1.json" and written[1][2].by == "James", "resolved for everyone, by you")
assert(chat.resolved(cfg, b).n1 == true, "chat.resolved reads it back")
reset()
chat.web_action(cfg, b, { resolve = "n1", on = false })
assert(removed[1] == "R/S/chat/resolved/n1.json", "unticked: opened again")
reset()
assert(chat.web_action(cfg, b, { resolve = "l1", on = true }):find("only a note", 1, true) and #written == 0, "a like isn't resolved")
assert(chat.web_action(cfg, b, { resolve = "../x", on = true }):find("isn't in this room", 1, true) and #written == 0, "an id not in the history refused")
assert(chat.web_action(cfg, b, { go = "nope" }):find("isn't in this room", 1, true), "Go: an unknown id refused")
assert(chat.resolve(cfg, b, "../../evil", true) == false and #written == 0, "resolve: a path never written")
edit_at = nil
assert(chat.web_action(cfg, b, { go = "n1" }) == nil and edit_at == 30, "Go: the edit cursor to the note")
chat.web_action(cfg, b, { go = "l1" })
assert(edit_at == 10, "Go on a like with no spot: its take's start")
local nm = chat.notes_model("S", "main", NOTES, { n1 = true }, { track = "Bass", bar = "3" })
assert(nm.notes[1].resolved == true and nm.notes[2].resolved == nil and nm.sel.track == "Bass", "notes_model: resolved and the selection")

-- ---- History: since-last-here, Open in side room / Fork from here --------------------------------------------------------------------
local webrestore = require("webrestore")
local f = webrestore.filter({ since = true })
assert(f.since == true and webrestore.filter({}).since == nil, "the since filter")
local rows = webrestore.rows(ENTRIES, f, { describe = function(e) return e.name end, lane = function() return "" end, moment = function(i) return { i } end,
  since = "2026-11-29T00:00:00Z", me = "James" })
assert(#rows == 1 and rows[1].id == "e3", "since: only the others' changes after it")
rows = webrestore.rows(ENTRIES, f, { describe = function(e) return e.name end, lane = function() return "" end, moment = function(i) return { i } end, me = "James" })
assert(#rows == 0, "since asked but never here: nothing")
local opened
package.loaded.page_restore = { init = function() end, test = { entries = function() end }, open_at = function(...) opened = { ... }; return "P2", "'x' is the project as it was" end }
here = false
for _, o in ipairs({ { to = "e1" }, { file = "v1.rpp", fork = "alt" } }) do
  opened = nil
  webrestore.action("PROJ", cfg, b, { open = o }, false)
  assert(opened == nil and webrestore.S.said:find("studio's computer", 1, true), "another device: Open refused")
end
here = 1
opened = nil
assert(webrestore.action("PROJ", cfg, b, { open = { to = "e1" } }, true):find("History page", 1, true), "Open in side room")
assert(opened[1] == 1 and opened[2] == nil and opened[4]:match("^Check %d+$") and opened[5] == nil, "a side room to check it, at that change")
opened = nil
webrestore.action("PROJ", cfg, b, { open = { file = "v1.rpp", fork = "alt take" } }, true)
assert(opened[1] == 2 and opened[2].file == "v1.rpp" and opened[4] == "alt take" and opened[5].fork.version == "v1.rpp" and opened[5].fork.from == "main", "Fork from a saved version")
opened = nil
webrestore.action("PROJ", cfg, b, { open = { to = "e1", fork = "  " } }, true)
assert(opened == nil and webrestore.S.said == "Give the fork a name.", "a fork needs a name")
webrestore.action("PROJ", cfg, b, { open = { to = "zz" } }, true)
assert(opened == nil and webrestore.S.said:find("isn't in History", 1, true), "an unknown change")
webrestore.action("PROJ", cfg, b, { open = { file = "nope.rpp" } }, true)
assert(opened == nil and webrestore.S.said:find("isn't there any more", 1, true), "an unknown version")

-- ---- Mixes: client review links ------------------------------------------------------------------------------------------------------
local webmixes = require("webmixes")
package.loaded.webhome = { mix_of = function(n) return n:match("%.wav$") and { name = n, user = "James", time = 1 } or nil end, stems_of = function() return nil end }
band.subdirs = function() return {} end
files["R/S/mixes/mix1.wav"] = {}
package.loaded.drive = { name = function() return "Drive" end, root = function() return "C:/Drive" end }
local opened_url
band.open_url = function(u) opened_url = u end
for _, a in ipairs({ { make = "mix1.wav" }, { open = "S - mix1.wav" }, { check = "S - mix1.wav" } }) do
  reset()
  webmixes.action("PROJ", cfg, b, { review = a }, false)
  assert(#calls == 0 and webmixes.S.said:find("studio's computer", 1, true), "another device: review refused")
end
reset()
webmixes.action("PROJ", cfg, b, { review = { make = "../secret.wav" } }, true)
assert(#calls == 0 and webmixes.S.said:find("Pick one", 1, true), "a mix that isn't listed refused")
webmixes.action("PROJ", cfg, b, { review = { make = "mix1.wav" } }, true)
assert(called("review.make")[4] == "mix1.wav" and opened_url and webmixes.S.said:find("anyone with the link", 1, true), "Make a client link: through review.make")
reset()
webmixes.action("PROJ", cfg, b, { review = { check = "S - mix1.wav" } }, true)
assert(called("review.check") and webmixes.S.said:find("2 new client comment", 1, true), "Look for comments: review.check")
reset()
webmixes.action("PROJ", cfg, b, { review = { check = "S - nope.wav" } }, true)
assert(#calls == 0 and webmixes.S.said:find("isn't there", 1, true), "an unknown link refused")
local rr = webmixes.review_rows(package.loaded.review.links(), "James", "main", VERSIONS)
assert(rr[1].mine and rr[1].from == "version 1" and not rr[2].mine and rr[2].from == "from side", "review rows: mine, which version")

-- ---- Rooms: Bring into's ticks, Send selected's count -------------------------------------------------------------------------------
local webrooms = require("webrooms")
local BRING = { { oid = "T-9", obj = "track", name = "Pad" }, { oid = "I-1", obj = "item", name = "Bass", track = "T-B" }, { oid = "I-2", obj = "item", name = "Keys", track = "T-K" } }
package.loaded.rooms = { meta = function() return { parent = "main", time = "2026-11-29T00:00:00Z" } end, tab = function() return "TAB" end, list = function() return {} end }
sync.room_dir = function(_, s, r) return "R/" .. s .. "/rooms/" .. r end
sync.driver = function() return "James" end
local mirror = package.loaded.mirror
mirror.bring_plan = function() return BRING, {} end
mirror.room_newest = function() return {} end
mirror.allowed_into = function(_, _, _, list) return list, 0 end
mirror.post_into = function(_, _, _, _, list) calls[#calls + 1] = { "post_into", list }; return #list end
package.loaded.forks = { theirs = function() return {} end, by_track = function() return {} end, pick = function(bring, chosen) local o = {} for _, ev in ipairs(bring) do if chosen[ev.oid] then o[#o + 1] = ev end end return o end }
local ch = webrooms.changes(BRING)
assert(#ch == 3 and ch[2].id == "I-1" and ch[2].words == "item Bass", "the changes for the ticks")
local side = { song = "S", room = "idea" }
reset()
local said = webrooms.action("PROJ", cfg, side, { bring = true, pick = { "I-1" } }, false)
assert(said:find("only from this computer's own page", 1, true) and not called("post_into"), "ticks from another device refused")
reset()
said = webrooms.action("PROJ", cfg, side, { bring = true, pick = { "I-1", "nope" } }, true)
assert(called("post_into")[2][1].oid == "I-1" and #called("post_into")[2] == 1, "only the ticked change comes (and no id from outside the plan): " .. tostring(said))
reset()
said = webrooms.action("PROJ", cfg, side, { bring = true, pick = {} }, true)
assert(said:find("nothing ticked", 1, true) and not called("post_into"), "nothing ticked")
reset()
webrooms.action("PROJ", cfg, side, { bring = true }, false)
assert(#called("post_into")[2] == 3, "no ticks (every one ticked): all of them, as before, from any page")
local rm = webrooms.model({ room = "idea", meta = { parent = "main" }, full = true, list = {}, me = "James", parent_driver = "James", sel = 3 })
assert(rm.sel == 3 and rm.may_bring, "Send selected's count")
assert(webrooms.model({ room = "main", meta = {}, full = true, list = {}, sel = 3 }).sel == nil, "the main room: no count")

-- ---- Who's away (D9) ----------------------------------------------------------------------------------------------------------------
local websession = require("websession")
local now = os.date("!%Y-%m-%dT%H:%M:%SZ", os.time() - 600)
local off = websession.offline({ { user = "Zed", time = now }, { user = "Bo", time = now }, { user = "James", time = now }, { user = "Ann", time = now }, { user = "Gone", time = now } },
  { Bo = true }, { Gone = true }, "James")
assert(#off == 2 and off[1].user == "Ann" and off[2].user == "Zed" and off[1].ago >= 590 and off[1].ago <= 610, "who's away: not here, not you, not taken out, sorted, how long")
assert(websession.offline({ { user = "X", time = "bad" } }, {}, {}, "J")[1].ago == nil, "no time: no age")

-- ---- the panel calls the same functions; the pages send these ------------------------------------------------------------------------
local function src(p) local fh = assert(io.open(p, "rb")); local s = fh:read("a"); fh:close(); return s end
local panel = src("StudioSync - Panel.lua")
for _, w in ipairs({ 'require("page_chat").sel_take(proj)', 'require("page_chat").mark(proj, cfg, b, kind, text)', 'require("page_chat").resolve(cfg, b, e.id, v)',
  'require("page_chat").go(proj, e)', 'require("page_chat").resolved(cfg, b)' }) do
  assert(panel:find(w, 1, true), "the panel calls " .. w)
end
assert(src("lib/page_restore.lua"):find("R.open_at(i, point, what, name, extra)", 1, true), "the panel's Open in side room / Fork from here: R.open_at")
assert(src("lib/page_chat.lua"):find("chat.set_only(n)", 1, true), "the panel's Everyone box: chat.set_only")
local cj, hj, rj, pj = src("lib/webui/chat.js"), src("lib/webui/history.js"), src("lib/webui/rooms.js"), src("lib/webui/play.js")
assert(cj:find("mark: { kind: 'note'", 1, true) and cj:find("mark: { kind: 'like' }", 1, true) and cj:find("resolve: e.id", 1, true) and cj:find("go: e.id", 1, true) and cj:find("only: onlySel.value", 1, true), "chat.js sends them")
assert(hj:find("open: o", 1, true) and hj:find("fork: n.trim()", 1, true) and hj:find("since: fSince.checked", 1, true) and hj:find("review: { make:", 1, true), "history.js sends them")
assert(rj:find("pick: picked", 1, true) and rj:find("r.sel", 1, true), "rooms.js: ticks and the count")
assert(pj:find("awayFold(ul, s.offline", 1, true), "play.js: who's away")
os.remove = real_remove
print("ok")
