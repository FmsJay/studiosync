-- rt-people2 (WP3 of docs/rt/rt-parity.md, docs/rt/rt-people2.md): onboarding and Studio > People in the web view. Each lobby action goes
-- through the panel's own model call (tools.invite_token / guest_invite / guest_end, invite.make_code, joins.revoke, groups.rename /
-- step_out / copy_deletable / forget_old, localcopy.delete_group, services.tailscale_join, the drive box's ExtState); a page on another
-- device is refused before any of them; an invitation or invite link reaches no shared topic or the log, only the asking page's one-time pad
-- box. The page itself runs in tests/rt_people_browser.mjs. Lua 5.4, from the repo root.
package.path = "lib/?.lua;" .. package.path
local clock, T, ext, logs, clip, files = 1000, 1800000000, {}, {}, {}, {}
local real_time = os.time
os.time = function(t) if t then return real_time(t) end return T end
local here, dirs = 1, {}
reaper = setmetatable({
  time_precise = function() return clock end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  EnumProjects = function(i) if i == -1 or i == 0 then return "P1" end end,
  file_exists = function(p) return files[p] ~= nil end,
  EnumerateFiles = function(d, i) return i == 0 and dirs[d] or nil end,
  EnumerateSubdirectories = function() return nil end,
  RecursiveCreateDirectory = function() return 1 end,
  StudioSync_WebUIPollHere = function() return here end,
  CF_SetClipboard = function(t) clip[#clip + 1] = t end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() return "" end end end })
local band = require("band")
band.log = function(t) logs[#logs + 1] = t end
band.read_json = function() return nil end
band.write_json = function() end
band.files = function() return {} end
local studios = { { root = "C:/Chilio", name = "Chilio", id = "chilio-1" }, { root = "C:/Other", name = "Other", id = "other-2" } }
band.bands = function() return studios end
band.info = function(root) return { name = root == "C:/Chilio" and "Chilio" or root == "C:/Other" and "Other" or "Old", id = root == "C:/Chilio" and "chilio-1" or "other-2" } end
band.songs = function(cfg) return cfg.root == "C:/Chilio" and { "Cross Test", "Night Drive" } or {} end
local calls = {}
local function spy(name, ret, ret2) return function(...) calls[#calls + 1] = { name, ... }; return ret, ret2 end end
local function called(name) for _, c in ipairs(calls) do if c[1] == name then return c end end end
local function reset() for i = #calls, 1, -1 do calls[i] = nil end; for i = #logs, 1, -1 do logs[i] = nil end; for i = #clip, 1, -1 do clip[i] = nil end end

-- ---- the real groups.step_out and copy_deletable (the panel's Leave / Close and Delete my copy call them too) ----------------------------------
local groups = require("groups")
do
  local role = "member"
  groups.role = function() return role end
  groups.close, groups.leave = spy("groups.close", true), spy("groups.leave", true)
  package.loaded.services = { days_quiet = function() return 9 end }
  assert(groups.step_out("C:/Chilio", "James", false):find("^left Chilio") and called("groups.leave")[4] == true, "a member leaves (quiet 9 days: over)")
  reset()
  role = "owner"
  assert(groups.step_out("C:/Chilio", "James", false):find("^closed Chilio") and called("groups.close") and not called("groups.leave"), "the owner closes it for everyone")
  groups.close = function() return nil, "Stop recording first." end
  local s, why = groups.step_out("C:/Chilio", "James", false)
  assert(s == nil and why == "Stop recording first.", "a refusal is said")
  ext["BandSync/leaving"] = band.json_encode({ { id = "other-2", at = T } })
  assert(select(2, groups.copy_deletable({ root = "C:/Chilio" }, "C:/Chilio")):find("still set to it"), "not the studio this computer is set to")
  assert(select(2, groups.copy_deletable({ root = "C:/Other" }, "C:/Chilio")):find("letting it go"), "not while Syncthing lets it go")
  ext["BandSync/leaving"] = nil
  assert(select(2, groups.copy_deletable({ root = "C:/Other" }, "C:/Chilio")):find("Nothing of it"), "nothing left of it")
  dirs["C:/Other"] = "x.json"
  assert(groups.copy_deletable({ root = "C:/Other" }, "C:/Chilio") == true, "deletable")
end

-- ---- the stand-ins under weblobby (the real tools, weblobby, webroute) ------------------------------------------------------------------------
local olds = { { root = "C:/Old", name = "Old", id = "old-3" } }
local role = "owner"
package.loaded.groups = { role = function() return role end, may_manage = function() return role ~= "member" end, is_old = function() return false end,
  closed_ok = function() return false end, old = function() return olds end, forget_old = spy("groups.forget_old"),
  copy_deletable = function(o, base) calls[#calls + 1] = { "groups.copy_deletable", o.root, base }; return true end,
  rename = function(root, name, by) calls[#calls + 1] = { "groups.rename", root, name, by }; return name end,
  step_out = function(root, me, alone) calls[#calls + 1] = { "groups.step_out", root, me, alone }; return "left " .. root end }
local MYID = "AAAAAAA-BBBBBBB-CCCCCCC-DDDDDDD-EEEEEEE-FFFFFFF-GGGGGGG-HHHHHHH"
local TOKEN = "studiosync-invite:chilio-1:" .. string.rep("a", 32) .. ":member:1800172800:james-main.tail1.ts.net:" .. MYID .. ":" .. string.rep("b", 128) .. ":Chilio"
local TSKEY = "tskey-auth-kSECRET-xyz"
package.loaded.services = {
  my_device_id = function() return MYID end, ensure_syncthing = function() return true end,
  invite_text = function(id, info, key, who, token)
    return "Join " .. info.name .. " (" .. tostring(who) .. ")\n" .. (token or ("studiosync-join:" .. id .. ":" .. info.id .. ":" .. info.name)) .. (key and ("\nTailscale key: " .. key) or "")
  end,
  has_token_for = function() return calls.ts == true end, studio_net = function() return "tail1.ts.net" end,
  guest_invite = function(id, info, root, ends) calls[#calls + 1] = { "services.guest_invite", root, ends }; return "Join " .. info.name .. "\nTailscale key: " .. TSKEY, { id = id, key = TSKEY } end,
  new_band = function(cfg, name) calls[#calls + 1] = { "services.new_band", name }; return "C:/" .. name end,
  parse_join = function(t) return t:find("studiosync%-join") and { id = "X", band = "b", name = "Band", key = t:match("tskey%-auth%-[%w%-]+") } or nil end,
  join_band = function() return "C:/Band", nil end, tailscale_join = spy("services.tailscale_join", true),
}
package.loaded.removal = { GUEST_FOR = { { "1 day", 1 }, { "1 week", 7 } }, DAY = 86400, when = function() return "in a week" end,
  parse_day = function(s, now) return s == "2026-12-24" and now + 10 * 86400 or nil end,
  add_invite = function(root, ends, by, now, songs) calls[#calls + 1] = { "removal.add_invite", root, ends, by, songs }; return now end,
  end_invite = spy("removal.end_invite"),
  guests = function() return { { user = "Gus", device = "GUSDEV", ends = T + 86400 } } end, guest_ends = spy("removal.guest_ends") }
local made_token = TOKEN
package.loaded.joins = { make_for = function(info, r) calls[#calls + 1] = { "joins.make_for", info.id, r }; return made_token end,
  can_make = function() return "james-main.tail1.ts.net", MYID end,
  list = function() return { { id = "abc123", role = "member", by = "James", ends = T + 3600 }, { id = "def456", role = "guest", by = "James", ends = T, used = { name = "Bo" } } } end,
  revoke = spy("joins.revoke") }
local CODELINK = "studiosync://join?s=chilio-1&n=Chilio&h=james-main.tail1.ts.net&c=0123456789abcdef01234567"
package.loaded.invite = { make_code = function(root, r) calls[#calls + 1] = { "invite.make_code", root, r }; return CODELINK end }
package.loaded.localcopy = { delete_group = function(root) calls[#calls + 1] = { "localcopy.delete_group", root }; return 0 end }
package.loaded.drive = { label = function() return "Google Drive" end, service = function() return "" end, wanted = function() return ext["BandSync/drive make"] ~= "off" end,
  make = function() return nil end }
local weblobby = require("weblobby")
ext["BandSync/user"], ext["BandSync/sync_root"] = "James", "C:/Chilio"
local cfg = { root = "C:/Chilio", user = "James" }
local function pad(n) local t = {} for i = 1, n do t[i] = string.format("%02x", (i * 37 + 11) % 256) end return table.concat(t) end
local function unbox(hex, p)
  local out = {}
  for i = 1, #hex / 2 do out[i] = string.char(tonumber(hex:sub(2 * i - 1, 2 * i), 16) ~ tonumber(p:sub(2 * i - 1, 2 * i), 16)) end
  return table.concat(out)
end
local function act(x) return weblobby.action(cfg, x) end
local SECRETS = { "studiosync-invite:", "studiosync-join:", TSKEY, "0123456789abcdef01234567", MYID }
local function leaks(s) for _, k in ipairs(SECRETS) do if s:find(k, 1, true) then return k end end end

-- ---- the box: the asking page's one-time pad -------------------------------------------------------------------------------------------------
do
  local p = pad(40)
  local b = weblobby.box("hello, band", p)
  assert(b and #b == 22 and b ~= "hello, band" and unbox(b, p) == "hello, band", "boxed with the pad, and back")
  assert(weblobby.box("hello", pad(4)) == nil, "a pad shorter than the text: nothing")
  assert(weblobby.box("hi", "zz11") == nil and weblobby.box("hi", "abc") == nil, "not hex, or odd: nothing")
  assert(weblobby.box("x", pad(weblobby.PAD_MAX + 1)) == nil, "over PAD_MAX: nothing")
end

-- ---- a page on another device: refused before any model call -----------------------------------------------------------------------------
do
  here = 0
  reset()
  for _, x in ipairs({ { invite = { kind = "member", id = "a1", pad = pad(600) } }, { link = { role = "member", id = "a2", pad = pad(600) } }, { revoke = "abc123" },
      { guest_end = "GUSDEV", sure = true }, { rename = { studio = "chilio-1", name = "New" } }, { leave = "chilio-1", sure = true },
      { delete = band.code_hash("C:/Old"), sure = true }, { keep = band.code_hash("C:/Old") }, { checklist = "hide" } }) do
    local said = act(x)
    assert(said and said:find("on the computer itself", 1, true), "refused from another device: " .. next(x))
  end
  assert(#calls == 0 and #clip == 0 and ext["BandSync/checklist"] == nil, "nothing called, copied or written")
  assert(weblobby.build(cfg, clock).box == nil, "and no box")
  here = 1
end

-- ---- Invite a collaborator: the panel's invitation, boxed for the page, on no topic and not in the log -----------------------------------------
do
  reset()
  local p = pad(weblobby.PAD_MAX)
  local said = act({ invite = { kind = "member", who = "has", id = "req1", pad = p } })
  assert(said:find("on the web page", 1, true), said)
  assert(called("joins.make_for") and called("joins.make_for")[3] == "member", "tools.invite_token: the signed invitation for a member (joins.make_for)")
  local m = weblobby.build(cfg, clock)
  assert(m.box and m.box.id == "req1" and m.box.what == "invite", "the box for the page that asked")
  local text = unbox(m.box.box, p)
  assert(text:find(TOKEN, 1, true) and text:find("(has)", 1, true), "the page's pad opens it: the invitation, put for someone with StudioSync")
  assert(clip[1] == text, "and on this computer's clipboard, as the panel's window does")
  local topic = band.json_encode(m)
  assert(not leaks(topic), "no join code, token or device id on the lobby topic: " .. tostring(leaks(topic) or ""))
  for _, l in ipairs(logs) do assert(not leaks(l), "nothing secret in the log: " .. l) end
  -- who it's for changed: the same invitation again (no new token)
  reset()
  local p2 = pad(3000)
  act({ invite = { again = true, who = "new", id = "req2", pad = p2 } })
  assert(not called("joins.make_for"), "again: no new invitation made")
  m = weblobby.build(cfg, clock)
  assert(m.box.id == "req2" and unbox(m.box.box, p2):find("(new)", 1, true) and unbox(m.box.box, p2):find(TOKEN, 1, true), "the same token, put for someone new")
  -- a pad too short, no pad, no id
  assert(act({ invite = { kind = "member", id = "req3", pad = pad(10) } }):find("longer than the page's pad", 1, true), "a short pad: nothing sent")
  assert(act({ invite = { kind = "member", id = "req4" } }):find("no pad", 1, true), "no pad: refused")
  assert(act({ invite = { kind = "member", id = "bad id!", pad = p } }):find("no id", 1, true), "a bad id: refused")
  clock = clock + 1; T = T + weblobby.BOX_FOR + 1
  assert(weblobby.build(cfg, clock).box == nil, "the box goes after BOX_FOR seconds")
end

-- ---- a guest: until, projects, with a Tailscale key (services.guest_invite) or without -------------------------------------------------------
do
  reset()
  local p = pad(weblobby.PAD_MAX)
  assert(act({ invite = { kind = "guest", days = 99, id = "g0", pad = p } }):find("when their time ends", 1, true), "an end that isn't offered: refused")
  assert(act({ invite = { kind = "guest", days = 7, songs = { "Not Ours" }, id = "g0", pad = p } }):find("tick the projects", 1, true), "only this studio's projects")
  assert(not called("removal.add_invite"), "nothing noted for a refused ask")
  act({ invite = { kind = "guest", days = 7, songs = { "Night Drive", "Not Ours" }, id = "g1", pad = p } })
  local c = called("removal.add_invite")
  assert(c and c[2] == "C:/Chilio" and c[3] == T + 7 * 86400 and c[5][1] == "Night Drive" and #c[5] == 1, "tools.guest_invite: the note, until a week, only the ticked project")
  assert(called("joins.make_for")[3] == "guest" and not called("services.guest_invite"), "no Tailscale token here: a guest's signed invitation without a key")
  reset()
  calls.ts = true
  act({ invite = { kind = "guest", date = "2026-12-24", id = "g2", pad = p } })
  assert(called("services.guest_invite") and called("removal.add_invite")[3] == T + 10 * 86400 and called("removal.add_invite")[5] == nil, "a day typed in, every project, a Tailscale key")
  local m = weblobby.build(cfg, clock)
  assert(unbox(m.box.box, p):find(TSKEY, 1, true) and not leaks(band.json_encode(m)), "the key only in the box")
  calls.ts = nil
end

-- ---- invite links, revoke, End now --------------------------------------------------------------------------------------------------------------
do
  reset()
  local p = pad(600)
  act({ link = { role = "guest", id = "l1", pad = p } })
  assert(called("invite.make_code")[2] == "C:/Chilio" and called("invite.make_code")[3] == "guest", "invite.make_code for a guest")
  local m = weblobby.build(cfg, clock)
  assert(unbox(m.box.box, p) == CODELINK and not leaks(band.json_encode(m)), "the link only in the box")
  assert(act({ revoke = "def456" }):find("gone", 1, true) and not called("joins.revoke"), "a used invitation can't be revoked")
  assert(act({ revoke = "abc123" }):find("revoked", 1, true) and called("joins.revoke")[3] == "abc123", "joins.revoke")
  assert(act({ guest_end = "GUSDEV" }):find("wasn't sure", 1, true) and not called("removal.guest_ends"), "End now asks first")
  assert(act({ guest_end = "GUSDEV", sure = true }):find("Gus's time", 1, true), "End now")
  local n = 0
  for _, x in ipairs(calls) do if x[1] == "removal.guest_ends" and x[3] == "GUSDEV" then n = n + 1 end end
  assert(n == 2, "tools.guest_end: in every studio here where you're in charge")
  role = "member"
  reset()
  assert(act({ revoke = "abc123" }):find("only the owner", 1, true) and act({ guest_end = "GUSDEV", sure = true }):find("only the owner", 1, true), "a member: no revoke, no End now")
  assert(not called("joins.revoke") and not called("removal.guest_ends"), "nothing called")
  role = "owner"
end

-- ---- rename, leave / close, delete my copy, keep it, getting started ---------------------------------------------------------------------------
do
  reset()
  files["C:/Other/_band/band.json"] = true
  assert(act({ rename = { studio = "other-2", name = "Others" } }):find("renamed Other to Others", 1, true), "Rename")
  assert(called("groups.rename")[2] == "C:/Other" and called("groups.rename")[3] == "Others" and called("groups.rename")[4] == "James", "groups.rename, as you")
  assert(act({ rename = { studio = "nope", name = "X" } }):find("isn't in", 1, true), "only a studio this computer is in")
  assert(act({ leave = "other-2" }):find("wasn't sure", 1, true) and not called("groups.step_out"), "Leave asks first")
  assert(act({ leave = "other-2", sure = true }) == "left C:/Other" and called("groups.step_out")[2] == "C:/Other" and called("groups.step_out")[4] == false, "groups.step_out (not the only studio)")
  local key = band.code_hash("C:/Old")
  assert(act({ delete = key }):find("wasn't sure", 1, true) and not called("localcopy.delete_group"), "Delete my copy asks first")
  act({ delete = key, sure = true })
  assert(called("groups.copy_deletable")[2] == "C:/Old" and called("groups.copy_deletable")[3] == "C:/Chilio" and called("localcopy.delete_group")[2] == "C:/Old", "copy_deletable, then localcopy.delete_group")
  assert(act({ delete = "0000" }):find("isn't on the closed", 1, true), "an unknown studio")
  act({ keep = key })
  assert(called("groups.forget_old")[2] == "C:/Old", "Keep it, hide this: groups.forget_old")
  local m = weblobby.build(cfg, clock)
  assert(m.old[1].key == key and m.old[1].name == "Old" and m.old[1].can, "closed or left: by a key, not its folder")
  assert(not band.json_encode(m):find("C:/Old", 1, true), "its folder isn't on the topic")
  assert(m.people.may and m.people.links and m.people.my_id and m.people.guests[1].user == "Gus" and #m.people.invites == 2 and m.people.invites[2].used == "Bo", "People: guests, invitations")
  assert(m.people.guest_for[2].days == 7 and m.people.songs[1] == "Cross Test", "the guest choices and the projects to tick")
  assert(m.checklist and m.checklist[1].done and m.checklist[2].done and not m.checklist[3].done, "Getting started: in a studio with projects, nobody invited yet")
  assert(m.drive and m.drive.label == "Google Drive" and m.drive.on == true, "the cloud-copy box")
  act({ checklist = "hide" })
  assert(ext["BandSync/checklist"] == "off" and weblobby.build(cfg, clock).checklist == nil, "Hide this")
  assert(weblobby.checklist_steps({ in_studio = true, starter = true, projects = true, others = true }) == nil, "all done: no list")
  local s = weblobby.checklist_steps({ in_studio = true, starter = false, waiting = true, others = true, projects = false })
  assert(s[2][1]:find("Get let in", 1, true) and not s[2][2], "someone who joined: waiting to be let in")
end

-- ---- Start with the cloud-copy box; Join with Tailscale's sign-in ----------------------------------------------------------------------------
do
  reset()
  act({ start = "New Band", drive = false })
  assert(ext["BandSync/drive make"] == "off" and called("services.new_band")[2] == "New Band", "Start without a cloud copy: the panel's box")
  ext["BandSync/drive_root"] = "off"
  act({ start = "Newer", drive = true })
  assert(ext["BandSync/drive make"] == "" and ext["BandSync/drive_root"] == "", "with one")
  local said = act({ join = "studiosync-join:X:b:Band " .. TSKEY })
  assert(not called("services.tailscale_join") and said:find("paste it again with that ticked", 1, true), "a Tailscale key, not ticked: not signed in")
  act({ join = "studiosync-join:X:b:Band " .. TSKEY, tailscale = true })
  assert(called("services.tailscale_join")[2] == TSKEY, "ticked: services.tailscale_join")
  for _, l in ipairs(logs) do assert(not l:find(TSKEY, 1, true), "the key isn't in the words") end
end

-- ---- through the Autostart route (no project): the same, and refused from another device --------------------------------------------------------
do
  package.loaded.webhome = { action = function(_, c, _, a) return weblobby.action(c, a.lobby) end }
  local route = require("webroute")
  here = 0
  reset()
  local said = route.run(band.json_encode({ topic = "home", lobby = { revoke = "abc123" } }), { cfg = cfg, b = { room = "main" } })
  assert(said:find("on the computer itself", 1, true) and not called("joins.revoke"), "Autostart's route: another device refused")
  here = 1
  route.run(band.json_encode({ topic = "home", lobby = { revoke = "abc123" } }), { cfg = cfg, b = { room = "main" } })
  assert(called("joins.revoke"), "and this computer's page carried out")
end
print("ok")
