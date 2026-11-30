-- Which StudioSync scripts stay in REAPER's Actions list (lib/band.lua band.shown_action, 0.58.71)
reaper = reaper or { GetResourcePath = function() return "res" end }
package.path = "lib/?.lua;" .. package.path
local band = require("band")
for _, n in ipairs({ "Undo", "Redo", "Live sync", "Draw", "Radial menu", "Open page" }) do assert(band.shown_action(n, false, false), n .. " stays: it runs as an action, or is there to get a key") end
assert(not band.shown_action("Panel", false, false) and band.shown_action("Panel", false, true), "the old panel's script (a stub opening the web view, WP11) stays only where a key, toolbar or menu runs it")
assert(not band.shown_action("Claim selected tracks", false, false), "the rest leave the list")
assert(band.shown_action("Claim selected tracks", false, true), "unless a key, a toolbar or a menu uses it")
assert(band.shown_action("Measure guest delay", true, false), "or you asked for every one")
print("ok")
