-- rt-fxid: mirror writes an FXID for each plug-in of the band's chain it sets. Without one, REAPER handed out the old chain's ids by place, so
-- ReaEQ set where a Hop was carried the Hop's id (rt-livechk's sweep). Now the same plug-in at its place keeps its id (knob memory, hops' rec.of
-- and offload rely on that) and a new one gets a new id; this computer's own plug-ins (Hops, translations, the master's live mix) are no place.
-- Each block fails on the code before rt-fxid:
--   1 mirror.with_fxids (pure): kept ids, new ids, own plug-ins skipped, where the line goes
--   2 mirror.apply of a band chain over ReaComp + Hop: ReaComp keeps its id, ReaEQ has its own, not the Hop's
--   3 nothing goes out again: the chain written with ids reads back (and hashes) as the band's, as one REAPER gave ids to
--   4 the master: the live mix keeps its own id at the end, and no band plug-in takes it
-- Lua 5.4, from the repo root.
package.path = "lib/?.lua;tests/fixtures/?.lua;" .. package.path
local E = require("editreaper")
local F = E.new("C:/fxid/Song.rpp")
reaper = F.reaper
package.loaded.page_plugins = { apply_here = function() end } -- (this computer's translations go back on after: not what's tested here)
require("prints").choose = function() end
local mirror = require("mirror")
mirror.FX_SET_GAP = 0

