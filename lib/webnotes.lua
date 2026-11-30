-- The web view's notifications (WP2 of docs/rt/rt-parity.md, docs/rt/rt-notes.md): every bar the panel shows at its top, as notes on the
-- "notes" topic (the bell and the strip, lib/webui/notes.js), and what StudioSync just did as a toast. Each answer goes through the same call
-- the panel's bar makes (lib/tools.lua, suggest.lua, leave.lua, claimask.lua, hoptry.lua, double.lua, paneldo.lua): nothing is decided here
-- that the bar doesn't decide. Every answer is this computer's only (StudioSync_WebUIPollHere, as claimask.web_action): a page on another
-- device sees the notes and is refused. Built by Live sync's tab in front (lib/webui.lua) and, with no studio project in front, by Autostart
-- (lib/weblobby.lua, lib/webroute.lua), which then has only what needs no project: join asks, removed, print problem, a copied project, toasts.
-- Undo / Redo (lib/paneldo.lua's, which asks) and Sync and exit (lib/leave.lua) ride the same topic. GPL-3.0-or-later. (rt-notes)
local band = require("band")
local webnotes = {}
webnotes.TOPIC = "notes"
webnotes.EVERY = 0.5 -- seconds between builds (each reads a few ExtStates and, with a song, its suggestions list: suggest.all keeps 2 s)
webnotes.TOAST_FOR = 6 -- seconds a toast shows, as the panel's

local function scripts_dir() return debug.getinfo(1, "S").source:match("^@?(.*)[/\\]lib[/\\][^/\\]+$") or "." end
local S = { at = -math.huge, newest = nil, seen = false, toast = nil, n = 0, looked = {} }

-- What StudioSync just did, the panel's way (tools.toast_pick: a routine count doesn't push out what's being said, and one doesn't pop up
-- while another is said; a line the put-back note already says doesn't either). The first look only notes where the log is: opening the page
-- doesn't replay the old newest line. -> the toast { id, text, at } (at: os.time()).
function webnotes.toast_tick(log, now)
  local tools = require("tools")
  local newest = log[1]
  if newest ~= S.newest then
    local before = S.newest
    S.newest = newest
    local say = tools.toast_pick(log, before)
    local saying = S.toast and now - S.toast.at < webnotes.TOAST_FOR
    local kept = band.ext_json(band.SECTION, "put back")
    local in_bar = kept and kept.text and say and say:find(kept.text, 1, true)
    if S.seen and say and not in_bar and not (saying and tools.toast_routine(say)) then
      S.n = S.n + 1
      -- (the log's "HH:MM " off first: tools.toast_words matches a line's start)
      S.toast = { id = S.n, text = tools.toast_words((say:gsub("^%d%d:%d%d ", ""))), at = now }
    end
  end
  S.seen = true
  return S.toast
end

-- Open as a side room, a backup's (the panel's copied-project bar and the web's): the room made, its Live sync started, this tab closed when
-- it has nothing unsaved (kept(tab) is told when it stays). -> the room's tab and name, or nil and why.
function webnotes.backup_room(proj, cfg, b, dir, kept)
  local p, what = require("rooms").from_backup(proj, cfg, b)
  if not p then return nil, what end
  band.log("this backup is now the side room '" .. what .. "': Bring into main offers what nobody has, Send selected anything else")
  if not band.live_here(p) then band.start_live(dir) end
  local copy = proj
  reaper.defer(function() -- (its own tab goes: two of a room's tabs, and rooms.tab can't tell which is which)
    if reaper.ValidatePtr(copy, "ReaProject*") and reaper.IsProjectDirty(copy) == 0 then
      local front = reaper.EnumProjects(-1)
      reaper.SelectProjectInstance(copy)
      reaper.Main_OnCommand(40860, 0)
      if front ~= copy then reaper.SelectProjectInstance(front) end
    elseif reaper.ValidatePtr(copy, "ReaProject*") then -- (closing would ask to save: it's in the room now, and pressing again would make another room)
      if kept then kept(copy) end
      band.log("the backup's tab stays open, as it has changes: they're in the room now. Close it without saving when you like")
    end
  end)
  return p, what
end
local function look_key(proj) return tostring(reaper.GetTrack(proj, 0)) end -- (not by pointer alone: REAPER gives a new tab a closed one's: Mac, 0.58.4)

local function btn(a, label, tip, off) return { a = a, label = label, tip = tip, off = off or nil } end
-- The front tab is a backup or autosave, opened by hand (rooms.is_copy) with no Live sync: the panel's bar. -> the note, or nil.
local function copied(proj, cfg)
  local tb = proj == reaper.EnumProjects(-1) and band.binding(proj)
  if not tb or band.live_here(proj) then return nil end
  local rooms = require("rooms")
  local okc, copy = pcall(rooms.is_copy, proj, cfg, tb)
  if not (okc and copy) then return nil end
  local n = { kind = "copied", id = tostring(tb.song), text = "This is a backup or autosave of '" .. tostring(tb.song) .. "', not your project for it. Nothing goes in or out of it.", buttons = {} }
  if S.looked[tostring(proj)] ~= look_key(proj) then
    n.buttons = { btn("room", "Open as a side room", "A side room with this copy in it, yours to drive. Nobody else's project changes. From there, Bring into main offers what nobody has, and Send selected sends anything you pick."),
      btn("look", "Just look", "Leave it as it is, for looking or for copying things out of by hand.") }
  elseif (rooms.file_of(proj) or "") == "" then
    n.more = "If this really is your project, save it under a name first: File > Save project as."
  else
    n.buttons = { btn("mine", "Make this my project", "For when this really is your project (the folder moved, say). Otherwise use a side room.") }
    n.ask = "Sync this copy as your project for '" .. tostring(tb.song) .. "'?\n\nWhat the studio has changed since comes in over it, and any edits in it on your own tracks go to everyone."
  end
  return n
end

-- Everything to show now. proj: the tab in front; b: its binding with a song (Live sync), or nil (Autostart, no studio project in front).
-- -> { notes = { { kind, id, text, buttons = { { a, label, tip, off } }, till, more, ask } }, toast, undo, leave }. Notes needing an answer first.
function webnotes.model(proj, cfg, b)
  local tools = require("tools")
  local notes = {}
  local function add(n) notes[#notes + 1] = n end
  local song = b and b.song
  if song then -- (asks that run out first: StudioSync's Undo, a big deletion; then a bandmate's claim and try asks: lib/claimask.lua, lib/hoptry.lua)
    local claimask = require("claimask")
    for _, q in ipairs(claimask.local_asks(proj)) do
      add({ kind = "local", id = q.kind .. ":" .. q.id, text = q.text, till = q.till, buttons = { btn("yes", "Yes", q.kind == "delete" and "Delete them for everyone." or nil),
        btn("no", "No", q.kind == "delete" and "Keep them: they come back here, and nothing goes to the others." or nil) } })
    end
    local m = claimask.model(b)
    for _, q in ipairs(m.incoming) do
      add({ kind = "claim", id = q.id, text = string.format("%s wants to edit %s", tostring(q.from), tostring(q.what)), till = q.till,
        buttons = { btn("release", "Release", "Let go of it: their edit goes to everyone and it's " .. tostring(q.from) .. "'s claim now."),
          btn("keep", "Keep", "Keep your claim: their edit is put back on their computer.") } })
    end
    local okh, hoptry = pcall(require, "hoptry")
    for _, q in ipairs(okh and hoptry.asks() or {}) do
      add({ kind = "try", id = tostring(q.token), text = string.format("%s asks to try your %s on this computer", hoptry.clip(q.user, 64), hoptry.clip(q.key, 80)),
        buttons = { btn("allow", "Allow", "Your computer and your licence: they hear it live until Live sync stops. Only audio, MIDI and its settings travel."),
          btn("deny", "Deny", "Nothing loads here, and they're told no.") } })
    end
    -- (a watcher asks for control of the window you share: the sharer's page has its own Allow / Deny in its Video section, this puts the ask
    -- on every page's strip too. The answer goes the way the panel's bar's did: ExtState "share answer", lib/webcall.lua asks_tick. rt-c6)
    local okw, webcall = pcall(require, "webcall")
    for _, q in ipairs(okw and webcall.ctl_asks(reaper.time_precise()) or {}) do
      add({ kind = "ctl", id = q.call, text = string.format("%s asks to control the window you're sharing", tostring(q.user):sub(1, 64)),
        buttons = { btn("yes", "Allow", "Inside the shared window only. You take it back by moving your mouse, or Ctrl+Alt+Esc."), btn("no", "Deny", "They're told no.") } })
    end
    for _, q in ipairs(m.waiting) do add({ kind = "claimwait", id = tostring(q.to) .. ":" .. tostring(q.what), text = string.format("Asked %s for %s: your edit waits for their answer", tostring(q.to), tostring(q.what)), till = q.till }) end
  end
  for _, d in ipairs(tools.join_list()) do -- (Autostart's list: lib/tools.lua join_tick)
    add({ kind = "join", id = d.key, text = d.text, more = string.format("Syncthing device %s, from %s.", d.id:sub(1, 7), tostring(d.address)),
      buttons = { btn("let", "Let " .. d.name .. " in", "Only if you know who this is: anyone with your invitation can ask."),
        btn("guest", "Guest until " .. tostring(d.guest), "A guest: let in now, and every computer stops syncing with theirs " .. tostring(d.guest) ..
          (d.by_invite and " (as the guest invitation said)" or "") .. ". Their copy stays with them."),
        btn("skip", "Not my collaborator", "Dismiss this request. Nothing is shared with it. It only comes back if that computer asks again.") } })
  end
  if song then
    local suggest, sync = require("suggest"), require("sync")
    local mine, waiting = suggest.rows(sync.room_dir(cfg, song, b.room), cfg.user)
    for _, h in ipairs(mine) do
      add({ kind = "suggest", id = h.id, text = string.format("%s's edit touches your parts: %s", tostring(h.from), suggest.words(h)), time = h.time, more = suggest.note,
        buttons = { btn("accept", "Accept", "It lands on your tracks as your own change and goes to the others from you. Your claim stays. " .. require("undo").key_name() .. " takes it back."),
          btn("decline", "Decline", "Your tracks stay as they are. " .. tostring(h.from) .. "'s changes are kept on their '(yours, not sent)' tracks and under History > Changes, Kept automation.") } })
    end
    local pb = tools.put_back_note(song)
    if pb then
      local said, list = tools.put_back_words(pb)
      local bs = { btn("ok", "OK", "Hide this. Every edit that wasn't sent is also in Health > Log.") }
      if type(pb.claim) == "string" then bs[#bs + 1] = btn("claim", "Claim " .. pb.claim, "Makes " .. pb.claim .. " yours: only you can change it, whoever's driving. Then make your edit again.") end
      if list then
        local can = sync.authority(cfg, song, b.room)
        local yours = true
        for _, x in ipairs(list) do yours = yours and can(cfg.user, x.name or "") end
        bs[#bs + 1] = btn("mine", #list > 1 and string.format("Use mine (%d)", #list) or "Use mine", yours and "Puts yours back, for everyone, as a new change. Theirs stays in History."
          or "It's theirs to change: they've claimed it, or it's the driver's. Ask them, or use the suggestion they'll see if you change it again.", not yours)
      end
      add({ kind = "putback", id = tostring(pb.at or pb.text), text = said, buttons = bs })
    end
    for _, h in ipairs(waiting) do
      add({ kind = "suggestwait", id = h.id, text = string.format("Waiting on %s: %s", tostring(h.owner), suggest.words(h)), more = h.grouped and suggest.FADER_TIP or nil,
        buttons = { btn("withdraw", "Withdraw", "Take the suggestion back. What you did is kept on your '(yours, not sent)' tracks and under Kept automation.") } })
    end
  end
  local pp = tools.print_problem_note()
  if pp then add({ kind = "print", id = "print", text = pp, buttons = { btn("ok", "OK", "Hide this. Every print problem is also in Health > Log."), btn("retry", "Try again", "Tries every print that failed again, now.") } }) end
  local okd, dn = pcall(function() return require("double").note() end)
  if okd and dn then
    add({ kind = "double", id = dn.state, text = dn.label, more = dn.text, buttons = { dn.state == "recording" and btn("press", "Add it now", "On this computer, lossless; it goes into the project, lined up, when the jam stops.") or btn("press", "Hide") } })
  end
  local okc, cn = pcall(copied, proj, cfg)
  if okc and cn then add(cn) end
  local rm = reaper.GetExtState(band.SECTION, "removed from") -- (said on the computer of someone taken out, until let back in: lib/removal.lua)
  if rm ~= "" then add({ kind = "removed", id = "removed", text = rm }) end
  return { notes = notes, undo = song and true or nil, leave = song and require("leave").model(scripts_dir()) or nil }
end

-- Every tick of whoever answers the page (Live sync's front tab or Autostart): Sync and exit's steps go on, looking or not (it was the panel's
-- box that stepped it); the topic only while a page looks.
function webnotes.tick(proj, cfg, b, publish, now, look)
  local leave = package.loaded.leave
  if b and b.song and leave and leave.job then leave.tick() end
  if not look then return end
  local toast = webnotes.toast_shown(webnotes.toast_tick(band.activity(), os.time()), os.time())
  -- (a new toast goes at once, not at the next build: another line half a second later would replace it before any page saw it)
  if now - S.at < webnotes.EVERY and (toast and toast.id) == S.sent then return end
  S.at, S.sent = now, toast and toast.id
  local ok, m = pcall(webnotes.model, proj, cfg, b)
  if not ok then m = { notes = {}, error = tostring(m) } end
  m.toast = toast
  publish(webnotes.TOPIC, m)
end
-- The toast on the topic only while it's being said, by this computer's clock: a page then shows any toast it hasn't shown. The page used to
-- judge its age by its own clock against `at`, and the laptop's page in the live checks (Chrome on the desktop, 6.6 s ahead of the laptop)
-- dropped every one; a phone with its clock off would too. Pure.
function webnotes.toast_shown(toast, clock)
  return toast and clock - toast.at < webnotes.TOAST_FOR and toast or nil
end

-- What a page may answer, by note kind (anything else is refused before any model call).
webnotes.ANSWERS = { ["local"] = { yes = true, no = true }, claim = { release = true, keep = true }, try = { allow = true, deny = true },
  join = { let = true, guest = true, skip = true }, ctl = { yes = true, no = true }, suggest = { accept = true, decline = true }, suggestwait = { withdraw = true },
  putback = { ok = true, claim = true, mine = true }, print = { ok = true, retry = true }, double = { press = true },
  copied = { room = true, look = true, mine = true }, undo = { undo = true, redo = true },
  leave = { start = true, ["Start sync"] = true, ["Stop waiting"] = true, Cancel = true, ["Close this project"] = true, ["Quit REAPER"] = true, Stay = true } }
local NEEDS_SONG = { ["local"] = true, claim = true, try = true, ctl = true, suggest = true, suggestwait = true, putback = true, undo = true, leave = true }

-- A page's answer { kind, id, answer, sure }. here: StudioSync_WebUIPollHere said it's this computer's page. -> words for the log, or nil.
function webnotes.action(proj, cfg, b, a, here)
  local kind, id, ans = a.kind, a.id, a.answer
  if type(kind) ~= "string" or not webnotes.ANSWERS[kind] or type(ans) ~= "string" or not webnotes.ANSWERS[kind][ans] then return nil end
  if id ~= nil and (type(id) ~= "string" or #id > 200) then return nil end
  -- (every answer changes the studio or this REAPER: a page on another device sees the notes, never answers them. Security, rt-notes)
  if not here then return "the web page's answer (" .. kind .. ") wasn't taken: answer it on the computer itself" end
  if NEEDS_SONG[kind] and not (b and b.song) then return "the web page's answer (" .. kind .. ") needs this studio project in front" end
  local tools = require("tools")
  if kind == "local" or kind == "claim" then -- (claimask's own web answer: the ExtState answers the panel's bar writes)
    local ask, qid = (id or ""):match("^(%a+):(.*)$")
    local o = kind == "local" and { ask = ask, id = qid, yes = ans == "yes" } or { id = id, answer = ans }
    return require("claimask").web_action(cfg, b, o, proj, here)
  elseif kind == "try" then
    local hoptry, token = require("hoptry"), math.tointeger(tonumber(id))
    if not token then return nil end
    return ans == "allow" and hoptry.allow(token) or hoptry.refuse(cfg, token) or "That ask has gone (they stopped asking)."
  elseif kind == "ctl" then -- (only an ask still shown: the sharer's page acts on the answer, lib/webui/call.js)
    for _, q in ipairs(require("webcall").ctl_asks(reaper.time_precise())) do
      if q.call == id then
        band.set_ext_json(band.SECTION, "share answer", { call = id, yes = ans == "yes" }, false)
        return nil
      end
    end
    return "the web page's answer: that ask for control has gone"
  elseif kind == "join" then
    if tools.join_answer(id, ans) then return nil end -- (let_in logs what it did)
    return "the web page's join answer: that ask has gone"
  elseif kind == "suggest" or kind == "suggestwait" then
    local suggest, sync = require("suggest"), require("sync")
    local room_dir = sync.room_dir(cfg, b.song, b.room)
    local mine, waiting = suggest.rows(room_dir, cfg.user)
    for _, h in ipairs(kind == "suggest" and mine or waiting) do
      if h.id == id then
        local can = sync.authority(cfg, b.song, b.room)
        local done = suggest.press(proj, cfg, room_dir, h, ans, can, select(2, reaper.GetProjExtState(proj, band.SECTION, "local_mix")) == "1")
        return not done and ("the suggestion wasn't accepted: " .. tostring(suggest.note)) or nil
      end
    end
    return "the web page's answer: that suggestion was answered already"
  elseif kind == "putback" then
    local pb = tools.put_back_note(b.song)
    if not pb or tostring(pb.at or pb.text) ~= id then return "the web page's answer: that note has gone" end
    local sync = require("sync")
    local can, who = sync.authority(cfg, b.song, b.room)
    local said = tools.put_back_press(pb, ans, function(list) -- (as the panel's bar: driver and is_claimed too, as Restore and Undo pass them. Round 3 review, 0.59.48)
      return tostring(require("mirror").use_mine(proj, cfg, b.song, b.room, list, { can = can, mode = who and who.mode, driver = who and who.driver,
        is_claimed = who and who.is_claimed, local_mix = select(2, reaper.GetProjExtState(proj, band.SECTION, "local_mix")) == "1" }))
    end, function(name) return can(cfg.user, name) end, function(name) require("paneldo").claim(cfg, b, { name }, {}) end)
    return said ~= "" and said or nil
  elseif kind == "print" then tools.print_problem_answer(ans == "retry"); return nil
  elseif kind == "double" then require("double").press(); return nil
  elseif kind == "copied" then
    local tb = band.binding(proj)
    if not (tb and copied(proj, cfg)) then return "the web page's answer: this tab isn't a backup" end
    if ans == "look" then S.looked[tostring(proj)] = look_key(proj); return nil end
    if ans == "room" then
      local p, what = webnotes.backup_room(proj, cfg, tb, scripts_dir(), function(copy) S.looked[tostring(copy)] = look_key(copy) end)
      return not p and ("couldn't open the backup as a side room: " .. tostring(what)) or nil
    end
    if a.sure ~= true then return "the web page's Make this my project wasn't sure: nothing done" end -- (the page asks the panel's question first)
    if (require("rooms").file_of(proj) or "") == "" then return "save the backup under a name first: File > Save project as" end
    band.start_live(scripts_dir())
    return "syncing this copy as your project for '" .. tostring(tb.song) .. "'"
  elseif kind == "undo" then require("paneldo").run(proj, cfg, b, ans, scripts_dir()); return nil -- (asks first, as the radial menu's: the ask is a "local" note)
  elseif kind == "leave" then
    local leave = require("leave")
    if ans == "start" then
      if leave.job then return nil end
      leave.start(proj, cfg, b)
      return "Sync and exit: saving and sending everything out (the web view shows how far)"
    end
    if leave.press(ans, scripts_dir()) == nil then return "the web page's Sync and exit answer: that button isn't offered now" end
    return nil
  end
end

function webnotes._reset() S = { at = -math.huge, newest = nil, seen = false, toast = nil, n = 0, looked = {} } end

return webnotes
