"""rt-ui11 (WP10 of docs/rt/rt-parity.md, docs/rt/rt-ui11.md): the switch. The web view is the UI by default; "panel" keeps the Classic
panel. "Opening a session" is Autostart's own: it opens the UI once per opening of a StudioSync tab, remembered by the ExtState mark
"panel for <project> <file>"; clearing that mark for the song's tab is what a fresh opening looks like to Autostart's next look (2 s), so
nothing is closed or reopened. Each scenario keeps this computer's "ui" setting, the web view's and the panel's state, and puts them back.
On each computer of the run (`--on d,l`). Needs the release that ships lib/uiopen.lua.
  ui1  The default setting (no "ui"): opening the session shows the web view on Session; the panel stays closed (panel alive false).
  ui2  "ui" = "panel" (Settings: off): opening the session opens the Classic panel; the web view stays closed.
  ui3  The default again, Settings' Open the Classic panel (lib/uiopen.lua panel): the panel opens beside the web view, and closes again."""
from live import scenario, Skip, NAMES, lua_str
from sets._lv import SONG, setup

PRE = """
local band = LV.lib()
local function panel_alive() local t = tonumber(reaper.GetExtState("BandSync", "panel alive")); return t ~= nil and reaper.time_precise() - t < 4 end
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


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def keep(ctx, w):
    """Notes w's "ui" setting, web view and panel, closes both UIs for the check, and puts all three back after the scenario."""
    if not lv(ctx, w, 'return LV.out(pcall(require, "uiopen") and reaper.StudioSync_WebUIDock ~= nil)'):
        raise Skip(f"{NAMES[w]} runs a StudioSync without lib/uiopen.lua (or an extension without the docked web view): needs the rt-ui11 release")
    was = lv(ctx, w, """
local st = { ui = reaper.GetExtState("BandSync", "ui"), docked = docked(), panel = panel_alive(), live = LV.live_running(P), front = reaper.EnumProjects(-1) == P }
if st.panel then LV.run_script("StudioSync - Panel.lua") end
if st.docked then reaper.StudioSync_WebUIDock(0) end
return LV.out(st)""")
    ctx.check(was["live"] and was["front"], f"{NAMES[w]}: Live sync running with the song in front: {was}")
    ctx.note(f"{NAMES[w]}: ui = '{was['ui']}', web view {'open' if was['docked'] else 'closed'}, panel {'open' if was['panel'] else 'closed'}: closed for the check")

    def back():
        lv(ctx, w, f"""
if {str(was['ui'] != '').lower()} then reaper.SetExtState("BandSync", "ui", {lua_str(was['ui'])}, true) else reaper.DeleteExtState("BandSync", "ui", true) end
if docked() ~= {str(bool(was['docked'])).lower()} then reaper.StudioSync_WebUIDock({1 if was['docked'] else 0}) end
if panel_alive() ~= {str(bool(was['panel'])).lower()} then LV.run_script("StudioSync - Panel.lua") end
return LV.out(true)""")
    ctx.cleanups.append(back)
    ctx.wait("the panel closed", lambda: not lv(ctx, w, "return LV.out(panel_alive())"), timeout=20, every=1)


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
        keep(ctx, w)
        lv(ctx, w, 'reaper.SetExtState("BandSync", "ui", "panel", true) return LV.out(true)')
        open_session(ctx, w)
        ctx.wait(f"{NAMES[w]}: the Classic panel open", lambda: lv(ctx, w, "return LV.out(panel_alive())") or None, timeout=20, every=1)
        ctx.check(not lv(ctx, w, "return LV.out(docked())"), f"{NAMES[w]}: the web view opened with the Classic panel chosen")
        lv(ctx, w, 'LV.run_script("StudioSync - Panel.lua") return LV.out(true)')
        ctx.wait(f"{NAMES[w]}: the panel closed again", lambda: not lv(ctx, w, "return LV.out(panel_alive())"), timeout=20, every=1)
        ctx.note(f"{NAMES[w]}: with ui = panel the session opened the Classic panel, not the web view")


@scenario("ui3 Settings' Open the Classic panel, beside the web view", "rt-ui11 3", needs=())
def classic_button(ctx):
    for w in ctx.on:
        keep(ctx, w)
        lv(ctx, w, 'reaper.DeleteExtState("BandSync", "ui", true) reaper.StudioSync_WebUIDock(1) return LV.out(true)')
        lv(ctx, w, 'return LV.out(require("uiopen").panel(LV.scripts_dir()))')
        ctx.wait(f"{NAMES[w]}: the Classic panel open", lambda: lv(ctx, w, "return LV.out(panel_alive())") or None, timeout=20, every=1)
        r = lv(ctx, w, "return LV.out({ docked = docked(), live = LV.live_running(P) })")
        ctx.check(r["docked"] and r["live"], f"{NAMES[w]}: both open, Live sync still running: {r}")
        lv(ctx, w, 'LV.run_script("StudioSync - Panel.lua") return LV.out(true)')
        ctx.wait(f"{NAMES[w]}: the panel closed again", lambda: not lv(ctx, w, "return LV.out(panel_alive())"), timeout=20, every=1)
        ctx.note(f"{NAMES[w]}: the Classic panel opened beside the web view and closed again")
