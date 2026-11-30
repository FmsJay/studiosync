"""rt-ui11 (WP10 of docs/rt/rt-parity.md, docs/rt/rt-ui11.md): the switch. The web view is the UI by default; "panel" keeps the Classic
panel. "Opening a session" is Autostart's own: it opens the UI once per opening of a StudioSync tab, remembered by the ExtState mark
"panel for <project> <file>"; clearing that mark for the song's tab is what a fresh opening looks like to Autostart's next look (2 s), so
nothing is closed or reopened. Each scenario keeps this computer's "ui" setting, the web view's and the panel's state, and puts them back.
The panel is closed the way its own close does it, not by a bare toggle: a panel shrunk to its tiny box (it does that whenever REAPER takes
the focus, "panel behind" = box, the default) that is stopped from outside asks Autostart to open it again, full ("panel reopen", 0.58.98),
so "panel minimized" is cleared first and put back after. And Autostart counts a panel as open for 10 s after its last beat, so a closed
panel is waited out that long before a session is "opened" (ui2 on 0.66.12 failed on the desktop on both).
On each computer of the run (`--on d,l`). Needs the release that ships lib/uiopen.lua.
  ui1  The default setting (no "ui"): opening the session shows the web view on Session; the panel stays closed (panel alive false).
  ui2  "ui" = "panel" (Settings: off): opening the session opens the Classic panel; the web view stays closed.
  ui3  The default again, Settings' Open the Classic panel (lib/uiopen.lua panel): the panel opens beside the web view, and closes again.
ui2 and ui3 skip on a release without the Classic panel (WP11, docs/rt/rt-wp11.md: sets/wp11.py checks an old "ui" = "panel" opens the web view)."""
from live import scenario, Skip, NAMES, lua_str
from sets._lv import SONG, setup

PRE = """
local band = LV.lib()
local function panel_age() local t = tonumber(reaper.GetExtState("BandSync", "panel alive")); return t and reaper.time_precise() - t or 1e9 end
local function panel_alive() return panel_age() < 4 end
local function panel_gone() return panel_age() > 11 end -- (Autostart's session open counts a beat under 10 s as a panel open)
-- the panel stopped as its own close does: no "panel reopen" asked (that's for a toolbar press on the tiny box)
local function panel_close()
  local min = reaper.GetExtState("BandSync", "panel minimized")
  reaper.DeleteExtState("BandSync", "panel minimized", true)
  if panel_alive() then LV.run_script("StudioSync - Panel.lua") end
  return min
end
local function docked() local id = reaper.NamedCommandLookup("_STUDIOSYNC_WEBUI_DOCK"); return id > 0 and reaper.GetToggleCommandState(id) == 1 end
local function nav() return band.json_decode(reaper.GetExtState("BandSync", "web nav")) or {} end
local function mark()
  for i = 0, 512 do
    local p, fn = reaper.EnumProjects(i)
    if not p then return nil end
    if p == P then return "panel for " .. tostring(p) .. " " .. fn:lower() end
  end
end
"""


def no_classic(ctx, w):
    if not lv(ctx, w, 'return LV.out(require("uiopen").panel ~= nil)'):
        raise Skip("this release has no Classic panel (WP11): sets/wp11.py checks ui = panel opens the web view")


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def keep(ctx, w):
    """Notes w's "ui" setting, web view and panel, closes both UIs for the check, and puts all three back after the scenario."""
    if not lv(ctx, w, 'return LV.out(pcall(require, "uiopen") and reaper.StudioSync_WebUIDock ~= nil)'):
        raise Skip(f"{NAMES[w]} runs a StudioSync without lib/uiopen.lua (or an extension without the docked web view): needs the rt-ui11 release")
    was = lv(ctx, w, """
local st = { ui = reaper.GetExtState("BandSync", "ui"), docked = docked(), panel = panel_alive(), live = LV.live_running(P), front = reaper.EnumProjects(-1) == P }
st.minimized = panel_close()
if st.docked then reaper.StudioSync_WebUIDock(0) end
return LV.out(st)""")
    ctx.check(was["live"] and was["front"], f"{NAMES[w]}: Live sync running with the song in front: {was}")
    ctx.note(f"{NAMES[w]}: ui = '{was['ui']}', web view {'open' if was['docked'] else 'closed'}, panel {'open' if was['panel'] else 'closed'}: closed for the check")

    def back():
        lv(ctx, w, f"""
if {str(was['ui'] != '').lower()} then reaper.SetExtState("BandSync", "ui", {lua_str(was['ui'])}, true) else reaper.DeleteExtState("BandSync", "ui", true) end
if docked() ~= {str(bool(was['docked'])).lower()} then reaper.StudioSync_WebUIDock({1 if was['docked'] else 0}) end
return LV.out(true)""")
        close_panel(ctx, w)  # (whatever the scenario left: closed first, so it's opened again exactly as it was)
        if was["panel"]:
            lv(ctx, w, f"""
local min = {lua_str(was['minimized'] or '')}
if min ~= "" then reaper.SetExtState("BandSync", "panel minimized", min, true); reaper.SetExtState("BandSync", "panel start small", "1", false) end
LV.run_script("StudioSync - Panel.lua")
return LV.out(true)""")
            ctx.wait(f"{NAMES[w]}: the panel back as it was", lambda: lv(ctx, w, "return LV.out(panel_alive())") or None, timeout=20, every=1)
        elif was["minimized"]:
            lv(ctx, w, f'reaper.SetExtState("BandSync", "panel minimized", {lua_str(was["minimized"])}, true) return LV.out(true)')
    ctx.cleanups.append(back)
    wait_gone(ctx, w)


