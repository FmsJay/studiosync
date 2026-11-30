-- rt-linuxext: fromfolder.extension_tick on a Linux computer whose studio folder has capitals and spaces ("StudioSync Smiley Studios"), on a
-- case-sensitive disk (an in-memory one here: Windows' own disk would find a lowercased path too). The new extension is swapped in by its
-- real path, and every reason it gives up is said once in the log, never silently (LinuxBox kept 1.0.39 for a week with nothing logged).
package.path = "lib/?.lua;" .. package.path
local fails = 0
local function check(c, what) if not c then fails = fails + 1; print("FAIL: " .. what) end end

local ext, arch = {}, "x86_64"
reaper = setmetatable({
  GetOS = function() return "Other" end, -- (REAPER's word on LinuxBox)
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetResourcePath = function() return "/home/studio/REAPER" end,
  ExecProcess = function(cmd) return cmd == "/bin/uname -m" and ("0\n" .. arch .. "\n") or nil end,
  time_precise = os.clock,
}, { __index = function() return function() return 0 end end })

local band = require("band")
package.loaded.tools = { EXT_WANT = "1.0.42" }
local logs = {}
band.log = function(t) logs[#logs + 1] = t end

-- The disk: exact names only. Installed after band.lua and fromfolder.lua are loaded (require reads the real files).
local files, opened = {}, {}
local real_open, real_rename, real_remove = io.open, os.rename, os.remove
local function handle(path, mode)
  local buf = mode:find("w") and {} or nil
  local data, pos = files[path], 1
  return {
    read = function(_, _) local s = data:sub(pos); pos = #data + 1; return s end,
    write = function(self, s) buf[#buf + 1] = s; return self end,
    seek = function(_, _) return #table.concat(buf or {}) end,
    close = function() if buf then files[path] = table.concat(buf) end; return true end,
  }
end
io.open = function(path, mode)
  mode = mode or "r"
  opened[#opened + 1] = path
  if mode:find("w") then return handle(path, mode) end
  if files[path] == nil then return nil, path .. ": No such file or directory" end
  return handle(path, mode)
end
os.rename = function(a, b) if files[a] == nil then return nil, a .. ": No such file or directory" end; files[b], files[a] = files[a], nil; return true end
os.remove = function(p) if files[p] == nil then return nil, p .. ": No such file or directory" end; files[p] = nil; return true end
reaper.file_exists = function(p) return files[p] ~= nil end

local DIR = "/home/studio/StudioSync Smiley Studios/_tools/studiosync"
local TO = "/home/studio/REAPER/UserPlugins/reaper_studiosync-x86_64.so"
local function build(v) return ("\127ELF" .. string.rep("x", 20000) .. v .. "\0" .. string.rep("y", 100)) end
local function fresh(have, a)
  package.loaded.fromfolder = nil
  local ok, ff = pcall(require, "fromfolder")
  assert(ok, tostring(ff))
  ext["BandSync/menu extension"], arch, logs = have, a or "x86_64", {}
  for k in pairs(files) do files[k] = nil end
  files[TO] = build("1.0.39")
  return ff
end
local function said(pat) for _, l in ipairs(logs) do if l:find(pat) then return true end end end

-- 1. The swap, from the mixed-case folder.
local ff = fresh("1.0.39")
files[DIR .. "/extension/reaper_studiosync-x86_64.so"] = build("1.0.42")
check(ff.extension_tick(DIR) == true, "1: put in")
check(files[TO] == build("1.0.42"), "1: the new build is in UserPlugins")
check(files[TO .. ".old-1.0.39"] == build("1.0.39"), "1: the loaded one renamed aside")
check(said("is in place of 1%.0%.39"), "1: said so")
for _, p in ipairs(opened) do check(not p:find("/home/studio/studiosync smiley", 1, true), "1: nothing opened by a lowercased path: " .. p) end
-- (its next look in a fresh script: already in, nothing more)
ff = fresh("1.0.39"); files[DIR .. "/extension/reaper_studiosync-x86_64.so"] = build("1.0.42"); files[TO] = build("1.0.42")
check(ff.extension_tick(DIR) == nil and #logs == 0, "1: already in: quiet")

-- 2. The build for this machine isn't there (an ARM computer, only the x86_64 build in the folder): said once, looked at again.
ff = fresh("1.0.39", "aarch64")
files[DIR .. "/extension/reaper_studiosync-x86_64.so"] = build("1.0.42")
check(ff.extension_tick(DIR) == nil, "2: nothing put in")
check(#logs == 1 and said("reaper_studiosync%-aarch64%.so can't be read"), "2: said why, with the path: " .. tostring(logs[1]))
check(logs[1] and logs[1]:find(DIR, 1, true), "2: the real path in the line")
ff.extension_tick(DIR); ff.extension_tick(DIR)
check(#logs == 1, "2: said once, not every look")
files[DIR .. "/extension/reaper_studiosync-aarch64.so"] = build("1.0.42")
check(ff.extension_tick(DIR) == true, "2: put in once it's arrived")

-- 3. A file too short to be one (Syncthing part way): said.
ff = fresh("1.0.39")
files[DIR .. "/extension/reaper_studiosync-x86_64.so"] = "short"
check(ff.extension_tick(DIR) == nil and said("too short to be one"), "3: too short, said")
check(files[TO] == build("1.0.39"), "3: the loaded one untouched")

-- 4. Not the build this code wants: said (as before), left alone.
ff = fresh("1.0.39")
files[DIR .. "/extension/reaper_studiosync-x86_64.so"] = build("1.0.41")
check(ff.extension_tick(DIR) == nil and said("isn't 1%.0%.42"), "4: wrong build, said")
check(files[TO] == build("1.0.39"), "4: the loaded one untouched")

-- 5. No extension loaded at all: said once.
ff = fresh("")
files[DIR .. "/extension/reaper_studiosync-x86_64.so"] = build("1.0.42")
ff.extension_tick(DIR); ff.extension_tick(DIR)
check(#logs == 1 and said("isn't loaded"), "5: no extension, said once")
-- (nor anything when it's already the one wanted)
ff = fresh("1.0.42")
check(ff.extension_tick(DIR) == nil and #logs == 0, "5: up to date: quiet")

-- 6. A keyed studio: the signature is checked on the real-case folder, and a refusal is said.
local seen
band.from_shared, band.update_key = function() return true end, function() return "k" end
band.signed_ok = function(d) seen = d; return files[d .. "/lib/files.txt.sig"] ~= nil, "not signed" end
ff = fresh("1.0.39")
files[DIR .. "/extension/reaper_studiosync-x86_64.so"] = build("1.0.42")
files[DIR .. "/lib/files.txt.sig"] = "sig"
check(ff.extension_tick(DIR) == true and seen == DIR, "6: signed copy, real path, put in: " .. tostring(seen))
ff = fresh("1.0.39")
files[DIR .. "/extension/reaper_studiosync-x86_64.so"] = build("1.0.42")
check(ff.extension_tick(DIR) == nil and said("wasn't put in: not signed"), "6: unsigned, said")

io.open, os.rename, os.remove = real_open, real_rename, real_remove
print(fails == 0 and "ok test_0_60_rt_linuxext" or ("FAILED " .. fails))
