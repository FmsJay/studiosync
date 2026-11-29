-- What the radial menu and the bindable actions ask for (band.panel_do: ExtState "panel do") and what other scripts ask for (lib/api.lua's
-- request), carried out by Live sync's tab in front, the panel open or not (docs/rt/rt-onepanel1.md: WP1 of docs/rt/rt-parity.md; this was
-- the panel's F.page, which only ran while the panel did). Each does what its control does and asks or refuses exactly as it did there. One
-- that shows a page opens the web view on it (lib/webenv.lua's nav); where the web view can't open, the panel opens on its page as before
-- (ExtState "panel show", which is all the panel still takes). The panel calls the shared pieces (claim, keep_local, set_local_mix,
-- describe, part_name) for its own buttons.
local band = require("band")
local paneldo = {}

-- A change in words, its positions as bars ("to bar 9 beat 3", not "to 20.50 s", which also broke mid-number when wrapped).
function paneldo.describe(e)
  local bar_of = require("together").bar_of
  return (require("recall").describe(e):gsub("( [at][to]?) (%d+%.%d+) s", function(w, n) return w .. " bar " .. bar_of(tonumber(n)) end))
end
-- What a track is called for ownership: a "(MIDI)" copy track and a "(studio)" mirror belong to their part.
function paneldo.part_name(tr)
  local m = band.track_ext(tr, "band_midi_track")
  return m ~= "" and m or require("sync").base_name(select(2, reaper.GetTrackName(tr)))
end
-- Tracks and regions (names) onto your own claims: no repeats, claimed by hand (lasting, even if one was an auto-claim: lib/claimask.lua).
function paneldo.claim(cfg, b, tracks, regions)
  local sync = require("sync")
  local c, why = sync.my_claims(cfg, b.song, b.room)
  if not c then return band.msg(why) end
  c.tracks, c.regions = c.tracks or {}, c.regions or {}
  local function add(list, name)
    for _, n in ipairs(list) do if n:lower() == name:lower() then return end end
    list[#list + 1] = name
  end
  for _, n in ipairs(tracks) do add(c.tracks, n) end
  for _, n in ipairs(regions) do add(c.regions, n) end
  for _, n in ipairs(tracks) do if c.auto then c.auto["tracks:" .. n:lower()] = nil end end
  for _, n in ipairs(regions) do if c.auto then c.auto["regions:" .. n:lower()] = nil end end
  sync.set_claims(cfg, b.song, b.room, c)
end
-- Keep selected tracks local: nothing on them goes to the others (or shared again). -> words for the log (or nil), and what to tell the
-- person (or nil). (Settings in the web view shows the second on its page instead of a box: rt-settings2)
function paneldo.keep_local_words(proj)
  local list = {}
  for i = 0, reaper.CountSelectedTracks(proj) - 1 do list[#list + 1] = reaper.GetSelectedTrack(proj, i) end
  if #list == 0 then return nil, "Select the tracks you want to keep on this computer first." end
  local n, shared, kept, helpers = require("mirror").keep_local(proj, list)
  if helpers > 0 and n == 0 and shared == 0 then return "those are StudioSync's own tracks on this computer: they never go out anyway" end
  local words = n > 0 and (kept and (n .. " track(s) stay on this computer: nothing on them goes to the others") or (n .. " track(s) shared with the others again")) or nil
  return words, shared > 0 and (shared .. " of them already went to the others (or are a folder whose tracks aren't all selected), so they stay shared: made local they'd vanish for everyone.\n\n" ..
    "To keep a copy of your own, duplicate the track and keep the copy local.") or nil
end
function paneldo.keep_local(proj)
  local words, tell = paneldo.keep_local_words(proj)
  if words then band.log(words) end
  if tell then band.msg(tell) end
end
-- Local mixing: your faders and pan stay yours (not sent, not overwritten). Off again: adopt the studio's mix, or send yours.
function paneldo.set_local_mix(proj, cfg, b, v)
  if v then reaper.SetProjExtState(proj, band.SECTION, "local_mix", "1"); require("mirror").begin_local_mix(proj); band.log("Local mixing is on: your faders and pan stay yours")
  else
    -- (named choices: as Yes/No, "No" sent your faders and pan to every bandmate: review, 2026-10-31)
    local take, send = "Use the studio's mix (your faders and pan follow theirs again)", "Send my faders and pan to everyone (the tracks I may change)"
    local r = band.pick({ "#Local mixing off: whose mix?", take, send, "Cancel (keep Local mixing on)" })
    if r == take or r == send then
      require("mirror").end_local_mix(proj, cfg, b.song, b.room, r == take)
      reaper.SetProjExtState(proj, band.SECTION, "local_mix", "")
    end
  end
end

-- A page to show: the web view docked in REAPER at page/sub, or (no web view here) the panel at `verb` as before. -> "web" or "panel".
function paneldo.show(cfg, dir, page, sub, verb)
  if reaper.StudioSync_WebUIDock and require("webui").start(cfg) and require("webenv").nav_request(page, sub, true) and reaper.StudioSync_WebUIDock(1) >= 0 then return "web" end
  band.panel_show(dir, verb)
  return "panel"
end

-- Real time mode and Time-sync live in lib/rtmode.lua and lib/page_play.lua, which ask their caller for the project, settings and binding.
local cur = {}
local env = { proj = function() return cur.proj end, cfg = function() return cur.cfg end, b = function() return cur.b end, ui = {} }
local function ready(proj, cfg, b)
  cur.proj, cur.cfg, cur.b = proj, cfg, b
  if not env.same_room_on then
    local rt = require("rtmode")
    env.same_room_on, env.set_same_room, env.sb_link = rt.same_room_on, rt.set_same_room, function() return rt.sb_link end
    rt.init(env)
    require("page_play").init(env)
  end
  return require("rtmode"), require("page_play")
end
paneldo.ready = ready -- (the web view's Play page switches Real time mode the same way: lib/webpages.lua, rt-play2)

-- One request, for this tab (b: its binding). want: "panel do"'s or the API's (lib/api.lua checked the verb). dir: the scripts' folder.
function paneldo.run(proj, cfg, b, want, dir)
  if want == "undo" or want == "redo" then -- (lib/undo.lua: the same as the StudioSync - Undo / Redo actions, but always asks)
    local undo = require("undo")
    local res, why = undo.step(proj, cfg, b, want == "redo", { ask = true, describe = paneldo.describe })
    if res then band.log(res) elseif why then undo.say(why) end -- (no modal box: rt-fix9)
  elseif want == "realtime" then -- (as the switch does: the way picked last, or off. Review, 0.59.8)
    local rt = ready(proj, cfg, b)
    rt.switch(not rt.kind())
  elseif want == "chat" then paneldo.show(cfg, dir, "chat", nil, "chat")
  elseif want:match("^history") then paneldo.show(cfg, dir, "history", "changes", "history")
  elseif want:match("^restore ") then paneldo.show(cfg, dir, "history", "versions", want) -- (the web Project page's Restore this…: its buttons ask as ever)
  elseif want == "hold" then -- (the API's old verb, or a key bound to the old action: rt-nohold)
    band.log("Hold my changes was removed: to try something without the others getting it, test in a side room (Rooms)")
  elseif want == "localmix" then paneldo.set_local_mix(proj, cfg, b, select(2, reaper.GetProjExtState(proj, band.SECTION, "local_mix")) ~= "1")
  elseif want == "claim" then
    local _, who = require("sync").authority(cfg, b.song, b.room)
    if who and who.mode == "admins" and not require("groups").may_manage(cfg.root, cfg.user) then
      band.msg("Admins only here: an admin can give you tracks to work on.") -- (as the panel hides its button: Review, 0.58.67)
    else
      local list = {}
      for i = 0, reaper.CountSelectedTracks(proj) - 1 do list[#list + 1] = paneldo.part_name(reaper.GetSelectedTrack(proj, i)) end
      if #list == 0 then band.msg("Select the tracks you want to own first.") else paneldo.claim(cfg, b, list, {}); band.log("claimed " .. table.concat(list, ", ")) end
    end
  elseif want == "keeplocal" then paneldo.keep_local(proj)
  elseif want == "takecontrol" then dofile(dir .. "/StudioSync - Take control.lua")
  elseif want:match("^timesync") then -- ("timesync" flips it; "timesync on" / "timesync off": a script's, or an action. 0.59.1)
    local _, page_play = ready(proj, cfg, b)
    local on = want == "timesync on" or (want == "timesync" and not page_play.time_sync_on())
    if on ~= page_play.time_sync_on() then page_play.time_sync(on) end
  elseif want:match("^chat ") then require("page_chat").post(cfg, b, (want:sub(6, 505):gsub("%c", " "))) end -- (a script's: one line, 500 characters. Security review, 0.58.67)
end

-- Live sync, every tick: the tab in front takes what's waiting (the radial menu's or an action's first, then a script's) and does it.
function paneldo.tick(proj, cfg, b, dir)
  if proj ~= reaper.EnumProjects(-1) then return end
  local want = reaper.GetExtState(band.SECTION, "panel do")
  if want ~= "" then reaper.DeleteExtState(band.SECTION, "panel do", false) else want = require("api").take_request() end
  if want then paneldo.run(proj, cfg, b, want, dir) end
end
-- Autostart, every 2 s: a script's request with no studio project in front is said and dropped, not done to whichever project opens next
-- (the panel's no-project page did this. Review, 0.58.67). The bindable actions only ask with a studio project in front.
function paneldo.unhomed()
  if band.binding(reaper.EnumProjects(-1)) then return end
  local r = require("api").take_request()
  if r then band.log("a script asked StudioSync for '" .. r:sub(1, 40) .. "', but no studio project is in front: nothing done") end
end

return paneldo