local function fx(name, knob, id) -- a plug-in's lines as REAPER writes them in a track chunk (id nil: as the band sends it)
  local t = { "BYPASS 0 0 0", name, "QUFB" .. knob .. "AAAA", ">", "FLOATPOS 0 0 0 0" }
  if id then t[#t + 1] = "FXID " .. id end
  t[#t + 1] = "WAK 0 0"
  return table.concat(t, "\n")
end
local COMP, EQ, HOP, VOL = '<VST "VST: ReaComp (Cockos)" reacomp.dll 0 "" 1919247213<5653544D72636D7265616374> ""',
  '<VST "VST: ReaEQ (Cockos)" reaeq.dll 0 "" 1919247729<56535472656571726561716D> ""', '<CLAP "CLAP: StudioSync Hop (StudioSync)" com.studiosync.hop ""',
  '<JS utility/volume ""'
local function chain(...) return "<FXCHAIN\n" .. table.concat({ ... }, "\n") .. "\n>" end
local function ids(text) local out = {}; for g in text:gmatch("\nFXID (%S+)") do out[#out + 1] = g end; return out end
local n = 0
local real_gen = reaper.genGuid
reaper.genGuid = function() n = n + 1; return string.format("{NEW-%d}", n) end

-- 1 pure
do
  local here = "<TRACK\nNAME x\n" .. chain(fx(COMP, 1, "{C}"), fx(HOP, 0, "{H}")) .. "\n>\n"
  local band = chain(fx(COMP, 2), fx(EQ, 3))
  local out = mirror.with_fxids(here, band, {})
  local got = ids("\n" .. out)
  assert(#got == 2 and got[1] == "{C}" and got[2] == "{NEW-1}", "ReaComp keeps its id, ReaEQ a new one: " .. table.concat(got, " "))
  assert(out:find("FXID {C}\nWAK 0 0\nBYPASS 0 0 0\n" .. EQ, 1, true), "the id goes after the plug-in, before WAK")
  assert(mirror.fxchain("<TRACK\n" .. out .. "\n>\n") == mirror.fxchain("<TRACK\n" .. band .. "\n>\n"), "nothing but the ids added")
  -- the Hop one of this computer's own (band_local_fx): no place, so a plug-in after it lines up with the song's
  here = "<TRACK\n" .. chain(fx(COMP, 1, "{C}"), fx(HOP, 0, "{H}"), fx(EQ, 1, "{E}")) .. "\n>\n"
  got = ids("\n" .. mirror.with_fxids(here, chain(fx(COMP, 1), fx(EQ, 5)), { ["{H}"] = true }))
  assert(got[1] == "{C}" and got[2] == "{E}", "own plug-ins aren't places: " .. table.concat(got, " "))
  -- reordered: by place, a different plug-in at each, so both new (what the knob memory reads by place)
  got = ids("\n" .. mirror.with_fxids(here, chain(fx(EQ, 1), fx(COMP, 1)), { ["{H}"] = true }))
  assert(got[1] == "{NEW-2}" and got[2] == "{NEW-3}", "swapped: new ids " .. table.concat(got, " "))
  -- the same plug-in in another format (VST3 for VST) is still the same plug-in (plugins.key); a JSFX by its path
  here = "<TRACK\n" .. chain(fx(COMP, 1, "{C}"), fx(VOL, 1, "{V}")) .. "\n>\n"
  got = ids("\n" .. mirror.with_fxids(here, chain(fx('<VST "VST3: ReaComp (Cockos)" reacomp.vst3 0 "" 1{x} ""', 1), fx(VOL, 7)), {}))
  assert(got[1] == "{C}" and got[2] == "{V}", "VST3 for VST, a JSFX: " .. table.concat(got, " "))
  -- one id twice in the old chain (REAPER's next-FX id, rt-livechk bug 3): handed out once only
  here = "<TRACK\n" .. chain(fx(COMP, 1, "{D}"), fx(COMP, 1, "{D}")) .. "\n>\n"
  got = ids("\n" .. mirror.with_fxids(here, chain(fx(COMP, 1), fx(COMP, 2)), {}))
  assert(got[1] == "{D}" and got[2] == "{NEW-4}", "no id twice: " .. table.concat(got, " "))
  -- more plug-ins than before, a plug-in without WAK (its id at its end), an empty chain, and no chain here at all
  local nowak = "BYPASS 0 0 0\n" .. EQ .. "\nQUFB1AAAA\n>"
  got = ids("\n" .. mirror.with_fxids(here, chain(fx(COMP, 1), nowak, fx(EQ, 1)), {}))
  assert(#got == 3 and got[1] == "{D}" and got[2] == "{NEW-5}" and got[3] == "{NEW-6}", "longer chain: " .. table.concat(got, " "))
  local w = "QUFB1AAAA\n>\nFXID {NEW-7}\n>"
  assert(mirror.with_fxids(here, chain(nowak), {}):sub(-#w) == w, "no WAK: at the plug-in's end")
  assert(mirror.with_fxids(here, "", {}) == "", "an empty chain stays empty")
  assert(#ids("\n" .. mirror.with_fxids("<TRACK\n>\n", chain(fx(COMP, 1)), {})) == 1, "a track with no chain yet: new ids")
  -- a container is one place; what's in it is left to REAPER (shortcut in with_fxids)
  local cont = "BYPASS 0 0 0\n<CONTAINER Container \"\"\n" .. fx(EQ, 1) .. "\n>\nFLOATPOS 0 0 0 0\nWAK 0 0"
  got = ids("\n" .. mirror.with_fxids("<TRACK\n" .. chain(cont:gsub("WAK 0 0$", "FXID {K}\nWAK 0 0")) .. "\n>\n", chain(cont), {}))
  assert(#got == 1 and got[1] == "{K}", "a container keeps its id, nothing added inside: " .. table.concat(got, " "))
end

-- 2 + 3 through mirror.apply: the band replaces ReaComp + Hop with ReaComp + ReaEQ (ld4 b5's chain change)
local OID = "T-ME-1-1"
local function track_with(body)
  local t = F.add_track("Gtr", nil, body)
  t.ext.band_oid = OID
  return t
end
do
  local t = track_with(chain(fx(COMP, 1, "{C}"), fx(HOP, 0, "{H}")) .. "\n")
  t.ext.band_local_fx = "{H}for=hop;"
  local state = mirror.fxchain("<TRACK\n" .. chain(fx(COMP, 2, "{X}"), fx(EQ, 3, "{Y}")) .. "\n>\n") -- (as it travels: no ids)
  assert(not state:find("FXID", 1, true), "the band's chain travels without ids")
  local ok, h = mirror.apply(F.proj, { obj = "fx", oid = "F-ME-1-1", track = OID, name = "Gtr", state = state }, "C:/fxid/media", false)
  assert(ok, "applied")
  local got = ids("\n" .. t.body)
  assert(#got == 2 and got[1] == "{C}" and got[2] ~= "{H}" and got[2] ~= "{C}", "ReaComp kept {C}, ReaEQ its own id, not the Hop's: " .. table.concat(got, " "))
  -- 3: what goes out is worked out from the chain without ids, so a chain that has them reads as the band's: no resend, no new hash
  local after = select(2, reaper.GetTrackStateChunk(t, "", false))
  assert(mirror.fxchain(after) == state, "read back as sent")
  assert(h == mirror.fx_hash(state), "the hash it lands with is the band's")
  -- (and as REAPER left a chain set before rt-fxid, its ids by place: the same hash, so updating sends no track's plug-ins again)
  local before = "<TRACK\n" .. chain(fx(COMP, 2, "{C}"), fx(EQ, 3, "{H}")) .. "\n>\n"
  assert(mirror.track_head_parts(before, "").fxh == mirror.track_head_parts(after, "").fxh, "the same hash with the old ids or the new")
  -- a knob turned by the band: both keep their ids (nothing looks new to what's keyed by id)
  local state2 = state:gsub("QUFB3AAAA", "QUFB4AAAA")
  assert(mirror.apply(F.proj, { obj = "fx", oid = "F-ME-1-1", track = OID, name = "Gtr", state = state2 }, "C:/fxid/media", false))
  local got2 = ids("\n" .. t.body)
  assert(got2[1] == got[1] and got2[2] == got[2], "a knob change keeps every id: " .. table.concat(got2, " "))
end

-- 4 the master: SonoBus stays at the end with its own id; the band's plug-ins get theirs from the song's places only
do
  local m = F.master
  m.body = chain(fx(COMP, 1, "{MC}"), fx('<VST "VST3: SonoBus (Sonosaurus)" sonobus.vst3 0 "" 1{x} ""', 0, "{SB}")) .. "\n"
  local function blocks(body) local out = {}; for b in body:gmatch("BYPASS[^\n]*\n([^\n]+)") do out[#out + 1] = b end; return out end
  rawset(reaper, "TrackFX_GetCount", function(tr) return #blocks(tr.body or "") end)
  rawset(reaper, "TrackFX_GetNumParams", function() return 0 end)
  rawset(reaper, "TrackFX_GetFXName", function(tr, i) local b = blocks(tr.body or "")[i + 1]; return b ~= nil, b and b:match('^<%u+ "([^"]*)"') or "" end)
  rawset(reaper, "TrackFX_GetFXGUID", function(tr, i)
    local k = -1
    for l in (tr.body or ""):gmatch("[^\n]+") do if l:match("^BYPASS ") then k = k + 1 elseif k == i and l:match("^FXID ") then return l:match("^FXID (%S+)") end end
  end)
  local state = mirror.fxchain("<TRACK\n" .. chain(fx(COMP, 5), fx(EQ, 1)) .. "\n>\n")
  assert(mirror.apply(F.proj, { obj = "fx", oid = "F-MASTER", track = mirror.MASTER, name = "Master", state = state }, "C:/fxid/media", false))
  local got = ids("\n" .. m.body)
  assert(#got == 3 and got[1] == "{MC}" and got[3] == "{SB}" and got[2] ~= "{SB}" and got[2] ~= "{MC}",
    "master: ReaComp kept, ReaEQ new, SonoBus its own at the end: " .. table.concat(got, " "))
  assert(m.body:find("SonoBus", 1, true) > m.body:find("ReaEQ", 1, true), "the live mix stays last")
end
reaper.genGuid = real_gen
print("ok rt-fxid")
