-- lib/undo.lua's pure half: which undo Ctrl+Z means
package.path = "lib/?.lua;" .. package.path
local undo = require("undo")
assert(undo.native("Edit item") and undo.native("Move items"), "your own edit: REAPER's undo")
assert(not undo.native("StudioSync: changes from the band"), "a bandmate's change on top: yours instead")
assert(not undo.native("StudioSync: go back"), "or StudioSync's own")
assert(not undo.native(nil) and not undo.native(""), "nothing on REAPER's list: yours, if there is one")
-- (rt-webchecks) which points StudioSync made syncing (REAPER's own Undo of one is put back and becomes your Undo, Live sync's tick) and which
-- are this person's edits made through StudioSync (a web page's, the phone's, the AI tools'): REAPER's Undo of a web page's split was redone
-- and stepped back as StudioSync's, and the redo brought back a state from before the look gave the new piece its id: two items with one id,
-- and the piece came back (live check wcedit e6 on 0.66.2)
assert(undo.synced("StudioSync: changes from the others") and undo.synced("StudioSync: go back") and undo.synced("BandSync: changes"), "StudioSync's own points")
assert(not undo.synced("StudioSync web page: split item") and not undo.synced("StudioSync phone: move") and not undo.synced("StudioSync AI: drums"), "a web page's, the phone's, the AI's: yours")
assert(not undo.synced("Split items") and not undo.synced(nil) and not undo.synced(""), "REAPER's own, or none")
local live = io.open("StudioSync - Live sync.lua", "rb"); local ls = live:read("a"); live:close()
assert(not ls:find('redo:find("^StudioSync")', 1, true) and select(2, ls:gsub("require%(\"undo\"%)%.synced%(redo%)", "")) >= 2, "Live sync's REAPER-Undo watch goes by undo.synced")
-- the shortcut lines
local KB = table.concat({
  'SCR 4 0 RSaaa "Custom: StudioSync - Undo.lua" "J:\\x\\StudioSync - Undo.lua"',
  'SCR 4 32060 RS7d3c_aaa "Custom: StudioSync - Undo.lua" "J:\\x\\StudioSync - Undo.lua"',
  'SCR 4 0 RSbbb "Custom: StudioSync - Redo.lua" "J:\\x\\StudioSync - Redo.lua"',
  "KEY 13 80 101 118\t\t # someone's own",
}, "\n") .. "\n"
local W = { { what = "Undo", section = 0, mod = 9 }, { what = "Undo", section = 32060, mod = 9 }, { what = "Redo", section = 0, mod = 13 }, { what = "Redo", section = 32060, mod = 13 } }
local got = undo.kb_lines(KB, W)
assert(#got == 3, "three lines, as Redo isn't registered for the MIDI editor here: " .. #got)
assert(got[1] == "KEY 9 90 _RSaaa 0" and got[2] == "KEY 9 90 _RS7d3c_aaa 32060" and got[3] == "KEY 13 90 _RSbbb 0", table.concat(got, "; "))
assert(#undo.kb_lines(KB .. "KEY 9 90 40029 0\n", { W[1] }) == 0, "Ctrl+Z already mapped in that section: left alone")
assert(#undo.kb_lines(KB .. "KEY 9 90 40029 0\n", { W[2] }) == 1, "another section's doesn't count")
assert(#undo.kb_lines(KB .. "KEY 9 90 40029 32060\t\t # note\n", { W[2] }) == 0, "nor is a section mistaken at a comment")
do
  local kb = 'SCR 4 0 RSaa "Custom: BandSync - Undo.lua" "x/BandSync - Undo.lua"\nSCR 4 0 RSbb "Custom: BandSync - Panel.lua" "x"\nKEY 9 90 _RSaa 0 # Main\nKEY 1 65 _RSbb 0\nKEY 9 90 _RSmine 32060\n'
  local out = undo.strip_old(kb)
  assert(not out:find("_RSaa", 1, true) and out:find("_RSbb", 1, true) and out:find("_RSmine", 1, true), "only the old undo scripts' keys go")
end
print("ok")
