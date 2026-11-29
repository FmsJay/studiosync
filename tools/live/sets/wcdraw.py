"""rt-webchecks 2: drawing on the web pages (docs/rt/rt-draw2.md's ten checks) on a real REAPER (headless Chrome, fake devices; sets/_web.py):
Line, Box and Highlighter dragged with the mouse on the Project page, each read back as the drawing file the panel keeps; Undo, Redo and the
Eraser; the Mixer page's own pile; History's "Drawings on the Mixer" row; Undo after Live sync restarts. Single-computer parts:
`--on l --song "WC Checks"`; the two-computer parts (the other computer's page, an admin's Eraser): `--on d,l`. The phone's (6), the screen
share's (7, 8) and the panel's own look (1's second half) are not here: see docs/rt/rt-webchecks.md."""
import json, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, add, sleep
from sets._web import page, pages, wsetup

SONG = "WC Checks"
setup = wsetup
YELLOW, PINK = "#fff04d", "#ff3dd8"


def solo(ctx):
    return "l" if "l" in ctx.on else ctx.on[0]


def files(ctx, w):
    """The room's drawing files on w: { id: the file's table } (rooms/main/drawings, the panel's folder)."""
    r = ctx.do(w, """
local band = LV.lib()
local dir = require("webdraw").dir(band.settings(), { song = SONG, room = "main" })
local o = {}
for _, f in ipairs(band.files(dir, ".json")) do
  local j = band.read_json(dir .. "/" .. f)
  if j then j.valid = require("webdraw").valid(j); o[f:gsub("%.json$", "")] = j end
end
return LV.out(o)""")
    return r if isinstance(r, dict) else {}


def clear_mine(ctx, w):
    """Every drawing of this computer's user in the room taken away, as the page's Clear mine does (the topic's own action)."""
    return ctx.do(w, """
local band = LV.lib()
local cfg, b = band.settings(), { song = SONG, room = "main" }
local wd = require("webdraw")
local ids = {}
for id, d in pairs((function() local o = {}; local dir = wd.dir(cfg, b); for _, f in ipairs(band.files(dir, ".json")) do local j = band.read_json(dir .. "/" .. f); if j and j.user == cfg.user then o[f:gsub("%.json$", "")] = j end end; return o end)()) do ids[#ids + 1] = id end
for _, id in ipairs(ids) do os.remove(wd.dir(cfg, b) .. "/" .. id .. ".json") end
return LV.out(#ids)""")


def fresh(p):
    """Clear mine from the page (the topic's own action, as the confirmed button sends it): none of this user's drawings left in the room,
    Undo's and Redo's piles started afresh."""
    p.wait("the draw topic", "() => !!ssDrawLayer.topic", timeout=20)
    p.act("draw", {"clear": "mine"})
    p.wait("none of mine left", "() => { const D = ssDrawLayer.topic; return D && !(D.list || []).some((d) => d.u === D.me); }", timeout=20)


def topic_list(p):
    return p.ev("() => ((ssDrawLayer.topic || {}).list || []).map((d) => ({ id: d.id, u: d.u, k: d.k, c: d.c, v: d.v || null }))")


def un(p):
    return p.ev("() => (ssDrawLayer.topic || {}).un || []")


def lane_of(p, ctx, short):
    return p.wait(f"{short} on the page", "(n) => { const h = ssDaw.head; if (!h) return null; const i = h.tracks.findIndex((t) => t.n === n); return i >= 0 ? i + 1 : null; }",
                  T(ctx, short)) - 1


def at(p, lane, t, d=0.5):
    """Page coordinates of time t, a place d down lane's track (0 top, 1 foot) on the Project page."""
    return p.ev("([lane, t, d]) => { const b = document.querySelector('#song .dcv').getBoundingClientRect(), V = ssDaw.view();"
                " return [b.left + ssDaw.xOf(t), b.top + ssDaw.laneY(lane) + V.LANE * d]; }", [lane, t, d])


def drag(p, a, z, steps=12):
    m = p.pg.mouse
    m.move(*a)
    m.down()
    for i in range(1, steps + 1):
        m.move(a[0] + (z[0] - a[0]) * i / steps, a[1] + (z[1] - a[1]) * i / steps)
    m.up()


def tool(p, label, surface="#song"):
    p.pg.locator(f"{surface} .drtools button:visible", has_text=label).first.click()


