-- live.replaces / oid_take_id / part_track are pure (ReaNINJAM's ini and clips and SonoBus's group went with WP11): lupa or Lua 5.4, repo root
package.loaded.band = {}
package.path = "lib/?.lua;" .. package.path
local live = require("live")

-- only the same person's takes recorded after the session started replace its placeholders
assert(live.replaces("James-20261027-055000Z-1", "James", "20261027-054500Z"), "later take replaces")
assert(not live.replaces("James-20261027-032717Z-1", "James", "20261027-054500Z"), "earlier take doesn't")
assert(not live.replaces("Laptop-20261027-055000Z-1", "James", "20261027-054500Z"), "someone else's doesn't")
assert(live.replaces("Mary_Jo-20261027-055000Z-1", "Mary Jo", "20261027-054500Z"), "spaces vs underscores")
assert(not live.replaces("James-20261027-055000Z-1", "James", ""), "unknown session time: never")
-- with the clip's arrival time: only a take that was recording then (2026-10-28 test: C1 takes, sent 00:40:37,
-- 26 s long, must not retire clips heard at 00:42:30-00:43:04; C2 takes sent 00:43:05 must)
local S = "20261028-003100Z"
assert(not live.replaces("Laptop-20261028-004037Z-1", "Laptop", S, "20261028-004235Z", 26), "earlier take, later clip")
assert(live.replaces("Laptop-20261028-004305Z-1", "Laptop", S, "20261028-004250Z", 26), "recorded while heard")
assert(live.replaces("Laptop-20261028-004305Z-1", "Laptop", S, "20261028-004303Z", 26), "last clip, just before stop")
assert(not live.replaces("Laptop-20261028-004305Z-1", "Laptop", S, "20261028-003510Z", 26), "take long after the clip")

-- mirror sync items carry an oid, not a take id: live MIDI parts go with them, each with its own track's take (desktop + laptop, rt)
assert(live.oid_take_id("I-JAMES-20261120024310-32070") == "JAMES-20261120-024310Z", tostring(live.oid_take_id("I-JAMES-20261120024310-32070")))
assert(live.oid_take_id("T-JAMES-1") == nil and live.oid_take_id(nil) == nil and live.oid_take_id("") == nil, "only an item's oid")
assert(live.replaces(live.oid_take_id("I-JAMES-20261120024310-32070"), "James", "20261120-024254Z", "", 4), "sent after the part began: replaces it")
assert(not live.replaces(live.oid_take_id("I-JAMES-20261120024210-1"), "James", "20261120-024254Z", "", 4), "made before it began: doesn't")
assert(not live.replaces(live.oid_take_id("I-BO-20261120024310-2"), "James", "20261120-024254Z", "", 4), "someone else's: doesn't")
assert(live.replaces(live.oid_take_id("I-JAMES_LAPTOP-20261120042838-29087"), "James-Laptop", "20261120-042807Z", "", 4), "a name with a dash, as ids write it (JAMES_LAPTOP)")
assert(live.part_track("midi:20261120-024254Z:XT Midi K") == "XT Midi K" and live.part_track("midi:x:Synth (4)") == "Synth", "a MIDI part's track")
assert(live.part_track("{GUID}") == nil and live.part_track(nil) == nil, "an old clip: any track")
assert(live.is_live_fx("VST3: SonoBus (Sonosaurus)") and live.is_live_fx("ReaNINJAM") and not live.is_live_fx("ReaEQ"), "an old project's live-link plug-ins, named")
assert(live.fx == nil and live.sonobus_group == nil and live.ini_set == nil and live.place_clips == nil, "SonoBus and ReaNINJAM went with WP11")
print("ok")
