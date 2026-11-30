"""rt-onepanel1: the radial menu's, the bindable actions' and other scripts' requests carried out by Live sync with the panel closed
(docs/rt/rt-onepanel1.md, lib/paneldo.lua). Each scenario closes the panel first, makes the request as the real action, the radial menu
(band.panel_do, what its slices write), the API (ss.request) or the web Project page (dawview.action) makes it, reads REAPER back, and checks
the panel stayed closed. Single computer: the laptop when it's in the run (`--on l` or `--on d,l`). Requests that always ask with a modal box
(Undo, Redo, Take control, Local mixing off, Time-sync's ReaNINJAM boxes) aren't made here: a box would hold that REAPER; the offline test
tests/test_0_61_rt_requests.lua covers them."""
import json, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import SONG, setup, T, names, add

STAMP = time.strftime("%H%M%S")


def solo(ctx):
    return "l" if "l" in ctx.on else ctx.on[0]


PRE = """
local band = LV.lib()
local b = band.binding(P)
local cfg = band.for_tab(band.settings(), b)
local function panel_alive() local t = tonumber(reaper.GetExtState("BandSync", "panel alive")); return t ~= nil and reaper.time_precise() - t < 4 end
local function docked() local id = reaper.NamedCommandLookup("_STUDIOSYNC_WEBUI_DOCK"); return id > 0 and reaper.GetToggleCommandState(id) == 1 end
local function nav() return band.json_decode(reaper.GetExtState("BandSync", "web nav")) or {} end
"""


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def panel_closed(ctx, w):
    """The panel isn't running on w (closed here if it was: running its action again closes it), and nothing is waiting for it."""
    was = lv(ctx, w, """
local alive = panel_alive()
if alive then LV.run_script("StudioSync - Panel.lua") end
reaper.DeleteExtState("BandSync", "panel show", false)
return LV.out(alive)""")
    if was:
        ctx.note(f"{NAMES[w]}: the panel was open: closed for the check")
        ctx.wait("the panel closed", lambda: not lv(ctx, w, "return LV.out(panel_alive())"), timeout=20, every=1)
    st = lv(ctx, w, "return LV.out({ live = LV.live_running(P), front = reaper.EnumProjects(-1) == P })")
    ctx.check(st["live"] and st["front"], f"{NAMES[w]}: Live sync running with the song in front: {st}")


def still_closed(ctx, w):
    r = lv(ctx, w, 'return LV.out({ alive = panel_alive(), show = reaper.GetExtState("BandSync", "panel show"), pending = reaper.GetExtState("BandSync", "panel do"), req = reaper.GetExtState("StudioSync API", "request") })')
    ctx.check(not r["alive"] and r["show"] == "", f"{NAMES[w]}: the panel was opened or asked for a page: {r}")
    ctx.check(r["pending"] == "" and r["req"] == "", f"{NAMES[w]}: a request left waiting: {r}")


def keep_dock(ctx, w):
    """Puts the docked web view back as it was (closed if it was closed) after the scenario."""
    was = lv(ctx, w, "return LV.out(docked())")
    if not was:
        ctx.cleanups.append(lambda: lv(ctx, w, "if reaper.StudioSync_WebUIDock then reaper.StudioSync_WebUIDock(0) end return LV.out(true)"))


def claims(ctx, w):
    return lv(ctx, w, "local c = require('sync').my_claims(cfg, b.song, b.room) or {} return LV.out(c.tracks or {})")


def unclaim(ctx, w, short):
    lv(ctx, w, f"return LV.out(LV.claim(b.song, {{ {lua_str(T(ctx, short))} }}, false, b.room))")


def select_only(ctx, w, short):
    lv(ctx, w, f"""
reaper.Main_OnCommand(40297, 0) -- (Track: Unselect all tracks)
local t = LV.track(P, {lua_str(T(ctx, short))}); if t then reaper.SetTrackSelected(t, true) end
return LV.out(t ~= nil)""")


@scenario("op1 Claim selected tracks action", "rt-onepanel1 1", needs=())
def claim_action(ctx):
    w = solo(ctx)
    panel_closed(ctx, w)
    add(ctx, w, "Bass")
    select_only(ctx, w, "Bass")
    ctx.cleanups.append(lambda: unclaim(ctx, w, "Bass"))
    lv(ctx, w, 'LV.run_script("StudioSync - Claim selected tracks.lua") return LV.out(true)')
    got = ctx.wait("the claim", lambda: T(ctx, "Bass") in claims(ctx, w), timeout=20, every=1)
    ctx.check(got, "claimed")
    still_closed(ctx, w)


