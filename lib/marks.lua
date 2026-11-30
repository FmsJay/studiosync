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
--   num     the number it asks for (REAPER's "1", "2"), compared and hashed since rt-c2 (mirror.HV 15): a renumbering travels. Every computer
--           numbers the song's markers by one rule (marks.numbers): each gets its asked-for number, two asking for one (made at once on two
--           computers) the lower oid keeps it and the other takes the lowest number free. REAPER's numbers here are put so (marks.renumber), and
--           what each asked for is kept per GUID (marks.SEC "n:<guid>"), so a marker moved off its number by that rule reads as unchanged, and only
--           a number that isn't the rule's is a person's renumbering. docs/rt/rt-c2.md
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
marks.KEYS = { "region", "at", "beat", "name", "color", "lane", "render", "num" } -- (what's compared and hashed; num since rt-c2)

function marks.usable() return reaper.GetRegionOrMarker ~= nil and reaper.GetSetRegionOrMarkerInfo_String ~= nil end
local function guid_of(proj, h) return h and select(2, reaper.GetSetRegionOrMarkerInfo_String(proj, h, "GUID", "", false)) or "" end
local function ext(proj, k) return select(2, reaper.GetProjExtState(proj, marks.SEC, k)) end
local function int_ext(proj, pre, guid) return guid ~= "" and math.tointeger(tonumber(ext(proj, pre .. guid))) or nil end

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
-- What's compared and hashed: every field, in one order. Pure.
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
-- none yet (an apply: the next look names it). `peek`: nothing written and nothing renumbered (History's preview reads the song so).
function marks.read(proj, user, peek)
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
        if not peek then reaper.SetProjExtState(proj, marks.SEC, x.guid, oid) end
      end
    end
  end
  if first and not peek then reaper.SetProjExtState(proj, marks.SEC, "converted", "1") end
  -- (numbers, rt-c2: what each asks for (n:), the number it was last read or put at here (p:): one off that is a person's renumbering)
  for _, x in ipairs(list) do
    local now = math.tointeger(tonumber(x.m.num))
    x.n, x.p = int_ext(proj, "n:", x.guid), int_ext(proj, "p:", x.guid)
    x.ask, x.region = x.n or now, x.m.region
    if x.oid and x.p and now ~= x.p then x.ask = now end
  end
  if not peek then marks.renumber(proj, list) end
  for _, x in ipairs(list) do
    if x.oid and x.guid ~= "" and not peek then
      if x.ask ~= x.n then reaper.SetProjExtState(proj, marks.SEC, "n:" .. x.guid, tostring(x.ask or "")) end
      local now = math.tointeger(tonumber(x.m.num))
      if now ~= x.p then reaper.SetProjExtState(proj, marks.SEC, "p:" .. x.guid, tostring(now or "")) end
    end
    x.state = marks.state(proj, x.m, mode)
    x.state.num = x.ask
    x.hash = marks.hash(x.state)
  end
  return list
end

-- The rule every computer numbers the song's markers by, from what each asks for: list[k] = { oid, region (true for a region), ask }, ->
-- numbers[k]. Regions and markers are numbered apart, as REAPER does. One with no oid yet (made here, not looked at) keeps what it asks for.
-- Each other gets its number; two asking for one, the lower oid keeps it and the other takes the lowest number free (after every kept one).
-- The same list gives the same numbers on every computer. An ask outside 0..999999 is none (REAPER's numbers are ints). Pure.
local function sane(n) n = math.tointeger(n); return n and n >= 0 and n < 1000000 and n or nil end
function marks.numbers(list)
  local out, taken, order, lost = {}, { [true] = {}, [false] = {} }, {}, {}
  for k, x in ipairs(list) do
    local r = x.region and true or false
    if not x.oid then out[k] = x.ask; if x.ask then taken[r][x.ask] = true end else order[#order + 1] = k end
  end
  table.sort(order, function(a, b)
    local x, y = list[a], list[b]
    local wx, wy = sane(x.ask) or math.huge, sane(y.ask) or math.huge
    if wx ~= wy then return wx < wy end
    return x.oid < y.oid
  end)
  for _, k in ipairs(order) do
    local x = list[k]
    local r = x.region and true or false
    local a = sane(x.ask)
    if a and not taken[r][a] then out[k], taken[r][a] = a, true else lost[#lost + 1] = k end
  end
  for _, k in ipairs(lost) do
    local r, n = list[k].region and true or false, 1
    while taken[r][n] do n = n + 1 end
    out[k], taken[r][n] = n, true
  end
  return out
end
-- REAPER's numbers here put at the rule's (marks.read's list, each with its `ask`): those off it first to numbers past every one (REAPER
-- refuses a number taken), then each to its own; a region's render row goes with it. Each x.m.num says its number after.
function marks.renumber(proj, list)
  local rule, off, top = marks.numbers(list), {}, 0
  for k, x in ipairs(list) do
    local now = math.tointeger(tonumber(x.m.num))
    top = math.max(top, now or 0, rule[k] or 0)
    if x.oid and x.guid ~= "" and rule[k] and rule[k] ~= now then off[#off + 1] = k end
  end
  if #off == 0 then return end
  local hs = {}
  for j, k in ipairs(off) do
    hs[j] = reaper.GetRegionOrMarker(proj, -1, list[k].guid)
    if hs[j] then reaper.SetRegionOrMarkerInfo_Value(proj, hs[j], "I_NUMBER", top + j) end
  end
  local by_oid, held, freed = nil, {}, {}
  for j, k in ipairs(off) do
    local x = list[k]
    if hs[j] then
      reaper.SetRegionOrMarkerInfo_Value(proj, hs[j], "I_NUMBER", rule[k])
      local was = x.m.num
      x.m.num = math.tointeger(reaper.GetRegionOrMarkerInfo_Value(proj, hs[j], "I_NUMBER")) or rule[k]
      if x.m.region then by_oid = band.set_render(proj, x.m.num, x.m.render or {}, by_oid); freed[#freed + 1] = was end
    end
  end
  for _, x in ipairs(list) do if x.m.region then held[x.m.num] = true end end
  for _, n in ipairs(freed) do if not held[n] then by_oid = band.set_render(proj, n, {}, by_oid) end end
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
      local o = { kind = "marker", oid = x.oid, state = x.state, hash = x.hash, guid = x.guid }
      objs[#objs + 1], by_oid[x.oid] = o, o
    end
  end
end
-- A record made before numbers counted (its version's hv below 15, rt-c2) that reads as its version but for the number: REAPER's number here
-- was this computer's own then. The version's number is the one it asks for from now on (the next read puts it there), so nothing goes out
-- for it. Once: `h`, the record's hash, is the older build's (a record already adopted holds this build's hash of the version). The look's
-- (W.one). -> true when adopted (o's state and hash now the version's)
function marks.adopt(proj, o, ev, h)
  if type(ev) ~= "table" or ev.gone or (tonumber(ev.hv) or 0) >= 15 or type(ev.state) ~= "table" or (o.guid or "") == "" then return false end
  if h == marks.hash(ev.state) then return false end
  local st = {}
  for k, v in pairs(o.state) do st[k] = v end
  st.num = ev.state.num
  if marks.hash(st) ~= marks.hash(ev.state) then return false end
  reaper.SetProjExtState(proj, marks.SEC, "n:" .. o.guid, tostring(math.tointeger(tonumber(st.num)) or ""))
  o.state, o.hash = st, marks.hash(st)
  return true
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
    for _, pre in ipairs({ "", "n:", "p:" }) do reaper.SetProjExtState(proj, marks.SEC, pre .. x.guid, "") end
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
  -- (the number it asks for: the read below puts it there, or where the rule says. rt-c2)
  if guid ~= "" then reaper.SetProjExtState(proj, marks.SEC, "n:" .. guid, tostring(math.tointeger(tonumber(st.num)) or "")) end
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
