"""rt-wp11 (WP11 of docs/rt/rt-parity.md, docs/rt/rt-wp11.md): the panel and ReaImGui are gone; the web view is StudioSync's only UI. On each
computer of the run (`--on d,l,x`), after the release that ships WP11 (skipped on an older one: lib/page_groups.lua still there).
  w1  No ReaImGui from StudioSync: no .lua in the folder this REAPER runs StudioSync from mentions "ImGui_"; no ReaImGui window appears
      (a window whose class names imgui, counted against what was there before) while a session opening is simulated (Autostart's
      "panel for" mark cleared: it opens the web view) and through a minute of Live sync; and the old Panel stub, Open page and the radial
      menu, run in this Lua with every reaper.ImGui_* wrapped, call none of them.
  w2  Every web page still loads: each tab and sub-tab the page lists as here is shown in turn (headless Chrome, fake devices), with no page
      error, no console error and no "Coming here soon" placeholder.
  w3  The old panel's action opens the web view: with the window closed, "StudioSync - Panel.lua" run as REAPER runs a key bound to it opens
      StudioSync's window on Session; with an old "ui" = "panel" left in ExtState, the toolbar's action (_STUDIOSYNC_OPEN) opens the web view
      too. The window's state and "ui" are put back.
Nothing here clicks a screen, saves a project or touches audio."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._web import page, wsetup

SONG = "WC Checks"
setup = wsetup

PRE = """
local band = LV.lib()
local function docked() local id = reaper.NamedCommandLookup("_STUDIOSYNC_WEBUI_DOCK"); return id > 0 and reaper.GetToggleCommandState(id) == 1 end
local function nav() return band.json_decode(reaper.GetExtState("BandSync", "web nav")) or {} end
-- windows whose class names imgui (ReaImGui's), top-level and inside REAPER's main window (docked). -> count, titles
local function imgui_windows()
  if not (reaper.JS_Window_ListAllTop and reaper.JS_Window_ListAllChild and reaper.JS_Window_HandleFromAddress and reaper.JS_Window_GetClassName) then return -1, {} end
  local n, titles, seen = 0, {}, {}
  local function scan(list)
    for a in (list or ""):gmatch("[^,]+") do
      local h = reaper.JS_Window_HandleFromAddress(tonumber(a) or 0)
      if h and not seen[a] then
        seen[a] = true
        local cls = reaper.JS_Window_GetClassName(h, "", 256) or ""
        if cls:lower():find("imgui", 1, true) then n = n + 1; titles[#titles + 1] = (reaper.JS_Window_GetTitle(h, "", 256) or "") end
      end
    end
  end
  local okt, _, top = pcall(reaper.JS_Window_ListAllTop)
  if okt then scan(top) end
  local okc, _, kids = pcall(reaper.JS_Window_ListAllChild, reaper.GetMainHwnd())
  if okc then scan(kids) end
  return n, titles
end
"""


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def need_wp11(ctx, w):
    r = lv(ctx, w, 'return LV.out({ old = reaper.file_exists(LV.scripts_dir() .. "/lib/page_groups.lua"), dock = reaper.StudioSync_WebUIDock ~= nil, live = LV.live_running(P) })')
    if r["old"]:
        raise Skip(f"{NAMES[w]} runs a StudioSync from before WP11 (lib/page_groups.lua is there)")
    if not r["dock"]:
        raise Skip(f"{NAMES[w]}'s extension has no docked web view")
    ctx.check(r["live"], f"{NAMES[w]}: Live sync running in {SONG}")


def keep_dock(ctx, w):
    """The window's state and the "ui" key, put back after the scenario."""
    was = lv(ctx, w, 'return LV.out({ docked = docked(), ui = reaper.GetExtState("BandSync", "ui") })')

    def back():
        lv(ctx, w, f"""
if docked() ~= {str(bool(was['docked'])).lower()} then reaper.StudioSync_WebUIDock({1 if was['docked'] else 0}) end
if {lua_str(was['ui'])} ~= "" then reaper.SetExtState("BandSync", "ui", {lua_str(was['ui'])}, true) else reaper.DeleteExtState("BandSync", "ui", true) end
return LV.out(true)""")
    ctx.cleanups.append(back)
    return was


@scenario("w1 no ReaImGui call from StudioSync (files, windows, the menus and the stub)", "rt-wp11 1", needs=())
def no_imgui(ctx):
    for w in ctx.on:
        need_wp11(ctx, w)
        keep_dock(ctx, w)
        r = lv(ctx, w, """
local dir, bad, n = LV.scripts_dir(), {}, 0
local function look(d)
  local i = 0
  while true do
    local f = reaper.EnumerateFiles(d, i)
    if not f then break end
    if f:match("%.lua$") then
      n = n + 1
      local s = band.read(d .. "/" .. f) or ""
      if s:find("ImGui_", 1, true) or s:find("band.imgui", 1, true) then bad[#bad + 1] = f end
    end
    i = i + 1
  end
end
look(dir); look(dir .. "/lib")
return LV.out({ n = n, bad = bad, dir = dir })""")
        ctx.check(r["n"] > 50 and not r["bad"], f"{NAMES[w]}: .lua files in {r['dir']} that still mention ReaImGui: {r['bad']} (of {r['n']})")
        base = lv(ctx, w, "local n, t = imgui_windows() return LV.out({ n = n, t = t })")
        if base["n"] < 0:
            ctx.note(f"{NAMES[w]}: no js_ReaScriptAPI window listing here: the window check is skipped")
        else:
            ctx.note(f"{NAMES[w]}: {base['n']} ReaImGui window(s) before (another script's): {base['t']}")
        # (a session opening as Autostart sees it: its once-per-opening mark cleared, so its next pass opens StudioSync's window)
        lv(ctx, w, """
for i = 0, 512 do
  local p, fn = reaper.EnumProjects(i)
  if not p then break end
  if p == P then reaper.DeleteExtState("BandSync", "panel for " .. tostring(p) .. " " .. fn:lower(), false) end
end
return LV.out(true)""")
        end, most = time.time() + 60, base["n"]
        while time.time() < end:
            s = lv(ctx, w, "local n, t = imgui_windows() return LV.out({ n = n, t = t, live = LV.live_running(P) })")
            most = max(most, s["n"])
            ctx.check(s["live"], f"{NAMES[w]}: Live sync stopped during the minute")
            ctx.check(s["n"] <= base["n"], f"{NAMES[w]}: a ReaImGui window appeared: {s['t']} (before: {base['t']})")
            time.sleep(10)
        ctx.check(lv(ctx, w, "return LV.out(docked())"), f"{NAMES[w]}: the simulated session opening didn't open StudioSync's window")
        # the stub, Open page and the radial menu in this Lua, every reaper.ImGui_* counted (gfx.showmenu answers nothing: no real menu)
        m = lv(ctx, w, """
local calls, wrapped = {}, {}
for k, v in pairs(reaper) do
  if type(k) == "string" and k:find("^ImGui_") and type(v) == "function" then wrapped[k] = v; reaper[k] = function(...) calls[#calls + 1] = k; return v(...) end end
end
local g, ff = { init = gfx.init, quit = gfx.quit, showmenu = gfx.showmenu }, require("fromfolder")
local handoff = ff.handoff
gfx.init, gfx.quit, gfx.showmenu, ff.handoff = function() end, function() end, function() return 0 end, function() return false end
local errs = {}
for _, s in ipairs({ "StudioSync - Panel.lua", "StudioSync - Open page.lua", "StudioSync - Radial menu.lua" }) do
  local ok, e = pcall(dofile, LV.scripts_dir() .. "/" .. s)
  if not ok then errs[#errs + 1] = s .. ": " .. tostring(e) end
end
gfx.init, gfx.quit, gfx.showmenu, ff.handoff = g.init, g.quit, g.showmenu, handoff
for k, v in pairs(wrapped) do reaper[k] = v end
local n = 0
for _ in pairs(wrapped) do n = n + 1 end
return LV.out({ calls = calls, errs = errs, wrapped = n })""")
        ctx.check(not m["calls"] and not m["errs"], f"{NAMES[w]}: ReaImGui called or a script failed: {m}")
        ctx.note(f"{NAMES[w]}: no ReaImGui: {r['n']} files clean, no ReaImGui window through a session opening and a minute (most {most}), "
                 f"the stub, Open page and the radial menu called none of {m['wrapped']} wrapped ImGui_ functions")


@scenario("w2 every web page still loads", "rt-wp11 2", needs=())
def pages_load(ctx):
    for w in ctx.on:
        need_wp11(ctx, w)
        with page(ctx, w, "studio/overview") as p:  # (a tab's route is its default sub's: "studio" shows as studio/overview, rt-people2)
            routes = p.ev("() => ssTabs.list().filter((t) => t.ok).flatMap((t) => t.subs.filter((s) => s.ok).map((s) => t.name + '/' + s.name))")
            ctx.check(len(routes) >= 20, f"{NAMES[w]}: only {len(routes)} pages listed: {routes}")
            shown = []
            for r in routes:
                p.go(r)
                p.pg.wait_for_timeout(1500)
                coming = p.ev("() => !!document.querySelector('.sspage.sscoming:not([hidden])') && getComputedStyle(document.querySelector('.sspage.sscoming:not([hidden])')).display !== 'none'")
                ctx.check(not coming, f"{NAMES[w]}: {r} shows a Coming here soon placeholder")
                shown.append(r)
            p.no_errors()
        ctx.note(f"{NAMES[w]}: {len(shown)} pages shown, no errors: {', '.join(shown)}")


@scenario("w3 the old Panel action (and an old ui = panel) opens the web view", "rt-wp11 3", needs=())
def panel_stub(ctx):
    for w in ctx.on:
        need_wp11(ctx, w)
        keep_dock(ctx, w)
        lv(ctx, w, 'if docked() then reaper.StudioSync_WebUIDock(0) end reaper.DeleteExtState("BandSync", "web nav", false) return LV.out(true)')
        ctx.wait(f"{NAMES[w]}: StudioSync's window closed", lambda: not lv(ctx, w, "return LV.out(docked())") or None, timeout=15, every=1)
        lv(ctx, w, 'LV.run_script("StudioSync - Panel.lua") return LV.out(true)')

        def on_session():
            r = lv(ctx, w, "return LV.out({ d = docked(), nav = nav() })")
            n = r["nav"] if isinstance(r["nav"], dict) else {}
            return r if r["d"] and n.get("page") == "session" else None
        ctx.wait(f"{NAMES[w]}: the Panel stub opened the web view on Session", on_session, timeout=20, every=1)
        # an old "ui" = "panel" (a computer that chose the Classic panel): the toolbar's own action opens the web view all the same
        lv(ctx, w, 'reaper.StudioSync_WebUIDock(0) reaper.SetExtState("BandSync", "ui", "panel", true) return LV.out(true)')
        ctx.wait(f"{NAMES[w]}: closed again", lambda: not lv(ctx, w, "return LV.out(docked())") or None, timeout=15, every=1)
        r = lv(ctx, w, 'local id = reaper.NamedCommandLookup("_STUDIOSYNC_OPEN") if id > 0 then reaper.Main_OnCommand(id, 0) end return LV.out(id)')
        if not r:
            raise Fail(f"{NAMES[w]}: the extension's StudioSync action isn't registered")
        ctx.wait(f"{NAMES[w]}: the toolbar's action opened the web view with ui = panel", lambda: lv(ctx, w, "return LV.out(docked())") or None, timeout=20, every=1)
        ctx.note(f"{NAMES[w]}: the Panel stub opened the web view on Session; with ui = panel the toolbar's action opened the web view too")