@scenario("op2 Keep selected tracks local action", "rt-onepanel1 2", needs=())
def keep_local_action(ctx):
    w = solo(ctx)
    panel_closed(ctx, w)
    # (the track made and the action run in one step: Live sync takes the request before its next look, so the new track hasn't gone out yet;
    # one that had would stay shared, with a box saying so)
    name = lua_str(T(ctx, "Keys"))
    lv(ctx, w, f"""
LV.add_tracks(P, {{ {name} }})
reaper.Main_OnCommand(40297, 0)
reaper.SetTrackSelected(LV.track(P, {name}), true)
LV.run_script("StudioSync - Keep selected tracks local.lua")
return LV.out(true)""")
    flag = lambda: lv(ctx, w, f'return LV.out(select(2, reaper.GetSetMediaTrackInfo_String(LV.track(P, {name}), "P_EXT:band_local", "", false)))')
    ctx.wait("the track kept on this computer", lambda: flag() == "kept", timeout=20, every=1)
    still_closed(ctx, w)
    select_only(ctx, w, "Keys")
    lv(ctx, w, 'LV.run_script("StudioSync - Keep selected tracks local.lua") return LV.out(true)')
    ctx.wait("shared again (the action a second time)", lambda: flag() == "", timeout=20, every=1)
    still_closed(ctx, w)


@scenario("op3 Local mixing action (on)", "rt-onepanel1 3", needs=())
def local_mix_action(ctx):
    w = solo(ctx)
    panel_closed(ctx, w)
    on = lambda: lv(ctx, w, 'return LV.out(select(2, reaper.GetProjExtState(P, "BandSync", "local_mix")))') == "1"
    if on():
        raise Skip("Local mixing is already on here: turning it off asks whose mix in a menu, which would hold REAPER")
    # (off again as the web page's Session does it: the studio's mix, no menu)
    ctx.cleanups.append(lambda: lv(ctx, w, 'require("mirror").end_local_mix(P, cfg, b.song, b.room, true); reaper.SetProjExtState(P, "BandSync", "local_mix", "") return LV.out(true)'))
    lv(ctx, w, 'LV.run_script("StudioSync - Local mixing.lua") return LV.out(true)')
    ctx.wait("Local mixing on", on, timeout=20, every=1)
    still_closed(ctx, w)


@scenario("op4 radial Chat and Restore: the web view's pages", "rt-onepanel1 4", needs=())
def radial_pages(ctx):
    w = solo(ctx)
    panel_closed(ctx, w)
    if not lv(ctx, w, "return LV.out(reaper.StudioSync_WebUIDock ~= nil)"):
        raise Skip(f"{NAMES[w]}'s extension has no docked web view: the panel's page opens instead (the offline test covers it)")
    keep_dock(ctx, w)
    for verb, page, sub in (("chat", "chat", None), ("history", "history", "changes")):
        lv(ctx, w, f'band.panel_do(LV.scripts_dir(), {lua_str(verb)}) return LV.out(true)')  # (what the radial menu's slice writes)
        got = ctx.wait(f"the web view on {page}", lambda: (lambda r: r if r["nav"].get("page") == page and r["docked"] else None)(
            lv(ctx, w, "return LV.out({ nav = nav(), docked = docked() })")), timeout=20, every=1)
        ctx.check(got["nav"].get("sub") == sub, f"{verb}: the page's sub: {got['nav']}")
        still_closed(ctx, w)


@scenario("op5 radial Real time mode on and off", "rt-onepanel1 5", needs=())
def radial_realtime(ctx):
    w = solo(ctx)
    panel_closed(ctx, w)
    r = lv(ctx, w, """
return LV.out({ builtin = require("live").builtin_audio(cfg.root), on = require("streams").in_time_on(P),  -- (Time-sync, live.realtime_on, went in WP11)
  kind = select(2, reaper.GetProjExtState(P, "BandSync", "rt kind")), listen = reaper.GetExtState("BandSync", "stream listen") })""")
    if not r["builtin"]:
        raise Skip("the studio's own live audio is off: the switch would start SonoBus, whose set-up asks in a box")
    if r["on"]:
        raise Skip("Real time mode is already on here")
    # (In time picked as this song's way, so the switch doesn't go to Their time; the way, and the computer's listen setting, put back after)
    ctx.cleanups.append(lambda: lv(ctx, w, f"""
if require("streams").in_time_on(P) then require("streams").set_in_time(P, false) end
reaper.SetProjExtState(P, "BandSync", "rt kind", {lua_str(r['kind'])})
reaper.SetExtState("BandSync", "stream listen", {lua_str(r['listen'])}, true)
return LV.out(true)"""))
    lv(ctx, w, 'reaper.SetProjExtState(P, "BandSync", "rt kind", "intime") band.panel_do(LV.scripts_dir(), "realtime") return LV.out(true)')
    ctx.wait("In time on", lambda: lv(ctx, w, "return LV.out(require('streams').in_time_on(P))"), timeout=20, every=1)
    still_closed(ctx, w)
    lv(ctx, w, 'band.panel_do(LV.scripts_dir(), "realtime") return LV.out(true)')
    ctx.wait("off again", lambda: not lv(ctx, w, "return LV.out(require('streams').in_time_on(P))"), timeout=20, every=1)
    still_closed(ctx, w)


