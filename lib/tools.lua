-- The panel's tools: keep/dismiss live ideas, and starting Live sync with REAPER. (Dry mode, take back, print audio
-- and the take-based undo went with mirror sync in 0.30: Restore and the top bar's Undo/Redo replace them.)
local band = require("band")
local tools = {}

-- ---- live ideas (placeholders from Play along) ---------------------------------------------------------------
function tools.ideas(proj)
  local by = {}
  for i = 0, reaper.CountMediaItems(proj) - 1 do
    local it = reaper.GetMediaItem(proj, i)
    if band.item_ext(it, "band_live") ~= "" then
      local who = select(2, reaper.GetTrackName(reaper.GetMediaItem_Track(it))):gsub(" %(live%)$", "")
      by[who] = (by[who] or 0) + 1
    end
  end
  return by
end
-- Keep: the selected placeholders become ordinary items of ours (no take will ever replace them).
function tools.keep_ideas(proj)
  local n = 0
  for i = 0, reaper.CountSelectedMediaItems(proj) - 1 do
    local it = reaper.GetSelectedMediaItem(proj, i)
    if band.item_ext(it, "band_live") ~= "" then
      for _, k in ipairs({ "band_live", "band_live_since", "band_live_heard" }) do band.set_item_ext(it, k, "") end
      n = n + 1
    end
  end
  return n