def wait_gone(ctx, w):
    """The panel closed and out of Autostart's 10 s window, nothing asked to reopen it; else why (the ExtStates it reads)."""
    def gone():
        r = lv(ctx, w, 'return LV.out({ gone = panel_gone(), age = panel_age(), reopen = reaper.GetExtState("BandSync", "panel reopen"), min = reaper.GetExtState("BandSync", "panel minimized") })')
        return r if r["gone"] else None
    try:
        ctx.wait(f"{NAMES[w]}: the panel closed", gone, timeout=30, every=1)
    except Exception as e:
        r = lv(ctx, w, 'return LV.out({ age = panel_age(), reopen = reaper.GetExtState("BandSync", "panel reopen"), min = reaper.GetExtState("BandSync", "panel minimized"), dir = LV.scripts_dir() })')
        raise type(e)(f"{e}; panel state: {r}")


def close_panel(ctx, w):
    lv(ctx, w, "panel_close() return LV.out(true)")
    wait_gone(ctx, w)


def open_session(ctx, w):
    """Autostart sees the song's tab as just opened (its mark cleared)."""
    r = lv(ctx, w, "local m = mark() if m then reaper.DeleteExtState('BandSync', m, false) end return LV.out(m ~= nil)")
    ctx.check(r, f"{NAMES[w]}: the song's tab wasn't found")


@scenario("ui1 default: a session opens the web view, not the panel", "rt-ui11 1", needs=())
def default_web(ctx):
    for w in ctx.on:
        keep(ctx, w)
        lv(ctx, w, 'reaper.DeleteExtState("BandSync", "ui", true) return LV.out(true)')
        open_session(ctx, w)

        def shown():
            r = lv(ctx, w, "return LV.out({ docked = docked(), nav = nav(), panel = panel_alive() })")
            n = r.get("nav") if isinstance(r.get("nav"), dict) else {}
            return r if r.get("docked") and n.get("page") == "session" else None
        r = ctx.wait(f"{NAMES[w]}: the web view on Session", shown, timeout=20, every=1)
        ctx.check(not r["panel"], f"{NAMES[w]}: the panel opened too: {r}")
        for _ in range(3):  # (a few looks more: Autostart's next passes open nothing else)
            ctx.check(not lv(ctx, w, "return LV.out(panel_alive())"), f"{NAMES[w]}: the panel opened after the web view")
        ctx.note(f"{NAMES[w]}: opening the session showed the web view on Session; panel alive false")


@scenario("ui2 Classic panel chosen: a session opens the panel", "rt-ui11 2", needs=())
def classic_chosen(ctx):
    for w in ctx.on:
        no_classic(ctx, w)
        keep(ctx, w)
        lv(ctx, w, 'reaper.SetExtState("BandSync", "ui", "panel", true) return LV.out(true)')
        open_session(ctx, w)
        ctx.wait(f"{NAMES[w]}: the Classic panel open", lambda: lv(ctx, w, "return LV.out(panel_alive())") or None, timeout=20, every=1)
        ctx.check(not lv(ctx, w, "return LV.out(docked())"), f"{NAMES[w]}: the web view opened with the Classic panel chosen")
        close_panel(ctx, w)
        ctx.note(f"{NAMES[w]}: with ui = panel the session opened the Classic panel, not the web view")