def colour(p, c, surface="#song"):
    p.pg.locator(f"{surface} .drtools .drswatch[aria-label='Colour {c}']:visible").first.click()


def draw_on(p, surface="#song"):
    p.pg.locator(f"{surface} .drbar button:visible", has_text="Draw").first.click()
    p.wait("the tools", f"() => [...document.querySelectorAll('{surface} .drtools')].some((t) => !t.hidden && t.offsetParent !== null)")


def new_ids(before, now):
    return [i for i in now if i not in before]


def wait_files(ctx, w, what, fn, timeout=15):
    return ctx.wait(what, lambda: fn(files(ctx, w)), timeout=timeout, every=0.5)


def _three(ctx, w, p):
    """Line (yellow), Box (pink) and a Highlighter stroke dragged over track V on the Project page. -> their ids in drawing order."""
    lv = lane_of(p, ctx, "V")
    p.pg.click("#song .dfit")
    draw_on(p)
    ids = []
    for label, c, a, z, kind in (("Line", YELLOW, (1, 0.3), (3, 0.7), "line"), ("Box", PINK, (4, 0.2), (6, 0.8), "box"), ("Highlighter", YELLOW, (7, 0.5), (9, 0.5), "marker")):
        tool(p, label)
        colour(p, c)
        before = set(files(ctx, w))
        drag(p, at(p, lv, *a), at(p, lv, *z))
        got = wait_files(ctx, w, f"the {label}'s file", lambda f: (lambda n: n[0] if len(n) == 1 else None)(new_ids(before, f)))
        ids.append(got)
        d = files(ctx, w)[got]
        ctx.note(f"{label}: file {got}.json kind {d.get('kind')} points {len(d.get('points') or [])} colour {d.get('color')} size {d.get('size')} valid {d.get('valid')}")
        ctx.check(d.get("kind") == kind and d.get("valid"), f"the {label}'s file: {d}")
        want = (int(c[1:], 16) << 8) | 0xFF
        ctx.check(d.get("color") == want, f"the {label}'s colour {d.get('color')} (want {want}, {c})")
        if kind in ("line", "box"):
            ctx.check(len(d["points"]) == 2, f"a {label} keeps its two ends: {len(d['points'])} points")
        else:
            ctx.check(len(d["points"]) >= 3, f"a Highlighter keeps every point of the drag: {len(d['points'])}")
        oid = d["points"][0][1]
        ctx.check(all(pt[1] == oid for pt in d["points"]), f"the {label}'s points aren't all on one track: {d['points']}")
    return ids


def _song(ctx, w):
    add(ctx, w, "V", "G")
    ctx.do(w, f"LV.midi_item(P, {lua_str(T(ctx, 'V'))}, 0, 10) return LV.out(true)")
    ctx.quiet()


@scenario("d1 Line, Box, Highlighter from the page", "rt-draw2 1", needs=("l",), wants=("d",))
def three_kinds(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: clear_mine(ctx, w))
    clear_mine(ctx, w)
    _song(ctx, w)
    with page(ctx, w, "project/arrange") as p:
        fresh(p)
        ids = _three(ctx, w, p)
        p.wait("all three in the topic", "(ids) => ids.every((i) => ((ssDrawLayer.topic || {}).list || []).some((d) => d.id === i))", ids)
        p.shot("draw-three")
        if "d" in ctx.on and w != "d":
            t0 = time.time()
            ctx.wait("the three files on the desktop", lambda: all(i in files(ctx, "d") for i in ids), timeout=60, every=1)
            ctx.note(f"on the desktop's disk {time.time() - t0:.1f} s after the last")
        p.no_errors()
    if "d" in ctx.on and w != "d":
        with page(ctx, "d", "project/arrange") as q:
            q.wait("the three on the desktop's page", "(ids) => ids.every((i) => ((ssDrawLayer.topic || {}).list || []).some((d) => d.id === i))", ids, timeout=20)
            q.no_errors()