end
-- Dismiss: every placeholder (of `who`, or everyone's) goes.
function tools.dismiss_ideas(proj, who)
  local n = 0
  for i = reaper.CountMediaItems(proj) - 1, 0, -1 do
    local it = reaper.GetMediaItem(proj, i)
    if band.item_ext(it, "band_live") ~= "" then
      local tr = reaper.GetMediaItem_Track(it)
      if not who or select(2, reaper.GetTrackName(tr)):gsub(" %(live%)$", "") == who then
        reaper.DeleteTrackMediaItem(tr, it)
        n = n + 1
      end
    end
  end
  return n
end

-- ---- Live sync with REAPER: a block in Scripts/__startup.lua runs StudioSync - Autostart.lua -------------------
local MARK_A, MARK_Z = "-- BandSync autostart", "-- /BandSync autostart"
local function startup_path() return reaper.GetResourcePath() .. "/Scripts/__startup.lua" end
-- (compared in one spelling: REAPER gives the panel its folder with backslashes on Windows and lib/fromfolder.lua writes forward slashes, so
-- the panel missed it and wrote the block again without its fallback. Round 1 review, 0.59.45)
-- (and with `dir`, only the block as written now (CURRENT is in it): an older one counted as on, so the safety net below was never put on any
-- computer that had a block. Round 2 review, 0.59.46)
local CURRENT = "StudioSync didn't start: "
function tools.autostart_on(dir)
  local text = band.read(startup_path()) or ""
  return text:find(MARK_A, 1, true) ~= nil and (not dir or (text:find(CURRENT, 1, true) ~= nil
    and band.norm(text):lower():find(band.norm(dir):lower() .. "/studiosync - autostart.lua", 1, true) ~= nil)) -- (dir: and it's this copy)
end
-- A block from before (a bare dofile, the two-path loop, or one without the last word below) written again as it's written now, keeping its
-- copies in order: Autostart, once per REAPER start. -> true when it rewrote it. Round 2 review, 0.59.46.
function tools.upgrade_startup()
  local text = band.read(startup_path()) or ""
  local a = text:find(MARK_A, 1, true)
  if not a or text:find(CURRENT, 1, true) then return false end
  local first = text:sub(a):match("%[%[([^%]]-)/StudioSync %- Autostart%.lua%]%]")
  if not first then return false end
  return tools.set_autostart(true, band.norm(first)) == true
end
-- The block itself: each copy tried in turn, each in a pcall (a bare dofile of a copy that failed as it loaded stopped there, and with it
-- whatever came after it in __startup.lua), what a failed one loaded taken back out, and the failure left for Autostart to log ("startup
-- failed"). `dirs`: the copies' folders, in order. Pure. (Round 1 review, 0.59.45: the copy it runs from, this computer's last-good copy, then
-- the one it ran from before. installer/studiosync_setup.lua writes the same.)
-- (and when none of them started, the last failure is said in REAPER's console: nothing said anything, where a bare dofile at least raised
-- REAPER's error. Round 2 review, 0.59.46)
function tools.startup_block(dirs)
  local list = {}
  for _, d in ipairs(dirs) do list[#list + 1] = "[[" .. d .. "/StudioSync - Autostart.lua]]" end
  return MARK_A .. "\n" ..
    "do local was, path, finders, started, last = {}, package.path, { table.unpack(package.searchers) }, false, nil\n" ..
    "  for k in pairs(package.loaded) do was[k] = true end\n" ..
    "  for _, f in ipairs({ " .. table.concat(list, ", ") .. " }) do\n" ..
    "    if reaper.file_exists(f) then\n" ..
    "      local ok, err = pcall(dofile, f)\n" ..
    "      if ok then started = true break end\n" ..
    "      last = f .. \": \" .. tostring(err):sub(1, 300)\n" ..
    "      reaper.SetExtState(\"BandSync\", \"startup failed\", last, false)\n" ..
    "      for k in pairs(package.loaded) do if not was[k] then package.loaded[k] = nil end end\n" ..
    "      for i = #package.searchers, 1, -1 do package.searchers[i] = nil end\n" ..
    "      for i, s in ipairs(finders) do package.searchers[i] = s end\n" ..
    "      package.path = path\n" ..
    "    end\n" ..
    "  end\n" ..
    "  if not started and last then reaper.ShowConsoleMsg(\"" .. CURRENT .. "\" .. last .. \"\\n\") end\n" ..
    "end\n" .. MARK_Z .. "\n"
end
-- __startup.lua with `block` where the old one was (`before` and `after` it; `after` nil: there was none, so at the end). Pure.
-- installer/studiosync_setup.lua has the same. (Round 3 review, 0.59.48)
function tools.place_block(before, after, block)
  if not after then return before .. (before ~= "" and not before:match("\n$") and "\n" or "") .. block end
  return before .. block .. after:gsub("^\r?\n", "", 1)
end
-- __startup.lua around StudioSync's block: what's before it, and after its end line (from the line break that ends it: cut one character
-- later too, a blank line after the block went at each rewrite of a file with LF line endings). -> before, after (nil: no block), or nil when
-- there's a start line with no end line: left alone (everything after it, the person's own lines too, went). Pure. The installer has the same.
-- (Round 4 review, 0.59.49)
function tools.split_startup(text)
  local a = text:find(MARK_A, 1, true)
  if not a then return text, nil end
  local z = text:find(MARK_Z, a, true)
  if not z then return nil end
  return text:sub(1, a - 1), text:sub(z + #MARK_Z)
end
local broken_said = false
-- `fallback`: a copy to start instead when `dir` isn't there any more (a studio's folder this computer ran from, left since: lib/fromfolder.lua).
-- None given: the block's own fallback stays (the panel's toggle wrote the block again without it). The last-good copy always goes second.
function tools.set_autostart(on, dir, fallback)
  local text = band.read(startup_path())
  if not text and reaper.file_exists(startup_path()) then return false, "couldn't read " .. startup_path() end -- (written with only ours, the rest was gone)
  text = text or ""
  local good = band.last_good_dir()
  local before, after = tools.split_startup(text) -- (the file around the block: the new block goes where the old one was)
  if not before then
    if not broken_said then broken_said = true; band.log("StudioSync's block in " .. startup_path() .. " has no end line (" .. MARK_Z .. "): the file is left alone. Remove the block by hand, then switch Start with REAPER on again") end
    return false, "StudioSync's block in " .. startup_path() .. " has no end line: left alone"
  end
  local a = text:find(MARK_A, 1, true)
  if a and not fallback then -- (a block's fallback is any copy after its first: a block with one copy has none)
    local i = 0
    for p in text:sub(a, (text:find(MARK_Z, a, true))):gmatch("%[%[([^%]]-)/StudioSync %- Autostart%.lua%]%]") do
      local n = band.norm(p):lower()
      i = i + 1
      if i > 1 and not fallback and n ~= band.norm(dir or ""):lower() and n ~= good:lower() then fallback = p end
    end
  end
  if on then
    local dirs = { dir }
    if band.norm(dir):lower() ~= good:lower() then dirs[#dirs + 1] = good end
    if fallback and band.norm(fallback):lower() ~= band.norm(dir):lower() and band.norm(fallback):lower() ~= good:lower() then dirs[#dirs + 1] = fallback end
    -- (in place, appended only when there was none: moved to the end, any startup line above it that raised (a script on a drive that isn't
    -- mounted) stopped Autostart, Syncthing's start and the update path with it. Round 3 review, 0.59.48)
    text = tools.place_block(before, after, tools.startup_block(dirs))
  else
    text = before .. (after or ""):gsub("^\r?\n", "", 1) -- (the block's own line break: split_startup leaves it on `after`)
  end
  reaper.RecursiveCreateDirectory(reaper.GetResourcePath() .. "/Scripts", 0)
  return pcall(band.write_atomic, startup_path(), text) -- (write_atomic returns nothing: it raises when it can't)
end

-- The hidden REAPER that renders wet takes (lib/bgrender.lua) would run everything in Scripts/__startup.lua too (on
-- James's PC: Chordbox, Adaptive grid, Gridbox, the Reaper Daemon bridge, StudioSync's Autostart). A guard at the top
-- of that file stops it there: the render REAPER is started with BANDSYNC_RENDER set. Added once; the rest of the
-- file is the person's and stays as it is.
local GUARD_A, GUARD_Z = "-- BandSync render guard", "-- /BandSync render guard"
function tools.render_guard()
  local text = band.read(startup_path()) or ""
  if text:find(GUARD_A, 1, true) then return true end
  reaper.RecursiveCreateDirectory(reaper.GetResourcePath() .. "/Scripts", 0)
  return pcall(band.write_atomic, startup_path(), GUARD_A .. " (the hidden REAPER that renders StudioSync's wet takes stops here)\n" ..
    "if os.getenv(\"BANDSYNC_RENDER\") then return end\n" .. GUARD_Z .. "\n" .. text)
end


-- Who was just let in (at: Syncthing's own list says they're asking for up to 20 s more, and the row stayed) and whose first press covers the
-- studio they were invited to (dev: true, or "guest"). In ExtState, not this script's memory: the press can be the panel's or the web view's
-- (Live sync), and the auto-let-in that follows it is Autostart's (tools.join_tick), so the panel needn't be open. rt-notes
local function lets()
  local t = band.ext_json(band.SECTION, "join lets")
  t = type(t) == "table" and t or {}
  t.at, t.dev = type(t.at) == "table" and t.at or {}, type(t.dev) == "table" and t.dev or {}
  return t
end
local function save_lets(t) band.set_ext_json(band.SECTION, "join lets", t, false) end
local function just_let(d) return reaper.time_precise() - (tonumber(lets().at[d.id .. (d.folder or "")]) or -math.huge) <= 40 end
-- (where the link can hear it, a signed invitation instead of the plain join code: pasted, it lets them in by itself, with no Let them in.
-- `parts.guest` or a Tailscale guest key: for a guest. lib/joins.lua, James, rt)
-- The signed invitation into `parts` (once: parts.token, or false where this computer can't make one) and the text with it. -> the text.
-- (the panel's window and the web's Invite a collaborator: rt-people2)
function tools.invite_token(text, info, parts)
  if parts and parts.token == nil then
    local ok, token = pcall(require("joins").make_for, info, (parts.guest or parts.key) and "guest" or "member")
    parts.token = ok and token or false
    if parts.token then text = require("services").invite_text(parts.id, info, parts.key, nil, parts.token) end
  end
  return text
end
-- Inviting a guest (James, 0.58.82): the invitation leaves a note in the studio (removal.add_invite) so whoever lets them in gives them that long.
-- With a Tailscale token their computer also joins the Tailscale network till then.
-- The guest invitation's "Copy the invitation" (the web's Invite a collaborator: rt-people2): the note in the studio that whoever
-- lets them in gives them until `ends` (and only `songs`, or every project), and the text: with a Tailscale guest key when this computer has a
-- token for the studio's network (its policy asks first, in REAPER's own boxes) unless no_ts. -> the text and its parts (token in them), or nil.
function tools.guest_invite(root, my_id, ends, songs, no_ts, now)
  local services, removal = require("services"), require("removal")
  now = now or os.time()
  local info = band.info(root)
  local made = removal.add_invite(root, ends, reaper.GetExtState(band.SECTION, "user"), now, songs)
  local text, parts
  if not no_ts and services.has_token_for(services.studio_net(root)) then text, parts = services.guest_invite(my_id, info, root, ends)
  else text, parts = services.invite_text(my_id, info), { id = my_id, guest = true } end
  if not text then removal.end_invite(root, made, now); return nil end
  band.log("a guest invitation to " .. tostring(info.name) .. " is ready: when they've run it, Let them in gives them until " .. removal.when(ends, now))
  return tools.invite_token(text, info, parts), parts
end
-- Guests in a studio, with when each one's time is up, End now and Longer (owner and admins: a mark from anyone else doesn't count).
local guests_at, guests_of = {}, {} -- (read every 2 s, not every frame: the marks are files)
-- -> { { user, device, ends } } of the studio's guests (read at most every 2 s).
function tools.guests(root)
  if not guests_at[root] or reaper.time_precise() - guests_at[root] > 2 then guests_at[root], guests_of[root] = reaper.time_precise(), require("removal").guests(root, os.time()) end
  return guests_of[root]
end
-- End now: `device`'s time as a guest ends in every studio here where `me` is in charge (elsewhere the mark is set aside). -> how many.
function tools.guest_end(device, me, now)
  local removal, groups, n = require("removal"), require("groups"), 0
  -- (only where you're in charge: elsewhere your mark is set aside, and the trusted one was gone. Review, 0.58.96)
  for _, x in ipairs(band.bands()) do if groups.may_manage(x.root, me) then removal.guest_ends(x.root, device, now or os.time()); n = n + 1 end end
  guests_at = {}
  return n
end
-- Longer: `device`'s time as a guest of this studio goes on `days` more (from now if it's up already), as the panel's Longer did. -> the new end.
function tools.guest_longer(root, device, days, now)
  local removal = require("removal")
  now = now or os.time()
  for _, g in ipairs(tools.guests(root)) do
    if g.device == device then
      local ends = math.max(g.ends, now) + days * removal.DAY
      removal.guest_ends(root, device, ends)
      guests_at[root] = nil
      return ends
    end
  end
end
-- When `user`'s time as a guest of this studio is up, in words, or nil: they aren't one. (Who's here's clock icon, 0.59.32)
function tools.guest_until(root, user)
  local removal = require("removal")
  for _, g in ipairs(tools.guests(root)) do if g.user == user then return removal.when(g.ends, os.time()) end end
end

local function let_in(d, me, ends)
  local services = require("services")
  local ok, why
  if d.folder then
    -- (a guest's project list is written before the folder is shared, so it's there in what reaches them first: written after, they saw every
    -- project until it arrived. Review, 0.58.95)
    local inv = ends and require("removal").invite_for(require("removal").invites(d.root), os.time())
    if ends and inv and type(inv.songs) == "table" then require("access").set(d.root, d.id, inv.songs, me) end
    ok, why = services.share_folder(d.folder, d.id)
    if ok then
      require("removal").let_in(d.root, d.id) -- (taken out before, and back)
      -- (the roles written out again from here, the computer they were invited by: their first look believes no other. lib/trust.lua, Security review, 0.58.78)
      pcall(require("groups").edit, d.root, function() end)
      if ends then -- (and out again when their time is up, on every computer: the invitation's, else a day)
        require("removal").guest(d.root, d.id, d.name, me, os.time(), (inv and inv.ends) or (type(ends) == "number" and ends) or nil, inv and inv.made)
        -- (the projects the invitation gave them, if it named some: they see only those, written above. lib/access.lua)
        if not (inv and type(inv.songs) == "table") then require("access").clear(d.root, d.id) end -- (invited for every project: a list from a visit before no longer applies. 0.58.93)
      else
        require("access").clear(d.root, d.id) -- (let in as a member: a project list left from a guest visit no longer applies)
      end
      do -- a kept version of what's open, from before they arrived
        local recall = require("recall")
        local base = { root = reaper.GetExtState(band.SECTION, "sync_root"), user = me }
        for i = 0, math.huge do
          local p = reaper.EnumProjects(i)
          if not p then break end
          local tb = band.binding(p)
          if tb and band.for_tab(base, tb).root == d.root and not require("rooms").is_copy(p, base, tb) then -- (a backup left open isn't the song)
            pcall(recall.save, p, { root = d.root, user = me }, tb.song, tb.room, "before " .. tostring(d.name) .. " joined", true)
          end
        end
      end
    end
  else
    ok, why = services.add_device(d.id, d.name)
  end
  -- (and its computer's own ask, which Syncthing's list may show a little longer: an invitation lets it in with no press. lib/joins.lua)
  if ok then
    local t = lets()
    t.at[d.id .. (d.folder or "")], t.at[d.id] = reaper.time_precise(), reaper.time_precise()
    if not d.folder then t.dev[d.id] = ends and "guest" or true end -- (the invitation's time is found once their studio is known)
    save_lets(t)
  end
  band.log(ok and (d.folder and ("let '" .. tostring(d.name) .. "' into " .. d.band .. ": the projects reach them now") or ("let '" .. tostring(d.name) .. "' connect: the studio they were invited to follows in a moment"))
    or ("couldn't add '" .. tostring(d.name) .. "': " .. tostring(why)))
  return ok, why
end
tools.let_in = let_in -- (lib/joins.lua: someone with a signed invitation is let in the same way, with no press)
-- A guest's end, if let in as one: what the studio's guest invitation said, else a day (James, 0.58.82). invites: removal.invites(d.root) when
-- the caller keeps it. -> ends, the invitation (or nil).
function tools.join_guest_ends(d, invites)
  local removal = require("removal")
  local inv = d.folder and removal.invite_for(invites or removal.invites(d.root), os.time())
  return inv and inv.ends or os.time() + removal.DAY, inv
end
-- What a join ask says. Pure but for removal's files.
function tools.join_words(d)
  local out, from
  for _, x in ipairs(d.folder and { { root = d.root, name = d.band } } or band.bands()) do
    out = out or require("removal").who_was(x.root, d.id)
    from = from or (out and x.name)
  end
  return out and string.format("%s was taken out of %s, and their computer is still asking. Ignore this unless you've invited them back.", out, from)
    or d.folder and string.format("%s's computer wants to join %s.", tostring(d.name), d.band)
    or string.format("%s's computer is asking to join a studio of yours. It says which once it's let in.", tostring(d.name))
end
-- The ask's three answers, the panel's buttons and the web view's notes alike (lib/webnotes.lua): "let" (Let them in), "guest" (Guest until),
-- "skip" (Not my collaborator). -> true when it was one of them.
function tools.join_press(d, what, invites)
  local me = reaper.GetExtState(band.SECTION, "user")
  if what == "let" then let_in(d, me)
  elseif what == "guest" then let_in(d, me, (tools.join_guest_ends(d, invites)))
  elseif what == "skip" then -- (one computer asking for two studios: two the same. Review, 0.59.14)
    local skip = band.ext_json(band.SECTION, "join skipped") or {}
    skip[d.id] = true
    band.set_ext_json(band.SECTION, "join skipped", skip, false)
    require("services").dismiss_pending(d.id) -- (only hidden, it came back at every restart)
  else return false end
  return true
end
local function showing(d, skip) return not skip[d.id] and not just_let(d) end
-- Autostart, every 2 s, panel or not (it was the panel's): a computer let connect by a press, now asking for the studio it was invited to, is
-- let in with no second press (as a guest, if that's how the first press let it connect: the invitation's time found now that their studio is
-- known. A day was stored at the first press, before the studio was known, so "1 month" ended after a day. Review, 0.58.96). Invitations over
-- the link are lib/joins.lua's tick, beside this in Autostart. The asks left to answer go to ExtState "join asks" for the web view. rt-notes
function tools.join_tick()
  local me = reaper.GetExtState(band.SECTION, "user")
  local list = require("services").join_asks(me)
  local skip = band.ext_json(band.SECTION, "join skipped") or {}
  local out = {}
  for _, d in ipairs(list) do
    local t = lets()
    if showing(d, skip) and d.folder and t.dev[d.id] then
      local ends = t.dev[d.id] ~= true and t.dev[d.id] or nil
      t.dev[d.id] = nil -- (the one press covers the studio they were invited to; another one later asks again)
      save_lets(t)
      let_in(d, me, ends)
    elseif showing(d, skip) then
      local ends, inv = tools.join_guest_ends(d)
      out[#out + 1] = { key = d.id .. (d.folder or ""), id = d.id, name = tostring(d.name), folder = d.folder, band = d.band, root = d.root,
        address = tostring(d.address or ""), text = tools.join_words(d), guest = require("removal").when(ends, os.time()), by_invite = inv and true or nil }
    end
  end
  local s = #out > 0 and band.json_encode(out) or ""
  if s ~= reaper.GetExtState(band.SECTION, "join asks") then reaper.SetExtState(band.SECTION, "join asks", s, false) end
end
-- The asks Autostart last saw, still to answer (one let in or skipped since drops out at once). -> { { key, id, name, folder, band, root, text, guest } }
function tools.join_list()
  local raw = reaper.GetExtState(band.SECTION, "join asks")
  local l = raw ~= "" and band.json_decode(raw)
  local skip, out = band.ext_json(band.SECTION, "join skipped") or {}, {}
  for _, d in ipairs(type(l) == "table" and l or {}) do
    if type(d) == "table" and type(d.id) == "string" and type(d.key) == "string" and showing(d, skip) then out[#out + 1] = d end
  end
  return out
end
-- The web view's answer to one of them, by its key: only an ask Autostart saw in Syncthing's list can be answered (a page can't name a device).
-- -> the ask answered, or nil.
function tools.join_answer(key, what)
  for _, d in ipairs(tools.join_list()) do
    if d.key == key then return tools.join_press(d, what) and d or nil end
  end
end



-- A print that didn't come out (lib/prints.lua prints.problem), until dismissed or half an hour old. -> what it says, or nil.
function tools.print_problem_note()
  local pp = band.ext_json(band.SECTION, "print problem")
  if not (pp and pp.text) or (pp.at and os.time() - pp.at > 1800) then return nil end
  return tostring(pp.text) .. ((pp.n or 1) > 1 and string.format("  (%d print problems lately)", pp.n) or "")
end
-- Its OK (retry false) or Try again (true), the panel's and the web view's (lib/webnotes.lua).
function tools.print_problem_answer(retry)
  if retry then reaper.SetExtState(band.SECTION, "prints retry", tostring(os.time()), false) end -- (Live sync clears what it gave up on, at its next pass: lib/prints.lua)
  reaper.DeleteExtState(band.SECTION, "print problem", false)
end
-- What the toast shows for a line from the log: an error from inside the sync, in words, the details left in Settings > Console. Pure.
function tools.toast_words(l)
  if not l then return l end
  for _, p in ipairs({ "^mirror sync: ", "^sync error: ", "^inbox: ", "^suggestions: ", "^tempo/markers: ", "^live sync error" }) do
    if l:find(p) then return "Something went wrong while syncing: Settings > Console has the details (Copy, and send it to whoever set you up)." end
  end
  return l
end
-- Routine counts don't pop up: they flashed by all session (UX review, 0.59.14). Pure.
function tools.toast_routine(l)
  for _, r in ipairs({ "change(s) went to the others", "went to the others", "from the others (", " copy up to date (", "caught up on ",
      "Syncthing's studio folder tuned", "Syncthing is answering" }) do
    if l:find(r, 1, true) then return true end
  end
  return false
end
-- The line to say of what's new in the log (newest first) since `before`: the newest that isn't routine, else the newest. A routine count
-- doesn't push out what's being said: a first comp's warning lasted an instant (Mac 0.42.27), and both can arrive between two looks, the count
-- on top (Mac, 0.45.0). Pure.
function tools.toast_pick(log, before)
  for _, l in ipairs(log) do
    if l == before then break end
    if not tools.toast_routine(l) then return l end
  end
  return log[1]
end
-- An edit of yours that was undone, and why (sync.put_back), for this song, until dismissed or ten minutes old. -> it, or nil.
function tools.put_back_note(song)
  local pb = band.ext_json(band.SECTION, "put back")
  if not (pb and pb.text) then return nil end
  if pb.song and song and pb.song ~= song then return nil end -- (another song's, in another tab: laptop, 0.42.4)
  if pb.at and os.time() - pb.at > 600 then return nil end -- (old news: it's still in Setup > Console. Mac, 0.42.4)
  return pb
end
-- Its words, and the clash's changes Use mine would put back (or nil). Pure.
function tools.put_back_words(pb)
  local mine = type(pb.mine) == "table" and pb.mine[1] and pb.mine or nil
  return mine and tostring(pb.text) or (tostring(pb.text) .. ((pb.n or 1) > 1 and string.format("  (%d edits not sent)", pb.n) or "")), mine
end
-- Its answers, the panel's and the web view's (lib/webnotes.lua): "ok", "claim" (claim(name) makes it yours), "mine" (use_mine(list) puts
-- yours back; may(name): you may change it). -> words for the log, or nil when it wasn't one it offers.
function tools.put_back_press(pb, what, use_mine, may, claim)
  if what == "ok" then reaper.DeleteExtState(band.SECTION, "put back", false); return "" end
  if what == "claim" and claim and type(pb.claim) == "string" then
    claim(pb.claim)
    reaper.DeleteExtState(band.SECTION, "put back", false)
    return pb.claim .. " is yours now: edit it again and it goes to everyone"
  end
  local _, mine = tools.put_back_words(pb)
  if what == "mine" and mine and use_mine then
    for _, m in ipairs(mine) do if not may(m.name or "") then return "it's theirs to change: they've claimed it, or it's the driver's" end end
    local said = use_mine(mine)
    reaper.DeleteExtState(band.SECTION, "put back", false)
    return said
  end
end

-- Update REAPER (James, 2026-11-15): FeedTheCat's REAPER Update Utility (MIT, the FTC Tools ReaPack repository) finds the newest REAPER
-- and installs it. Run when it's here (ReaPack's copy, or the one fetched before); otherwise its one file is fetched, the version FTC's
-- ReaPack index names now (pinned to a commit there), into StudioSync's folder, and run. ReaPack's browser used to open on it instead,
-- which wasn't clear about what to press (James, Mac, 0.58.73). Nothing fetched: REAPER's download page. -> what happened, in words.
tools.UPDATER_INDEX = "https://raw.githubusercontent.com/iliaspoulakis/Reaper-Tools/master/index.xml"
tools.TESTED_REAPER = "7.86" -- (what the installers fetch, and every suite ran on: Health asks to update from anything older)
-- The newest version's file in FTC's index. Pure.
function tools.updater_url(xml)
  local block = tostring(xml or ""):match('<reapack name="REAPER Update Utility%.lua".-</reapack>')
  local last
  for v in (block or ""):gmatch("<version.-</version>") do last = v end
  local url = last and last:match("<source[^>]*>(https://[^<]+)</source>")
  return url and (url:gsub("&amp;", "&")) or nil
end
function tools.fetch_updater(dest) -- (dest: where its one file goes. -> true, or nil + why)
  local curl = reaper.GetOS():find("^Win") and "curl.exe" or "/usr/bin/curl" -- (a full path on a Mac: REAPER runs a bare name there as nothing)
  reaper.RecursiveCreateDirectory(dest:match("^(.*)/"), 0)
  local tmp = dest .. ".index.xml"
  reaper.ExecProcess(curl .. ' -s -L --max-time 20 -o "' .. tmp .. '" "' .. tools.UPDATER_INDEX .. '"', 25000)
  local url = tools.updater_url(band.read(tmp))
  os.remove(tmp)
  if not url then return nil, "its list wasn't reachable" end
  reaper.ExecProcess(curl .. ' -s -L --max-time 30 -o "' .. dest .. '.part" "' .. url .. '"', 35000)
  local got = band.read(dest .. ".part") or ""
  if #got < 1000 or not got:find("reaper", 1, true) then os.remove(dest .. ".part"); return nil, "the download didn't arrive" end
  os.remove(dest)
  if not os.rename(dest .. ".part", dest) then return nil, "it couldn't be put in place" end
  return true
end
function tools.update_reaper()
  local theirs = reaper.GetResourcePath() .. "/Scripts/FTC Tools/Various/REAPER Update Utility.lua"
  local ours = band.home():gsub("\\", "/") .. "/REAPER Update Utility/REAPER Update Utility.lua"
  local script = reaper.file_exists(theirs) and theirs or reaper.file_exists(ours) and ours or nil
  local why
  if not script then
    local ok
    ok, why = tools.fetch_updater(ours)
    if ok then script = ours end
  end
  local id = script and reaper.AddRemoveReaScript(true, 0, script, true) or 0
  if id ~= 0 then reaper.Main_OnCommand(id, 0); return "REAPER Update Utility opened: it finds the newest REAPER and installs it" end
  band.open_url("https://www.reaper.fm/download.php")
  return "couldn't open the REAPER Update Utility (" .. tostring(why or "not registered") .. "): REAPER's download page opened"
end

-- ---------------------------------------------------------------- a StudioSync button on REAPER's main toolbar (James, 0.58.81: "like Helgobox's
-- 'add button to toolbar'"). The menu extension (extension/reaper_menu.cpp, 1.0.2 on) adds it each time REAPER builds the default main toolbar,
-- when ExtState "toolbar button" is "1", with toolbar_studiosync.png from REAPER's Data/toolbar_icons (copied there from lib/toolbar_icons,
-- in REAPER's toolbar style: grey, lighter grey under the mouse, StudioSync's blue while the panel is open). REAPER builds the toolbar as it
-- starts, so a change shows after a restart; a main toolbar someone customized isn't built from the default, so it isn't added there.
tools.TOOLBAR_EXT = "1.0.4"
tools.EXT_WANT = "1.0.47" -- (1.0.47: guest takes in time (the hook's block position in the status, StudioSync_WebUIStatus gblock), the controller's first click counts (the shared window comes forward on Allow), the strip opens as the strip (rt-l7fix); 1.0.46: the live audio relay lease no longer flaps when two computers can't hear each other (a handover is an offer, taken when its term is the highest valid one), a computer whose audio isn't running never holds it, and a test-only ears_want (rt-lease); 1.0.45: live audio no longer crashes REAPER when a jitter buffer has wrapped (AOO searched past the blocks in use: the Mac crashed on its audio thread), every packet's counts and sizes checked first, sinks never freed under a running callback (rt-aoocrash); 1.0.44: Linux answers REAPER's load boxes while StudioSync reopens a band song (StudioSync_AnswerLoadBoxes), so a missing plug-in can't hold REAPER at start (rt-linuxstart); 1.0.43: the StudioSync action always opens the web view (the panel and its Classic panel action are gone, WP11); 1.0.42: the toolbar and menu open the web view, the strip open (StudioSync_WebUIDock(2)), the Classic panel action, plain dock errors; 1.0.41: the hub forwards live audio instead of mixing it, elected by a lease, behind a version gate; the read-rate control in pace.h; name lookups off the send thread, status out of the receive lock, StudioSync_LiveAudioTrace; screen share's pointer, Ask for control (Windows SendInput, only inside the shared window), StudioSync_RemoteControlStatus and /api/input; the web UI shell's env and nav; 1.0.40: live audio keeps a ratio per stream, settles after a re-buffer, bounds a learned ratio to +-0.6 % (2 % cap), and the fast loop leaves a roomy buffer alone; 1.0.39: live audio on a link that holds packets: the read rate doesn't steer a stream to its size or chase a level that jumps, the buffer goes to what the link holds, browser guests' buffers go to the hold at both ends; 1.0.38: live audio reads each stream from its own buffer, Jam WAV header; 1.0.37: live audio clock steps and per-stream rate correction; 1.0.36: hub watch stalls and Wi-Fi listeners, Jam over Opus (StudioSync_JamDecode), selective acks, StudioSync_NatIce, StudioSync_DirectLan; 1.0.35: hopnet, upload spool, live audio fixes; 1.0.34: Play skip noted; 1.0.33: verify files on a thread; 1.0.32: hub watch stalls, .opus type; 1.0.31: no-Tailscale link freezes fixed; 1.0.30: audio reaches the extension in REAPER; 1.0.29: listening links, jam copy, join welcome; 1.0.28: hub fix, room lists, Jam; 1.0.27: clock hold, Hop 0.2.0; 1.0.26: NAT relay fixes; 1.0.25: share sound, NAT relay, video thumbnails; 1.0.24: the direct link without Tailscale; 1.0.23: latency-first live audio buffers; 1.0.22: steadier live audio clock and buffers; 1.0.21: live audio drift correction and underrun fixes; 1.0.20: direct link lanes (direct.behind), sockets not inherited, hub load as thread CPU; 1.0.19: StudioSync_LiveAudioHub, StudioSync_WebUIOffer, NAT transport; 1.0.18: live hops over a real internet link; 1.0.17: Linux docked web UI draws, phone link cookie; 1.0.16: StudioSync_LiveAudioPlay/PeerPlay, StudioSync_WebUISaveUpload, Linux docked web UI; 1.0.15: adaptive jitter buffer, StudioSync_LiveAudioPeerBuffer, hop stall recovery; 1.0.14: live audio send control, docked view media permission; 1.0.13: Hop loopback, docked web UI, live audio; the menu extension this StudioSync goes with: tools/make_index.py EXT_VERSION. Health says when it's older. 1.0.8: the direct link's, lib/direct.lua WANT. James, 0.60.0-rt; 1.0.10: streamed takes cross a slow way; 1.0.11: stream trace, rt; 1.0.12: frames in flight, send anything, link speed, rt)
function tools.toolbar_button() return reaper.GetExtState(band.SECTION, "toolbar button") == "1" end
-- On unless you switched it off, as Helgobox's is (James, 0.58.82): "" is never chosen (StudioSync - Autostart and the panel switch it on then),
-- "0" off. The menu extension reads "1" only.
-- (ICON: the image's version. 2: grey until the panel is open, coloured while it is (James, 0.58.99); copied again once when it changes)
tools.TOOLBAR_ICON = "4" -- (4: the amber-dot images, menu extension 1.0.6. 0.59.10)
function tools.toolbar_default()
  local on = reaper.GetExtState(band.SECTION, "toolbar button")
  if on == "" or (on == "1" and reaper.GetExtState(band.SECTION, "toolbar icon") ~= tools.TOOLBAR_ICON) then
    reaper.SetExtState(band.SECTION, "toolbar icon", tools.TOOLBAR_ICON, true)
    return tools.set_toolbar_button(true)
  end
end
local function copy_file(from, to) return (pcall(band.copy_atomic, from, to)) end
-- -> true, or nil and why.
function tools.set_toolbar_button(on)
  if on then
    local lib = debug.getinfo(1, "S").source:match("^@?(.*)[/\\]") or ""
    local res = reaper.GetResourcePath() .. "/Data/toolbar_icons"
    for _, sub in ipairs({ "", "/150", "/200" }) do
      reaper.RecursiveCreateDirectory(res .. sub, 0)
      copy_file(lib .. "/toolbar_icons" .. sub .. "/toolbar_studiosync_on.png", res .. sub .. "/toolbar_studiosync_on.png") -- (REAPER's image while it's on: coloured. 0.59.3)
      for _, w in ipairs({ "toolbar_studiosync_warn.png", "toolbar_studiosync_warn_on.png" }) do copy_file(lib .. "/toolbar_icons" .. sub .. "/" .. w, res .. sub .. "/" .. w) end -- (something stopped syncing: 0.59.10)
      if not copy_file(lib .. "/toolbar_icons" .. sub .. "/toolbar_studiosync.png", res .. sub .. "/toolbar_studiosync.png") and sub == "" then
        return nil, "The button's image isn't in StudioSync's lib/toolbar_icons folder: update StudioSync, then try again."
      end
    end
  end
  reaper.SetExtState(band.SECTION, "toolbar button", on and "1" or "0", true)
  return true
end
-- Why it won't show, or nil: the menu extension is missing or older than 1.0.3, or REAPER is older than 7.11 (no way to add a button then).
-- (A customized toolbar is no bar since 1.0.3: the extension adds the button to whatever main toolbar there is. 0.58.83)
function tools.toolbar_button_blocked()
  local have = reaper.GetExtState(band.SECTION, "menu extension")
  if have == "" or band.compare_versions(have, tools.TOOLBAR_EXT) < 0 then
    return "Shows once StudioSync's menu extension " .. tools.TOOLBAR_EXT .. " is loaded: restart REAPER (after Extensions > ReaPack > Synchronize packages, if it isn't installed yet)."
  end
  if reaper.GetExtState(band.SECTION, "menu extension toolbar") == "0" then
    return "This REAPER is too old to add a toolbar button (7.11 or newer can): add 'StudioSync' to the toolbar yourself " ..
      "(right-click the toolbar > Customize toolbar > Add), and it gets StudioSync's image."
  end
end

-- Coming from another DAW: ReaPersona (REAPER set up to feel like it, by the same people). The panel's You card and the web view's Settings
-- (rt-settings2). -> its script, or nil (not installed here).
function tools.persona_file()
  local base = reaper.GetResourcePath() .. "/Scripts/ReaPersona"
  for _, f in ipairs({ base .. "/ReaPersona.lua", base .. "/Workflow/ReaPersona.lua", base .. "/ReaPersona/ReaPersona.lua" }) do
    if reaper.file_exists(f) then return f end
  end
end
function tools.open_persona()
  local f = tools.persona_file()
  if not f then return nil, "ReaPersona isn't on this computer" end
  local id = reaper.AddRemoveReaScript(true, 0, f, true)
  if id > 0 then reaper.Main_OnCommand(id, 0) end
  return id > 0 and "opened ReaPersona" or nil, "couldn't register ReaPersona as an action"
end
function tools.get_persona()
  if not reaper.APIExists("ReaPack_AddSetRepository") then return nil, "ReaPersona comes through ReaPack: install ReaPack first (reapack.com)" end
  local ok, err = reaper.ReaPack_AddSetRepository("ReaPersona", "https://raw.githubusercontent.com/FmsJay/ReaPersona/main/index.xml", true, 1)
  reaper.ReaPack_ProcessQueue(true)
  local sync = reaper.NamedCommandLookup("_REAPACK_SYNC")
  if ok and sync ~= 0 then reaper.Main_OnCommand(sync, 0) end
  return ok and "ReaPersona is on its way: ReaPack brings it in a minute, then this button says Open ReaPersona" or nil, "couldn't add ReaPersona to ReaPack: " .. tostring(err)
end

return tools
