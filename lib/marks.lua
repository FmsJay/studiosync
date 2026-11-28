-- StudioSync: the song's markers and regions as objects of their own (rt-sync2 Recommendation 3, built in rt-sync3a: docs/rt/rt-sync3a.md).
-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Each marker and region is an object (oid "K-..."), sent, judged, merged, undone and counted in Health's codes like a track or an item, by
-- lib/look.lua, lib/judge.lua, lib/undo.lua and mirror.contents. The tempo map stays one object (the "timeline" change, lib/sync.lua). Before
-- this the markers travelled inside the timeline, newest wins: a marker added a second before a bandmate's tempo change was lost.
--
-- Its state (a table, merged per field as a track's settings are: mirror_merge.merge_track):
--   region  1 or 0
--   at      its place, and a region's end, as one field (so a move and a resize made at once don't make a region end before it starts): quarter
--           notes where the project's timebase keeps markers on their beats (1, 2: `beat` = 1), else seconds; both to 1e-6 (beats.q6)
--   name, color (band.color_out's), lane (REAPER 7.62+'s ruler lane, nil for the first), render (a region's render matrix row: track ids)
--   num     REAPER's number for it where it was made: asked for when it's added here, never compared or hashed (REAPER refuses a number one of
--           this computer's own markers has, so two made at once on two computers may number differently: each computer's own, as before rt-edits)
--
-- Which REAPER marker holds which oid is this computer's own (markers carry no P_EXT): marks.SEC maps REAPER's GUID for it to the oid.
-- An existing song's markers become objects the first time this build reads the project (marks.SEC "converted" not set yet): each gets the oid
-- "K-OLD<k>-<num>-<region>", from what every computer holding the same timeline reads alike (its number and kind, k counting repeats in
-- REAPER's order), so two computers converting at once give each marker the same oid and nothing is doubled; the look then sends those not
-- in the room yet (one conversion), and re-anchors those that are (marks.anchor). Markers made after it get mirror.new_oid's.
local band = require("band")
local beats = require("beats")
local marks = {}

marks.SEC = "BandSync.marks"
marks.KEYS = { "region", "at", "beat", "name", "color", "lane", "render" } -- (what's compared and hashed: not num)

function marks.usable() return reaper.GetRegionOrMarker ~= nil and reaper.GetSetRegionOrMarkerInfo_String ~= nil end
local function guid_of(proj, h) return h and select(2, reaper.GetSetRegionOrMarkerInfo_String(proj, h, "GUID", "", false)) or "" end
local function ext(proj, k) return select(2, reaper.GetProjExtState(proj, marks.SEC, k)) end

-- A reading (band.marker_at's) as the state that travels. `mode`: beats.project_mode(proj). Pure but for REAPER's TimeMap2.
function marks.state(proj, m, mode)
  local beat = (mode == 1 or mode == 2) and reaper.TimeMap2_timeToQN ~= nil
  local function at(t) return beats.q6(beat and reaper.TimeMap2_timeToQN(proj, t) or t) end
  return { region = m.region and 1 or 0, at = at(m.pos) .. (m.region and (" " .. at(m["end"])) or ""), beat = beat and 1 or nil, name = m.name or "",
    color = tonumber(m.color) ~= 0 and m.color or nil, lane = m.lane, num = m.num, render = m.render and table.concat(m.render, " ") or nil }
end
local function word(v)
  if v == nil then return "" end
  if type(v) == "number" then return string.format("%.10g", v) end
  return tostring(v)
end
-- What's compared and hashed: every field but its number, in one order. Pure.
function marks.line(st)
  local t = {}
  for _, k in ipairs(marks.KEYS) do t[#t + 1] = k .. "=" .. word(type(st) == "table" and st[k] or nil) end
  return table.concat(t, "\n")
end
function marks.hash(st) return require("mirror").hash("K\n" .. marks.line(st)) end
-- A bandmate's state, before anything reads it: the fields above and nothing else, each of its type and size. Pure.
local SIZE = { at = 64, name = 1024, render = 8192 }
function marks.valid(st)
  if type(st) ~= "table" or (st.region ~= 0 and st.region ~= 1) or type(st.at) ~= "string" or type(st.name) ~= "string" then return false end
  local a, b = marks.place(nil, { at = st.at })
  if not a or a ~= a or b ~= b or math.abs(a) > 1e9 or math.abs(b) > 1e9 then return false end
  for k, v in pairs(st) do
    if type(k) ~= "string" then return false end
    if k == "at" or k == "name" or k == "render" then
      if type(v) ~= "string" or #v > SIZE[k] then return false end
    elseif k == "region" or k == "beat" or k == "color" or k == "lane" or k == "num" then
      if type(v) ~= "number" or v ~= v or math.abs(v) > 1e12 then return false end
    else return false end
  end
  return true
end
-- Its place and end in seconds here. Pure but for REAPER's TimeMap2. -> pos, end (nil when it can't be read)
function marks.place(proj, st)
  local a, b = tostring(type(st) == "table" and st.at or ""):match("^(%S+)%s*(%S*)$")
  a, b = tonumber(a), tonumber(b)
  if not a then return nil end
  if tonumber(st.beat) == 1 and reaper.TimeMap2_QNToTime then
    a = reaper.TimeMap2_QNToTime(proj, a)
    b = b and reaper.TimeMap2_QNToTime(proj, b)
  end
  return a, b or a
end

-- The song's markers here, each { oid, guid, i (REAPER's index), m (the reading), state, hash }, their ids settled: one REAPER knows keeps
-- its oid; on the project's first read, one from before gets its K-OLD oid; any other gets a new one when `user` is given (the look), else
-- none yet (an apply: the next look names it).
function marks.read(proj, user)
  if not marks.usable() then return {} end
  local try, mode, list, i = band.colour_try(proj), beats.project_mode(proj), {}, 0
  while true do
    local m, h = band.marker_at(proj, i, try)
    if m == nil then break end
    if m then list[#list + 1] = { i = i, m = m, guid = guid_of(proj, h) } end
    i = i + 1
  end
  local first, taken, repeats = ext(proj, "converted") == "", {}, {}
  for _, x in ipairs(list) do
    local oid = x.guid ~= "" and ext(proj, x.guid) or ""
    if oid ~= "" and not taken[oid] then x.oid, taken[oid] = oid, true end
  end
  for _, x in ipairs(list) do
    if not x.oid and x.guid ~= "" then
      local oid
      if first then
        local base = string.format("%d-%d", math.tointeger(tonumber(x.m.num)) or 0, x.m.region and 1 or 0)
        local k = (repeats[base] or 0) + 1
        repeats[base] = k
        oid = "K-OLD" .. (k > 1 and tostring(k) or "") .. "-" .. base
      elseif user then oid = require("mirror").new_oid("K", user) end
      if oid and not taken[oid] then
        x.oid, taken[oid] = oid, true
        reaper.SetProjExtState(proj, marks.SEC, x.guid, oid)
      end
    end
  end
  if first then reaper.SetProjExtState(proj, marks.SEC, "converted", "1") end
  for _, x in ipairs(list) do
    x.state = marks.state(proj, x.m, mode)
    x.hash = marks.hash(x.state)
  end
  return list
end

-- A converted marker's first version (no base_ev): two computers converting at once each send one, and the judge merges them from nothing
-- (judge.settled's opt.root, mirror.event_file), so the same reading is one version and later changes merge as any do. Pure.
function marks.root(x)
  return type(x) == "table" and x.obj == "marker" and not x.gone and x.base_ev == nil and type(x.oid) == "string" and x.oid:find("^K%-OLD") ~= nil
end
-- A converted marker the room already holds (another computer converted it first, and it may have been changed or deleted since): the room's
-- version is this one, read from an older file here (a late joiner's copy of the song), not a change of this person's. Its record names that
-- version, and where it reads otherwise here the room's is put in place. Called by the look for a K-OLD object with no record. -> true when
-- the room has it (anchored, put in place, or waiting for a version on its way), false when it's new to the room: the look sends it.
function marks.anchor(proj, room_dir, o)
  local mirror, evindex = require("mirror"), require("evindex")
  if #evindex.versions(room_dir, o.oid) == 0 then evindex.load(room_dir) end -- (the whole room once, before a first catch-up has read it)
  local s = mirror.judge(proj, o.oid, room_dir, {})
  if not s.complete then return true end
  local v = s.v
  if not v or v.stub then return false end
  local order = mirror.order_of(v)
  if v.gone then
    marks.apply(proj, { oid = o.oid, gone = true })
    mirror.remember(proj, o.oid, v.rev, "", v.id, order)
  elseif type(v.state) == "table" and marks.hash(v.state) == o.hash then
    mirror.remember(proj, o.oid, v.rev, o.hash, v.id, order)
  else
    local ok, h = marks.apply(proj, v)
    if ok then mirror.remember(proj, o.oid, v.rev, h, v.id, order) end
  end
  return true
end

-- The look's objects: { kind = "marker", oid, state, hash } for each (lib/mirror.lua's scan and quick_scan).
function marks.objects(proj, user, objs, by_oid)
  for _, x in ipairs(marks.read(proj, user)) do
    if x.oid then
      local o = { kind = "marker", oid = x.oid, state = x.state, hash = x.hash }
      objs[#objs + 1], by_oid[x.oid] = o, o
    end
  end
end

-- A version put in place here (mirror.apply): changed where REAPER has it, added where it hasn't, deleted when gone. -> true, the hash it reads
-- as here now ("" when gone), or false (no marker calls in this REAPER).
function marks.apply(proj, ev)
  if not marks.usable() then return false end
  local x
  for _, y in ipairs(marks.read(proj)) do if y.oid == ev.oid then x = y; break end end
  local st = ev.state
  local rgn = type(st) == "table" and tonumber(st.region) == 1
  if x and (ev.gone or (x.m.region and true or false) ~= rgn) then -- (a marker can't become a region: the other goes, this one comes)
    reaper.DeleteProjectMarkerByIndex(proj, x.i)
    reaper.SetProjExtState(proj, marks.SEC, x.guid, "")
    x = nil
  end
  if ev.gone then return true, "" end
  local pos, rend = marks.place(proj, st)
  if not pos then return true, "" end
  local name, color = tostring(st.name or ""), band.color_in(st.color)
  local h, guid
  if x then
    reaper.SetProjectMarkerByIndex2(proj, x.i, rgn, pos, rgn and rend or pos, -1, name, color, name == "" and 1 or 0)
    guid = x.guid
    h = reaper.GetRegionOrMarker(proj, -1, guid)
  else
    if reaper.AddRegionOrMarker then
      h = reaper.AddRegionOrMarker(proj, rgn, pos, rgn and rend or pos, name, math.tointeger(tonumber(st.num)) or -1, color)
    else -- (before REAPER 7.72: found again by its number, which AddProjectMarker2 gives back)
      local num = reaper.AddProjectMarker2(proj, rgn, pos, rgn and rend or pos, name, math.tointeger(tonumber(st.num)) or -1, color)
      for i = 0, reaper.CountProjectMarkers(proj) - 1 do
        local _, r, _, _, _, n = reaper.EnumProjectMarkers3(proj, i)
        if (r and true or false) == rgn and n == num then h = reaper.GetRegionOrMarker(proj, i, ""); break end
      end
    end
    guid = guid_of(proj, h)
    if guid ~= "" then reaper.SetProjExtState(proj, marks.SEC, guid, ev.oid) end
  end
  if h then
    if color == 0 and (reaper.GetRegionOrMarkerInfo_Value(proj, h, "I_CUSTOMCOLOR") or 0) ~= 0 then reaper.SetRegionOrMarkerInfo_Value(proj, h, "I_CUSTOMCOLOR", 0) end
    if st.lane then reaper.SetRegionOrMarkerInfo_Value(proj, h, "I_LANENUMBER", tonumber(st.lane) or 0) end
    if rgn then
      local render = {}
      for id in tostring(st.render or ""):gmatch("%S+") do render[#render + 1] = id end
      band.set_render(proj, math.floor(reaper.GetRegionOrMarkerInfo_Value(proj, h, "I_NUMBER")), render)
    end
  end
  for _, y in ipairs(marks.read(proj)) do if y.guid == guid and guid ~= "" then return true, y.hash end end
  return true, marks.hash(st)
end

return marks