@scenario("d2 Undo, Redo, a new drawing greys Redo; the Eraser", "rt-draw2 2, 3", needs=("l",), wants=("d",))
def undo_redo(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: clear_mine(ctx, w))
    clear_mine(ctx, w)
    _song(ctx, w)
    with page(ctx, w, "project/arrange") as p:
        fresh(p)
        ids = _three(ctx, w, p)
        p.wait("Undo on", "() => ((ssDrawLayer.topic || {}).un || [])[0]")
        times = {i: files(ctx, w)[i]["time"] for i in ids}
        # Undo three times: newest first
        for k in range(3):
            gone = ids[2 - k]
            p.pg.locator("#song .drtools button", has_text="Undo").first.click()
            wait_files(ctx, w, f"Undo {k + 1} to take {gone}", lambda f, g=gone: g not in f)
        ctx.check(not set(ids) & set(files(ctx, w)), "three Undos left one")
        p.wait("Undo greyed, Redo on", "() => { const u = (ssDrawLayer.topic || {}).un || []; return !u[0] && u[1]; }")
        # Redo twice: the Line and the Box come back (new files, their first time kept)
        back = []
        for k in range(2):
            before = set(files(ctx, w))
            p.pg.locator("#song .drtools button", has_text="Redo").first.click()
            back.append(wait_files(ctx, w, f"Redo {k + 1}", lambda f, b=before: (lambda n: n[0] if len(n) == 1 else None)(new_ids(b, f))))
        kinds = [files(ctx, w)[i]["kind"] for i in back]
        ctx.check(kinds == ["line", "box"], f"Redo brought back {kinds} (want line, box)")
        ctx.check([files(ctx, w)[i]["time"] for i in back] == [times[ids[0]], times[ids[1]]], "a put-back drawing doesn't keep the time it was first drawn")
        if "d" in ctx.on and w != "d":
            ctx.wait("the desktop's disk the same", lambda: set(i for i, d in files(ctx, "d").items() if d.get("user") == "James-Laptop") == set(back), timeout=60, every=1)
        # a new drawing empties Redo
        p.wait("Redo on", "() => ((ssDrawLayer.topic || {}).un || [])[1]")
        lv = lane_of(p, ctx, "V")
        tool(p, "Line")
        before = set(files(ctx, w))
        drag(p, at(p, lv, 2, 0.2), at(p, lv, 8, 0.2))
        newest = wait_files(ctx, w, "the new Line", lambda f: (lambda n: n[0] if len(n) == 1 else None)(new_ids(before, f)))
        p.wait("Redo greyed", "() => !((ssDrawLayer.topic || {}).un || [])[1]")
        ctx.check(p.ev("() => [...document.querySelectorAll('#song .drtools button')].find((b) => b.textContent === 'Redo').disabled"), "the Redo button isn't greyed")
        # the Eraser on your own, then Undo brings it back
        tool(p, "Eraser")
        a, z = at(p, lv, 2, 0.2), at(p, lv, 8, 0.2)
        p.pg.mouse.click((a[0] + z[0]) / 2, a[1])
        wait_files(ctx, w, "the erased Line gone", lambda f: newest not in f)
        before = set(files(ctx, w))
        p.pg.locator("#song .drtools button", has_text="Undo").first.click()
        back2 = wait_files(ctx, w, "Undo to bring the erased Line back", lambda f: (lambda n: n[0] if len(n) == 1 else None)(new_ids(before, f)))
        ctx.check(files(ctx, w)[back2]["kind"] == "line", "Undo after the Eraser brought back something else")
        p.no_errors()


@scenario("d5 the Mixer page's own Undo and Redo", "rt-draw2 5", needs=("l",))
def mixer_pile(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: clear_mine(ctx, w))
    clear_mine(ctx, w)
    _song(ctx, w)
    with page(ctx, w, "project/arrange") as p:
        fresh(p)
        ids = _three(ctx, w, p)[:1]
        p.go("project/mixer")
        p.wait("the strips with their tracks", "(n) => [...document.querySelectorAll('.mxstrip[data-o]')].length >= 2", None, timeout=20)
        draw_on(p, "body")
        tool(p, "Box", "body")
        s = p.ev("() => { const e = document.querySelectorAll('.mxstrip[data-o]')[0].getBoundingClientRect(); return [e.left + e.width * 0.2, e.top + e.height * 0.3, e.left + e.width * 0.8, e.top + e.height * 0.6]; }")
        before = set(files(ctx, w))
        drag(p, (s[0], s[1]), (s[2], s[3]))
        mb = wait_files(ctx, w, "the Mixer Box's file", lambda f: (lambda n: n[0] if len(n) == 1 else None)(new_ids(before, f)))
        d = files(ctx, w)[mb]
        ctx.note(f"Mixer box: {mb}.json view {d.get('view')} kind {d.get('kind')} points {d.get('points')}")
        ctx.check(d.get("view") == "mixer" and d.get("kind") == "box" and d.get("valid"), f"the Mixer Box's file: {d}")
        p.pg.locator(".drtools button:visible", has_text="Undo").first.click()
        wait_files(ctx, w, "the Mixer's Undo to take the Box", lambda f: mb not in f)
        ctx.check(all(i in files(ctx, w) for i in ids), "the Mixer's Undo took a Project page drawing")
        before = set(files(ctx, w))
        p.pg.locator(".drtools button:visible", has_text="Redo").first.click()
        wait_files(ctx, w, "Redo to bring the Box back", lambda f: any(f[i].get("view") == "mixer" for i in new_ids(before, f)))
        p.no_errors()


