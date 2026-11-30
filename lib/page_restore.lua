-- History's restores and undos (the panel's Restore page went with WP11; the web's History, lib/webrestore.lua, runs these): a change shown
-- in REAPER, a moment or saved version restored, a change undone, a side room or fork opened at a point. The caller hands over what it
-- shares (R.init: b(), cfg(), proj(), view()) and the entries (R.test.entries); what changes as you work is asked for at every call.
local band = require("band")
local sync, recall, mirror = require("sync"), require("recall"), require("mirror")
local R = {}
local E, dir
function R.init(env) E, dir = env, env.dir end
local entries = {}
-- Where a change happened, shown: its item selected with the edit cursor at it, or its track selected; scrolled into view and flashed in
-- the arrange view. -> nil, or why not. (James, 0.59.32: from "Since you were last here", a change you could read about but not find.)
function R.show_change(proj, e)
  local mirror = require("mirror")
  mirror.index_for(proj)
  local item = e.obj == "item" and not e.gone and mirror.find(proj, "item", e.oid)
  local track = item and reaper.GetMediaItem_Track(item)
    or (e.obj == "track" and not e.gone and mirror.find(proj, "track", e.oid))
    or (type(e.track) == "string" and e.track ~= "" and mirror.find(proj, "track", e.track)) or nil
  if not (item or track) then return e.gone and "it was deleted: Undo this change brings it back" or "it isn't in the project any more" end
  reaper.PreventUIRefresh(1)
  if item then
    reaper.SelectAllMediaItems(proj, false)
    reaper.SetMediaItemSelected(item, true)
    reaper.SetEditCurPos2(proj, reaper.GetMediaItemInfo_Value(item, "D_POSITION"), true, false)
  elseif tonumber(e.pos) then reaper.SetEditCurPos2(proj, tonumber(e.pos), true, false) end
  if track then
    reaper.SetOnlyTrackSelected(track)
    reaper.Main_OnCommandEx(40913, 0, proj) -- Track: Vertical scroll selected tracks into view
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
end
-- What going back to entries[i] brings: a saved version (`point`, its recall.list row) that holds the project's own map is restored to exactly
-- that (mirror.plan_known); one saved before 0.59.45, or a moment in History, by time as before. Round 1 review, 0.59.45 (one file read per
-- restore of a saved version).
-- A moment in History goes by the settled plan, as the web page's restore and its preview do (lib/histhear.lua settle): what sat on a track
-- deleted before that moment went with it, though mirror's plan still names it (deleting a track sends nothing for its items), so every
-- restore to there said some changes "couldn't change here yet", for good (Cross Test: 12 of 14 items. rt-history). `anywhere`: for another
-- project (a side room made to look at that moment), so nothing is judged by what's in this one.
local function plan_for(i, point, scope, anywhere)
  local b, cfg = E.b(), E.cfg()
  local known = point and point.file and recall.known(cfg, b.song, b.room, point.file) -- (its sidecar: Round 2 review, 0.59.46)
  if known then
    local by_id, rdir = {}, sync.room_dir(cfg, b.song, b.room)
    for _, e in ipairs(entries) do if e.id then by_id[e.id] = e end end
    return mirror.plan_known(entries, known, function(id) return by_id[id] or mirror.event_file(rdir, id) end, scope)
  end
  local histhear, proj = require("histhear"), E.proj()
  return histhear.settle(mirror.plan_restore(entries, i, scope), not anywhere and function(oid) return histhear.here(proj, oid) end or nil)
end
-- "Restore whole project to here": the map then, then the objects, as one act. The timeline change carries the act, so "Undo this change" on
-- any of its rows takes the map back too (undo_change).
local function restore_whole(i, point, opts)
  local b, cfg, proj, view = E.b(), E.cfg(), E.proj(), E.view()
  opts.act = string.format("%s-%s-r%d", sync.id_user(cfg.user), os.date("!%Y%m%d%H%M%S"), math.random(0, 999999))
  sync.restore_timeline(proj, cfg, b.song, b.room, entries, i, view.session, nil, opts.act)
  return mirror.revert(proj, cfg, b.song, b.room, plan_for(i, point), opts)
