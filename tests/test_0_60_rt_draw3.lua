-- Drawing over REAPER's arrange view without ReaImGui (rt-draw3, docs/rt/rt-draw3.md; decision D1): StudioSync - Draw.lua run against a
-- stand-in REAPER and stand-in js_ReaScriptAPI (every JS_ / LICE call recorded; any ImGui name is an error). Checks the stroke <-> screen
-- mapping under scroll and zoom, the shared layer both ways with the web Draw (a draw.js add read by the overlay; an overlay stroke read
-- by draw.js's topic), redrawing only on change, the LICE toolbar, the Eraser/Undo, Esc, the mouse held only while drawing, the composite
-- dropped when there's nothing to show, and that nothing reachable needs ReaImGui. (James, D1: "feels good to draw on REAPER")
package.path = "lib/?.lua;" .. package.path
local clock, ext = 1000, {}
local function read(p) local f = assert(io.open(p, "rb")); local t = f:read("a"); f:close(); return t end
local calls = {} -- every JS_ call: { name, args... }
local function rec(name, ret) return function(...) calls[#calls + 1] = { name, ... }; if type(ret) == "function" then return ret(...) end; return ret end end
local function count(name) local n = 0; for _, c in ipairs(calls) do if c[1] == name then n = n + 1 end end; return n end
local function last(name) for i = #calls, 1, -1 do if calls[i][1] == name then return calls[i] end end end

-- ---- the stand-in REAPER: an arrange view 1000 x 600 at screen (100, 50), 0-10 s across, three tracks (one StudioSync's own) ----------------
local VIEW = { a = 0, z = 10, w = 1000, h = 600 }
local tracks = {
  { oid = "T-JAMES-1", y = 0, h = 100, full = 100 },
  { oid = "", y = 100, h = 50, full = 50 },                -- (a Real time track: no oid)
  { oid = "T-BO-2", y = 150, h = 80, full = 120 },          -- (an envelope lane under it)
}
local mouse = { x = 0, y = 0, down = false, peek_t = 0, peek_x = 0, peek_y = 0 }
local esc = false
local bitmaps = 0
local deferred, exits = nil, nil
reaper = setmetatable({
  time_precise = function() return clock end,
  GetOS = function() return "Win64" end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetExePath = function() return "C:/REAPER" end,
  GetResourcePath = function() return "C:/res" end,
  RecursiveCreateDirectory = function() return 1 end,
  defer = function(f) deferred = f end,
  atexit = function(f) exits = f end,
  get_action_context = function() return false, "", 0, 0 end,
  GetMainHwnd = function() return "MAIN" end,
  EnumProjects = function() return "PROJ" end,
  GetSet_ArrangeView2 = function() return VIEW.a, VIEW.z end,
  CountTracks = function() return #tracks end,
  GetTrack = function(_, i) return tracks[i + 1] end,
  GetMediaTrackInfo_Value = function(tr, k)
    return ({ B_SHOWINTCP = 1, I_TCPH = tr.h, I_TCPY = tr.y, I_WNDH = tr.full })[k]
  end,
  GetMousePosition = function() return mouse.x + 100, mouse.y + 50 end,
  MB = function() return 6 end,
  GetUserInputs = function() return true, "louder here" end,
  JS_Window_FindChildByID = rec("JS_Window_FindChildByID", "ARRANGE"),
  JS_Window_GetClientSize = function() return true, VIEW.w, VIEW.h end,
  JS_Window_ScreenToClient = function(_, x, y) return x - 100, y - 50 end,
  JS_Window_InvalidateRect = rec("JS_Window_InvalidateRect", true),
  JS_Window_EnableMetal = function() return 0 end,
  JS_Composite = rec("JS_Composite", 1),
  JS_Composite_Unlink = rec("JS_Composite_Unlink"),
  JS_LICE_CreateBitmap = rec("JS_LICE_CreateBitmap", function() bitmaps = bitmaps + 1; return { bitmap = bitmaps } end),
  JS_LICE_DestroyBitmap = rec("JS_LICE_DestroyBitmap"),
  JS_LICE_Resize = rec("JS_LICE_Resize"),
  JS_LICE_Clear = rec("JS_LICE_Clear"),
  JS_LICE_Line = rec("JS_LICE_Line"),
  JS_LICE_FillTriangle = rec("JS_LICE_FillTriangle"),
  JS_LICE_FillCircle = rec("JS_LICE_FillCircle"),
  JS_LICE_FillRect = rec("JS_LICE_FillRect"),
  JS_LICE_ProcessRect = rec("JS_LICE_ProcessRect", true),
  JS_LICE_CreateFont = rec("JS_LICE_CreateFont", function() return {} end),
  JS_LICE_DestroyFont = rec("JS_LICE_DestroyFont"),
  JS_LICE_SetFontFromGDI = rec("JS_LICE_SetFontFromGDI"),
  JS_LICE_SetFontColor = rec("JS_LICE_SetFontColor"),
  JS_LICE_DrawText = rec("JS_LICE_DrawText", 1),
  JS_GDI_CreateFont = rec("JS_GDI_CreateFont", function() return {} end),
  JS_GDI_DeleteObject = rec("JS_GDI_DeleteObject"),
  JS_WindowMessage_Intercept = rec("JS_WindowMessage_Intercept", 1),
  JS_WindowMessage_Release = rec("JS_WindowMessage_Release", 1),
  JS_WindowMessage_Peek = function() return true, false, mouse.peek_t, 0, 0, mouse.peek_x, mouse.peek_y end,
  JS_Mouse_GetState = function() return mouse.down and 1 or 0 end,
  JS_Mouse_LoadCursor = function(n) return n end,
  JS_Mouse_SetCursor = rec("JS_Mouse_SetCursor"),
  JS_VKeys_GetDown = function() return esc and (("\0"):rep(26) .. "\1" .. ("\0"):rep(228)) or ("\0"):rep(255) end,
}, { __index = function(_, k)
  k = tostring(k)
  assert(not k:find("ImGui"), "an ImGui call is reachable: reaper." .. k)
  if not k:find("^StudioSync_") then return function() return "" end end
end })
local band = require("band")
band.log = function() end
band.msg = function(t) error("a box: " .. t) end
local disk = {}
band.files = function(dir, e)
  local out = {}
  for path in pairs(disk) do
    local d, f = path:match("^(.*)/([^/]+)$")
    if d == dir and (not e or f:sub(-#e) == e) then out[#out + 1] = f end
  end
  table.sort(out)
  return out
end
band.read_json = function(path) local s = disk[path]; return s and band.json_decode(s) or nil end
band.write_json = function(path, t) disk[path] = band.json_encode(t) end
reaper.file_exists = function(path) return disk[path] ~= nil end
os.remove = function(path) local had = disk[path] ~= nil; disk[path] = nil; return had end
local CFG, B = { root = "R", user = "James" }, { song = "Song", room = "main" }
local DIR = "R/Song/rooms/main/drawings"
local studio_tab = true
band.settings = function() return CFG end
band.binding = function() return studio_tab and B or nil end
band.version_on_disk = function() return band.VERSION end
local wire = {}
package.loaded.fromfolder = { handoff = function() return false end }
package.loaded.presence = { peers = function() return {} end }
package.loaded.people = { colours = function(_, names) local o = {}; for _, n in ipairs(names) do o[n] = ({ James = 0xD9822B, Bo = 0x2A9CB0 })[n] end; return o end }
package.loaded.mirror = { track_oid = function(tr) return tr.oid end }
package.loaded.groups = { may_manage = function() return false end }
package.loaded.webhistory = { epoch = function() return 0 end }
package.loaded.direct = {
  plain = function(s) return type(s) == "string" and s ~= "" and not s:find("[/\\]") end,
  send_live = function(_, kind, d) wire[#wire + 1] = { kind = kind, d = d }; return true end,
  messages = function() return {} end,
  dispatch = function() end,
}
local webdraw = require("webdraw")

-- ---- nothing in the overlay needs ReaImGui ----------------------------------------------------------------------------------------------
local src = read("StudioSync - Draw.lua")
assert(not src:find("ImGui[%._]") and not src:find("band%.imgui") and not src:find("ImGui_GetBuiltinPath", 1, true), "Draw.lua calls no ImGui function")
assert(src:find("reaper.JS_Composite(arrange, 0, 0, L.w, L.h, ly.bm, 0, 0, L.w, L.h, false)", 1, true), "it composites a client-sized bitmap, unstretched")
local ls = read("StudioSync - Live sync.lua")
local gate = ls:match('if now %- drawings_at > 10 and ([^\n]+)')
gate = gate and gate:gsub("%-%-.*$", "")
assert(gate and gate:find("reaper.JS_Composite", 1, true) and not gate:find("ImGui", 1, true), "Live sync shows others' drawings without ReaImGui: " .. tostring(gate))
assert(read("lib/band.lua"):match("function band.start_draw.-\nend"):find("StudioSync - Draw.lua", 1, true), "band.start_draw still runs it")

-- ---- load it (the defer loop is ours to step) ---------------------------------------------------------------------------------------------
SS_DRAW_EXPOSE = {}
local chunk = assert(loadfile("./StudioSync - Draw.lua"))
chunk()
local X = SS_DRAW_EXPOSE
assert(type(deferred) == "function" and X.to_song and X.to_screen, "it started its loop")
local function step(n) for _ = 1, n or 1 do local f = deferred; deferred = nil; assert(f, "the loop stopped"); f() end end
local function state() return band.json_decode(ext[band.SECTION .. "/draw state"] or "{}") end
local function near(a, z, eps) return math.abs(a - z) <= (eps or 1e-6) end

-- ---- the mapping: client pixels <-> { time, track oid, place down the track } under scroll and zoom ----------------------------------------
local L = X.layout("PROJ")
local p = X.to_song(L, 250, 50)
assert(p and near(p[1], 2.5) and p[2] == "T-JAMES-1" and near(p[3], 0.5), "x 250 is 2.5 s, halfway down the first track")
local x, y = X.to_screen(L, p)
assert(near(x, 250) and near(y, 50), "and back")
local q, why = X.to_song(L, 400, 120)
assert(q == nil and why == "local", "StudioSync's own track: nothing to share")
local e = X.to_song(L, 400, 260) -- (the envelope lane under T-BO-2: kept at the track's foot)
assert(e and e[2] == "T-BO-2" and e[3] == 1, "an envelope lane is its track's foot")
assert(X.to_song(L, -1, 50) == nil and X.to_song(L, 500, 601) == nil and X.to_song(L, 500, 590) == nil, "outside, or under the last track: nothing")
local pin = { 2.5, "T-BO-2", 0.25 } -- (2.5 s, a quarter down Bo's track)
local function at(view_a, view_z, bo_y) VIEW.a, VIEW.z = view_a, view_z; tracks[3].y = bo_y or 150; return X.to_screen(X.layout("PROJ"), pin) end
x, y = at(0, 10); assert(near(x, 250) and near(y, 170), "unzoomed")
x, y = at(0, 5); assert(near(x, 500) and near(y, 170), "zoomed in 2x: twice as far across")
x, y = at(2, 7); assert(near(x, 100) and near(y, 170), "scrolled 2 s on: moved left")
x, y = at(-10, 30); assert(near(x, 312.5), "zoomed out 4x")
x, y = at(0, 10, 90); assert(near(y, 110), "the tracks scrolled up 60 px: up with them")
tracks[3].h = 160; x, y = at(0, 10); assert(near(y, 190), "the track made taller: a quarter of its new height"); tracks[3].h = 80
for _, v in ipairs({ { 0, 10 }, { 3.3, 4.1 }, { -2, 50 }, { 100, 100.5 } }) do -- (any view: a pixel there and back is the same pixel)
  VIEW.a, VIEW.z = v[1], v[2]
  local LL = X.layout("PROJ")
  for _, px in ipairs({ { 0, 0 }, { 999, 99 }, { 333, 151 }, { 640, 229 } }) do
    local s = X.to_song(LL, px[1], px[2])
    local bx, by = X.to_screen(LL, s)
    assert(near(bx, px[1], 1e-6) and near(by, px[2], 1e-6), "round trip at " .. table.concat(px, ",") .. " in " .. table.concat(v, "-"))
  end
end
VIEW.a, VIEW.z = 0, 10
assert(X.argb(0xFFF04DFF) == 0xFFFFF04D and X.argb(0x4CC2FFFF, 0x55) == 0x55194055, "the layer's 0xRRGGBBAA -> LICE's 0xAARRGGBB, pre-multiplied (the blit wants it)")

-- ---- a web drawing (draw.js's add, through webdraw as Live sync takes it) shows in the overlay's bitmap, where the web put it ---------------
step()
assert(count("JS_Composite") == 0 and count("JS_LICE_CreateBitmap") == 0, "an empty room: no bitmap on REAPER's paints")
local empty = state()
assert(empty.w == 1000 and empty.h == 600 and empty.arrange == true and empty.linked == false and empty.rc == 0 and empty.n == 0,
  "and its state says so: the arrange view found and its size, nothing linked (not a 0 x 0 view): " .. band.json_encode(empty))
assert(count("JS_WindowMessage_Intercept") == 0, "not drawing: REAPER keeps its mouse")
webdraw.action(nil, CFG, B, { topic = "draw", add = { kind = "arrow", view = nil, pts = { { 2, "T-JAMES-1", 0.25 }, { 4, "T-BO-2", 0.5 } }, size = 4, color = "#fff04d" } })
local web_id
for path in pairs(disk) do web_id = path:match("^" .. DIR:gsub("%p", "%%%0") .. "/(.+)%.json$") or web_id end
assert(web_id, "the web's arrow is a file in the room")
clock = clock + 1.1 -- (the overlay reads the folder once a second)
step()
local st = state()
assert(st.n == 1 and st.shown[1].id == web_id and st.shown[1].x == 200 and st.shown[1].y == 25 and st.shown[1].k == "arrow", "the overlay shows the web's arrow at 2 s, a quarter down: " .. band.json_encode(st))
local comp = last("JS_Composite")
assert(comp and comp[2] == "ARRANGE" and comp[3] == 0 and comp[4] == 0 and comp[5] == 1000 and comp[6] == 600 and comp[8] == 0 and comp[10] == 1000 and comp[11] == 600 and comp[12] == false,
  "composited over the arrange view, client-sized")
assert(st.linked and st.rc == 1 and st.w == 1000 and st.h == 600 and st.metal == 0, "linked")
local head
for _, c in ipairs(calls) do if c[1] == "JS_LICE_FillTriangle" and c[3] == 400 and c[4] == 190 then head = c end end
assert(head and head[9] == 0xFFFFF04D, "its head in the web's yellow at 4 s, halfway down Bo's track")
assert(count("JS_Window_InvalidateRect") == 1 and count("JS_LICE_CreateBitmap") == 1, "the view repainted once, one bitmap (no stroke being drawn)")

-- ---- redrawn only when something changed --------------------------------------------------------------------------------------------------
local clears = count("JS_LICE_Clear")
step(5); clock = clock + 1.1; step(3) -- (idle, and the folder read again with nothing new)
assert(count("JS_LICE_Clear") == clears and count("JS_Window_InvalidateRect") == 1, "idle passes don't redraw")
VIEW.z = 5; step(); assert(count("JS_LICE_Clear") == clears + 1, "a zoom redraws")
st = state(); assert(st.shown[1].x == 400, "and the arrow's start moved with it")
tracks[1].h = 120; step(); assert(count("JS_LICE_Clear") == clears + 2, "a taller track redraws"); tracks[1].h = 100
VIEW.w = 800; step()
assert(count("JS_Composite_Unlink") >= 1 and last("JS_LICE_Resize")[3] == 800 and last("JS_Composite")[5] == 800, "a resized view: unlinked, resized, linked again (never resized while linked)")
VIEW.w, VIEW.z = 1000, 10; step()
st = state()
assert(st.cost and st.cost.passes >= 1 and st.cost.max_ms >= 0, "the pass's cost is published")
-- a slow redraw (a crowded room) holds the next one back by twice its cost, so a zoom can't take the whole thread
local real_clear = reaper.JS_LICE_Clear
reaper.JS_LICE_Clear = function(...) clock = clock + 0.1; return real_clear(...) end
VIEW.z = 9; step()
reaper.JS_LICE_Clear = real_clear
clears = count("JS_LICE_Clear")
VIEW.z = 8; step(); clock = clock + 0.05; step()
assert(count("JS_LICE_Clear") == clears, "the next redraw waits")
clock = clock + 0.2; step()
assert(count("JS_LICE_Clear") == clears + 1 and state().shown[1].x == 250, "then catches up with the view")
VIEW.z = 10; clock = clock + 0.5; step()

-- ---- drawing on the overlay: the mouse held, a Line dragged; draw.js's topic reads it where it was drawn -------------------------------------
ext[band.SECTION .. "/draw on"] = "1"
ext[band.SECTION .. "/draw tool"] = "line"
step()
assert(count("JS_WindowMessage_Intercept") == 4, "drawing: REAPER's button and move messages held back")
assert(state().drawing, "drawing")
local bar = nil
do local LL = X.layout("PROJ"); bar = X.bar_layout(LL, { tool = "line", size = 4, bar = "bottom", mine = 0xD9822BFF, own = 0xD9822BFF, hint = "x" }) end
assert(bar.rect[2] > 500, "the bar at the foot of the tracks")
local before = {}
for path in pairs(disk) do before[path] = true end
local function base_clears() local n = 0; for _, c in ipairs(calls) do if c[1] == "JS_LICE_Clear" and c[2].bitmap == 1 then n = n + 1 end end; return n end
local bc = base_clears()
mouse.x, mouse.y, mouse.down = 100, 50, true; step()
mouse.x, mouse.y = 200, 70; step()
mouse.x, mouse.y = 300, 190; step()
assert(base_clears() == bc and state().top, "dragging redraws only the stroke's own bitmap, not everyone's drawings")
mouse.down = false; step()
step(); assert(not state().top, "the stroke's bitmap goes when it's done")
local line_path
for path in pairs(disk) do if not before[path] then line_path = path end end
assert(line_path, "the Line was kept")
local f = band.json_decode(disk[line_path])
assert(f.kind == "line" and #f.points == 2 and f.user == "James" and f.color == 0xD9822BFF and f.size == 4, "in the layer's form, my colour: " .. disk[line_path])
assert(near(f.points[1][1], 1) and f.points[1][2] == "T-JAMES-1" and near(f.points[1][3], 0.5) and near(f.points[2][1], 3) and f.points[2][2] == "T-BO-2" and near(f.points[2][3], 0.5),
  "from 1 s halfway down Drums to 3 s halfway down Bo's track")
assert(webdraw.valid(f), "the web's own check takes it")
assert(#wire >= 2 and wire[#wire].kind == "draw" and wire[#wire].d.v.kind == "line", "and over the direct link at once")
-- what draw.js reads (the "draw" topic) and how it decodes it (anchors(): o[p[i + 1]])
local m = webdraw.model("Song/main", webdraw.read(CFG, B), {}, {}, "James", false)
local item
for _, d in ipairs(m.list) do if d.k == "line" then item = d end end
assert(item and item.u == "James" and item.c == "#d9822b", "the topic has it")
local anchors = {}
for i = 1, #item.p, 3 do anchors[#anchors + 1] = { t = item.p[i], k = item.o[item.p[i + 1] + 1], d = item.p[i + 2] } end
assert(#anchors == 2 and anchors[1].t == 1 and anchors[1].k == "T-JAMES-1" and anchors[1].d == 0.5 and anchors[2].t == 3 and anchors[2].k == "T-BO-2" and anchors[2].d == 0.5,
  "draw.js's anchors: the same times, tracks and places")
-- and a page re-sending those anchors (draw.js's send) cleans to the same drawing
local again = webdraw.clean({ kind = "line", pts = { { anchors[1].t, anchors[1].k, anchors[1].d }, { anchors[2].t, anchors[2].k, anchors[2].d } }, size = 4 })
assert(again and band.json_encode(again.points) == band.json_encode(f.points), "the round trip is exact")

-- ---- a quick click (down and up between passes) on a toolbar button: the held-back message says where ---------------------------------------
local box = nil
for _, k in ipairs(bar.buttons) do if k.id == "tool:box" then box = k end end
mouse.peek_t, mouse.peek_x, mouse.peek_y = clock + 0.01, box.x + 3, box.y + 3
local n_files = 0; for _ in pairs(disk) do n_files = n_files + 1 end
step()
assert(ext[band.SECTION .. "/draw tool"] == "box", "the Box button took the click")
local n2 = 0; for _ in pairs(disk) do n2 = n2 + 1 end
assert(n2 == n_files, "and drew nothing")
step(); assert(ext[band.SECTION .. "/draw tool"] == "box", "one press, one click")

-- ---- the Eraser takes my own, not Bo's; Undo my newest; Text; Clear mine ----------------------------------------------------------------------
band.write_json(DIR .. "/Bo-20261129-100000-1.json", { user = "Bo", time = "2026-11-29T10:00:00Z", kind = "line", points = { { 5, "T-JAMES-1", 0.2 }, { 7, "T-JAMES-1", 0.2 } } })
webdraw.forget(); clock = clock + 1.1; step()
assert(state().n == 3, "Bo's line shows too")
ext[band.SECTION .. "/draw tool"] = "erase"
local function click(cx, cy) mouse.x, mouse.y, mouse.down = cx, cy, true; step(); mouse.down = false; step() end
click(600, 20) -- (on Bo's line: 6 s, a fifth down Drums)
assert(disk[DIR .. "/Bo-20261129-100000-1.json"], "the Eraser leaves Bo's")
click(200, 120) -- (on my Line, halfway along it)
assert(not disk[line_path], "and takes my Line")
ext[band.SECTION .. "/draw tool"] = "text"
click(700, 40)
local text_f
for path, s in pairs(disk) do local j = band.json_decode(s); if j.kind == "text" then text_f = j end end
assert(text_f and text_f.text == "louder here" and near(text_f.points[1][1], 7) and text_f.points[1][2] == "T-JAMES-1", "Text: GetUserInputs' words, where I clicked")
assert(count("JS_LICE_DrawText") >= 1, "drawn with a LICE font")
local undo
local LL = X.layout("PROJ")
bar = X.bar_layout(LL, { tool = "text", size = 4, bar = "bottom", mine = 0xD9822BFF, own = 0xD9822BFF, hint = "x" })
for _, k in ipairs(bar.buttons) do if k.id == "undo" then undo = k end end
click(undo.x + 2, undo.y + 2)
text_f = nil
for _, s in pairs(disk) do if band.json_decode(s).kind == "text" then text_f = true end end
assert(not text_f, "Undo took my newest (the text)")

-- ---- inject: a stroke in client pixels, as the live set gives one ---------------------------------------------------------------------------
ext[band.SECTION .. "/draw inject"] = band.json_encode({ kind = "pen", pts = { { 100, 10 }, { 200, 20 }, { 300, 30 } } })
step()
st = state()
assert(st.injected and st.injected.id and disk[DIR .. "/" .. st.injected.id .. ".json"], "an injected stroke is kept: " .. band.json_encode(st.injected or {}))
local pj = band.json_decode(disk[DIR .. "/" .. st.injected.id .. ".json"])
assert(pj.kind == "pen" and #pj.points == 3 and near(pj.points[3][1], 3) and near(pj.points[3][3], 0.3), "mapped as the mouse's are")
ext[band.SECTION .. "/draw inject"] = band.json_encode({ kind = "pen", pts = { { 100, 120 }, { 200, 120 } } })
step()
assert(state().injected.err, "one on StudioSync's own track is refused")

-- ---- Esc stops drawing and gives the mouse back; Done too -------------------------------------------------------------------------------------
esc = true; step(); esc = false
assert(ext[band.SECTION .. "/draw on"] == nil, "Esc stopped drawing")
step()
assert(count("JS_WindowMessage_Release") >= 1, "the mouse given back")
assert(not state().drawing, "not drawing")

-- ---- another tab, then a room with nothing: no bitmap on REAPER's paints ------------------------------------------------------------------
local unl = count("JS_Composite_Unlink")
studio_tab = false; step()
assert(count("JS_Composite_Unlink") == unl + 1 and not state().linked, "not a studio tab: unlinked")
studio_tab = true; step()
assert(state().linked, "back: linked again")
for path in pairs(disk) do disk[path] = nil end
webdraw.forget(); clock = clock + 1.1; step()
assert(not state().linked and state().n == 0, "nothing to show: unlinked")

-- ---- Hide closes it; atexit lets go of everything ------------------------------------------------------------------------------------------
ext[band.SECTION .. "/draw quit"] = "1"
step()
assert(deferred == nil, "Hide drawings: the loop ends")
exits()
assert(count("JS_LICE_DestroyBitmap") == 2 and count("JS_LICE_DestroyFont") >= 1 and count("JS_GDI_DeleteObject") >= 1, "the bitmap and fonts freed")
assert(ext[band.SECTION .. "/draw alive"] == nil, "its beat cleared")
print("ok")
