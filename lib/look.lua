-- The look (docs/rt/rt-sync2.md 5d; rt-sync2 phase 9, rt-sync2k): mirror.watch and its parts (W.*), with the quick look's side of it
-- (rt-look), moved out of lib/mirror.lua whole. mirror keeps reading and writing REAPER (scan, quick_scan, item and track state, apply, find,
-- known / remember); this is the pass over them that says what goes out and what's put back.
-- look.install(mirror, P) defines all of it on `mirror` (mirror.watch, mirror.W, mirror.user_edited ...), at the place in mirror.lua's
-- loading where it always was, so callers, tests and tools/soak/node.lua don't change. `P`: mirror's own locals the look uses. A mirror loaded
-- again (the tests) installs its own, as before. The body is install's, left unindented so it reads (and blames) as it did in mirror.lua.
local look = {}

function look.install(mirror, P)
local beats, rank, recs = P.beats, P.rank, P.recs
local band_json = P.band_json
local drop_kept_automation = P.drop_kept_automation
local event_file = P.event_file
local ext = P.ext
local fx_open_now = P.fx_open_now
local held_back_clear = P.held_back_clear
local held_back_set = P.held_back_set
local itm_oid = P.itm_oid
local keep_automation = P.keep_automation
local keep_track = P.keep_track
local knobs_agreed = P.knobs_agreed
local knobs_as_left = P.knobs_as_left
local loaded = P.loaded
local local_track = P.local_track
local new_act = P.new_act
local new_look = P.new_look
local perm_name = P.perm_name
local plugin_keys = P.plugin_keys
local remember = P.remember
local trk_oid = P.trk_oid

