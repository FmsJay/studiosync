local s = debug.getinfo(1, "S").source
local n = #s + 1
local f = load("LuaT\0ì\r\n\26\nxV\0\0\0\0\0\0\0\0\0\0\0(w@" .. string.char(n // 128, n % 128 + 128) .. s .. "ÄÄ\0àQ\0\0\0\0\0R\0\0\0Ä\0ÄÄF\0F\0ÜÜMAKERãWhole StepÖREPOíFmsJay/studiosyncÜEMAILõwholestepstudios@gmail.comÅ\0\0Äà\0\0\0\0\0\0ÄÄ\0ÅÖ_ENV", s, "b", _ENV)
if not f then error("StudioSync needs REAPER 7 or newer, the 64-bit version.", 0) end
return f(...)
