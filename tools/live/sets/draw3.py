"""rt-draw3: drawing over REAPER's own arrange view without ReaImGui (docs/rt/rt-draw3.md): the js_ReaScriptAPI overlay (StudioSync -
Draw.lua: a LICE bitmap composited over the arrange view) and the web Draw on one layer, on a real REAPER. Nothing is read from pixels:
the overlay publishes what it shows in ExtState "draw state" (each drawing's id and the client pixel of its first point, the bitmap's
size, JS_Composite's result, Metal, its cost per pass), and a check gives it a stroke in client pixels through "draw inject" (mapped and
kept exactly as the mouse's are). Needs this build deployed (the overlay runs from the studio's copy; the desktop's from its checkout).
Single computer: `--on l --song "WC Checks"`; the other computer's parts: `--on d,l`."""
import json, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, add, sleep
from sets._web import page, wsetup

SONG = "WC Checks"
setup = wsetup
SEC = "BandSync"  # (band.SECTION)


def solo(ctx):
    return "l" if "l" in ctx.on else ctx.on[0]


def other(ctx, w):
    rest = [x for x in ctx.on if x != w]
    return rest[0] if rest else None


def st(ctx, w):
    """The overlay's "draw state" on w (empty when it hasn't run), with `age`: seconds since it last wrote."""
    r = ctx.do(w, f"""
local s = reaper.GetExtState("{SEC}", "draw state")
local ok, j = pcall(LV.lib().json_decode, s)
j = ok and type(j) == "table" and j or {{}}
j.age = j.at and (reaper.time_precise() - j.at) or nil
return LV.out(j)""")
    return r if isinstance(r, dict) else {}


def start(ctx, w):
    """The song's tab in front, drawings not hidden, the overlay started as Live sync starts it (band.start_draw). Puts "draw hidden" back
    and closes the overlay afterwards if it wasn't running before."""
    r = ctx.do(w, f"""
local band, dir = LV.lib()
local was = {{ hidden = reaper.GetExtState("{SEC}", "draw hidden"), alive = reaper.time_precise() - (tonumber(reaper.GetExtState("{SEC}", "draw alive")) or -60) < 3 }}
pcall(reaper.SelectProjectInstance, P)
reaper.DeleteExtState("{SEC}", "draw hidden", true)
band.start_draw(LV.scripts_dir())
return LV.out(was)""")

    def undo():
        ctx.do(w, f"""
reaper.DeleteExtState("{SEC}", "draw on", false)
if {lua_str(r.get('hidden') or '')} ~= "" then reaper.SetExtState("{SEC}", "draw hidden", {lua_str(r.get('hidden') or '')}, true) end
if {'false' if r.get('alive') else 'true'} then reaper.SetExtState("{SEC}", "draw quit", "1", false) end
return LV.out(true)""")
    ctx.cleanups.append(undo)
    ctx.wait(f"the overlay running on {NAMES[w]}", lambda: (lambda s: s if s.get("age") is not None and s["age"] < 3 else None)(st(ctx, w)), timeout=20, every=1)
    s = st(ctx, w)
    # (an empty room has no bitmap: rc 0 and linked False there are right, not a failure. Before 0.66.7 w x h was the bitmap's, so 0 x 0)
    ctx.note(f"{NAMES[w]}: arrange view {s.get('w')}x{s.get('h')} (found: {s.get('arrange')}), {s.get('n', 0)} drawings shown, "
             f"JS_Composite {s.get('rc')}, linked {s.get('linked')}" + (" (nothing to draw yet: no bitmap)" if not s.get("n") else "") + f", Metal {s.get('metal')}")
    return s