@scenario("d9 History: Drawings on the Mixer row", "rt-draw2 9", needs=("l",))
def history_row(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: clear_mine(ctx, w))
    clear_mine(ctx, w)
    _song(ctx, w)
    with page(ctx, w, "project/mixer") as p:
        fresh(p)
        p.wait("the strips with their tracks", "() => [...document.querySelectorAll('.mxstrip[data-o]')].length >= 2", timeout=20)
        draw_on(p, "body")
        tool(p, "Box", "body")
        s = p.ev("() => { const e = document.querySelectorAll('.mxstrip[data-o]')[0].getBoundingClientRect(); return [e.left + e.width * 0.2, e.top + e.height * 0.3, e.left + e.width * 0.8, e.top + e.height * 0.6]; }")
        before = set(files(ctx, w))
        drag(p, (s[0], s[1]), (s[2], s[3]))
        wait_files(ctx, w, "the Mixer Box's file", lambda f: len(new_ids(before, f)) == 1)
        p.go("history/playback")
        row = p.wait("the Drawings on the Mixer row", "() => { const b = document.querySelector('.drhist'); return b && !b.hidden && b.offsetParent !== null ? b.textContent : null; }", timeout=30)
        ctx.note(f"History shows the row: {row!r}")
        p.shot("history-mixer-row")
        # scrub to the first frame (before the Box was drawn): the row stays (the room has Mixer drawings), but the Box isn't drawn on it then
        first = p.ev("() => { const r = ssHistory.range; r.value = '0'; r.dispatchEvent(new Event('input')); const q = ssHistory.point(); return q && q.when; }")
        ctx.note(f"first frame: {first}")
        # untick Drawings (the Project and Mixer pages' tick: this computer's own choice): the row goes from History
        p.go("project/mixer")
        p.pg.locator("label.drshow:visible input").first.uncheck()
        p.go("history/playback")
        p.wait("the row gone", "() => { const r = ssHistory.range; r.value = r.max; r.dispatchEvent(new Event('input')); const b = document.querySelector('.drhist'); return !b || b.hidden || b.offsetParent === null; }", timeout=10)
        p.go("project/mixer")
        p.pg.locator("label.drshow:visible input").first.check()
        p.no_errors()


@scenario("d10 Undo after Live sync starts again", "rt-draw2 10", needs=("l",))
def after_restart(ctx):
    """Live sync started again (the song's tab closed without saving and opened again, as the panel's Projects page does): Undo's piles were
    in its memory, so Undo takes your newest drawing on that view."""
    w = solo(ctx)
    ctx.cleanups.append(lambda: clear_mine(ctx, w))
    clear_mine(ctx, w)
    _song(ctx, w)
    with page(ctx, w, "project/arrange") as p:
        fresh(p)
        ids = _three(ctx, w, p)
    marks = ctx.log_marks([w])
    r = ctx.raw(w, "return LV.out({ LV.close_song(SONG), (function() LV.use_studio(); LV.close_empty(); return LV.open_song(SONG) end)() })", 120)
    ctx.note(f"the song closed and opened again: {r}")
    ctx.wait("Live sync running again", lambda: ctx.do(w, "return LV.out(LV.live_running(P))"), timeout=60, every=2)
    sleep(5)
    with page(ctx, w, "project/arrange") as p:
        p.wait("Undo on", "() => ((ssDrawLayer.topic || {}).un || [])[0]", timeout=30)
        draw_on(p)
        p.pg.locator("#song .drtools button", has_text="Undo").first.click()
        wait_files(ctx, w, "Undo to take the newest (the Highlighter)", lambda f: ids[2] not in f)
        ctx.check(ids[0] in files(ctx, w) and ids[1] in files(ctx, w), "Undo took more than the newest")
        p.no_errors()
    log = [l for l in ctx.log_since(w, marks) if "error" in l.lower() or "draw" in l.lower()]
    ctx.note(f"log lines about drawing or errors since: {log[-5:]}")


