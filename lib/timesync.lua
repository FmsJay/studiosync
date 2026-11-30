-- Time-sync: ReaNINJAM's connect for Real time mode's "timesync" way (lib/rtmode.lua) and the radial menu's or a script's "timesync"
-- (lib/paneldo.lua). Moved out of the panel's Play/Jam page (lib/page_play.lua) when the panel went (WP11, docs/rt/rt-wp11.md). The caller
-- hands over what it shares (M.init: proj(), cfg(), b(), same_room_on, set_same_room), asked for at every call. GPL-3.0-or-later.
local band = require("band")
local live, services = require("live"), require("services")
local M = {}
local E
local same_room_on, set_same_room
function M.init(env)
  E = env
  same_room_on, set_same_room = env.same_room_on, env.set_same_room
end

local live_server = nil

-- Connect: ReaNINJAM on the master track, set up for `mode`, the studio's server (this computer runs one if nobody does). -> true, or nil + why.
-- (the address and mode held here are one song's: another song's, or another studio's, connected to the wrong server. Review, 0.59.14)
local server_for
function M.server_for(proj, lfile)
  local key = tostring(proj) .. "|" .. lfile
  if key ~= server_for then server_for, live_server = key, nil end
end
function M.connect(mode)
  local b, cfg, proj = E.b(), E.cfg(), E.proj()
  if same_room_on() then set_same_room(false) end -- (NINJAM and Real time's SonoBus never both carry your playing: review, 0.59.8)
  local lfile = band.song_dir(cfg, b.song) .. "/live.json"
  M.server_for(proj, lfile)
  live_server = live_server or (band.read_json(lfile) or {}).server or ""
  if live_server == ((band.read_json(lfile) or {}).server or "") then -- (or an address typed in just now, not saved: that one)
    local server, said = services.ninjam_for(cfg, lfile, true)
    if server then live_server = server else return nil, said end
  end
  local sdir = (reaper.GetProjectName(proj) ~= "" and reaper.GetProjectPathEx(proj) or reaper.GetResourcePath()):gsub("\\", "/") .. "/bandsync_live"
  reaper.RecursiveCreateDirectory(sdir, 0)
  reaper.SetProjExtState(proj, band.SECTION, "live_dir", sdir)
  local ok, e = live.configure(cfg, live_server, mode or "synced", true, sdir)
  if not ok then return nil, e end
  local m2, i2 = live.fx(proj, true)
  if not m2 then return nil, "Couldn't add ReaNINJAM to the master track." end
  reaper.TrackFX_Show(m2, i2, 3)
  live.keep_hidden(proj)
  reaper.SetExtState(band.SECTION, "ninjam connect " .. tostring(proj), "1", false) -- (Live sync presses Connect: lib/producer.lua)
  if live.fx(proj, false, live.SONOBUS) then pcall(require("hear").route, proj, (live.rt_track(proj, false))) end -- (the live mix after NINJAM)
  return true
end
function M.disconnect()
  local proj = E.proj()
  local master, idx = live.fx(proj, false)
  if not master or live.close_boxes() then return end -- (lib/live.lua: a second press, with one of its boxes up)
  reaper.DeleteExtState(band.SECTION, "ninjam shown " .. tostring(proj), false)
  live.closing()
  reaper.TrackFX_Delete(master, idx)
end
-- Time-sync (James, 0.58.99): Home's switch for Play along. You play to your copy of the song; the others hear you in time with theirs,
-- one NINJAM interval (a bar or two) behind, exactly as you played it. Real time mode is the one for hearing each other at once.
function M.time_sync_on() -- (on the master: the producer's ReaNINJAM on the Real time track isn't Time-sync. This tab's mode, not the page's. 0.59.8)
  local proj = E.proj()
  local m = select(2, reaper.GetProjExtState(proj, band.SECTION, "live_mode"))
  return live.ninjam_master(proj) and (m == "" or m == "synced")
end
-- How many of this song's bars the listener has to be behind. NINJAM sends in intervals of the SERVER's beats and tempo (bandsync.cfg:
-- 4 beats at 100, 2.4 s) whatever the song's tempo, so a whole interval has to be uploaded and fetched before it can play: the interval's
-- length, a second's margin for the network, in bars at the song's tempo where the cursor is. A fast song needs more bars (James, 0.59.1:
-- "depending on the tempo more bars may be needed"). Pure: M.bars_behind; M.interval_bars reads the server's settings and the project.
function M.bars_behind(server_bpm, server_bpi, song_bpm, beats_per_bar, margin)
  local interval = (server_bpi or 4) * 60 / math.max(1, server_bpm or 100)
  local bar = (beats_per_bar or 4) * 60 / math.max(1, song_bpm or 120)
  return math.max(1, math.ceil((interval + (margin or 1)) / bar)), interval
end
local cfg_text, cfg_at = "", -math.huge -- (Home asks every frame while Real time mode is on: review, 0.59.9)
function M.interval_bars()
  if reaper.time_precise() - cfg_at > 2 then cfg_text, cfg_at = band.read(services.ninjam_dir() .. "/bandsync.cfg") or "", reaper.time_precise() end
  local text = cfg_text
  local bpi = tonumber(text:match("DefaultBPI%s+(%d+)")) or 4
  local bpm = tonumber(text:match("DefaultBPM%s+(%d+)")) or 100
  local proj = E.proj()
  local num, _, tempo = reaper.TimeMap_GetTimeSigAtTime(proj, reaper.GetCursorPositionEx(proj))
  return M.bars_behind(bpm, bpi, tempo, num), bpi
end
function M.time_sync(on) -- -> true when it is as asked
  local proj = E.proj()
  if not on then
    M.disconnect()
    if live.ninjam_master(proj) then -- (its connect or error box was up: that closed, ReaNINJAM stayed. Review, 0.59.8)
      band.msg("ReaNINJAM is still connecting: try again in a moment, or press Disconnect on Play/Jam.")
      return false
    end
    -- (the bars behind back as they were: Start together and Follow read them too. 0.59.2)
    local was = select(2, reaper.GetProjExtState(proj, band.SECTION, "side before timesync"))
    if was ~= "" then reaper.SetProjExtState(proj, band.SECTION, "side", was == "none" and "" or was); reaper.SetProjExtState(proj, band.SECTION, "side before timesync", "") end
    band.log("Time-sync off")
    return true
  end
  if same_room_on() then set_same_room(false) end -- (one or the other: with SonoBus on too, everyone heard you twice. James, 0.59.4)
  reaper.SetProjExtState(proj, band.SECTION, "live_mode", "synced")
  local ok, why = M.connect("synced")
  if not ok then band.msg(why); return false end
  local one = M.interval_bars()
  if not same_room_on() then -- (listeners an interval behind: what they hear lines up; what it was is kept for when it goes off)
    local was = select(2, reaper.GetProjExtState(proj, band.SECTION, "side"))
    if select(2, reaper.GetProjExtState(proj, band.SECTION, "side before timesync")) == "" then reaper.SetProjExtState(proj, band.SECTION, "side before timesync", was ~= "" and was or "none") end
    reaper.SetProjExtState(proj, band.SECTION, "side", tostring(one))
  end
  -- (the call, Chat > Call, is its own: it stays as it is. James, 0.59.6. If it's on, SonoBus carries only the talk mic now, and the live mix
  -- moves after NINJAM again, so their voices never reach NINJAM)
  if live.fx(proj, false, live.SONOBUS) then pcall(require("hear").route, proj, (live.rt_track(proj, false))) end
  band.log(string.format("Time-sync on: the others hear you in time with the project, %d bar%s behind (one NINJAM interval)", one, one == 1 and "" or "s"))
end

-- Look the server up again on the next Connect (Settings > Health's Set up everything I can may have started one).
function M.reset_server() live_server = nil end

return M