@scenario("op6 API requests: claim, localmix, chat, hold, history, an unknown verb", "rt-onepanel1 6", needs=())
def api_requests(ctx):
    w = solo(ctx)
    panel_closed(ctx, w)
    req = lambda verb: lv(ctx, w, f'local ss = dofile(reaper.GetExtState("StudioSync API", "path")) ss.request({lua_str(verb)}) return LV.out(true)')
    marks = ctx.log_marks([w])
    # claim
    add(ctx, w, "Gtr")
    select_only(ctx, w, "Gtr")
    ctx.cleanups.append(lambda: unclaim(ctx, w, "Gtr"))
    req("claim")
    ctx.wait("the API's claim", lambda: T(ctx, "Gtr") in claims(ctx, w), timeout=20, every=1)
    still_closed(ctx, w)
    # localmix (on only: off asks whose mix in a menu)
    if lv(ctx, w, 'return LV.out(select(2, reaper.GetProjExtState(P, "BandSync", "local_mix")))') != "1":
        ctx.cleanups.append(lambda: lv(ctx, w, 'require("mirror").end_local_mix(P, cfg, b.song, b.room, true); reaper.SetProjExtState(P, "BandSync", "local_mix", "") return LV.out(true)'))
        req("localmix")
        ctx.wait("the API's Local mixing on", lambda: lv(ctx, w, 'return LV.out(select(2, reaper.GetProjExtState(P, "BandSync", "local_mix")))') == "1", timeout=20, every=1)
    else:
        ctx.note("Local mixing was already on: the API's localmix not tried (off asks in a menu)")
    # chat <text>: posted to the song's chat as this computer's person, then deleted again (only the writer deletes)
    text = f"LV onepanel1 {STAMP} from the API"
    find = f"""
local hit
for _, m in ipairs(require("page_chat").read(cfg, b, "song").msgs) do if m.text == {lua_str(text)} and m.user == cfg.user then hit = m end end
"""
    ctx.cleanups.append(lambda: lv(ctx, w, find + 'if hit then require("page_chat").remove(cfg, hit) end return LV.out(true)'))
    req("chat " + text)
    ctx.wait("the API's chat message", lambda: lv(ctx, w, find + "return LV.out(hit ~= nil)"), timeout=20, every=1)
    # hold: only said; an unknown verb: refused and said
    req("hold")
    req("frobnicate now")
    ctx.wait("hold said", lambda: ctx.log_since(w, marks, "Hold my changes was removed"), timeout=20, every=1)
    ctx.wait("the unknown verb refused", lambda: ctx.log_since(w, marks, "which it doesn't do"), timeout=20, every=1)
    still_closed(ctx, w)
    # history: the web view's History > Changes
    if lv(ctx, w, "return LV.out(reaper.StudioSync_WebUIDock ~= nil)"):
        keep_dock(ctx, w)
        req("history")
        ctx.wait("the web view on History", lambda: (lambda r: r["nav"].get("page") == "history" and r["docked"])(
            lv(ctx, w, "return LV.out({ nav = nav(), docked = docked() })")), timeout=20, every=1)
        still_closed(ctx, w)
    else:
        ctx.note("no docked web view in this extension: the API's history not tried")


@scenario("op7 web Project page's Restore this…: History > Versions", "rt-onepanel1 7", needs=())
def page_restore(ctx):
    w = solo(ctx)
    panel_closed(ctx, w)
    if not lv(ctx, w, "return LV.out(reaper.StudioSync_WebUIDock ~= nil)"):
        raise Skip(f"{NAMES[w]}'s extension has no docked web view")
    keep_dock(ctx, w)
    r = lv(ctx, w, """
local v = require("recall").list(cfg, b.song, b.room)[1]
if not v then return LV.out({ none = true }) end
-- (exactly what the page's { restore = file } does in Live sync's dawview.action; nothing is restored)
return LV.out({ said = require("dawview").action(P, cfg, b, { restore = v.file }), file = v.file })""")
    if r.get("none"):
        raise Skip("the test song has no saved versions yet")
    ctx.check("History > Versions" in (r.get("said") or ""), f"said: {r.get('said')}")
    ctx.wait("the web view on History > Versions", lambda: (lambda x: x["nav"].get("page") == "history" and x["nav"].get("sub") == "versions" and x["docked"])(
        lv(ctx, w, "return LV.out({ nav = nav(), docked = docked() })")), timeout=20, every=1)
    still_closed(ctx, w)
