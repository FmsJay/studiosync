-- The Play/Jam page (moved out of StudioSync - Panel.lua, 0.58.51: the panel was at Lua's 200 locals): Follow, and Time-sync's ReaNINJAM
-- connect for Real time mode (lib/rtmode.lua, lib/paneldo.lua). The page's SonoBus and NINJAM controls (the mode radio, SonoBus's Connect and
-- join link, the NINJAM server's address and its buttons, the send box, ReaNINJAM's own buttons) went with decision D2
-- (docs/rt/rt-wp79.md): the studio's own live audio and In time replaced them. The panel hands over what it shares (M.init); what changes as
-- you work is asked for at every call.
local band = require("band")
local live, services, together = require("live"), require("services"), require("together")
local theme = require("theme")
local YELLOW = theme.YELLOW
local M = {}
local E, ctx, ImGui, ui
local same_room_on, set_same_room
function M.init(env)
  E, ctx, ImGui, ui = env, env.ctx, env.ImGui, env.ui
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
  ui.want_lag = one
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

-- The one Follow (rt-follow, findings 2026-11-27 items 5 and 12: Start, Stop and Record together, Play and stop together and Watch were
-- folded into it). You follow a person (their active computer, or one you pick), everyone (whoever plays) or the driver: their play, pause,
-- stop, jumps and Record, and their REAPER view. Recording together: the one you follow arms and presses Record; you record with them on your
-- armed tracks (or play along: the box), and with nothing armed you play along. lib/follow.lua keeps the choice and says what it really is.
local side_bars_edit = 2
function M.section_together()
  local b, cfg, proj = E.b(), E.cfg(), E.proj()
  local follow = require("follow")
  together.tick()
  if ui.want_lag then side_bars_edit, ui.want_lag = ui.want_lag, nil end
  local key = tostring(proj)
  ImGui.SeparatorText(ctx, "Follow")
  local peers = require("presence").peers(cfg, b.song, b.room)
  local choice, computer = follow.choice_of(proj)
  local list = follow.people(peers, cfg.user, computer, follow.fold(cfg))
  local opts, person = { { "", "Nobody" }, { "*", "Everyone (whoever plays)" }, { "@driver", "The driver" } }, nil
  for _, p in ipairs(list) do opts[#opts + 1] = { p.key, p.label }; if p.key == choice then person = p end end
  local label
  for _, o in ipairs(opts) do if o[1] == choice then label = o[2] end end
  local function pick(c, user)
    local said, why = follow.set_choice(proj, cfg, peers, c, user, side_bars_edit)
    band.log(said or ("Follow was left as it is: " .. tostring(why)))
  end
  ImGui.SetNextItemWidth(ctx, 200)
  if ImGui.BeginCombo(ctx, "##followpick", label or (choice .. " (not here now)")) then
    for _, o in ipairs(opts) do if ImGui.Selectable(ctx, o[2], o[1] == choice) then pick(o[1]) end end
    ImGui.EndCombo(ctx)
  end
  ImGui.SetItemTooltip(ctx, "Who you follow: their play, pause, stop, jumps and Record, and their view (zoom, scroll, cursor, selection, MIDI editor).\n" ..
    "Everyone: whoever presses play. Your own mix and selection come back when you stop following.")
  if person and #person.users > 1 then -- (a person's computers are one choice: their active one, or one you pick)
    local pinned = reaper.GetExtState(band.SECTION, "follow pinned " .. key)
    ImGui.SameLine(ctx)
    ImGui.SetNextItemWidth(ctx, 200)
    if ImGui.BeginCombo(ctx, "##followpc", pinned ~= "" and pinned or ("their active one (" .. tostring(person.active) .. ")")) then
      if ImGui.Selectable(ctx, "their active computer", pinned == "") then pick(person.key) end
      for _, u in ipairs(person.users) do if ImGui.Selectable(ctx, u, pinned == u) then pick(person.key, u) end end
      ImGui.EndCombo(ctx)
    end
  end
  local state = reaper.GetExtState(band.SECTION, "follow state " .. key)
  if state == "paused" then
    ImGui.SameLine(ctx)
    if ImGui.SmallButton(ctx, "Resume##followresume") then reaper.DeleteExtState(band.SECTION, "follow paused " .. key, false) end
    ImGui.SetItemTooltip(ctx, "You scrolled or zoomed, so your view stopped following theirs (their play and stop still come). Resume: back to theirs.")
  end
  local side = select(2, reaper.GetProjExtState(proj, band.SECTION, "side"))
  local rt_now = same_room_on() -- (Real time mode is following everyone at 0 bars: switch it off on Home. Review, 0.59.8)
  if choice == "*" then
    ImGui.SetNextItemWidth(ctx, 118)
    ImGui.BeginDisabled(ctx, rt_now)
    local lc, lv = ImGui.InputInt(ctx, "bars behind whoever plays", tonumber(side) or side_bars_edit)
    if lc then side_bars_edit = math.max(0, math.min(16, lv)); reaper.SetProjExtState(proj, band.SECTION, "side", tostring(side_bars_edit)) end
    ImGui.EndDisabled(ctx)
    ImGui.SetItemTooltip(ctx, rt_now and "Real time mode is on (Home): everyone follows at the same spot, 0 bars behind. Switch it off there to follow later." or
      "With Time-sync: 1-2 bars, so you hear them in time with the project.\nWith Real time: 0, everyone at the same spot.")
  end
  local rc, rv = ImGui.Checkbox(ctx, "Record with them on my armed tracks", follow.records_along())
  if rc then reaper.SetExtState(band.SECTION, "follow no rec", rv and "" or "1", true) end
  ImGui.SetItemTooltip(ctx, "When the one you follow presses Record, you record too on the tracks you have armed (nothing armed: you play along).\nOff: you always play along.")
  local multi, plabel = person ~= nil and #person.users > 1, person and person.label
  ImGui.PushTextWrapPos(ctx, 0)
  local line = follow.words({ choice = choice, state = state, seen = reaper.GetExtState(band.SECTION, "follow seen " .. key), computer = computer, multi = multi, label = plabel, rt = rt_now, bars = tonumber(side) })
  if state == "waiting" then ImGui.TextColored(ctx, YELLOW, line) else ImGui.Text(ctx, line) end
  ImGui.TextDisabled(ctx, "Press play, pause, stop or record as usual: whoever follows you does the same and sees your view. To record together, arm your tracks and " ..
    "press Record: everyone following you who has a track armed records with you; the others play along.")
  if choice == "*" or rt_now then
    ImGui.TextDisabled(ctx, live.fx(proj, false) and "Time-sync / Jam is connected." or (live.fx(proj, false, live.SONOBUS) and "Real time is on."
      or live.builtin_audio(cfg.root) and "You hear each other through the studio's live audio." or "To hear each other, connect on Play."))
    local cm = live.fx(proj, false) and live.channel_mode()
    if cm and cm ~= "session" then
      ImGui.TextColored(ctx, YELLOW, "ReaNINJAM is sending in " .. (cm == "normal" and "Normal" or "Voice Chat") ..
        " mode: the others won't hear you in time with the project. In its window, click the mode button under your channel and pick \"Session mode channel\".")
    end
  end
  ImGui.PopTextWrapPos(ctx)
  local due = tonumber(reaper.GetExtState(band.SECTION, "together_at " .. key)) -- (a start from someone's older StudioSync: its count-down)
  if due and due - together.now() > 0 then ImGui.TextColored(ctx, YELLOW, string.format("Starting in %.1f s...", due - together.now())) end
  local last_go = reaper.GetExtState(band.SECTION, "together " .. key)
  if last_go ~= "" then ImGui.TextDisabled(ctx, "Last: " .. last_go) end
end

-- Look the server up again on the next Connect (Settings > Health's Set up everything I can may have started one).
function M.reset_server() live_server = nil end

return M