# ---- two computers ----

@scenario("d4 the other computer's Undo: only its own; an admin's Eraser", "rt-draw2 4", needs=("d", "l"))
def bandmate_undo(ctx):
    """The desktop draws a Box. The laptop's page: Undo greyed (nothing of the laptop's user); the laptop draws a Line, Undo takes only that.
    The desktop (the studio's owner: an admin) erases one of the laptop's drawings, then presses Undo: it stays gone and nothing of the
    desktop's own is taken."""
    ctx.cleanups.append(lambda: clear_mine(ctx, "d"))
    ctx.cleanups.append(lambda: clear_mine(ctx, "l"))
    clear_mine(ctx, "d")
    clear_mine(ctx, "l")
    _song(ctx, "l")
    with pages(ctx, ["d", "l"], "project/arrange") as ps:
        D, L = ps["d"], ps["l"]
        fresh(D)
        fresh(L)
        lv_d = lane_of(D, ctx, "V")
        D.pg.click("#song .dfit")
        draw_on(D)
        tool(D, "Box")
        before = set(files(ctx, "d"))
        drag(D, at(D, lv_d, 4, 0.2), at(D, lv_d, 6, 0.8))
        dbox = wait_files(ctx, "d", "the desktop's Box", lambda f: (lambda n: n[0] if len(n) == 1 else None)(new_ids(before, f)))
        L.wait("the desktop's Box on the laptop's page", "(i) => ((ssDrawLayer.topic || {}).list || []).some((d) => d.id === i)", dbox, timeout=20)
        ctx.check(not un(L)[0:1] or not un(L)[0], f"the laptop's Undo isn't greyed with nothing of its own: {un(L)}")
        lv_l = lane_of(L, ctx, "V")
        L.pg.click("#song .dfit")
        draw_on(L)
        tool(L, "Line")
        before = set(files(ctx, "l"))
        drag(L, at(L, lv_l, 1, 0.5), at(L, lv_l, 3, 0.5))
        lline = wait_files(ctx, "l", "the laptop's Line", lambda f: (lambda n: n[0] if len(n) == 1 else None)(new_ids(before, f)))
        L.wait("Undo on", "() => ((ssDrawLayer.topic || {}).un || [])[0]")
        L.pg.locator("#song .drtools button", has_text="Undo").first.click()
        wait_files(ctx, "l", "the laptop's Undo to take its Line", lambda f: lline not in f)
        ctx.check(dbox in files(ctx, "l"), "the laptop's Undo took the desktop's Box")
        # the laptop draws again; the desktop (admin) erases it, then Undo: it stays gone, the desktop's Box stays
        before = set(files(ctx, "l"))
        drag(L, at(L, lv_l, 7, 0.5), at(L, lv_l, 9, 0.5))
        lline2 = wait_files(ctx, "l", "the laptop's second Line", lambda f: (lambda n: n[0] if len(n) == 1 else None)(new_ids(before, f)))
        D.wait("the laptop's Line on the desktop's page", "(i) => ((ssDrawLayer.topic || {}).list || []).some((d) => d.id === i)", lline2, timeout=20)
        tool(D, "Eraser")
        a, z = at(D, lv_d, 7, 0.5), at(D, lv_d, 9, 0.5)
        D.pg.mouse.click((a[0] + z[0]) / 2, a[1])
        ctx.wait("the laptop's Line gone on both", lambda: lline2 not in files(ctx, "d") and lline2 not in files(ctx, "l"), timeout=60, every=1)
        D.pg.locator("#song .drtools button", has_text="Undo").first.click()
        sleep(4)
        ctx.check(lline2 not in files(ctx, "d"), "the admin's Undo put the laptop's erased Line back (an admin's Eraser on another's drawing isn't a step)")
        ctx.wait("the desktop's Undo to take its own Box instead", lambda: dbox not in files(ctx, "d"), timeout=20, every=1)
        for q in ps.values():
            q.no_errors()
