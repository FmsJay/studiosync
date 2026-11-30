-- rt-c3 (docs/rt/rt-c3.md): claims by track id, a claimed region's span from REAPER's regions (the marker objects), and the Claims list
-- leaving out a track the project no longer has. Lua 5.4, from the repo root, on the stand-in REAPER (tests/fixtures/editreaper.lua):
--  1. A claim made by name gets its track's id; renamed or moved by someone, the track stays claimed under its new name (and its old name
--     still reads as claimed, as the look judges a rename by the name before it); claimask.which names it as the claimer's file has it.
--  2. A claims file from before (names only) reads as before, and its owner's Live sync gives each name its id; a track made later under a
--     claimed track's old name isn't the claimed one.
--  3. A region claim's span is the region REAPER holds now, not session.json's old list; with no project here, the list as before.
--  4. A claim on a deleted track: out of who.tracks, the web Claims list and your claims, and it still holds for a track on its way.
--  5. sync.drop_gone_claims keeps an auto-claim whose track was renamed by someone (found by its id).
package.path = "lib/?.lua;tests/fixtures/?.lua;" .. package.path
local T = 1800000000
local real_time, real_date = os.time, os.date
os.time = function(t) if t then return real_time(t) end return T end
os.date = function(fmt, t) return real_date(fmt, t or T) end
local E = require("editreaper")
local A = E.new("C:/A/Song.rpp")
reaper = A.reaper
local band = require("band")
local files = {}
band.read_json = function(path) local v = files[path]; if type(v) == "table" then return band.json_decode(band.json_encode(v)) end end
band.write_json = function(path, v) files[path] = band.json_decode(band.json_encode(v)); return true end
band.log = function() end
reaper.file_exists = function(p) return files[p] ~= nil end -- (claims files are the table above)
local function list(dir) local out = {}; for p in pairs(files) do local f = p:match("^" .. dir:gsub("%p", "%%%0") .. "/([^/]+%.json)$"); if f then out[#out + 1] = f end end; table.sort(out); return out end
band.files, band.listing = list, function(dir) return list(dir) end
package.loaded.trust = { claim_ok = function() return true end }
package.loaded.groups = { may_manage = function(_, u) return u == "James" end }
require("direct").send_live = function() return true end
local sync = require("sync")
local claimask = require("claimask")
local J, C = { root = "R", user = "James" }, { root = "R", user = "Chilio" }
local R = "R/S/rooms/main"
files[R .. "/mode.json"] = { mode = "open" }
local session = { markers = { { region = true, name = "Verse", pos = 10, ["end"] = 30 } } } -- (session.json's list: stale)
local function track(name, oid)
  local t = A.add_track(name)
  reaper.GetSetMediaTrackInfo_String(t, "P_EXT:band_oid", oid, true)
  return t
end
local function tick() A.clock = A.clock + 2 end -- (past project_here's one-second reading)
local function who() tick(); return select(2, sync.authority(J, "S", "main", session)) end
local function can(u, name, pos) tick(); return (sync.authority(J, "S", "main", session))(u, name, pos) end
local function claims_of(u) return files[R .. "/claims/" .. u .. ".json"] or {} end
sync.claims_here = { proj = A.proj, song = "S", room = "main" } -- (as Live sync's claimask.tick sets it)

-- ---- 1. by id: a rename and a reorder keep the claim ------------------------------------------------------------------------------------------
local bass = track("Bass", "T-BASS")
local drums = track("Drums", "T-DRUMS")
assert(sync.claim_tracks(C, "S", "main", { "Bass" }))
assert(claims_of("Chilio").oids and claims_of("Chilio").oids.bass == "T-BASS", "a claim made by name gets its track's id")
reaper.GetSetMediaTrackInfo_String(bass, "P_NAME", "Low End", true) -- (James renames it: Chilio's file still says Bass)
local w = who()
assert(w.tracks["low end"] and w.tracks["low end"].user == "Chilio" and w.tracks["low end"].name == "Low End" and not w.tracks.bass,
  "the claim is on the track, listed under its name here now")
assert(not can("James", "Low End", 1) and can("Chilio", "Low End", 1), "renamed, it's still Chilio's")
assert(w.is_claimed("Bass") and w.owner_of("Bass") == "Chilio", "its old name reads as claimed too (the look judges a rename by it)")
local th = claimask.which(w, "Low End", 1)
assert(th and th.kind == "tracks" and th.name == "Bass" and th.user == "Chilio", "which: by the name in Chilio's file (what remove and add match)")
local found = claimask.remove(band.json_decode(band.json_encode(claims_of("Chilio"))), th)
assert(found, "and Chilio's file has it under that name")
do -- (a reorder: Drums first, as the stand-in can move a track: taken out and put back at the top under its id)
  local tr = {}
  for i = 0, reaper.CountTracks(A.proj) - 1 do tr[#tr + 1] = reaper.GetTrack(A.proj, i) end
  assert(tr[1] == bass and tr[2] == drums)
  reaper.DeleteTrack(drums)
  local d2 = A.add_track("Drums", 1)
  reaper.GetSetMediaTrackInfo_String(d2, "P_EXT:band_oid", "T-DRUMS", true)
  assert(reaper.GetTrack(A.proj, 0) == d2 and reaper.GetTrack(A.proj, 1) == bass, "reordered")
end
assert(not can("James", "Low End", 1) and who().tracks["low end"].user == "Chilio", "reordered, still Chilio's")
-- the claimer's own Live sync moves the name in the file (sync.follow_claims, as before); the claim stays put
sync.follow_claims(A.proj, C, "S", "main")
local cc = claims_of("Chilio")
assert(cc.tracks[1] == "Low End" and cc.oids["low end"] == "T-BASS" and not cc.oids.bass, "follow_claims: the file says Low End now, with its id")
w = who()
assert(w.tracks["low end"].stored == "Low End" and not w.is_claimed("Bass"), "the old name no longer reads as claimed once the file moved")
print("rt-c3 1: a claim follows its track's id through a rename and a reorder")

-- ---- 2. a claims file from before: names only ---------------------------------------------------------------------------------------------
local keys = track("Keys", "T-KEYS")
files[R .. "/claims/Bee.json"] = { user = "Bee", time = "2026-11-01T00:00:00Z", tracks = { "Keys" }, regions = {}, times = {} }
assert(not can("James", "Keys", 1) and who().tracks.keys.user == "Bee", "an old file (no ids) reads by name, as before")
sync.follow_claims(A.proj, { root = "R", user = "Bee" }, "S", "main")
assert(claims_of("Bee").oids and claims_of("Bee").oids.keys == "T-KEYS", "its owner's Live sync gives the name its id")
reaper.GetSetMediaTrackInfo_String(keys, "P_NAME", "Organ", true)
local k2 = track("Keys", "T-KEYS2") -- (a new track under the old name)
w = who()
assert(w.tracks.organ and w.tracks.organ.user == "Bee", "renamed after the migration: still Bee's")
assert(not w.is_claimed("Keys") and can("James", "Keys", 1), "a track made later under the old name isn't the claimed one")
reaper.DeleteTrack(k2)
print("rt-c3 2: an old claims file reads by name and migrates to ids")

-- ---- 3. a claimed region's span from REAPER's regions --------------------------------------------------------------------------------------
A.add_marker(true, 40, 60, "Verse") -- (the region now; session.json's list still says 10 to 30)
local c = sync.my_claims(C, "S", "main")
c.regions = { "Verse" }
sync.set_claims(C, "S", "main", c)
assert(not can("James", "Drums", 50) and who().owner_of("Drums", 50) == "Chilio", "inside the region REAPER holds: Chilio's")
assert(can("James", "Drums", 20), "inside session.json's stale span only: free")
local th3 = claimask.which(who(), "Drums", 50)
assert(th3 and th3.kind == "regions" and th3.name == "Verse", "which: the region claim")
local here = sync.claims_here
sync.claims_here = nil -- (no Live sync for this room: session.json's list, as before)
assert(not can("James", "Drums", 20) and can("James", "Drums", 50), "no project here: the old list")
sync.claims_here = { proj = A.proj, song = "S", room = "other" }
assert(not can("James", "Drums", 20), "another room's project isn't this one's")
-- (another Lua, no Live sync's claims_here: the tab bound to the song and room. rt-c3's live c6 and c7 ran their probes so)
sync.claims_here = nil
for k, v in pairs({ song = "S", room = "main", root = "R" }) do reaper.SetProjExtState(A.proj, band.SECTION, k, v) end
assert(not can("James", "Drums", 50) and can("James", "Drums", 20), "found by its binding: REAPER's region")
assert(not who().tracks.bass and who().tracks["low end"], "and claims by id")
reaper.SetProjExtState(A.proj, band.SECTION, "root", "Elsewhere")
assert(can("James", "Drums", 50), "another studio's song of the same name isn't this one")
for _, k in ipairs({ "song", "room", "root" }) do reaper.SetProjExtState(A.proj, band.SECTION, k, "") end
sync.claims_here = here
print("rt-c3 3: a region claim's span is the region REAPER holds")

-- ---- 4. a claim on a deleted track ----------------------------------------------------------------------------------------------------------
local g = track("Gone", "T-GONE")
c = sync.my_claims(C, "S", "main")
c.tracks[#c.tracks + 1] = "Gone"
sync.set_claims(C, "S", "main", c)
assert(who().tracks.gone, "listed while it's here")
reaper.DeleteTrack(g)
w = who()
assert(not w.tracks.gone, "deleted: out of who.tracks")
assert(w.is_claimed("Gone") and not can("James", "Gone", 1), "and still held, for a track on its way here")
local pm = require("webui").presence_model("S", "main", { user = "James" }, {}, w)
local listed = {}
for _, x in ipairs(pm.claims) do listed[x.name] = x.user end
assert(listed["Low End"] == "Chilio" and listed.Organ == "Bee" and listed.Gone == nil, "the web Claims list leaves it out")
local mine = require("websession").claims_of(w, "Chilio", {})
local names = {}
for _, x in ipairs(mine) do names[#names + 1] = x.name or "" end
assert(not table.concat(names, ","):find("Gone") and table.concat(names, ","):find("Low End"), "and your own claims too: " .. table.concat(names, ","))
print("rt-c3 4: a claim on a deleted track isn't listed")

-- ---- 5. drop_gone_claims keeps a claim whose track was renamed ----------------------------------------------------------------------------
sync.pending_events = function() return 0 end
local hat = track("Hat", "T-HAT")
c = sync.my_claims(C, "S", "main")
c.tracks[#c.tracks + 1] = "Hat"
c.auto = c.auto or {}
c.auto["tracks:hat"] = os.date("!%Y-%m-%dT%H:%M:%SZ")
sync.set_claims(C, "S", "main", c)
reaper.GetSetMediaTrackInfo_String(hat, "P_NAME", "Ride", true) -- (renamed by someone; Chilio's file not followed yet)
sync.drop_gone_claims(A.proj, C, "S", "main")
local kept = false
for _, n in ipairs(claims_of("Chilio").tracks) do kept = kept or n == "Hat" end
assert(kept, "an auto-claim on a renamed track stays: its id is here")
reaper.DeleteTrack(hat)
sync.drop_gone_claims(A.proj, C, "S", "main")
kept = false
for _, n in ipairs(claims_of("Chilio").tracks) do kept = kept or n == "Hat" end
assert(not kept, "deleted, the auto-claim goes at once, as before")
print("rt-c3 5: drop_gone_claims finds a renamed track by its id")
print("ok: rt-c3")
