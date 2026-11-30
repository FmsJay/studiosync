-- Setting a project up for the band: what's in place, what's missing, and the fixes that need no human
-- (a loopback cable, a sign-in or a share can't be clicked from a script). The panel's Set up list and its
-- "Set up everything I can" button are a view over this. (SonoBus and the NINJAM server went with WP11, docs/rt/rt-wp11.md.)
local band = require("band")
local services = require("services")
local setup = {}




local function has_subdir(path, name)
  for _, d in ipairs(band.subdirs(path)) do if d == name then return true end end
  return false
end

-- What's in place. Slow-ish (tasklist): call every few seconds, not every frame.
function setup.check(cfg, b, proj)
  local st = {}
  st.audio = reaper.Audio_IsRunning() == 1 -- a closed device (driver missing, interface unplugged) makes Live and recording silently do nothing
  local syncthing = has_subdir(cfg.root, ".stfolder") -- a cloud-drive root needs nothing
  st.folder = not syncthing or services.running("syncthing")
  if syncthing and st.folder then st.peers, st.devices = services.syncthing_peers() end
  st.connected = not syncthing or (st.peers or 0) > 0
  local beat = tonumber(reaper.GetExtState(band.SECTION, "live " .. tostring(proj)))
  st.sync = beat ~= nil and reaper.time_precise() - beat < 5
  return st
end

-- Every fix that needs no human. start_sync starts Live sync (an action, so the panel passes how to run it).
-- Returns what it did, as short notes.
function setup.all(cfg, b, proj, st, start_sync)
  local notes = {}
  if not st.folder then
    local ok, why = services.ensure_syncthing()
    notes[#notes + 1] = ok and "Syncthing started" or ("Syncthing: " .. why)
  end
  if not st.sync and not require("rooms").is_copy(proj, cfg, b) then -- (a backup's edits would go out to everyone: lib/rooms.lua)
    reaper.DeleteExtState(band.SECTION, "stop " .. tostring(proj), false)
    start_sync()
    notes[#notes + 1] = "Live sync started"
  end
  return notes
end

return setup
