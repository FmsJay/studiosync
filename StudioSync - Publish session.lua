-- @description StudioSync: publish this project to the shared folder (you become the song's host)
-- Every song is a mirror session (docs/mirror-design.md): everyone in the room holds the same project, and Live sync
-- carries every track and item.
local dir = debug.getinfo(1, "S").source:match("^@?(.*)[/\\]")
package.path = dir .. "/lib/?.lua;" .. package.path
local band = require("band")
if require("fromfolder").handoff(debug.getinfo(1, "S").source) then return end -- (an old copy's button or key: the copy this computer runs from now. 0.59.24)

local cfg = band.settings()
if not cfg then return end
local proj, projfile = reaper.EnumProjects(-1)
local b = band.binding(proj) or {}

-- a new song must be prepared first (takes into lanes, FLAC, unique track names...): much harder to tidy once the
-- band has it, so there is no "publish as it is"
if not b.song and reaper.GetExtState(band.SECTION, "prepared " .. tostring(proj)) == "" then
  -- nothing goes to the group that hasn't been through the checklist (James, 2026-11-03): Health > Prepare this project in StudioSync's
  -- window (the old Prepare session script went with WP11); once it's done, or has nothing to do, Share goes on
  band.log("Share: prepare this project first (Health > Prepare this project), then share it again")
  require("webenv").open(cfg, "health", "prepare")
  return
end
reaper.DeleteExtState(band.SECTION, "prepared " .. tostring(proj), false)
if not b.song then -- (only a setting, nothing recorded changes: done here, without a question)
  reaper.GetSetProjectInfo_String(proj, "RECORD_FORMAT", require("streams").record_want(), true) -- (24-bit WAV, or FLAC where this computer chose it. rt-setup)
  reaper.GetSetProjectInfo(proj, "PROJECT_SRATE", band.srate(proj), true)
  reaper.GetSetProjectInfo(proj, "PROJECT_SRATE_USE", 1, true)
end

local projname = reaper.GetProjectName(proj)
local suggested = b.song or band.clean(projname:gsub("%.[Rr][Pp][Pp]$", ""))
local old_for = function(song) return band.read_json(band.session_path(cfg, song)) end
local ok, name = true, reaper.GetExtState(band.SECTION, "publish as") -- (set by tests/cross/cross_test.lua, which publishes without the name box)
if name == "" then ok, name = reaper.GetUserInputs("StudioSync: share this project", 1, "Project name,extrawidth=150", suggested) end
if not ok then return end
local why = ok and band.name_problem(name) -- (a name in another alphabet read only "Give the project a name". Round 1 review, 0.59.45)
if why then return band.msg(why) end
local song = band.clean(name)
if song == "" then return band.msg("Give the project a name.") end
-- (one that differs from an existing song only by case is that song: on Linux "demo" beside "Demo" made a second folder, which Syncthing
-- on Windows and Mac refuses as a case conflict. Review, 0.59.18)
for _, s in ipairs(band.songs(cfg)) do
  if s ~= song and s:lower() == song:lower() then song = s; break end
end
require("songsync").want(cfg, song) -- (yours: it syncs here in full, whatever this computer downloads of others)
local old = old_for(song)
if old and old.host ~= cfg.user and b.song ~= song then
  return band.msg("There's already a studio project called '" .. song .. "' (hosted by " .. tostring(old.host) .. ").\n\n" ..
    "Pick another name, or join theirs with 'StudioSync - Open session'.")
end
if old and b.song ~= song and reaper.MB("You already published a project called '" .. song .. "' from another project.\n\n" ..
    "Publish this project under that name instead (everyone then follows this one)?", "StudioSync", 4) ~= 6 then
  return
end
-- an untitled project takes the song's name and is saved first; either way a copy as it was before StudioSync is kept
local pdir
if projfile == "" then
  -- (in the studio's own folder, as Open session keeps them, and never over a file that's there: a song of the same name in another studio
  -- was overwritten. Review, 0.58.98)
  local sid = band.clean(tostring(band.info(cfg.root).id or ""))
  pdir = band.home() .. "/" .. (sid ~= "" and (sid .. "/") or "") .. song
  reaper.RecursiveCreateDirectory(pdir, 0)
  reaper.Main_SaveProjectEx(proj, band.free_rpp(pdir .. "/" .. song), 8) -- &8: becomes this project's file
else
  pdir = projfile:match("^(.*)[/\\]")
end
if not b.song then
  local before = pdir .. "/" .. song .. " (before StudioSync).rpp"
  band.save_copy(proj, before) -- a copy; History offers it back
  reaper.SetProjExtState(proj, band.SECTION, "before_bandsync", pdir .. "/" .. song .. " (before StudioSync).rpp")
end
band.set_project_file(cfg.root, song, (select(2, reaper.EnumProjects(-1)):gsub("\\", "/")))
reaper.RecursiveCreateDirectory(band.song_dir(cfg, song) .. "/rooms/main/media", 0)
-- A new project starts with anyone editing (James, 0.58.47: a collaborator's first edit was refused under "Driver + claims", the biggest
-- first-day wall). The driver can tighten it under Who controls; an existing project keeps what it has.
if not reaper.file_exists(band.song_dir(cfg, song) .. "/rooms/main/mode.json") then require("sync").set_mode(cfg, song, "main", "open", cfg.user) end
local version = (old and old.version or 0) + 1
band.write_json(band.session_path(cfg, song), {
  format = band.FORMAT, bandsync = band.VERSION, song = song, host = cfg.user, version = version, sync = "mirror",
  published = os.date("!%Y-%m-%dT%H:%M:%SZ"), srate = band.srate(proj),
  tempo = band.capture_tempo(proj), markers = band.capture_markers(proj),
})
-- (the member who added the song is its home, in their own signed hub file: lib/hub.lua note_added. James, 2026-11-21)
if not old or old.host == cfg.user then pcall(require("hub").note_added, cfg, song) end
band.bind(proj, { role = "host", song = song, room = "main", version = version, root = cfg.root })
reaper.SetProjExtState(proj, band.SECTION, "timeline", band.json_encode({ band.capture_tempo(proj), band.capture_markers(proj) }))
reaper.Main_SaveProject(proj, false)
local beat = tonumber(reaper.GetExtState(band.SECTION, "live " .. tostring(proj)))
if not (beat and reaper.time_precise() - beat < 5) then band.start_live(dir) end
return band.log(string.format("published '%s': Live sync is sending the project to the studio (collaborators: it's on their Projects page)", song))