end
-- "Restore selected tracks to here" (scope: mirror.selection_scope).
local function restore_tracks(i, point, scope, opts)
  local b, cfg, proj = E.b(), E.cfg(), E.proj()
  return mirror.revert(proj, cfg, b.song, b.room, plan_for(i, point, scope), opts)
end
-- "Undo this change": the change and the rest of its moment. On a whole-song Restore's row, the tempo map and markers it put in go back first,
-- as StudioSync's Undo takes back an act's (sync.undo_timeline): the items then land under today's map, and what REAPER moves for it reads the
-- same in beats, no edit of yours (lib/beats.lua). Only where the map is still the Restore's and yours to change. James, 2026-11-21 (rt-edits
-- round 6 question 1 (b)).
-- The plan for undoing entries[i] and the rest of its moment (undo.moment), and who else changed them since: StudioSync's Undo rule
-- (lib/undo.lua undo.plan), built on what this computer holds. rt-sync2i
local function undo_plan(i)
  local b, cfg, proj = E.b(), E.cfg(), E.proj()
  local room_dir = sync.room_dir(cfg, b.song, b.room)
  local function read(id) return mirror.event_file(room_dir, id) end
  local undo = require("undo")
  return undo.plan(entries, undo.moment(entries, i), read, function(oid)
    local _, h, kev = mirror.known(proj, oid)
    if (kev or "") == "" then return nil end
    return read(kev) or { id = kev, oid = oid, gone = h == "" or nil, stub = true }
  end)
end
local function undo_change(i, opts)
  local b, cfg, proj, view = E.b(), E.cfg(), E.proj(), E.view()
  local e, tl = entries[i], nil
  if e and e.act and opts.can(cfg.user, nil, nil) then
    for j = #entries, 1, -1 do
      local x = entries[j]
      if x.kind == "timeline" and x.restored and x.act == e.act and type(x.tempo) == "table" then tl = j; break end
    end
  end
  if tl then
    local ok, changed = pcall(sync.undo_timeline, proj, cfg, b.song, b.room, entries, tl, { restored = true }, view.session)
    if not ok then band.log("undo: the tempo map and markers stay as they are (" .. tostring(changed) .. ")") end
  end
  return mirror.revert(proj, cfg, b.song, b.room, (undo_plan(i)), opts)
end
-- A new room put back to History's point i (a saved version's `point`, or nil), touching nobody's work: a look (archive it on Rooms when
-- heard), or a fork to work on (`extra`: the fork's origin for its room.json; lib/forks.lua, James, rt: "fork from a restore point"). what:
-- words for the point ("at 'label'"). Its Live sync is started. The panel's Open in side room / Fork from here and the web's History
-- (lib/webrestore.lua, rt-chathist). -> the project, words for the log; or nil, why.
local function scripts_dir() return dir or debug.getinfo(1, "S").source:match("^@?(.*)[/\\]lib[/\\][^/\\]+$") or "." end
function R.open_at(i, point, what, name, extra)
  local b, cfg, proj, view = E.b(), E.cfg(), E.proj(), E.view()
  local p, why = require("rooms").create(proj, cfg, b, name, nil, extra)
  if not p then return nil, why end
  local room_can = sync.authority(cfg, b.song, name, view.session)
  local plan = plan_for(i, point, nil, true)
  sync.restore_timeline(p, cfg, b.song, name, entries, i, view.session, b.room)
  local words = "'" .. name .. "' is the project as it was " .. what .. ": " .. tostring(mirror.revert(p, cfg, b.song, name, plan, { at_once = true, can = room_can, mode = "claims", exact = true }))
  local beat = tonumber(reaper.GetExtState(band.SECTION, "live " .. tostring(p)))
  if not (beat and reaper.time_precise() - beat < 5) then band.start_live(scripts_dir()) end
  return p, words
end
R.test = { plan_for = plan_for, entries = function(list) entries = list end, restore_whole = restore_whole, restore_tracks = restore_tracks, undo_change = undo_change, undo_plan = undo_plan } -- (tests/test_0_60_rt_histhear_panel.lua, test_0_60_rt_answers.lua)

return R
