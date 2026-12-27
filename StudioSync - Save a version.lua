local s = debug.getinfo(1, "S").source
local n = #s + 1
local f = load("LuaT\0ì\r\n\26\nxV\0\0\0\0\0\0\0\0\0\0\0(w@" .. string.char(n // 128, n % 128 + 128) .. s .. "ÄÄ\0≥Q\0\0\0\0\0\0\0\0Å\0\0Ä\0D\0\0\0Ä\0Å\0D\0ã\0\0\0\0\0É\0\05\0í\0ã\0\0	\0ƒ\0\0	ÉÅ\0Dã\0\0é\0ÄÉ\0ƒéDB\0\0008\0\0ÄF\rã\0éˇƒ\0D\0BÅ\0\0∏\0ÄÉÅ\0EF\0Ä\0\0Ç	\0DFîÜdebugàgetinfoÇSásourceÜmatchå^@?(.*)[/\\]àpackageÖpathå/lib/?.lua;àrequireÖbandãfromfolderàhandoffàbindingáreaperçEnumProjectsÑmsg‰This project isn't shared yet: share it, or open it under Studio > Projects in StudioSync's window.âpanel_doçsave versionÅ\0\0Ä≥\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0ÄÄ\0ÅÖ_ENV", s, "b", _ENV)
if not f then return reaper.MB("StudioSync needs REAPER 7 or newer, the 64-bit version.", "StudioSync", 0) end
return f(...)
