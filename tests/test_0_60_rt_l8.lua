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
print("ok: rt-l8: a Yes to a big deletion covers the rest of its tracks on the next passes; another track, or after 15 s, asks; No still asks")
