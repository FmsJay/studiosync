-- rt-c8 (docs/rt/rt-c8.md): an event file whose shared-folder copy doesn't read (half-synced, damaged) is read from the direct link's
-- inbox instead, so a file asked for by id (lib/needlist.lua) heals as soon as a bandmate's copy arrives, not after sync.UNREADABLE_SECS
-- (rt-sync2j Recommendation 2); and the inbox keeps that copy until the folder's is the same file. Each part fails without its piece:
--  1. direct.read_event: the folder's copy when it reads; else the inbox's; nil when neither does; the folder's alone without the link.
--  2. direct.prune: an inbox copy goes once the folder's copy is the same file, not merely there.
--  3. mirror's readers (event_file, light_event, a light event's state) and sync.receive read the inbox copy of a damaged folder file.
-- Lua 5.4, from the repo root.
package.path = "lib/?.lua;tests/fixtures/?.lua;" .. package.path
local E = require("editreaper")
local F = E.new("C:/A/Song.rpp")
reaper = F.reaper
local band = require("band")
local disk = {} -- path -> text
local function put(p, v) disk[p] = type(v) == "table" and band.json_encode(v) or v end
reaper.file_exists = function(p) return disk[p] ~= nil end
band.read_raw = function(p) return disk[p] end
band.read = band.read_raw
band.read_json = function(p)
  local s = disk[p]
  if not s then return nil end
  local ok, v = pcall(band.json_decode, s)
  if ok then return v end
end
band.files = function(d, ext)
  local out = {}
  for p in pairs(disk) do
    local dd, f = p:match("^(.*)/([^/]+)$")
    if dd == d and (not ext or f:sub(-#ext) == ext) then out[#out + 1] = f end
  end
  table.sort(out)
  return out
end
band.listing = band.files
band.subdirs = function(d)
  local out, seen = {}, {}
  for p in pairs(disk) do
    local rest = p:sub(1, #d + 1) == d .. "/" and p:sub(#d + 2)
    local s = rest and rest:match("^([^/]+)/")
    if s and not seen[s] then seen[s] = true; out[#out + 1] = s end
  end
  table.sort(out)
  return out
end
band.home = function() return "H" end
band.info = function() return { id = "sid" } end
local direct = require("direct")
local ROOT = "R"
local cfg = { root = ROOT, user = "James" }
local edir = ROOT .. "/Song/rooms/main/events"
local idir = "H/direct/sid/Song/rooms/main/events"
assert(direct.inbox_dir(cfg, edir) == idir, "the room's inbox")
local id = "Bee-" .. os.date("!%Y%m%d-%H%M%S", os.time()) .. "Z-00001-0001" -- (now: prune drops an event id over a day old, so a fixed date failed from the next day on)
local good = { type = "obj", obj = "track", id = id, user = "Bee", time = "2026-11-29T12:00:00Z", oid = "T-1", rev = 1, state = "TRACK" }

-- 1. read_event
put(edir .. "/" .. id .. ".json", '{"type":"obj","id":"' .. id .. '","sta') -- (damaged: cut off)
assert(direct.read_event(cfg, edir, id .. ".json") == nil, "no link: the folder's copy alone, and it doesn't read")
reaper.StudioSync_DirectStart, reaper.StudioSync_DirectSend, reaper.StudioSync_DirectStatus = function() return 1 end, function() return 1 end, function() return "" end
assert(direct.available(), "the link")
assert(direct.read_event(cfg, edir, id .. ".json") == nil, "nothing in the inbox yet")
put(idir .. "/" .. id .. ".json", good) -- (the bandmate's copy, asked for by id, arrives)
local ev = direct.read_event(cfg, edir, id .. ".json")
assert(ev and ev.state == "TRACK", "the inbox's copy, as the folder's doesn't read")
direct.started[ROOT] = true
assert(direct.read_event(nil, edir, id .. ".json").state == "TRACK", "with only the folder at hand too (mirror's readers), in a studio started here")
put(edir .. "/" .. id .. ".json", { type = "obj", id = id, state = "FOLDER" })
assert(direct.read_event(cfg, edir, id .. ".json").state == "FOLDER", "a folder copy that reads is the record")
print("rt-c8 1: an event file is read from the inbox when the folder's copy doesn't read")

-- 2. prune keeps the inbox copy until the folder's is the same file
put(edir .. "/" .. id .. ".json", '{"type":"obj","id":"' .. id .. '","sta')
local removed, real_remove = {}, os.remove
os.remove = function(p) removed[#removed + 1] = p; disk[p] = nil; return true end
direct.prune(cfg)
assert(#removed == 0 and disk[idir .. "/" .. id .. ".json"], "the folder's copy is there but damaged: the inbox's stays")
put(edir .. "/" .. id .. ".json", disk[idir .. "/" .. id .. ".json"]) -- (Syncthing brings it whole)
direct.prune(cfg)
os.remove = real_remove
assert(#removed == 1 and removed[1] == idir .. "/" .. id .. ".json", "the same file now: the inbox's goes")
print("rt-c8 2: the inbox keeps a copy until the folder's is the same file")

-- 3. mirror's readers and sync.receive
put(edir .. "/" .. id .. ".json", '{"type":"obj","id":"' .. id .. '","sta')
put(idir .. "/" .. id .. ".json", good)
local mirror = require("mirror")
local rdir = ROOT .. "/Song/rooms/main"
local e1 = mirror.event_file(rdir, id)
assert(e1 and e1.state == "TRACK", "mirror.event_file reads the inbox's copy")
local l = mirror.light_event(rdir, id .. ".json", false)
assert(l and l.state == "TRACK", "a light event and its state, from the inbox's copy")
local got = {}
local list, from = direct.listing(cfg, edir)
assert(#list == 1 and not from, "the name is in the folder's listing (not an inbox-only file)")
for _, f in ipairs(list) do got[#got + 1] = (from and from[f] and band.read_json(from[f])) or direct.read_event(cfg, edir, f) end
assert(got[1] and got[1].id == id, "receive's read, as sync.receive makes it")
local h = assert(io.open("lib/sync.lua", "rb")); local src = h:read("a"); h:close()
assert(src:find('require("direct").read_event(cfg, dir, f)', 1, true), "sync.receive reads through direct.read_event")
print("ok rt-c8")
