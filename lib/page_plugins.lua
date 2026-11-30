-- The plug-ins this project uses (the web Plug-ins page's, lib/webplugins.lua; the panel's page went with WP11), and the band's
-- translations (a plug-in someone has instead, close enough to hear the idea). A translation is added only on a
-- machine missing the original, right after it, and is that machine's own: mirror sync never sends it
-- (track P_EXT band_local_fx lists those FX ids).
local band = require("band")
local plugins = require("plugins")
local pp = {}

local function tdir(cfg) return cfg.root .. "/plugins/translations" end

function pp.translations(cfg)
  local t = {}
  for _, f in ipairs(band.files(tdir(cfg), ".json")) do
    local v = band.read_json(tdir(cfg) .. "/" .. f)
    if type(v) == "table" and v.key and v.to then t[v.key] = v end
  end
  return t
end

-- { {key, name, tracks = {names}, fx = { {tr, idx} }} } for every plug-in on every track (and the master).
function pp.used(proj)
  local by, out = {}, {}
  local function scan(tr, tname)
    local helpers = require("mirror").live_fx(tr) -- (SonoBus, the live mix, NINJAM: StudioSync's own, not the project's: Mac, 0.51.9)
    for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
      local ok, name = reaper.TrackFX_GetNamedConfigParm(tr, i, "fx_name")
      if not ok or name == "" then _, name = reaper.TrackFX_GetFXName(tr, i, "") end
      local key = plugins.key(name)
      local guid = reaper.TrackFX_GetFXGUID(tr, i)
      local mine = helpers[guid] or band.track_ext(tr, "band_local_fx"):find(guid .. "for=", 1, true) -- (own entries are "<id>for=...;": a translation's "for=<id>;" names the song's plug-in, rt-tidy)
      if not mine then
        local u = by[key]
        if not u then u = { key = key, name = name, tracks = {}, fx = {} }; by[key] = u; out[#out + 1] = u end
        if u.tracks[#u.tracks] ~= tname then u.tracks[#u.tracks + 1] = tname end
        u.fx[#u.fx + 1] = { tr = tr, idx = i, guid = guid }
      end
    end
  end
  scan(reaper.GetMasterTrack(proj), "Master")
  for i = 0, reaper.CountTracks(proj) - 1 do
    local tr = reaper.GetTrack(proj, i)
    local _, n = reaper.GetTrackName(tr)
    scan(tr, n)
  end
  table.sort(out, function(a, x) return a.key < x.key end)
  return out
end

-- Add the band's translation next to every plug-in this machine doesn't have. Returns how many were added.
function pp.apply_here(proj, cfg)
  local have = {}
  for _, p in ipairs(plugins.installed()) do have[plugins.key(p.name)] = true end
  local tr_map, n = pp.translations(cfg), 0
  for _, u in ipairs(pp.used(proj)) do
    local t = tr_map[u.key]
    if t and not have[u.key] then
      for k = #u.fx, 1, -1 do -- from the end, so indexes stay right as FX are added
        local f = u.fx[k]
        local list = band.track_ext(f.tr, "band_local_fx")
        if not list:find("for=" .. f.guid, 1, true) then
          local idx = reaper.TrackFX_AddByName(f.tr, t.to, false, -1000 - (f.idx + 1)) -- right after the original
          if idx >= 0 then
            local g = reaper.TrackFX_GetFXGUID(f.tr, idx)
            reaper.TrackFX_SetNamedConfigParm(f.tr, idx, "renamed_name", "[for " .. u.name:gsub("^%w+:%s*", "") .. "] " .. t.to:gsub("^%w+:%s*", ""))
            band.set_track_ext(f.tr, "band_local_fx", list .. g .. "for=" .. f.guid .. ";")
            n = n + 1
          end
        end
      end
    end
  end
  pp.apply_drums(proj)
  return n
end

-- ---- Drum maps: every drum plug-in has its own notes for kick, snare and hats. The part stays as written; on this computer a small effect ahead of
-- the instrument moves the notes to what the plug-in here wants. Which maps a track uses is kept on the track here (P_EXT), and the effect is one of this
-- computer's own (band_local_fx), so nothing goes to anyone. The maps themselves are files in <group>/drummaps, so one made once is there for everyone.
local DRUM_TAG = "for=drummap;"
local function drum_fx(tr)
  local list = band.track_ext(tr, "band_local_fx")
  for g in list:gmatch("({[^}]+})" .. DRUM_TAG) do
    for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
      if reaper.TrackFX_GetFXGUID(tr, i) == g then return i, g end
    end
    return nil, g
  end
end
local function drop_drum_fx(tr)
  local i, g = drum_fx(tr)
  if i then reaper.TrackFX_Delete(tr, i) end
  if g then band.set_track_ext(tr, "band_local_fx", (band.track_ext(tr, "band_local_fx"):gsub(g:gsub("%p", "%%%0") .. DRUM_TAG, ""))) end
end
-- This track's maps made true: the right effect first in its chain, or none. -> notes moved, or nil.
function pp.apply_drum_track(tr, root)
  local dm = require("drummap")
  local from, to = band.track_ext(tr, "band_drum_from"), band.track_ext(tr, "band_drum_to")
  local t = from ~= "" and to ~= "" and from ~= to and dm.table(dm.load(root, from), dm.load(root, to))
  if not t then drop_drum_fx(tr); return nil end
  local text = dm.jsfx(from, to, t)
  local file = "StudioSync drum map " .. require("mirror").hash(text):sub(1, 12) .. ".jsfx"
  local dir = reaper.GetResourcePath() .. "/Effects/StudioSync"
  if band.read(dir .. "/" .. file) ~= text then
    reaper.RecursiveCreateDirectory(dir, 0)
    local f = io.open(dir .. "/" .. file, "wb")
    if not f then return nil end
    f:write(text)
    f:close()
  end
  local i = drum_fx(tr)
  if i and select(2, reaper.TrackFX_GetNamedConfigParm(tr, i, "fx_ident")):find(file, 1, true) then return t end
  drop_drum_fx(tr)
  local idx = reaper.TrackFX_AddByName(tr, "JS:StudioSync/" .. file, false, -1000)
  if idx < 0 then return nil end
  band.set_track_ext(tr, "band_local_fx", band.track_ext(tr, "band_local_fx") .. reaper.TrackFX_GetFXGUID(tr, idx) .. DRUM_TAG)
  return t
end
-- Every track with maps: after the group's chain replaced this computer's own effects (mirror), or after reopening.
function pp.apply_drums(proj)
  local b = band.binding(proj)
  local cfg = band.settings()
  if not cfg then return end
  cfg = band.for_tab(cfg, b)
  for i = 0, reaper.CountTracks(proj) - 1 do
    local tr = reaper.GetTrack(proj, i)
    if band.track_ext(tr, "band_drum_from") ~= "" then pp.apply_drum_track(tr, cfg.root) end
  end
end

return pp