-- mirror.watch's parts (split, 0.59.40): each takes the pass's shared state `w` (made in mirror.watch) and does what its
-- inline code did. w.sent and w.back count what went out and what was put back.
local W = {}
mirror.W = W -- (tests drive a part on its own: tests/test_0_59_46_engine.lua)
-- { owner, name } for the tracks in `oids` (by name, as of `names`) that someone else has claimed, out of this person's reach
function W.others_claims(w, oids, names)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  local list = {}
  for _, oid in ipairs(oids) do
    local name = names(oid)
    if name and name ~= "" and w.is_claimed and w.is_claimed(name) and not opts.can(me, name) then
      list[#list + 1] = { w.owner_of(name), name }
    end
  end
  return list
end
-- -> true when the pass stops here (a chain only comes back in front, stopped)
function W.keep_held(w)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  -- A folder or bus holding a bandmate's claimed part isn't deleted (James, 2026-11-02): their part would lose its routing
  -- with no say of theirs. Before anything else is looked at: its folder's tracks read as changed now, and would go out.
  for oid, held in pairs(holds) do
    local rev, h = mirror.known(proj, oid)
    if not by_oid[oid] and rev and h ~= "" then
      local theirs = others_claims(held.oids, function(x) return held.names[x] end)
      if #theirs > 0 then
        if reaper.EnumProjects(-1) ~= proj or reaper.GetPlayStateEx(proj) ~= 0 then return true end -- (a chain only comes back in front, stopped)
        -- (REAPER's Remove tracks takes a folder's tracks with it, so they come back too, parts and all. One still here only
        -- needs its folder setting back)
        local function bring(x)
          local _, _, evid, order = mirror.known(proj, x)
          local ev = event_file(room_dir, evid)
          if ev and not ev.gone then
            local ok, hash = mirror.apply(proj, ev, media, opts.local_mix)
            if ok then remember(proj, x, ev.rev, hash, ev.id, order) end
          end
        end
        local tracks = { oid, table.unpack(held.oids) }
        for _, x in ipairs(tracks) do
          local was_gone = not by_oid[x]
          bring(x)
          if was_gone then
            kept_back[x] = true
            for _, p in ipairs(mirror.PARTS) do bring(p .. x:sub(2)) end
          end
        end
        sync.put_back(string.format("%s holds %s: it's back, as deleting it would take them out of it. Ask them to move out of it first",
          held.name ~= "" and held.name or "That track", mirror.whose(theirs)))
        w.back = w.back + 1
      end
    end
  end
end
function W.credit(w)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  -- A copy of a part someone else has claimed goes out as yours, under a name of its own, and says whose it was: claims go by
  -- name, so as a second "Keys" it would be theirs, and refused.
  for _, o in ipairs(objs) do
    local from = o.kind == "track" and select(2, reaper.GetSetMediaTrackInfo_String(o.ptr, "P_EXT:band_copy_of", "", false)) or ""
    if from ~= "" then
      reaper.GetSetMediaTrackInfo_String(o.ptr, "P_EXT:band_copy_of", "", true)
      local name = o.state.name
      if opts.mode ~= "driver" and w.is_claimed and w.is_claimed(name) and not opts.can(me, name) then
        local who, label, n = w.owner_of(name), name .. " (" .. me .. "'s copy)", 1
        local function taken(x)
          for _, t in ipairs(objs) do if t.kind == "track" and t ~= o and t.state.name == x then return true end end
        end
        while taken(label) do n = n + 1; label = string.format("%s (%s's copy %d)", name, me, n) end
        reaper.GetSetMediaTrackInfo_String(o.ptr, "P_NAME", label, true)
        o.state.name = label
        o.hash = mirror.track_hash(o.state, opts.local_mix)
        credit[o.oid] = string.format("%s copied %s's %s as '%s'. The original isn't touched", me, who, name, label)
        band.log(credit[o.oid])
      end
    end
  end
end
-- Says so when what changes on a bus, a folder or the master changes how a bandmate's claimed part sounds. Nothing's
-- refused for that: the part itself isn't touched. Once a minute per track at most, or a fader dragged about says it each time.
function W.bus_note(w, o, name, last)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  local at = o.kind == "track" and o.oid or o.track
  local what = o.kind == "fx" and "the plug-ins on" or o.kind == "env" and "the automation on"
  if o.kind == "track" and last and type(last.state) == "table" then
    -- (with Local mixing on, faders, pan and width here are your own and don't go out: not said. 0.59.14)
    for _, f in ipairs(opts.local_mix and { "mute", "fxen", "phase" } or { "vol", "pan", "mute", "fxen", "phase", "width" }) do
      if tostring(o.state[f]) ~= tostring(last.state[f]) then what = "the fader, pan or mute of" end
    end
  end
  if not what or reaper.time_precise() - (mirror.bus_said[at] or -60) < 60 then return nil end
  local oids
  if at == mirror.MASTER then
    oids = {}
    for _, t in ipairs(objs) do if t.kind == "track" then oids[#oids + 1] = t.oid end end
  else oids = (holds[at] or {}).oids or {} end
  local theirs = others_claims(oids, function(x) return by_oid[x] and by_oid[x].state.name end)
  if #theirs == 0 then return nil end
  mirror.bus_said[at] = reaper.time_precise()
  return string.format("%s changed %s %s: that changes how %s sound", me, what, at == mirror.MASTER and "the master" or name, mirror.whose(theirs))
end
-- -> w.moved_set (tracks this person moved), w.first_here
function W.order(w)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  -- Did this person move a track? A track's place is the track above it, so anything that lands above it reads as a change
  -- of it. Sent, that came back round: a bandmate's track put back moved this one, it went out, and they moved in turn,
  -- every 2 s for good (laptop, undoing bandmates' new tracks, 0.42.3). So a track that differs only by its place is a
  -- change only on the look where the list has changed and nothing from the band landed since the last look.
  local order_key, order = tostring(proj), {}
  do -- (a file opened again in the same tab keeps the tab's address, and Live sync runs on through it: its tracks are all new. Then it's a first
    -- look: mirror.watch forgets order_seen on a new opening, told by the master track (mirror.on_open). It was told by the first track's
    -- pointer going, so deleting track 1 read as a reopen too: every chain's knobs were noted afresh as "loading", and a knob turned in that
    -- moment was never sent, on that computer alone (the soak's 5028 class). rt-sync2c)
    -- (the timeline's "opened behind the song" look only for a file opened again, told by its new master track, as sync.settled_for does. On a
    -- deleted first track it ran too, and the band's delete-all with a tempo change, landed over the link before session.json had come through
    -- Syncthing, had its new tempo put back to the old one on every other computer. Cross test step 1, James, rt)
    local mhad, master = mirror.master_seen[order_key], reaper.GetMasterTrack(proj)
    -- (not on a reopen only the load guard tells, rt-fixlive1's: run then, the soak's reopen-older-file and empty-then-load lost Cee's markers
    -- to a session.json behind the room's. Left for a round that checks the timeline look against an older file in the same tab)
    if mhad and not (mhad == master and reaper.ValidatePtr2(proj, mhad, "MediaTrack*")) then sync.timeline_looked[proj], sync.timeline_live[proj] = nil, nil end
    mirror.master_seen[order_key] = master
  end
  for _, o in ipairs(objs) do if o.kind == "track" then order[#order + 1] = o.oid end end
  order = table.concat(order, ",")
  local moved_here = mirror.order_seen[order_key] ~= nil and mirror.order_seen[order_key] ~= order and not mirror.order_band[order_key]
  -- (by track, not "the list changed": a track added at the end sent or put back every track whose place differs here: Mac, 0.42.9)
  local moved_set = {}
  if moved_here then
    local function split(text) local t = {}; for x in text:gmatch("[^,]+") do t[#t + 1] = x end; return t end
    local selected = {}
    for _, o in ipairs(objs) do if o.kind == "track" and o.ptr and reaper.IsTrackSelected(o.ptr) then selected[o.oid] = true end end
    moved_set = mirror.moved_tracks(split(mirror.order_seen[order_key]), split(order), selected)
    -- (and the track each sat under before: its change says so, `moved`, so Undo and Restore put it back there. mirror.moved_since)
    w.moved_from = {}
    local old = split(mirror.order_seen[order_key])
    for k, x in ipairs(old) do if moved_set[x] then w.moved_from[x] = old[k - 1] or "" end end
  end
  -- the first look at a project: which take plays is looked at again. (A part that arrived while the plug-in looked
  -- loaded stayed on silent notes, with its print sitting right there: laptop, 0.42.3)
  local first_here = mirror.order_seen[order_key] == nil
  if first_here then
    mirror.first_look[order_key] = reaper.time_precise() + mirror.FX_LOAD_SECS
    local prints = require("prints")
    for _, o in ipairs(objs) do
      if o.kind == "item" and o.ptr then pcall(prints.choose, o.ptr)
      -- (not a chain the band's version landed on in the last FX_LOAD_SECS: its knobs as it landed stand, so a knob turned since, then the
      -- file saved and opened again, is still an edit. Noted afresh, it read as the plug-in loading and never went out: the soak's 5010. rt-sync2c)
      elseif o.kind == "fx" and o.ptr and not (reaper.time_precise() < (mirror.fx_loading[order_key .. o.oid] or 0)) then
        mirror.fx_load_knobs[order_key .. o.oid] = mirror.fx_params(o.ptr)
      end
    end
  end
  -- (which tracks this person put in another folder, or whose depth they changed doing it: REAPER's folder differs from the one the look before
  -- saw, or StudioSync last wrote (tree_seen), and no bandmate's track has landed since (order_band, as for a move). Only those send their
  -- folder as REAPER has it; any other track's parent and depth are the band's (W.one), so a folder change arriving in pieces, or the depths
  -- StudioSync works out from the studio's tree (rank.tree), are nobody's edit. rt-sync2d)
  local tree_was, tree, refoldered = mirror.tree_seen[order_key], {}, {}
  for _, o in ipairs(objs) do
    if o.kind == "track" and type(o.state) == "table" then tree[o.oid] = tostring(o.state.parent or "") .. "|" .. tostring(tonumber(o.state.depth) or 0) end
  end
  if tree_was and not first_here and not mirror.order_band[order_key] then
    for oid, x in pairs(tree) do if tree_was[oid] ~= nil and tree_was[oid] ~= x then refoldered[oid] = tree_was[oid]:match("^(.-)|") end end
  end
  w.refoldered = refoldered -- (oid -> the parent it had before: W.send says it as `unfolder`, for Undo)
  -- (a track this person moved, or made here, gets a rank between its neighbours' as REAPER has them now, so every computer sorts it there:
  -- lib/rank.lua. Only in a room with ranks (the first look of an opening is the file's order, nobody's move). rt-sync2c)
  local ranked = false -- (mirror.ranked, from the states this look already read: not two REAPER calls a track every look. rt-sync2c)
  for _, o in ipairs(objs) do if o.kind == "track" and type(o.state) == "table" and o.state.rank then ranked = true; break end end
  -- (an empty room's first tracks, all made here and none sent yet, nothing of the band's waiting: ranked now by place (rank.spread, as
  -- rank_room's switch-over ranks a room), so they go out with their rank and folder the first time. Left to rank_room, each new batch got a
  -- second version up to a minute later, then a third for its folder, each logged as the one-time switch-over. rt-live bug 6, sync2c c5, d1)
  -- (what's waiting asked last: it lists the room's events, a cost every look of an unranked song paid. tests/test_0_60_rt_bigproj)
  if not first_here and not ranked and w.pending then
    local fresh = {}
    for _, o in ipairs(objs) do
      if o.kind == "track" and o.ptr and type(o.state) == "table" then
        if mirror.known(proj, o.oid) ~= nil then fresh = nil; break end
        fresh[#fresh + 1] = o
      end
    end
    if fresh and #fresh > 0 and w.pending() == 0 then
      local sp = rank.spread(#fresh)
      for i, o in ipairs(fresh) do
        reaper.GetSetMediaTrackInfo_String(o.ptr, "P_EXT:band_rank", sp[i], true)
        o.state.rank, o.hash = sp[i], mirror.track_hash(o.state, opts.local_mix)
      end
      ranked = true
    end
  end
  w.ranked = ranked
  if not first_here and ranked then
    local list, need = {}, {}
    for _, o in ipairs(objs) do
      if o.kind == "track" and o.ptr and type(o.state) == "table" then
        list[#list + 1] = o
        if moved_set[o.oid] or (o.state.rank == nil and mirror.known(proj, o.oid) == nil) then need[o.oid] = true end
        -- (put in another folder: a rank among its new siblings. rt-sync2d)
        if refoldered[o.oid] and refoldered[o.oid] ~= tostring(o.state.parent or "") then need[o.oid] = true end
      end
    end
    local a = nil
    for i, o in ipairs(list) do
      if need[o.oid] then
        local b
        for k = i + 1, #list do if not need[list[k].oid] and list[k].state.rank then b = list[k].state.rank; break end end
        local r = rank.between(a, b) or (a and rank.between(a, nil)) -- (neighbours out of rank order here: after the one above it)
        -- (and between its siblings in the folder it's in, which the tree sorts it among: where the tracks around it in the list aren't, a
        -- rank between those siblings instead. rt-sync2d)
        local sa, sb
        for k = i - 1, 1, -1 do local x = list[k]; if (x.state.parent or "") == (o.state.parent or "") and x.state.rank then sa = x.state.rank; break end end
        for k = i + 1, #list do local x = list[k]; if not need[x.oid] and (x.state.parent or "") == (o.state.parent or "") and x.state.rank then sb = x.state.rank; break end end
        if r and (sa and not rank.less(sa, r) or sb and not rank.less(r, sb)) then r = rank.between(sa, sb) or r end
        if r then
          reaper.GetSetMediaTrackInfo_String(o.ptr, "P_EXT:band_rank", r, true)
          o.state.rank, o.hash = r, mirror.track_hash(o.state, opts.local_mix)
          a = r
        end
      elseif o.state.rank then a = o.state.rank end
    end
  end
  mirror.order_seen[order_key], mirror.order_band[order_key] = order, nil
  mirror.tree_seen[order_key] = tree
  w.moved_set, w.first_here = moved_set, first_here
end
function W.put_back(w, o, rev, evid, why)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  mirror.unsent[tostring(proj) .. o.oid] = nil -- (the band's version is back: nothing of ours waits)
  held_back_clear(proj, o.oid)
  local said_text = why.text
  local ev = event_file(room_dir, evid)
  local copy_key = tostring(proj) .. o.oid .. tostring(evid) .. "\0" .. tostring(o.hash)
  local function keep_part_copy()
    -- (your plug-in settings, refused, saved first as an FX chain to load back: a song's knob work made while playing went for good when the
    -- driver changed hands before the stop. Review, 0.59.18. Once for that edit, as the item copy above)
    if o.kind == "fx" and why.text and not why.to and not mirror.copied[copy_key] and type(o.state) == "string" and o.state:find("\n<", 1, true) then
      local band = require("band")
      local dir = band.home() .. "/kept plug-ins"
      reaper.RecursiveCreateDirectory(dir, 0)
      local nm = ((why.name or "") ~= "" and why.name or "a track"):gsub("[^%w%-_ ]", "")
      local path = dir .. "/" .. nm .. " " .. o.oid:gsub("[^%w%-_]", "_") .. " " .. os.date("%Y-%m-%d %H%M%S") .. ".RfxChain" -- (its id: see keep_automation)
      local body = {}
      for l in o.state:gmatch("[^\n]+") do body[#body + 1] = l end
      table.remove(body, 1); table.remove(body) -- (the <FXCHAIN around it: a chain file is what's inside)
      local keep = {}
      for _, l in ipairs(body) do if not l:match("^WNDRECT ") and not l:match("^SHOW ") and not l:match("^LASTSEL ") and not l:match("^DOCKED ") then keep[#keep + 1] = l end end
      if pcall(band.write_atomic, path, table.concat(keep, "\n") .. "\n") then
        mirror.copied[copy_key] = true
        why.text = why.text .. ". Your plug-in settings are saved as an FX chain (load it from the track's FX window: FX > Load FX chain): " .. path
      end
    end
    -- (your automation, refused, kept likewise: there's no envelope file REAPER loads, so Restore > Kept automation puts it back on the track,
    -- where it goes out as your change if it may by then. Automation drawn while playing was lost when the driver changed hands before the
    -- stop. James, 0.59.39)
    if o.kind == "env" and why.text and not why.to and not mirror.copied[copy_key] and type(o.state) == "string" and o.state ~= "" then
      if keep_automation(o.oid, o.track, why.name, o.state, room_dir) then
        mirror.copied[copy_key] = true
        why.text = why.text .. ". Your automation is kept: Restore > Kept automation puts it back"
      end
    end
  end
  if ev and not ev.gone then
    if o.kind == "fx" and playing then return end -- (reloading plug-ins mid-song: after the stop)
    w.back_point(ev)
    -- (your edit to someone else's item, refused: a copy of yours first goes to a track of your own, as a new item would. Not when it went to
    -- them as a suggestion: that holds it, and accepted, a copy would be a second part. Only a selected one: what you just edited, not every
    -- part a refused tempo change moved, say. Review, 0.58.91)
    -- (once for that edit: while the band's version waits for its recording the put-back returns, and every pass made another copy. Review, 0.58.95)
    -- (and per refused version: the band's event doesn't change when you're refused, so a second refused edit in the session got no copy and
    -- no word, and was gone. Full review, 0.59.44)
    -- (the copied flag only once the copy is made: set before, a copy that failed was never tried again and the edit went. Round 1 review, 0.59.45)
    if o.kind == "item" and why.copy and not why.to and why.text and not mirror.copied[copy_key] and o.ptr and reaper.ValidatePtr2(proj, o.ptr, "MediaItem*") and reaper.IsMediaItemSelected(o.ptr) then
      local got, ch = reaper.GetItemStateChunk(o.ptr, "", false)
      if got then
        local on = select(2, reaper.GetTrackName(reaper.GetMediaItem_Track(o.ptr)))
        local copy = reaper.AddMediaItemToTrack(keep_track(proj, on))
        -- (new ids, and out of any pool: plain MIDI, as a pooled copy travels. A pool entry left behind is what REAPER's MIDI code crashed on)
        if copy and reaper.SetItemStateChunk(copy, (ch:gsub("\n%s*POOLEDEVTS[^\n]*", ""):gsub("\n%s*I?GUID[^\n]*", ""):gsub("<SOURCE MIDIPOOL", "<SOURCE MIDI")), false) then
          reaper.GetSetMediaItemInfo_String(copy, "P_EXT:band_oid", "", true)
          mirror.copied[copy_key] = true
          why.text = why.text .. ". Your version is on '" .. on .. " (yours, not sent)'"
        end
      end
    end
    keep_part_copy()
    local ok, h = mirror.apply(proj, ev, media, opts.local_mix)
    if ok then
      remember(proj, o.oid, ev.rev, h, ev.id, mirror.order_of(ev))
      if o.kind == "track" and type(ev.state) == "table" then local tb = mirror.tracks_back[tostring(proj)] or {}; tb[o.oid] = ev; mirror.tracks_back[tostring(proj)] = tb end
    elseif mirror.PART[o.kind] then return -- (waits for this tab to come to the front)
    elseif o.kind == "item" and mirror.in_editor == o.oid then return -- (open in the MIDI editor: once it's closed)
    elseif o.kind == "item" and ev.track and mirror.find(proj, "track", ev.track) then
      -- (its track is here, so its recording is still on its way: deleted, your item was gone until the next change. Review, 0.58.92)
      return say_once("arriving" .. o.oid, "an item's put-back waits: the band's version of it needs a recording that hasn't reached this computer yet")
    else -- it can't land here (its track is gone): the band's state wins, and that has no such item
      if o.kind == "item" and o.ptr and reaper.ValidatePtr2(proj, o.ptr, "MediaItem*") then reaper.DeleteTrackMediaItem(reaper.GetMediaItem_Track(o.ptr), o.ptr) end
      remember(proj, o.oid, rev or 0, "", evid, mirror.order_of(ev))
    end
  elseif not rev or (ev and ev.gone) then
    -- never the band's: something new this person may not add. Kept here, on a track of their own (never deleted)
    -- (or no longer the band's: its newest version is a deletion, and it's here again (REAPER's own Undo, or a deletion that hadn't landed).
    -- "Its last change can't be read" left it in the project, asked about again every 90 s. Kept the same way, and no longer the band's item.
    -- rt-converge)
    local where = (why.name or "") ~= "" and why.name or "an unnamed track"
    if (o.kind == "item" or o.kind == "track") and o.ptr or o.kind == "misc" then w.back_point() end
    if o.kind == "item" and o.ptr then
      reaper.MoveMediaItemToTrack(o.ptr, keep_track(proj, why.name or ""))
      if rev then reaper.GetSetMediaItemInfo_String(o.ptr, "P_EXT:band_oid", "", true) end
      -- (out of the pool it shares with the part it was copied from, which is then put back from its event: REAPER's MIDI code crashed on a
      -- later tab close with a freed entry in its list, about 1 run in 5 after this step, and never without it: PC, 2026-11-03)
      do
        local got, ch = reaper.GetItemStateChunk(o.ptr, "", false)
        local unpooled, n = ch:gsub("\n%s*POOLEDEVTS[^\n]*", "")
        if got and n > 0 then reaper.SetItemStateChunk(o.ptr, unpooled, false) end
      end
      why.text = "Not sent: " .. where .. " isn't yours to add to. Your item is on '" .. where .. " (yours, not sent)'" ..
        (why.to and (", and sent to " .. why.to .. " as a suggestion") or ". Claim " .. where .. " to share it")
    elseif o.kind == "track" and o.ptr then
      reaper.GetSetMediaTrackInfo_String(o.ptr, "P_EXT:band_local", "yours", true)
      why.text = "Not sent: only the driver adds tracks here. Yours stays on this computer (Take control to add tracks)"
    elseif o.kind == "misc" then
      -- a group or lock put on someone's track: nothing here is worth keeping, and left on, your VCA went on moving their track on
      -- this computer alone (what you hear and render differs from everyone else). If they accept, it lands as theirs.
      if not mirror.apply(proj, { obj = "misc", oid = o.oid, track = o.track, state = "" }, media, opts.local_mix) then return end -- (waits for this tab to come to the front)
    elseif (o.kind == "fx" or o.kind == "env" or o.kind == "recv") and why.text and o.track then
      -- (plug-ins, automation or sends put on a track that had none, and not this person's to add: taken off again, the plug-ins or the
      -- automation kept as any refused edit's are. Left on ("it stays on this computer"), this computer played the bandmate's part through a
      -- plug-in nobody else had, for good, and asked them for the track again every 90 s for as long as the session ran: the soak never
      -- went quiet. What you see is what the band has. rt-converge)
      if o.kind == "fx" and playing then return end -- (plug-ins change only while stopped)
      if mirror.will_wait(proj, { obj = o.kind, oid = o.oid, track = o.track }, true) then return end -- (its tab behind, or recording: next look)
      w.back_point()
      keep_part_copy()
      if not mirror.apply(proj, { obj = o.kind, oid = o.oid, track = o.track, name = why.name, state = "" }, media, opts.local_mix) then return end
    elseif why.text then -- (a part that never went out: said once. Every pass, it pushed all else out of the log: laptop, 0.42.4)
      say_once("never" .. o.oid, why.text .. " (it stays on this computer)")
      return
    end
  else
    -- known, but its last change can't be read here (still arriving, or from another room): left as it is
    return say_once("noev" .. o.oid, "couldn't put back a change on " .. ((why.name or "") ~= "" and why.name or "an unnamed track") ..
      " (the studio's version hasn't arrived here yet): it stays as it is for now")
  end
  w.back = w.back + 1
  -- (why.quiet: these words were just said for the same answer (claimask.hold); a copy's own words, added above, still are. rt-edits round 6)
  if why.text and not (why.quiet and why.text == said_text) then sync.put_back(why.text) end
end
-- What was refused goes to whoever claimed it, as a suggestion, if it's a claim that refused it. -> true when it went.
function W.propose(w, o, rev, who, claim_name, pos, name, gone)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  if o.kind == "fx" or not who or who == me or opts.mode == "driver" or not (w.is_claimed and w.is_claimed(claim_name, pos)) then return false end
  local _, _, kev = mirror.known(proj, o.oid)
  local c = { obj = o.kind, oid = o.oid, rev = rev or 0, ev = kev ~= "" and kev or nil, track = o.track, name = name, pos = pos, gone = gone or nil } -- (ev: one edit's nudges share a rev)
  if o.kind == "track" and o.ptr and not gone then -- (a normal group's fader moves the owner's track too: that's why this is a suggestion, and there's a better way)
    for _, g in ipairs({ "VOLUME_LEAD", "VOLUME_FOLLOW" }) do c.grouped = c.grouped or reaper.GetSetTrackGroupMembership(o.ptr, g, 0, 0) ~= 0 end
  end
  if not gone then
    c.state = o.state
    if o.kind == "track" and opts.local_mix then -- (the band's faders, not your own: see band_faders)
      local last = kev ~= "" and event_file(room_dir, kev) or nil
      c.state = mirror.band_faders(o.state, last and not last.gone and last.state)
    end
    if o.kind == "item" then
      mirror.copy_failed, mirror.copy_pending = nil, nil
      local last = kev ~= "" and event_file(room_dir, kev) or nil
      if (kev or "") ~= "" and not last then return false end -- (its last version unreadable: see W.send. Round 1 review, 0.59.45)
      c.state = mirror.share_media(o.state, media, o.ptr, last and last.state)
      if mirror.copy_failed or mirror.copy_pending then return false end
    end
  end
  return suggest.add(room_dir, me, who, c)
end
-- It may go: out it goes, as this person's change.
function W.send(w, o, rk, rev, evid, kord, last, name, knobs)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  local state = o.state
  -- (below the studio's version floor: kept as a change of yours not sent yet, so the band's change to it waits, and it goes once StudioSync
  -- is updated. lib/sync.lua sync.floor, docs/rt/rt-floor.md)
  if sync.below_floor() then
    mirror.unsent[rk] = true
    return say_once("floor", sync.floor_words())
  end
  -- (known to the band, but its last version can't be read here (removed, still arriving): nothing can say which of its paths a bandmate put
  -- there, so it waits rather than copy any. Security stopgap, Round 1 review, 0.59.45)
  if (o.kind == "item" or o.kind == "fx") and rev and (evid or "") ~= "" and not last then
    held_back_set(proj, o.oid)
    mirror.auto[rk] = nil
    return say_once("unread" .. o.oid, string.format("a change on %s waits: the studio's last version of it isn't readable on this computer (still arriving, or removed)",
      name ~= "" and name or "an unnamed track"))
  end
  if o.kind == "item" then
    mirror.copy_failed, mirror.copy_pending = nil, nil
    local shared = mirror.share_media(state, media, o.ptr, last and last.state)
    if mirror.copy_pending then -- (a big file still on its way into the studio's folder: it goes once it's there. 0.59.18)
      mirror.unsent[tostring(proj) .. o.oid] = true
      return say_once("copying" .. o.oid, string.format("copying a big file on %s into the studio's folder: it goes out to everyone once it's there",
        name ~= "" and name or "an unnamed track"))
    end
    if mirror.copy_failed then -- (its audio didn't reach the band's folder: sent, it'd point at a file only we have)
      held_back_set(proj, o.oid) -- (counted by Sync and exit: it said "safe" over a take only this computer had. Round 1 review, 0.59.45)
      mirror.auto[rk] = nil -- (a print's flag doesn't wait with it: see W.one)
      return say_once("copy" .. o.oid, string.format("couldn't copy the audio of an item on %s into the studio's folder (%s): it goes out once it can",
        name ~= "" and name or "an unnamed track", mirror.copy_failed))
    end
    if shared ~= state then -- it now plays the shared copy here too, so the next look sees the same thing
      -- (which take plays, the selection and its group put back: the normalized chunk has none of them, so a new recording's first
      -- send played its first take, for everyone. And no BANDTAKE line inside REAPER's chunk. Review, 0.58.87)
      local cur, sel, grp = reaper.GetMediaItemInfo_Value(o.ptr, "I_CURTAKE"), reaper.IsMediaItemSelected(o.ptr), reaper.GetMediaItemInfo_Value(o.ptr, "I_GROUPID")
      local theirs = select(2, reaper.GetSetMediaItemInfo_String(o.ptr, mirror.THEIRS, "", false)) -- (the chunk set below has no such P_EXT: kept)
      -- (in seconds for REAPER: what travels is in beats where the item's timebase keeps them, lib/beats.lua. rt-sync2f)
      local secs = mirror.resolve_media((beats.write(proj, "item", shared):gsub("BANDLANE %d+\n?", ""):gsub("BANDTAKE %d+\n?", "")), media)
      reaper.SetItemStateChunk(o.ptr, secs, false)
      beats.rewarp(o.ptr, secs)
      if cur < reaper.CountTakes(o.ptr) then reaper.SetMediaItemInfo_Value(o.ptr, "I_CURTAKE", cur) end
      if theirs ~= "" then reaper.GetSetMediaItemInfo_String(o.ptr, mirror.THEIRS, theirs, true) end
      reaper.SetMediaItemSelected(o.ptr, sel)
      if grp > 0 then reaper.SetMediaItemInfo_Value(o.ptr, "I_GROUPID", grp) end
      state = mirror.item_state(o.ptr, media)
      o.hash = mirror.item_hash(o.track, state)
    end
  end
  -- (by the studio's rules, not "alone": two edits made alone outvoted the claimant's own. Sync engine review, 0.58.76)
  local owned = mirror.owned(opts, me, name, o.pos, w.is_claimed)
  -- (one edit, however many nudges: a change within SESSION_SECS of our own last one to it, nobody's in between, keeps its number, and its
  -- later order makes it the newer. Ten nudges outvoted one careful edit: docs/clashes.md)
  local s = mirror.sessions[rk]
  -- (what we hold is still our own last one. Not for an owner: theirs jumps past what others made meanwhile, which a reused number wouldn't)
  -- (shortcut: StudioSync before 0.58.43 settles equal revisions by the second, so two nudges in one second can end differently there; the
  -- version warning asks everyone to update)
  local same_edit = not owned and s and s.rev == rev and s.id == evid and reaper.time_precise() - s.at < mirror.SESSION_SECS
  mirror.hlc_seen(last and last.hlc) -- (the clock past what this builds on: after a restart it could fall behind, and every walk stopped short)
  local ev = { type = "obj", obj = o.kind, oid = o.oid, rev = same_edit and rev or mirror.next_rev(rev, owned), base = rev or 0, state = state, track = o.track,
    base_ev = evid ~= "" and evid or nil, -- (the version this one started from: a merge finds the base there, mirror.merge_item)
    name = name, pos = o.pos, hash = o.hash, hv = mirror.HV, act = w.act } -- (hash: what it is here; every receiver checks it came out the same)
  -- (an item's length in seconds here, beside its place (`pos`): its state's LENGTH may be in quarter notes, lib/beats.lua. History's time
  -- lapse and claims read it. rt-sync2f)
  if o.kind == "item" and o.ptr then ev.len = reaper.GetMediaItemInfo_Value(o.ptr, "D_LENGTH") end
  -- (in a room with ranks, its folder is meant (`pk`: mirror.parent_in): the one this person put it in, else the studio's tree's for it, so a
  -- stale parent an older StudioSync left in its version isn't made the truth by an edit of something else. And the folder it left, when
  -- they moved it (`unfolder`): what Undo puts back. rt-sync2d)
  if o.kind == "track" and w.ranked and type(state) == "table" then
    ev.pk = 1
    local was = (w.refoldered or {})[o.oid]
    if was ~= nil and was ~= tostring(state.parent or "") then ev.unfolder = was end
    if was == nil and last and not last.gone then
      if not w.tree_par then w.tree_par = select(2, mirror.rank_order(proj, room_dir)) end
      local p = w.tree_par[o.oid]
      if p ~= nil and p ~= tostring(state.parent or "") then state.parent = p; o.hash = mirror.track_hash(state, opts.local_mix); ev.hash = o.hash end
    end
  end
  if o.kind == "track" and opts.local_mix then ev.state, ev.local_mix = mirror.band_faders(state, last and not last.gone and last.state), true end
  if o.kind == "track" and w.moved_from then ev.moved = w.moved_from[o.oid] end -- (the track it sat under before you moved it: mirror.moved_since)
  if o.kind == "track" then ev.rk = 1 end -- (its rank is meant: mirror.rank_in. rt-sync2c)
  if w.unasked[o.oid] then ev.unasked = true end -- (sent past an auto-claim whose claimer couldn't be asked: W.refuse; the claimer's log says so, sync.receive)
  if ev.moved ~= nil then w.order_out = true end -- (a move of yours goes out: the studio's order list follows, after this look's sends)
  if o.kind == "item" and type(state) == "string" and state:find("BANDLANE", 1, true) then -- (a comp piece's source lane: mirror.comp_from)
    local others, t = {}, by_oid[o.track]
    -- (in seconds: a piece's place against its source's, and a beats item's text is in quarter notes. rt-sync2f)
    for _, x in ipairs(objs or {}) do if x.kind == "item" and x.track == o.track and x.oid ~= o.oid then others[#others + 1] = beats.write(proj, "item", x.state) end end
    ev.from_lane = mirror.comp_from(beats.write(proj, "item", state), t and type(t.state) == "table" and t.state.plays, others)
  end
  if o.kind == "track" and o.ptr and (tonumber(o.state.lanes) or 0) > 1 then
    -- (the first comp area: REAPER's new lane holds only that piece, and the rest of the part goes silent, with no word: Mac, 0.42.10)
    local items = {}
    for j = 0, reaper.CountTrackMediaItems(o.ptr) - 1 do
      local x = reaper.GetTrackMediaItem(o.ptr, j)
      items[#items + 1] = { pos = reaper.GetMediaItemInfo_Value(x, "D_POSITION"), len = reaper.GetMediaItemInfo_Value(x, "D_LENGTH"),
        plays = reaper.GetMediaTrackInfo_Value(o.ptr, "C_LANEPLAYS:" .. math.floor(reaper.GetMediaItemInfo_Value(x, "I_FIXEDLANE"))) > 0 }
    end
    local playing, holds = mirror.lane_cover(items)
    if holds > 0 and playing < holds / 2 then
      say_once("cover " .. o.oid .. tostring(o.state.plays), string.format("%s: the lane that plays holds %.0f s of the %.0f s on this track. The rest is silent until it's comped in, or another lane plays",
        name ~= "" and name or "a track", playing, holds))
    end
  end
  if mirror.auto[tostring(proj) .. o.oid] then ev.auto, mirror.auto[tostring(proj) .. o.oid] = true, nil end
  ev.note = credit[o.oid] or bus_note(o, name, last) -- (said on every machine as it lands: sync.receive)
  if ev.note and not credit[o.oid] then band.log(ev.note) end
  if o.kind == "fx" then
    -- (samples, IRs, models it loads; and the presets REAPER shows on it from your own preset folder, looked through, never in the event:
    -- lib/content.lua. rt)
    ev.files = require("fxfiles").share(state .. require("content").preset_text(o.ptr, media), media, last and last.state, last and last.files, o.ptr and mirror.theirs(o.ptr, true) or nil)
    -- (the master's record too: a template's master chain is noted as theirs, lib/extras.lua. Security, Round 4 review, 0.59.49)
    ev.restless = mirror.restless_in(state)
    if ev.restless or mirror.modulated(state) then mirror.fx_knobs[rk] = knobs or mirror.fx_params(o.ptr) end
  elseif o.kind == "item" and state:find("<TAKEFX", 1, true) then
    -- (and a take plug-in's: a sampler, RS5k or a convolution reverb as take FX played silent on everyone else's. 0.59.14)
    local files = require("fxfiles").share(mirror.take_fx(state), media, last and type(last.state) == "string" and mirror.take_fx(last.state) or nil, last and last.files, mirror.theirs(o.ptr))
    if #files > 0 then ev.files = files end
  end
  -- (a tempo change never comes here: what REAPER moves for it reads the same in beats, so nothing is sent and nothing claimed for it (rt-r4's
  -- bug B, the desktop's 90 bpm marker that sent 11 items and claimed three tracks). lib/beats.lua, rt-sync2f)
  local id = sync.post(cfg, song, room, ev)
  -- (and only from an edit of yours: mirror.user_edited. rt-fix6a)
  if opts.sent and w.edited ~= false then pcall(opts.sent, o, name, ev) end -- (Claims: what you edit becomes yours. lib/claimask.lua, rt-claims)
  pcall(require("compat").sent, proj, o.oid, name, o.kind, o.ptr, ev.auto) -- (changed again right after a bandmate's change, or by itself: lib/compat.lua)
  require("streams").offer_media(cfg, song, room, media, ev, last) -- (the media it newly names, to whoever's here over the direct link too. James, rt)
  if o.kind == "fx" and o.ptr then mirror.fx_quiet[rk], mirror.fx_quiet_presets[rk] = mirror.fx_params(o.ptr), mirror.fx_presets(o.ptr); knobs_agreed(proj, o, rk) end -- (what it's changed from, next time)
  if o.kind == "fx" and o.ptr then mirror.fx_last[rk], mirror.fx_doubt[rk] = mirror.fx_quiet[rk], nil end -- (its knobs as it went out: mirror.receive)
  -- (and what an earlier version of the band's read back as here no longer stands for anything: the chain is this one now. Kept, a chain
  -- changed back to exactly what that earlier version was (a plug-in added and taken off again, a knob turned and turned back) hashed as the
  -- old read-back, was taken for "the band's, as it reads here", and never went out: it stayed on this computer alone, with no line. The
  -- soak's "plug-ins differ" at 150 edits. rt-converge)
  if o.kind == "fx" then mirror.fx_readback[rk] = nil end
  remember(proj, o.oid, ev.rev, o.hash, id, mirror.order_of(ev))
  -- (your claimed track renamed: the claim goes with it. 0.59.14)
  if o.kind == "track" and last and not last.gone and type(last.name) == "string" and last.name ~= "" and name ~= "" and last.name ~= name then
    pcall(sync.claim_renamed, cfg, song, room, last.name, name)
  end
  mirror.sessions[rk] = { rev = ev.rev, at = reaper.time_precise(), id = id }
  if o.kind == "track" then mirror.track_seen[rk] = o.state end -- (what went out is the band's now: mirror.receive's keep_unsent. rt-fix9)
  -- (in ExtState, as last_at: a ProjExtState write counts as a project change, and held the band's changes until another look. Round 1
  -- review, 0.59.45)
  if name ~= "" and not ev.auto and reaper.GetExtState(band.SECTION, "last_track " .. tostring(proj)) ~= name then
    reaper.SetExtState(band.SECTION, "last_track " .. tostring(proj), name, false) -- (what they're working in: Who's here)
  end
  -- (and where in the song: clicking "Working in" goes there. An item's own place, or the edit cursor's. James, 0.59.32)
  if name ~= "" and not ev.auto then
    reaper.SetExtState(band.SECTION, "last_at " .. tostring(proj), string.format("%.3f", tonumber(ev.pos) or reaper.GetCursorPositionEx(proj)), false) -- (not in the project: a ProjExtState write counts as a project change, and the race guard read it as an edit not yet seen. merge_items, 0.59.37)
  end
  mirror.unsent[tostring(proj) .. o.oid] = nil -- (gone out: the band's next change to it may land)
  held_back_clear(proj, o.oid)
  if o.kind == "env" then pcall(drop_kept_automation, o.oid, o.state) end
  require("presence").touch(proj, o.oid)
  w.sent = w.sent + 1
end
-- It may not: put back, or sent to whoever claimed it as a suggestion (unless it isn't a change at all).
-- Why an edit of `me`'s to `where` wasn't sent, by the room's mode (sync.MODES; `claimer`: whose claim holds there, if any; `to`: it went
-- to them as a suggestion). Pure.
--   driver (Driver only): only the driver edits; claims are kept but don't count, so nothing says "claim it" or "ask them to release it"
--   admins (Admins only): a claim holds against everyone; what nobody claimed is the admins' and whoever an admin let edit
--   open (Claims): only someone else's claim refuses (asked first when they're here: lib/claimask.lua)
--   everyone (Open): nothing is refused for whose it is
function mirror.refusal_words(mode, where, me, driver, claimer, to)
  if to and claimer then return where .. " is " .. claimer .. "'s, so it's sent to them as a suggestion" end
  if mode == "driver" then
    return (driver and driver ~= "" and driver ~= me) and ("only the driver (" .. driver .. ") edits in this room (Take control, or ask them to set Who controls to Claims)")
      or "only the driver edits in this room"
  end
  if claimer and claimer ~= me then
    return where .. " is claimed by " .. claimer .. (mode == "admins" and ": ask them to release it, or an admin to give it to you" or ": ask them to release it")
  end
  if mode == "admins" then return "only admins, and whoever an admin lets edit here, change what nobody has claimed in this room" end
  return "it isn't yours to change right now"
end
function W.refuse(w, o, rk, rev, evid, kord, last, name, ok_before)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  -- only its place in the list differs: a track above it went (a bandmate's, say, joining late, or one that's coming
  -- back), and nobody changed this one, so it isn't news ("Track Mac Audio ... put back": laptop, 0.42.2)
  if o.kind == "track" and last and type(last.state) == "table" and mirror.same_line(o.state, last.state, opts.local_mix) then
    return put_back(o, rev, evid, { name = name })
  end
  -- (a tempo change's move never reaches here: it reads the same in beats, lib/beats.lua. rt-sync2f)
  -- only how its folder closes differs, in the same folder: a track added or copied after it did that, and nobody changed
  -- this one. Nothing to ask its owner about (a copy of Keys asked Mac about Keys)
  if o.kind == "track" and last and type(last.state) == "table" then
    local x, y = band_json(o.state), band_json(last.state)
    x.depth, y.depth = 0, 0
    if mirror.same_line(x, y, opts.local_mix) then return put_back(o, rev, evid, { name = name }) end
  end
  -- a chain that only just landed or opened, none of its windows open, the same plug-ins: it reads back its own way here as it loads
  -- (James, 0.59.8: TONEX and Pro-L 2 on the laptop, "2 edits not sent" on opening Nostalgia, and put back, which loads it again).
  -- Nobody's edit: what it reads as here stands for the band's, as the readback above has it.
  if o.kind == "fx" and o.ptr and last and type(last.state) == "string" and not mirror.fx_was_open(o.ptr) and not loaded(proj, rk) then
    -- (and its knobs and presets as they were: a knob turned from the mixer, a control surface or a preset action in that minute
    -- is someone's edit, and stays one. Review, 0.59.9)
    local lk = mirror.fx_load_knobs[rk]
    if plugin_keys(last.state) == plugin_keys(o.state) and (lk == nil or lk == mirror.fx_params(o.ptr)) and knobs_as_left(proj, o, rk)
        and (mirror.fx_quiet_presets[rk] == nil or mirror.fx_quiet_presets[rk] == mirror.fx_presets(o.ptr)) then
      mirror.fx_readback[rk], mirror.unsent[rk] = o.hash, nil
      return
    end
  end
  local where = (ok_before and name or last.name or "") ~= "" and (ok_before and name or last.name) or "an unnamed track"
  -- whose it is, and what would let you: "or take control" told the driver to take control (laptop, round 2)
  local owner_of = w.owner_of
  local pos = o.pos -- (a plug-in chain has none, and one that's never gone out has no last change: laptop, 0.42.3)
  if not ok_before and last then pos = last.pos end
  local who = owner_of and owner_of(ok_before and name or (last.name or ""), pos)
  -- (Claims: someone else's claim is asked for, the edit held here meanwhile, or put back with why. lib/claimask.lua, rt-claims)
  local asked, quiet = nil, nil
  if opts.ask then asked, quiet = opts.ask(ok_before and name or (last and last.name or ""), pos) end
  if asked == true then
    mirror.unsent[rk] = true
    mirror.asked_of[rk] = { who = who } -- (held for their answer, as of this look: mirror.apply, a track deleted)
    return
  end
  -- (their auto-claim, and the link can't reach them to ask: it goes out, rt-fix6a, and says so (`unasked`), so the computers the link does
  -- reach land it at once too. Unsaid, each of them held it back for the claimer's auto-claim, a minute or two: rt-r3. rt-converge)
  if asked == false then
    w.unasked[o.oid] = true
    return W.send(w, o, rk, rev, evid, kord, last, name)
  end
  if type(asked) == "string" then return put_back(o, rev, evid, { name = ok_before and name or (last and last.name or ""), copy = true, text = asked, quiet = quiet }) end
  -- (someone's claim: what was done to it goes to them to accept. lib/suggest.lua)
  local to = propose(o, rev, who, ok_before and name or (last and last.name or ""), pos, name)
  -- (plain words, whose it is first: "Undone: ... put back (claim it, or take control)" read as your own Undo. UX review, 0.58.47)
  -- (by the room's mode, as lib/dawedit.lua's item_refusal: "James is driving and X is nobody's: claim it to edit it" was Driver + claims'
  -- words, said in Driver only, where a claim doesn't count. Cross Test, 0.59.49.72. rt-merge)
  local how = mirror.refusal_words(opts.mode or sync.room_mode, where, me, sync.driver_name,
    w.is_claimed and w.is_claimed(ok_before and name or (last and last.name or ""), pos) and who or nil, to)
  local differed = last and mirror.first_diff(o.state, last.state)
  put_back(o, rev, evid, { name = ok_before and name or (last.name or ""), to = to and who or nil, copy = true,
    text = string.format("Not sent: %s. %s%s", how, o.kind == "track" and "The track is back as it was" or o.kind == "item" and "The item is back as it was"
      or (mirror.PART[o.kind]:gsub("^%l", string.upper)) .. ((o.kind == "env") and " is back as it was" or " are back as they were"),
      differed and (" (what differed: " .. differed .. ")") or "") })
end
-- One object of the pass: sent, put back, or nothing to do.
-- Plug-in chains and automation go once they've held still SETTLE_SECS (was 3 s), or at once after an undo point (W.one). settle_due: the
-- soonest one waiting is due then, and Live sync passes at that moment, not at the next 2 s pass. look_cc: each project's change count at the
-- end of its last look. rt-look
mirror.SETTLE_SECS = 0.3
mirror.look_cc = mirror.look_cc or {}
mirror.settle_due = nil
local function settle_at(t) if not mirror.settle_due or t < mirror.settle_due then mirror.settle_due = t end end
-- A test-only fault (rt-sync2j: tests/test_0_60_rt_health2.lua, tools/live/sets/sync2j.py): this object's record keeps naming the version it
-- holds, under REAPER's reading of it as it is now. Change the object in REAPER first, in the same script step, and the look takes it for the
-- band's version (no edit sent): REAPER and the version held now differ, as an edit kept on one computer unnoticed would.
function mirror.test_drift(proj, oid, room_dir, local_mix)
  local rev, _, evid, kord = mirror.known(proj, oid)
  local kind = mirror.KIND[oid:sub(1, 1)]
  if not rev or (evid or "") == "" then return false end
  local h
  if kind == "item" then
    local it = mirror.find(proj, "item", oid)
    local tr = it and trk_oid(reaper.GetMediaItem_Track(it))
    h = it and mirror.item_hash(tr, mirror.item_state(it, room_dir .. "/media"))
  elseif kind == "track" then
    local tr = mirror.find(proj, "track", oid)
    h = tr and mirror.track_hash(mirror.track_state(proj, tr, local_mix), local_mix)
  end
  if not h then return false end
  remember(proj, oid, rev, h, evid, kord)
  return true
end
-- Does REAPER's reading `o` hold version `ev`, as this computer reads a version now (the look's re-anchoring, and "drift here")?
function W.reads_as(proj, o, ev)
  -- (or its item, read the way this machine reads one now: 0.40.3 left selected notes and VELLANE out)
  -- (or its chain: a plug-in on it was found restless since)
  -- (the event's item normalized once for both checks below: 3 to 6 ms each on a big MIDI item, every edit. rt-look)
  -- (only on the track the band has it on: an item dragged or moved to another track with nothing else changed read as "the band's version,
  -- hashed anew", as both checks took the track it's on now, so the move was never sent. REAPER check, rt-edits)
  -- (a merge's `hash` is its winner's, copied: never what the merge holds. rt-sync2j)
  local evh = not mirror.split_merge(ev.id or "") and ev.hash or nil
  local on_its_track = ev.track == nil or ev.track == o.track
  local ev_norm = on_its_track and evh ~= o.hash and o.kind == "item" and type(ev.state) == "string" and mirror.normalize_item(ev.state)
  -- (and in beats, as a version is read now: one from before them with no map of its own (before rt-converge) read on the map here, which
  -- is where it sits if nobody moved it. The first look after updating finds every beats item and automation hashed anew, and sends none
  -- of them. lib/beats.lua, rt-sync2f)
  if ev_norm and not beats.mark(ev_norm) then ev_norm = beats.read_item(proj, ev_norm, o.ptr and reaper.GetMediaItem_Track(o.ptr) or nil) end
  local ev_env = evh ~= o.hash and (o.kind == "env" or o.kind == "recv") and type(ev.state) == "string"
    and (beats.mark(ev.state) and ev.state or beats.read_env(proj, ev.state))
  return evh == o.hash or ev_norm and mirror.item_hash(o.track, ev_norm) == o.hash
    or ev_env and mirror.hash(ev_env) == o.hash
    or o.kind == "fx" and type(ev.state) == "string" and mirror.fx_hash(ev.state) == o.hash
    -- (or the same but for its 14th digit, a tempo map put back: the Mac sent its Keys part as its own change, 0.42.8)
    or ev_norm and mirror.rounded(ev_norm) == mirror.rounded(o.state)
    -- (or hash version 12's, its fades and snap offset read from shares of the length as near as they can be: beats.upgrade12. rt-sync2g)
    or ev_norm and tonumber(ev.hv) == 12 and beats.near(ev_norm, o.state)
    -- (or 12's or 13's, a take's own stretch markers without the ends today's form writes for them: beats.ends_off. rt-fixlive2)
    or ev_norm and (tonumber(ev.hv) == 12 or tonumber(ev.hv) == 13) and beats.near(beats.ends_off(ev_norm), beats.ends_off(o.state)) or false
end
function W.one(w, o)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  local rev, h, evid, kord = mirror.known(proj, o.oid)
  local rk = tostring(proj) .. o.oid
  mirror.asked_of[rk] = nil -- (held for an answer only while this look holds it so again: W.refuse. mirror.apply's track deletion reads it)
  -- (a track whose folder this person didn't change (W.order's refoldered): its parent and depth are the band's version's, whatever REAPER
  -- reads here meanwhile (a folder change landing in pieces, the depths StudioSync works out from the studio's tree, an older StudioSync's
  -- stale parent). Read as this person's, they went out and moved tracks for everyone. rt-sync2d)
  if o.kind == "track" and rev and (h or "") ~= "" and o.hash ~= h and not (w.refoldered or {})[o.oid] then
    local ev = event_file(room_dir, evid)
    local st = ev and not ev.gone and type(ev.state) == "table" and ev.state
    if st and (tostring(st.parent or "") ~= tostring(o.state.parent or "") or (tonumber(st.depth) or 0) ~= (tonumber(o.state.depth) or 0)) then
      o.state.parent, o.state.depth = st.parent or "", st.depth or 0
      o.hash = mirror.track_hash(o.state, opts.local_mix)
    end
  end
  -- the colour has just started or stopped counting here (before 0.36 it never did; SWS auto-colouring switched on
  -- or off): a track that differs from the band's version only in colour isn't a change of ours. With the colour
  -- counting, the band's last change to the track says what it is, so every machine ends up with the same (0.36
  -- and 0.37 kept each machine's own: Bass I differed PC/laptop for good). One sent from a machine whose SWS chose
  -- its colours says nothing: ours stays.
  if rescheme and o.kind == "track" and rev and h ~= "" then
    local ev = event_file(room_dir, evid)
    local function sans_colour(t) -- (through JSON both, as the event's was: REAPER's 0.0 reads back as 0)
      return mirror.track_line(band.json_decode(band.json_encode(t)), opts.local_mix, false)
    end
    if ev and type(ev.state) == "table" and sans_colour(ev.state) == sans_colour(o.state) then
      if scheme ~= "own" and tonumber(ev.state.color) and not ev.state.autocolour and o.ptr and not mirror.tried_track(proj, o.ptr) -- (a colour look tried here stays: rt-nohold)
          and mirror.colour_key(band.color_in(ev.state.color)) ~= mirror.colour_key(band.track_colour(o.ptr)) then
        band.set_track_colour(o.ptr, band.color_in(ev.state.color))
        o.state = mirror.track_state(proj, o.ptr, opts.local_mix)
        o.hash = mirror.track_hash(o.state, opts.local_mix)
      end
      -- (somewhere else in the list too: that's for the look below, now the colour's out of it)
      if (ev.state.after or "") == (o.state.after or "") then remember(proj, o.oid, rev, o.hash, evid, kord); return end
    end
  end
  -- only its place differs from the band's, and not by this person's doing: not a change, and the band's hash is
  -- what's recorded, so everyone's fingerprint agrees whatever order their list has ended up in (once per state and event)
  if o.kind == "track" and rev and h ~= "" and not moved_set[o.oid] and not mirror.reopened[rk] then
    local key = o.hash .. "\0" .. tostring(evid)
    local a = mirror.track_alias[key]
    if a == nil then
      local ev = event_file(room_dir, evid)
      -- (a track Back restored has no hash on its event: it went out on every machine whose list differs: PC, 0.42.11)
      a = ev and type(ev.state) == "table"
        and mirror.same_line(ev.state, o.state, opts.local_mix) and (ev.hash or h) or false
      mirror.track_alias[key] = a
    end
    if a then
      o.hash = a
      if h ~= a then remember(proj, o.oid, rev, a, evid, kord); h = a end
    end
  end
  -- a chain whose hash differs from its event's only as this machine re-encoded it: the band's hash stands (once per
  -- chain text and event), so everyone's fingerprint agrees and nothing re-prints
  if o.kind == "fx" and rev and evid and evid ~= "" then
    local key = o.hash .. "\0" .. evid
    local a = mirror.fx_alias[key]
    if a == nil then
      local ev = event_file(room_dir, evid)
      a = ev and ev.hash and ev.hash ~= o.hash and type(ev.state) == "string" and mirror.fx_same(o.state, ev.state) and ev.hash or false
      mirror.fx_alias[key] = a
    end
    if a then
      o.hash = a
      if h ~= a then remember(proj, o.oid, rev, a, evid, kord); h = a end
    end
  end
  -- this chain reads differently here from what the band has, as a plug-in saves its data its own way, or is still
  -- loading (knobs still, and only just landed or opened): not a change of ours
  if o.kind == "fx" and rev and h ~= "" and h ~= o.hash then
    if mirror.fx_readback[rk] == o.hash then o.hash = h
    elseif reaper.time_precise() < math.max(mirror.fx_loading[rk] or 0, mirror.first_look[tostring(proj)] or 0) then
      -- (knobs as they were when it opened or landed, and the band's plug-ins: one added, removed or moved changes those,
      -- as freezing and unfreezing a track do)
      local ev = event_file(room_dir, evid)
      if ev and type(ev.state) == "string" and plugin_keys(ev.state) == plugin_keys(o.state) and mirror.fx_load_knobs[rk] == mirror.fx_params(o.ptr) and knobs_as_left(proj, o, rk) then
        mirror.fx_readback[rk] = o.hash; o.hash = h; knobs_agreed(proj, o, rk)
      end
    end
  end
  -- its data changed, but no window of it has been open, no knob moved and the plug-ins are the same: nobody did that. Superior Drummer writes
  -- different data after every playthrough, which claimed the Drums, went to everyone and re-printed every item, each pass (PC, 0.57.5)
  -- (its knobs as they landed or were first seen, or as of the last change that went out or landed. Not the knobs of every pass while it
  -- loads: a knob turned from a control surface in that minute then read as quiet, and never went out. Linux stress test, 0.58.77)
  if o.kind == "fx" and o.ptr and (mirror.fx_quiet[rk] == nil or reaper.time_precise() < math.max(mirror.fx_loading[rk] or 0, mirror.first_look[tostring(proj)] or 0)) then
    mirror.fx_quiet[rk] = mirror.fx_load_knobs[rk] or mirror.fx_params(o.ptr)
    mirror.fx_quiet_presets[rk] = mirror.fx_presets(o.ptr)
  end
  -- (and no preset was loaded: a script's or an action's, which opens no window and may move no knob, read as noise. Review, 0.58.89)
  if o.kind == "fx" and o.ptr and mirror.fx_quiet_presets[rk] == nil then mirror.fx_quiet_presets[rk] = mirror.fx_presets(o.ptr) end
  if o.kind == "fx" and rev and h ~= "" and h ~= o.hash and o.ptr and not mirror.fx_was_open(o.ptr) and mirror.fx_quiet[rk] == mirror.fx_params(o.ptr)
      and mirror.fx_quiet_presets[rk] == mirror.fx_presets(o.ptr) then
    local ev = event_file(room_dir, evid)
    if ev and type(ev.state) == "string" and plugin_keys(ev.state) == plugin_keys(o.state) and knobs_as_left(proj, o, rk) then
      mirror.fx_readback[rk] = o.hash; o.hash = h; knobs_agreed(proj, o, rk)
    end
  end
  -- a chain with a restless plug-in: the hash can't see its knobs move, so they're looked at here
  local knobs_moved, knobs
  if o.kind == "fx" and h == o.hash and mirror.knobs_count(o.state) then
    knobs = mirror.fx_params(o.ptr)
    if mirror.fx_knobs[rk] == nil then mirror.fx_knobs[rk] = knobs end
    -- (loaded, still as first seen, but not as left last time: turned while StudioSync wasn't running)
    if not mirror.fxk_ok[rk] and loaded(proj, rk) and mirror.fx_knobs[rk] == knobs and not knobs_as_left(proj, o, rk) then mirror.fx_knobs[rk] = "" end
    knobs_moved = mirror.fx_knobs[rk] ~= knobs
    -- (a patch or IR loaded in a modulated or restless plug-in moves no knob, and its data is out of the hash: when its window closes
    -- with the chain's text changed, the chain goes out. With an LFO running the text always differs, so closing it sends once. 0.58.91)
    if o.ptr and fx_open_now(o.ptr) then mirror.fx_open_text[rk] = mirror.fx_open_text[rk] or mirror.hash(o.state)
    elseif mirror.fx_open_text[rk] then
      if mirror.fx_open_text[rk] ~= mirror.hash(o.state) then knobs_moved = true end
      mirror.fx_open_text[rk] = nil
    end
  end
  if h == o.hash and not knobs_moved then
    -- drift here (rt-sync2 5c): REAPER reads as its record says, but the record's version holds something else (an edit kept on one computer
    -- unnoticed, rt-sync2's bug 1). Looked at once per record; the studio's version put back once per version held, and said only when that
    -- changed something here (a version that reads its own way here, as a fade's 14th digit, changes nothing). Items and automation: plug-in
    -- chains read back their own way on each computer. rt-sync2j
    if rev and h ~= "" and (o.kind == "item" or o.kind == "env" or o.kind == "recv") and mirror.drift_seen[rk] ~= tostring(evid) .. "\0" .. h then
      mirror.drift_seen[rk] = tostring(evid) .. "\0" .. h
      local ev = (evid or "") ~= "" and event_file(room_dir, evid)
      if ev and not ev.gone and mirror.drift_put[rk] ~= evid and not W.reads_as(proj, o, ev) and not (o.kind == "item" and (mirror.is_standin(o.ptr)
          or mirror.only_pick_new(o.track, o.state, ev.state) or mirror.same_but_labels(o.state, ev.state))) then
        mirror.drift_put[rk] = evid
        local where = perm_name(o, by_oid)
        put_back(o, rev, evid, { name = where })
        if select(2, mirror.known(proj, o.oid)) ~= h then
          mirror.drifts[tostring(proj)] = (mirror.drifts[tostring(proj)] or 0) + 1
          sync.put_back(string.format("%s on %s here wasn't the studio's version of it (nothing you did): it's put back as the studio has it",
            o.kind == "item" and "An item" or "Automation", where ~= "" and where or "an unnamed track"))
        end
        return
      end
    end
    if o.kind == "fx" and o.ptr and not mirror.fxk_ok[rk] and loaded(proj, rk) then knobs_agreed(proj, o, rk) end
    -- (mirror.receive doubted this chain, its knobs not as they last landed or went out, and this look finds it unchanged (a plug-in settling
    -- as it loads): the knobs as they are now are what it compares with from here, or the band's chain would wait on it for good)
    if o.kind == "fx" and o.ptr and mirror.fx_doubt[rk] then mirror.fx_last[rk], mirror.fx_doubt[rk] = mirror.fx_params(o.ptr), nil end
    -- (and no leftover print flag: it let the next real edit past the permission checks and hid it from Undo. Nothing held back either: what
    -- it was is the band's. Round 1 review, 0.59.45)
    mirror.reopened[rk], mirror.unsent[rk], mirror.auto[rk] = nil, nil, nil
    if o.kind == "track" then mirror.track_seen[rk] = o.state end -- (the band's, as it reads here: mirror.receive's keep_unsent. rt-fix9)
    held_back_clear(proj, o.oid)
    w.clean[o.oid] = true -- (nothing to do again until it or its record changes: a quick look leaves it out. rt-look)
    return
  end
  -- (put-backs count too: each rewrites an item or chain, and hundreds refused at once held REAPER up as sends did. 0.59.14, review)
  if w.sent + w.back > 0 and reaper.time_precise() - t_send > 0.25 then mirror.unsent[rk], mirror.more = true, true; return end
  -- recorded under a hash this machine no longer makes (before 0.34.4 a Mac hashed plug-in files and colours its
  -- own way): what's here IS the band's version, so it's re-anchored, not sent as a change of ours. Once per record.
  if rev and h ~= "" and not knobs_moved and not mirror.anchor_seen[rk .. "\0" .. h] then
    mirror.anchor_seen[rk .. "\0" .. h] = true
    local ev = event_file(room_dir, evid)
    local on_its_track = ev and (ev.track == nil or ev.track == o.track)
    if ev and W.reads_as(proj, o, ev) then remember(proj, o.oid, rev, o.hash, evid, kord); return end
    -- (an item with takes, the band's version from before which take plays travelled: its own author sends the pick it plays, so
    -- their comp reaches everyone; anyone else keeps theirs till it comes, and isn't sending or putting back a "change". 0.58.85)
    if on_its_track and o.kind == "item" and mirror.only_pick_new(o.track, o.state, ev.state) and not mine(evid) then
      remember(proj, o.oid, rev, o.hash, evid, kord); return
    end
  end
  if mirror.reopened[rk] and rev then -- opened without its last save: the band's version, not this older one
    say_once("reopened" .. tostring(proj), "this project was opened without its last save: what changed since is back as the studio has it")
    if h == "" then -- the band deleted it since: gone here too (2026-10-31: three deleted tracks came back on a reopen)
      mirror.reopened[rk] = nil
      if o.kind == "track" or o.kind == "item" then mirror.apply(proj, { obj = o.kind, oid = o.oid, gone = true }, media, opts.local_mix) end
      -- (its plug-ins, automation and items were read before it went: W.each passes over them, or each threw on the dead track,
      -- "bad argument #1 to 'TrackFX_GetCount' (MediaTrack expected)". P1-6, rt-r2)
      if o.kind == "track" then w.gone_now = w.gone_now or {}; w.gone_now[o.oid] = true end
      w.back = w.back + 1
      return
    end
    return put_back(o, rev, evid, { name = perm_name(o, by_oid) })
  end
  -- (an empty part nobody has sent. Nor one gone from the band and just back with its track: its plug-ins were still on
  -- their way, and "none" went out as this machine's change, taking the Neve from everyone: Mac, 0.42.6)
  -- (nothing of ours waits then: a burst had marked it, and the band's chain never landed, as it waited for ours: PC, 0.42.9)
  if o.state == "" and o.kind ~= "track" and o.kind ~= "item" then
    if not rev then mirror.unsent[rk] = nil; w.clean[o.oid] = true; return end
    -- (recorded as gone, by its own delete or its track's: an empty part is that, not news. Its track deleted and brought back bare (Restore,
    -- Undo, Ctrl+Z) sent "no plug-ins, no automation, no sends" to everyone over the real ones. Full review, 0.59.44)
    if h == "" then
      mirror.unsent[rk] = nil
      -- (and brought now, if its last change isn't a deletion: a part that couldn't land when its track came back (playing, the tab behind)
      -- was retried only when fingerprints differed, so with every computer playing all stayed bare. One cached read a look per bare part.
      -- Round 2 review, 0.59.46)
      local ev = (evid or "") ~= "" and event_file(room_dir, evid)
      if ev and not ev.gone and type(ev.state) == "string" and ev.state ~= "" then
        local ok, applied, hash = pcall(mirror.apply, proj, ev, media, opts.local_mix)
        if ok and applied then remember(proj, o.oid, ev.rev, hash or "", ev.id, mirror.order_of(ev)) end
      else w.clean[o.oid] = true end -- (nothing to bring: done until it changes. A bring that didn't land is tried every look)
      return
    end
  end
  -- plug-ins and automation: only while stopped, once settled (not a whole chain per knob turn, or an envelope per
  -- point drawn)
  if o.kind == "fx" or o.kind == "env" then
    local key = tostring(proj) .. o.oid -- (per tab: a side room's copy shares the oid)
    local f = mirror.fx_seen[key]
    mirror.unsent[rk] = true -- (until it goes: the band's change to it waits)
    if playing then return end
    mirror.unsettled = true -- (Live sync looks again soon)
    if not f or f.hash ~= o.hash or f.knobs ~= knobs then
      local now, cc = reaper.time_precise(), reaper.GetProjectStateChangeCount(proj)
      local n = { hash = o.hash, knobs = knobs, since = now, text = o.state, cc = cc, flips = 0, began = now }
      if o.kind == "fx" then
        n.params = mirror.fx_params(o.ptr)
        -- it changed again with its knobs still and nothing else happening: restless, if it goes on
        if f and f.text and f.hash ~= o.hash and f.cc == cc and f.params == n.params then n.flips, n.began = (f.flips or 0) + 1, f.began or now end
        if n.flips >= mirror.RESTLESS_FLIPS and now - n.began >= mirror.RESTLESS_SECS then
          local names = mirror.fx_differing(f.text, o.state)
          if mirror.restless_add(names) then
            band.log(table.concat(names, ", ") .. " keeps changing its saved data by itself: StudioSync goes by its knobs from now on")
            o.hash = mirror.fx_hash(o.state)
            knobs = mirror.fx_params(o.ptr)
            mirror.fx_knobs[rk] = knobs
            -- (its knobs didn't move: what it reads as now stands for the band's. Going by its knobs isn't a change, and it went out
            -- to everyone as one, at every open where it was found again. 0.59.8. Only if the band's chain has the same plug-ins and
            -- its knobs are as left: a plug-in just added, restless from the start, never went out. Review, 0.59.9)
            local ev = rev and h ~= "" and event_file(room_dir, evid)
            if ev and type(ev.state) == "string" and plugin_keys(ev.state) == plugin_keys(o.state) and knobs_as_left(proj, o, rk) then
              mirror.fx_readback[rk] = o.hash
            end
            n = { hash = o.hash, knobs = nil, since = now }
          end
        end
      end
      mirror.fx_seen[key] = n
      -- (an undo point since the last look: the edit is finished (a drop, a script's undo block, a typed value), so it goes now. A drag isn't
      -- looked at until the drop, and a knob turned from a control surface makes no undo point, so that settles. Not on a project's first look,
      -- while its plug-ins load. An envelope point set from a script took 4.2 s to go: 3 s of settling, then the next 2 s pass. rt-look)
      local last_cc = mirror.look_cc[tostring(proj)]
      if not (n.text and n.flips == 0 and last_cc and cc ~= last_cc) then settle_at(now + mirror.SETTLE_SECS); return end
    elseif reaper.time_precise() - f.since < mirror.SETTLE_SECS then settle_at(f.since + mirror.SETTLE_SECS); return end
  end
  local name = perm_name(o, by_oid)
  -- someone else is working on it right now (lib/presence.lua): said, never put back. Both changes go out and are merged everywhere (items by
  -- line and note, tracks by setting, automation by point: mirror.MERGES); where both changed the same thing the later stands, and the other
  -- gets "Use mine". The 15 s hold put your edit back, which outlasted the conflict once changes came in 0.25 s. (James, 2026-11-20: rt-merge)
  local holder = rev and opts.held and opts.held(o.oid)
  if holder then
    local k, now = "editing " .. tostring(proj) .. o.oid .. "\0" .. tostring(holder), reaper.time_precise()
    if not mirror.said[k] or now - mirror.said[k] > 30 then
      mirror.said[k] = now
      band.log(string.format("%s is editing %s too: both changes go in, and where you both change the same thing the later one stands", holder,
        o.kind == "track" and ("track " .. (name ~= "" and name or "(unnamed)")) or ((o.kind == "item" and "that item" or mirror.PART[o.kind]) .. " on " .. (name ~= "" and name or "an unnamed track"))))
    end
  end
  local last = rev and event_file(room_dir, evid) or nil
  -- (an item's or part's track by the name it has now, not the one its last change was made under: a claimed Keys renamed Piano let anyone
  -- delete its older items, and refused its claimant on the rest. A view: the read event isn't changed. Full review, 0.59.44)
  local now_name = last and o.kind ~= "track" and last.track and by_oid[last.track] and by_oid[last.track].state.name
  if now_name and now_name ~= last.name then last = setmetatable({ name = now_name }, { __index = last }) end
  -- (a track whose lanes alone read differently from the band's version here (their names, which play), on a look with no edit of this
  -- person's behind it, after the project's first: REAPER's own reading, not a change. A fresh REAPER read XT Rec A's lane names as 1 to 8 and
  -- their play states its own way some seconds after opening, with nobody editing, and that went out and replaced the band's lane names on
  -- every computer (LinuxBox2, rt-r1; left by rt-fix6a, which stopped the auto-claim). What's here stands for the band's version, said once;
  -- a comp or a lane renamed by hand has an edit behind it and goes out as before, as does what a project's first look finds changed while
  -- Live sync was off. Only with Live sync's edit time (opts.edited_at). rt-converge)
  if o.kind == "track" and last and not last.gone and type(last.state) == "table" and w.edited == false and not w.first_here
      and mirror.same_but_lanes(o.state, last.state, opts.local_mix) then
    say_once("lanes" .. rk, string.format("%s: its lanes read differently here than the studio has them, with no edit of yours: left as they are, and not sent",
      (o.state.name or "") ~= "" and o.state.name or "a track"))
    mirror.unsent[rk] = nil
    return remember(proj, o.oid, rev, o.hash, evid, kord)
  end
  -- (on the track the band has it on: moved to another track with nothing else changed, it's a change. REAPER check, rt-edits)
  if o.kind == "item" and last and (last.track == nil or last.track == o.track) and type(last.state) == "string" and type(o.state) == "string"
      and mirror.same_but_labels(o.state, last.state) then
    return remember(proj, o.oid, rev, last.hash or o.hash, evid, kord) -- (the event's hash: fingerprints stay the same as everyone's)
  end
  -- (a track renamed to a name someone else has claimed: refused. Claims go by name, so it took their claim over, or lost yours, by whose date
  -- was newer. Not in Everyone, where claims don't hold. James: refuse. Round 1 review, 0.59.45)
  if o.kind == "track" and last and not last.gone and type(last.name) == "string" and name ~= "" and last.name:lower() ~= name:lower()
      and opts.mode ~= "everyone" and w.is_claimed and w.is_claimed(name) then
    local who = w.owner_of and w.owner_of(name)
    if who and who ~= me then
      return put_back(o, rev, evid, { name = last.name, text = string.format("%s has claimed %s: pick another name", tostring(who), name) })
    end
  end
  -- allowed where it is now, and where it was (moving an item off a claimed track, or renaming a claimed track,
  -- mustn't slip past the claim)
  -- (a wet take StudioSync just made: whoever is to print it may send it, whatever the claims: prints.printer)
  local auto = o.kind == "item" and mirror.auto[tostring(proj) .. o.oid]
  local ok_now = auto or allowed(o, name, o.pos) or (o.kind == "track" and last ~= nil and allowed(o, last.name or "", last.pos))
  local ok_before = auto or not last or last.gone or allowed(o, last.name or "", last.pos)
  if ok_now and ok_before then return W.send(w, o, rk, rev, evid, kord, last, name, knobs) end
  -- (held back only by a bandmate's auto-claim, Claims mode: an item, automation or track settings that merge with their change go out, and
  -- only an edit to the same note, point or setting asks them. Asked, two people adding notes to one part waited 30 s and were put back:
  -- Cross Test, 0.59.49.70. rt-merge)
  -- (not a track's rename: a claim holds a track by its name, so a new name takes it out of the claim. Renamed on a bandmate's auto-claim, it
  -- went out as a setting they hadn't touched, their claim stayed on the old name and the renamer auto-claimed the new one. REAPER check,
  -- 0.59.49.73: asked for, as any edit to a lasting claim. rt-claims)
  local renamed = o.kind == "track" and last ~= nil and not last.gone and type(last.name) == "string" and last.name:lower() ~= name:lower()
  if opts.soft and not renamed and mirror.MERGES[o.kind] and type(o.state) == (o.kind == "track" and "table" or "string") then
    local by_now = not ok_now and opts.soft(name, o.pos)
    local by_before = not ok_before and last and opts.soft(last.name or "", last.pos)
    if (ok_now or by_now) and (ok_before or by_before) then
      local clash = false
      for _, by in ipairs({ by_now or by_before, (by_now and by_before and by_before ~= by_now) and by_before or nil }) do -- (moved from one's to another's: both)
        clash = clash or (last ~= nil and mirror.clashes(room_dir, o.kind, o.state, last, by))
      end
      if not clash then return W.send(w, o, rk, rev, evid, kord, last, name, knobs) end
    end
  end
  return W.refuse(w, o, rk, rev, evid, kord, last, name, ok_before)
end
function W.prints(w)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  -- MIDI prints: an item whose newest change is this person's gets a fresh print once its notes, length or the
  -- band's plug-in chain on its track changed (it goes out on the next pass). Only theirs, so two machines never take
  -- turns re-printing one item. Rendering needs this tab in front and the transport stopped; two per pass at most.
  if reaper.EnumProjects(-1) == proj and not playing and not mirror.more then -- (prints wait until a burst has gone)
    local prints, made = require("prints"), 0
    prints.begin_look() -- (each track's routing and plug-ins worked out once for all its items, not once each: 0.59.19)
    w.ara = prints.watch_ara(proj, w.ara_tracks) -- (a Melodyne window closed: that take gets a new print below)
    pcall(prints.release_held, proj) -- (FX held off for a part that's gone)
    pcall(require("libraries").tick, proj, cfg) -- (which of the song's sounds and small files this computer has, once a minute: lib/libraries.lua. rt)
    -- takes become lanes, by whoever owns them (their newest change, or not sent yet). Once caught up: an old file reopened
    -- split its old comps and sent them before the band's newer versions had landed (laptop, 0.42.9)
    if mirror.has_takes(w.print_tracks) and w.pending() == 0 then
      prints.takes_to_lanes(proj, function(it)
        local _, _, k = mirror.known(proj, itm_oid(it))
        return not k or k == "" or mine(k)
      end, cfg.root, w.print_tracks) -- (only while the studio's setting is on: Settings > Studio. James, rt)
    end
    local here = { [me] = true } -- (bandmates in the song now: who may print in place of whoever changed an item)
    for u in pairs(opts.here or {}) do here[u] = true end
    local keys_of = {} -- track -> the plug-in keys its prints go through
    -- (a restless plug-in's knobs aren't in its chain's hash, but they change the sound: Disperser's Amount moved
    -- and went out, and the print stayed as it was: Mac, 0.42.1. Once per chain a pass)
    local function sounds(f)
      if not f then return nil end
      if f.print_key == nil then f.print_key = mirror.knobs_count(f.state) and (f.hash .. mirror.hash(mirror.fx_params(f.ptr))) or f.hash end
      return f.print_key
    end
    -- ("nothing to print" remembered per item, by its state, its version, what its print goes through (its track's chain and a routed
    -- instrument's, restless knobs included) and who's here, and looked at again after a minute: every item was walked on every look, 60 to 90
    -- ms at 3,000 MIDI items. Round 1 review, 0.59.45)
    local who_here = {}
    for u in pairs(here) do who_here[#who_here + 1] = u end
    table.sort(who_here)
    who_here = table.concat(who_here, "\0")
    local now = reaper.time_precise()
    -- (the alert bar's Try again forgets "nothing to print": a silent print waited up to a minute for it. Round 2 review, 0.59.46)
    local retry = reaper.GetExtState(band.SECTION, "prints retry")
    if retry ~= mirror.print_retry_seen then mirror.print_retry_seen, mirror.print_quiet = retry, {} end
    -- (quiet_min: the oldest "nothing to print" an item has, quiet_missing: one has none or wasn't looked at; a quick look goes by them to look
    -- at only the changed items until one comes due. rt-look)
    local quiet_min, quiet_missing = math.huge, false
    local function note_quiet(o, key) -- (not while any print waits its turn or renders: one picked up later reads as nothing to do until then)
      if not (prints.waiting() or require("bgrender").waiting()) then mirror.print_quiet[tostring(proj) .. o.oid] = { key = key, at = now }
      else quiet_missing = true end
    end
    -- (a quick look: only an item that changed, whose track or its plug-ins did, a restless chain's, or one not found quiet in the last minute.
    -- Anything that changes every item's answer (who's here, any chain or routing, the last look not getting here) looks at them all. rt-look)
    local want = mirror.print_want(w, who_here, now)
    w.prints_who = who_here
    for _, o in ipairs(objs) do
      local kh, kev, fx, dfx, qkey
      if made < 2 and o.kind == "item" and (not want or want(o)) and reaper.ValidatePtr2(proj, o.ptr, "MediaItem*") then
        kh, kev = select(2, mirror.known(proj, o.oid))
        fx = by_oid["F" .. o.track:sub(2)]
        local dest = prints.route(reaper.GetMediaItem_Track(o.ptr)) -- (an instrument on another track: its chain is part of the print)
        dfx = dest and by_oid["F" .. mirror.track_oid(dest):sub(2)]
        qkey = tostring(o.hash) .. "\0" .. tostring(kev) .. "\0" .. tostring(sounds(fx)) .. "\0" .. tostring(sounds(dfx)) .. "\0" .. who_here
        local q = mirror.print_quiet[tostring(proj) .. o.oid]
        if q and q.key == qkey and now - q.at < 60 then qkey, quiet_min = nil, math.min(quiet_min, q.at) end -- (else it's noted again now, below)
      elseif made >= 2 and o.kind == "item" then quiet_missing = true -- (not looked at this time: all of them next time)
      end
      if qkey then
        -- who refreshes a print (prints.printer): the track's printer if they're here and can, else whoever changed
        -- it last if they can, else the first one here who can. Whoever changed it last but may not change it now
        -- (someone claimed the track since) is stood in for by the one who may (laptop, 2026-10-31: its re-print of a
        -- claimed track's item was put back three times).
        local name = perm_name(o, by_oid)
        local may = false
        -- (a side room starts as a copy: what hasn't changed in it keeps the print it came with. Another machine's reading of the
        -- same chain differs, so whoever opened the room rendered the Drums again: laptop, 0.42.5)
        local same_as_parent = false
        if room ~= "main" and fx then
          local _, _, fev = mirror.known(proj, fx.oid)
          local direct = require("direct") -- (a change that came over the direct link is this room's too: James, 0.60.0-rt)
          same_as_parent = not reaper.file_exists(direct.path(nil, room_dir .. "/events", tostring(kev) .. ".json")) and not reaper.file_exists(direct.path(nil, room_dir .. "/events", tostring(fev) .. ".json"))
        end
        -- (not an item that differs from the band's and isn't yours to change: its put-back waits (MIDI editor open, a recording on its way),
        -- and a print of the refused notes went out with them past the claim. Cost: one compare an item. Round 1 review, 0.59.45)
        local refused_here = kh ~= o.hash and not allowed(o, name, o.pos)
        local relay
        if fx and kev and not same_as_parent and not refused_here then
          local tr = reaper.GetMediaItem_Track(o.ptr)
          local author = mine(kev) and me or (event_file(room_dir, kev) or {}).user
          if type(author) ~= "string" then author = nil end
          if author and author ~= me and not opts.can(author, name, o.pos) and allowed(o, name, o.pos) then author = me end
          keys_of[tr] = keys_of[tr] or prints.track_keys(tr)
          local function can(u) if u == me then return prints.track_plays(tr, true) end return prints.has(cfg, u, keys_of[tr]) end
          local printer = prints.printer(name, author, here, opts.printers or {}, can)
          may = printer == me
          -- (nobody here has the whole chain: it may print in stages, each on a computer that has its part. lib/prints.lua relay_stage,
          -- James 0.59.49. The chains' text for linked knobs, which keep a part out)
          if not printer then relay = { author = author, here = here, me = me, chains = { fx.state, dfx and dfx.state } } end
        end
        if may or relay then
          local ok, did, waiting = pcall(prints.refresh, proj, o.ptr, media, sounds(fx), sounds(dfx), cfg, relay)
          if ok and did then made = made + 1; mirror.auto[tostring(proj) .. o.oid] = true -- (its next send is StudioSync's, not theirs)
          elseif ok and not waiting then note_quiet(o, qkey) else quiet_missing = true end -- (a stage waiting on a computer that's here: looked at again next pass)
        else note_quiet(o, qkey) end
      end
    end
    -- (a print just went on: out on the very next pass. It waited for the 10-second look: 9 s on a print that was
    -- already there, 18 s on a rendered one: PC, 0.41.1)
    if made > 0 then mirror.more = true end
    local L = w.look
    if want and L then quiet_min, quiet_missing = math.min(quiet_min, L.quiet_min or -math.huge), quiet_missing or L.prints_missing end
    w.quiet_min, w.prints_missing = quiet_min, quiet_missing
    prints.end_look()
  end
end
mirror.gone_why = recs.view("gone_why") -- tostring(proj) .. oid -> "user" (a deletion of this person's) or "not": W.gone's judgement, until seen again
mirror.empty_since = mirror.empty_since or {} -- tostring(proj) -> when a look first found it with no tracks and the studio's records (W.gone)
mirror.seen_here = mirror.seen_here or {} -- tostring(proj) -> { oid = true }: every object a look has seen since this opening (W.gone's (2b), mirror.watch)
mirror.EMPTY_SECS = 10 -- seconds an emptied project is left as it is before the studio's tracks are put back (W.gone, rt-guard)
mirror.guard_said = mirror.guard_said or {}
mirror.order_owed = mirror.order_owed or {} -- tostring(proj) -> tracks W.gone put back wait for mirror.keep_order (mirror.watch, at its end)
function mirror.guard_say(pk, now, text) -- (once a minute a project at most: a put-back that waits would say it every pass)
  if now - (mirror.guard_said[pk] or -math.huge) >= 60 then mirror.guard_said[pk] = now; require("band").log(text) end
end
function W.gone(w)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  local undeleted = {}
  -- gone here: deleted (sent, if allowed) or put back
  local i, gone = 0, {}
  -- (a quick look: only what was here at the last look, was left gone then, or was recorded since, not every record. rt-look)
  local cand, ci = w.gone_oids, 0
  w.gone_seen = {}
  while true do
    local ok, oid
    if cand then ci = ci + 1; oid = cand[ci]; ok = oid ~= nil
    else ok, oid = reaper.EnumProjExtState(proj, mirror.SEC, i) end
    if not ok then break end
    i = i + 1
    local rev, h, evid, kord = mirror.known(proj, oid)
    -- (object records only, "rev|hash|event|order": the section also keeps "fxk <oid>" and "master fxen held", which read as gone and were
    -- overwritten with "0|||" every pass: knob checks failed after the first minute and the band's master FX switch went back on. Review, 0.58.92)
    if not seen[oid] and rev and h ~= "" then
      w.gone_seen[#w.gone_seen + 1] = oid
      local is_it, stray, standin
      if oid:sub(1, 1) == "I" then is_it, stray, standin = mirror.local_copy_is_it(proj, oid) end
      if is_it then
        -- still here, on a track of this machine's own (Real time, "yours, not sent"): not deleted. Sent as gone, it
        -- went for everyone (review, 2026-10-31); the band keeps it where it was
        say_once("local" .. oid, "an item of the studio's is on a track of your own: it isn't sent from there, and the others keep it where it was (move it back to a studio track to change it)")
      else
        -- (a copy that kept the deleted original's id is yours alone from now: left with it, the band's next change or a restore of the
        -- original landed on it. Round 1 review, 0.59.45)
        -- (a stand-in for it goes with it: grey for good otherwise. One is made again if a version of it still has to land. rt-converge)
        if stray and standin then reaper.DeleteTrackMediaItem(reaper.GetMediaItem_Track(stray), stray)
        elseif stray then reaper.GetSetMediaItemInfo_String(stray, "P_EXT:band_oid", "", true) end
        gone[#gone + 1] = { oid = oid, rev = rev, evid = evid, order = kord }
      end
    end
  end
  -- tracks first: a bandmate's track deleted here came back without its items, which had nowhere to land yet, and that
  -- machine stayed different until the owner next changed them (laptop, 0.42.2)
  local function gone_rank(g) return g.oid:sub(1, 1) == "T" and 1 or 2 end
  -- (and tracks in the studio's order: one put back lands under the track its version names, so that one has to be back first. rt-guard)
  local in_order = {}
  for _, g in ipairs(gone) do
    if g.oid:sub(1, 1) == "T" then
      local best = mirror.read_order(room_dir)
      for k, x in ipairs(best and best.list or {}) do in_order[x] = k end
      break
    end
  end
  table.sort(gone, function(a, b)
    if gone_rank(a) ~= gone_rank(b) then return gone_rank(a) < gone_rank(b) end
    local ra, rb = in_order[a.oid] or math.huge, in_order[b.oid] or math.huge
    if ra ~= rb then return ra < rb end
    return rank.less(a.oid, b.oid)
  end)
  -- (rt-guard: a deletion goes out only with something to show this person made it here, this session: not a new opening, and an edit of
  -- theirs behind the look (mirror.user_edited, as auto-claims judge). A project with no tracks at all needs a new undo point of someone's on
  -- top, whatever the edit count says (a project read while closing or loading moves it). Each absence is judged once, on the look that
  -- first misses it (mirror.gone_why), so a burst's rest and a deletion held for a claimer's answer go as judged. Without it the band's last
  -- version is put back and nothing is sent; an emptied project is left alone for EMPTY_SECS first. On 11-23 a look sent deletions of
  -- Cross Test's 3 tracks and 10 items for a project it read with its records and none of its objects: docs/rt/rt-reopen.md)
  local pk, now = tostring(proj), reaper.time_precise()
  for k in pairs(mirror.gone_why) do if k:sub(1, #pk) == pk and seen[k:sub(#pk + 1)] then mirror.gone_why[k] = nil end end
  -- (what each deleted track held: its items, missing with it, named on the track's deletion (`items`), so each receiver keeps only work of
  -- its own the deleter never saw. rt-sync2 section 1, rt-sync2b)
  local held_items = {}
  for _, g in ipairs(gone) do
    if g.oid:sub(1, 1) == "I" and (g.evid or "") ~= "" then
      local e = event_file(room_dir, g.evid)
      local t = e and e.track
      if type(t) == "string" then held_items[t] = held_items[t] or {}; table.insert(held_items[t], g.oid) end
    end
  end
  local hold_empty, guarded = false, 0
  if #gone == 0 then mirror.empty_since[pk] = nil
  else
    local tracks_here = false
    for t = 0, reaper.CountTracks(proj) - 1 do if not local_track(reaper.GetTrack(proj, t)) then tracks_here = true; break end end
    local evidence = not w.opened_now and w.edited ~= false and (tracks_here or w.new_point == true)
    if tracks_here or evidence then mirror.empty_since[pk] = nil
    else
      mirror.empty_since[pk] = mirror.empty_since[pk] or now
      hold_empty = now - mirror.empty_since[pk] < mirror.EMPTY_SECS
      if hold_empty then mirror.guard_say(pk .. " empty", now, "this project has no tracks but still holds the studio's: nothing is sent to the others for it, and if it stays empty the studio's tracks come back") end
    end
    -- (and the object was here: a look since this opening saw it, or StudioSync put it here since the last look. A record whose object this
    -- session never had is no deletion of this person's, whatever they edited meanwhile. rt-sync2 section 6 (2b), rt-sync2c)
    local was_here, put_here = mirror.seen_here[pk] or {}, w.remembered or {}
    for _, g in ipairs(gone) do
      local k = pk .. g.oid
      mirror.gone_why[k] = mirror.gone_why[k] or (evidence and (was_here[g.oid] or put_here[g.oid]) and "user") or (not hold_empty and "not") or nil
    end
  end
  -- (a look that would delete half the song's tracks or more asks this person first: James's decision 2, 2026-11-27, through opts.big_delete
  -- (Live sync's claimask.big_delete, the panel's Yes / No). Held meanwhile, with what's on them, as an ask holds; No, or no answer, puts them
  -- back with what's on them. rt-sync2 section 6 (4), rt-sync2c. Only from 2 tracks deleted: one track never asks, even in a song of one or
  -- two (James, 2026-11-27 15:57: "From 2 tracks deleted"; rt-sync2c Recommendation 4))
  local big_held, big_kept = {}, {}
  if opts.big_delete then
    local del, here = {}, 0
    for _, g in ipairs(gone) do if g.oid:sub(1, 1) == "T" and mirror.gone_why[pk .. g.oid] == "user" then del[#del + 1] = g.oid end end
    if #del > 0 then
      for t = 0, reaper.CountTracks(proj) - 1 do if not local_track(reaper.GetTrack(proj, t)) then here = here + 1 end end
      if #del >= 2 and 2 * #del >= here + #del then
        local yes = opts.big_delete(#del, here + #del, table.concat(del, ","))
        for _, oid in ipairs(del) do if yes == nil then big_held[oid] = true elseif yes == false then big_kept[oid] = true end end
      end
    end
  end
  for _, g in ipairs(gone) do
    local gk = pk .. g.oid
    if hold_empty and mirror.gone_why[gk] == nil then goto next_gone end -- (an emptied project, waiting: nothing judged or changed)
    if w.sent + w.back > 0 and reaper.time_precise() - t_send > 0.25 then mirror.more = true; break end -- (the rest next pass, as above)
    -- (gone here, whatever happens to it below: nothing of ours waits on it. A flag left on a deleted track's plug-ins held a bandmate's
    -- restored chain back for good, and an empty chain won. 0.59.14, review)
    mirror.unsent[tostring(proj) .. g.oid] = nil
    held_back_clear(proj, g.oid)
    local ok, err = pcall(function()
      local last = event_file(room_dir, g.evid)
      -- (its last change is named but isn't here, so the deletion can't say what it was or check who may make it. Taken for gone, it was deleted
      -- here only, never sent and never healed: the projects differed for good. Left as it was instead, said once: the band's next change to it
      -- brings it back here. Review, 0.58.53)
      if not last and (g.evid or "") ~= "" then
        return say_once("gone" .. g.oid, "a deleted " .. (g.oid:sub(1, 1) == "T" and "track" or "item") ..
          " couldn't go to the others (its history isn't on this computer yet), so it may come back: delete it again once Live sync has caught up")
      end
      if not last then -- nothing ever sent: forgotten, not resurrected or repeated
        return remember(proj, g.oid, g.rev or 0, "", g.evid)
      end
      local o = { kind = last.obj or (g.oid:sub(1, 1) == "T" and "track" or "item"), oid = g.oid, track = last.track, state = last.state }
      local name = last.name or ""
      if o.kind ~= "track" and o.track and by_oid[o.track] then name = by_oid[o.track].state.name or name end -- (its track's name now, as W.one. 0.59.44)
      local _, th, tev = mirror.known(proj, o.track or "")
      local asked_memo -- (Claims: the ask, made once, below; false lets the deletion go: an auto-claimer the link can't reach. rt-fix6a)
      local function ask_once()
        if not asked_memo then asked_memo = { nil, nil }; if opts.ask then asked_memo = { opts.ask(name, last.pos) } end end
        return asked_memo[1], asked_memo[2]
      end
      local bt = o.kind == "track" and g.oid or o.track or ""
      if big_held[bt] then -- (the big deletion's ask waits: so does everything on its tracks)
        mirror.unsent[tostring(proj) .. g.oid] = true
        if o.kind == "track" then w.held_tracks[g.oid] = true end
        return
      elseif big_kept[bt] then -- (No, or no answer: back, with what was on them)
        if o.kind == "track" then w.back_tracks[g.oid] = true end
        mirror.gone_why[gk] = nil
        return put_back(o, g.rev, g.evid, { name = name })
      end
      if kept_back[o.track or ""] then -- (on a folder or bus that was refused above: it comes back with it)
        put_back(o, g.rev, g.evid, { name = name })
      elseif mirror.PART[o.kind] and w.back_tracks[o.track or ""] then -- (its track's deletion was refused just now: it comes back whole, not
        -- bare with its plug-ins, automation and sends marked gone. Full review, 0.59.44)
        put_back(o, g.rev, g.evid, { name = name })
      elseif mirror.PART[o.kind] and w.held_tracks[o.track or ""] then -- (its track's deletion waits for an answer, below: so do they)
        mirror.unsent[tostring(proj) .. g.oid] = true
      elseif mirror.PART[o.kind] then -- (its track went: the track's own deletion covers it)
        remember(proj, g.oid, (g.rev or 0) + 1, "", g.evid)
      elseif o.kind == "item" and th == "" and not mine(tev)
          and not mirror.find(proj, "track", o.track) then
        -- the band deleted its track, and the item went with it here before the item's own delete arrived: theirs,
        -- not ours (the Mac put back 226 of a deleted track's items one by one: laptop's restore, 0.34.4). Same rev,
        -- so the item's delete still lands when it comes.
        -- (and the same order: recorded without it, an earlier version of the same rev that arrived after (one session's first change, a
        -- bandmate's made at once) beat the record and brought the item back, on this computer alone. rt-converge)
        remember(proj, g.oid, g.rev or 0, "", g.evid, g.order)
      elseif mirror.gone_why[gk] ~= "user" then -- (no deletion of this person's behind it: the band's version back, nothing sent. rt-guard, above)
        -- (its items and parts come back with it, and it goes to its place in the studio's order: it landed wherever apply put it, which the
        -- order list didn't say, and a late joiner had another order. The soak's reopen, seed 37)
        if o.kind == "track" then w.back_tracks[g.oid] = true; mirror.order_owed[pk] = true end
        guarded = guarded + 1
        local was_back = w.back
        put_back(o, g.rev, g.evid, { name = name })
        if w.back > was_back then mirror.gone_why[gk] = nil end -- (it's back: if it goes again, that's judged afresh)
      elseif sync.below_floor() then -- (below the studio's version floor: your deletion waits unsent, as W.send keeps an edit. docs/rt/rt-floor.md)
        mirror.unsent[tostring(proj) .. g.oid] = true
        say_once("floor", sync.floor_words())
      elseif allowed(o, name, last.pos) or ask_once() == false then
        -- (the clock past what it deletes, and an owner's step, as W.send does: a restart behind the version's clock read as made apart, and
        -- a non-owner's later edit brought an owner's deletion back. Round 1 review, 0.59.45)
        mirror.hlc_seen(last.hlc)
        local unasked = asked_memo ~= nil and asked_memo[1] == false or nil -- (past an auto-claim that couldn't be asked: as W.send says it)
        local items
        if o.kind == "track" then
          items = held_items[g.oid] or {}
          table.sort(items)
          if #items > mirror.ITEMS_MAX then items = nil end
        end
        local ev = { type = "obj", obj = o.kind, oid = g.oid, rev = mirror.next_rev(g.rev, mirror.owned(opts, me, name, last.pos, w.is_claimed)), base = g.rev or 0, base_ev = (g.evid or "") ~= "" and g.evid or nil, gone = true, track = o.track, name = name, pos = last.pos, act = w.act, unasked = unasked, items = items }
        local id = sync.post(cfg, song, room, ev)
        if o.kind == "track" and opts.sent then pcall(opts.sent, o, name, ev) end -- (Claims: your auto-claim on a track you deleted goes with it. rt-converge)
        remember(proj, g.oid, ev.rev, "", id, mirror.order_of(ev)) -- (with its order: a racing edit is settled alike everywhere)
        mirror.unsent[tostring(proj) .. g.oid] = nil
        w.sent = w.sent + 1
        if o.kind == "track" and holds[g.oid] then -- (nobody else's: it goes, and is said)
          local names = {}
          for _, x in ipairs(holds[g.oid].oids) do if holds[g.oid].names[x] then names[#names + 1] = holds[g.oid].names[x] end end
          band.log(string.format("you deleted %s, which held %s: they aren't in it any more", name ~= "" and name or "a track", table.concat(names, ", ")))
        end
      else
        -- (Claims: someone else's claim is asked for first, as an edit to it is (W.refuse): deleting several of their items or tracks at once
        -- went to the old suggestion instead. Held meanwhile: still gone here, nothing sent, the band's changes to it waiting; Release sends the
        -- deletion on a later look, Keep or no answer puts it back with the words. One ask per claim, however many it covers. rt-edits)
        local asked, quiet = ask_once()
        if asked == true then
          mirror.unsent[tostring(proj) .. g.oid] = true
          if o.kind == "track" then w.held_tracks[g.oid] = true end
          return
        end
        if type(asked) == "string" then
          if o.kind == "track" then w.back_tracks[g.oid] = true end
          return put_back(o, g.rev, g.evid, { name = name, text = asked, quiet = quiet })
        end
        local who = w.owner_of and w.owner_of(name, last.pos)
        local to = propose(o, g.rev, who, name, last.pos, name, true)
        if o.kind == "track" then w.back_tracks[g.oid] = true end
        if o.kind == "item" and not to then -- (one line for all of a track's: a deleted track's items each said so)
          undeleted[name] = (undeleted[name] or 0) + 1
          put_back(o, g.rev, g.evid, { name = name })
        else
          put_back(o, g.rev, g.evid, { name = name, text = string.format("%s on %s isn't yours to delete: it's back%s",
            o.kind == "track" and "that track" or "that item", name ~= "" and name or "an unnamed track", to and (", and suggested to " .. who) or "") })
        end
      end
    end)
    if not ok then held_back_set(proj, g.oid); say_once("err" .. g.oid, "mirror sync skipped " .. g.oid .. ": " .. tostring(err)) end
    if select(2, mirror.known(proj, g.oid)) == "" then mirror.gone_why[gk] = nil end -- (settled gone: sent, or the band's already)
    ::next_gone::
  end
  if guarded > 0 then
    mirror.guard_say(pk, now, string.format("%d track(s) or item(s) of the studio's weren't in this project, with no deletion of yours behind it (a file older " ..
      "than the studio, or a project read while closing or loading): they're back as the studio has them, and nothing was sent to the others", guarded))
  end
  for name, n in pairs(undeleted) do
    sync.put_back(string.format("%s on %s %s yours to delete: %s back", n == 1 and "that item" or (n .. " items"), name ~= "" and name or "an unnamed track", n == 1 and "isn't" or "aren't", n == 1 and "it's" or "they're"))
  end
end
function W.remember_holds(w)
  local band, sync, proj, cfg, song, room, opts, me = w.band, w.sync, w.proj, w.cfg, w.song, w.room, w.opts, w.me
  local room_dir, media, objs, by_oid, holds, playing = w.room_dir, w.media, w.objs, w.by_oid, w.holds, w.playing
  local mine, allowed, say_once, others_claims, put_back, propose, bus_note = w.mine, w.allowed, w.say_once, w.others_claims, w.put_back, w.propose, w.bus_note
  local suggest, kept_back, credit, moved_set, seen, t_send, scheme, rescheme = w.suggest, w.kept_back, w.credit, w.moved_set, w.seen, w.t_send, w.scheme, w.rescheme
  do -- (what each track holds, for the next look: a deleted track's can't be read any more)
    local list, names, silent = {}, {}, {}
    for _, o in ipairs(objs) do
      if o.kind == "track" then
        names[o.oid] = o.state.name
        if tostring(o.state.mainsend) == "0" and not mirror.said["hwout" .. tostring(proj) .. o.oid]
            and reaper.GetTrackNumSends(o.ptr, 0) == 0 and reaper.GetTrackNumSends(o.ptr, 1) == 0 then silent[#silent + 1] = o end
        -- shortcut: VCA groups 1 to 32 only (the rest are a second pair of calls): a VCA in 33 to 64 isn't seen as holding anything.
        list[#list + 1] = { oid = o.oid, parent = o.state.parent, recv = by_oid["R" .. o.oid:sub(2)] and by_oid["R" .. o.oid:sub(2)].state,
          lead = reaper.GetSetTrackGroupMembership(o.ptr, "VOLUME_VCA_LEAD", 0, 0), follow = reaper.GetSetTrackGroupMembership(o.ptr, "VOLUME_VCA_FOLLOW", 0, 0) }
      end
    end
    local now = {}
    for oid, oids in pairs(mirror.feeders(list)) do
      local held = {}
      for _, x in ipairs(oids) do held[x] = names[x] end
      now[oid] = { oids = oids, names = held, name = names[oid] or "" }
    end
    mirror.holds[tostring(proj)] = now
    -- A bandmate's track with its master send off and no send here plays silent: hardware outputs never travel. Said once, once caught up
    -- (its sends may still be on their way before). 0.59.14
    if #silent > 0 and w.pending() == 0 then
      for _, o in ipairs(silent) do
        local _, _, evid = mirror.known(proj, o.oid)
        local ev = evid and evid ~= "" and not mine(evid) and event_file(room_dir, evid)
        if ev and type(ev.user) == "string" then
          say_once("hwout" .. tostring(proj) .. o.oid, string.format("%s goes only to a hardware output on %s's computer: it's silent here",
            (o.state.name or "") ~= "" and o.state.name or "A track", ev.user))
        end
      end
    end
  end
end

-- proj .. oid -> a bandmate's fader or knob shown here live, their change for it not landed yet: neither sent as yours nor put back (lib/controllers.lua)
mirror.previewing = recs.view("previewing")
-- Every object of a look through W.one. (A function of its own, so the hold-back of one that threw is tested. Round 3 review, 0.59.48)
-- A track a bandmate's live move is showing on (lib/controllers.lua: `pv` names the settings it shows) and changed here in another setting:
-- it goes through W.one now, with the shown settings as the band has them, so yours goes out at once and theirs isn't sent as yours. Left
-- out of W.one whole, a colour, a mute or a rename made as a bandmate moved the fader waited for the preview to end, which (its change
-- having landed before its let-go) was the 60 s timeout: rt-r6's G, 61-63 s late, and a minute-late claim ask put back unanswered. Only
-- shown settings differing from the band's: left alone, as before. -> true to go through W.one (o's state is then the masked one). rt-fix9
function W.past_preview(w, o, pv)
  if o.kind ~= "track" or type(pv) ~= "table" or type(o.state) ~= "table" then return false end
  local _, h, kev = mirror.known(w.proj, o.oid)
  local ev = (kev or "") ~= "" and h ~= "" and event_file(w.room_dir, kev)
  if not (ev and type(ev.state) == "table") then return false end
  local st = {}
  for k, v in pairs(o.state) do st[k] = v end
  for f in pairs(pv) do if ev.state[f] ~= nil then st[f] = ev.state[f] end end
  if mirror.same_line(st, ev.state, w.opts.local_mix) then return false end
  o.state, o.hash = st, mirror.track_hash(st, w.opts.local_mix)
  return true
end
function W.each(w)
  local dirty = w.dirty -- (a quick look: only what may have changed, or still has something to do. rt-look)
  for _, o in ipairs(w.objs) do
    w.seen[o.oid] = true
    local pv = mirror.previewing[tostring(w.proj) .. o.oid]
    if (not dirty or dirty[o.oid]) and not (pv and not W.past_preview(w, o, pv)) and not (w.gone_now and o.track and w.gone_now[o.track]) then
      local ok, err = pcall(W.one, w, o)
      if not ok then held_back_set(w.proj, o.oid); w.say_once("err" .. o.oid, "mirror sync skipped " .. o.oid .. ": " .. tostring(err)) end -- (a send that threw: counted. Round 1 review, 0.59.45)
    end
  end
end
-- ---- the quick look's side of mirror.watch (rt-look) ----
-- The undo and redo names: an undo or redo puts back any set of changes, the records in the project among them, so the next look is a full one.
-- -> both as one string, and whether there's something to redo.
local function undo_names(proj)
  local u = reaper.Undo_CanUndo2 and reaper.Undo_CanUndo2(proj) or ""
  local r = reaper.Undo_CanRedo2 and reaper.Undo_CanRedo2(proj) or ""
  return tostring(u) .. "\0" .. tostring(r), r ~= ""
end
-- A full look's check on the quick one: what a quick look would have read at this moment (oid -> hash), or nil when it couldn't have run.
local function look_quick_view(proj, user, media, local_mix, L, remembered, now)
  if not L then return nil end
  local qobjs = mirror.quick_scan(proj, user, media, local_mix, L, remembered, now)
  if not qobjs then return nil end
  local q = {}
  for _, o in ipairs(qobjs) do q[o.oid] = o.hash end
  return q
end
mirror.MISSED_SAY_SECS = 60
local missed_said = -math.huge
-- Anything the full look read differently from what the quick one would have: logged (the quick look's hints missed an edit; it goes out now).
local function look_missed(qraw, objs, by_oid)
  local missed, here = {}, {}
  for _, o in ipairs(objs) do
    here[o.oid] = true
    if qraw[o.oid] ~= o.hash then missed[#missed + 1] = o end
  end
  for oid in pairs(qraw) do if not here[oid] then missed[#missed + 1] = { oid = oid, kind = "deleted" } end end
  if #missed == 0 then return end
  mirror.look_stats.missed = mirror.look_stats.missed + #missed
  local now = reaper.time_precise()
  if now - missed_said < mirror.MISSED_SAY_SECS then return end
  missed_said = now
  local what = {}
  for i = 1, math.min(5, #missed) do
    local o = missed[i]
    local t = o.kind == "track" and o or by_oid[o.track or ""]
    what[#what + 1] = string.format("%s %s%s", o.kind or "?", o.oid, t and t.state and t.state.name and (" on " .. t.state.name) or "")
  end
  require("band").log(string.format("mirror: the full look found %d change(s) the quick looks hadn't (%s%s); they go out now as usual",
    #missed, table.concat(what, ", "), #missed > 5 and ", ..." or ""))
end
-- A chain W.one has nothing more to do for while it reads the same: loaded, its knobs agreed (an empty one has none), first knobs and presets
-- noted, no window open with its text noted, and not restless or modulated (W.one reads their knobs every look).
local function fx_settled(proj, rk, o)
  return (mirror.fxk_ok[rk] or o.state == "") and loaded(proj, rk) and mirror.fx_quiet[rk] ~= nil and mirror.fx_quiet_presets[rk] ~= nil
    and not mirror.fx_open_text[rk] and not mirror.knobs_count(o.state)
end
-- Which objects go through W.one in a quick look (w.dirty), and which changed since the last look (w.changed). An object is left out only when
-- it reads the same as at the last look, W.one left it with nothing to do then (w.clean), its record is as it was then (read for objects worked
-- out afresh this look; an unchanged track's are only recorded through remember, which reads that track afresh), and nothing waits on it: no
-- unsent, print, reopened or held-back flag, not moved, not a colour scheme change, and for a chain: loaded, its knobs agreed, not restless or
-- modulated (W.one reads their knobs every look), no window open with its text noted.
-- This project's objects with an unsent, print, reopened or held-back flag: { oid = true } (the flag tables hold a few keys, the project many objects)
local function flagged(pk)
  local out, n = {}, #pk
  for _, t in ipairs({ mirror.unsent, mirror.auto, mirror.reopened }) do
    for k in pairs(t) do if k:sub(1, n) == pk then out[k:sub(n + 1)] = true end end
  end
  for oid in pairs(mirror.held_back[pk] or {}) do out[oid] = true end
  return out
end
local function look_dirty(w, L, info, raw, remembered)
  local proj, pk = w.proj, tostring(w.proj)
  local flags, dirty, changed, Lraw, Lclean, fresh, moved = flagged(pk), {}, {}, L.raw, L.clean, info.fresh, w.moved_set
  local retrack = w.rescheme
  for _, o in ipairs(info.check) do
    local oid = o.oid
    local skip = Lraw[oid] == raw[oid]
    if not skip then changed[oid] = true
    else
      skip = Lclean[oid] ~= nil and not remembered[oid] and not flags[oid] and not moved[oid] and not (retrack and o.kind == "track")
      if skip and o.kind == "fx" then skip = fx_settled(proj, pk .. oid, o) end
      if skip and fresh[oid] then skip = ext(proj, oid) == Lclean[oid] end
    end
    if not skip then dirty[oid] = true end
  end
  w.dirty, w.changed, w.look = dirty, changed, L
  -- the prints' walks over tracks: only tracks with something changed or looked at, and those holding an ARA take last time
  local tracks, ara = {}, {}
  for oid in pairs(dirty) do
    local o = w.by_oid[oid]
    local t = o and (o.kind == "track" and o or w.by_oid[o.track or ""])
    if t and t.ptr and t.kind == "track" then tracks[t.ptr] = true; ara[t.ptr] = true end
  end
  for _, o in ipairs(w.objs) do
    if o.kind == "track" and (L.ara or {})[info.L.guid_of[o.ptr] or ""] then ara[o.ptr] = true end
  end
  w.print_tracks, w.ara_tracks = tracks, ara
end
-- Could takes become lanes on any of these tracks (nil: all of them): one of their items has more than one take. A quick look asks before
-- counting the band's changes waiting (a listing of every change of the room), which takes_to_lanes waits on.
function mirror.has_takes(tracks)
  if not tracks then return true end
  for tr in pairs(tracks) do
    for j = 0, reaper.CountTrackMediaItems(tr) - 1 do
      if reaper.CountTakes(reaper.GetTrackMediaItem(tr, j)) > 1 then return true end
    end
  end
  return false
end
-- W.prints' items in a quick look: nil (all of them) when who's here, any chain or routing changed, or the last look didn't get to them; else
-- -> a function saying whether an item needs looking at (changed or looked at, its track changed, a restless chain's, or not found quiet in
-- the last minute: what W.prints would have computed anew anyway).
function mirror.print_want(w, who_here, now)
  local L, dirty, changed = w.look, w.dirty, w.changed
  if not (dirty and L and L.prints_who == who_here) then return nil end
  for oid in pairs(changed) do local k = oid:sub(1, 1); if k == "F" or k == "R" then return nil end end
  -- (an item not found quiet, or one whose minute is up: all of them, as before)
  if L.prints_missing ~= false or now - (L.quiet_min or -math.huge) >= 60 then return nil end
  local by_oid, restless = w.by_oid, {}
  return function(o)
    if dirty[o.oid] or changed[o.track] then return true end
    local r = restless[o.track]
    if r == nil then
      local f = by_oid["F" .. tostring(o.track):sub(2)]
      r = f and mirror.knobs_count(f.state) or false
      restless[o.track] = r
    end
    return r
  end
end
-- W.gone's candidates in a quick look: what was here at the last look and isn't now, what was left gone then (a deletion that couldn't go yet,
-- held, an item on a track of your own), and anything recorded since.
local function look_gone_oids(w, L, remembered, info)
  local out, have, seen = {}, {}, w.seen
  local function add(oid) if not have[oid] and not seen[oid] then have[oid] = true; out[#out + 1] = oid end end
  for _, oid in ipairs(info.gone) do add(oid) end
  for oid in pairs(L.lingering or {}) do add(oid) end
  for oid in pairs(remembered) do add(oid) end
  table.sort(out)
  return out
end
-- The look done: what it saw, for the next quick look to build on. `N`: the scan's record; `full`: this was a full look.
local function look_commit(w, N, raw, L, now, full, undo, redo, all)
  if not N then return end
  local proj, pk = w.proj, tostring(w.proj)
  local flags, dirty, where, attn = flagged(pk), w.dirty, N.where, N.attn
  N.raw = raw
  -- (a quick look carries the last look's clean records over and changes only what went through W.one; a full one starts afresh)
  if dirty then N.clean = L.clean end
  local clean = N.clean
  local list = w.objs
  if dirty then -- (a quick look: what went through W.one, and anything flagged; the rest keep what they had)
    list = {}
    for oid in pairs(dirty) do list[#list + 1] = w.by_oid[oid] end
    for oid in pairs(flags) do if not dirty[oid] and w.by_oid[oid] then list[#list + 1] = w.by_oid[oid] end end
  end
  for _, o in ipairs(list) do
    local oid = o.oid
    -- (anything W.one will look at next time is read afresh first: W.one never works on a state carried over from an earlier look. One left out
    -- of W.one this time passed the same checks in look_dirty, so only a flag set since makes it busy)
    local busy = flags[oid]
    if not dirty or dirty[oid] then
      local c = w.clean[oid] and ext(proj, oid) or nil
      clean[oid] = c
      busy = busy or not c or o.kind == "fx" and not fx_settled(proj, pk .. oid, o)
    end
    if busy and where[oid] then attn[where[oid]] = true end
  end
  N.seen = w.seen
  N.lingering = {}
  for _, oid in ipairs(w.gone_seen or {}) do
    local rev, h = mirror.known(proj, oid)
    if rev and h ~= "" and not w.seen[oid] then N.lingering[oid] = true end
  end
  N.prints_who, N.quiet_min, N.prints_missing = w.prints_who, w.quiet_min, w.prints_missing
  if w.ara then
    N.ara = {}
    for tr in pairs(w.ara) do if N.guid_of[tr] then N.ara[N.guid_of[tr]] = true end end
  else N.ara = L and L.ara end
  N.undo, N.redo = undo, redo
  if full then N.full_at, N.all_at, N.full_took = now, now, reaper.time_precise() - now end -- (its whole time, the safety net's quick scan too)
  local s = mirror.look_stats
  if full then s.full = s.full + 1 else s.quick = s.quick + 1 end
  if full or all then s.all_chunks = s.all_chunks + 1 end
  mirror.looks[tostring(proj)] = N
  reaper.SetExtState(require("band").SECTION, "look stats", string.format("quick %d, full %d, every chunk read %d, missed %d", s.quick, s.full, s.all_chunks, s.missed), false)
end
-- Whether a call wrote to the project (rt-perfcut2: Live sync redraws after a look only when it sent, put back or wrote something). REAPER's
-- writers are wrapped for the call's length: a Set..., Delete..., Add..., Insert..., Move... and the like, or a GetSet... whose last argument
-- (its "set") is true. ExtState and P_EXT notes don't count: nothing on screen changes. -> whether any wrote, then fn's results. An error is
-- raised again once the writers are put back.
do
  local WRITERS = { "^Set", "^Delete", "^Add", "^Insert", "^Move", "^Reorder", "^Split", "^Apply", "^Main_On", "^Undo_Do", "^Undo_OnStateChange",
    "^TrackFX_Set", "^TrackFX_Delete", "^TrackFX_Add", "^TrackFX_Copy", "^TakeFX_Set", "^TakeFX_Delete", "^TakeFX_Add", "^TakeFX_Copy",
    "^MIDI_Set", "^MIDI_Insert", "^MIDI_Delete", "^MIDI_Sort", "^GetSet", "^CreateTrackSend", "^RemoveTrackSend", "^CreateNewMIDIItem",
    "^Envelope_Sort", "^UpdateItemInProject" }
  local QUIET = { SetExtState = true, DeleteExtState = true, SetProjExtState = true }
  local names_of = setmetatable({}, { __mode = "k" }) -- (REAPER's writers by name, per reaper table: the tests swap theirs)
  function mirror.counting_writes(fn, ...)
    local R = reaper
    local names = names_of[R]
    if not names then
      names = {}
      for k, v in pairs(R) do
        if type(k) == "string" and type(v) == "function" and not QUIET[k] then
          for _, p in ipairs(WRITERS) do if k:find(p) then names[#names + 1] = k; break end end
        end
      end
      names_of[R] = names
    end
    local saved, wrote = {}, false
    for _, k in ipairs(names) do
      local f, w = R[k], nil
      if k:sub(1, 6) == "GetSet" then
        w = function(...)
          local n = select("#", ...)
          if n > 0 and select(n, ...) == true and not tostring((select(2, ...))):find("^P_EXT:") then wrote = true end
          return f(...)
        end
      else w = function(...) wrote = true; return f(...) end end
      saved[k], R[k] = { f, w }, w
    end
    local r = table.pack(pcall(fn, ...))
    for k, s in pairs(saved) do if R[k] == s[2] then R[k] = s[1] end end -- (unless the call swapped one itself)
    if not r[1] then error(r[2], 0) end
    return wrote, table.unpack(r, 2, r.n)
  end
end
-- Was there an edit of this person's behind what this look sends? Auto-claims come only from one (W.send's opts.sent). Yes when Live sync's count
-- moved by them (`edited_at`: its own writes left out) in the last EDIT_SECS, past the value its first look saw (Live sync's first tick takes
-- the project's count as a change), or when a new undo point on top since the last look isn't StudioSync's own syncing (a web page's edit is
-- made inside Live sync's tick, so it isn't in that count). No `edited_at` (a caller that doesn't keep it): yes, as before. A fresh REAPER on
-- LinuxBox2 read XT Rec A's lane names its own way at open; that went out 21 s later and auto-claimed the track with nobody editing (rt-r1).
-- shortcut: one answer for the whole look, so a read-back sent in the EDIT_SECS after a real edit elsewhere still claims; per object would need
-- REAPER to say what an edit touched. rt-fix6a
mirror.EDIT_SECS = 30
mirror.edit_seen = mirror.edit_seen or {} -- tostring(proj) -> { base = the first look's edited_at, top = the undo point on top at the last look }
function mirror.user_point(top) -- an undo point that's someone's edit (a web page's or the phone's too), not StudioSync syncing or recolouring
  return type(top) == "string" and top ~= "" and not top:find("^StudioSync: ") and not top:find("^BandSync") and not require("compat").OWN[top]
end
-- The undo point on top, and a key that tells it from an earlier point of the same name by its place in REAPER's undo history and when it
-- was made (REAPER 7.79+; the name alone before). By name alone two deletions in a row ("Remove tracks", twice) were one point, and a delete-all
-- right after another deletion was put back with no ask and nothing sent (rt-live bug 1, sync2c c1.4b). -> top (the name or nil), key
function mirror.undo_top(proj)
  local top = reaper.Undo_CanUndo2 and reaper.Undo_CanUndo2(proj) or nil
  if top == nil or not (reaper.Undo_GetCurEntry and reaper.Undo_GetEntryTime) then return top, top end
  local i = reaper.Undo_GetCurEntry(proj) or -1
  return top, top .. "\0" .. tostring(i) .. "@" .. tostring(reaper.Undo_GetEntryTime(proj, i))
end
-- top: the undo point's name on top; key: mirror.undo_top's (the name when not given).
function mirror.user_edited(pk, edited_at, now, top, key)
  key = key or top
  local s = mirror.edit_seen[pk]
  if not s then s = { base = edited_at or false }; mirror.edit_seen[pk] = s end
  local last_top = s.top -- (nil only before the first look; nothing to undo is "")
  s.top = key or ""
  if edited_at == nil then return true end
  if edited_at ~= s.base and now - edited_at <= mirror.EDIT_SECS then return true end
  return last_top ~= nil and (key or "") ~= last_top and mirror.user_point(top)
end
-- One pass: what changed here goes out if this person may change it, else the band's version is put back.
-- opts: local_mix, can (sync.authority's), mode (room mode); ask(name, pos), sent(o, name, ev): Claims mode's asks and auto-claims (lib/claimask.lua);
-- edited_at: when this person last edited (Live sync's count), for which looks may auto-claim (mirror.user_edited).
-- Returns sent, put back.
function mirror.watch(proj, cfg, song, room, opts)
  local band, sync = require("band"), require("sync")
  if reaper.JS_Mouse_GetState and reaper.JS_Mouse_GetState(1) & 1 == 1 then return 0, 0 end -- mid-drag: wait for the drop
  local pk, now = tostring(proj), reaper.time_precise()
  -- (a new opening: nothing from before it is this person's edit, and the last look's record is another project's. A file opened again in
  -- the tab kept the old project's edit count as "you edited", and W.gone took what the file lacked for a deletion. rt-guard)
  local opened_now = mirror.on_open(proj)
  if opened_now then
    mirror.edit_seen[pk], mirror.looks[pk], mirror.order_seen[pk], mirror.seen_here[pk] = nil, nil, nil, nil -- (order_seen: W.order's first look. rt-sync2c)
    mirror.tree_seen[pk] = nil
    for k in pairs(mirror.gone_why) do if k:sub(1, #pk) == pk then mirror.gone_why[k] = nil end end
  end
  mirror.hold_colours()
  local room_dir = sync.room_dir(cfg, song, room)
  local media = room_dir .. "/media"
  -- (a quick look when it can build on the last one: opts.quick (Live sync's looks), not an undo or redo, and a full one each QUICK_FULL_SECS,
  -- which also says if the quick one would have missed anything. See "Quick looks" by mirror.quick_scan. rt-look)
  mirror.settle_due = nil
  local L = mirror.looks[pk]
  local remembered = mirror.remembered[pk] or {}
  mirror.remembered[pk] = {}
  local undo, redo = undo_names(proj)
  local due = not (opts.quick and L) or now - L.full_at >= mirror.full_every(L.full_took) or (undo ~= L.undo and (redo or L.redo))
  local objs, by_oid, info, rec
  if not due then objs, by_oid, info = mirror.quick_scan(proj, cfg.user, media, opts.local_mix, L, remembered, now) end
  if not info then
    local qraw = due and opts.quick and look_quick_view(proj, cfg.user, media, opts.local_mix, L, remembered, now)
    rec = new_look(L, nil, now)
    objs, by_oid = mirror.scan(proj, cfg.user, media, opts.local_mix, rec)
    if qraw then look_missed(qraw, objs, by_oid) end
  end
  -- (changes of yours REAPER stopped before sending: back in the project first, so this look sends them. Crash-safe sessions, rt)
  if mirror.restore_unsent(proj, by_oid, media, opts.local_mix) > 0 then
    info, rec = nil, new_look(L, nil, now)
    objs, by_oid = mirror.scan(proj, cfg.user, media, opts.local_mix, rec)
  end
  local me = cfg.user
  mirror.unsettled = false
  local suggest = require("suggest")
  local w = { band = band, sync = sync, proj = proj, cfg = cfg, song = song, room = room, opts = opts, me = me, room_dir = room_dir, media = media,
    objs = objs, by_oid = by_oid, sent = 0, back = 0, suggest = suggest, kept_back = {}, holds = mirror.holds[tostring(proj)] or {}, credit = {},
    back_tracks = {}, held_tracks = {}, clean = {}, unasked = {}, remembered = remembered }
  local top, top_key = mirror.undo_top(proj)
  local es = mirror.edit_seen[pk]
  -- (a new undo point of someone's on top since the last look: what a project emptied of tracks needs before its deletions go. W.gone, rt-guard)
  w.new_point = es ~= nil and es.top ~= nil and (top_key or "") ~= es.top and mirror.user_point(top)
  w.edited = mirror.user_edited(pk, opts.edited_at, now, top, top_key) -- (auto-claims: rt-fix6a)
  w.opened_now = opened_now
  w.pending = function() -- (how many of the band's changes wait here: once a look)
    if w.n_pending == nil then w.n_pending = sync.pending_events(proj, cfg, song, room) end
    return w.n_pending
  end
  -- (whose claims these are: opts' (sync.authority's who, Live sync passes them), else the last authority call's. One for another room in
  -- between judged this room by that room's claims. Round 1 review, 0.59.45)
  w.is_claimed, w.owner_of = opts.is_claimed or sync.is_claimed, opts.owner_of or sync.owner_of
  w.others_claims = function(oids, names) return W.others_claims(w, oids, names) end
  w.put_back = function(...) return W.put_back(w, ...) end
  -- (what a look puts back is one undo point, StudioSync's, opened before its first change (not for one that waits: an empty point) and closed
  -- after W.gone: with none, a Keep's put-back of a deleted track went into the person's next point, REAPER's "Remove tracks" stayed on top,
  -- and Ctrl+Z after their next edit deleted what the claimer kept. A "StudioSync" point on top is StudioSync's Undo of their own last change
  -- (undo.native), as heals' are (round 5). REAPER recheck, 0.59.49.79, rt-edits round 6)
  w.back_point = function(ev)
    if not w.back_open and not (ev and mirror.will_wait(proj, ev, true)) then reaper.Undo_BeginBlock2(proj); w.back_open = true end
  end
  w.propose = function(...) return W.propose(w, ...) end
  w.bus_note = function(...) return W.bus_note(w, ...) end
  if W.keep_held(w) then return 0, 0 end
  if next(w.kept_back) then
    info, rec = nil, new_look(L, nil, now)
    w.objs, w.by_oid = mirror.scan(proj, me, media, opts.local_mix, rec)
  end
  objs, by_oid = w.objs, w.by_oid
  W.credit(w)
  W.order(w)
  -- (something that came back without its id in a session that has been looking at this project all along isn't a file opened without its
  -- last save: it's REAPER's own Undo bringing back what this person deleted (the track returns as its undo point had it, before StudioSync
  -- wrote its id on it). Taken for a reopen, the track was deleted again as "the band deleted it since", with "this project was opened without
  -- its last save", and Ctrl+Z after a track delete brought it back nowhere (P1-6, rt-r2). Not marked, it's this person's change like any:
  -- built on the deletion, it goes back to everyone, or is put back if it isn't theirs to bring back. Only a project's first look keeps the
  -- marks. rt-converge)
  do
    local now_back = mirror.restored_now
    mirror.restored_now = {}
    if not w.first_here then for _, k in ipairs(now_back) do if k:sub(1, #pk) == pk then mirror.reopened[k] = nil end end end
  end
  local raw = {} -- (each object's hash as read, before W.one re-anchors any: what the next look compares with)
  local was_here = mirror.seen_here[pk] or {}
  mirror.seen_here[pk] = was_here
  for _, o in ipairs(objs) do raw[o.oid] = o.hash; was_here[o.oid] = true end
  local first_here = w.first_here
  local playing = reaper.GetPlayStateEx(proj) & 1 == 1
  local function mine(id) return sync.is_mine(id, me) end -- (event ids start with their author's name, then the date: "James" isn't "James-Laptop". 0.58.82)
  local function allowed(o, name, pos)
    if opts.can(me, name, pos) then return true end
    return sync.maker_may(o.kind == "track" and o.oid or o.track, me, name, pos, opts.mode, o.kind == "item" and o.oid or nil, w.is_claimed)
  end
  local function say_once(key, text)
    if not mirror.said[key] then mirror.said[key] = true; band.log(text) end
  end
  w.playing, w.mine, w.allowed, w.say_once = playing, mine, allowed, say_once
  -- (the studio's order list is written after this look's sends, and only when a move went out: w.order_out, below. Written here, before any
  -- was judged, it went out for a move that was then held for an ask and put back half a minute later: the list said an order no change had
  -- made, and the order heal moved everyone's tracks to it. rt-converge)
  local seen = {}
  mirror.index_for(proj) -- (put-backs find items through the index, not a walk through every item each: 0.59.14, review)
  -- a burst (hundreds of items moved at once) goes out a quarter second a pass, the rest on the next passes, which
  -- Live sync runs straight after: writing all 320 at once held REAPER up for 4.7 s (laptop, 0.34.5). What waits is
  -- marked unsent, so the band's changes to it wait too. `mirror.more`: there's more to send.
  local t_send = reaper.time_precise()
  -- (one look, one act: every change it sends carries the same `act`, so one Undo takes back all of it, whatever tracks and kinds it touched (a
  -- region copied with its items on several tracks and their envelope points was three presses). A burst spread over passes keeps the first
  -- pass's act. rt-edits)
  -- (and the id a tempo map or marker change took just before this look, when there is one: mirror.act_for)
  local la = mirror.look_act[pk]
  mirror.look_act[pk] = nil
  -- (and the act of the last look that sent anything, while you haven't edited since that look: what this look finds was made before it, so
  -- it's the rest of that act. A script's edit to unselected items on two tracks is found one track now and the other up to 10 s later
  -- (the quick look's hints), and a plug-in chain goes once it has held still: each was a second Undo step. `opts.edited_at`: when you last
  -- edited, by Live sync's count (its own writes left out); without it, as before. Not past ACT_KEEP since that look. rt-edits)
  local kept = mirror.last_act[pk]
  kept = kept and opts.edited_at and opts.edited_at <= kept.at and now - kept.at <= mirror.act_keep(mirror.looks[pk]) and kept.act or nil
  w.act = mirror.more_act[pk] or (la and math.abs(now - la.at) <= mirror.ACT_SECS and la.act) or kept or new_act(me, now)
  mirror.more = false
  -- (whether track colours count here, per project: see below. "band2": 0.38 looks once more, as 0.36/0.37 kept each
  -- machine's own colour where it should have taken the band's: Bass I differed PC/laptop for good, 2026-11-01)
  local scheme = mirror.own_colours() and "own" or "band2"
  -- (or SWS's rules may just have recoloured it: it's only switched off once a band song is in front, so a project opened or
  -- brought forward with it on came in recoloured, and that went out as this person's change: laptop's Bass tracks, every reopen, 0.57.7)
  local sws_ran = reaper.time_precise() - (tonumber(reaper.GetExtState(require("band").SECTION, "sws colours ran")) or -math.huge) < 5
  local rescheme = first_here or sws_ran or select(2, reaper.GetProjExtState(proj, mirror.CSEC, "colours")) ~= scheme
  w.seen, w.t_send, w.scheme, w.rescheme = seen, t_send, scheme, rescheme
  local ok_look, err_look = pcall(function()
    if info then look_dirty(w, L, info, raw, remembered) end
    W.each(w)
    W.prints(w)
    if info then w.gone_oids = look_gone_oids(w, L, remembered, info) end
    W.gone(w)
    -- (the studio's order list, whenever a move of yours went out: it was written only when every moved track was yours outright, so a move of
    -- a bandmate's auto-claimed track, which goes out and merges (W.one's soft path), reached everyone here but never the list. Anyone who
    -- opened the song later went to the old list, and the order heal then pulled everyone else back to it: the move undone for all, minutes
    -- later. The soak's late joiner, "track order differs". As it stands after this look's sends and put-backs. rt-converge)
    if w.order_out then mirror.publish_order(proj, room_dir, me) end
    -- (a track put back takes its settings again once its items are back, and is remembered as it reads then, as mirror.revert's finish does:
    -- REAPER names a lane only once an item is in it, so a kept track read as changed at the next full look, which put it back a second time,
    -- with a cooldown line nobody's edit caused. REAPER recheck, 0.59.49.80, round 7. After a burst's last pass.)
    local tb = mirror.tracks_back[pk]
    if tb and not mirror.more then
      mirror.tracks_back[pk] = nil
      for oid, ev in pairs(tb) do
        local tr = mirror.find(proj, "track", oid)
        local rev, h, evid, ord = mirror.known(proj, oid)
        if tr and evid == ev.id and (h or "") ~= "" then
          mirror.set_track_state(proj, tr, ev.state, opts.local_mix)
          remember(proj, oid, rev, mirror.track_hash(mirror.track_state(proj, tr, opts.local_mix), opts.local_mix), evid, ord)
        end
      end
    end
  end)
  if w.back_open then reaper.Undo_EndBlock2(proj, "StudioSync: put back what wasn't sent", -1); w.back_open = nil end
  if not ok_look then error(err_look, 0) end
  mirror.index_for(nil)
  -- (tracks W.gone put back go to the studio's order once keep_order can run: the tab in front, stopped, nothing of the band's waiting. rt-guard)
  if mirror.order_owed[pk] and not mirror.more and reaper.EnumProjects(-1) == proj and reaper.GetPlayStateEx(proj) == 0
      and sync.pending_events(proj, cfg, song, room) == 0 then
    mirror.order_owed[pk] = nil
    local okk, errk = pcall(mirror.keep_order, proj, cfg, song, room)
    if not okk then band.log("track order: " .. tostring(errk)) end
  end
  if not mirror.more then mirror.sweep_unsent(proj, seen) end
  mirror.more_act[pk] = mirror.more and w.act or nil
  if w.sent > 0 then mirror.last_act[pk] = { act = w.act, at = now } end
  mirror.save_ids(proj)
  mirror.stash_unsent(proj, by_oid) -- (what's still not out, kept beside the project: crash-safe sessions, rt)
  if rescheme and not mirror.more then reaper.SetProjExtState(proj, mirror.CSEC, "colours", scheme) end
  mirror.summary(proj, cfg, room_dir, objs, media)
  suggest.flush()
  W.remember_holds(w)
  look_commit(w, info and info.L or rec, raw, L, now, info == nil, undo, redo, info and info.all)
  mirror.look_cc[pk] = reaper.GetProjectStateChangeCount(proj) -- (after this look's own writes)
  return w.sent, w.back
end
end

return look
