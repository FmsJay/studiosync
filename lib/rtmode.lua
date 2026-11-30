-- Real time mode, the one switch for playing together, and its ways (moved out of StudioSync - Panel.lua so Live sync carries out the radial
-- menu's and a script's "realtime" with no panel open: lib/paneldo.lua, rt-onepanel1). Real time (SonoBus, set up for the band's group) plus
-- side by side with no lag: whoever presses play, stop or record, everyone follows at the same spot and hears it at once; what they record shows
-- on your timeline as they play (MIDI notes) and lands as a take when they stop. The ways: My time / Their time (SonoBus; Their time also on the
-- studio's own live audio, lib/livex.lua), In time (built in, lib/streams.lua) and Time-sync (ReaNINJAM, lib/timesync.lua). The caller hands
-- over what it shares (rt.init: proj(), cfg(), b(), asked for at every call, as the page modules do).
local band = require("band")
local live = require("live")
local rt = {}
local E
function rt.init(env) E = env end
rt.sb_link = nil -- (SonoBus's join link once it's set up here: Play/Jam's Copy join link)

-- Real time mode's ways (James, 0.59.4: "my time, their time for SonoBus and then time sync for NINJAM, each stating what they do"): { id, label,
-- tip (%s: the bars behind), sonobus / builtin }. One at a time: SonoBus and NINJAM both carry your mix, so with both on everyone hears you
-- twice. The last one picked comes back with the switch. (In time is the built-in one now, over the direct link: Time-sync's ReaNINJAM and
-- NINJAM server are on the Play/Jam tab, which Settings > Advanced shows. SonoBus's two are offered only while the studio's own live audio is
-- off: livex.offered. rt-audit §1-2.) Moved from the panel so the web view's Play page offers the same list (rt-play2).
rt.KINDS = {
  { "my", "My time", "You hear everyone the moment it arrives, a little late (the network). For playing and talking together.", sonobus = true },
  { "their", "Their time", "Your backing is delayed so the others line up with it. For listening along, not for playing.", sonobus = true },
  { "their", "Their time", require("livex").THEIR_TIP, builtin = true }, -- (on the studio's own live audio: lib/livex.lua, rt-sonox)
  { "intime", "In time (NINJAM style)", "Recommended. Everyone plays to their own copy of the project: you follow whoever plays, and what they record reaches you %s behind, in time with the project. Built in, no NINJAM server. For playing along to a take. The bars behind: Settings > Options, Parts play. Talk: Chat > Call." },
}

function rt.same_room_on()
  local sb_on, sm, si = live.sonobus_online(E.proj())
  return sb_on and live.rt_flag(E.proj()), sm, si -- (its own flag: lib/live.lua rt_flag)
end
function rt.set_same_room(v)
  local proj, cfg, b = E.proj(), E.cfg(), E.b()
  local timesync = require("timesync")
  local _, sm, si = rt.same_room_on()
  if v then
    -- (one or the other: both send your mix, so with both on everyone heard you twice, live and again bars later, and following
    -- each other wants 0 bars behind for one and an interval for the other. James, 0.59.4)
    if b and live.ninjam_master(proj) and not timesync.time_sync(false) then return end -- (Time-sync, or Jam from Play/Jam) -- (it didn't go off: not both. Review, 0.59.8)
    reaper.SetProjExtState(proj, band.SECTION, "rt talk only", "")
    local link, why = require("setup").sonobus(cfg, b, proj, true)
    if not link then return band.msg(why) end
    rt.sb_link = link
    reaper.SetProjExtState(proj, band.SECTION, "rt", "1")
    reaper.SetProjExtState(proj, band.SECTION, "side", "0")
    reaper.SetExtState(band.SECTION, "live began " .. tostring(proj), "1", false) -- (Live sync starting later leaves it on: review, 0.59.9)
    band.log("Real time mode on: you hear everyone, and play, stop and record go to everyone")
  else
    reaper.SetProjExtState(proj, band.SECTION, "rt", "0")
    rt.set_their_time(proj, false) -- (your backing on time again: the delay was for Their time)
    if sm and select(2, reaper.GetProjExtState(proj, band.SECTION, "call")) == "1" then
      reaper.SetProjExtState(proj, band.SECTION, "rt talk only", "1") -- (the call stays: SonoBus now carries only the talk mic. 0.59.6)
      live.rt_sends(proj)
    elseif sm and not live.sonobus_wanted(proj) then reaper.TrackFX_SetOffline(sm, si, true) end -- (a listener, Solo, producing: it stays)
    reaper.SetProjExtState(proj, band.SECTION, "side", "")
    band.log("Real time mode off: changes still sync, but you don't hear each other live")
  end
end

-- My time / their time on SonoBus (moved from the panel's lib/page_hear.lua, WP11): `their` true delays your backing so the others line up.
local function ext(proj, k) return select(2, reaper.GetProjExtState(proj, band.SECTION, k)) end
function rt.their_time_on(proj) return ext(proj, "hear their time") == "1" end
function rt.set_their_time(proj, their)
  if their == rt.their_time_on(proj) then return end
  local hear = require("hear")
  if not their then
    reaper.SetProjExtState(proj, band.SECTION, "hear their time", "")
    hear.set_delay(proj, 0)
    return band.log("you hear in your own time again: your backing on time, the others as they arrive")
  end
  reaper.SetProjExtState(proj, band.SECTION, "hear their time", "1")
  local guest = require("guest")
  local want = guest.on(proj) and guest.delay(proj) or require("latency").delay(proj) or tonumber(ext(proj, "their ms")) or 100
  hear.set_delay(proj, want)
  band.log(string.format("you hear in their time: your backing %d ms later, so the others line up with it (listening, not playing)", want))
end

-- The way that's on: "timesync", "my", "their", "intime", or nil (off).
function rt.kind()
  local proj, b = E.proj(), E.b()
  if require("timesync").time_sync_on() then return "timesync" end
  if rt.same_room_on() then return rt.their_time_on(proj) and "their" or "my" end
  if b and require("livex").their_on(proj) then return "their" end -- (built in: rt-sonox)
  if b and require("streams").in_time_on(proj) then return "intime" end
  return nil
end
-- One way on (nil: off). -> true when it went through to the end (the panel's "pick a way" closes then).
function rt.set_kind(kind)
  local proj, cfg, b = E.proj(), E.cfg(), E.b()
  local timesync = require("timesync")
  local now = rt.kind()
  if kind == now then return end
  if now == "intime" then require("streams").set_in_time(proj, false) end -- (one way at a time)
  if now == "their" and require("livex").their_on(proj) then require("livex").set_their(proj, false); now = "their_live" end
  if kind == "their" and live.builtin_audio(cfg.root) and not rt.same_room_on() then -- (Their time on the studio's own live audio: rt-sonox)
    if not b then return band.msg("Their time needs a studio project open.") end
    if now == "timesync" and not timesync.time_sync(false) then return end
    local ok, why = require("livex").set_their(proj, true)
    if not ok then band.msg(tostring(why)) end
  elseif kind == "timesync" then
    if not b then return band.msg("Time-sync needs a studio project open.") end
    if rt.same_room_on() then rt.set_same_room(false) end
    timesync.time_sync(true)
  elseif kind == "intime" then
    if not b then return band.msg("In time needs a studio project open.") end
    if rt.same_room_on() then rt.set_same_room(false) end
    if now == "timesync" and not timesync.time_sync(false) then return end
    require("streams").set_in_time(proj, true)
  elseif kind then
    if not rt.same_room_on() then rt.set_same_room(true) end
    if rt.same_room_on() then rt.set_their_time(proj, kind == "their") end -- (not if it didn't come on: review, 0.59.8)
  elseif now == "timesync" then timesync.time_sync(false)
  elseif now ~= "intime" and now ~= "their_live" then rt.set_same_room(false) end
  -- (kept once it's on: a Time-sync that failed, with no Tailscale, was kept, tried again at every press of the switch, and My time never came
  -- back from Home. Onboarding review, 0.59.9)
  if kind and rt.kind() == kind then
    reaper.SetProjExtState(proj, band.SECTION, "rt kind", kind)
    reaper.SetExtState(band.SECTION, "rt kind last", kind, true) -- (the last way picked, for a song that has none yet: 0.59.27)
  end
  return true
end
-- The Real time switch (Home, the radial menu): the way picked last, or My time when that one doesn't come on. -> "choose" when none was
-- picked before (the panel shows the ways to pick from), else what rt.set_kind said.
function rt.switch(v)
  if not v then return rt.set_kind(nil) end
  local proj, cfg, b = E.proj(), E.cfg(), E.b()
  -- (the way picked last: this song's, else the last picked anywhere; never picked, none: the three show and you pick. James, 0.59.27)
  local last = select(2, reaper.GetProjExtState(proj, band.SECTION, "rt kind"))
  if last == "" then last = reaper.GetExtState(band.SECTION, "rt kind last") end
  if last == "timesync" then last = "intime" end -- (Home's in-time way is built in now: rt-audit §2)
  local builtin = live.builtin_audio(cfg.root)
  if builtin and last ~= "their" then last = "intime" end -- (the studio's own live audio carries the sound: In time, or its Their time. rt-audit §1, rt-sonox)
  if last == "" or (last == "intime" and not b) then
    band.log("Real time mode: pick My time, Their time or In time on Home (none was picked before)") -- (from the radial menu, nothing showed)
    return "choose"
  end
  local done = rt.set_kind(last)
  if last ~= "my" and not builtin and not rt.kind() then done = rt.set_kind("my") or done end
  return done
end

return rt
