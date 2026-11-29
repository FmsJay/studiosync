-- @description StudioSync: menu at the mouse (undo, restore, take control, Real time mode, chat, ping)
-- StudioSync's everyday moves in a menu that pops up where the mouse is: bind it to a key or a mouse button (Actions list > "StudioSync -
-- Radial menu" > Add shortcut). Click an item to do it; Esc or a click anywhere else closes it. It was a ring drawn with a GUI add-on; it's
-- REAPER's own menu now, so it needs nothing else installed (docs/rt/rt-parity.md D6, docs/rt/rt-native.md). Live sync does the work, the
-- panel open or not (lib/paneldo.lua), so every choice asks first exactly as its control does; Restore… and Chat open the web view on that page.
local dir = debug.getinfo(1, "S").source:match("^@?(.*)[/\\]")
package.path = dir .. "/lib/?.lua;" .. package.path
local band = require("band")
if require("fromfolder").handoff(debug.getinfo(1, "S").source) then return end -- (an old copy's button or key: the copy this computer runs from now. 0.59.24)

local cfg = band.settings()
if not cfg then return end
local proj = reaper.EnumProjects(-1)
local b = band.binding(proj)
if not b then return band.msg("This project isn't shared with your studio yet, so this menu has nothing to do here.\n\nShare it, or open one of the studio's projects: StudioSync's window > Studio > Projects.") end

local live = require("live")
local driving = require("sync").driver(cfg, b.song, b.room, band.read_json(band.session_path(cfg, b.song))) == cfg.user
local rt = live.realtime_on(proj) or live.ninjam_master(proj) or require("streams").in_time_on(proj) -- (Real time mode in any of its ways, Time-sync too: 0.59.8; In time, built in: rt-audit)
-- where a ping goes: the timeline under the mouse as the menu opens (SWS), else the edit cursor
local ping_pos = reaper.BR_PositionAtMouseCursor and reaper.BR_PositionAtMouseCursor(true) or -1
if ping_pos < 0 then ping_pos = reaper.GetCursorPositionEx(proj) end

-- The items, in the wheel's order. Each does one of: verb (band.panel_do: Live sync's tab in front carries it out, lib/paneldo.lua), script
-- (run here, as the wheel did), ping (a marker for everyone). In gfx.showmenu's words "!" ticks an item (a switch that's on) and "#" greys it.
local ITEMS = {
  { "#StudioSync: " .. b.song }, -- (whose session this is: the wheel's middle said so)
  { "Undo my last change (for everyone; asks first)", verb = "undo" },
  { "Redo (asks first)", verb = "redo" },
  { "Restore… (History: undo any one change, or go back to a moment)", verb = "history" },
  driving and { "!#You're driving: your deletes, moves and lane choices go to everyone" } or
    { "Take control (your deletes, moves and lane choices go to everyone; asks first)", script = "StudioSync - Take control.lua" },
  { (rt and "!" or "") .. "Real time mode (play, stop and record follow whoever presses them)", verb = "realtime" },
  { "Chat", verb = "chat" },
  { string.format("Ping here: a marker at %.2f s on everyone's timeline for %d seconds", ping_pos, require("presence").PING_SHOWN), ping = ping_pos },
}

local labels = {}
for i, it in ipairs(ITEMS) do labels[i] = it[1] end
local got = band.pick(labels) -- (REAPER's menu at the mouse; nothing picked: nil)
for _, it in ipairs(ITEMS) do
  if got and it[1] == got then
    if it.verb then band.panel_do(dir, it.verb)
    elseif it.script then dofile(dir .. "/" .. it.script)
    elseif it.ping then require("presence").ping_here(proj, it.ping) end
    break
  end
end
