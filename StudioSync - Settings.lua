local s = debug.getinfo(1, "S").source
local n = #s + 1
local f = load("LuaT\0“\r\n\26\nxV\0\0\0\0\0\0\0\0\0\0\0(w@" .. string.char(n // 128, n % 128 + 128) .. s .. "€€\0¯Q\0\0\0\0\0\0\0\0\0\0€\0D\0\0\0€\0\0D\0‹\0\0\0\0\0ƒ\0\05\0’\0‹\0\0	\0Ä\0\0	ƒ\0D‹\0\0\0€ƒ\0ÄDB\0\0008\0\0€F\r‡\0\0DB\0\0008\0€‚\0ƒ\05\0ÄÆ“†debugˆgetinfo‚S‡source†matchŒ^@?(.*)[/\\]ˆpackage…pathŒ/lib/?.lua;ˆrequire…band‹fromfolderˆhandoff‰settings„msg—Saved. Shared folder: …root\nYour name: …user\0\0€¯\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0€€\0…_ENV", s, "b", _ENV)
if not f then return reaper.MB("StudioSync needs REAPER 7 or newer, the 64-bit version.", "StudioSync", 0) end
return f(...)
