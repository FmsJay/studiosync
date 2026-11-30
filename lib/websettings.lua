-- Settings in the web UI (docs/rt/ui-web-plan.md Phase 10b, 2.9; James's decisions 2026-11-27; rt-ui10b). The "settings" topic: This computer
-- (Window, Sync, Audio), Studio, Devices and Advanced as rows the page draws one way, each read and written through its module's own getters
-- and setters (lib/groups.lua's studio switches, lib/streams.lua, lib/prints.lua, lib/liveaudio.lua, lib/phonerec.lua, lib/ablink.lua,
-- lib/tools.lua, lib/audience.lua, lib/alerts.lua, lib/persons.lua) or, for the REAPER window's own keys (extension/webui_dock.cpp reads them),
-- the ExtState here. You is the page's own (profile.js and env's studios). Built only while a page shows Settings (it says so every 10 s).
-- Who may change what:
--   * nothing from another device or a phone (decision 4: a phone may not change studio settings; This computer, Devices and Advanced are this
--     computer's own): only a page on this computer (StudioSync_WebUIPollHere) changes anything;
--   * Studio rows: the owner and admins, as the panel (groups.may_manage); Public links: the owner only (audience.set_public checks it again).
-- Every value from the page is checked against its row (a choice from its list, a number clamped, text by its module's own check) before
-- anything is written. rt-settings2 (WP6 of docs/rt/rt-parity.md) adds the panel's remaining Settings rows (below ROWS) and Prepare this
-- project (websettings.prep, drawn by health.js); a secret typed there (the Tailscale access token) never goes back out: the topic says only
-- whether one is set. GPL-3.0-or-later. (James, rt)
local band = require("band")
local websettings = {}
websettings.WANT_FOR = 30 -- seconds a page counts as showing Settings after it last said so
websettings.EVERY = 2     -- seconds between builds while it shows
websettings.PHONE_FOR = 60 -- seconds the phone link stays in the topic after this computer's page asked for it
websettings.TEXT_MAX = 300

local S = { want = -math.huge, at = -math.huge, phone = -math.huge, said = nil }
local function ext(k) return reaper.GetExtState(band.SECTION, k) end
local function put(k, v) reaper.SetExtState(band.SECTION, k, v, true) end
local function groups() return require("groups") end
-- (the scripts' folder, for REAPER's Actions list: this file is <dir>/lib/websettings.lua)
local DIR = (debug.getinfo(1, "S").source:match("^@?(.*)[/\\]lib[/\\][^/\\]+$")) or "."

-- A choice's value as one of its own, else the default. Pure.
local function pick(v, choices, default)
  for _, c in ipairs(choices) do if c[1] == v or tostring(c[1]) == v then return c[1] end end
  return default
end

-- The REAPER window's focus rule (extension/webui_dock.cpp, ExtState "web ui focus"): strip by default (decision 2).
websettings.FOCUS = { { "strip", "Shrink to the strip" }, { "button", "Shrink to the button" }, { "stay", "Stay as it is" },
  { "behind", "Go behind REAPER" }, { "fade", "Fade" } }
websettings.BUTTON = { { 22, "Small" }, { 28, "Medium" }, { 40, "Large" }, { 56, "Big" } }
local PARTS = { { "auto", "Auto" }, { "notes", "Dry (my plug-ins)" }, { "sound", "Wet (studio's print)" } }
local STREAM = { { "as_it_comes", "As it comes" }, { "in_time", "In time (NINJAM style)" }, { "show", "Show only (muted)" } }
local HUB = { { 3, "From 3 people" }, { 4, "From 4 people (default)" }, { 5, "From 5 people" }, { 6, "From 6 people" }, { 8, "From 8 people" },
  { 0, "Never (peer to peer)" } }

-- The talk mic's inputs: REAPER's, each naming the tracks that record from it (liveaudio.talk_advice). -> choices, note, fix.
local function talk(c)
  local la = require("liveaudio")
  local first, nch = la.mine()
  local n = reaper.GetNumAudioInputs and math.floor(tonumber(reaper.GetNumAudioInputs()) or 0) or 0
  local tracks, proj = {}, c.proj
  for i = 0, (proj and reaper.CountTracks(proj) or 0) - 1 do
    local tr = reaper.GetTrack(proj, i)
    local tag = band.track_ext(tr, "band_local")
    if tag == "" or tag == "yours" then -- (StudioSync's own helper tracks aren't anyone's input)
      tracks[#tracks + 1] = { name = select(2, reaper.GetTrackName(tr)), inp = reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT"),
        armed = reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") == 1 }
    end
  end
  local users, clash, free = la.talk_advice(first, nch, n, tracks)
  local name = function(i) local s = reaper.GetInputChannelName and reaper.GetInputChannelName(i); return type(s) == "string" and s ~= "" and s or ("Input " .. (i + 1)) end
  local out = {}
  for i = 0, math.min(n, 64) - 1 do out[#out + 1] = { i, name(i) .. (users[i] and ("  ·  " .. users[i]) or "") } end
  local note = n == 0 and "No audio inputs: pick your interface in REAPER's Preferences > Audio > Device." or
    clash and ("Your talk mic is what " .. clash .. " records from: while it's armed, your talk goes as part of its playing, not on its own.") or nil
  return out, note, clash and free and { label = "Talk on " .. name(free) .. " instead", value = free } or nil
end

-- The rows. id, sec (computer, studio, devices, advanced), grp (its heading), kind (bool, choice, number, text, button), label, help,
-- get(c) / set(c, v, sure) (set -> words for the log, or nil and why), choices (or choices(c) -> list, note, fix), lo / hi, studio (owner and
-- admins), owner (the owner only), confirm_on / confirm_off (the page asks first; a set without `sure` is refused), shown(c), note(c).
websettings.ROWS = {
  -- This computer > Window (extension/webui_dock.cpp reads these keys; rt-ui8)
  { id = "focus", sec = "computer", grp = "Window", kind = "choice", label = "When REAPER takes the focus", choices = websettings.FOCUS,
    help = "What the floating StudioSync window does when you click REAPER under it. Back with a click on the strip or button, or the toolbar button.",
    get = function() return pick(ext("web ui focus"), websettings.FOCUS, "strip") end,
    set = function(_, v) put("web ui focus", v); return "the StudioSync window, when REAPER takes the focus: " .. v end },
  { id = "button_size", sec = "computer", grp = "Window", kind = "choice", label = "The button's size", choices = websettings.BUTTON,
    get = function() return pick(tonumber(ext("web ui button size")), websettings.BUTTON, 28) end,
    set = function(_, v) put("web ui button size", tostring(v)); return "the StudioSync button's size: " .. v .. " px" end },
  { id = "lock", sec = "computer", grp = "Window", kind = "bool", label = "Lock the strip and button where they are",
    get = function() return ext("web ui lock") == "1" end,
    set = function(_, v) put("web ui lock", v and "1" or ""); return v and "the strip and button stay where they are" or "the strip and button can be dragged again" end },
  -- (the web view is the UI by default since the switch, rt-ui11: only an explicit "panel" keeps the Classic panel. lib/uiopen.lua)
  { id = "ui_web", sec = "computer", grp = "Window", kind = "bool", label = "StudioSync opens in this window (off: the Classic panel)",
    help = "REAPER's StudioSync button, and opening a session, show this window. The Classic panel stays for now, then goes.",
    get = function() return ext("ui") ~= "panel" end,
    set = function(_, v)
      put("ui", v and "web" or "panel")
      return v and "StudioSync opens in its window (the toolbar button and opening a session)" or "StudioSync opens the Classic panel again (the toolbar button and opening a session)"
    end },
  { id = "classic_panel", sec = "computer", grp = "Window", kind = "button", label = "Open the Classic panel",
    help = "The old StudioSync panel, beside this window. It stays for now, then goes.",
    get = function() return false end,
    set = function()
      if require("uiopen").panel(DIR) then return "the Classic panel opened" end
      return nil, "the Classic panel isn't installed here"
    end },
  { id = "toolbar_button", sec = "computer", grp = "Window", kind = "bool", label = "StudioSync button on REAPER's toolbar",
    get = function() return require("tools").toolbar_button() end,
    set = function(_, v)
      local ok, why = require("tools").set_toolbar_button(v)
      if not ok then return nil, why end
      return v and "the StudioSync button joins the main toolbar" or "the StudioSync button leaves the main toolbar"
    end,
    note = function() local t = require("tools"); return t.toolbar_button() and t.toolbar_button_blocked() or nil end },
  -- This computer > Sync (the panel's Settings > Options)
  { id = "parts_play", sec = "computer", grp = "Sync", kind = "choice", label = "Parts play (MIDI and audio)", choices = PARTS,
    help = "Dry: through your own plug-ins. Wet: the studio's print. Auto: dry when every plug-in loads here. Only on this computer.",
    get = function() return pick(require("prints").mode(), PARTS, "auto") end,
    set = function(c, v)
      put("midi_plays", v)
      local prints = require("prints")
      for i = 0, (c.proj and reaper.CountMediaItems(c.proj) or 0) - 1 do prints.choose(reaper.GetMediaItem(c.proj, i)) end
      return "parts play " .. v .. " on this computer"
    end },
  { id = "stream_listen", sec = "computer", grp = "Sync", kind = "choice", label = "Bandmates' takes while they record", choices = STREAM,
    get = function() return require("streams").mode() end,
    set = function(_, v) put("stream listen", v); return "bandmates' takes while they record: " .. v end },
  { id = "stream_bars", sec = "computer", grp = "Sync", kind = "number", label = "Bars behind (In time)", lo = 1, hi = 16,
    shown = function() return require("streams").mode() == "in_time" end,
    get = function() return require("streams").bars() end,
    set = function(_, v) put("stream bars", tostring(v)); return "In time runs " .. v .. " bar(s) behind" end },
  { id = "record_wav", sec = "computer", grp = "Sync", kind = "bool", label = "Record 24-bit WAV (off: FLAC)",
    help = "WAV takes reach bandmates listening in time under a second behind; FLAC is smaller and arrives in 2-5 s steps.",
    get = function() return require("streams").record_wav() end,
    set = function(c, v)
      local streams = require("streams")
      if c.proj then streams.use_wav(c.proj, v) else put("record wav", v and "1" or "0") end
      return v and "this computer records 24-bit WAV" or "this computer records FLAC"
    end },
  { id = "live_set", sec = "computer", grp = "Sync", kind = "bool", label = "Live set: pause syncing while playing",
    help = "While REAPER plays nothing is sent or taken in; everything catches up when you stop.",
    get = function() return ext("live set") == "on" end,
    set = function(_, v) put("live set", v and "on" or ""); return v and "live set: syncing pauses while REAPER plays" or "live set off" end },
  -- This computer > Audio
  { id = "ablink", sec = "computer", grp = "Audio", kind = "bool", label = "Join Ableton Link on this computer",
    shown = function() local a = require("ablink"); return a.available() or a.on() end,
    get = function() return require("ablink").on() end,
    set = function(_, v) put(require("ablink").KEY, v and "1" or ""); return v and "Ableton Link: on for this computer" or "Ableton Link: off for this computer" end },
  -- Devices: the talk mic (findings small item), the phone's secure link
  { id = "talk_input", sec = "devices", grp = "Talk mic", kind = "choice", label = "Talk mic", choices = talk,
    help = "The input you talk into, only on this computer. Pick one no track records from and your talk stays separate when you arm a track.",
    get = function() return (require("liveaudio").mine()) end,
    set = function(_, v) require("liveaudio").set_mine(v); return "the talk mic is input " .. (v + 1) .. " now" end },
  { id = "talk_stereo", sec = "devices", grp = "Talk mic", kind = "bool", label = "Stereo pair",
    get = function() return select(2, require("liveaudio").mine()) >= 2 end,
    set = function(_, v) require("liveaudio").set_mine(nil, v and 2 or 1); return v and "the talk mic is a stereo pair" or "the talk mic is mono" end },
  { id = "talk_kbps", sec = "devices", grp = "Talk mic", kind = "number", label = "What you send (kbit/s)", lo = 64, hi = 256,
    get = function() return select(3, require("liveaudio").mine()) end,
    set = function(_, v) require("liveaudio").set_mine(nil, nil, v); return "live audio sends " .. v .. " kbit/s" end },
  { id = "phone_auto", sec = "devices", grp = "Phone", kind = "bool", label = "Set up the phone's secure link by itself",
    help = "When a phone opens the Record page, StudioSync asks Tailscale for the https address its microphone needs, once a session.",
    get = function() return require("phonerec").auto_on() end,
    set = function(_, v) put(require("phonerec").AUTO_KEY, v and "" or "0"); return v and "the phone's secure link sets itself up" or "the phone's secure link waits for the Record page's button" end },
  -- Advanced
  { id = "all_actions", sec = "advanced", grp = "Advanced", kind = "bool", label = "Every StudioSync action in REAPER's Actions list",
    get = function() return band.all_actions() end,
    set = function(_, v)
      put("all actions", v and "1" or "")
      local listed, out = band.sync_actions(DIR)
      return string.format("the Actions list has %d StudioSync action(s) now%s", listed or 0, (out or 0) > 0 and (" (" .. out .. " taken out)") or "")
    end },
  { id = "show_advanced", sec = "advanced", grp = "Advanced", kind = "bool", label = "Show advanced controls (the Classic panel)",
    get = function() return ext("show advanced") == "1" end,
    set = function(_, v) put("show advanced", v and "1" or "0"); return v and "the Classic panel shows advanced controls" or "the Classic panel hides advanced controls" end },
  { id = "show_play", sec = "advanced", grp = "Advanced", kind = "bool", label = "Show the Play/Jam tab (Follow, the Classic panel)",
    get = function() return ext("show play") == "1" end,
    set = function(_, v) put("show play", v and "1" or ""); return v and "the Classic panel shows Play/Jam" or "the Classic panel hides Play/Jam" end },
  { id = "debug_report", sec = "advanced", grp = "Debug", kind = "button", label = "Save a debug report now",
    help = "This computer's report, log and errors into the studio's _debug folder.",
    get = function() return false end,
    set = function(c) return "debug report saved: " .. tostring(require("debugmode").write(c.cfg, c.proj, c.b)) end },
  -- Studio (owner and admins; the panel's Settings > Studio cards that are a switch or a choice)
  { id = "public_links", sec = "studio", grp = "Public links", kind = "bool", owner = true, label = "Public links (listening and guests)",
    help = "The owner only. It turns itself off after 6 hours, and off ends every public link and guest.",
    confirm_on = function() return require("audience").WARNING end,
    get = function() return require("audience").public_on() ~= nil end,
    set = function(c, v, sure) return require("audience").set_public(c.cfg, v, sure) end },
  { id = "ai", sec = "studio", grp = "Studio", kind = "bool", studio = true, label = "AI tools (each run asks first)",
    get = function(c) return groups().ai(c.cfg.root) end,
    set = function(c, v) groups().set_ai(c.cfg.root, v); return v and "AI tools are on for the studio" or "AI tools are off for the studio" end },
  { id = "live_audio", sec = "studio", grp = "Live audio", kind = "bool", studio = true, label = "Live audio",
    get = function(c) return groups().live_audio(c.cfg.root) end,
    set = function(c, v) groups().set_live_audio(c.cfg.root, v); return v and "live audio is on for the studio" or "live audio is off for the studio" end },
  { id = "live_hub", sec = "studio", grp = "Live audio", kind = "choice", studio = true, label = "The project's hub mixes it", choices = HUB,
    shown = function(c) return groups().live_audio(c.cfg.root) end,
    get = function(c) return pick(require("liveaudio").hub_from(c.cfg.root), HUB, 4) end,
    set = function(c, v) groups().set_live_hub(c.cfg.root, v ~= require("liveaudio").HUB_FROM and v or nil); return "live audio: the project's hub mixes it from " .. v .. " people (0: never)" end },
  { id = "direct", sec = "studio", grp = "Connection", kind = "bool", studio = true, label = "The direct link",
    get = function(c) return require("direct").enabled(c.cfg.root) end,
    set = function(c, v) groups().set_direct(c.cfg.root, v); return v and "the direct link is on for the studio" or "the direct link is off for the studio" end },
  { id = "nat", sec = "studio", grp = "Connection", kind = "bool", studio = true, label = "Connect without Tailscale too",
    get = function(c) return require("nat").enabled(c.cfg.root) end,
    set = function(c, v) groups().set_nat(c.cfg.root, v); return v and "the studio connects without Tailscale too" or "the studio connects only through Tailscale" end },
  { id = "tailscale_only", sec = "studio", grp = "Connection", kind = "bool", studio = true, label = "Sync only through Tailscale",
    confirm_on = function(c) local t = groups().tailnet(c.cfg.root); return "Sync only through Tailscale (" .. (t and t.name or "?") .. ")?\n\nAnyone in the studio who isn't on that Tailscale network stops syncing until they join it." end,
    shown = function(c) return groups().tailnet(c.cfg.root) ~= nil end,
    get = function(c) return groups().tailscale_only(c.cfg.root) end,
    set = function(c, v) groups().set_tailscale_only(c.cfg.root, v); return v and "the studio syncs only through Tailscale" or "the studio syncs however Syncthing finds everyone again" end },
  { id = "takes_to_lanes", sec = "studio", grp = "Takes", kind = "bool", studio = true, label = "Takes become lanes",
    get = function(c) return groups().takes_to_lanes(c.cfg.root) end,
    set = function(c, v) groups().set_takes_to_lanes(c.cfg.root, v); return v and "takes become lanes for the studio" or "takes stay takes for the studio" end },
  { id = "print_hops", sec = "studio", grp = "Takes", kind = "choice", studio = true, label = "Plug-in hand-overs for prints", choices = function() return require("prints").HOPS end,
    get = function(c) local p = require("prints"); local cap = p.hops_cap(groups().trusted(c.cfg.root).print_hops); for _, o in ipairs(p.HOPS) do if p.hops_cap(o[1]) == cap then return o[1] end end; return 2 end,
    set = function(c, v) groups().set_print_hops(c.cfg.root, v ~= 2 and v or nil); return "plug-in hand-overs for prints: " .. tostring(v) .. " for everyone in the studio" end },
  { id = "colour_parity", sec = "studio", grp = "Look", kind = "bool", studio = true, label = "Everyone sees the project's own colours",
    get = function(c) return groups().colour_parity(c.cfg.root) end,
    set = function(c, v) return require("colours").set_parity(c.cfg.root, v) end }, -- (on also shares this computer's colour settings, as the panel: rt-settings2)
  { id = "alerts", sec = "studio", grp = "Phone alerts", kind = "bool", studio = true, label = "Phone alerts (ntfy)",
    confirm_off = function() return "Turn phone alerts off for the studio?\n\nTurning them on again makes a new channel: everyone has to subscribe again." end,
    get = function(c) return require("alerts").channel(c.cfg.root) ~= nil end,
    set = function(c, v) require("alerts").set(c.cfg.root, v); return v and "phone alerts are on for the studio" or "phone alerts are off for the studio" end,
    note = function(c) local ch = require("alerts").channel(c.cfg.root); return ch and ("In the ntfy app, tap + and add this channel: " .. ch) or nil end },
  { id = "call", sec = "studio", grp = "Studio call", kind = "text", studio = true, label = "The studio's call link (Discord, Zoom, Meet)",
    valid = function(v) return v == "" or require("alerts").call_ok(v) end,
    get = function(c) return require("alerts").call_link(c.cfg.root) or "" end,
    set = function(c, v) require("alerts").set_call(c.cfg.root, v); return v == "" and "the studio's call link is gone" or "the studio's call link is set" end },
  { id = "debug", sec = "studio", grp = "Debug and updates", kind = "bool", studio = true, label = "Debug mode for everyone",
    get = function(c) return require("debugmode").on(c.cfg.root) == true end,
    set = function(c, v) groups().set_debug(c.cfg.root, v); return v and "debug mode is on for the studio" or "debug mode is off for the studio" end },
  { id = "folder_updates", sec = "studio", grp = "Debug and updates", kind = "bool", studio = true, label = "Everyone runs StudioSync from the studio's folder",
    get = function(c) return require("fromfolder").on(c.cfg.root) == true end,
    set = function(c, v) groups().set_folder_updates(c.cfg.root, v); return v and "the studio's computers run StudioSync from its folder" or "the studio's computers update StudioSync themselves again" end },
}

-- ---- WP6 of docs/rt/rt-parity.md: the panel's Settings rows the web view lacked (rt-settings2) -----------------------------------------------
-- Each goes through its module's own small getter and setter (the panel calls the same ones). Left out by James's decisions (rt-parity §5):
-- SonoBus and NINJAM settings, private live audio (SonoBus's server: D2), the panel's own themes and colours (D7). Prepare this project is
-- websettings.prep below (D4), drawn by health.js. Extra row fields here: kind "note" (words only: label_of), "buttons" (a button per choice,
-- labelled `label`, the choice's words beside it), "secret" (typed, never shown: the topic says only whether one is set); `input` (a text
-- row's kind of box: url, text, path); `may(c)` (who else may: the hub's own rule); `confirm(c, v)` (the page asks first for that value; refused
-- without `sure`); `ask` (a button whose question's yes or no is the value sent); `copy(c)`; `link` = { label, url }.
local function note_row(id, sec, grp, text_of, shown) return { id = id, sec = sec, grp = grp, kind = "note", label = "", label_of = text_of, shown = shown, get = function() return nil end } end
local function cm_label(c) return require("drive").name(c.cfg) end
local function cm_sum() return band.json_decode(reaper.GetExtState(band.SECTION, "cloud storage")) end
local LIMITS = { { 0, "No size limit" }, { 1, "1 GB limit" }, { 2, "2 GB limit" }, { 5, "5 GB limit" }, { 10, "10 GB limit" }, { 20, "20 GB limit" },
  { 50, "50 GB limit" }, { 100, "100 GB limit" }, { 200, "200 GB limit" } }
local function cloud_gb(c) local s = require("cloudmodes").settings_for(c.cfg.root); return s.limit_mb and math.floor(s.limit_mb / 1024) or 0 end
-- (a module's list read at load: a test standing a module in without it leaves those rows out, nothing else)
local function list_of(mod, key) local ok, v = pcall(function() return require(mod)[key] end); return ok and type(v) == "table" and v or {} end
local function prefs_rows(group, grp, shown)
  local out = {}
  for _, x in ipairs(list_of("sharedprefs", "PREFS")) do
    if x.group == group then
      local k = x[1]
      out[#out + 1] = { id = "sp_" .. k, sec = "studio", grp = grp, kind = "bool", studio = true, label = x[3], shown = shown,
        get = function(c) return require("sharedprefs").chosen(c.cfg.root)[k] ~= nil end,
        set = function(c, v) return require("sharedprefs").share(c.cfg.root, k, v) end,
        note = function(c) local v = require("sharedprefs").chosen(c.cfg.root)[k]; return v ~= nil and ("The studio's: " .. require("sharedprefs").words(k, v)) or nil end }
    end
  end
  out[#out + 1] = { id = "sp_mine" .. (group and ("_" .. group) or ""), sec = "studio", grp = grp, kind = "button", studio = true, label = "Use mine as the studio's",
    help = "The ticked preferences take this computer's own values (not the studio's that may be in force here).", shown = shown,
    get = function() return false end, set = function(c) return require("sharedprefs").use_mine(c.cfg.root, group) end }
  return out
end
local function parity_on(c) return groups().colour_parity(c.cfg.root) end
local function ai_on(c) return require("ai").studio_on(c.cfg.root) end
local function ts_nets() return require("services").tailscale_token_nets() end
local function here_net() return require("services").tailnet_now() end
local function drive_missing(c)
  local d = require("drive")
  return not d.root(c.cfg) and d.keep_on() and d.missing or nil
end
local function persona_get_ok() return reaper.APIExists("ReaPack_AddSetRepository") end
local MORE = {
  -- This computer > Sync: full-quality copy, MIDI view
  { after = "live_set", id = "double_copy", sec = "computer", grp = "Sync", kind = "bool", label = "Keep a full-quality copy of my part while we jam or play live",
    help = "Your armed tracks, lossless on this computer while you jam or play live; each part goes into the song, lined up, when the jam stops.",
    get = function() return require("double").on() end,
    set = function(_, v) require("double").set(v); return v and "full-quality copy: on for this computer" or "full-quality copy: off for this computer" end,
    note = function() local l = require("double").status_lines(); return #l > 0 and table.concat(l, " · ") or nil end },
  { id = "midi_view", sec = "computer", grp = "Sync", kind = "bool", label = "Open collaborators' MIDI edits as they happen",
    help = "Someone's change to a MIDI part opens in the MIDI editor with the notes they changed selected. A MIDI editor you opened yourself is left alone.",
    get = function() return require("midiview").on() end,
    set = function(_, v) require("midiview").set(v); return v and "collaborators' MIDI edits open as they happen here" or "collaborators' MIDI edits no longer open by themselves here" end },
  -- This computer > Prints
  note_row("prints_bg", "computer", "Prints", function() return (require("prints").bg_words()) end, function() return require("prints").bg_words() ~= nil end),
  { id = "prints_retry", sec = "computer", grp = "Prints", kind = "button", label = "Try in the background again",
    help = "Starts the hidden second REAPER again for the next print. Each failure is in the log.",
    shown = function() return select(2, require("prints").bg_words()) == true end,
    get = function() return false end, set = function() require("prints").bg_retry(); return "prints: the background renderer gets another go with the next print" end },
  { id = "print_here", sec = "computer", grp = "Prints", kind = "button", label = "Print selected tracks here",
    help = "Their prints are rendered here, with your plug-ins, whoever changes them, while you're in the project and have every plug-in they play through.",
    shown = function(c) return c.b ~= nil and c.b.song ~= nil and c.proj ~= nil end,
    get = function() return false end, set = function(c) return require("prints").print_here(c.cfg, c.b, c.proj) end },
  { id = "print_stop", sec = "computer", grp = "Prints", kind = "button", label = "Stop printing them",
    shown = function(c) return c.b ~= nil and c.b.song ~= nil and #require("prints").mine_printing(c.cfg, c.b) > 0 end,
    note = function(c) return "You print: " .. table.concat(require("prints").mine_printing(c.cfg, c.b), ", ") end,
    get = function() return false end, set = function(c) return require("prints").stop_printing(c.cfg, c.b) end },
  -- This computer > Track colours (people.track_options)
  note_row("track_parity", "computer", "Track colours you see", function() return "Colour parity is on in this studio: every computer shows the project's own colours. " ..
    "Who's working shows in Who's here and in claim regions, not on the tracks." end, parity_on),
  { id = "track_mode", sec = "computer", grp = "Track colours you see", kind = "choice", label = "Tracks show",
    choices = function() local out = {}; for _, m in ipairs(require("people").MODES) do out[#out + 1] = { m[1], m[2] } end; return out end,
    help = "Your view, in every project and studio on this computer. Nobody else's colours change.",
    shown = function(c) return not parity_on(c) end,
    get = function() return require("people").mode() end,
    set = function(_, v) require("people").set_mode(v); return "tracks show " .. v .. " colours on this computer" end },
  { id = "track_working", sec = "computer", grp = "Track colours you see", kind = "bool", label = "Show who's working",
    shown = function(c) return not parity_on(c) and require("people").mode() == "band" end,
    get = function() return require("people").shows("working") end,
    set = function(_, v) require("people").set_shows("working", v); return v and "tracks show who's working on them" or "tracks don't show who's working" end },
  { id = "track_new", sec = "computer", grp = "Track colours you see", kind = "bool", label = "Show what's new",
    shown = function(c) return not parity_on(c) and require("people").mode() == "band" end,
    get = function() return require("people").shows("new") end,
    set = function(_, v) require("people").set_shows("new", v); return v and "tracks show what's new" or "tracks don't show what's new" end },
  -- This computer > Cloud copy (the panel's Options > Cloud copy)
  { id = "drive_service", sec = "computer", grp = "Cloud copy", kind = "choice", label = "Cloud drive",
    choices = function() local out = { { "", "Whichever is here" } }; for _, s in ipairs(require("drive").SERVICES) do out[#out + 1] = { s[1], s[2] } end; return out end,
    help = "The cloud drive the studio's copy lives in, with its desktop app installed and signed in. Everyone uses the one the studio's owner shared it in.",
    get = function() return require("drive").service() end,
    set = function(_, v) return require("drive").set_service(v) end },
  { id = "drive_keep", sec = "computer", grp = "Cloud copy", kind = "bool", label = "Keep the studio's copy in the cloud drive",
    get = function() return require("drive").keep_on() end,
    set = function(_, v) return require("drive").set_keep(v) end,
    note = function(c)
      local d = require("drive")
      if not d.keep_on() then return "Off on this computer: no cloud copy here, and studios you start get no cloud folder." end
      local r = d.root(c.cfg)
      return r and ("Copies to " .. d.name(c.cfg) .. ": " .. (r:match("GoogleDrive%-([^/]+)/") or r:match("^(%a:)") or r)) or nil
    end },
  -- (only while this computer keeps the copy: with it off, drive.wanted() is false whatever this says, so a switch here could never turn on.
  -- Live check wcset on the laptop, 0.66.9)
  { id = "drive_make", sec = "computer", grp = "Cloud copy", kind = "bool", label = "Make a cloud folder for each studio I start",
    shown = function() return require("drive").keep_on() end,
    get = function() return require("drive").wanted() end,
    set = function(_, v) return require("drive").set_make(v) end },
  note_row("drive_missing", "computer", "Cloud copy", function(c)
    local d, folder = require("drive"), band.info(c.cfg.root).drive
    return "No " .. folder .. " folder in " .. tostring(drive_missing(c)) .. ". " .. d.share_hint(c.cfg, folder) .. " You started this studio? Make a folder called " ..
      folder .. " there and share it with everyone, able to edit."
  end, function(c) return drive_missing(c) ~= nil end),
  { id = "drive_make_now", sec = "computer", grp = "Cloud copy", kind = "button", owner = true, label = "Make it now",
    shown = function(c) return drive_missing(c) ~= nil end,
    get = function() return false end, set = function(c) return require("drive").make_now(c.cfg) end },
  -- This computer > ReaPersona (the panel's You card)
  { id = "persona_open", sec = "computer", grp = "Coming from another DAW?", kind = "button", label = "Open ReaPersona",
    help = "ReaPersona makes REAPER's shortcuts, mouse and look feel like the app you know. Free, by the same people; switch back to plain REAPER any time.",
    shown = function() return require("tools").persona_file() ~= nil end,
    get = function() return false end, set = function() return require("tools").open_persona() end },
  { id = "persona_get", sec = "computer", grp = "Coming from another DAW?", kind = "button", label = "Get ReaPersona",
    help = "ReaPersona makes REAPER feel like the app you know (Pro Tools, Logic, Ableton, FL Studio and more), through ReaPack like StudioSync.",
    shown = function() return require("tools").persona_file() == nil and persona_get_ok() end,
    get = function() return false end, set = function() return require("tools").get_persona() end },
  note_row("persona_note", "computer", "Coming from another DAW?", function() return "ReaPersona (REAPER that feels like your old app) comes through ReaPack: install ReaPack first (reapack.com)." end,
    function() return require("tools").persona_file() == nil and not persona_get_ok() end),
  -- This computer > AI tools (the panel's Studio > AI card, this computer's half: only while the studio has AI on)
  { id = "ai_phone_yes", sec = "computer", grp = "AI tools on this computer", kind = "bool", label = "A yes from a phone counts here",
    help = "Off: a run that starts on this computer needs a yes here. On: a phone or another device in the studio can say yes too.",
    shown = ai_on, get = function() return require("ai").conf().phone_yes end,
    set = function(_, v) require("ai").set_conf("phone_yes", v); return v and "AI: a yes from a phone counts on this computer" or "AI: only a yes on this computer counts" end },
  -- Studio > Cloud storage (lib/cloudmodes.lua; shown where this computer has the studio's cloud copy, as the panel)
  { id = "cloud_mode", sec = "studio", grp = "Cloud storage", kind = "choice", studio = true, label = "The cloud copy keeps",
    choices = function() local out = {}; for _, m in ipairs(require("cloudmodes").MODES) do out[#out + 1] = { m[1], m[2] } end; return out end,
    help = "Smaller modes never touch anyone's computer: only the cloud copy holds less.",
    shown = function(c) return require("drive").root(c.cfg) ~= nil end,
    get = function(c) return require("cloudmodes").settings_for(c.cfg.root).mode end,
    confirm = function(c, v)
      local cm = require("cloudmodes")
      local s = cm.settings_for(c.cfg.root)
      if not cm.RANK[v] or cm.RANK[v] >= cm.RANK[s.mode] then return nil end
      local name, label = ({ essentials = "Essentials", standard = "Standard" })[v] or v, cm_label(c)
      return "Keep " .. name .. " in the cloud copy?\n\n" .. (cm.drop_words(cm_sum(), v, label) or ("The files " .. name .. " leaves out go from the " .. label ..
        " copy (to its trash, kept there about 30 days). Nothing on anyone's computer is touched."))
    end,
    set = function(c, v)
      local cm = require("cloudmodes")
      local s = cm.settings_for(c.cfg.root)
      cm.set(c.cfg.root, { mode = v, days = s.days, limit_mb = s.limit_mb })
      return "the cloud copy now keeps " .. v .. ": what it leaves out goes from the cloud copy only"
    end },
  { id = "cloud_days", sec = "studio", grp = "Cloud storage", kind = "number", studio = true, label = "Days of history", lo = 1, hi = 90,
    shown = function(c) return require("drive").root(c.cfg) ~= nil and require("cloudmodes").settings_for(c.cfg.root).mode == "standard" end,
    get = function(c) return require("cloudmodes").settings_for(c.cfg.root).days end,
    set = function(c, v)
      local cm = require("cloudmodes")
      local s = cm.settings_for(c.cfg.root)
      cm.set(c.cfg.root, { mode = s.mode, days = v, limit_mb = s.limit_mb })
      return "the cloud copy keeps " .. v .. " days of history (Standard)"
    end },
  { id = "cloud_limit", sec = "studio", grp = "Cloud storage", kind = "choice", studio = true, label = "Size limit", choices = LIMITS,
    help = "Past this, the oldest files that aren't essential go from the cloud copy first. Essentials are never removed.",
    shown = function(c) return require("drive").root(c.cfg) ~= nil end,
    get = function(c) local gb = cloud_gb(c); for _, o in ipairs(LIMITS) do if o[1] == gb then return gb end end; return 0 end,
    confirm = function(c, v)
      local now = cloud_gb(c)
      if not (v > 0 and (now == 0 or v < now)) then return nil end
      local label = cm_label(c)
      return "Limit the " .. label .. " copy to " .. v .. " GB?\n\n" .. (require("cloudmodes").limit_words(cm_sum(), v * 1024, label) or ("Past it, the oldest files that aren't essential go from the " ..
        label .. " copy (to its trash, kept there about 30 days). Essentials are never removed. Nothing on anyone's computer is touched."))
    end,
    set = function(c, v)
      local cm = require("cloudmodes")
      local s = cm.settings_for(c.cfg.root)
      cm.set(c.cfg.root, { mode = s.mode, days = s.days, limit_mb = v > 0 and v * 1024 or nil })
      return "the cloud copy's size limit: " .. (v > 0 and (v .. " GB") or "none")
    end },
  note_row("cloud_readout", "studio", "Cloud storage", function(c)
    local row = require("cloudmodes").health_row(cm_sum(), cm_label(c))
    return row and row[5] or "Sizes show after Live sync's next look at the cloud copy (every 10 minutes)."
  end, function(c) return require("drive").root(c.cfg) ~= nil end),
  -- Studio > Shared controllers, Shared preferences, presets and small content
  { id = "controllers", sec = "studio", grp = "Shared controllers", kind = "bool", studio = true, label = "Shared controllers",
    help = "A fader, pan, mute or plug-in knob moved on any computer moves on everyone's within ~50 ms; only what that person may change.",
    get = function(c) return require("controllers").on(c.cfg.root) end,
    set = function(c, v) return require("controllers").set(c.cfg.root, v) end },
}
for _, r in ipairs(prefs_rows(nil, "Shared preferences")) do MORE[#MORE + 1] = r end
MORE[#MORE + 1] = { id = "content", sec = "studio", grp = "Presets and small content", kind = "bool", studio = true, label = "Send presets and small content",
  help = "A preset, impulse response or capture a project's plug-in loads goes to the bandmates who lack it. Small files only; never a program or a paid library's.",
  get = function(c) return require("content").on(c.cfg.root) end,
  set = function(c, v)
    require("content").set(c.cfg.root, v)
    return v and "presets and small content go to bandmates who need them again" or "presets and small content stay on each computer from now on"
  end }
-- Studio > Hub (lib/hub.lua)
MORE[#MORE + 1] = { id = "hub_pref", sec = "studio", grp = "Hub", kind = "choice", studio = true, label = "Preferred studio hub",
  choices = function(c) local out = { { "", "None: the computer online longest" } }; for _, n in ipairs(require("hub").members(c.cfg.root)) do out[#out + 1] = { n, n } end; return out end,
  help = "Usually the computer that's on most, with the best connection. Nothing depends on a hub: with none online, everyone still syncs.",
  get = function(c) return require("hub").pref(c.cfg.root) or "" end,
  set = function(c, v) return require("hub").set_pref(c.cfg.root, v ~= "" and v or nil) end }
MORE[#MORE + 1] = { id = "hub_song", sec = "studio", grp = "Hub", kind = "choice", label = "This project's hub",
  label_of = function(c) return "'" .. c.b.song .. "' hub" end,
  may = function(c) return require("hub").may_hand(c.cfg, c.b.song, c.cfg.user) end,
  may_why = "only whoever shared the project, its hub, the owner or an admin can hand it on",
  choices = function(c) local out = {}; for _, n in ipairs(require("hub").members(c.cfg.root)) do out[#out + 1] = { n, n } end; return out end,
  help = "Hands the project's hub on for good; with that computer offline, the studio hub stands in.",
  shown = function(c) return c.b ~= nil and type(c.b.song) == "string" end,
  get = function(c) return (require("hub").home(c.cfg, c.b.song)) end,
  note = function(c) local _, _, refused = require("hub").home(c.cfg, c.b.song); return refused and #refused > 0 and ("A handover in " .. table.concat(refused, ", ") .. "'s name came from another computer, so it doesn't count.") or nil end,
  set = function(c, v)
    local ok, why = require("hub").hand_song(c.cfg, c.b.song, v)
    return ok and ("'" .. c.b.song .. "': its hub is " .. v .. "'s computer from now on") or nil, why
  end }
-- Studio > Look: colour parity's colour preferences and the theme's colour settings (lib/colours.lua parity_ui)
local look = prefs_rows("colour", "Look", parity_on)
look[1].after = "colour_parity"
for _, r in ipairs(look) do MORE[#MORE + 1] = r end
MORE[#MORE + 1] = { id = "parity_share", sec = "studio", grp = "Look", kind = "button", studio = true, label = "Share this computer's colour settings",
  shown = function(c)
    if not parity_on(c) then return false end
    local chosen = require("sharedprefs").chosen(c.cfg.root)
    for _, x in ipairs(require("sharedprefs").PREFS) do if x.group == "colour" and chosen[x[1]] ~= nil then return false end end
    return true
  end,
  get = function() return false end, set = function(c) return require("colours").share_mine(c.cfg.root) end }
MORE[#MORE + 1] = note_row("theme_note", "studio", "Look", function(c) return require("colours").theme_words(c.cfg.root) end,
  function(c) return parity_on(c) and require("colours").theme_words(c.cfg.root) ~= nil end)
MORE[#MORE + 1] = { id = "theme_share", sec = "studio", grp = "Look", kind = "button", studio = true, label = "Share my theme's colour settings",
  help = "Tint strengths and coloured track names from your theme's own settings, for those on the same theme. The theme itself stays each person's own.",
  shown = parity_on, get = function() return false end, set = function(c) return require("colours").share_theme(c.cfg.root, true) end }
MORE[#MORE + 1] = { id = "theme_stop", sec = "studio", grp = "Look", kind = "button", studio = true, label = "Stop sharing the theme's colour settings",
  shown = function(c) return parity_on(c) and require("colours").theme_words(c.cfg.root) ~= nil end,
  get = function() return false end, set = function(c) return require("colours").share_theme(c.cfg.root, false) end }
-- Studio > Connection: Use <network> for this studio (the panel's Sync through Tailscale card)
MORE[#MORE + 1] = { after = "tailscale_only", id = "use_net", sec = "studio", grp = "Connection", kind = "button", studio = true, label = "Use this Tailscale network for this studio",
  label_of = function() return "Use " .. tostring((here_net())) .. " for this studio" end,
  help = "The studio's guests, private links and listening page use its network, and with Sync only through Tailscale on, so does its file sharing.",
  shown = function(c) local name, here = here_net(); local t = groups().tailnet(c.cfg.root); return name ~= nil and here ~= nil and (not t or t.suffix ~= here) end,
  confirm_on = function(c)
    local t = groups().tailnet(c.cfg.root)
    if not t then return nil end
    local name, on = here_net(), groups().tailscale_only(c.cfg.root)
    return "This studio uses the Tailscale network " .. t.name .. " now. Move it to " .. tostring(name) .. "?\n\nEveryone then needs Tailscale signed in to " .. tostring(name) ..
      " for this studio: Health offers them the switch." .. (on and "\nSync only through Tailscale stays on, so whoever isn't on it stops syncing this studio until they switch." or "") ..
      "\nA listening page set up on " .. t.name .. " needs setting up again here."
  end,
  get = function() return false end,
  set = function(c)
    local name = here_net()
    if not groups().set_tailnet(c.cfg.root) then return nil, "Tailscale isn't on here" end
    return "this studio uses the Tailscale network " .. tostring(name) .. " from now" .. (groups().tailscale_only(c.cfg.root) and ": it syncs only through it" or "")
  end }
-- Studio > Phone alerts: Send a test (anyone, as the panel); Debug: Open the _debug folder (this computer's)
MORE[#MORE + 1] = { after = "alerts", id = "alerts_test", sec = "studio", grp = "Phone alerts", kind = "button", label = "Send a test",
  shown = function(c) return require("alerts").channel(c.cfg.root) ~= nil end,
  get = function() return false end, set = function(c) return require("alerts").test(c.cfg) end }
MORE[#MORE + 1] = { after = "debug", id = "debug_folder", sec = "studio", grp = "Debug and updates", kind = "button", label = "Open the _debug folder",
  get = function() return false end,
  set = function(c) local d = c.cfg.root .. "/_debug"; reaper.RecursiveCreateDirectory(d, 0); band.open_url(d); return "opened the studio's _debug folder" end }
-- Advanced: Keep selected tracks local; Recording latency (lib/calibrate.lua); Tailscale's access token and tags (lib/services.lua)
MORE[#MORE + 1] = { after = "all_actions", id = "keep_local", sec = "advanced", grp = "Advanced", kind = "button", label = "Keep selected tracks local",
  help = "New tracks of your own that never go to the others (a reference mix, a guide, a scratch idea). Pressed again with only such tracks selected, it shares them.",
  shown = function(c) return c.b ~= nil and c.proj ~= nil end,
  get = function() return false end,
  set = function(c)
    local words, tell = require("paneldo").keep_local_words(c.proj)
    if not words and tell then return nil, tell end
    return (words or "nothing changed") .. (tell and (". " .. tell) or "")
  end }
MORE[#MORE + 1] = note_row("latency_note", "advanced", "Recording latency", function()
  local m = require("calibrate").model()
  return (m.name and ("This interface: " .. m.name) or "REAPER's audio device isn't running.") .. (m.running and " Measuring…" or "") ..
    (m.said and (" " .. m.said) or "") .. (m.last and (" " .. m.last) or "")
end)
MORE[#MORE + 1] = { id = "latency_input", sec = "advanced", grp = "Recording latency", kind = "number", label = "The input it comes back on", lo = 1, hi = 64,
  help = "Loop an output to an input with a cable (or hold a mic to a speaker); three short bursts play through the master's outputs.",
  get = function() return require("calibrate").model().input end,
  set = function(_, v) require("calibrate").set_input(v); return "recording latency: the bursts come back on input " .. v end }
MORE[#MORE + 1] = { id = "latency_measure", sec = "advanced", grp = "Recording latency", kind = "button", label = "Measure my latency",
  confirm_on = function() return require("calibrate").LOUD end,
  shown = function() return not require("calibrate").running() end,
  get = function() return false end,
  set = function()
    local cal = require("calibrate")
    local ok, why = cal.measure_now(cal.model().input)
    return ok and "recording latency: measuring (the bursts play now)" or nil, why
  end }
MORE[#MORE + 1] = { id = "latency_forget", sec = "advanced", grp = "Recording latency", kind = "buttons", label = "Forget",
  help = "StudioSync stops setting REAPER's input offset for that interface.",
  choices = function()
    local out, fix = {}, nil
    for _, e in ipairs(require("calibrate").model().list) do out[#out + 1] = { e.key, e.text }; fix = fix or e.fix end
    return out, fix
  end,
  shown = function() return #require("calibrate").model().list > 0 end,
  get = function() return nil end,
  set = function(_, v) require("calibrate").forget(v); return "recording latency: forgot " .. tostring(v) end }
MORE[#MORE + 1] = { id = "ts_tokens", sec = "advanced", grp = "Tailscale", kind = "buttons", label = "Forget",
  help = "Each token is kept for the Tailscale network it belongs to, on this computer only.",
  choices = function()
    local here, out = select(2, here_net()), {}
    for _, n in ipairs(ts_nets()) do
      out[#out + 1] = { n, n == "" and "Access token saved (StudioSync checks which network it's for the first time it's used)" or
        ("Access token for " .. n .. (n == here and " (this computer is on it)" or "")) }
    end
    return out
  end,
  shown = function() return #ts_nets() > 0 end,
  get = function() return nil end,
  set = function(_, v) return require("services").token_forget(v) end }
MORE[#MORE + 1] = { id = "ts_add", sec = "advanced", grp = "Tailscale", kind = "secret", label = "Add a token (tskey-api-…)",
  link = { label = "Make a token", url = "https://login.tailscale.com/admin/settings/keys" },
  help = "Run the studio's Tailscale network? An access token lets StudioSync put guests on it and set up its tags. Tailscale's Keys page: Generate access token, then paste it here.",
  get = function() return require("services").has_token_for(select(2, here_net())) end,
  set = function(_, v) return require("services").token_add(v) end }
MORE[#MORE + 1] = { id = "ts_tags", sec = "advanced", grp = "Tailscale", kind = "button", label = "Set up the tags",
  ask = function() return require("services").TAGS_ASK end,
  help = "Adds StudioSync's tag lines to the Tailscale network's policy, on the network this computer is on now, with that network's token.",
  shown = function() return #ts_nets() > 0 end,
  get = function() return false end,
  set = function(_, v) return require("services").setup_tags(v == true) end }
-- (AI tool paths: one text row each, from ai.FIELDS)
for _, fd in ipairs(list_of("ai", "FIELDS")) do
  local k = fd[1]
  MORE[#MORE + 1] = { id = "ai_" .. k, sec = "computer", grp = "AI tools on this computer", kind = "text", input = k == "url" and "url" or k == "model" and "text" or "path",
    label = fd[2], shown = function(c) return ai_on(c) and require("ai").key_shown(k) end,
    valid = function(v) return require("ai").conf_ok(k, v) ~= nil, select(2, require("ai").conf_ok(k, v)) end,
    -- (an address's name and password never go in the topic: ai.redact)
    get = function() local v = require("ai").conf()[k] or ""; return k == "url" and v:find("@", 1, true) and require("ai").redact(v) or v end,
    set = function(_, v) require("ai").set_conf(k, (require("ai").conf_ok(k, v))); return "AI on this computer: " .. fd[2]:gsub(",.*$", "") .. (v == "" and " cleared" or " set") end }
end
-- Into the list: each after its `after` row, or after the one before it.
do
  local at
  for _, r in ipairs(MORE) do
    r.wp = 6
    if r.after then for i, x in ipairs(websettings.ROWS) do if x.id == r.after then at = i end end end
    if not at then at = #websettings.ROWS end
    -- (no `after`: right behind the last one placed, unless it starts a group of its own: then at the end of its section)
    if not r.after and websettings.ROWS[at].grp ~= r.grp then
      local last
      for i, x in ipairs(websettings.ROWS) do if x.sec == r.sec then last = i end end
      at = last or #websettings.ROWS
    end
    table.insert(websettings.ROWS, at + 1, r)
    at = at + 1
    r.after = nil
  end
end
local BY = {}
for _, r in ipairs(websettings.ROWS) do BY[r.id] = r end

-- Who's this: role in the studio ("owner", "admin", "member", "open"). -> may (change studio rows), owner.
local function rights(cfg)
  local ok, role = pcall(function() return groups().role(cfg.root, cfg.user) end)
  role = ok and role or "member"
  return role ~= "member", role == "owner" or role == "open", role
end

-- c: { proj, cfg, b }. -> the topic. Each row's get / shown is pcall'd: one module's trouble leaves the others.
function websettings.model(c, now)
  local may, owner, role = rights(c.cfg)
  local rows = {}
  for _, r in ipairs(websettings.ROWS) do
    local okshow, show = true, true
    if r.shown then okshow, show = pcall(r.shown, c) end
    if okshow and show then
      local ok, v = pcall(r.get, c)
      local okm, mine = true, true
      if r.may then okm, mine = pcall(r.may, c) end
      local row = { id = r.id, sec = r.sec, grp = r.grp, kind = r.kind, label = r.label, help = r.help, lo = r.lo, hi = r.hi, input = r.input,
        ask = type(r.ask) == "function" and select(2, pcall(r.ask, c)) or r.ask, link = r.link, may = (not r.studio or may) and (not r.owner or owner) and (okm and mine == true) or nil }
      if r.label_of then local okl, l = pcall(r.label_of, c); row.label = okl and type(l) == "string" and l or row.label end
      if r.kind == "secret" then row.value = ok and v == true or nil -- (whether one is set: never what it is)
      elseif ok then row.value = v else row.error = "couldn't be read here" end
      if type(r.choices) == "function" then
        local okc, list, note, fix = pcall(r.choices, c)
        if okc then row.choices, row.note, row.fix = list, note, fix end
      else row.choices = r.choices end
      if r.note then local okn, n = pcall(r.note, c); if okn and n then row.note = n end end
      if r.copy then local okc, t = pcall(r.copy, c); row.copy = okc and t or nil end
      if r.confirm_on then local okc, t = pcall(r.confirm_on, c); row.confirm_on = okc and t or nil end
      if r.confirm_off then local okc, t = pcall(r.confirm_off, c); row.confirm_off = okc and t or nil end
      if r.confirm then -- (each value that asks first: the page shows the words before it sends `sure`)
        local asks = {}
        for _, o in ipairs(row.choices or { { true } }) do
          local okc, t = pcall(r.confirm, c, o[1])
          if okc and t then asks[#asks + 1] = { o[1], t } end
        end
        row.asks = #asks > 0 and asks or nil
      end
      rows[#rows + 1] = row
    end
  end
  local m = { v = 1, user = c.cfg.user, studio = band.info(c.cfg.root).name, role = role, may = may or nil, owner = owner or nil, rows = rows }
  local okp, computers = pcall(require("persons").computers, c.cfg.root, c.cfg.user)
  m.computers = okp and computers or {}
  local okt, ts = pcall(require("services").my_tailscale_name)
  m.tailnet = okt and ts or nil
  if (now or 0) < S.phone then
    local url, why = require("webui").phone_link(c.cfg)
    m.phone = url or nil
    m.phone_why = not url and why or nil
  end
  m.said = S.said
  m.prep = websettings.prep_model(c)
  return m
end

-- Prepare this project (decision D4: StudioSync - Prepare session.lua's checklist as a Health page; lib/prep.lua does the work, as it did
-- there). p: "scan" (look at the project in front: what it would change) | { apply = { key, ... } } (the ticked rows: a backup copy first, then
-- one undo) | "close". Only from this computer's page (websettings.action checked). -> words for the log, or nil.
websettings.PREP_FOR = 600 -- seconds a scan stands for its Continue (scanned again after)
function websettings.prep(c, p, said)
  local prep = require("prep")
  if p == "close" then S.prep = nil; S.at = -math.huge; return end
  if not c.proj then return said("Prepare this project: no project is open here", true) end
  if c.b and c.b.role == "solo" then return said("Prepare this project: this is a Solo edit copy; prepare the project itself, not the copy", true) end
  if p == "scan" then
    local ok, rows = pcall(prep.scan, c.proj, c.cfg, c.b)
    if not ok then return said("Prepare this project couldn't look at the project: " .. tostring(rows), true) end
    S.prep = { proj = c.proj, rows = rows, at = reaper.time_precise() }
    S.at = -math.huge
    return
  end
  local keys = type(p) == "table" and type(p.apply) == "table" and p.apply
  local st = S.prep
  if not keys or #keys > 100 then return said("Prepare this project: the page asked for something it doesn't do", true) end
  if not st or st.proj ~= c.proj or st.done or reaper.time_precise() - st.at > websettings.PREP_FOR then
    return said("Prepare this project: look at the project again first (it changed, or that was a while ago)", true)
  end
  local want = {}
  for _, k in ipairs(keys) do if type(k) == "string" then want[k] = true end end
  local any = false
  for _, r in ipairs(st.rows) do
    r.on = r.todo ~= nil and want[r.key] == true
    any = any or r.on
  end
  if not any then return said("Prepare this project: nothing ticked, nothing changed", true) end
  local ok, res = pcall(prep.apply, c.proj, c.cfg, c.b, st.rows, DIR)
  st.done = ok and res or { "Stopped: " .. tostring(res) }
  for _, l in ipairs(st.done) do band.log("prepare: " .. tostring(l)) end
  S.at = -math.huge
  return said("Prepare this project: " .. (ok and "done" or "stopped") .. " (" .. #st.done .. " line(s) in the log)", not ok)
end
function websettings.prep_model(c)
  local st = S.prep
  if not st or st.proj ~= c.proj then return nil end
  local rows = {}
  for _, r in ipairs(st.rows) do rows[#rows + 1] = { key = tostring(r.key), title = tostring(r.title), detail = tostring(r.detail or ""), todo = r.todo ~= nil, on = r.on ~= false } end
  return { rows = rows, shared = c.b ~= nil and c.b.song ~= nil or nil, done = st.done }
end

-- Is v right for row r? -> the value to set (a number clamped and whole), or nil and why. Pure but for a text row's own check.
function websettings.check(r, v, c)
  if r.kind == "bool" or r.kind == "button" then
    if type(v) ~= "boolean" then return nil, "not a yes or no" end
    return v
  elseif r.kind == "choice" or r.kind == "buttons" then
    local list = r.choices
    if type(list) == "function" then list = select(1, list(c)) end
    for _, o in ipairs(list or {}) do if o[1] == v then return o[1] end end
    return nil, "not one of its choices"
  elseif r.kind == "number" then
    v = tonumber(v)
    if not v or v ~= v then return nil, "not a number" end
    return math.max(r.lo, math.min(r.hi, math.floor(v + 0.5)))
  elseif r.kind == "text" or r.kind == "secret" then
    if type(v) ~= "string" or #v > websettings.TEXT_MAX then return nil, "too long" end
    v = v:match("^%s*(.-)%s*$")
    if r.valid then
      local ok, why = r.valid(v)
      if not ok then return nil, why or "that isn't a plain https:// link" end
    end
    return v
  end
  return nil, r.kind == "note" and "nothing to change" or "unknown"
end

-- a: the page's { want } | { set = { id, value, sure } } | { computer = { user, on } } | { phone = true }; here: the page is on this
-- computer (StudioSync_WebUIPollHere). -> words for the log, or nil.
function websettings.action(c, a, here, now)
  if type(a) ~= "table" then return end
  if a.want then S.want, S.at = now + websettings.WANT_FOR, -math.huge end
  local function said(text, bad) S.said = { text = text, bad = bad or nil, at = os.time() }; S.at = -math.huge; return text end
  if a.set == nil and a.computer == nil and a.phone == nil and a.prep == nil then return end
  -- (decision 4: a phone, or any other device, changes nothing here; the page shows these read only there)
  if not here then return said("the web page's settings change was refused: only from this computer's own page (not a phone or another device)", true) end
  if a.phone then S.phone = now + websettings.PHONE_FOR; S.at = -math.huge; return end
  if a.prep ~= nil then return websettings.prep(c, a.prep, said) end
  if type(a.computer) == "table" then
    local ok, w, why = pcall(require("persons").set, c.cfg.root, a.computer.user, a.computer.on == true)
    if not ok then return said("Your computers couldn't be changed: " .. tostring(w), true) end
    return w and said(w) or said("Your computers wasn't changed: " .. tostring(why), true)
  end
  local s = a.set
  local r = type(s) == "table" and type(s.id) == "string" and BY[s.id]
  if not r then return said("the web page asked for a setting StudioSync doesn't know: left alone", true) end
  local may, owner = rights(c.cfg)
  if r.owner and not owner then return said(r.label .. ": only the studio's owner can change that", true) end
  if r.studio and not may then return said(r.label .. ": only the studio's owner or an admin can change that", true) end
  if r.shown then -- (a row the page isn't offered now isn't taken either: Make a cloud folder with no copy kept here. wcset, 0.66.9)
    local oks, show = pcall(r.shown, c)
    if not (oks and show) then return said(r.label .. ": not offered on this computer now", true) end
  end
  if r.may then
    local okm, mine = pcall(r.may, c)
    if not (okm and mine == true) then return said(r.label .. ": " .. (r.may_why or "not yours to change"), true) end
  end
  local v, why = websettings.check(r, s.value, c)
  if v == nil then return said(r.label .. ": not changed (" .. tostring(why) .. ")", true) end
  local asks = r.confirm and select(2, pcall(r.confirm, c, v))
  -- (confirm_on is a function giving words, or nil when this time there's nothing to ask: Use <network> with no network yet)
  local on_asks = r.confirm_on and v == true and (select(2, pcall(r.confirm_on, c)) or nil)
  if (on_asks or r.confirm_off and v == false or asks) and s.sure ~= true then return said(r.label .. ": not changed (it needs a yes first)", true) end
  local ok, w, bad = pcall(r.set, c, v, s.sure == true)
  if not ok then return said(r.label .. ": couldn't be changed: " .. tostring(w), true) end
  if not w then return said(r.label .. ": not changed: " .. tostring(bad), true) end
  return said(w)
end

function websettings.tick(c, publish, now)
  if S.want <= now or now - S.at < websettings.EVERY then return end
  S.at = now
  publish("settings", websettings.model(c, now))
end

function websettings._reset() S = { want = -math.huge, at = -math.huge, phone = -math.huge, said = nil, prep = nil } end
return websettings