@scenario("ui3 Settings' Open the Classic panel, beside the web view", "rt-ui11 3", needs=())
def classic_button(ctx):
    for w in ctx.on:
        no_classic(ctx, w)
        keep(ctx, w)
        lv(ctx, w, 'reaper.DeleteExtState("BandSync", "ui", true) reaper.StudioSync_WebUIDock(1) return LV.out(true)')
        lv(ctx, w, 'return LV.out(require("uiopen").panel(LV.scripts_dir()))')
        ctx.wait(f"{NAMES[w]}: the Classic panel open", lambda: lv(ctx, w, "return LV.out(panel_alive())") or None, timeout=20, every=1)
        r = lv(ctx, w, "return LV.out({ docked = docked(), live = LV.live_running(P) })")
        ctx.check(r["docked"] and r["live"], f"{NAMES[w]}: both open, Live sync still running: {r}")
        close_panel(ctx, w)
        ctx.note(f"{NAMES[w]}: the Classic panel opened beside the web view and closed again")


@scenario("ui4 the strip's open on Windows (L9)", "rt-ui11 Untested: Strip", needs=("l",))
def strip_open(ctx):
    """StudioSync_WebUIDock(2) on the laptop (Windows; the desktop is James's): the window opens full, then becomes the strip (380 x 36) once
    its page loads (`pending`), so a brief flash was expected. Measured without looking at the screen: a defer loop in REAPER samples the
    window's size (js_ReaScriptAPI) every tick for 8 s. The main window is docked unless "web ui docked" is "0", and a docked view has no strip,
    so that ExtState is set to "0" for the check (not kept: REAPER's session only) and put back with the window as it was."""
    w = "l"
    st = lv(ctx, w, 'return LV.out({ js = reaper.JS_Window_Find ~= nil, api = reaper.StudioSync_WebUIDock ~= nil, open = docked(), '
                    'pref = reaper.GetExtState("BandSync", "web ui docked"), os = reaper.GetOS() })')
    if not (st["js"] and st["api"]):
        raise Skip(f"{NAMES[w]} lacks js_ReaScriptAPI or the docked web view: {st}")
    ctx.check(st["os"].startswith("Win"), f"{NAMES[w]} isn't Windows: {st['os']}")

    def back():
        lv(ctx, w, f"""reaper.StudioSync_WebUIDock(0)
if {lua_str(st['pref'])} ~= "" then reaper.SetExtState("BandSync", "web ui docked", {lua_str(st['pref'])}, false) else reaper.DeleteExtState("BandSync", "web ui docked", false) end
if {str(bool(st['open'])).lower()} then reaper.StudioSync_WebUIDock(1) end
return LV.out(true)""")
    ctx.cleanups.append(back)
    lv(ctx, w, """reaper.StudioSync_WebUIDock(0) reaper.SetExtState("BandSync", "web ui docked", "0", false)
reaper.SetExtState("rt-live", "strip", "", false) return LV.out(true)""")
    ctx.wait(f"{NAMES[w]}: the web view closed", lambda: not lv(ctx, w, "return LV.out(docked())"), timeout=15, every=1)
    lv(ctx, w, """
local t0, seen, last = reaper.time_precise(), {}, nil
local function size()
  local h = reaper.JS_Window_Find("StudioSync", true)
  if not h then return "none" end
  local ok, l, t, r, b = reaper.JS_Window_GetRect(h)
  return ok and string.format("%dx%d", math.abs(r - l), math.abs(b - t)) or "?"
end
local function poll()
  local s, ms = size(), math.floor((reaper.time_precise() - t0) * 1000)
  if s ~= last then seen[#seen + 1] = { ms = ms, size = s }; last = s end
  if ms < 8000 then reaper.defer(poll) else reaper.SetExtState("rt-live", "strip", LV.json(seen), false) end
end
reaper.StudioSync_WebUIDock(2)
poll()
return LV.out(true)""")
    import json
    got = json.loads(ctx.wait(f"{NAMES[w]}: 8 s of the window's sizes", lambda: (lambda s: s or None)(lv(ctx, w, 'return LV.out(reaper.GetExtState("rt-live", "strip"))')),
                              timeout=30, every=2))
    ctx.note(f"{NAMES[w]}: the window's sizes after StudioSync_WebUIDock(2): " + ", ".join(f"{g['size']} at {g['ms']} ms" for g in got))
    final = got[-1]["size"] if got else "none"
    ctx.check(final != "none", f"{NAMES[w]}: no StudioSync window after Dock(2): {got}")
    fw, fh = (int(x) for x in final.split("x"))
    ctx.check(fh < 100 and fw < 800, f"{NAMES[w]}: the window didn't end as the strip (380 x 36 at its DPI): {final}")
    full = [g for g in got if g["size"] not in ("none", final)]
    if full:
        ms = next(g["ms"] for g in got if g["size"] == final) - full[0]["ms"]
        ctx.note(f"{NAMES[w]}: shown at {full[0]['size']} for {ms} ms before it became the strip (the flash rt-ui11 expected)")
    else:
        ctx.note(f"{NAMES[w]}: opened straight as the strip, no full-size frame seen")
