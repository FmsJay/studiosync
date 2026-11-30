-- Their time's delay: StudioSync's live mix on the master plays your own backing later by some ms, so what reaches you late (the studio's
-- own live audio: lib/livex.lua) lines up with it. This machine's own: the mix is never sent (mirror.live_fx), and the delay lives in the
-- project, not in the band's files. (SonoBus's per-person pairs, Solo by SonoBus, listeners and its checks went with WP11, docs/rt/rt-wp11.md;
-- an older live mix with their sliders keeps working: its first slider is still the delay.)
local band = require("band")
local hear = {}

hear.NAME = "StudioSync live mix"
hear.MAX_MS = 1000

hear.JSFX = [[
desc:StudioSync live mix
//tags: StudioSync
// Written by StudioSync (lib/hear.lua) and rewritten when StudioSync changes it: edits here don't last.
// Your own backing and playing, later by "Their time" (ms), so the bandmates the studio's live audio brings in late line up with it.
slider1:0<0,1000,1>Their time: your backing later by (ms)
in_pin:backing L
in_pin:backing R
out_pin:L
out_pin:R
@init
maxd = srate * 1.1 | 0;
buf = 0;
pos = 0;
@slider
d = min(slider1 * srate / 1000 | 0, maxd - 1);
@sample
buf[pos * 2] = spl0; buf[pos * 2 + 1] = spl1;
rp = pos - d; rp < 0 ? rp += maxd;
spl0 = buf[rp * 2]; spl1 = buf[rp * 2 + 1];
pos += 1; pos >= maxd ? pos = 0;
]]

-- The effect file, in REAPER's Effects folder (rewritten only when it differs). Returns its name for TrackFX_AddByName.
function hear.install()
  local dir = reaper.GetResourcePath() .. "/Effects/StudioSync"
  local path = dir .. "/StudioSync live mix.jsfx"
  if band.read(path) ~= hear.JSFX then
    reaper.RecursiveCreateDirectory(dir, 0)
    local f = io.open(path, "wb")
    if not f then return nil end
    f:write(hear.JSFX)
    f:close()
  end
  -- (the live mix from before the rename stays where it was, for songs that still have it until their live audio is set up again: but
  -- named for StudioSync, as REAPER lists it. James, 0.59.32)
  local old = reaper.GetResourcePath() .. "/Effects/BandSync/BandSync live mix.jsfx"
  local text = band.read(old)
  if text and text:find("BandSync", 1, true) then
    local f = io.open(old, "wb")
    if f then f:write((text:gsub("desc:BandSync live mix", "desc:StudioSync live mix (older copy)"):gsub("//tags: BandSync", "//tags: StudioSync"):gsub("BandSync", "StudioSync"))); f:close() end
  end
  return "JS:StudioSync/StudioSync live mix.jsfx"
end

-- The live mix on the master (added when `add`), and its index: last on the master, so the band's master plug-ins only touch the backing.
-- (one from before the rename, "BandSync live mix", is replaced when it's set up again)
function hear.mix(proj, add)
  local m = reaper.GetMasterTrack(proj)
  for i = 0, reaper.TrackFX_GetCount(m) - 1 do
    local name = select(2, reaper.TrackFX_GetFXName(m, i, ""))
    local older = name:find("BandSync live mix", 1, true) or name:find("live mix (older copy)", 1, true)
    if name:find(hear.NAME, 1, true) and not older then return m, i end
    if older then
      if not add then return m, i end
      reaper.TrackFX_Delete(m, i)
      break
    end
  end
  if not add then return nil end
  local name = hear.install()
  local i = name and reaper.TrackFX_AddByName(m, name, false, -1) or -1
  if i < 0 then return nil end
  return m, i
end

-- Their time: your backing later by ms (0 = your own time).
function hear.delay(proj)
  local m, i = hear.mix(proj, false)
  return m and reaper.TrackFX_GetParam(m, i, 0) or 0
end
function hear.set_delay(proj, ms)
  local m, i = hear.mix(proj, false)
  if m then reaper.TrackFX_SetParam(m, i, 0, math.max(0, math.min(hear.MAX_MS, ms))) end
end

return hear
