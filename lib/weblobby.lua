-- The Studio tab's lobby (docs/rt/ui-web-plan.md 2.3, 2.4, 3.2; Phase 2, rt-ui2): your studios (start one, join one, switch to another), the
-- organising of a studio's projects (pins and archive per person, stage, folders), and the web UI with no studio project in front. James's
-- decision 9 (2026-11-27): Autostart answers the page then. Findings 2026-11-27 item 13 ("better project organisation") and "switching
-- studio without a project open".
--   With a studio project in front, Live sync's webui.tick runs lib/webhome.lua, whose tick publishes the "lobby" topic too and whose
--   action hands {topic = "home", lobby = {...}} here.
--   With none (no project, a project not in a studio, or Live sync not running for the front tab), Autostart calls weblobby.tick on every
--   pass: it starts the server, takes the page's actions through lib/webroute.lua, and publishes env (no project), presence (nobody: the
--   last Live sync's stays in the server otherwise), home (the studio's projects and what's new, lib/webhome.lua), profiles, invite, nav and
--   lobby. The two never poll at once: Autostart polls only while the front tab has no fresh Live sync heartbeat. (James, rt-ui2)
local band = require("band")
local weblobby = { EVERY = 1, STUDIOS_EVERY = 10, SAID_FOR = 20, PINS_MAX = 200, NAME_MAX = 120, FOLDER_MAX = 60, ROOMS_MAX = 12 }
weblobby.LOOK_GRACE = 30 -- seconds a page counts as looking after its last request (webui.LOOK_GRACE)
weblobby.HOLD = 30       -- after REAPER held every script (a gap over 10 s), Live sync's beat is old too: wait this long before taking over

local function str(s, max)
  if type(s) ~= "string" then return nil end
  s = s:gsub("%c", ""):match("^%s*(.-)%s*$")
  if s == "" or #s > (max or weblobby.NAME_MAX) then return nil end
  return s
end

-- ---- pins and archive: <root>/_band/pins/<user>.json, one writer (this computer, for its user), as the chat's own files ------------------
-- t: the file's table (or anything). -> { pins = { song }, archived = { song } }: strings only, no repeats, PINS_MAX each. Pure.
function weblobby.pins_clean(t)
  t = type(t) == "table" and t or {}
  local out = { pins = {}, archived = {} }
  for kind in pairs(out) do
    local seen = {}
    for _, s in ipairs(type(t[kind]) == "table" and t[kind] or {}) do
      s = str(s)
      if s and not seen[s] and #out[kind] < weblobby.PINS_MAX then seen[s] = true; out[kind][#out[kind] + 1] = s end
    end
  end
  return out