def where(ctx, w, short, t, d):
    """The arrange view's client pixel of time t, place d down track `short`, as REAPER itself says (its view, the track's I_TCPY/I_TCPH)."""
    return ctx.do(w, f"""
local arr = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000)
local _, cw, ch = reaper.JS_Window_GetClientSize(arr)
local a, z = reaper.GetSet_ArrangeView2(P, false, 0, 0, 0, 0)
local tr = LV.track(P, {lua_str(T(ctx, short))})
if not tr then return LV.out(false) end
local y = reaper.GetMediaTrackInfo_Value(tr, "I_TCPY") + {d} * reaper.GetMediaTrackInfo_Value(tr, "I_TCPH")
return LV.out({{ ({t} - a) / (z - a) * cw, y, cw, ch, a, z }})""")


def oid_of(ctx, w, short):
    return ctx.do(w, f"return LV.out(require('mirror').track_oid(LV.track(P, {lua_str(T(ctx, short))})))")


def files(ctx, w):
    r = ctx.do(w, """
local band = LV.lib()
local dir = require("webdraw").dir(band.settings(), { song = SONG, room = "main" })
local o = {}
for _, f in ipairs(band.files(dir, ".json")) do local j = band.read_json(dir .. "/" .. f); if j then o[f:gsub("%.json$", "")] = j end end
return LV.out(o)""")
    return r if isinstance(r, dict) else {}


def remove(ctx, w, ids):
    ctx.do(w, f"""
local band = LV.lib()
local wd = require("webdraw")
local cfg, b = band.settings(), {{ song = SONG, room = "main" }}
for id in ({lua_str(",".join(ids))}):gmatch("[^,]+") do os.remove(wd.dir(cfg, b) .. "/" .. id .. ".json") end
return LV.out(true)""")


def _song(ctx, w):
    add(ctx, w, "V", "G")
    ctx.do(w, f"LV.midi_item(P, {lua_str(T(ctx, 'V'))}, 0, 10) return LV.out(true)")
    ctx.quiet()


def shown(s, i):
    for x in s.get("shown") or []:
        if x.get("id") == i:
            return x
    return None


@scenario("o1 a web drawing shows in the overlay, where REAPER puts that time and track", "rt-draw3 1", needs=("l",), wants=("d",))
def web_to_overlay(ctx):
    w = solo(ctx)
    _song(ctx, w)
    start(ctx, w)
    oid = oid_of(ctx, w, "V")
    with page(ctx, w, "project/arrange") as p:
        p.wait("the draw topic", "() => !!ssDrawLayer.topic", timeout=20)
        before = set(files(ctx, w))
        r = p.act("draw", {"add": {"kind": "arrow", "pts": [[2, oid, 0.25], [4, oid, 0.75]], "color": "#fff04d", "size": 4}})
        ctx.check(r is True, f"the page's add: {r}")
        new = ctx.wait("the arrow's file", lambda: (lambda n: n[0] if len(n) == 1 else None)([i for i in files(ctx, w) if i not in before]), timeout=15, every=0.5)
        ctx.cleanups.append(lambda: remove(ctx, w, [new]))
        got = ctx.wait("the arrow in the overlay's bitmap", lambda: shown(st(ctx, w), new), timeout=15, every=0.5)
        want = where(ctx, w, "V", 2, 0.25)
        ctx.note(f"overlay draws it from ({got['x']}, {got['y']}); REAPER puts 2 s, a quarter down V at ({want[0]:.1f}, {want[1]:.1f}) of {want[2]}x{want[3]}")
        ctx.check(abs(got["x"] - want[0]) <= 2 and abs(got["y"] - want[1]) <= 2, f"the overlay's place {got} isn't REAPER's {want[:2]}")
        s = st(ctx, w)
        ctx.check(s.get("linked") and s.get("rc") == 1, f"composited over the arrange view: rc {s.get('rc')}, linked {s.get('linked')}")
        # zoom REAPER's view 2x around its start: the overlay follows (a redraw), to the new place
        ctx.do(w, "local a, z = reaper.GetSet_ArrangeView2(P, false, 0, 0, 0, 0); reaper.GetSet_ArrangeView2(P, true, 0, 0, a, a + (z - a) / 2); return LV.out(true)")
        sleep(1)
        got2 = shown(st(ctx, w), new) or {}
        want2 = where(ctx, w, "V", 2, 0.25)
        ctx.note(f"after a 2x zoom: overlay ({got2.get('x')}, {got2.get('y')}), REAPER ({want2[0]:.1f}, {want2[1]:.1f})")
        ctx.check(got2 and abs(got2["x"] - want2[0]) <= 2 and abs(got2["y"] - want2[1]) <= 2, "the overlay didn't follow the zoom")
        ctx.do(w, "local a, z = reaper.GetSet_ArrangeView2(P, false, 0, 0, 0, 0); reaper.GetSet_ArrangeView2(P, true, 0, 0, a, a + (z - a) * 2); return LV.out(true)")
        p.no_errors()


