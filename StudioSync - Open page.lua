-- @description StudioSync: open StudioSync's window at a page (a menu of its pages at the mouse)
-- Bind it to a key or a toolbar button (Actions list > "StudioSync - Open page" > Add shortcut): a menu of StudioSync's pages pops up where the
-- mouse is, and the one you click opens in StudioSync's window docked in REAPER (brought forward if it's already open). Where that window
-- can't open here, it says why and offers the same page in your browser. docs/rt/rt-native.md (WP8 of docs/rt/rt-parity.md).
local dir = debug.getinfo(1, "S").source:match("^@?(.*)[/\\]")
package.path = dir .. "/lib/?.lua;" .. package.path
local band = require("band")
if require("fromfolder").handoff(debug.getinfo(1, "S").source) then return end -- (an old copy's button or key: the copy this computer runs from now)

-- label, page, sub-tab (lib/webenv.lua's nine pages; the sub-tab names are lib/webui/tabs.js's). "#": a greyed title.
local PAGES = {
  { "#Open StudioSync at" },
  { "Studio (projects, people)", "studio" },
  { "Session (who's here, play together, rooms)", "session" },
  { "Project", "project" },
  { "Project > Mixer", "project", "mixer" },
  { "Chat", "chat" },
  { "History (changes)", "history", "changes" },
  { "History > Versions", "history", "versions" },
  { "Plug-ins", "plugins" },
  { "AI", "ai" },
  { "Health", "health" },
  { "Settings", "settings" },
}

local labels = {}
for i, p in ipairs(PAGES) do labels[i] = p[1] end
local got = band.pick(labels)
local pick
for _, p in ipairs(PAGES) do if got and p[1] == got and p[2] then pick = p end end
if not pick then return end -- (Esc, or a click away from the menu)

local cfg = band.settings()
if not cfg then return end
local webui, webenv = require("webui"), require("webenv")
if not reaper.StudioSync_WebUIDock then
  return band.msg(require("compat").ext_box(reaper.StudioSync_WebUIStart ~= nil, reaper.GetExtState(band.SECTION, "menu extension"), require("tools").EXT_WANT, reaper.GetOS())
    or "StudioSync's extension here is too old to open StudioSync's window. Restart REAPER; if it's still too old, run StudioSync's installer again.")
end
webui.start(cfg) -- (the window's server with this studio; the extension starts it by itself otherwise, for this computer only)
webenv.nav_request(pick[2], pick[3], true)
if reaper.StudioSync_WebUIDock(1) >= 0 then return end
-- the window couldn't open here (no WebView2 / WebKitGTK, StudioSync not started yet): why, and the same page in the browser
local why = reaper.GetExtState(band.SECTION, "web ui dock error")
local port = webui.status().port
if not port then return band.msg(why ~= "" and why or "StudioSync's window couldn't open here. Restart REAPER and try again.") end
if reaper.MB((why ~= "" and why or "StudioSync's window couldn't open here.") .. "\n\nOpen this page in your browser instead?", "StudioSync", 4) == 6 then
  band.open_url(webui.local_url(port) .. "#" .. webenv.route(pick[2], pick[3]))
end