end
-- kind: "pins" or "archived"; on: put it in or take it out. -> a new cleaned table (t untouched), or nil for a bad ask. Pure.
function weblobby.pins_set(t, kind, song, on)
  song = str(song)
  if not song or (kind ~= "pins" and kind ~= "archived") then return nil end
  local c = weblobby.pins_clean(t)
  local keep = {}
  for _, s in ipairs(c[kind]) do if s ~= song then keep[#keep + 1] = s end end
  if on then table.insert(keep, 1, song) end -- (newest first; the oldest drop off at PINS_MAX)
  c[kind] = keep
  return weblobby.pins_clean(c)
end
function weblobby.pins_path(root, user)
  if type(root) ~= "string" or type(user) ~= "string" or user == "" or user:find("[%c/\\]") or user:find("..", 1, true) then return nil end
  return root .. "/_band/pins/" .. user .. ".json"
end
-- -> cleaned { pins, archived } for this person in this studio.
function weblobby.pins(cfg)
  local p = cfg and weblobby.pins_path(cfg.root, cfg.user)
  return weblobby.pins_clean(p and band.read_json(p))
end
local function save_pins(cfg, t)
  local p = weblobby.pins_path(cfg.root, cfg.user)
  if not p then return false end
  reaper.RecursiveCreateDirectory(cfg.root .. "/_band/pins", 0)
  band.write_json(p, { user = cfg.user, pins = t.pins, archived = t.archived, at = os.time() }) -- (written whole to a temp file, then moved in)
  return true
end

-- ---- folders: the panel's (lib/page_groups.lua): a project's own folder.json, and _band/folders/<name>.json for one with nothing in it yet --
function weblobby.folders(root, projects)
  local set = {}
  for _, f in ipairs(band.files(root .. "/_band/folders", ".json")) do set[f:sub(1, -6)] = true end
  for _, p in ipairs(projects or {}) do if (p.folder or "") ~= "" then set[p.folder] = true end end
  local names = {}
  for n in pairs(set) do names[#names + 1] = n end
  table.sort(names, function(a, z) return a:lower() < z:lower() end)
  return names
end
function weblobby.folder_of(cfg, song)
  local f = (band.read_json(band.song_dir(cfg, song) .. "/folder.json") or {}).folder
  return type(f) == "string" and f ~= "" and f or nil
end
-- The panel's Remove this folder (rt-wp79): only a folder with no project in it (every project's, not just the ones a guest sees), only one
-- _band/folders lists (so a name is never a path). -> true, or nil + why.
function weblobby.remove_folder(cfg, name)
  local found = false
  for _, f in ipairs(band.files(cfg.root .. "/_band/folders", ".json")) do found = found or f:sub(1, -6) == name end
  if type(name) ~= "string" or not found then return nil, "that folder is gone (or it only exists while a project is in it)" end
  for _, s in ipairs(band.songs({ root = cfg.root, user = "" })) do
    if weblobby.folder_of(cfg, s) == name then return nil, "move its projects out first: a folder with projects in it stays" end
  end
  band.remove(cfg.root .. "/_band/folders/" .. name .. ".json")
  return true
end

-- ---- your studios ---------------------------------------------------------------------------------------------------------------------
-- The studios this computer is in and hasn't left (or had closed by its owner): the panel's live groups (lib/page_groups.lua).
local LS = nil -- (held 2 s: Live sync asks on Home's builds and actions, and each look reads every studio's folder)
function weblobby.live_studios()
  local now = reaper.time_precise()
  if LS and now >= LS.at and now - LS.at < 2 then return LS.list end
  local groups, list = require("groups"), {}
  for _, g in ipairs(band.bands()) do
    local okc, closed = pcall(function() return reaper.file_exists(g.root .. "/_band/closed.json") and groups.closed_ok(g.root) end)
    local oko, old = pcall(groups.is_old, g.root)
    if not (oko and old) and not (okc and closed) then list[#list + 1] = g end
  end
  LS = { at = now, list = list }
  return list
end
-- The studio the Studio tab shows: the one this computer works in ("sync_root", what the panel's Open on a studio sets), else the first one.
-- base: a cfg (Live sync's), or nil (Autostart: this computer's user from ExtState). -> { root, user } or nil (not set up, or no studio).
function weblobby.cfg(base, list)
  local user = base and base.user or reaper.GetExtState(band.SECTION, "user")
  if (user or "") == "" then return nil end
  list = list or weblobby.live_studios()
  local cur = reaper.GetExtState(band.SECTION, "sync_root")
  for _, g in ipairs(list) do if g.root == cur then return { root = g.root, user = user } end end
  if base and base.root then return { root = base.root, user = user } end
  return list[1] and { root = list[1].root, user = user } or nil
end
-- list: live studios ({ root, name, id, waiting, drive }); cur: the root shown; info(root) -> { role, projects, people, quiet }; said: the last
-- action's words. -> the lobby topic: { me, current, studios = { { id, name, role, current, waiting, projects, people, folder, drive, quiet } },
-- said }. folder: the last part of its folder's path only (Show folder names, the panel's; never the path), drive: its cloud folder's name,
-- quiet: days nobody in it has been online, from groups.QUIET_DAYS on (the panel's note). Pure.
function weblobby.model(list, cur, me, info, said)
  local out = { me = me, studios = {}, said = said }
  for _, g in ipairs(list or {}) do
    local i = info and info(g.root) or {}
    local q = tonumber(i.quiet)
    local s = { id = tostring(g.id or g.name), name = tostring(g.name or "?"), role = i.role, current = g.root == cur or nil, waiting = g.waiting or nil,
      projects = tonumber(i.projects), people = {}, folder = str(tostring(g.root or ""):gsub("[/\\]+$", ""):match("([^/\\]+)$")),
      drive = str(g.drive), quiet = q and q >= require("groups").QUIET_DAYS and math.floor(q) or nil }
    for k, u in ipairs(type(i.people) == "table" and i.people or {}) do if k <= 12 and type(u) == "string" then s.people[#s.people + 1] = u end end
    if s.current then out.current = s.id end
    out.studios[#out.studios + 1] = s
  end
  return out
end
local info_memo = {} -- root -> { at, role, projects, people }
local function studio_info(root, user, now)
  local c = info_memo[root]
  if c and now - c.at < weblobby.STUDIOS_EVERY then return c end
  local names, seen = {}, {}
  for _, f in ipairs(band.files(root .. "/plugins", ".json")) do -- (every computer publishes its plug-in list: the studio's members, as the panel counts them)
    local p = band.read_json(root .. "/plugins/" .. f)
    if type(p) == "table" and type(p.user) == "string" and not seen[p.user] then seen[p.user] = true; names[#names + 1] = p.user end
  end
  table.sort(names)
  local okr, role = pcall(require("groups").role, root, user)
  local okq, quiet = pcall(function() return require("services").days_quiet(band.info(root).id) end) -- (held 30 s, read in the background)
  c = { at = now, role = okr and role or nil, projects = #band.songs({ root = root }), people = names, quiet = okq and quiet or nil }
  info_memo[root] = c
  return c
end
-- ---- Getting started (the panel's first-run checklist, lib/page_groups.lua: its steps and state live here now, rt-people2) -----------------
-- Each step ticks itself from what's on disk (beginner review, 0.58.62). s = { in_studio, starter, waiting, others, projects } -> { { text,
-- done } }, or nil once all are done. Pure.
function weblobby.checklist_steps(s)
  local steps = { { "Start a studio, or paste the join code someone sent you", s.in_studio } }
  if s.starter then
    steps[#steps + 1] = { "Share a project: open it in REAPER, then Share at the top of Projects", s.projects }
    steps[#steps + 1] = { "Invite someone: Invite on the studio's card, and send them what it copies", s.others }
  else
    steps[#steps + 1] = { "Get let in: tell whoever invited you that you've joined", s.in_studio and not s.waiting and s.others }
    steps[#steps + 1] = { "Open a project: Projects, then double-click one", s.projects }
  end
  for _, x in ipairs(steps) do if not x[2] then return steps end end
  return nil
end
-- cfg: { root, user } (or nil); list: the live studios. -> the steps for the studio worked in (or the first), or nil: all done, or hidden.
function weblobby.checklist(cfg, list)
  if reaper.GetExtState(band.SECTION, "checklist") == "off" then return nil end
  local user = cfg and cfg.user or reaper.GetExtState(band.SECTION, "user")
  list = list or weblobby.live_studios()
  local g
  for _, x in ipairs(list) do if cfg and x.root == cfg.root then g = x end end
  g = g or list[1]
  local i = g and studio_info(g.root, user, reaper.time_precise()) or { people = {}, projects = 0 }
  local others = false
  for _, n in ipairs(i.people) do if n ~= user then others = true end end
  return weblobby.checklist_steps({ in_studio = g ~= nil, starter = g == nil or (not g.waiting and i.role ~= "member"), waiting = g and g.waiting,
    others = others, projects = i.projects > 0 })
end

-- ---- an invitation or invite link, to the page that asked only (rt-people2) ------------------------------------------------------------------
-- A join code carries the studio's Syncthing id (and a guest's Tailscale key), an invite link a code that lets one computer in: never on a topic
-- another device can read (/api/state is readable with the studio's web token). The asking page sends a one-time pad of random bytes with its
-- action (a POST to 127.0.0.1, read by nobody else); the text goes on the lobby topic only XORed with it, for BOX_FOR seconds.
weblobby.PAD_MAX = 6000 -- bytes in a pad (hex in the action: under the extension's 16 KB action limit)
weblobby.BOX_FOR = 120
-- text, pad (hex, at least as long as the text) -> the boxed text in hex, or nil for a bad or short pad. Pure.
function weblobby.box(text, pad)
  if type(text) ~= "string" or type(pad) ~= "string" or #pad % 2 == 1 or #pad > 2 * weblobby.PAD_MAX or #pad < 2 * #text or pad:find("[^%x]") then return nil end
  local out = {}
  for i = 1, #text do out[i] = string.format("%02x", text:byte(i) ~ tonumber(pad:sub(2 * i - 1, 2 * i), 16)) end
  return table.concat(out)
end

-- ---- Studio > People: invite, invitations, guests (the panel's Invite a collaborator, Settings > Studio > Invitations, Guests) -----------------
-- cfg: the studio shown. -> { studio, may, my_id, links, guests = { { user, device, ends, sees } }, invites = { { id, role, by, ends, used } },
-- guest_for = { { label, days } }, songs }: nothing secret (no code, no token, no key). sees: the projects a guest sees, or nil for every one
-- (lib/access.lua's list as written: the panel's Projects popup, rt-c7).
function weblobby.people(cfg, now)
  local groups, removal = require("groups"), require("removal")
  local okm, may = pcall(groups.may_manage, cfg.root, cfg.user)
  local okl, host = pcall(function() return require("joins").can_make(cfg.root) end)
  local out = { studio = band.info(cfg.root).name, may = okm and may or nil, my_id = require("services").my_device_id() ~= nil or nil,
    links = okl and host ~= nil or nil, guests = {}, invites = {}, guest_for = {}, songs = {} }
  for _, g in ipairs(require("tools").guests(cfg.root)) do
    local okr, set = pcall(require("access").read, cfg.root, g.device)
    local sees
    if okr and type(set) == "table" then
      sees = {}
      for s in pairs(set) do if type(s) == "string" and #sees < 200 then sees[#sees + 1] = s end end
      table.sort(sees)
    end
    out.guests[#out.guests + 1] = { user = tostring(g.user), device = tostring(g.device), ends = removal.when(g.ends, now), sees = sees }
  end
  for _, r in ipairs(require("joins").list(cfg.root, now)) do
    out.invites[#out.invites + 1] = { id = r.id, role = r.role, by = r.by, ends = removal.when(r.ends, now),
      used = r.used and (band.clean(tostring(r.used.name or "")) ~= "" and band.clean(tostring(r.used.name)) or "a collaborator") or nil }
  end
  for _, c in ipairs(removal.GUEST_FOR) do out.guest_for[#out.guest_for + 1] = { label = c[1], days = c[2] } end
  for k, s in ipairs(band.songs({ root = cfg.root, user = "" })) do if k <= 200 then out.songs[#out.songs + 1] = s end end
  return out
end

local L = { said = nil }
function weblobby.build(cfg, now)
  local list = weblobby.live_studios()
  local m = weblobby.model(list, cfg and cfg.root, cfg and cfg.user, function(root) return studio_info(root, cfg.user, now) end,
    L.said and os.time() - L.said.at < weblobby.SAID_FOR and L.said or nil)
  -- (each its own pcall: one that can't be read leaves the rest. rt-people2)
  local okc, steps = pcall(weblobby.checklist, cfg, list)
  if okc and steps then
    m.checklist = {}
    for _, x in ipairs(steps) do m.checklist[#m.checklist + 1] = { text = x[1], done = x[2] and true or nil } end
  end
  local okd, drive = pcall(require, "drive")
  if okd then pcall(function() m.drive = { label = drive.label(drive.service() ~= "" and drive.service() or "google"), on = drive.wanted() } end) end
  pcall(function()
    local groups, base, old = require("groups"), reaper.GetExtState(band.SECTION, "sync_root"), {}
    for _, o in ipairs(groups.old()) do
      local can, why = groups.copy_deletable(o, base)
      old[#old + 1] = { key = band.code_hash(tostring(o.root)), name = tostring(o.name or "?"), can = can or nil, why = not can and why or nil }
    end
    m.old = old
  end)
  if cfg then
    local okp, p = pcall(weblobby.people, cfg, os.time())
    m.people = okp and p or nil
  end
  if L.box and os.time() - L.box.at < weblobby.BOX_FOR then m.box = L.box end
  if cfg then -- (Projects' own: templates, Keep every project, a delete running. rt-wp79)
    pcall(function()
      m.templates = {}
      for k, t in ipairs(require("extras").templates(cfg)) do if k <= 50 then m.templates[k] = t end end
    end)
    m.keep_all = require("songsync").keep_all() or nil
  end
  if L.copy then m.copy = { words = L.copy.words } end -- (song names only: the job's question names local folders, so REAPER asks it)
  return m
end

-- ---- Delete my local copy, started from the page (rt-wp79): lib/localcopy.lua's job, a slice each pass of whoever answers the page --------
-- As the panel's local_copy_job: its question in REAPER's own box (it names this computer's folders: never on a topic), its result in the said line.
-- -> true when what the page shows changed.
function weblobby.copy_step()
  if not L.copy then return false end
  local copy = require("localcopy")
  local j = copy.job
  if j then copy.tick(); j = copy.job end
  if j and j.ask then copy.answer(reaper.MB(j.ask, "StudioSync", 4) == 6); j = copy.job end
  if not j or j.finished then -- (or the panel finished it, or Stop)
    local lines = {}
    if j and #j.done > 0 then lines[#lines + 1] = "Deleted this computer's copy of " .. table.concat(j.done, ", ") .. "." end
    if j and #j.skipped > 0 then lines[#lines + 1] = "Left as it was: " .. table.concat(j.skipped, "; ") .. "." end
    if j then copy.cancel() end
    L.copy = nil
    if #lines > 0 then L.said = { ok = #j.done > 0 or nil, text = table.concat(lines, " "), at = os.time() }; band.log(L.said.text) end
    return true
  end
  if j.words ~= L.copy.words then L.copy.words = j.words; return true end
  return false
end

-- ---- what the page sends: { topic = "home", lobby = { ... } } -------------------------------------------------------------------------------
local function known_song(cfg, song)
  for _, s in ipairs(band.songs(cfg)) do if s == song then return true end end
  return false
end
local function run_script(name)
  local dir = debug.getinfo(1, "S").source:match("^@?(.*)[/\\]lib[/\\][^/\\]+$") or "."
  local id = reaper.AddRemoveReaScript(true, 0, dir .. "/" .. name, true)
  if not id or id <= 0 then return false end
  reaper.Main_OnCommand(id, 0)
  return true
end
-- ---- People's and Your studios' own (rt-people2): each through the panel's call -----------------------------------------------------------
local LOCAL_ONLY = { "invite", "link", "revoke", "guest_end", "guest_longer", "guest_songs", "rename", "leave", "delete", "keep", "checklist" }
local function find_studio(id)
  for _, g in ipairs(weblobby.live_studios()) do if tostring(g.id) == id then return g end end
end
local function find_old(key)
  for _, o in ipairs(require("groups").old()) do if type(key) == "string" and band.code_hash(tostring(o.root)) == key then return o end end
end
-- The page's request id and pad, checked. -> id, pad, or nil + why.
local function asker(r)
  local id, pad = r.id, r.pad
  if type(id) ~= "string" or not id:match("^%w+$") or #id > 40 then return nil, "the web page's request had no id" end
  if type(pad) ~= "string" or #pad > 2 * weblobby.PAD_MAX or pad:find("[^%x]") then return nil, "the web page's request had no pad to send it back in" end
  return id, pad
end
local function boxed(id, pad, text, what)
  local box = weblobby.box(text, pad)
  if not box then return false, "the invitation is longer than the page's pad: nothing sent" end
  L.box = { id = id, box = box, what = what, at = os.time() }
  if reaper.CF_SetClipboard then band.copy(text) end -- (on this computer's clipboard too, as the panel's window does; the log says only "copied")
  return true
end
function weblobby.people_act(cfg, x)
  local groups, now = require("groups"), os.time()
  if x.invite ~= nil then -- { kind = "member" | "guest", who = "new" | "has" | "both", days, date, songs, again, id, pad }
    local r = type(x.invite) == "table" and x.invite or {}
    local id, pad = asker(r)
    if not id then return false, pad end
    local who = (r.who == "new" or r.who == "has") and r.who or nil
    local info = band.info(cfg.root)
    if r.again == true then -- (the same invitation for someone else: "who is it for" changed, no new token. The panel's window's radio buttons)
      local inv = L.inv
      if not (inv and inv.root == cfg.root and now - inv.at < 600) then return false, "make the invitation again: that one is gone" end
      local ok, why = boxed(id, pad, require("services").invite_text(inv.parts.id, info, inv.parts.key, who, inv.parts.token or nil), "invite")
      return ok, ok and "the invitation, put for " .. (who == "new" and "someone new" or who == "has" and "someone with StudioSync" or "either") or why
    end
    local services, tools = require("services"), require("tools")
    local my_id = services.my_device_id()
    if not my_id then return false, "Waiting for Syncthing: it has to be running here to make an invitation" end
    local parts
    if r.kind == "guest" then
      local ends
      if type(r.date) == "string" and r.date ~= "" then ends = require("removal").parse_day(r.date:sub(1, 20), now)
      else for _, c in ipairs(require("removal").GUEST_FOR) do if c[2] == r.days then ends = now + c[2] * require("removal").DAY end end end
      if not ends then return false, "a guest invitation needs when their time ends: a choice, or a future day as YYYY-MM-DD" end
      local songs
      if type(r.songs) == "table" then
        songs = {}
        for _, s in ipairs(r.songs) do if #songs < 200 and str(s) and known_song(cfg, s) then songs[#songs + 1] = s end end
        if #songs == 0 then return false, "tick the projects the guest sees, or pick Every project" end
        table.sort(songs)
      end
      local text
      text, parts = tools.guest_invite(cfg.root, my_id, ends, songs, nil, now)
      if not text then return false, "no guest invitation: the log says why" end
    else
      parts = { id = my_id }
      tools.invite_token(services.invite_text(my_id, info), info, parts)
    end
    L.inv = { root = cfg.root, parts = parts, at = now }
    local ok, why = boxed(id, pad, services.invite_text(parts.id, info, parts.key, who, parts.token or nil), "invite")
    if not ok then return false, why end
    return true, "an invitation to " .. info.name .. " is on the web page" .. (reaper.CF_SetClipboard and " and your clipboard" or "") .. ": send it to them" ..
      (parts.token and " (its invitation line lets them in by itself, once, within 2 days)" or " (when they've run it, Let them in shows here)")
  end
  if x.link ~= nil then -- { role, id, pad }: Settings' Copy invite link (member) / (guest)
    local r = type(x.link) == "table" and x.link or {}
    local id, pad = asker(r)
    if not id then return false, pad end
    local link, why = require("invite").make_code(cfg.root, r.role == "guest" and "guest" or "member")
    if not link then return false, tostring(why) end
    local ok, bwhy = boxed(id, pad, link, "link")
    return ok, ok and ("an invite link to " .. band.info(cfg.root).name .. " is on the web page: it works once, within a day") or bwhy
  end
  if x.revoke ~= nil then
    if not groups.may_manage(cfg.root, cfg.user) then return false, "only the owner or an admin revokes invitations" end
    local found
    for _, r in ipairs(require("joins").list(cfg.root, now)) do if r.id == x.revoke and not r.used then found = r end end
    if not found then return false, "that invitation is gone (used, run out or revoked)" end
    require("joins").revoke(cfg.root, found.id)
    return true, "an invitation to " .. band.info(cfg.root).name .. " was revoked: it lets nobody in now"
  end
  if x.guest_end ~= nil then
    if not groups.may_manage(cfg.root, cfg.user) then return false, "only the owner or an admin ends a guest's time" end
    if x.sure ~= true then return false, "End now wasn't sure: nothing done" end
    for _, g in ipairs(require("tools").guests(cfg.root)) do
      if g.device == x.guest_end then
        require("tools").guest_end(g.device, cfg.user, now)
        return true, g.user .. "'s time as a guest is over: nothing syncs with their computer from a minute from now"
      end
    end
    return false, "that guest's time is over already"
  end
  if x.guest_longer ~= nil or x.guest_songs ~= nil then -- (the panel's Longer and Projects on a guest: owner and admins, rt-c7)
    if not groups.may_manage(cfg.root, cfg.user) then return false, "only the owner or an admin changes a guest's time or projects" end
    local r = type(x.guest_longer or x.guest_songs) == "table" and (x.guest_longer or x.guest_songs) or {}
    local g
    for _, y in ipairs(require("tools").guests(cfg.root)) do if y.device == r.device then g = y end end
    if not g then return false, "that guest's time is over already" end
    if x.guest_longer ~= nil then
      local days
      for _, c in ipairs(require("removal").GUEST_FOR) do if c[2] == r.days then days = c[2] end end
      if not days then return false, "Longer takes one of the choices: 1 day to 1 month" end
      local ends = require("tools").guest_longer(cfg.root, g.device, days, now)
      return true, g.user .. " is a guest until " .. require("removal").when(ends, now) .. " now"
    end
    local acc = require("access")
    if r.all == true then acc.clear(cfg.root, g.device, cfg.user); return true, g.user .. " sees every project now" end
    if type(r.songs) ~= "table" then return false, "the web page didn't say which projects" end
    local songs = {}
    for _, s in ipairs(r.songs) do if #songs < 200 and str(s) and known_song(cfg, s) then songs[#songs + 1] = s end end
    acc.set(cfg.root, g.device, songs, cfg.user)
    return true, #songs == 0 and (g.user .. " sees no project now") or (g.user .. " sees " .. table.concat(songs, ", ") .. " now")
  end
  if x.rename ~= nil then
    local r = type(x.rename) == "table" and x.rename or {}
    local g = type(r.studio) == "string" and find_studio(r.studio)
    if not g then return false, "the web page asked for a studio this computer isn't in" end
    if not reaper.file_exists(g.root .. "/_band/band.json") then return false, "its files haven't arrived yet: rename it once they have" end
    local new, why = groups.rename(g.root, type(r.name) == "string" and r.name:sub(1, 200) or "", cfg.user)
    if not new then return false, tostring(why) end
    return true, "renamed " .. g.name .. " to " .. new .. ": everyone in it sees the new name"
  end
  if x.leave ~= nil then
    local g = type(x.leave) == "string" and find_studio(x.leave)
    if not g then return false, "the web page asked for a studio this computer isn't in" end
    if x.sure ~= true then return false, "Leave wasn't sure: nothing done" end -- (the page asks the panel's question first)
    local said, why = groups.step_out(g.root, cfg.user, #weblobby.live_studios() == 1)
    return said ~= nil, said or tostring(why)
  end
  if x.delete ~= nil or x.keep ~= nil then
    local o = find_old(x.delete or x.keep)
    if not o then return false, "that studio isn't on the closed or left list here" end
    if x.keep ~= nil then groups.forget_old(o.root); return true, nil end
    local can, why = groups.copy_deletable(o, reaper.GetExtState(band.SECTION, "sync_root"))
    if not can then return false, tostring(why) end
    if x.sure ~= true then return false, "Delete my copy wasn't sure: nothing done" end
    local left = require("localcopy").delete_group(o.root)
    return true, left > 0 and ("some of " .. tostring(o.name) .. " is still in use: restart REAPER and delete what's left of " .. tostring(o.root)) or ("deleted this computer's copy of " .. tostring(o.name))
  end
  if x.checklist == "hide" then reaper.SetExtState(band.SECTION, "checklist", "off", true); return true, nil end
  return false, nil
end

-- ---- Projects' own (rt-wp79, WP7): New from template, Keep every project, Remove this folder, Delete my local copy, each the panel's call ----
local PROJ_LOCAL = { "template", "keep_all", "rmfolder", "local_delete", "local_stop", "close_point" }
function weblobby.projects_act(cfg, x)
  if x.close_point ~= nil then -- (the tab History's Open this point made, in front: closed, rt-c7)
    local said, ok = require("histhear").close_point()
    return ok, said
  end
  if x.template ~= nil then -- (a new untitled tab from the studio's template: extras.open_template, as the panel's New from template)
    for _, t in ipairs(require("extras").templates(cfg)) do
      if t == x.template then
        if not require("extras").open_template(cfg, t) then return false, "couldn't open the template " .. t end
        return true, "a new tab from the template " .. t .. ": name it, then Share it with the studio"
      end
    end
    return false, "the web page named a template this studio doesn't have"
  end
  if x.keep_all ~= nil then
    require("songsync").set_keep_all(cfg, x.keep_all == true)
    return true, x.keep_all == true and "every project comes to this computer in full now" or "a project comes to this computer in full once you open it here"
  end
  if x.rmfolder ~= nil then
    if x.sure ~= true then return false, "Remove this folder wasn't sure: nothing done" end -- (the page asks first)
    local ok, why = weblobby.remove_folder(cfg, x.rmfolder)
    return ok == true, ok and ("removed the folder " .. x.rmfolder) or why
  end
  local copy = require("localcopy")
  if x.local_stop ~= nil then
    if not L.copy then return false, "no delete is running from the web page" end
    copy.cancel()
    return true, "stopped deleting this computer's copy (what's gone already stays in the Recycle Bin or Trash)"
  end
  -- local_delete = { song } or { folder }: lib/localcopy.lua's job, which asks in REAPER project by project (weblobby.copy_step)
  if copy.job then return false, "a delete is running already: wait for it, or Stop it" end
  local r, ss, songs = type(x.local_delete) == "table" and x.local_delete or {}, require("songsync"), {}
  if r.song ~= nil then
    if not (str(r.song) and known_song(cfg, r.song)) then return false, "the web page named a project this studio doesn't have" end
    if not ss.is_here(cfg, r.song) then return false, "only " .. r.song .. "'s listing is on this computer: opening it brings the rest" end
    songs[1] = r.song
  elseif type(r.folder) == "string" then
    for _, s in ipairs(band.songs(cfg)) do if weblobby.folder_of(cfg, s) == r.folder and ss.is_here(cfg, s) then songs[#songs + 1] = s end end
    if #songs == 0 then return false, "nothing in that folder is on this computer in full" end
  else return false, "the web page didn't say what to delete" end
  local ok, why = copy.start(cfg.root, cfg.user, songs)
  if not ok then return false, tostring(why) end
  L.copy = { words = "Getting ready" }
  return true, "deleting this computer's copy of " .. table.concat(songs, ", ") .. ": REAPER asks first, project by project"
end

-- cfg: the studio shown (weblobby.cfg); x: the lobby table; here: a page on this computer sent it (StudioSync_WebUIPollHere). Starting,
-- joining and sharing change this computer and may open REAPER's own boxes: this computer only. -> ok, words for the log and the page.
function weblobby.act(cfg, x, here)
  if type(x) ~= "table" or not cfg then return false, nil end
  for _, k in ipairs(LOCAL_ONLY) do -- (invitations, guests, rename, leave, delete: this computer's page only, before any model call. rt-people2)
    if x[k] ~= nil then
      if not here then return false, "inviting, renaming, leaving or deleting a studio is done on the computer itself, not from another device" end
      return weblobby.people_act(cfg, x)
    end
  end
  for _, k in ipairs(PROJ_LOCAL) do -- (a new tab, this computer's downloads, a folder, this computer's files: the computer itself only. rt-wp79)
    if x[k] ~= nil then
      if not here then return false, "templates, Keep every project, removing a folder, deleting a local copy and closing a tab are done on the computer itself, not from another device" end
      return weblobby.projects_act(cfg, x)
    end
  end
  if x.use ~= nil then -- (switch studio: the one this computer works in from now on, as the panel's Open on a studio card)
    for _, g in ipairs(weblobby.live_studios()) do
      if tostring(g.id) == x.use then band.use_band(g.root); return true, "working in " .. g.name .. " now (from the web page)" end
    end
    return false, "the web page asked for a studio this computer isn't in"
  end
  if x.start ~= nil or x.join ~= nil or x.share ~= nil then
    if not here then return false, "starting, joining or sharing a studio is done on the computer itself, not from another device" end
    local services = require("services")
    if (x.start ~= nil or x.join ~= nil) and services.ensure_syncthing() == "started" then return false, "Starting Syncthing: press it again in a few seconds" end
    if x.start ~= nil then
      if x.drive ~= nil then -- (the panel's "Keep a copy on <drive>" box: rt-people2)
        reaper.SetExtState(band.SECTION, "drive make", x.drive == true and "" or "off", true)
        if x.drive == true and reaper.GetExtState(band.SECTION, "drive_root") == "off" then reaper.SetExtState(band.SECTION, "drive_root", "", true) end
      end
      local root, why = services.new_band(cfg, type(x.start) == "string" and x.start:sub(1, 200) or "")
      if not root then return false, tostring(why) end
      local okd, drive = pcall(require, "drive")
      local made = okd and drive.wanted() and drive.make(band.info(root).drive)
      return true, "started " .. band.info(root).name .. (made and (": made " .. band.info(root).drive .. " in your cloud drive too, share it with the others there") or "")
    end
    if x.join ~= nil then
      local code = type(x.join) == "string" and #x.join <= 8000 and services.parse_join(x.join)
      if not code then return false, "That isn't a join code: ask them to press Invite and send it again." end
      local root, why = services.join_band(cfg, code)
      if not root then return false, tostring(why) end
      local asking = code.invite and (why == "back" or not reaper.file_exists(root .. "/_band/band.json")) -- (the panel's: lib/page_groups.lua)
      if asking then require("joins").request(root, code.invite) end
      local name = band.info(root).name
      -- (the panel's "Sign in?" box: the page's tick, shown when the message holds a Tailscale guest key. rt-people2)
      local ts = ""
      if code.key and x.tailscale == true then
        ts = services.tailscale_join(code.key) and " Signing in to their Tailscale network as a guest (Tailscale's own menu switches back)." or " Tailscale isn't installed here: Time-sync and Jam need it, the rest works without."
      elseif code.key then ts = " Their invitation can also sign this computer in to their Tailscale network as a guest: paste it again with that ticked." end
      return true, (why == "already" and ("you're already in " .. name) or asking and ("joined " .. name .. ": the invitation asks their computer to let you in. Its projects arrive after that.")
        or ("joined " .. name .. ": ask whoever invited you to let you in. Its projects arrive after that.")) .. ts
    end
    -- share: the front tab, into the studio shown (the panel's "Share <tab> with <studio>": Publish session asks the rest in REAPER)
    if band.binding(reaper.EnumProjects(-1)) then return false, "the project in front is shared already" end
    band.use_band(cfg.root)
    return run_script("StudioSync - Publish session.lua"), "sharing the project in front with " .. band.info(cfg.root).name .. ": REAPER asks the rest"
  end
  if x.newfolder ~= nil then -- (a folder with nothing in it yet: the panel's New folder)
    local to = str(band.clean(type(x.newfolder) == "string" and x.newfolder or ""), weblobby.FOLDER_MAX)
    if not to then return false, "a folder needs a short name" end
    reaper.RecursiveCreateDirectory(cfg.root .. "/_band/folders", 0)
    band.write_json(cfg.root .. "/_band/folders/" .. to .. ".json", { name = to })
    return true, "made the folder " .. to
  end
  local song = str(x.song)
  if not song or not known_song(cfg, song) then return false, "the web page named a project this studio doesn't have" end
  if x.pin ~= nil or x.archive ~= nil then
    local kind, on = "pins", x.pin == true
    if x.pin == nil then kind, on = "archived", x.archive == true end
    local t = weblobby.pins_set(weblobby.pins(cfg), kind, song, on)
    if not (t and save_pins(cfg, t)) then return false, "couldn't keep that" end
    return true, nil
  end
  if x.stage ~= nil then
    local extras, to = require("extras"), nil
    for _, s in ipairs(extras.STAGES) do if s == x.stage then to = s end end
    if x.stage ~= "" and not to then return false, "no such stage" end
    extras.set_stage(cfg.root, song, to, cfg.user)
    return true, song .. ": " .. (to or "no stage")
  end
  if x.folder ~= nil then -- ("": out of its folder; a new name is a new folder, listed from the project's own folder.json)
    local to = x.folder == "" and "" or str(band.clean(type(x.folder) == "string" and x.folder or ""), weblobby.FOLDER_MAX)
    if not to then return false, "a folder needs a short name" end
    require("chooser").set_folder(cfg, song, to)
    return true, song .. (to == "" and ": out of its folder" or (": in " .. to))
  end
  return false, nil
end
-- From webhome.action. -> words for the log.
function weblobby.action(cfg, x)
  local here = reaper.StudioSync_WebUIPollHere ~= nil and reaper.StudioSync_WebUIPollHere() == 1
  local ok, okv, said = pcall(weblobby.act, cfg, x, here)
  if not ok then okv, said = false, "the web page's studio change couldn't be made: " .. tostring(okv) end
  info_memo, LS = {}, nil
  if said then L.said = { ok = okv == true or nil, text = said, at = os.time() } end
  return said
end

-- ---- Autostart: the page with no studio project in front ----------------------------------------------------------------------------------
-- -> the env topic for the lobby: what REAPER has open, no project (the project tabs hide), the studio shown (cfg: Chat shows its chat, rt-c6).
function weblobby.env(front, cfg)
  local webenv, tabs, i = require("webenv"), {}, 0
  while i < webenv.TABS_MAX do
    local p = reaper.EnumProjects(i)
    if not p then break end
    tabs[#tabs + 1] = { name = reaper.GetProjectName(p), live = band.live_here(p), front = p == front or nil }
    i = i + 1
  end
  local ps = reaper.GetPlayStateEx(front)
  local studios = {}
  local user = reaper.GetExtState(band.SECTION, "user")
  for _, g in ipairs(weblobby.live_studios()) do
    local okr, role = pcall(require("groups").role, g.root, user)
    studios[#studios + 1] = { name = g.name, role = okr and role or nil }
  end
  return webenv.model({ ver = band.VERSION, ext = reaper.GetExtState(band.SECTION, "menu extension"), computer = user, user = user,
    studio = cfg and cfg.root and band.info(cfg.root).name or nil,
    health = reaper.GetExtState(band.SECTION, "sync problem") ~= "" and "red" or nil,
    front = { name = reaper.GetProjectName(front), shared = band.binding(front) ~= nil, loading = require("loadguard").busy(), tracks = reaper.CountTracks(front),
      point = front == reaper.EnumProjects(-1) and require("histhear").is_point(select(2, reaper.EnumProjects(-1))) }, -- (History's Open this point: Close it, rt-c7)
    tabs = tabs, transport = { playing = ps & 1 == 1, recording = ps & 4 == 4, paused = ps & 2 == 2 }, studios = studios })
end
local A = { last = nil, hold = -math.huge, on = false, at = -math.huge, published = {}, served = false, seen = -math.huge }
local function publish(topic, t)
  local s = band.json_encode(t)
  if A.published[topic] ~= s then A.published[topic] = s; reaper.StudioSync_WebUIPublish(topic, s) end
end
local function looking(now)
  local s = reaper.StudioSync_WebUIStatus() or ""
  local served = s:match('"served":(%d+)')
  if served ~= A.served then A.served, A.seen = served, now end
  return (tonumber(s:match('"clients":(%d+)')) or 0) > 0 or now - A.seen < weblobby.LOOK_GRACE
end
-- Does Autostart answer the page now? live: the front tab's Live sync beat is fresh (band.live_here(front, 30): Live sync clears it when it
-- stops); held: REAPER held every script a moment ago. Pure.
function weblobby.answers(live, held) return not live and not held end
-- ---- Chat with no project (rt-c6; rt-ui2's "Left for later"): the studio's own chat, its channels and DMs, as Live sync's lib/webui.lua builds
-- them, without This project and This room (page_chat refuses those with no project). Studio's chat reads every project's, so it's built only
-- while a page shows it (its "want"), as Live sync does.
local CW = { band = -math.huge, at = -math.huge, err = nil }
-- c: webroute's { proj, cfg, b (no song), url }; a: the chat action; here: from a page on this computer. -> words for the log, or nil.
function weblobby.chat_action(c, a, here)
  if a.want == "band" then CW.band = reaper.time_precise() + weblobby.LOOK_GRACE end
  CW.at = -math.huge -- (what was just sent shows at once)
  return require("page_chat").web_action(c.cfg, c.b, a, here)
end
function weblobby.chat_tick(cfg, b, publish, now)
  local ok, e = pcall(function()
    local chat, webui = require("page_chat"), require("webui")
    chat.web_tick(cfg, b, publish, now, true) -- (the conversation list and unread counts, DMs and channels shown, files on their way)
    if CW.band > now and now - CW.at >= webui.CHAT_EVERY then
      CW.at = now
      publish(webui.CHAT_TOPICS.band, webui.chat_model(chat.read(cfg, b, "band"), function(w) return chat.where_label(w, b, "band") end, nil, "band"))
    end
  end)
  local err = not ok and tostring(e) or nil
  if err and err ~= CW.err then band.log("the web page's chat with no project open: " .. err) end -- (once per new error, not every second)
  CW.err = err
end
-- Autostart's every pass (after its hidden-renderer check). Cheap when the extension has no web UI or Live sync answers.
function weblobby.tick()
  local webui = require("webui")
  if not webui.available() then return end
  local now = reaper.time_precise()
  if A.last and now - A.last > 10 then A.hold = now + weblobby.HOLD end
  A.last = now
  local front = reaper.EnumProjects(-1)
  local on = weblobby.answers(band.live_here(front, 30), now < A.hold)
  if on ~= A.on then A.on, A.published, A.at = on, {}, -math.huge; require("webroute").reset() end -- (Live sync published in between: all again)
  if not on then return end
  local cfg = weblobby.cfg(nil)
  if not (cfg and webui.start(cfg)) then return end
  local busy = require("loadguard").busy()
  local b = { room = "main" } -- (no project: lib/webhome.lua builds the studio's projects with none current)
  if not busy then -- (REAPER loading or saving: nothing opened or changed now, findings item 14; the actions wait in the queue)
    local route, url = require("webroute"), webui.local_url(webui.status().port)
    for _ = 1, 20 do
      local s = reaper.StudioSync_WebUIPoll()
      if s == nil or s == "" then break end
      local said = route.run(s, { proj = front, cfg = cfg, b = b, url = url })
      if said then band.log(said) end
    end
  end
  if now - A.at < weblobby.EVERY or not looking(now) then return end
  A.at = now
  publish("env", weblobby.env(front, cfg))
  publish("presence", { people = {}, claims = {} }) -- (nobody here: the last Live sync's stays in the server otherwise, and its project with it)
  local nav = require("webenv").nav_topic()
  if nav then publish("nav", nav) end
  if busy then return end
  require("webhome").tick(front, cfg, b, publish, now) -- (profiles, home and lobby)
  require("invite").web_tick(front, cfg, b, publish, now) -- (join requests for you, Ask... and Link on the project cards)
  require("websettings").tick({ proj = front, cfg = cfg, b = b }, publish, now) -- (Settings, while a page shows it; rt-uifix1)
  require("webnotes").tick(front, cfg, nil, publish, now, true) -- (the bell and the strip with no project: join asks, a copied project, toasts. rt-notes)
  weblobby.chat_tick(cfg, b, publish, now) -- (Chat with no project: the studio's chat, channels and DMs. rt-c6)
end
function weblobby._reset() L, A, info_memo, LS = { said = nil }, { last = nil, hold = -math.huge, on = false, at = -math.huge, published = {}, served = false, seen = -math.huge }, {}, nil end

return weblobby
