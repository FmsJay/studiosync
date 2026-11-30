-- @description StudioSync: open StudioSync's window (the old panel's action, kept for keys and toolbar buttons bound to it)
-- The old panel went with WP11 (docs/rt/rt-wp11.md): StudioSync's window is the web view docked in REAPER. A key, toolbar button or menu
-- item made for "StudioSync - Panel" runs this and opens that window instead (Session in a studio project, else Studio). GPL-3.0-or-later.
local dir = debug.getinfo(1, "S").source:match("^@?(.*)[/\\]")
package.path = dir .. "/lib/?.lua;" .. package.path
local band = require("band")
if require("fromfolder").handoff(debug.getinfo(1, "S").source) then return end -- (an old copy's button or key: the copy this computer runs from now)
local cfg = band.settings()
if not cfg then return end
require("webenv").open(cfg, band.binding(reaper.EnumProjects(-1)) and "session" or "studio")
