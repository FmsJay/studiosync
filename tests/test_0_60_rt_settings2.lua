-- Settings leftovers in the web view (rt-settings2: WP6 of docs/rt/rt-parity.md). Covers lib/websettings.lua's WP6 rows: each row's get and set
-- through its own module (the one the panel calls too), the owner/admin rule (and the hub's own rule, and the owner-only Make it now), rows
-- that ask first (a smaller cloud mode, a lower size limit, Use <network>, Measure my latency) refused without a yes, a page on another device
-- refused for every one, and no secret on the topic (the Tailscale access token, an AI address's password, the studio's secret): a page learns
-- only whether a token is set. Also Prepare this project (lib/prep.lua through websettings.prep), Log Clear (lib/weblog.lua), the panel's
-- module calls, and the pages' hooks. No REAPER: a stand-in. Lupa, repo root.
package.path = "lib/?.lua;" .. package.path
local clock, ext, files, cfgvars = 1000, {}, {}, { deffadelen = 0.01, deffadeshape = 1, tinttcp = 3 }
local selected, sws = {}, true
reaper = setmetatable({
  time_precise = function() return clock end,
  GetOS = function() return "Win64" end,
  GetAppVersion = function() return "7.27/win64" end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  HasExtState = function(s, k) return ext[s .. "/" .. k] ~= nil end,
  GetResourcePath = function() return "C:/res" end,
  RecursiveCreateDirectory = function() return 1 end,
  APIExists = function(n) return n == "ReaPack_AddSetRepository" end,
  file_exists = function(p) return files[p] == true end,
  EnumerateSubdirectories = function() return nil end,
  EnumerateFiles = function() return nil end,
  CountMediaItems = function() return 0 end,
  CountTracks = function() return 0 end,
  CountSelectedTracks = function() return #selected end,
  GetSelectedTrack = function(_, i) return selected[i + 1] end,
  GetTrackName = function(tr) return true, tr.name end,
  Audio_IsRunning = function() return 0 end,
  GetPlayState = function() return 0 end,
  SNM_GetIntConfigVar = function(k, def) local v = cfgvars[k]; return v and math.tointeger(v) or def end,
  SNM_GetDoubleConfigVar = function(k, def) local v = cfgvars[k]; return v or def end,
  get_config_var_string = function() return false, "" end,
  GetLastColorThemeFile = function() return "C:/res/ColorThemes/Default.ReaperThemeZip" end,
  ThemeLayout_GetParameter = function(i) if i == 0 then return "tcp_tint", "Track tint strength", 40 end; return nil end,
  AddRemoveReaScript = function() return 4242 end,
  Main_OnCommand = function() end,
  NamedCommandLookup = function() return 0 end,
  ReaPack_AddSetRepository = function() return true end,
  ReaPack_ProcessQueue = function() end,
  genGuid = function() return "{0123ABCD-4567-89AB-CDEF-0123456789AB}" end,
}, { __index = function(_, k) return function() return "" end end })
local band = require("band")
local logged, msgs, opened = {}, {}, {}
band.log = function(s) logged[#logged + 1] = tostring(s) end
band.msg = function(s) msgs[#msgs + 1] = s end
band.open_url = function(u) opened[#opened + 1] = u end
band.copy_atomic = function() end
band.info = function() return { name = "Chilio", id = "c1", drive = "StudioSync Chilio", secret = "S3CRET-studio-key" } end
local SECRET_TOKEN = "tskey-api-k123abcSECRETxyz"

-- the studio's settings as band.json would hold them, and who's who
local G, ROLE = {}, "owner"
package.loaded.groups = {
  role = function() return ROLE end,
  may_manage = function() return ROLE ~= "member" end,
  trusted = function() return G end,
  edit = function(_, f) f(G); return true end,
  ai = function() return G.ai == true end, set_ai = function(_, v) G.ai = v or nil end,
  live_audio = function() return true end,
  colour_parity = function() return G.colour_parity ~= false end, set_colour_parity = function(_, v) if v then G.colour_parity = nil else G.colour_parity = false end end,
  set_shared_prefs = function(_, t) t = require("sharedprefs").clean(t); G.shared_prefs = next(t) and t or nil end,
  set_theme_colours = function(_, t) G.theme_colours = require("sharedprefs").theme_clean(t) end,
  set_hub = function(_, u) G.hub = type(u) == "string" and u ~= "" and u or nil end,
  tailnet = function() return G.tailnet end,
  set_tailnet = function() G.tailnet = { name = "Smiley", suffix = "smiley.ts.net" }; return true end,
  tailscale_only = function() return G.tailscale_only == true end,
}
package.loaded.persons = { computers = function() return {} end, set = function() return nil, "no" end }
package.loaded.sync = {
  my_claims = function() return G.claims or {} end,
  set_claims = function(_, _, _, c) G.claims = c end,
  base_name = function(n) return n end,
}
package.loaded.mirror = { keep_local = function(_, list) return #list, 0, true, 0 end }
local prep_calls = {}
package.loaded.prep = {
  scan = function() return { { key = "lanes", title = "Takes into lanes", detail = "2 items", n = 2, todo = "x", on = true },
    { key = "flac", title = "FLAC", detail = "3 WAVs", n = 3, todo = "y", on = true }, { key = "offline", title = "Missing media", detail = "1", n = 1, todo = nil, on = false } } end,
  apply = function(proj, cfg, b, rows, dir) local on = {}; for _, r in ipairs(rows) do if r.on then on[#on + 1] = r.key end end; prep_calls[#prep_calls + 1] = table.concat(on, ","); return { "did " .. table.concat(on, ",") } end,
}
-- Tailscale: the real lib/services.lua's checks, with Tailscale itself stood in
local services = require("services")
local tokens = {}
services.tailnet_now = function() return "Smiley", "smiley.ts.net" end
services.my_tailscale_name = function() return "james-main" end
services.add_tailscale_token = function(t) tokens["smiley.ts.net"] = t; return "smiley.ts.net" end
services.set_tailscale_token = function(t, net) tokens[net] = t ~= "" and t or nil end
services.tailscale_token_nets = function() local out = {}; for n in pairs(tokens) do out[#out + 1] = n end; table.sort(out); return out end
services.tailscale_token = function(net) return tokens[net] or "" end
local tag_calls = {}
services.tailscale_add_tags = function(ok_to_limit) local l = ok_to_limit(); tag_calls[#tag_calls + 1] = l; return true, l and "limited" or "plain" end
-- the cloud drive stood in: the studio's copy found at G:/My Drive/StudioSync Chilio
local drive = require("drive")
local DROOT = "G:/My Drive/StudioSync Chilio"
drive.root = function() return reaper.GetExtState(band.SECTION, "drive_root") ~= "off" and DROOT or nil end
local alerts_sent = {}
require("alerts").send = function(cfg, kind) alerts_sent[#alerts_sent + 1] = kind; return true end
local hub = require("hub")
hub.members = function() return { "Bo", "James-Main" } end
local handed = {}
hub.home = function() return handed.to or "Bo", nil, {} end
hub.may_hand = function(cfg, song, by) return by == "Bo" or ROLE ~= "member" end
hub.hand_song = function(cfg, song, to) if not hub.may_hand(cfg, song, cfg.user) then return nil, "only whoever shared" end; handed.to = to; return true end
local measured = {}
require("calibrate").start = function(ch) measured[#measured + 1] = ch; return true end

local ws = require("websettings")
local cfg, b = { root = "S", user = "James-Main" }, { song = "Cross Test", room = "main", root = "S" }
local c = { proj = "P1", cfg = cfg, b = b }
local function model() return ws.model(c, clock) end
local function row(id) for _, r in ipairs(model().rows) do if r.id == id then return r end end end
local function set(id, value, here, sure) return ws.action(c, { set = { id = id, value = value, sure = sure } }, here ~= false, clock) end
local function said() return model().said end
local function ok_set(id, value, sure) local w = set(id, value, true, sure); assert(w and not said().bad, id .. ": set from this computer's page (" .. tostring(said() and said().text) .. ")"); return w end

-- ---- 1. every WP6 row: its get and set through its own module ---------------------------------------------------------------------------------
G.ai = true
local covered = {}
local function cover(id) covered[id] = true end
-- This computer > Sync
ok_set("double_copy", true); assert(require("double").on() and row("double_copy").value == true, "full-quality copy through double.set / double.on"); cover("double_copy")
ok_set("double_copy", false); assert(not require("double").on(), "and off")
ok_set("midi_view", true); assert(require("midiview").on() and row("midi_view").value == true, "MIDI view through midiview.set / on"); cover("midi_view")
-- Prints
assert(row("prints_bg") == nil and row("prints_retry") == nil, "background renders: nothing to say, no rows")
ext["BandSync/bg render state"] = band.json_encode({ gave_up = true, failed = 5, why = "no REAPER" })
assert(row("prints_bg").label:match("failed 5 times") and row("prints_retry"), "given up: said, with Try again"); cover("prints_bg")
ok_set("prints_retry", true); assert(ext["BandSync/bg render state"] == nil and ext["BandSync/bg render retry"], "Try in the background again: prints.bg_retry"); cover("prints_retry")
assert(not set("print_here", true) or said().bad, "Print selected tracks here with none selected: refused")
selected = { { name = "Guitar" }, { name = "Keys" } }
ok_set("print_here", true); assert(table.concat(G.claims.prints, ",") == "Guitar,Keys", "prints.print_here onto the claims"); cover("print_here")
assert(row("print_stop").note:match("Guitar, Keys"), "Stop printing them shows what you print")
ok_set("print_stop", true); assert(#G.claims.prints == 0 and row("print_stop") == nil, "prints.stop_printing"); cover("print_stop")
-- Track colours
G.colour_parity = false
ok_set("track_mode", "people"); assert(require("people").mode() == "people" and row("track_working") == nil, "track_mode: people.set_mode; who's working only for studio colours"); cover("track_mode")
ok_set("track_mode", "band")
ok_set("track_working", false); assert(require("people").shows("working") == false, "people.set_shows working"); cover("track_working")
ok_set("track_new", false); assert(require("people").shows("new") == false, "people.set_shows new"); cover("track_new")
G.colour_parity = nil
assert(row("track_parity") and row("track_mode") == nil, "colour parity on: the note, not the choices"); cover("track_parity")
-- Cloud copy
ok_set("drive_service", "dropbox"); assert(drive.service() == "dropbox" and row("drive_service").value == "dropbox", "drive.set_service"); cover("drive_service")
ok_set("drive_service", ""); assert(drive.service() == "", "whichever is here")
assert(not set("drive_service", "myspace") or said().bad, "a service not on the list: refused")
assert(row("drive_keep").note:match("Copies to"), "where the copy goes")
ok_set("drive_keep", false); assert(not drive.keep_on() and row("cloud_mode") == nil, "drive.set_keep: off, and the studio's cloud storage rows go (as the panel)"); cover("drive_keep")
-- (no copy kept here: "a folder for each studio" could never read on, so it isn't offered, and the switch above says why. wcset, laptop 0.66.9)
assert(row("drive_make") == nil and row("drive_keep").note:match("Off on this computer"), "copy off: no folder switch, and why")
set("drive_make", true); assert(said().bad and not drive.wanted(), "a folder switch sent anyway: refused while it isn't shown")
ok_set("drive_keep", true)
ok_set("drive_make", false); assert(not drive.wanted(), "drive.set_make"); cover("drive_make")
drive.root = function() return nil end
drive.missing = "G:/My Drive"
local made = 0
drive.make = function(name) made = made + 1; return "G:/My Drive/" .. name end
assert(row("drive_missing").label:match("No StudioSync Chilio folder"), "no folder: said"); cover("drive_missing")
ROLE = "admin"
assert(row("drive_make_now").may == nil, "Make it now: the owner only (as the panel)")
set("drive_make_now", true); assert(made == 0 and said().bad, "an admin can't")
ROLE = "owner"
ok_set("drive_make_now", true); assert(made == 1, "the owner: drive.make_now"); cover("drive_make_now")
drive.root = function() return reaper.GetExtState(band.SECTION, "drive_root") ~= "off" and DROOT or nil end
drive.missing = nil
-- ReaPersona
assert(row("persona_get") and row("persona_open") == nil, "not here, ReaPack is: Get")
ok_set("persona_get", true); assert(logged[#logged] ~= nil, "tools.get_persona"); cover("persona_get")
files["C:/res/Scripts/ReaPersona/ReaPersona.lua"] = true
ok_set("persona_open", true); assert(row("persona_get") == nil, "here: Open, tools.open_persona"); cover("persona_open")
files["C:/res/Scripts/ReaPersona/ReaPersona.lua"] = nil
reaper.APIExists = function() return false end
assert(row("persona_note") and row("persona_get") == nil, "no ReaPack: the note"); cover("persona_note")
reaper.APIExists = function(n) return n == "ReaPack_AddSetRepository" end
-- AI on this computer
ok_set("ai_phone_yes", true); assert(require("ai").conf().phone_yes == true, "a yes from a phone: ai.set_conf"); cover("ai_phone_yes")
files["C:/tools/demucs.exe"] = true
ok_set("ai_demucs", "C:/tools/demucs.exe"); assert(require("ai").conf().demucs == "C:/tools/demucs.exe" and row("ai_demucs").value == "C:/tools/demucs.exe", "a program that's here"); cover("ai_demucs")
set("ai_demucs", "C:/nope/evil.exe"); assert(said().bad and require("ai").conf().demucs == "C:/tools/demucs.exe", "a program that isn't on this computer: refused")
set("ai_demucs", 'C:/tools/demucs.exe" & calc'); assert(said().bad, "quotes: refused")
ok_set("ai_demucs", ""); assert(require("ai").conf().demucs == "", "empty: cleared")
files["C:/tools/basic-pitch.exe"] = true
ok_set("ai_basic_pitch", "C:/tools/basic-pitch.exe"); cover("ai_basic_pitch")
for _, fd in ipairs(require("ai").FIELDS) do if not require("ai").key_shown(fd[1]) then assert(row("ai_" .. fd[1]) == nil, "a tool the AI tab doesn't offer: no row (" .. fd[1] .. ")"); cover("ai_" .. fd[1]) end end
G.ai = nil
assert(row("ai_phone_yes") == nil and row("ai_demucs") == nil, "AI off for the studio: no AI rows")
G.ai = true
-- (the chat model's address: its name and password never in the topic)
local ai = require("ai")
ai.SHOWN.feedback = true
ok_set("ai_url", "http://me:hunter2@127.0.0.1:4000/v1"); assert(ai.conf().url == "http://me:hunter2@127.0.0.1:4000/v1", "the address kept whole"); cover("ai_url")
assert(not row("ai_url").value:find("hunter2", 1, true), "but the topic shows it without the password")
set("ai_url", "javascript:alert(1)"); assert(said().bad, "not an http(s) address: refused")
ok_set("ai_model", "qwen-ista"); assert(ai.conf().model == "qwen-ista", "the model's name"); cover("ai_model")
ai.SHOWN.feedback = nil
-- Studio > Cloud storage (lib/cloudmodes.lua)
local cm = require("cloudmodes")
assert(row("cloud_mode").value == "everything" and row("cloud_readout").label:match("Sizes show"), "no setting: Everything; no sweep yet"); cover("cloud_readout")
assert(row("cloud_mode").asks and #row("cloud_mode").asks == 2, "a smaller mode asks first (Essentials, Standard)")
set("cloud_mode", "standard"); assert(cm.settings("S").mode == "everything" and said().text:match("needs a yes"), "a smaller mode without the yes: refused")
ok_set("cloud_mode", "standard", true); assert(cm.settings("S").mode == "standard" and row("cloud_mode").value == "standard", "with the yes: cm.set"); cover("cloud_mode")
ok_set("cloud_days", 7); assert(cm.settings("S").days == 7 and row("cloud_days").value == 7, "days of history"); cover("cloud_days")
ok_set("cloud_days", 400); assert(cm.settings("S").days == 90, "clamped to 90")
ok_set("cloud_mode", "everything"); assert(row("cloud_days") == nil, "a bigger mode needs no yes; days only for Standard")
set("cloud_limit", 10); assert(cm.settings("S").limit_mb == nil and said().bad, "a limit (lower than none) asks first")
ok_set("cloud_limit", 10, true); assert(cm.settings("S").limit_mb == 10240 and row("cloud_limit").value == 10, "a size limit"); cover("cloud_limit")
ok_set("cloud_limit", 20); assert(cm.settings("S").limit_mb == 20480, "a higher limit needs no yes")
ok_set("cloud_limit", 0); assert(cm.settings("S").limit_mb == nil, "no limit")
set("cloud_limit", 3); assert(said().bad, "a limit not on the list: refused")
ext["BandSync/cloud storage"] = band.json_encode({ mode = "everything", stored = { 10, 1048576 }, would = { essentials = 1, standard = 2, everything = 3 } })
assert(row("cloud_readout").label:match("holds"), "the sweep's readout")
-- Studio > shared controllers, shared preferences, content, hub
ok_set("controllers", false); assert(not require("controllers").on("S"), "controllers.set off"); cover("controllers")
ok_set("controllers", true); assert(require("controllers").on("S"), "and on")
local sp = require("sharedprefs")
ok_set("sp_deffadelen", true); assert(sp.chosen("S").deffadelen == 0.01 and row("sp_deffadelen").note:match("0.01"), "a preference shared with this computer's value"); cover("sp_deffadelen")
cfgvars.deffadelen = 0.02
ok_set("sp_mine", true); assert(sp.chosen("S").deffadelen == 0.02, "Use mine as the studio's: sp.use_mine"); cover("sp_mine")
ok_set("sp_deffadelen", false); assert(sp.chosen("S").deffadelen == nil, "and not shared")
cfgvars.defxfadeshape = nil
set("sp_defxfadeshape", true); assert(said().bad and said().text:match("doesn't have that setting"), "one this REAPER lacks: refused")
ok_set("content", false); assert(not require("content").on("S"), "content.set off"); cover("content")
ok_set("content", true)
ok_set("hub_pref", "Bo"); assert(G.hub == "Bo" and row("hub_pref").value == "Bo", "hub.set_pref"); cover("hub_pref")
ok_set("hub_pref", ""); assert(G.hub == nil, "none")
set("hub_pref", "Mallory"); assert(said().bad and G.hub == nil, "someone not in the studio: refused")
ok_set("hub_song", "James-Main"); assert(handed.to == "James-Main" and row("hub_song").label:match("Cross Test"), "the project's hub: hub.hand_song"); cover("hub_song")
-- Studio > Look: colour preferences and the theme's colour settings
G.colour_parity = false
assert(row("sp_tinttcp") == nil, "colour preferences only while colour parity is on")
ok_set("colour_parity", true); assert(sp.chosen("S").tinttcp == 3, "colour parity on shares this computer's colour settings (colours.set_parity, as the panel)")
assert(row("parity_share") == nil, "already shared: no Share button")
ok_set("sp_tinttcp", false); assert(row("parity_share"), "none chosen: Share this computer's colour settings"); cover("sp_tinttcp")
ok_set("parity_share", true); assert(sp.chosen("S").tinttcp == 3, "colours.share_mine"); cover("parity_share")
ok_set("sp_mine_colour", true); cover("sp_mine_colour")
for _, x in ipairs(sp.PREFS) do cover("sp_" .. x[1]) end -- (the same row each: one of each group set above)
ok_set("theme_share", true); assert(G.theme_colours and G.theme_colours.params.tcp_tint == 40, "colours.share_theme"); cover("theme_share")
assert(row("theme_note").label:match("in force here"), "what's shared, in words"); cover("theme_note")
ok_set("theme_stop", true); assert(G.theme_colours == nil, "and stopped"); cover("theme_stop")
-- Studio > Connection: Use <network>
G.tailnet = { name = "Chilio", suffix = "chilio.ts.net" }
assert(row("use_net").label == "Use Smiley for this studio", "on another network: Use <it>")
set("use_net", true); assert(G.tailnet.suffix == "chilio.ts.net" and said().bad, "moving the studio's network asks first")
ok_set("use_net", true, true); assert(G.tailnet.suffix == "smiley.ts.net" and row("use_net") == nil, "with the yes: groups.set_tailnet; then nothing to offer"); cover("use_net")
-- Phone alerts: Send a test (anyone); Debug: the folder
G.alerts = "studiosync-abcdefghijklmnopqrst"
ROLE = "member"
ok_set("alerts_test", true); assert(alerts_sent[#alerts_sent] == "test", "Send a test: alerts.test, a member too (as the panel)"); cover("alerts_test")
ok_set("debug_folder", true); assert(opened[#opened] == "S/_debug", "Open the _debug folder"); cover("debug_folder")
ROLE = "owner"
-- Advanced: Keep selected tracks local; Recording latency; Tailscale
ok_set("keep_local", true); assert(said().text:match("stay on this computer"), "paneldo.keep_local_words"); cover("keep_local")
selected = {}
set("keep_local", true); assert(said().bad and said().text:match("Select the tracks"), "none selected: said on the page, no box")
assert(#msgs == 0, "and no modal box from a web click")
assert(row("latency_note").label:match("isn't running"), "the interface, in words"); cover("latency_note")
ok_set("latency_input", 3); assert(require("calibrate").model().input == 3, "the input the bursts come back on"); cover("latency_input")
set("latency_measure", true); assert(#measured == 0 and said().bad, "Measure asks first (the bursts are loud)")
assert(row("latency_measure").confirm_on == require("calibrate").LOUD, "with the panel's words")
ok_set("latency_measure", true, true); assert(measured[1] == 3, "with the yes: cal.measure on that input"); cover("latency_measure")
ext["BandSync/" .. require("calibrate").KEY_OFFS] = band.json_encode({ ["Focusrite|48000"] = { off = 12, name = "Focusrite", sr = 48000, at = os.time() } })
local lf = row("latency_forget")
assert(lf and lf.choices[1][1] == "Focusrite|48000" and lf.choices[1][2]:match("12 samples"), "each interface kept, with Forget")
set("latency_forget", "Nope|1"); assert(said().bad, "an interface that isn't kept: refused")
ok_set("latency_forget", "Focusrite|48000"); assert(row("latency_forget") == nil, "cal.forget"); cover("latency_forget")
assert(row("ts_tokens") == nil and row("ts_tags") == nil and row("ts_add").value == nil, "no token yet: only Add")
set("ts_add", "not a token"); assert(said().bad and said().text:match("tskey%-api%-"), "something that isn't a token: refused")
set("ts_add", SECRET_TOKEN .. string.rep("x", 300)); assert(said().bad and next(tokens) == nil, "too long: refused")
ok_set("ts_add", "  " .. SECRET_TOKEN .. " "); assert(tokens["smiley.ts.net"] == SECRET_TOKEN, "services.token_add, kept for its network"); cover("ts_add")
assert(row("ts_add").value == true, "the topic says one is set")
assert(row("ts_tokens").choices[1][1] == "smiley.ts.net" and row("ts_tokens").choices[1][2]:match("this computer is on it"), "its network, with Forget"); cover("ts_tokens")
assert(row("ts_tags").ask == services.TAGS_ASK, "Set up the tags asks the panel's question")
ok_set("ts_tags", true); assert(tag_calls[1] == true and said().text:match("guests reach only"), "the yes limits guests"); cover("ts_tags")
ok_set("ts_tags", false); assert(tag_calls[2] == false, "the no doesn't")
set("ts_tokens", "other.ts.net"); assert(said().bad and tokens["smiley.ts.net"], "a network with no token: refused")
-- ---- 2. no secret on the topic -------------------------------------------------------------------------------------------------------------
local topic = band.json_encode(model())
assert(not topic:find("k123abc", 1, true) and not topic:find(SECRET_TOKEN, 1, true), "the token is never in the topic")
assert(not topic:find("S3CRET", 1, true), "nor the studio's secret")
assert(not topic:find("hunter2", 1, true), "nor an AI address's password")
for _, l in ipairs(logged) do assert(not l:find(SECRET_TOKEN, 1, true), "nor in the log: " .. l) end
ok_set("ts_tokens", "smiley.ts.net"); assert(tokens["smiley.ts.net"] == nil and row("ts_tokens") == nil, "Forget: services.token_forget")
-- every WP6 row is covered here
for _, r in ipairs(ws.ROWS) do if r.wp == 6 then assert(covered[r.id], "a WP6 row this test doesn't cover: " .. r.id) end end

-- ---- 3. a page on another device changes none of them ------------------------------------------------------------------------------------
local was = band.json_encode(G)
local was_ext = band.json_encode(ext)
for _, r in ipairs(ws.ROWS) do
  if r.wp == 6 then
    local v = r.kind == "bool" and true or r.kind == "number" and (r.lo or 1) or r.kind == "text" and "" or r.kind == "secret" and SECRET_TOKEN or r.kind == "choice" and "" or true
    ws.action(c, { set = { id = r.id, value = v, sure = true } }, false, clock)
    assert(said().bad and said().text:match("only from this computer"), r.id .. ": refused from another device")
  end
end
ws.action(c, { prep = "scan" }, false, clock)
assert(band.json_encode(G) == was and band.json_encode(ext) == was_ext and next(tokens) == nil and model().prep == nil, "nothing changed from another device")

-- ---- 4. owner and admins ------------------------------------------------------------------------------------------------------------------
ROLE = "member"
local studio_rows = { "cloud_mode", "controllers", "sp_deffadelen", "content", "hub_pref", "theme_share", "use_net" }
G.tailnet = { name = "Chilio", suffix = "chilio.ts.net" }
for _, id in ipairs(studio_rows) do
  local r = row(id)
  if r then assert(r.may == nil, id .. ": greyed for a member") end
  set(id, id == "hub_pref" and "Bo" or id == "cloud_mode" and "standard" or true, true, true)
  assert(said().bad and said().text:match("owner or an admin"), id .. ": a member can't")
end
assert(G.hub == nil and G.tailnet.suffix == "chilio.ts.net", "and nothing written")
assert(row("double_copy").may == true and row("ts_add").may == true and row("alerts_test").may == true, "a member's own computer rows stay theirs")
-- the hub's own rule: whoever shared the project, its hub, the owner or an admin
cfg.user = "Carol"
assert(row("hub_song").may == nil, "a member who isn't its sharer or hub: greyed")
set("hub_song", "Bo"); assert(said().bad and said().text:match("only whoever shared"), "and refused")
cfg.user = "Bo"
ok_set("hub_song", "Bo"); assert(handed.to == "Bo", "its sharer may")
cfg.user = "James-Main"
ROLE = "admin"
ok_set("controllers", false); assert(not require("controllers").on("S"), "an admin changes studio rows")
ROLE = "owner"

-- ---- 5. Prepare this project (decision D4) ------------------------------------------------------------------------------------------------
assert(model().prep == nil, "nothing until the page asks")
ws.action(c, { prep = { apply = { "lanes" } } }, true, clock)
assert(said().bad and #prep_calls == 0, "Continue without a look first: refused")
ws.action(c, { prep = "scan" }, true, clock)
local p = model().prep
assert(p and #p.rows == 3 and p.rows[1].todo and not p.rows[3].todo and p.shared, "the checklist: what it would change, notes, shared said")
ws.action(c, { prep = { apply = { "offline" } } }, true, clock)
assert(said().bad and #prep_calls == 0, "a note can't be ticked: nothing to do")
ws.action(c, { prep = { apply = { "flac" } } }, true, clock)
assert(prep_calls[1] == "flac" and model().prep.done[1] == "did flac", "only the ticked rows, through prep.apply")
ws.action(c, { prep = { apply = { "flac" } } }, true, clock)
assert(#prep_calls == 1 and said().bad, "done: Continue again needs another look")
ws.action(c, { prep = "scan" }, true, clock)
clock = clock + ws.PREP_FOR + 1
ws.action(c, { prep = { apply = { "lanes" } } }, true, clock)
assert(#prep_calls == 1 and said().bad, "a look from long ago: refused")
ws.action(c, { prep = "close" }, true, clock)
assert(model().prep == nil, "closed")
c.b = { role = "solo", song = "x" }
ws.action(c, { prep = "scan" }, true, clock)
assert(said().bad and model().prep == nil, "a Solo edit copy: refused, as the script")
c.b = b

-- ---- 6. Log Clear (lib/weblog.lua) ---------------------------------------------------------------------------------------------------------
ext["BandSync/" .. band.LOG_KEY] = "a line"
local weblog = require("weblog")
assert(weblog.action("clear", false, clock):match("refused") and ext["BandSync/" .. band.LOG_KEY] == "a line", "Clear from another device: refused")
weblog.action("clear", true, clock)
assert(ext["BandSync/" .. band.LOG_KEY] == nil, "Clear from this computer's page")

-- ---- 7. the panel calls the same module functions; the pages' hooks ---------------------------------------------------------------------------
local panel = io.open("StudioSync - Panel.lua", "rb"):read("a")
for _, call in ipairs({ "drive.set_service(", "drive.set_keep(", "drive.set_make(", "drive.make_now(", "services.token_add(", "services.token_forget(",
  "services.setup_tags(", 'require("tools").open_persona()', 'require("tools").get_persona()', "alerts.test(" }) do
  assert(panel:find(call, 1, true), "the panel calls " .. call)
end
local function src(f) return io.open(f, "rb"):read("a") end
assert(src("lib/controllers.lua"):find("band.log(controllers.set(", 1, true) and src("lib/sharedprefs.lua"):find("sp.share(cfg.root, k, v)", 1, true) and
  src("lib/colours.lua"):find("colours.set_parity(cfg.root, v)", 1, true) and src("lib/hub.lua"):find("hub.set_pref(cfg.root", 1, true) and
  src("lib/calibrate.lua"):find("local m = cal.model()", 1, true) and src("lib/people.lua"):find("people.set_mode(m[1])", 1, true) and
  src("lib/prints.lua"):find("prints.print_here(cfg, b, proj)", 1, true) and src("lib/midiview.lua"):find("midiview.set(v)", 1, true) and
  src("lib/double.lua"):find("double.status_lines()", 1, true), "each module's own ImGui calls its model/set")
local sjs, hjs = src("lib/webui/settings.js"), src("lib/webui/health.js")
assert(not sjs:find("innerHTML", 1, true) and not hjs:find("innerHTML", 1, true), "Live sync's words go in as text only")
assert(sjs:find("t.type = 'password'", 1, true) and sjs:find("t.value = '';", 1, true), "the token box: a password field, emptied once sent")
assert(hjs:find("log: 'clear'", 1, true) and hjs:find("'@get tailscale'", 1, true) and hjs:find("prep: { apply: keys }", 1, true), "Health: Clear, Get Tailscale, Prepare")
assert(band.json_encode(model()) ~= nil, "the topic encodes as JSON")
print("ok")
