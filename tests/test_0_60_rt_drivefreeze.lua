-- The cloud copy's worker stops answering (rt-drivefreeze, docs/rt/rt-drivefreeze.md). On the Mac 11-29 (0.67.0) the worker stuck on a
-- Google Drive folder three times, passes went back to REAPER's thread "for 10 minutes", and the next one listed the same folder there:
-- REAPER froze 2 min 44 s. Here a stand-in worker that starts, beats once and then never answers (a File Provider folder holding a call):
--  - no cloud call ever reaches REAPER's thread (Live sync's choice between the worker and the old pass, as it makes it, every pass);
--  - after three failures the copy pauses (Health and the log say so), with back-off; drive.root keeps out of the folder meanwhile;
--  - after the pause a new worker is started, and once one answers the copy carries on and Health clears.
package.path = "lib/?.lua;" .. package.path
local json = require("json")

local fs, mt, tick = {}, {}, 0
local main_cloud = 0 -- cloud calls made through REAPER's functions: REAPER's own thread
local function on_cloud(p) if type(p) == "string" and (p == "/C" or p:sub(1, 3) == "/C/") then main_cloud = main_cloud + 1 end end
local function put(p, v) fs[p] = v; tick = tick + 1; mt[p] = tick end
local function kids(dir, want_dirs)
  local out, seen = {}, {}
  for p in pairs(fs) do
    local rest = p:sub(1, #dir + 1) == dir .. "/" and p:sub(#dir + 2)
    if rest then
      local first, more = rest:match("^([^/]+)(/?)")
      if first and (more == "/") == want_dirs and not seen[first] then seen[first] = true; out[#out + 1] = first end
    end
  end
  table.sort(out)
  return out
end
local logs, ext, clock = {}, {}, 1000
local band = {
  SECTION = "StudioSync", WIN = false,
  files = function(dir, e)
    on_cloud(dir)
    local out = {}
    for _, f in ipairs(kids(dir, false)) do if not e or f:lower():sub(-#e) == e then out[#out + 1] = f end end
    return out
  end,
  subdirs = function(dir) on_cloud(dir); return kids(dir, true) end,
  listing = function(dir, e) local out = {}; for _, f in ipairs(kids(dir, false)) do if not e or f:lower():sub(-#e) == e then out[#out + 1] = f end end; return out end,
  read = function(p) on_cloud(p); return fs[p] end,
  read_json = function(p) on_cloud(p); local s = fs[p]; if not s then return nil end; local ok, v = pcall(json.decode, s); return ok and type(v) == "table" and v or nil end,
  write_json = function(p, t) on_cloud(p); put(p, json.encode(t)) end,
  write_atomic = function(p, s) on_cloud(p); put(p, s) end,
  json_encode = function(t) return json.encode(t) end, json_decode = function(s) local ok, v = pcall(json.decode, s); return ok and v or nil end,
  size = function(p) on_cloud(p); return fs[p] and #fs[p] or nil end,
  copy_atomic = function(a, z) on_cloud(a); on_cloud(z); put(z, fs[a]) end,
  copy_background = function(a, z) on_cloud(a); on_cloud(z); put(z, fs[a]) end,
  log = function(s) logs[#logs + 1] = s end,
  home = function() return "/H" end,
  info = function() return { drive = "StudioSync - Test", id = "bandsync" } end,
  song_dir = function(cfg, song) return cfg.root .. "/" .. song end,
  studio_update_key = function() return nil end,
  ext_json = function(_, k) local s = ext[k]; if not s or s == "" then return nil end; local ok, v = pcall(json.decode, s); return ok and v or nil end,
  set_ext_json = function(_, k, t) ext[k] = json.encode(t) end,
}
package.loaded.band = band
reaper = setmetatable({
  time_precise = function() return clock end,
  file_exists = function(p) on_cloud(p); return fs[p] ~= nil end,
  EnumerateFiles = function(dir, i) if i < 0 then return nil end; on_cloud(dir); return kids(dir, false)[i + 1] end,
  EnumerateSubdirectories = function(dir, i) if i < 0 then return nil end; return band.subdirs(dir)[i + 1] end,
  RecursiveCreateDirectory = function(d) on_cloud(d); return 1 end,
  GetExtState = function(_, k) return ext[k] or "" end,
  SetExtState = function(_, k, v) ext[k] = v end,
  GetOS = function() return "Other" end,
  GetPlayState = function() return 0 end,
}, { __index = function() return function() end end })
local real_remove, real_rename = os.remove, os.rename
os.remove = function(p) on_cloud(p); if fs[p] == nil then return nil, "no such file" end; fs[p], mt[p] = nil, nil; return true end
os.rename = function(a, z) on_cloud(a); on_cloud(z); if fs[a] == nil or fs[z] ~= nil then return nil, "can't" end; put(z, fs[a]); fs[a], mt[a] = nil, nil; return true end
local function check(cond, what) if not cond then os.remove, os.rename = real_remove, real_rename; error(what, 2) end end
package.loaded.songsync = { here = function() return { "Song" } end }
package.loaded.groups = { role = function() return "member" end, trusted = function() return {} end }

local drive, bg, cm = require("drive"), require("drivebg"), require("cloudmodes")
cm.settings_for = function() return cm.clean({ mode = "everything" }) end
bg.tmp("/T")
local HERE, THERE, CFG = "/S/Song/rooms/main", "/C/Song/rooms/main", { root = "/S", user = "James" }
local e = { type = "edit", id = "James-20261101-000001Z-1", time = "2026-11-01T00:01:00Z", user = "James", oid = "O1" }
put(HERE .. "/events/" .. e.id .. ".json", json.encode(e))
put("/C/Song/rooms/main/events/.keep", "") -- (the cloud copy is there)

-- The worker: `stuck` = starts, beats on the job's first step, then never again (a cloud folder holding its call); else it answers.
local stuck, spawns = true, 0
bg.spawn = function(_, tok)
  spawns = spawns + 1
  local j = bg.job()
  if stuck and j then put(j.dir .. "/beat", tok .. " " .. (os.time() - 100) .. " " .. j.name .. " 1 " .. bg.version()) end
end
local function answer() -- (a worker that answers: each step done on the stand-in drive, never through REAPER's functions)
  if stuck then return end
  for p in pairs(fs) do
    local name = p:match("^/T/bandsync%-drive%-%x+/(plan%-[^/]+)%.txt$")
    if name then
      local out, i = {}, 0
      for line in fs[p]:gmatch("[^\n]+") do
        local op, a, b = line:match("^(%a)\t([^\t]*)\t([^\t]*)\t")
        if op then
          i = i + 1
          if op == "L" then
            local t = { (#kids(a, false) + #kids(a, true) > 0) and "ok" or "none" }
            for _, f in ipairs(kids(a, false)) do t[#t + 1] = "f\t" .. #fs[a .. "/" .. f] .. "\t" .. mt[a .. "/" .. f] .. "\t" .. f end
            for _, d in ipairs(kids(a, true)) do t[#t + 1] = "d\t0\t0\t" .. d end
            put(b, table.concat(t, "\n") .. "\n"); out[#out + 1] = i .. "\tok"
          elseif op == "C" and fs[a] then put(b, fs[a]); out[#out + 1] = i .. "\tok\t" .. #fs[a] .. "\t" .. mt[a]
          else out[#out + 1] = i .. "\tno\tmissing" end
        end
      end
      out[#out + 1] = "end"
      fs[p] = nil
      put((p:gsub("/plan%-", "/result-")), table.concat(out, "\n") .. "\n")
      put(p:match("^(.*)/") .. "/beat", "x 0 - 0 v") -- (it beats; any token)
      return
    end
  end
end
-- One Live sync pass as Live sync makes it: through the worker while drive.bg_on(), else the old pass on REAPER's thread.
local status
local function pass()
  clock = clock + 2
  answer()
  if drive.bg_on() then
    local moved, more, err = drive.bg_step(CFG, "/C", "Song", { { HERE, THERE } }, 0.5)
    if moved then status = { at = os.time(), moved = moved, more = more or nil, err = err } end
  else
    pcall(drive.mirror, HERE, THERE, 0.1, "James")
    status = { at = os.time(), moved = 0 }
  end
end
local function count(find) local n = 0; for _, l in ipairs(logs) do if l:find(find, 1, true) then n = n + 1 end end; return n end

-- 1. three failures in a row: paused, never the old pass here
for _ = 1, 40 do pass(); if bg.paused and bg.paused() then break end end -- (bg.paused: none before rt-drivefreeze, where the next check fails)
check(main_cloud == 0, "no cloud call on REAPER's thread while the worker stops answering: " .. main_cloud)
check(count("stopped answering") >= 3, "each stuck worker given up on: " .. count("stopped answering"))
check(drive.bg_on(), "passes still go to the worker, never back to REAPER's thread")
check(count("passes run in REAPER again") == 0, "and the log never says they run in REAPER again")
check(bg.paused() and count("the cloud copy is paused for 60 s") == 1, "the copy is paused, said once in the log: " .. tostring(bg.paused()))
local spawned_paused = spawns
for _ = 1, 20 do pass() end -- (40 s more, inside the 60 s pause)
check(spawns == spawned_paused and main_cloud == 0, "while paused no worker is started and nothing is planned: " .. spawns - spawned_paused)
check(status and status.err and status.err:find("paused", 1, true), "the pass says so: " .. tostring(status and status.err))
local row = drive.health_row(status, os.time(), "Google Drive")
check(row and row[2] == false and row[3] == "yellow" and row[4]:find("paused", 1, true) and row[5]:find("stopped answering", 1, true)
  and row[5]:find("3 times in a row", 1, true) and row[5]:find("REAPER doesn't wait", 1, true), "Health says paused, and why: " .. tostring(row and row[5]))
-- drive.root keeps out of the stuck folder: its 5-minute look isn't made on REAPER's thread while the worker is failing
ext["drive_seen"] = "/C"
main_cloud = 0
check(drive.root(CFG) == "/C" and main_cloud == 0, "drive.root answers without listing the cloud folder here: " .. main_cloud)

-- 2. the pause ends: a new worker tries; it stops answering again, and the pause doubles
for _ = 1, 20 do pass() end
check(spawns > spawned_paused, "after the pause a new worker was started")
for _ = 1, 30 do pass() end
check(count("the cloud copy is paused for 120 s") == 1 and main_cloud == 0, "failed again: paused twice as long, still nothing here")

-- 3. a worker that answers: the copy carries on, Health clears
stuck = false
for _ = 1, 200 do pass(); if not bg.paused() and not drive.bg_busy() and count("answers again") > 0 then break end end
check(count("answers again") == 1 and ext["drive worker"] == "" and not bg.paused(), "the copy carries on once a worker answers: " .. tostring(ext["drive worker"]))
check(fs[THERE .. "/events/" .. e.id .. ".json"] and main_cloud == 0, "the change reached the cloud copy through the worker, nothing here")
row = drive.health_row({ at = os.time(), moved = 1 }, os.time(), "Google Drive")
check(row and row[2] == true and not row[4]:find("paused", 1, true), "and Health is back to normal: " .. tostring(row and row[4]))

os.remove, os.rename = real_remove, real_rename
print("ok drivefreeze: a worker that stops answering pauses the copy (Health and log say so, back-off 60 s then 120 s), never a cloud call on REAPER's thread, carries on once one answers")
