-- Choosing a song (and room): REAPER's own menu, most recent activity first. The rows say who hosts each, who's in it and when anyone
-- last was (chooser.songs; chooser.match and chooser.best are the search the old window had).
local band = require("band")
local chooser = {}

-- What the window lists: { song, host, rooms, members, last (ISO time or "") }, most recent activity first.
-- keep(song): only songs it says yes to (Solo edit lists songs with a solo version).
function chooser.songs(cfg, keep)
  local out = {}
  local renamed = band.names and band.names(cfg.root) or {} -- (old name's tag -> the name now: _band/names.json)
  for _, song in ipairs(band.songs(cfg)) do
    if not keep or keep(song) then
      local s = band.read_json(band.session_path(cfg, song)) or {}
      local row, seen = { song = song, host = s.host or "?", rooms = {}, members = {}, last = s.published or "" }, {}
      local rdir = band.song_dir(cfg, song) .. "/rooms"
      for _, room in ipairs(band.subdirs(rdir)) do
        row.rooms[#row.rooms + 1] = room
        for _, f in ipairs(band.files(rdir .. "/" .. room .. "/status", ".json")) do -- each machine's receipt: who, and when
          local st = band.read_json(rdir .. "/" .. room .. "/status/" .. f)
          if type(st) == "table" then
            local who = type(st.user) == "string" and (renamed[(st.user:gsub("[^%w]", "_")):upper()] or st.user)
            if who and not seen[who] then seen[who] = true; row.members[#row.members + 1] = who end
            if type(st.time) == "string" and st.time > row.last then row.last = st.time end
          end
        end
      end
      if #row.members == 0 then -- older songs have no receipts: who sent takes (takes are named <user>-<date>-...)
        for _, room in ipairs(row.rooms) do
          for _, f in ipairs(band.files(rdir .. "/" .. room .. "/takes", ".json")) do
            local who = f:match("^(.-)%-%d%d%d%d%d%d%d%d%-")
            if who and not seen[who] then seen[who] = true; row.members[#row.members + 1] = who:gsub("_", " ") end
          end
        end
      end
      row.folder = (band.read_json(band.song_dir(cfg, song) .. "/folder.json") or {}).folder or ""
      if #row.rooms == 0 then row.rooms = { "main" } end
      table.sort(row.rooms, function(a, z) -- main first, side rooms by name
        if (a == "main") ~= (z == "main") then return a == "main" end
        return a < z
      end)
      table.sort(row.members)
      out[#out + 1] = row
    end
  end
  table.sort(out, function(a, z) if a.last ~= z.last then return a.last > z.last end return a.song < z.song end)
  return out
end

-- Put a song in a folder ("" = none). The folder lives in the song's own folder.json, so the whole band sees the
-- same folders and two people filing different songs never write the same file.
function chooser.set_folder(cfg, song, folder)
  folder = (folder or ""):gsub("[%c/\\]", ""):match("^%s*(.-)%s*$")
  local path = band.song_dir(cfg, song) .. "/folder.json"
  if folder == "" then os.remove(path) else band.write_json(path, { folder = folder }) end
  return folder
end

-- The rows by folder: { { name, rows } }, folders by name and songs without one last (name ""). Every row of the
-- given list appears once, in its order.
function chooser.groups(rows)
  local by, names = {}, {}
  for _, r in ipairs(rows) do
    local f = r.folder or ""
    if not by[f] then by[f] = {}; names[#names + 1] = f end
    table.insert(by[f], r)
  end
  table.sort(names, function(a, z)
    if (a == "") ~= (z == "") then return z == "" end
    return a:lower() < z:lower()
  end)
  local out = {}
  for _, n in ipairs(names) do out[#out + 1] = { name = n, rows = by[n] } end
  return out
end

-- Whether a row matches what's typed: every word somewhere in its song, folder, host, bandmates or rooms.
function chooser.match(row, text)
  local hay = (row.song .. " " .. (row.folder or "") .. " " .. row.host .. " " .. table.concat(row.members, " ") .. " " .. table.concat(row.rooms, " ")):lower()
  for word in (text or ""):lower():gmatch("%S+") do
    if not hay:find(word, 1, true) then return false end
  end
  return true
end

-- The row to select for what's typed: the song named exactly that, else one whose name starts with it, else one
-- that has it in its name, else the first shown. `groups` as chooser.groups gives them (the order they're shown).
-- (Mac, 2026-10-31: "Mirror Test" typed selected MirrorTest4, the newest of several matches, and Enter opens it.)
function chooser.best(groups, text)
  local t = (text or ""):lower():match("^%s*(.-)%s*$")
  local best, score
  for _, g in ipairs(groups) do
    for _, r in ipairs(g.rows) do
      local n = r.song:lower()
      local s = t == "" and 0 or n == t and 3 or n:sub(1, #t) == t and 2 or n:find(t, 1, true) and 1 or 0
      if not best or s > score then best, score = r, s end
    end
  end
  return best
end

-- "5 min ago", "3 h ago", "2 days ago" for an ISO UTC time.
function chooser.ago(iso, now)
  local secs = band.age(iso, now)
  if not secs or secs == math.huge then return "" end
  if secs < 90 then return "just now" end
  if secs < 5400 then return string.format("%d min ago", math.floor(secs / 60 + 0.5)) end
  if secs < 129600 then return string.format("%d h ago", math.floor(secs / 3600 + 0.5)) end
  return string.format("%d days ago", math.floor(secs / 86400 + 0.5))
end

-- Opens the chooser: REAPER's own menu of the projects, most recent activity first (its searchable window went with the panel, WP11).
-- done(song, room) once one is picked, done() if it's closed. opts: title, action, rooms = nil (song only) | "pick" (an existing room) | "new",
-- keep(song).
function chooser.open(cfg, opts, done)
  local rows = chooser.songs(cfg, opts.keep)
  if #rows == 0 then return done() end
  local list = {}
  for _, r in ipairs(rows) do list[#list + 1] = r.song end
  local song = band.pick(list)
  if not song then return done() end
  local room
  for _, r in ipairs(rows) do if r.song == song then room = #r.rooms > 1 and opts.rooms and band.pick(r.rooms) or r.rooms[1] end end
  if not room then return done() end
  return done(song, room)
end

return chooser
