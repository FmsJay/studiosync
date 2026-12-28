local s = debug.getinfo(1, "S").source
local n = #s + 1
local f = load("LuaT\0“\r\n\26\nxV\0\0\0\0\0\0\0\0\0\0\0(w@" .. string.char(n // 128, n % 128 + 128) .. s .. "€€\0ºQ\0\0\0\0\0\0\0\0\0\0€\0D\0\0\0€\0\0D\0‹\0\0\0\0\0ƒ\0\05\0’\0‹\0\0	\0Ä\0\0	ƒ\0D‹\0\0\0€ƒ\0ÄDB\0\0008\0\0€F\rDB\0\0008\0\0€Æ‹\0	\0Ä\0\0\0ÿD\0Ä\0Â\0\0008\0€ƒ‚	\0Â‚\0\0008\0\0€ƒ\n\0ÄÆ•†debugˆgetinfo‚S‡source†matchŒ^@?(.*)[/\\]ˆpackage…pathŒ/lib/?.lua;ˆrequire…band‹fromfolderˆhandoff‰settings‡webenv…openˆbinding‡reaperEnumProjectsˆsession‡studio\0\0€º\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0€€\0…_ENV", s, "b", _ENV)
if not f then return reaper.MB("StudioSync needs REAPER 7 or newer, the 64-bit version.", "StudioSync", 0) end
return f(...)
