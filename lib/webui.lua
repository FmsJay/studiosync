-- The web UI (docs/realtime-roadmap.md "A new interface: web UI"; the server is extension/webui.cpp, the pages lib/webui/). The engine stays
-- here: Live sync's tab in front publishes who's here, claims and the project's chat as JSON topics each tick (only when they change), and
-- applies what the pages send (a chat message, through the Chat page's own store: lib/page_chat.lua). On this computer the pages are at
-- http://127.0.0.1:47281/ with no token; a phone on the studio's Tailscale uses this computer's name on the same port (the direct link's,
-- so its one firewall rule covers it) with the studio's web token, which the extension derives from the studio's secret. Nothing here
-- does anything with an older extension. (James, rt)
local band = require("band")
local webui = {}
webui.START_EVERY = 10   -- seconds between refreshing the server's folder, token and port (a re-keyed studio's token changes)
webui.PRESENCE_EVERY = 1 -- seconds between presence builds (each reads the status and claims files' caches)
webui.CHAT_EVERY = 2     -- seconds between chat reads (page_chat keeps its own read 3 s)
webui.CHAT_MAX = 100     -- messages the pages get: the newest
webui.TEXT_MAX = 2000    -- bytes in one message from a page
webui.LOOK_GRACE = 30    -- seconds a page counts as looking after its last request (one polling /api/state holds no connection open)

function webui.available()
  return reaper.StudioSync_WebUIStart ~= nil and reaper.StudioSync_WebUIPublish ~= nil and reaper.StudioSync_WebUIPoll ~= nil and reaper.StudioSync_WebUIStatus ~= nil
end
function webui.folder() return (debug.getinfo(1, "S").source:match("^@?(.*)[/\\]") or ".") .. "/webui" end

-- Started (or its folder, token and port refreshed) at most every START_EVERY seconds. -> true when it's listening.
local started = { at = -math.huge }
function webui.start(cfg)
  if not (cfg and cfg.root and webui.available()) then return false end
  local now = reaper.time_precise()
  if started.root == cfg.root and now - started.at < webui.START_EVERY then return started.ok end
  -- (no secret, no token: only this computer gets in)
  local secret = select(2, pcall(require("groups").sonobus_secret, cfg.root))
  -- (noted for the extension's "StudioSync: Web UI (docked)" action, which starts the server itself when it's run before Live sync or the panel)
  if reaper.GetExtState(band.SECTION, "web ui folder") ~= webui.folder() then reaper.SetExtState(band.SECTION, "web ui folder", webui.folder(), true) end
  started = { root = cfg.root, at = now,
    ok = reaper.StudioSync_WebUIStart(webui.folder(), type(secret) == "string" and secret or "", require("direct").port()) == 1 }
  return started.ok
end
function webui.status() return webui.available() and band.json_decode(reaper.StudioSync_WebUIStatus()) or {} end

-- Addresses. Pure.
function webui.local_url(port) return "http://127.0.0.1:" .. math.floor(tonumber(port) or 47281) .. "/" end
function webui.phone_url(name, port, token)
  if type(name) ~= "string" or not name:match("^[%w][%w%.%-]*$") or type(token) ~= "string" or not token:match("^%x+$") then return nil end
  return "http://" .. name .. ":" .. math.floor(tonumber(port) or 47281) .. "/?t=" .. token
end

-- The panel's buttons (lib/page_chat.lua). -> true when the browser was asked to open it.
function webui.open(cfg)
  if not webui.start(cfg) then
    local st = webui.status()
    band.log("the web UI couldn't start: " .. (st.error ~= nil and st.error ~= "" and st.error or "the StudioSync extension is older (Extensions > ReaPack > Synchronize packages)"))
    return false
  end
  band.open_url(webui.local_url(webui.status().port))
  return true
end
-- The panel's Web UI button: the docked REAPER window (extension/webui_dock.cpp), or the browser with Shift, with an older extension, or
-- where the window can't open (no WebKitGTK on Linux, no WebView2 runtime: the log says why). -> true when either opened.
function webui.dock(cfg, browser)
  if browser or not reaper.StudioSync_WebUIDock then return webui.open(cfg) end
  if not webui.start(cfg) then return webui.open(cfg) end -- (which logs why)
  if reaper.StudioSync_WebUIDock(1) >= 0 then return true end
  local why = reaper.GetExtState(band.SECTION, "web ui dock error")
  band.log("the docked web UI couldn't open" .. (why ~= "" and ": " .. why or "") .. "; opening it in the browser instead")
  return webui.open(cfg)
end
-- -> the link for a phone or another computer in the studio, or nil and why not.
function webui.phone_link(cfg)
  if not webui.start(cfg) then return nil, "the web UI isn't running here" end
  local st = webui.status()
  if (st.token or "") == "" then return nil, "this studio has no shared secret yet" end
  local ds = reaper.StudioSync_DirectStatus and band.json_decode(reaper.StudioSync_DirectStatus()) or {}
  if not ds.listening then return nil, "the direct link isn't listening here (Setup > Health, its row)" end
  local name = require("services").my_tailscale_name()
  local url = webui.phone_url(name, st.port, st.token)
  if not url then return nil, "Tailscale has no name for this computer (MagicDNS off?)" end
  return url
end

-- ---- what the pages show (pure) ---------------------------------------------------------------------------------------------------------
-- me: { user, playing, recording, armed }; peers: presence.peers' statuses; who: sync.authority's second answer (or nil).
-- -> { song, room, driver, mode, people = { { user, me, playing, recording, armed, live, call } }, claims = { { user, kind, name, from, to } } }
local function person(st, me)
  local armed = {}
  for _, a in ipairs(type(st.armed) == "table" and st.armed or {}) do if type(a) == "string" then armed[#armed + 1] = a end end
  return { user = st.user, me = me or nil, playing = st.playing == true or nil, recording = st.recording == true or nil, armed = armed,
    live = type(st.live) == "string" and st.live or nil, call = st.call and true or nil }
end
function webui.presence_model(song, room, me, peers, who, key_of)
  local people = { person(me, true) }
  local others = {}
  for _, st in ipairs(peers or {}) do if type(st) == "table" and type(st.user) == "string" and st.user ~= me.user then others[#others + 1] = person(st) end end
  table.sort(others, function(a, z) return a.user:lower() < z.user:lower() end)
  for _, p in ipairs(others) do people[#people + 1] = p end
  if key_of then people = require("persons").fold_people(people, key_of) end -- (one entry a person, their computers under it: rt-people)
  local claims = {}
  if type(who) == "table" then
    for kind, list in pairs({ track = who.tracks, region = who.regions }) do
      for _, c in pairs(type(list) == "table" and list or {}) do
        if type(c) == "table" and type(c.user) == "string" then claims[#claims + 1] = { user = c.user, kind = kind, name = tostring(c.name or ""), auto = c.auto } end
      end
    end
    for _, t in ipairs(type(who.times) == "table" and who.times or {}) do
      if type(t.user) == "string" and tonumber(t.from) and tonumber(t.to) then claims[#claims + 1] = { user = t.user, kind = "time", from = t.from, to = t.to, auto = t.auto } end
    end
  end
  table.sort(claims, function(a, z)
    if a.user ~= z.user then return a.user < z.user end
    if a.kind ~= z.kind then return a.kind < z.kind end
    return (a.name or tostring(a.from)) < (z.name or tostring(z.from))
  end)
  -- (Admins only: who an admin let edit in this room, lib/grants.lua. rt-claims)
  local granted = type(who) == "table" and who.mode == "admins" and type(who.granted) == "table" and require("grants").names(who.granted) or {}
  return { song = song, room = room, driver = type(who) == "table" and who.driver or nil, mode = type(who) == "table" and who.mode or nil,
    people = people, claims = claims, granted = granted }
end
-- t: page_chat.read's { msgs, todo, links }, each oldest first; where_of(where) -> a label or nil; scope: "song" (This project, its topic
-- "chat"), "room" or "band" (Studio). -> { scope, msgs, todo, links }: the newest `max` of each, oldest first. Each has its file's name as its
-- id, which a page sends back to tick a to-do or delete its own (page_chat.web_action finds it in the scope's own listing).
webui.CHAT_TOPICS = { song = "chat", room = "chat_room", band = "chat_band" } -- (This project's always goes; the others while a page shows them)
function webui.chat_model(t, where_of, max, scope)
  local out = { scope = scope or "song", msgs = {}, todo = {}, links = {} }
  for kind, list in pairs(out) do
    local from = type(list) == "table" and type(t) == "table" and type(t[kind]) == "table" and t[kind] or {}
    for i = math.max(1, #from - (max or webui.CHAT_MAX) + 1), #from do
      local m = from[i]
      if type(m) == "table" and (kind == "links" and type(m.url) == "string" or kind ~= "links" and type(m.text) == "string") then
        local e = { id = type(m.file) == "string" and m.file:match("([^/\\]+)%.json$") or nil, user = tostring(m.user or "?"),
          time = type(m.time) == "string" and m.time or nil, where = where_of and where_of(m.where) or nil }
        if kind == "links" then e.url, e.title = m.url, type(m.title) == "string" and m.title ~= "" and m.title or nil else e.text = m.text end
        if kind == "todo" then e.done, e.by = m.done == true or nil, m.done and type(m.done_by) == "string" and m.done_by or nil end
        if kind == "todo" and type(m["for"]) == "string" and #m["for"] <= 64 then e["for"] = m["for"] end -- (who it's for: rt-p5; Home's "For you" reads it too)
        if kind == "msgs" and m.attach ~= nil then e.file = require("chatfiles").model(m.attach, m.fstat) end -- (a file sent in the chat: lib/chatfiles.lua)
        if kind == "msgs" and m.join ~= nil then e.join = require("invite").chat_model(m) end -- (a join request: Join / Decline, lib/invite.lua)
        list[#list + 1] = e
      end
    end
  end
  return out
end
-- A message from a page: control characters become spaces, ends trimmed; nil when empty or over TEXT_MAX bytes.
function webui.clean_text(t)
  if type(t) ~= "string" then return nil end
  t = t:gsub("%c", " "):match("^%s*(.-)%s*$")
  if t == "" or #t > webui.TEXT_MAX or not utf8.len(t) then return nil end
  return t
end
-- An action's JSON (StudioSync_WebUIPoll) -> its topic and the table, or nil. Only the topics the pages may send.
webui.ACTIONS = { chat = true, rtc = true, daw = true, health = true, play = true } -- (rtc: a video call or screen share's setup, lib/webcall.lua; daw: the Song page's, lib/dawview.lua; health, play: lib/webpages.lua)
webui.ACTIONS.phonerec = true -- (the Record page's: a take from a phone, lib/phonerec.lua)
webui.ACTIONS.sheet = true -- (the Sheet and Beat pages': lib/songsheet.lua)
webui.ACTIONS.phonedaw = true -- (the phone app's Project view: its tracks' GUIDs and items' takes, picking a take, lib/phonedaw.lua)
webui.ACTIONS.home, webui.ACTIONS.profile = true, true -- (the Home page's, and your own display name, colour and picture: lib/webhome.lua, lib/profile.lua)
webui.ACTIONS.mixer = true -- (the Mixer page's: lib/webmixer.lua)
webui.ACTIONS.history = true -- (the History page's "I'm looking": lib/webhistory.lua, read only)
webui.ACTIONS.ai = true -- (the AI page's asks, yes/no and cancel: lib/ai.lua; whether a page on this computer sent it, StudioSync_WebUIPollHere)
webui.ACTIONS.invite = true -- (Ask to join, Join / Decline, a studiosync:// link from join.html: lib/invite.lua)
webui.ACTIONS.guestweb = true -- (browser guests: the host's make/kick/level, and a guest's own, wrapped by the extension: lib/guestweb.lua)
webui.ACTIONS.audience = true -- (listening links, the cap and the public switch: lib/audience.lua, rt-audience)
webui.ACTIONS.tryfx = true -- (the Try tab: a bandmate's plug-in you don't have, its knobs, asks for yours: lib/hoptry.lua, rt-hopvst)
webui.ACTIONS.plugins = true -- (Plug-ins > This project, Find a plug-in, Plug-in pack; changes only from a page on this computer. lib/webplugins.lua, rt-ui10a)
webui.ACTIONS.claimask = true -- (Claims mode: Release / Keep what someone asks for: lib/claimask.lua, rt-claims)
webui.ACTIONS.grants = true -- (Admins only: let someone edit in this room, or take it back; owner and admins only. lib/grants.lua, rt-claims)
webui.ACTIONS.draw = true -- (the drawing layer over the Project and Mixer pages and the phone's Project view: add, remove, clear. lib/webdraw.lua, rt-draw)
webui.ACTIONS.nav = true -- (Open in REAPER / Open in the browser, from a page on this computer only: lib/webenv.lua, rt-ui1)
webui.ACTIONS.session = true -- (Session: who can edit, claims, the person menu, Local mixing, live ideas, and Rooms': lib/websession.lua, lib/webrooms.lua, rt-ui6)
webui.ACTIONS.settings = true -- (Settings: This computer, Studio, Devices, Advanced; changes only from a page on this computer. lib/websettings.lua, rt-ui10b)
webui.ACTIONS.notes = true -- (the bell and the strip: the panel's bars' answers, Undo / Redo, Sync and exit; this computer's page only. lib/webnotes.lua, rt-notes)
function webui.parse_action(s)
  local a = type(s) == "string" and s ~= "" and band.json_decode(s)
  if type(a) ~= "table" or type(a.topic) ~= "string" or not webui.ACTIONS[a.topic] then return nil end
  return a.topic, a
end

-- ---- Live sync's tick -------------------------------------------------------------------------------------------------------------------
local published, pres_at, chat_at, rtc_at, was_front, was_looking = {}, -math.huge, -math.huge, -math.huge, false, false
local last_who -- (sync.authority's answer from the last presence build: the Song page's Play button asks it)
local chat_want = {} -- (a chat scope other than This project -> until when a page shows it)
-- Is a page open? An open event stream is a client; a page polling /api/state (no EventSource) shows as the served count moving. The
-- status is a short string and only two numbers are wanted, so no JSON decode each tick. (The first read counts as a request: the grace
-- covers a page already open when Live sync starts.) (James, rt)
local seen = { served = false, at = -math.huge }
local function looking(now)
  local s = reaper.StudioSync_WebUIStatus() or ""
  local served = s:match('"served":(%d+)')
  if served ~= seen.served then seen.served, seen.at = served, now end
  return (tonumber(s:match('"clients":(%d+)')) or 0) > 0 or now - seen.at < webui.LOOK_GRACE
end
local function publish(topic, t)
  local s = band.json_encode(t)
  if published[topic] ~= s then published[topic] = s; reaper.StudioSync_WebUIPublish(topic, s) end
end
-- handlers: Live sync's direct-link handlers (live_handlers), so a bandmate's chat message shows before its file arrives (Live sync's own
-- direct.messages took it: a second reader here would steal the others' presence and cues).
function webui.tick(proj, cfg, b, handlers)
  if not webui.available() or not (b and b.song) then return end
  -- (one tab at a time: the one in front. Coming back to the front, everything goes again: another tab's may be showing)
  local front = reaper.EnumProjects(-1) == proj
  if front ~= was_front then was_front, published, pres_at, chat_at = front, {}, -math.huge, -math.huge; require("dawview").reset() end
  if not front or not webui.start(cfg) then return end
  local chat = require("page_chat")
  local webcall = require("webcall")
  if type(handlers) == "table" and not handlers.chat then handlers.chat = function(d) chat.from_msg(cfg, d) end end
  if type(handlers) == "table" and not handlers.rtc then handlers.rtc = function(d) webcall.link(cfg, b, d) end end
  if type(handlers) == "table" and not handlers.draw then handlers.draw = function(d) require("webdraw").from_msg(cfg, d) end end -- (a bandmate's drawing or removal, before its file: rt-draw)
  for _ = 1, 20 do
    local topic, a = webui.parse_action(reaper.StudioSync_WebUIPoll())
    if not topic then break end
    if topic == "chat" then -- (a message, to-do or link, a tick or a delete: page_chat's own; a scope shown: built while it's asked for)
      if webui.CHAT_TOPICS[a.want] then chat_want[a.want] = reaper.time_precise() + webui.LOOK_GRACE end
      local said = chat.web_action(cfg, b, a)
      if said then band.log(said) end
      chat_at = -math.huge
    end
    if topic == "health" or topic == "play" then
      local said = require("webpages").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "rtc" then webcall.page(cfg, b, a) end
    if topic == "daw" then
      local said = require("dawview").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "phonerec" then
      local said = require("phonerec").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "phonedaw" then
      local said = require("phonedaw").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "sheet" then
      local ok, said = pcall(require("songsheet").action, proj, cfg, b, a) -- (a file write: one that fails is said, the other actions still go)
      if said then band.log(ok and said or "the web page's sheet edit couldn't be saved: " .. tostring(said)) end
    end
    if topic == "mixer" then
      local said = require("webmixer").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "history" then require("webhistory").action(proj, cfg, b, a) end
    if topic == "ai" then
      local said = require("ai").action(proj, cfg, b, a, reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1)
      if said then band.log(said) end
    end
    if topic == "guestweb" then
      local said = require("guestweb").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "audience" then
      local said = require("audience").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "invite" then
      local said = require("invite").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "tryfx" then -- (trying, Add to track, Print and Stop from this computer's page only: lib/webplugins.lua, rt-ui10a)
      local said = require("webplugins").try_refused(a, reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1) or require("hoptry").web_action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "plugins" then -- (Plug-ins > This project, Find a plug-in, Plug-in pack: lib/webplugins.lua, rt-ui10a)
      local said = require("webplugins").action(proj, cfg, b, a, reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1)
      if said then band.log(said) end
    end
    if topic == "grants" then
      local said = require("grants").web_action(cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "claimask" then
      local said = require("claimask").web_action(cfg, b, a, proj, reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1) -- (Yes / No to the delete and Undo asks: this computer's page only. rt-askweb)
      if said then band.log(said) end
    end
    if topic == "draw" then -- (the drawing layer: lib/webdraw.lua, rt-draw)
      local said = require("webdraw").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "home" or topic == "profile" then
      local said = require("webhome").action(proj, cfg, b, a)
      if said then band.log(said) end
    end
    if topic == "settings" then -- (lib/websettings.lua, rt-ui10b)
      local said = require("websettings").action({ proj = proj, cfg = cfg, b = b }, a, reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1, reaper.time_precise())
      if said then band.log(said) end
    end
    if topic == "nav" then -- (lib/webenv.lua, rt-ui1)
      local said = require("webenv").nav_action(a, reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1, webui.local_url(webui.status().port))
      if said then band.log(said) end
    end
    if topic == "session" then -- (lib/websession.lua, rt-ui6)
      local said = require("websession").action(proj, cfg, b, a, reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1)
      if said then band.log(said) end
    end
    if topic == "notes" then -- (lib/webnotes.lua, rt-notes)
      local said = require("webnotes").action(proj, cfg, b, a, reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1)
      if said then band.log(said) end
    end
  end
  local now = reaper.time_precise()
  do -- a phone that started the band and went quiet mid-take: its start stopped, looking or not (lib/phonerec.lua)
    local said = require("phonerec").watch(proj, cfg, b, now)
    if said then band.log(said) end
  end
  require("livekeys").tick(proj, cfg, b, publish, now) -- (a page playing a track live lets go when it goes quiet, looking or not: lib/livekeys.lua)
  -- Nobody looking: no presence (sync.authority reads every claims file) and no chat built. A page arriving gets both on this tick, so the
  -- server's older copy shows for one tick at most. (James, rt)
  local look = looking(now)
  if look and not was_looking then pres_at, chat_at = -math.huge, -math.huge end
  was_looking = look
  chat.web_tick(cfg, b, publish, now, look) -- (DMs, channels, unread counts and files on their way: lib/page_chat.lua, lib/chatfiles.lua)
  require("ai").tick(proj, cfg, b, publish, now) -- (AI runs: the panel's yes, asks running out, jobs finishing, looking or not: lib/ai.lua)
  require("webnotes").tick(proj, cfg, b, publish, now, look) -- (the bell and the strip while a page looks; Sync and exit's steps either way: lib/webnotes.lua, rt-notes)
  if not look then return end
  -- what this computer's REAPER has open and is doing, and a REAPER action's "show this tab" (lib/webenv.lua, rt-ui1)
  require("webenv").tick(proj, cfg, b, publish, now, nil, published.health and published.health:match('"worst":"(%a+)"'))
  local nav = require("webenv").nav_topic()
  if nav then publish("nav", nav) end
  require("websettings").tick({ proj = proj, cfg = cfg, b = b }, publish, now) -- (Settings, while a page shows it: lib/websettings.lua, rt-ui10b)
  if now - pres_at >= webui.PRESENCE_EVERY then
    pres_at = now
    local ps = reaper.GetPlayStateEx(proj)
    local me, live = { user = cfg.user, playing = ps & 1 == 1, recording = ps & 4 == 4, armed = {} }, require("live")
    for i = 0, reaper.CountTracks(proj) - 1 do
      local tr = reaper.GetTrack(proj, i)
      if live.armed(tr) then me.armed[#me.armed + 1] = select(2, reaper.GetTrackName(tr)) end
    end
    local sync = require("sync")
    local _, who = sync.authority(cfg, b.song, b.room)
    last_who = who
    local pm = webui.presence_model(b.song, b.room, me, require("presence").peers(cfg, b.song, b.room), who,
      function(u) return require("persons").of(cfg.root, u) end) -- (a person's computers as one: lib/persons.lua, rt-people)
    pm.asks = require("claimask").model(b) -- (Claims mode: asks waiting on you, and yours on others. lib/claimask.lua, rt-claims)
    pm.asks.local_asks = require("claimask").local_asks(proj) -- (a big deletion's and StudioSync's Undo's asks: the panel's bar, here too. rt-askweb)
    local okg, mg = pcall(require("groups").may_manage, cfg.root, cfg.user)
    pm.may_grant = okg and mg or nil -- (Admins only: this page may let people edit here)
    publish("presence", pm)
  end
  if now - chat_at >= webui.CHAT_EVERY then
    chat_at = now
    for sc, topic in pairs(webui.CHAT_TOPICS) do
      if sc == "song" or (chat_want[sc] or -math.huge) > now then
        publish(topic, webui.chat_model(chat.read(cfg, b, sc), function(w) return chat.where_label(w, b, sc) end, nil, sc))
      end
    end
  end
  -- Health and Play together: only while a page shows them (lib/webpages.lua)
  require("webpages").tick(proj, cfg, b, publish, last_who, now)
  require("websession").tick(proj, cfg, b, publish, last_who, now) -- (Session: who can edit, claims, the strip's View only, and Rooms: lib/websession.lua, rt-ui6)
  -- (video calls: a message in or out shows at once; who's open is looked at again every second, as their "here"s age out)
  -- (live: call audio starts unticked while StudioSync's live audio runs here, ticked otherwise. James: "fewer things to press")
  if webcall.dirty() or now - rtc_at >= 1 then
    rtc_at = now
    local lok, lst = pcall(require("liveaudio").status)
    publish("rtc", webcall.model(webcall.me(cfg), os.time(), lok and type(lst) == "table" and lst.running))
  end
  webcall.view_tick(proj, publish, now) -- (sharing a screen: REAPER's arrange view for the watchers' notes, lib/webcall.lua. rt-share)
  -- the Song page: only while a page shows it (lib/dawview.lua)
  require("dawview").tick(proj, cfg, b, publish, last_who, now)
  -- the Record page: a phone's take, its play readings and state only while one is open (lib/phonerec.lua)
  require("phonerec").tick(proj, cfg, b, publish, now)
  require("phonedaw").tick(proj, cfg, b, publish, now) -- (and its Project view, while one looks)
  -- the Sheet and Beat pages: only while a page shows one (lib/songsheet.lua)
  require("songsheet").tick(proj, cfg, b, publish, handlers, now)
  -- the Mixer page: only while a page shows it (lib/webmixer.lua)
  require("webmixer").tick(proj, cfg, b, publish, now)
  -- the History page's time lapse: only while a page shows it (lib/webhistory.lua)
  require("webhistory").tick(proj, cfg, b, publish, now)
  require("webdraw").tick(proj, cfg, b, publish, now) -- (the drawing layer, for the Project, Mixer and History pages and the phone: lib/webdraw.lua, rt-draw)
  -- Home (while a page shows it) and everyone's profile (while any page looks): lib/webhome.lua
  require("webhome").tick(proj, cfg, b, publish, now)
  require("hoptry").web_tick(proj, cfg, b, publish, now) -- (the Try tab, while a page shows it: lib/hoptry.lua, rt-hopvst)
  require("webplugins").tick(proj, cfg, b, publish, now) -- (the Plug-ins tab's other subs, while a page shows one: lib/webplugins.lua, rt-ui10a)
  require("invite").web_tick(proj, cfg, b, publish, now) -- (join requests for you, the studio's people, the last ask's answer: lib/invite.lua)
  require("guestweb").tick(proj, cfg, b, publish, now) -- (browser guests: run out, their topics, play readings for their takes: lib/guestweb.lua)
  require("audience").tick(proj, cfg, b, publish, now) -- (listeners: links, what they're told, the public switch: lib/audience.lua, rt-audience)
end
-- While Live sync's loadguard holds its tab (lib/loadguard.lua: REAPER loading or saving, the first look not yet taken), webui.tick doesn't
-- run: only the env topic goes, saying so, and the pages grey their actions meanwhile (findings item 14). (rt-ui1)
function webui.env_loading(proj, cfg, b)
  if not webui.available() or not (b and b.song) or reaper.EnumProjects(-1) ~= proj or not webui.start(cfg) then return end
  require("webenv").tick(proj, cfg, b, publish, reaper.time_precise(), { loading = true })
end

return webui
