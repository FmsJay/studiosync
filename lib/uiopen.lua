-- Which UI StudioSync opens by itself, and opening it (rt-ui11, WP10 of docs/rt/rt-parity.md: the switch). The web view is the UI by
-- default, for new and existing computers (ExtState "ui" unset or "web"); "panel" (Settings > This computer > Window) keeps the Classic
-- panel, which stays for one release after a band test passes on the web view (decision D3), then goes (WP11). A computer whose extension
-- has no web view (not loaded, too old: Autostart's box says so) gets the Classic panel too, as paneldo.show falls back. GPL-3.0-or-later.
local band = require("band")
local uiopen = {}
uiopen.WAIT = 30 -- seconds an open waits for StudioSync's server at REAPER's start before giving up (said in the log)

-- -> "web" or "panel": what Autostart opens here.
function uiopen.which()
  if reaper.GetExtState(band.SECTION, "ui") == "panel" or not reaper.StudioSync_WebUIDock then return "panel" end
  return "web"
end

-- Is StudioSync's window open, in any shape (full, the strip, the button)? Its own action's toggle (extension/webui_dock.cpp on_toggle).
function uiopen.web_shown()
  local id = reaper.NamedCommandLookup and reaper.NamedCommandLookup("_STUDIOSYNC_WEBUI_DOCK") or 0
  return id > 0 and reaper.GetToggleCommandState(id) == 1
end

-- The Classic panel, opened where it isn't running (running it again would close it). dir: the scripts' folder.
function uiopen.panel(dir)
  local id = reaper.AddRemoveReaScript(true, 0, dir .. "/StudioSync - Panel.lua", true)
  if id > 0 and reaper.GetToggleCommandState(id) ~= 1 then reaper.Main_OnCommand(id, 0) end
  return id > 0
end

-- Autostart's opens: StudioSync's window at page/sub, only where it isn't open already (as the panel's opens did nothing while it ran).
-- strip: as the strip (StudioSync_WebUIDock(2); an older extension opens it full); else full, docked or floating where it was kept. Before
-- the server is up (REAPER just started) it's tried again each pass for WAIT seconds (uiopen.tick). Where the window can't open here, the
-- reason and the page in the browser, as Open page does: asked once per REAPER run, only while nothing plays; after that, the log.
local want, asked = nil, false
local function try(now)
  if uiopen.web_shown() then return "open" end
  local webenv = require("webenv")
  local ok, why, port = webenv.show(want.page, want.sub, not want.strip, want.strip and 2 or 1)
  if ok then return "web" end
  if not port and now < want.till then return "wait" end
  band.log("StudioSync's window couldn't open by itself: " .. (why or "StudioSync hasn't started in this REAPER yet"))
  if port and not asked and reaper.GetPlayState() == 0 then
    asked = true
    webenv.offer_browser(want.page, want.sub, why, port)
  end
  return "failed"
end
function uiopen.tick()
  if not want then return nil end
  local r = try(reaper.time_precise())
  if r ~= "wait" then want = nil end
  return r
end
-- -> "open" (it already was), "web" (opened), "wait" (tried again by tick), "failed".
function uiopen.show(page, sub, strip)
  want = { page = page, sub = sub, strip = strip and true or nil, till = reaper.time_precise() + uiopen.WAIT }
  return uiopen.tick()
end

return uiopen