@scenario("o2 a stroke made through the overlay shows in the web Draw and on the other computer", "rt-draw3 2", needs=("l",), wants=("d",))
def overlay_to_web(ctx):
    w = solo(ctx)
    _song(ctx, w)
    start(ctx, w)
    oid = oid_of(ctx, w, "V")
    a, z = where(ctx, w, "V", 1, 0.5), where(ctx, w, "V", 3, 0.5)
    prev = st(ctx, w).get("injected")
    ctx.do(w, f"""reaper.SetExtState("{SEC}", "draw inject", {lua_str(json.dumps({"kind": "line", "pts": [[a[0], a[1]], [z[0], z[1]]], "color": 0xB8FF3DFF}))}, false)
return LV.out(true)""")
    inj = ctx.wait("the overlay's answer", lambda: (lambda j: j if j and j != prev else None)(st(ctx, w).get("injected")), timeout=15, every=0.5)
    ctx.check(inj.get("id"), f"the overlay refused the stroke: {inj}")
    i = inj["id"]
    ctx.cleanups.append(lambda: remove(ctx, w, [i]))
    f = files(ctx, w).get(i) or {}
    ctx.note(f"kept as {i}.json: kind {f.get('kind')} points {f.get('points')} colour {f.get('color')}")
    pts = f.get("points") or []
    ctx.check(f.get("kind") == "line" and len(pts) == 2 and all(q[1] == oid for q in pts), f"the file: {f}")
    secs_per_px = ctx.do(w, "local arr = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000); local _, cw = reaper.JS_Window_GetClientSize(arr); local a, z = reaper.GetSet_ArrangeView2(P, false, 0, 0, 0, 0); return LV.out((z - a) / cw)")
    ctx.check(abs(pts[0][0] - 1) <= 2 * secs_per_px and abs(pts[1][0] - 3) <= 2 * secs_per_px and abs(pts[0][2] - 0.5) <= 0.05, f"not at 1 s and 3 s, halfway down V: {pts}")
    with page(ctx, w, "project/arrange") as p:
        d = p.wait("the stroke in the web Draw's topic", "(i) => ((ssDrawLayer.topic || {}).list || []).find((d) => d.id === i)", i, timeout=20)
        ctx.note(f"web topic: k {d.get('k')} c {d.get('c')} o {d.get('o')} p {d.get('p')}")
        ctx.check(d.get("k") == "line" and d.get("c") == "#b8ff3d" and d.get("o") == [oid], f"the web reads it as drawn: {d}")
        p.no_errors()
    o = other(ctx, w)
    if o:
        ctx.wait(f"the file on {NAMES[o]}", lambda: i in files(ctx, o), timeout=60, every=1)
        start(ctx, o)
        got = ctx.wait(f"the stroke in {NAMES[o]}'s overlay", lambda: shown(st(ctx, o), i), timeout=20, every=1)
        want = where(ctx, o, "V", pts[0][0], pts[0][2])
        ctx.note(f"{NAMES[o]}'s overlay draws it from ({got['x']}, {got['y']}); its REAPER puts that at ({want[0]:.1f}, {want[1]:.1f})")
        ctx.check(abs(got["x"] - want[0]) <= 2 and abs(got["y"] - want[1]) <= 2, f"{NAMES[o]}'s overlay place {got} isn't its REAPER's {want[:2]}")


