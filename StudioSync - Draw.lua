-- @description StudioSync: draw on the arrange view, for everyone (and see what the band drew)
-- Shows every bandmate's drawings over the arrange view (clicks go straight through to REAPER). The Draw button in
-- Chat turns drawing on, with a toolbar: Pen, Highlighter, Line, Arrow, Box, Circle, Text and Eraser, a colour, a size,
-- Undo (your last one) and Clear mine; Done or Esc stops. A drawing sits on song time and on a track, so it stays on the
-- right bar and track however anyone scrolls or zooms. Each is a file in rooms/<room>/drawings/ (synced like chat):
-- { user, time, points, kind, color, size, text }, a file without a kind being a pen stroke (as before 0.35.3). Run it again to close.
-- The web UI draws on the same layer (lib/webdraw.lua, rt-draw): its drawings show here, these show there, and both go over the direct link
-- at once (the file stays the record). Its Mixer drawings (view = "mixer") aren't on the arrange view, so they don't show here.
-- rt-draw3 (decision D1, docs/rt/rt-draw3.md): ReaImGui is not used: the drawings and the toolbar are drawn into one LICE bitmap that
-- js_ReaScriptAPI composites over REAPER's own arrange view (JS_Composite: blitted each time REAPER paints it), redrawn only when a
-- drawing, the view (scroll, zoom, track heights, size) or the bar changes. While drawing, the arrange view's button and move
-- messages are held back and read here; the mouse wheel still reaches REAPER. "draw state" (ExtState) says what it shows, for checks.
local dir = debug.getinfo(1, "S").source:match("^@?(.*)[/\\]")
package.path = dir .. "/lib/?.lua;" .. package.path
local band = require("band")
if require("fromfolder").handoff(debug.getinfo(1, "S").source) then return end -- (an old copy's button or key: the copy this computer runs from now. 0.59.24)
if not (reaper.JS_Composite and reaper.JS_LICE_CreateBitmap and reaper.JS_Window_FindChildByID) then
  return band.msg("Drawing needs js_ReaScriptAPI (ReaPack: it's in StudioSync's installer).")
end
local cfg = band.settings()
if not cfg then return end
local sync, mirror, webdraw = require("sync"), require("mirror"), require("webdraw")
if reaper.set_action_options then reaper.set_action_options(1) end
local _, _, section, cmd = reaper.get_action_context()
if cmd > 0 then reaper.SetToggleCommandState(section, cmd, 1); reaper.RefreshToolbar2(section, cmd) end
local main = reaper.GetMainHwnd()
local arrange = reaper.JS_Window_FindChildByID(main, 1000) -- (REAPER's arrange view, "trackview")

-- While drawing, the arrange view's own mouse messages are held back (REAPER would select, drag or marquee under
-- the pen); the button is read from the OS, a press quicker than a pass from the held-back message. Given back when drawing stops or this closes.
local MOUSE = "WM_LBUTTONDOWN,WM_LBUTTONUP,WM_LBUTTONDBLCLK,WM_MOUSEMOVE"
local held, click_t = false, 0
local function peek_down()
  if not reaper.JS_WindowMessage_Peek then return false end
  local ok, _, t, _, _, x, y = reaper.JS_WindowMessage_Peek(arrange, "WM_LBUTTONDOWN")
  return ok, t or 0, x, y
end
local function hold_mouse(on)
  if on and not held then
    for m in MOUSE:gmatch("[^,]+") do reaper.JS_WindowMessage_Intercept(arrange, m, false) end
    click_t = select(2, peek_down()) or 0
  elseif held and not on then
    reaper.JS_WindowMessage_Release(arrange, MOUSE)
  end
  held = on
end

-- Two bitmaps over the arrange view, both client-sized (no stretching, so a small repaint blits only its part), each linked only while it has
-- something to show: `base`, the room's drawings and the toolbar (redrawn when they or the view change), and `top`, the stroke being drawn
-- (redrawn as the mouse moves, without redrawing everyone's).
local layers = { base = { w = 0, h = 0, linked = false, rc = 0 }, top = { w = 0, h = 0, linked = false, rc = 0 } }
local bm -- the bitmap being drawn into
local fonts = {}
local function unlink(ly)
  if ly.bm and ly.linked then reaper.JS_Composite_Unlink(arrange, ly.bm, true) end
  ly.linked, ly.key = false, nil
end
local function begin(ly, L) -- ly's bitmap the view's size, cleared, drawn into next
  if not ly.bm then ly.bm = reaper.JS_LICE_CreateBitmap(true, L.w, L.h) end
  if ly.w ~= L.w or ly.h ~= L.h then unlink(ly); reaper.JS_LICE_Resize(ly.bm, L.w, L.h); ly.w, ly.h = L.w, L.h end -- (never resized while linked)
  bm = ly.bm
  reaper.JS_LICE_Clear(bm, 0)
end
local function show(ly, L)
  if not ly.linked then ly.rc = reaper.JS_Composite(arrange, 0, 0, L.w, L.h, ly.bm, 0, 0, L.w, L.h, false); ly.linked = ly.rc == 1 end
  reaper.JS_Window_InvalidateRect(arrange, 0, 0, L.w, L.h, false)
end
local function font(px)
  if not fonts[px] then
    local gdi = reaper.JS_GDI_CreateFont(px, 600, 0, false, false, false, "Arial")
    local f = reaper.JS_LICE_CreateFont()
    reaper.JS_LICE_SetFontFromGDI(f, gdi, "")
    fonts[px] = { f = f, gdi = gdi }
  end
  return fonts[px].f
end
reaper.atexit(function()
  hold_mouse(false)
  for _, ly in pairs(layers) do unlink(ly); if ly.bm then reaper.JS_LICE_DestroyBitmap(ly.bm) end end
  for _, f in pairs(fonts) do reaper.JS_LICE_DestroyFont(f.f); reaper.JS_GDI_DeleteObject(f.gdi) end
  if cmd > 0 then reaper.SetToggleCommandState(section, cmd, 0); reaper.RefreshToolbar2(section, cmd) end
  reaper.DeleteExtState(band.SECTION, "draw on", false)
  reaper.DeleteExtState(band.SECTION, "draw alive", false)
end)

local PALETTE = { 0xFF5A5AFF, 0x4CC2FFFF, 0x7BE07BFF, 0xFFC24CFF, 0xC88BFFFF, 0xFF8BD0FF }
-- the toolbar (James, 2026-11-01: "drawing on the project like it's microsoft paint"): this machine's choices, kept
local TOOLS = { { "pen", "Pen" }, { "marker", "Highlighter" }, { "line", "Line" }, { "arrow", "Arrow" }, { "box", "Box" },
  { "circle", "Circle" }, { "text", "Text" }, { "erase", "Eraser" } } -- (Circle: the web UI's too, the ellipse in the box dragged. rt-draw)
local SIZES = { { 2, "S" }, { 4, "M" }, { 8, "L" } }
local SWATCHES = { 0xFFFFFFFF, 0x202020FF, 0xFFF04DFF, 0xB8FF3DFF, 0x3DFFF2FF, 0xFF3DD8FF } -- (none anyone's own: PALETTE)
local function pick(key, default) local v = reaper.GetExtState(band.SECTION, "draw " .. key); return v ~= "" and v or default end
local function keep(key, v) reaper.SetExtState(band.SECTION, "draw " .. key, tostring(v), true) end

local cache, cache_at, list_key, n_made = {}, -math.huge, "", 0
local stroke -- the one being drawn: { points = { {time, track oid, y fraction} } }
local function drawings_dir(b) return sync.room_dir(cfg, b.song, b.room) .. "/drawings" end
local cache_dir
local function load(b) -- every stroke in the room, re-read once a second, and at once in another room (a tab switch showed the last one's)
  local d = drawings_dir(b)
  if d == cache_dir and reaper.time_precise() - cache_at < 1 then return cache end
  cache_at, cache, cache_dir = reaper.time_precise(), {}, d
  -- (lib/webdraw.lua reads the folder, checks each file as this did (each point a { time, track, height } of numbers and a name: one bad file
  -- stopped the drawings for everyone. Review, 0.58.98), and adds what came over the direct link before its file. rt-draw)
  webdraw.take_live(cfg, b)
  local ids = {}
  for _, s in ipairs(webdraw.read(cfg, b)) do if not s.view then cache[#cache + 1] = s; ids[#ids + 1] = s.id end end
  list_key = d .. "|" .. table.concat(ids, ",") -- (what's drawn changed: redraw; the same list read again: not)
  return cache
end
-- One colour each: everyone's own (lib/people.lua: picked in Setup > Options, else a default nobody else has), the
-- same on every machine. (A colour from a hash of the name gave James and Laptop the same one: laptop, 2026-10-31.)
local col_cache, col_at, col_key = nil, -math.huge, nil
local function colours(b)
  -- (kept 2 s and while the room's list is the same: presence and people read files, and the bar asks every pass)
  if col_cache and col_key == list_key and reaper.time_precise() - col_at < 2 then return col_cache end
  local names, out = { cfg.user }, {}
  for _, s in ipairs(load(b)) do if type(s.user) == "string" then names[#names + 1] = s.user end end
  for _, st in ipairs(require("presence").peers(cfg, b.song, b.room)) do names[#names + 1] = st.user end
  for n, rgb in pairs(require("people").colours(cfg.root, names)) do out[n] = (rgb << 8) | 0xFF end
  col_cache, col_at, col_key = out, reaper.time_precise(), list_key
  return out
end

-- client pixels of the arrange view (top-down on every system) <-> song: time across it, track and height within it down it. A track's
-- rows reach down over its envelope lanes (a drawing there sits on the track's lower edge); StudioSync's own tracks (Real time, live
-- views) are there with no oid: each machine has its own, so nothing drawn on them could be shared.
local function layout(proj)
  local _, w, h = reaper.JS_Window_GetClientSize(arrange)
  local a, z = reaper.GetSet_ArrangeView2(proj, false, 0, 0, 0, 0)
  local rows, key = {}, { w, h, a, z }
  for i = 0, reaper.CountTracks(proj) - 1 do
    local tr = reaper.GetTrack(proj, i)
    if reaper.GetMediaTrackInfo_Value(tr, "B_SHOWINTCP") ~= 0 then
      local oid, th = mirror.track_oid(tr), reaper.GetMediaTrackInfo_Value(tr, "I_TCPH")
      local row = { oid = oid ~= "" and oid or false, y = reaper.GetMediaTrackInfo_Value(tr, "I_TCPY"), h = th,
        full = math.max(th, reaper.GetMediaTrackInfo_Value(tr, "I_WNDH")) }
      rows[#rows + 1] = row
      key[#key + 1] = string.format("%s:%d:%d:%d", row.oid or "-", row.y, row.h, row.full)
    end
  end
  return { w = w or 0, h = h or 0, a = a, z = z, rows = rows, key = table.concat(key, " ") }
end
local function inside(L, x, y) return x >= 0 and x <= L.w and y >= 0 and y <= L.h end
-- -> { time, track oid, height fraction }, or nil + "local" over one of StudioSync's own tracks
local function to_song(L, x, y)
  if not inside(L, x, y) or L.z <= L.a or L.w <= 0 then return nil end
  local time = L.a + x / L.w * (L.z - L.a)
  for _, row in ipairs(L.rows) do
    if y >= row.y and y < row.y + row.full then
      if not row.oid then return nil, "local" end
      return { time, row.oid, math.min(1, (y - row.y) / math.max(1, row.h)) }
    end
  end
end
local function to_screen(L, p)
  if L.z <= L.a then return nil end
  for _, row in ipairs(L.rows) do
    if row.oid == p[2] then return (p[1] - L.a) / (L.z - L.a) * L.w, row.y + p[3] * row.h end
  end
end
-- how far (pixels) a point is from a segment
local function seg_dist(cx, cy, a, z)
  local vx, vy = z[1] - a[1], z[2] - a[2]
  local n = vx * vx + vy * vy
  local t = n > 0 and math.max(0, math.min(1, ((cx - a[1]) * vx + (cy - a[2]) * vy) / n)) or 0
  local ex, ey = a[1] + t * vx - cx, a[2] + t * vy - cy
  return math.sqrt(ex * ex + ey * ey)
end
local TEXT_SIZE = { [2] = 14, [4] = 20, [8] = 30 }
local function text_w(words, px) return math.floor(#words * px * 0.55 + 0.5) end -- shortcut: Arial's average width, LICE can't measure a GDI font

-- ---- drawing into the bitmap (LICE colours are 0xAARRGGBB; the layer's 0xRRGGBBAA) ----------------------------------------------------
-- (pre-multiplied by its alpha, as the blit wants: js_ReaScriptAPI's JS_Composite notes. Every shape is drawn in COPY mode, so the bitmap stays so)
local function argb(c, alpha)
  local a = alpha or (c & 0xFF)
  local function ch(sh) return ((c >> sh) & 0xFF) * a // 255 end
  return (a << 24) | (ch(24) << 16) | (ch(16) << 8) | ch(8)
end
local F = math.floor
local function dot(x, y, r, col) reaper.JS_LICE_FillCircle(bm, x, y, r, col, 1, "COPY", false) end
-- A line `w` wide: two triangles and round ends. (COPY: a see-through highlighter crossing itself stays one strength, no darker seams.)
local function thick(x1, y1, x2, y2, w, col)
  if w <= 1.5 then return reaper.JS_LICE_Line(bm, x1, y1, x2, y2, col, 1, "COPY", false) end
  local dx, dy = x2 - x1, y2 - y1
  local len = math.sqrt(dx * dx + dy * dy)
  if len >= 0.5 then
    local nx, ny = -dy / len * w / 2, dx / len * w / 2
    reaper.JS_LICE_FillTriangle(bm, F(x1 + nx), F(y1 + ny), F(x2 + nx), F(y2 + ny), F(x2 - nx), F(y2 - ny), col, 1, "COPY")
    reaper.JS_LICE_FillTriangle(bm, F(x1 + nx), F(y1 + ny), F(x2 - nx), F(y2 - ny), F(x1 - nx), F(y1 - ny), col, 1, "COPY")
  end
  dot(x2, y2, w / 2, col)
end
local function label(x, y, words, px, col, back)
  if back then reaper.JS_LICE_FillRect(bm, x - 3, y - 1, text_w(words, px) + 6, F(px * 1.25) + 2, back, 1, "COPY") end
  local f = font(px)
  reaper.JS_LICE_SetFontColor(f, col)
  reaper.JS_LICE_DrawText(bm, f, words, #words, x, y, x + text_w(words, px) + px, y + F(px * 1.4))
end
-- one drawing, in its own colour (or its maker's), size and kind; returns where it is on screen, for the eraser:
-- { segs = { {a, z}... }, rect = { x0, y0, x1, y1 } }
local function draw(L, s, col)
  local c = math.tointeger(tonumber(s.color)) or col[s.user] or PALETTE[1]
  local w = tonumber(s.size) or 3
  local kind = s.kind or "pen"
  local lc = argb(c, 0xFF)
  local pts, segs = {}, {}
  for _, p in ipairs(s.points) do local x, y = to_screen(L, p); pts[#pts + 1] = x and { x, y } or false end
  local a, z = pts[1], pts[#pts]
  if kind == "text" then
    if not a then return { segs = segs } end
    local fs, words = TEXT_SIZE[w] or 18, tostring(s.text or "")
    -- (a dark backing: LICE text on a see-through bitmap has no alpha of its own, and it reads over any item)
    label(F(a[1]), F(a[2]), words, fs, lc, 0x99000000)
    return { segs = segs, rect = { a[1], a[2], a[1] + text_w(words, fs), a[2] + fs * 1.25 } } -- (anywhere on the words erases them)
  elseif kind == "box" then
    if a and z then
      local l, t, r, bt = math.min(a[1], z[1]), math.min(a[2], z[2]), math.max(a[1], z[1]), math.max(a[2], z[2])
      segs = { { { l, t }, { r, t } }, { { r, t }, { r, bt } }, { { r, bt }, { l, bt } }, { { l, bt }, { l, t } } } -- (its four edges)
    end
  elseif kind == "circle" then -- (the ellipse inside the box dragged, as the web UI draws it: rt-draw)
    if a and z then
      local cx, cy, rx, ry = (a[1] + z[1]) / 2, (a[2] + z[2]) / 2, math.abs(z[1] - a[1]) / 2, math.abs(z[2] - a[2]) / 2
      local N, prev = 32, nil
      for i = 0, N do
        local ang = i / N * 2 * math.pi
        local q = { cx + rx * math.cos(ang), cy + ry * math.sin(ang) }
        if prev then segs[#segs + 1] = { prev, q } end
        prev = q
      end
    end
  elseif kind == "line" or kind == "arrow" then
    if a and z then
      segs = { { a, z } }
      local dx, dy = z[1] - a[1], z[2] - a[2]
      local len = math.sqrt(dx * dx + dy * dy)
      if kind == "arrow" and len > 1 then -- (a filled head at the end, sized to the line)
        local ux, uy, head = dx / len, dy / len, 10 + w * 2
        reaper.JS_LICE_FillTriangle(bm, F(z[1]), F(z[2]), F(z[1] - head * ux - head * 0.5 * uy), F(z[2] - head * uy + head * 0.5 * ux),
          F(z[1] - head * ux + head * 0.5 * uy), F(z[2] - head * uy - head * 0.5 * ux), lc, 1, "COPY")
      end
    end
  else
    -- (a point under 2 px from the last one kept is skipped, its end kept: zoomed out, a long stroke costs what it covers on screen)
    local prev
    for i = 1, #pts do
      local q = pts[i]
      if not q then prev = nil
      elseif not prev then prev = q
      elseif i == #pts or not pts[i + 1] or (q[1] - prev[1]) ^ 2 + (q[2] - prev[2]) ^ 2 >= 4 then segs[#segs + 1] = { prev, q }; prev = q end
    end
  end
  local lw, cc = w, lc
  if kind == "marker" then lw, cc = w * 3, argb(c, 0x55) end -- (see-through and wide)
  if (kind == "pen" or kind == "marker") and segs[1] then dot(segs[1][1][1], segs[1][1][2], lw / 2, cc) end
  local m = lw + 2
  for _, sg in ipairs(segs) do
    local a1, z1 = sg[1], sg[2]
    -- (both ends off the same side of the view: nothing of it shows. Zoomed in, most of a long stroke is off screen)
    if not ((a1[1] < -m and z1[1] < -m) or (a1[1] > L.w + m and z1[1] > L.w + m) or (a1[2] < -m and z1[2] < -m) or (a1[2] > L.h + m and z1[2] > L.h + m)) then
      thick(a1[1], a1[2], z1[1], z1[2], lw, cc)
    end
  end
  return { segs = segs }
end

-- ---- the toolbar: a strip on the same bitmap, at the foot of the arrange view (or its top); hit by the same rectangles it's drawn from ---
local BAR_PX, BTN_H, GAP = 13, 20, 3
local HINTS = { pen = "Drag to draw.", marker = "Drag to highlight.", line = "Drag from one end to the other.", arrow = "Drag from the tail to the point.",
  box = "Drag from corner to corner.", circle = "Drag across where it goes.", text = "Click where the words go.", erase = "Click one of your drawings to take it away." }
-- -> { buttons = { { id, text, x, y, w, h, on, swatch } }, rect = { x0, y0, x1, y1 }, hint = { x, y } }
local function bar_layout(L, st)
  local at_top = st.bar == "top"
  local rows_h = 2 * BTN_H + GAP
  local y0 = at_top and 8 or math.max(8, L.h - rows_h - 12)
  local out, x, y = {}, 12, y0
  local function add(id, text, on, w, swatch)
    w = w or (text_w(text, BAR_PX) + 12)
    out[#out + 1] = { id = id, text = text, x = x, y = y, w = w, h = BTN_H, on = on, swatch = swatch }
    x = x + w + GAP
  end
  for _, t in ipairs(TOOLS) do add("tool:" .. t[1], t[2], st.tool == t[1]) end
  x = x + 9
  for i, c in ipairs(SWATCHES) do add("swatch:" .. i, "", st.mine == c, 16, c) end
  add("mine", "Mine", st.mine == st.own)
  x = x + 9
  for _, z in ipairs(SIZES) do add("size:" .. z[1], z[2], st.size == z[1]) end
  local right = x
  x, y = 12, y0 + BTN_H + GAP
  add("done", "Done")
  add("undo", "Undo")
  x = x + 21
  add("clear", "Clear mine")
  add("hide", "Hide")
  x = x + 9
  add("bar", at_top and "Bottom" or "Top")
  local hint = { x + 9, y + 3 }
  right = math.max(right, hint[1] + text_w(st.hint, BAR_PX))
  return { buttons = out, rect = { 6, y0 - 6, right + 8, y0 + rows_h + 6 }, hint = hint }
end
local function draw_bar(B, st)
  local r = B.rect
  reaper.JS_LICE_FillRect(bm, r[1], r[2], r[3] - r[1], r[4] - r[2], argb(0x202326FF, 0xE6), 1, "COPY")
  for _, k in ipairs(B.buttons) do
    if k.swatch then
      reaper.JS_LICE_FillRect(bm, k.x, k.y + 2, k.w, k.h - 4, 0xFF8A8F96, 1, "COPY")
      reaper.JS_LICE_FillRect(bm, k.x + 1, k.y + 3, k.w - 2, k.h - 6, argb(k.swatch, 0xFF), 1, "COPY")
      if k.on then reaper.JS_LICE_FillRect(bm, k.x, k.y + k.h - 1, k.w, 2, 0xFFFFFFFF, 1, "COPY") end
    else
      reaper.JS_LICE_FillRect(bm, k.x, k.y, k.w, k.h, k.on and 0xFF2F7DD1 or 0xFF3A3F46, 1, "COPY")
      label(k.x + 6, k.y + 3, k.text, BAR_PX, 0xFFFFFFFF)
    end
    if k.id == "mine" then reaper.JS_LICE_FillRect(bm, k.x + 2, k.y + k.h - 3, k.w - 4, 2, argb(st.own, 0xFF), 1, "COPY") end
  end
  label(B.hint[1], B.hint[2], st.hint, BAR_PX, 0xFFD0D4D9)
end
local function hit(B, x, y)
  if not B then return nil end
  for _, k in ipairs(B.buttons) do if x >= k.x and x < k.x + k.w and y >= k.y and y < k.y + k.h then return k.id end end
  local r = B.rect
  if x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] then return "" end -- (on the strip, between buttons: not drawing)
end

-- ---- the pass ----------------------------------------------------------------------------------------------------------------------------
local bar, shown, base_next = nil, {}, -math.huge -- the bar as last drawn; each drawing's place on screen (for the eraser); the next redraw's earliest
local was_down, key_t = false, reaper.time_precise()
local CURSORS = {}
local function cursor(n) CURSORS[n] = CURSORS[n] or reaper.JS_Mouse_LoadCursor(n); return CURSORS[n] end
local cost = { sum = 0, n = 0, max = 0, redraws = 0, at = reaper.time_precise() }
local state = { injected = nil }
local view = { w = 0, h = 0 } -- (the arrange view's client size at the last pass, for "draw state")
local metal = reaper.JS_Window_EnableMetal and reaper.JS_Window_EnableMetal(arrange) or 0 -- (macOS: Metal drawing; 0 elsewhere)
if metal > 0 then band.log("drawings over the tracks: REAPER on this Mac draws with Metal, where js_ReaScriptAPI's overlay may not show; the web view's Draw always does") end
local function publish(now, force)
  if not force and now - cost.at < 1 then return end
  local list = {}
  for s, at in pairs(shown) do
    if #list < 60 and at.first then list[#list + 1] = { id = s.id, x = F(at.first[1] + 0.5), y = F(at.first[2] + 0.5), k = s.kind or "pen" } end
  end
  table.sort(list, function(p, q) return tostring(p.id) < tostring(q.id) end)
  -- (w, h: the arrange view's, from the last pass; with nothing to show no bitmap exists, and its 0 x 0 read as "no arrange view": live
  -- draw3 on the laptop, 11-29. rc and linked are the bitmap's: 0 and false while the room has nothing to draw)
  local B = layers.base
  state.at, state.w, state.h, state.arrange, state.rc, state.metal, state.linked, state.top = now, view.w, view.h, arrange ~= nil, B.rc, metal, B.linked, layers.top.linked
  state.n, state.shown, state.drawing = #list, list, reaper.GetExtState(band.SECTION, "draw on") ~= ""
  state.cost = { avg_ms = cost.n > 0 and cost.sum / cost.n * 1000 or 0, max_ms = cost.max * 1000, passes = cost.n, redraws = cost.redraws }
  reaper.SetExtState(band.SECTION, "draw state", band.json_encode(state), false)
  if now - cost.at >= 1 then cost.sum, cost.n, cost.max, cost.redraws, cost.at = 0, 0, 0, 0, now end
end

local version_at = reaper.time_precise()
local function pass()
  -- an update: this one closes, and Live sync starts the new one (an old one kept running with the old bar: PC, 0.43.0)
  if reaper.time_precise() - version_at > 5 then
    version_at = reaper.time_precise()
    local disk = band.version_on_disk and band.version_on_disk(dir) or (band.read(dir .. "/lib/band.lua") or ""):match('VERSION = "([^"]+)"') -- (an older band.lua beside this file: Round 2 review, 0.59.46)
    -- (only for a version it may switch to, all of it arrived: Live sync then started it again from a part-arrived copy. Round 1 review, 0.59.45)
    if disk and disk ~= band.VERSION and reaper.GetExtState(band.SECTION, "draw on") == "" and band.update_ok(dir, disk) then return false end
  end
  if reaper.GetExtState(band.SECTION, "draw quit") ~= "" then reaper.DeleteExtState(band.SECTION, "draw quit", false); return false end -- (Hide drawings)
  local proj = reaper.EnumProjects(-1)
  local b = band.binding(proj)
  -- (not a StudioSync tab: nothing to show; keeps running for when one is. The arrange view's clicks given back: drawing on, a switch to
  -- another tab left them held, and clicking there did nothing. Review, 0.58.98)
  if not b then local was = layers.base.linked; hold_mouse(false); unlink(layers.base); unlink(layers.top); shown = {}; return true, was end
  reaper.SetExtState(band.SECTION, "draw alive", tostring(reaper.time_precise()), false) -- (the Chat page's Show or Hide)
  local drawing = reaper.GetExtState(band.SECTION, "draw on") ~= ""
  hold_mouse(drawing)
  local L = layout(proj)
  view.w, view.h = L.w, L.h
  local list = load(b)
  local tool, size = pick("tool", "pen"), tonumber(pick("size", "4")) or 4
  local own_colour -- (looked up only when it's needed: presence and people read files)
  local function own() own_colour = own_colour or colours(b)[cfg.user] or PALETTE[1]; return own_colour end
  local function save(s) -- a finished drawing goes to the band: its file, and over the direct link at once (lib/webdraw.lua, rt-draw)
    n_made = n_made + 1
    local id = webdraw.save(cfg, b, s)
    cache_at = -math.huge
    return id
  end
  -- a stroke given by a check (tools/live/sets/draw3.py): client pixels, mapped and kept exactly as the mouse's are
  local inj = reaper.GetExtState(band.SECTION, "draw inject")
  local told = inj ~= "" -- (its answer published at once)
  if told then
    reaper.DeleteExtState(band.SECTION, "draw inject", false)
    local ok, j = pcall(band.json_decode, inj)
    local s = ok and type(j) == "table" and type(j.pts) == "table" and #j.pts <= webdraw.POINTS_MAX and { kind = j.kind, points = {}, size = tonumber(j.size) or size,
      color = math.tointeger(tonumber(j.color)) or own(), text = type(j.text) == "string" and j.text:sub(1, webdraw.TEXT_MAX) or nil }
    for _, q in ipairs(s and j.pts or {}) do
      local p = type(q) == "table" and tonumber(q[1]) and tonumber(q[2]) and to_song(L, tonumber(q[1]), tonumber(q[2]))
      if p then s.points[#s.points + 1] = p else s = nil; break end
    end
    if s and webdraw.KINDS[s.kind] and webdraw.valid(s) then state.injected = { id = save(s) } else state.injected = { err = "not a drawing on a studio track" } end
    list = load(b)
  end
  local why
  if drawing then
    local mine = math.tointeger(tonumber(pick("color", ""))) or own()
    local mx, my = reaper.GetMousePosition()
    local cx, cy = reaper.JS_Window_ScreenToClient(arrange, mx, my)
    -- a press: the button straight from the OS, or (quicker than a pass) the held-back message, which also says where it went down
    local down = reaper.JS_Mouse_GetState(1) & 1 == 1
    local ok, t, kx, ky = peek_down()
    local clicked = ok and t > click_t
    if clicked then click_t = t end
    local pressed = (down and not was_down) or (clicked and not down and not was_down)
    was_down = down
    local px, py = cx, cy
    if clicked and kx then px, py = kx, ky end
    local on_bar = hit(bar, px, py)
    local here = inside(L, px, py) and not on_bar
    local _
    _, why = to_song(L, cx, cy)
    if hit(bar, cx, cy) then why = nil end -- (the track under the toolbar isn't where you're drawing)
    if inside(L, cx, cy) and reaper.JS_Mouse_SetCursor then reaper.JS_Mouse_SetCursor(cursor(on_bar and 32512 or 32515)) end
    if pressed and on_bar and on_bar ~= "" then -- the toolbar
      local id = on_bar
      if id:match("^tool:") then keep("tool", id:sub(6)); stroke = nil
      elseif id:match("^swatch:") then keep("color", SWATCHES[tonumber(id:sub(8))])
      elseif id:match("^size:") then keep("size", id:sub(6))
      elseif id == "mine" then reaper.DeleteExtState(band.SECTION, "draw color", true)
      elseif id == "done" then reaper.DeleteExtState(band.SECTION, "draw on", false); stroke = nil
      elseif id == "undo" then -- your newest drawing in this room
        local last
        for _, s in ipairs(list) do
          if s.user == cfg.user and (not last or tostring(s.time) .. s.file > tostring(last.time) .. last.file) then last = s end
        end
        if last then webdraw.remove(cfg, b, { last.id }, cfg.user, false); cache_at, stroke = -math.huge, nil end
      elseif id == "clear" then
        hold_mouse(false) -- (the box's own clicks)
        if reaper.MB("Take away every drawing you made in this room, for everyone? This can't be undone.", "StudioSync", 4) == 6 then
          local mine = {} -- (the ids of mine, here)
          for _, s in ipairs(list) do if s.user == cfg.user then mine[#mine + 1] = s.id end end
          webdraw.remove(cfg, b, mine, cfg.user, false)
          cache_at, stroke = -math.huge, nil
        end
      elseif id == "hide" then
        reaper.SetExtState(band.SECTION, "draw hidden", "1", true)
        reaper.DeleteExtState(band.SECTION, "draw on", false)
        reaper.SetExtState(band.SECTION, "draw quit", "1", false)
      elseif id == "bar" then keep("bar", pick("bar", "bottom") == "top" and "bottom" or "top") end
    elseif tool == "erase" or tool == "text" then -- (one click each, not a drag)
      if pressed and here then
        local p = to_song(L, px, py)
        if tool == "text" and p then
          hold_mouse(false)
          local okw, words = reaper.GetUserInputs("StudioSync: text on the tracks", 1, "Text (everyone sees it),extrawidth=200", "")
          if okw and words:match("%S") then save({ kind = "text", points = { p }, text = words, color = mine, size = size }) end
        elseif tool == "erase" then -- the nearest of your own drawings within a few pixels (on its lines, or on its words)
          local best, bd = nil, 12
          for s, at in pairs(shown) do
            if s.user == cfg.user then
              local r = at.rect
              if r and px >= r[1] - 4 and px <= r[3] + 4 and py >= r[2] - 4 and py <= r[4] + 4 then best, bd = s, 0 end
              for _, sg in ipairs(at.segs) do
                local dist = seg_dist(px, py, sg[1], sg[2])
                if dist < bd then best, bd = s, dist end
              end
            end
          end
          if best then webdraw.remove(cfg, b, { best.id }, cfg.user, false); cache_at = -math.huge end
        end
      end
    elseif (down or clicked) and (here or stroke) then
      local p = to_song(L, cx, cy)
      if not stroke then
        stroke = { kind = tool, points = {}, color = mine, size = size }
        stroke.points[1] = to_song(L, px, py) -- (it starts where the button went down, however fast the drag)
      end
      if tool == "pen" or tool == "marker" then
        local q = stroke.points[#stroke.points]
        if p and not (q and q[1] == p[1] and q[2] == p[2] and q[3] == p[3]) then stroke.points[#stroke.points + 1] = p end -- (the mouse held still)
      elseif p then -- line, arrow, box: where it started, and where the mouse is now
        stroke.points[1] = stroke.points[1] or p
        stroke.points[2] = p
      end
    elseif stroke then
      if #stroke.points > 1 then save(stroke) end
      stroke = nil
    end
    -- (Esc pressed since the last pass: JS_VKeys_GetDown catches a tap quicker than a pass, which the key's state missed)
    local keys = reaper.JS_VKeys_GetDown and reaper.JS_VKeys_GetDown(key_t) or ""
    key_t = reaper.time_precise()
    if keys:byte(0x1B) == 1 then reaper.DeleteExtState(band.SECTION, "draw on", false); stroke = nil end -- (Esc: virtual key 0x1B is byte 0x1B)
    drawing = reaper.GetExtState(band.SECTION, "draw on") ~= ""
    list = load(b)
  else
    was_down, stroke = false, nil
  end

  -- Redraw only when what shows changed: the drawings, the view (scroll, zoom, track heights, the window's size), the stroke being drawn,
  -- the bar's choices. Otherwise REAPER blits the same bitmap on its own repaints and this pass costs a few calls.
  local only = reaper.GetExtState(band.SECTION, "show only") -- (one person's, from the Chat page)
  local st = drawing and { tool = pick("tool", "pen"), size = tonumber(pick("size", "4")) or 4, bar = pick("bar", "bottom"), own = own() } or nil
  if st then
    st.mine = math.tointeger(tonumber(pick("color", ""))) or st.own -- (read again: a swatch may have been picked this pass)
    st.hint = why == "local" and "That's one of StudioSync's own tracks: draw on a studio track." or HINTS[st.tool] or ""
  end
  -- (a redraw of everyone's drawings waits 2x the last one's cost, at most half a second: zooming over a crowded room stays under a third
  -- of REAPER's time, and the view catches up when the zoom stops)
  local now = reaper.time_precise()
  local B, T, redrew = layers.base, layers.top, false
  local key = table.concat({ L.key, list_key, only, st and (st.tool .. st.size .. st.bar .. st.mine .. st.hint) or "off" }, "|")
  if key ~= B.key and now >= base_next then
    if #list == 0 and not drawing then
      unlink(B); shown, bar = {}, nil -- (nothing to show: no bitmap on REAPER's paints at all)
    elseif L.w > 0 and L.h > 0 then
      local t0 = reaper.time_precise()
      begin(B, L)
      local col = colours(b)
      shown = {}
      for _, s in ipairs(list) do
        if only == "" or s.user == only then
          local at = draw(L, s, col)
          for _, p in ipairs(s.points) do local x, y = to_screen(L, p); if x then at.first = { x, y }; break end end
          shown[s] = at
        end
      end
      if st then bar = bar_layout(L, st); draw_bar(bar, st) else bar = nil end
      show(B, L)
      B.key = key
      base_next = now + math.min(0.5, 2 * (reaper.time_precise() - t0))
      cost.redraws = cost.redraws + 1
    end
    B.key, redrew = key, true
  end
  local tkey = stroke and table.concat({ L.key, #stroke.points, stroke.kind, table.concat(stroke.points[#stroke.points] or {}, ",") }, "|") or nil
  if tkey ~= T.key then
    if not tkey then unlink(T)
    elseif L.w > 0 and L.h > 0 then begin(T, L); draw(L, stroke, colours(b)); show(T, L); T.key = tkey end
    redrew = true
  end
  if redrew then return true, true end
  return true, told
end
local function loop()
  local t0 = reaper.time_precise()
  local go, redrew = pass()
  local dt = reaper.time_precise() - t0
  cost.sum, cost.n, cost.max = cost.sum + dt, cost.n + 1, math.max(cost.max, dt)
  publish(reaper.time_precise(), redrew)
  if go then reaper.defer(loop) end
end
local expose = rawget(_G, "SS_DRAW_EXPOSE") -- (tests/test_0_60_rt_draw3.lua: the pure parts)
if type(expose) == "table" then
  expose.layout, expose.to_song, expose.to_screen, expose.bar_layout, expose.hit, expose.argb, expose.loop = layout, to_song, to_screen, bar_layout, hit, argb, loop
end
reaper.defer(loop)
