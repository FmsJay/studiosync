-- @description StudioSync: join a published song, or refresh this project from the latest publish
-- Builds a local project with the host's sample rate, tempo map, markers and stems, so you record
-- on the same timeline with no latency. Re-run any time to pick up a new publish.
local dir = debug.getinfo(1, "S").source:match("^@?(.*)[/\\]")
package.path = dir .. "/lib/?.lua;" .. package.path
local band = require("band")
-- Asked from a web page (lib/webhome.lua open: perhaps a phone, with nobody at this screen): its boxes would block REAPER here, so what it would say goes
-- to the log and to the page instead (ExtState "open said", read by webhome.open). rt-p5
if reaper.GetExtState(band.SECTION, "open quiet") == "1" then
  band.msg = function(text)
    band.log("opening a project for a web page: " .. tostring(text))
    reaper.SetExtState(band.SECTION, "open said", tostring(text), false)
  end
end
if require("fromfolder").handoff(debug.getinfo(1, "S").source) then return end -- (an old copy's button or key: the copy this computer runs from now. 0.59.24)

local cfg = band.settings()
if not cfg then return end
local b = band.binding(0)
if reaper.GetExtState(band.SECTION, "open project") ~= "" then b = nil end -- (the panel's Projects page: that one, in a tab of its own)
if b and b.role == "host" then
  return band.msg("This is the host project for '" .. b.song .. "'. Open it in a new project tab instead.")
end

-- The tab in front can take the song: empty, untitled, and nothing in it changed. Changed (a cursor move, a script's note), REAPER first asked
-- "Save unsaved project before closing?" and the song waited behind it (laptop and Linux VM tests, 0.58.75): a tab of its own then.
local function reusable()
  local p, fn = reaper.EnumProjects(-1)
  return fn == "" and reaper.CountTracks(p) == 0 and reaper.IsProjectDirty(p) == 0
end
local function open_song(song, room) -- room: for a new tab (nil when refreshing a bound one)
  require("songsync").want(cfg, song) -- (only its listing may be here yet: from now on it comes in full)
  local s = band.read_json(band.session_path(cfg, song))
  if not s then return band.msg("Couldn't read '" .. song .. "' yet: it may still be arriving. Try again in a minute.") end -- (no file names: Round 1 review, 0.59.45)
  band.check_version(s.bandsync, "'" .. song .. "'")

  if not b then
    room = (room and room ~= "") and room or "main"
    local rooms = require("rooms")
    local m = rooms.meta(cfg, song, room)
    if m and m.parent then -- a side room is a copy of the room it came from: made from your tab of that room
      local from = rooms.tab(song, m.parent)
      if not from then return band.msg("'" .. room .. "' is a side room of '" .. m.parent .. "'. Open '" .. m.parent .. "' first, then go there from Rooms in the StudioSync panel.") end
      local p, why = rooms.open(from, cfg, band.binding(from), room)
      if not p then return band.msg(why) end
      band.start_live(dir) -- (the tab in front: the room's)
      return band.log("opened the side room '" .. room .. "' in its own tab, Live sync started")
    end
    for i = 0, math.huge do -- already open here? two tabs of one song share its file and its status (2026-10-28)
      local p = reaper.EnumProjects(i)
      if not p then break end
      local ob = band.binding(p)
      if ob and ob.song == song and ob.room == room and band.same_studio(ob.root, cfg.root) and ob.role ~= "solo" and not require("rooms").is_copy(p, cfg, ob) then -- (a backup left open isn't the song)
        reaper.SelectProjectInstance(p)
        return band.msg("'" .. song .. "' (room " .. room .. ") is already open in another tab: switched to it.")
      end
    end
    -- been here before: back into your own project. (It made another from nothing each time, "Sunset Drive - Laptop.rpp" beside
    -- the host's own, and took every change in again: laptop, 0.42.4.)
    -- (each studio's songs in a folder of their own, and the file remembered per studio: a song of the same name in two studios shared
    -- both. Review, 0.58.87. The old folder and key still count, for songs opened before; a file of another studio's is closed again below)
    local sid = band.clean(tostring(band.info(cfg.root).id or ""))
    local here = band.home() .. "/" .. song .. "/"
    local scoped = sid ~= "" and (band.home() .. "/" .. sid .. "/" .. song .. "/") or here
    local own, as_guest = here .. song .. ".rpp", here .. song .. " - " .. cfg.user .. ".rpp"
    local s_own, s_guest = scoped .. song .. ".rpp", scoped .. song .. " - " .. cfg.user .. ".rpp"
    local remembered = band.project_file(cfg.root, song)
    local files = { remembered, s.host == cfg.user and s_own or s_guest, s.host == cfg.user and s_guest or s_own,
      s.host == cfg.user and own or as_guest, s.host == cfg.user and as_guest or own }
    if reaper.JS_File_Stat then -- (the one last worked on: with two files for a song it opened one 2 hours older, and sent its old comps: laptop, 0.42.9)
      local stamp = {}
      for _, f in ipairs(files) do
        local status, _, _, modified = reaper.JS_File_Stat(f)
        stamp[f] = status == 0 and tostring(modified) or ""
      end
      table.sort(files, function(a, z) return stamp[a] > stamp[z] end)
    end
    for _, f in ipairs(files) do
      if room == "main" and f ~= "" and reaper.file_exists(f) then
        if not reusable() then reaper.Main_OnCommand(40859, 0) end
        require("startup").open_quietly(function() reaper.Main_openProject(f) end)
        local ob = band.binding(reaper.EnumProjects(-1))
        if ob and ob.song == song and band.same_studio(ob.root, cfg.root) then
          require("sync").preload(reaper.EnumProjects(-1), cfg, song, room)
          band.start_live(dir)
          return band.log(string.format("opened your project for '%s'", song))
        end
        reaper.Main_OnCommand(40860, 0) -- File: Close current project tab
        -- (and on to the next: it stopped at the first that wasn't this song's, and a new project was saved over your own file. Review, 0.58.98)
      end
    end
    if not reusable() then reaper.Main_OnCommand(40859, 0) end -- File: New project tab
    b = { role = s.host == cfg.user and "host" or "guest", song = song, room = room, root = cfg.root }
  end

  local proj, projfile = reaper.EnumProjects(-1)
  -- First open: saved into a local (not synced) folder; recordings are copied to the room's media folder as they go out
  local first_open = projfile == ""
  if first_open then -- (in the studio's own folder: review, 0.58.87)
    local sid = band.clean(tostring(band.info(cfg.root).id or ""))
    local local_dir = band.home() .. "/" .. (sid ~= "" and (sid .. "/") or "") .. song
    reaper.RecursiveCreateDirectory(local_dir, 0)
    local file = band.free_rpp(local_dir .. "/" .. song .. " - " .. cfg.user) -- (never over a file that's there)
    reaper.Main_SaveProjectEx(proj, file, 8) -- &8: becomes this project's file
    band.set_project_file(cfg.root, song, file)
  end

  reaper.Undo_BeginBlock2(proj)
  reaper.PreventUIRefresh(1)
  reaper.GetSetProjectInfo(proj, "PROJECT_SRATE", s.srate, true)
  reaper.GetSetProjectInfo(proj, "PROJECT_SRATE_USE", 1, true)
  -- record 24-bit: WAV unless this computer chose FLAC (lib/streams.lua record_want; it set FLAC here, and Live sync's keep_format then changed
  -- it again. James, 2026-11-23: WAV for every computer and studio. rt-setup)
  if first_open then reaper.GetSetProjectInfo_String(proj, "RECORD_FORMAT", require("streams").record_want(), true) end
  band.apply_tempo(proj, s.tempo)
  -- (markers and regions arrive as objects of their own through Live sync's catch-up: lib/marks.lua, rt-sync3a)
  -- the band's timeline, not a local edit: Live sync mustn't send it back (lib/sync.lua timeline_sig)
  reaper.SetProjExtState(proj, band.SECTION, "timeline", band.json_encode({ band.capture_tempo(proj), {} }))
  b.version = s.version
  band.bind(proj, b) -- (no takes folder made: nothing uses one since the take-based sync went. Round 3 review, 0.59.48)
  reaper.PreventUIRefresh(-1)
  reaper.TrackList_AdjustWindows(false)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock2(proj, "StudioSync: open " .. song .. " v" .. s.version, -1)

  if first_open then reaper.Main_SaveProject(proj, false) end

  -- no dialog to click through: the band's tracks are already here under their own names, so there's nothing to set up;
  -- Live sync starts by itself (2026-10-29: the old box asked people to name tracks that were already there)
  local beat = tonumber(reaper.GetExtState(band.SECTION, "live " .. tostring(proj)))
  local running = beat and reaper.time_precise() - beat < 5
  if not running then band.start_live(dir) end
  band.log(string.format("opened '%s' (hosted by %s)%s: the studio's tracks and items arrive over the next moments",
    song, s.host, running and "" or ", Live sync started"))
end

do
  local want = reaper.GetExtState(band.SECTION, "open project")
  if want ~= "" then
    reaper.DeleteExtState(band.SECTION, "open project", false)
    local song, room = want:match("^(.-)|(.*)$")
    b = nil
    return open_song(song or want, room)
  end
end
if b then return open_song(b.song) end
if #band.songs(cfg) == 0 then -- (the first thing a new bandmate sees: say what has to happen, not just that nothing's here)
  return band.msg("Nothing from the others has arrived in your shared folder yet (" .. cfg.root .. ").\n\n" ..
    "Ask the host to open REAPER: their StudioSync panel shows a \"Let you in\" button for your computer. The studio's " ..
    "projects appear here once the folder syncs. Syncthing has to be running for that: the studio's card on the panel's Your studios page " ..
    "says whether you're connected, with a Start Syncthing button when it isn't running.") -- (Health needs a project open: Round 1 review, 0.59.45)
end
-- straight into the main room: side rooms are made and visited from the panel's Rooms page
require("chooser").open(cfg, { title = "Open a studio project", action = "Open" },
  function(song, room) if song then open_song(song, room) end end)