@scenario("o3 the overlay's cost per pass: idle, and while the view zooms", "rt-draw3 perf", needs=("l",), wants=("d",))
def cost(ctx):
    w = solo(ctx)
    _song(ctx, w)
    start(ctx, w)
    # (something to redraw: a long pen stroke across V, given in client pixels; without it the zoom measured an empty room)
    pts = [where(ctx, w, "V", t / 4, 0.3 + 0.4 * (k % 2)) for k, t in enumerate(range(0, 40))]
    prev = st(ctx, w).get("injected")
    ctx.do(w, f"""reaper.SetExtState("{SEC}", "draw inject", {lua_str(json.dumps({"kind": "pen", "pts": [[q[0], q[1]] for q in pts]}))}, false)
return LV.out(true)""")
    inj = ctx.wait("the overlay's answer", lambda: (lambda j: j if j and j != prev else None)(st(ctx, w).get("injected")), timeout=15, every=0.5)
    ctx.check(inj.get("id"), f"the overlay refused the stroke: {inj}")
    ctx.cleanups.append(lambda: remove(ctx, w, [inj["id"]]))
    ctx.wait("the stroke drawn", lambda: st(ctx, w).get("linked") and shown(st(ctx, w), inj["id"]), timeout=15, every=0.5)
    sleep(3)
    s = st(ctx, w)
    c = s.get("cost") or {}
    ctx.note(f"idle: {c.get('avg_ms', 0):.3f} ms a pass on average, {c.get('max_ms', 0):.3f} ms at most, {c.get('passes')} passes, {c.get('redraws')} redraws, {s.get('n')} drawings shown")
    ctx.check(c.get("redraws", 1) == 0, f"redrew while nothing changed: {c}")
    ctx.check(c.get("avg_ms", 99) < 2, f"an idle pass costs {c.get('avg_ms')} ms (StudioSync's whole budget is 16)")
    worst = 0
    for k in range(6):
        ctx.do(w, f"local a, z = reaper.GetSet_ArrangeView2(P, false, 0, 0, 0, 0); reaper.GetSet_ArrangeView2(P, true, 0, 0, a, a + (z - a) * {0.8 if k % 2 == 0 else 1.25}); return LV.out(true)")
        sleep(0.4)
        c = st(ctx, w).get("cost") or {}
        worst = max(worst, c.get("max_ms", 0))
    ctx.note(f"zooming: the slowest pass {worst:.2f} ms (a redraw of every drawing on screen)")
    ctx.check(worst < 16, f"a zoom's redraw took {worst:.1f} ms, over StudioSync's 16 ms budget")


@scenario("o4 drawing mode holds the arrange view's clicks, and gives them back", "rt-draw3 mouse", needs=("l",))
def mouse(ctx):
    w = solo(ctx)
    _song(ctx, w)
    start(ctx, w)
    probe = """local arr = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000)
local ok, n, list = pcall(reaper.JS_WindowMessage_ListIntercepts, arr)
return LV.out(ok and list or "")"""
    ctx.do(w, f'reaper.SetExtState("{SEC}", "draw on", "1", false) return LV.out(true)')
    held = ctx.wait("the overlay drawing", lambda: st(ctx, w).get("drawing") and ctx.do(w, probe), timeout=10, every=0.5)
    ctx.note(f"while drawing, the arrange view's intercepts: {held}")
    ctx.check("WM_LBUTTONDOWN" in held and ("WM_MOUSEMOVE" in held or "WM_MOUSEFIRST" in held), f"the clicks aren't held: {held}")
    ctx.check("WM_MOUSEWHEEL" not in held, "the wheel is held (REAPER should still zoom and scroll)")
    ctx.do(w, f'reaper.DeleteExtState("{SEC}", "draw on", false) return LV.out(true)')
    ctx.wait("drawing off", lambda: not st(ctx, w).get("drawing"), timeout=10, every=0.5)
    sleep(1)
    after = ctx.do(w, probe)
    ctx.check("WM_LBUTTONDOWN" not in (after or ""), f"the clicks weren't given back: {after}")
