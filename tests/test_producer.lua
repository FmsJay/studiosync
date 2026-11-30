-- lib/together.lua's pure parts (the producer's seat and its stamps went with WP11)
package.path = "lib/?.lua;" .. package.path
reaper = reaper or {}
reaper.GetResourcePath = reaper.GetResourcePath or function() return "res" end
local together = require("together")

-- a follower a set way behind: on time it starts at the moment and the place...
local ev = { at = 100, pos = 30, countin = 0, lag = 2, lead = "Maya", behind = true }
local fire, from = together.plan(ev, "James", nil)
assert(fire == 102 and from == 30, "two seconds after the press, from where they pressed")
-- ...and late, it still starts from the top: by position nothing's missed
fire, from = together.plan(ev, "James", 110)
assert(fire == 110 and from == 30, "late: now, from the top")
-- without it, late means as far in as time has gone
fire, from = together.plan({ at = 100, pos = 30, countin = 0, lag = 2, lead = "Maya" }, "James", 110)
assert(fire == 110 and from == 38, "side by side keeps time")

assert(not io.open("lib/producer.lua", "rb") and not io.open("lib/stamp.lua", "rb"), "the producer's seat and its stamps went with WP11")
print("ok")
