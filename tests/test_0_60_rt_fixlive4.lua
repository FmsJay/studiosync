-- rt-fixlive4 (docs/rt/rt-fixlive4.md): what StudioSync leaves for Live sync's receive and look goes through non-persisted ExtState per tab,
-- as the Undo / Redo scripts and the panel run in Lua states of their own. Lua 5.4, from the repo root. End to end: the soak's undo-standin,
-- heal-standin and seed-9018 scenarios.
--  1. sync.owe_contents: each id once, the newest OWED_MAX kept.
--  2. mirror.apply leaving a stand-in (audio not here) puts its id on that due list, whatever applied it; StudioSync's Undo (no_standin) doesn't.
--  3. mirror.owe / take_owed: what Live sync's next look owes ("order", "act") is noted once each and taken in by the look as it starts.
package.path = "lib/?.lua;tests/fixtures/?.lua;" .. package.path
local E = require("editreaper")
local band = require("band")
band.log = function() end
band.files, band.listing = function() return {} end, function() return {} end
package.loaded.trust = { claim_ok = function() return true end }
local mirror, sync = require("mirror"), require("sync")
require("prints").choose = function() end

local MEDIA = "R/Song/rooms/main/media"
local F = E.new("C:/A/Song.rpp")
reaper = F.reaper
reaper.file_exists = function(p) return not p:find("%.flac$") end
local function due() local t = {}; for oid in reaper.GetExtState(band.SECTION, "contents due " .. tostring(F.proj)):gmatch("%S+") do t[#t + 1] = oid end; return t end

-- ---- 1. each id once, the newest OWED_MAX ----
do
  sync.owe_contents(F.proj, { "I-A-1", "I-A-2" })
  sync.owe_contents(F.proj, { "I-A-2", "I-A-3" })
  assert(table.concat(due(), " ") == "I-A-1 I-A-2 I-A-3", "each id once: " .. table.concat(due(), " "))
  local was = sync.OWED_MAX
  sync.OWED_MAX = 3
  sync.owe_contents(F.proj, { "I-A-4" })
  assert(table.concat(due(), " ") == "I-A-2 I-A-3 I-A-4", "the newest kept: " .. table.concat(due(), " "))
  sync.OWED_MAX = was
  reaper.DeleteExtState(band.SECTION, "contents due " .. tostring(F.proj), false)
end

-- ---- 2. a stand-in left by mirror.apply is owed; none for the Undo's ----
do
  local tr = F.add_track("Gtr")
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:band_oid", "T-A-1", true)
  local state = table.concat({ "<ITEM", "POSITION 2", "LENGTH 16", 'NAME "take"', "<SOURCE WAVE", 'FILE "{media}/b1.flac"', ">", ">" }, "\n") .. "\n"
  local ev = { type = "obj", obj = "item", oid = "I-B-1", track = "T-A-1", name = "Gtr", rev = 1, id = "B-20270115-080000Z-00001-0001", user = "B", state = state }
  assert(mirror.apply(F.proj, ev, MEDIA, false, true) == false and #due() == 0, "the Undo's (no_standin): not applied, nothing owed")
  assert(mirror.apply(F.proj, ev, MEDIA, false) == false, "its audio isn't here: not applied")
  assert(table.concat(due(), " ") == "I-B-1", "the stand-in's id on the due list (was: only the heal again, HEAL_AGAIN later)")
  assert(mirror.apply(F.proj, ev, MEDIA, false) == false and #due() == 1, "tried again: still once")
end

-- ---- 3. the look's notes from another Lua state ----
do
  local pk, key = tostring(F.proj), "look owes " .. tostring(F.proj)
  mirror.last_act[pk] = { act = "A-1", at = 1 }
  mirror.order_owed[pk] = nil
  mirror.owe(F.proj, "act"); mirror.owe(F.proj, "order"); mirror.owe(F.proj, "act")
  assert(reaper.GetExtState(band.SECTION, key) == "act order", "each once: " .. reaper.GetExtState(band.SECTION, key))
  assert(mirror.last_act[pk] and not mirror.order_owed[pk], "nothing changed in this state's tables until the look takes them in")
  mirror.take_owed(F.proj)
  assert(mirror.last_act[pk] == nil and mirror.order_owed[pk] == true, "taken in: the act cleared, the order owed")
  assert(reaper.GetExtState(band.SECTION, key) == "", "and cleared")
  mirror.order_owed[pk] = nil
  mirror.take_owed(F.proj)
  assert(not mirror.order_owed[pk], "nothing noted: nothing taken in")
end

print("ok rt-fixlive4")
