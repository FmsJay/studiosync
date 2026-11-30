-- Real time mode, the one switch for playing together, and its ways (moved out of StudioSync - Panel.lua so Live sync carries out the radial
-- menu's and a script's "realtime" with no panel open: lib/paneldo.lua, rt-onepanel1). The ways are built in: Their time (the studio's own
-- live audio, lib/livex.lua) and In time (lib/streams.lua). SonoBus's My time / Their time and Time-sync (ReaNINJAM) went with WP11
-- (docs/rt/rt-wp11.md): an old "rt kind" of "my" or "timesync" comes back as In time. The caller hands over what it shares (rt.init: proj(),
-- cfg(), b(), asked for at every call).
local band = require("band")
local live = require("live")
local rt = {}
local E
function rt.init(env) E = env end

-- Real time mode's ways: { id, label, tip (%s: the bars behind), builtin }. One at a time; the last one picked comes back with the switch.
-- (livex.offered shows Their time only where the studio's own live audio runs.) The web view's Play page offers this list (rt-play2).
rt.KINDS = {
  { "their", "Their time", require("livex").THEIR_TIP, builtin = true }, -- (on the studio's own live audio: lib/livex.lua, rt-sonox)
  { "intime", "In time (NINJAM style)", "Recommended. Everyone plays to their own copy of the project: you follow whoever plays, and what they record reaches you %s behind, in time with the project. Built in, no NINJAM server. For playing along to a take. The bars behind: Settings > Options, Parts play. Talk: Chat > Call." },
}

-- The way that's on: "their", "intime", or nil (off).
function rt.kind()
  local proj, b = E.proj(), E.b()
  if b and require("livex").their_on(proj) then return "their" end -- (built in: rt-sonox)
  if b and require("streams").in_time_on(proj) then return "intime" end
  return nil
end
-- One way on (nil: off). -> true when it went through to the end.
function rt.set_kind(kind)
  local proj, cfg, b = E.proj(), E.cfg(), E.b()
  local now = rt.kind()
  if kind == now then return end
  if now == "intime" then require("streams").set_in_time(proj, false) end -- (one way at a time)
  if now == "their" then require("livex").set_their(proj, false) end
  if kind == "their" then
    if not b then return band.msg("Their time needs a studio project open.") end
    if not live.builtin_audio(cfg.root) then return band.msg("Their time needs the studio's own live audio (Settings > Studio).") end
    local ok, why = require("livex").set_their(proj, true)
    if not ok then band.msg(tostring(why)) end
  elseif kind == "intime" then
    if not b then return band.msg("In time needs a studio project open.") end
    require("streams").set_in_time(proj, true)
  end
  if kind and rt.kind() == kind then
    reaper.SetProjExtState(proj, band.SECTION, "rt kind", kind)
    reaper.SetExtState(band.SECTION, "rt kind last", kind, true) -- (the last way picked, for a song that has none yet: 0.59.27)
  end
  return true
end
-- The Real time switch (the Play page, the radial menu): the way picked last, else In time. -> "choose" when there's no studio project to
-- play in, else what rt.set_kind said.
function rt.switch(v)
  if not v then return rt.set_kind(nil) end
  local proj, cfg, b = E.proj(), E.cfg(), E.b()
  -- (the way picked last: this song's, else the last picked anywhere; SonoBus's My time and Time-sync, from before WP11: In time)
  local last = select(2, reaper.GetProjExtState(proj, band.SECTION, "rt kind"))
  if last == "" then last = reaper.GetExtState(band.SECTION, "rt kind last") end
  if last ~= "their" or not live.builtin_audio(cfg.root) then last = "intime" end
  if not b then
    band.log("Real time mode: open a studio project first") -- (from the radial menu, nothing showed)
    return "choose"
  end
  return rt.set_kind(last)
end

return rt
