-- rt-l8 (docs/rt/rt-l8.md): a Yes to a big deletion covers the rest of its tracks. Live sync sends a big deletion over several passes (look.lua's
-- 0.25 s budget a pass) and each pass's rest is a new set of tracks: it asked again, and its no answer put 44 of the 79 tracks the person had
-- said Yes to back for everyone (live check c14's clean-up). No still asks again. Lua 5.4.
package.path = "lib/?.lua;" .. package.path
local ext, clock = {}, 1000
reaper = setmetatable({
  time_precise = function() return clock end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetOS = function() return "Win64" end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() end end end })
local band = require("band")
local logged = {}
band.log = function(s) logged[#logged + 1] = s end
package.loaded.alerts = { send = function() return true end }
package.loaded.mirror = package.loaded.mirror or {}
local claimask = require("claimask")
local P = "PC"

-- Yes to 4 tracks; the first pass sends 2, the next pass's rest (the other 2) goes without a second ask
assert(claimask.big_delete(P, 4, 4, "Ta,Tb,Tc,Td") == nil, "asks")
local q = claimask.big_pending(P)
assert(q and claimask.big_answer(P, q.id, true), "the bar's Yes")
assert(claimask.big_delete(P, 4, 4, "Ta,Tb,Tc,Td") == true, "Yes")
clock = clock + 0.3
local n = #logged
assert(claimask.big_delete(P, 2, 2, "Tc,Td") == true, "the rest of the deletion said Yes to goes (was: asked again, and no answer put them back)")
assert(claimask.big_pending(P) == nil and #logged == n, "no second ask, nothing said")
-- a set with a track the Yes didn't cover asks
assert(claimask.big_delete(P, 2, 2, "Td,Te") == nil and claimask.big_pending(P), "another track in it: asked")
clock = clock + claimask.BIG_WAIT + 1
assert(claimask.big_delete(P, 2, 2, "Td,Te") == false, "(no answer: kept)")
-- the Yes runs out
assert(claimask.big_delete(P, 2, 2, "Ta,Tb") == nil, "past BIG_YES_FOR the same tracks ask again")
q = claimask.big_pending(P)
claimask.big_answer(P, q.id, false)
assert(claimask.big_delete(P, 2, 2, "Ta,Tb") == false, "No")
-- No: the rest still asks (its default keeps them too)
clock = clock + 0.3
assert(claimask.big_delete(P, 1 + 1, 2, "Tb,Ta") == nil, "after No, a pass's rest asks again")

-- ---- a client's comment is in studio-notes.txt at once (review.check; live check k9 on 0.67.6 read "No notes yet") --------------------------
-- recall.notes holds only what recall.warm has read (a History or Restore page drives it), and a note posted a moment ago only after its
-- next listing: with only Mixes shown the file was written from an empty list.
do
  local fs, posted, warmed = {}, {}, 0
  band.files = function(dir, ext)
    local out = {}
    for p in pairs(fs) do local d, f = p:match("^(.*)/([^/]+)$"); if d == dir and (not ext or f:sub(-#ext) == ext) then out[#out + 1] = f end end
    table.sort(out)
    return out
  end
  band.read = function(p) return fs[p] end
  band.write_atomic = function(p, s) fs[p] = s end
  band.write_json = function(p, v) fs[p] = "json" end
  reaper.TimeMap2_timeToBeats = function(_, t) return t, 0 end
  package.loaded.drive = { root = function() return "D:/Drive" end, name = function() return "Drive" end }
  package.loaded.recall = { warm = function() warmed = warmed + 1 end, notes = function() return {} end, list = function() return {} end }
  package.loaded.sync = { post = function(_, _, _, ev) ev.id, ev.user, ev.time = "c-" .. (#posted + 1), "James", "2026-11-30T20:00:00Z"; posted[#posted + 1] = ev; return ev.id end }
  local review = require("review")
  local link = { name = "S - mix1", mix = "mix1.wav", room = "main", by = "James", seen = {} }
  local dir = "D:/Drive/" .. review.FOLDER .. "/S - mix1"
  fs[dir .. "/comments.txt"] = "Name: Client Ann\n0:12 the bass is quiet here\n"
  local n = review.check({ root = "R", user = "James" }, { song = "S", room = "main" }, "PROJ", link)
  assert(n == 1 and #posted == 1 and posted[1].client == "Client Ann", "the comment came in as a note")
  local notes = fs[dir .. "/studio-notes.txt"] or ""
  assert(notes:find("Client Ann (client): the bass is quiet here", 1, true), "studio-notes.txt lists it at once (was: \"No notes yet\"): " .. notes)
  assert(warmed == 1, "the room's changes read for it")
end
print("ok: rt-l8: a Yes to a big deletion covers the rest of its tracks on the next passes; another track, or after 15 s, asks; No still asks; a client's comment is in studio-notes.txt at once")
