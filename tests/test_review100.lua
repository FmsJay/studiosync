-- 0.59.8 (lupa or Lua 5.4, from the repo root), as WP11 left it: a project opening with an old SonoBus or ReaNINJAM (and their flags) has them
-- taken out; one on a bandmate's own track stays; Real time's old 0 bars and Time-sync's bars behind go back as they were.
package.path = "lib/?.lua;" .. package.path
local px, fx = {}, {}
local MASTER, RT, OWN = { name = "MASTER" }, { name = "StudioSync Real time", tag = "realtime" }, { name = "Bass" }
reaper = setmetatable({
  GetOS = function() return "Win64" end, time_precise = function() return 0 end,
  GetExtState = function() return "" end,
  GetProjExtState = function(_, _, k) return 1, px[k] or "" end,
  SetProjExtState = function(_, _, k, v) px[k] = v end,
  GetMasterTrack = function() return MASTER end,
  CountTracks = function() return 2 end,
  GetTrack = function(_, i) return ({ [0] = RT, OWN })[i] end,
  GetTrackName = function(tr) return true, tr.name end,
  GetSetMediaTrackInfo_String = function(tr, k) return true, k == "P_EXT:band_local" and (tr.tag or "") or "" end,
  TrackFX_GetCount = function(tr) return #(fx[tr] or {}) end,
  TrackFX_GetFXName = function(tr, i) return true, fx[tr][i + 1] end,
  TrackFX_Delete = function(tr, i) table.remove(fx[tr], i + 1) end,
}, { __index = function() return function() end end })
for _, m in ipairs({ "band", "live" }) do package.loaded[m] = nil end
local live = require("live")
assert(live.all_off(0) == false, "nothing there: nothing taken")
fx[MASTER], fx[RT], fx[OWN] = { "ReaEQ", "VST: ReaNINJAM (Cockos)" }, { "VST3: SonoBus (Sonosaurus)" }, { "VST: ReaNINJAM (Cockos)" }
px.rt, px.side, px.call, px["rt talk only"], px["hear their time"] = "1", "0", "1", "1", "1"
assert(live.all_off(0) == true, "an old project's live links: taken out")
assert(#fx[MASTER] == 1 and fx[MASTER][1] == "ReaEQ" and #fx[RT] == 0 and #fx[OWN] == 1, "StudioSync's own only: the master's and the Real time track's")
assert(px.rt == "0" and px.side == "" and px.call == "" and px["rt talk only"] == "" and px["hear their time"] == "", "the old flags go, Real time's 0 bars too")
px.side, px["side before timesync"] = "1", "3"
live.all_off(0)
assert(px.side == "3" and px["side before timesync"] == "", "Time-sync's or In time's bars behind back as they were")
-- the restless plug-ins outlast a REAPER that didn't close cleanly (settings.json)
local kept = {}
for _, k in ipairs(require("band").kept_keys()) do kept[k] = true end
assert(kept["restless plugins"], "kept with the studios list")
print("ok")
