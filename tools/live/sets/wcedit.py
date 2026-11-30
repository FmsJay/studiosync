"""rt-webchecks 4: editing from the web Project page (move, trim, split, mute, colour items; markers and regions; the same permission rules
as REAPER), on the real page of a real REAPER (headless Chrome, fake devices; sets/_web.py). The edit list is the Project page edits'
"Check in REAPER" in docs/realtime-roadmap.md (commit 68cc8d7, rt-dawedit). Single-computer parts run on the laptop alone
(`--on l --song "WC Checks"`); the two-computer parts need the desktop with it (`--on d,l`)."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, names, add, order, sleep, ask_of, answer, ss_undo
from sets._web import page, pages, wsetup

SONG = "WC Checks"
setup = wsetup
SETTLE = 17  # past presence.HOLD (15 s): a bandmate's edit to what you just changed is put back by design


def solo(ctx):
    """The computer whose page edits in a single-computer scenario: the laptop when it's in the run."""
    return "l" if "l" in ctx.on else ctx.on[0]


def items(ctx, w, short):
    st = ctx.state(w)
    for t in st["tracks"]:
        if t["name"] == T(ctx, short):
            return t["items"]
    return None


def item_props(ctx, w, short, i=0):
    return ctx.do(w, f"""
local t = LV.track(P, {lua_str(T(ctx, short))}); local it = t and reaper.GetTrackMediaItem(t, {i})
if not it then return LV.out(false) end
return LV.out({{ p = reaper.GetMediaItemInfo_Value(it, "D_POSITION"), l = reaper.GetMediaItemInfo_Value(it, "D_LENGTH"),
  m = reaper.GetMediaItemInfo_Value(it, "B_MUTE"), c = reaper.GetMediaItemInfo_Value(it, "I_CUSTOMCOLOR"), n = reaper.CountTrackMediaItems(t) }})""")


def undo_top(ctx, w):
    return ctx.do(w, "return LV.out(reaper.Undo_CanUndo2(P) or '')")


def markers(ctx, w):
    return ctx.do(w, """
local o, i = {}, 0
while true do
  local n, rgn, pos, rend, name, num = reaper.EnumProjectMarkers3(P, i)
  if n == 0 then break end
  o[#o + 1] = { r = rgn, p = math.floor(pos * 1000 + 0.5) / 1000, e = rgn and math.floor(rend * 1000 + 0.5) / 1000 or nil, n = name, i = num }
  i = i + 1
end
return LV.out(o)""")


def clear_markers(ctx, w):
    """Every marker and region of the test song taken away (the song is this set's own scratch song)."""
    return ctx.do(w, """
local n = 0
LV.block(P, "Remove markers (live check clean-up)", function()
  for i = reaper.CountProjectMarkers(P) - 1, 0, -1 do
    local _, rgn, _, _, name, num = reaper.EnumProjectMarkers3(P, i)
    if not name:find("^%[") then reaper.DeleteProjectMarker(P, num, rgn); n = n + 1 end
  end
end)
return LV.out(n)""")


def set_cursor(ctx, w, t):
    ctx.do(w, f"reaper.SetEditCurPos2(P, {t}, false, false) return LV.out(true)")


# ---- the page: where things are on the canvas (window.ssDaw's own geometry) ----

def lane_of(p, ctx, short):
    return p.wait(f"{short} on the page", "(n) => { const h = ssDaw.head; if (!h) return null; const i = h.tracks.findIndex((t) => t.n === n); return i >= 0 ? i + 1 : null; }",
                  T(ctx, short)) - 1


def item_xy(p, lane, idx=0, where="mid", dy=0.5):
    """Page coordinates of a point on the page's item: its middle, or just inside its start or end edge."""
    r = p.ev("""([lane, idx, where, dy]) => {
      const it = (ssDaw.lanes[lane] || [])[idx]; if (!it) return null;
      const b = document.querySelector('.dcv').getBoundingClientRect();
      const t = where === 'start' ? it.p : where === 'end' ? it.p + it.l : it.p + it.l / 2;
      const dx = where === 'start' ? 2 : where === 'end' ? -2 : 0;
      return { x: b.left + ssDaw.xOf(t) + dx, y: b.top + ssDaw.laneY(lane) + ssDaw.laneH(lane) * dy, pps: ssDaw.view().pps, p: it.p, l: it.l };
    }""", [lane, idx, where, dy])
    if not r:
        raise Fail(f"no item {idx} in lane {lane} on the page")
    return r


def lane_y(p, lane):
    return p.ev("(lane) => document.querySelector('.dcv').getBoundingClientRect().top + ssDaw.laneY(lane) + ssDaw.laneH(lane) / 2", lane)


def time_x(p, t):
    return p.ev("(t) => document.querySelector('.dcv').getBoundingClientRect().left + ssDaw.xOf(t)", t)


def ruler_y(p, region=False):
    return p.ev("(r) => document.querySelector('.dcv').getBoundingClientRect().top + (r ? 24 : 26)", region)


def drag(p, x0, y0, x1, y1):
    m = p.pg.mouse
    m.move(x0, y0)
    m.down()
    m.move(x0 + (x1 - x0) * 0.2, y0 + (y1 - y0) * 0.2, steps=4)
    m.move(x1, y1, steps=10)
    m.up()


def click(p, x, y):
    p.pg.mouse.click(x, y)


def undo_split(ctx, w, press, what):
    """After the page's split of B's 4.5-7 item at 6.0: `press` (an Undo) leaves B's one item 4.5-7 again, and nothing else changed."""
    marks = ctx.log_marks([w])
    press()
    try:
        ctx.wait("the split undone", lambda: sorted((i["pos"], i["len"]) for i in (items(ctx, w, "B") or [])) == [(4.5, 2.5)], timeout=12, every=0.5)
    except Fail:
        sleep(3)
        raise Fail(f"{what} didn't take back just the split: A {[(i['pos'], i['len']) for i in items(ctx, w, 'A') or []]}, "
                   f"B {[(i['pos'], i['len']) for i in items(ctx, w, 'B') or []]} (want B [(4.5, 2.5)]), undo top now {undo_top(ctx, w)!r}; "
                   f"log: {[l[:160] for l in ctx.log_since(w, marks)][-6:]}")
    ctx.note(f"{what} took the split back in one step: " + "; ".join(l[9:120] for l in ctx.log_since(w, marks)[-3:]))


def edit_mode(p):
    p.pg.click("#song .dme")
    p.wait("Edit on", "() => ssDaw.editing()")
    p.pg.click("#song .dfit")


def said(p):
    return p.ev("() => (document.querySelector('#song .dmsg') || {}).textContent || ''")


def last_reply(p):
    return p.topic("dawedit")


def _song(ctx, w):
    add(ctx, w, "A", "B")
    ctx.do(w, f"LV.midi_item(P, {lua_str(T(ctx, 'A'))}, 2.0, 4.0) return LV.out(true)")
    ctx.quiet()


@scenario("e1 move, trim, split from the page", "dawedit: move, trim, split", needs=("l",), wants=("d",))
def move_trim_split(ctx):
    w = solo(ctx)
    _song(ctx, w)
    with page(ctx, w, "project/arrange") as p:
        edit_mode(p)
        la, lb = lane_of(p, ctx, "A"), lane_of(p, ctx, "B")
        p.wait("A's item on the page", "(l) => (ssDaw.lanes[l] || []).length === 1", la)
        grid = p.ev("() => ssDaw.head && [ssDaw.head.snap, ssDaw.head.grid]")
        ctx.note(f"snap and grid on the page: {grid}")
        # move: two seconds right and down onto B
        a = item_xy(p, la)
        drag(p, a["x"], a["y"], a["x"] + 2.0 * a["pps"], lane_y(p, lb))
        ctx.wait("the item on B at 4.0 in REAPER", lambda: (items(ctx, w, "B") or [{}])[0].get("pos") == 4.0 and items(ctx, w, "A") == [], timeout=15, every=0.5)
        top = undo_top(ctx, w)
        ctx.check(top == "StudioSync web page: move item", f"REAPER's undo top after the move: {top!r}")
        ctx.note(f"moved: B {items(ctx, w, 'B')}; undo top {top!r}")
        # trim the end a second shorter, then the start half a second in
        p.wait("the item on B on the page", "(l) => (ssDaw.lanes[l] || []).length === 1 && Math.abs(ssDaw.lanes[l][0].p - 4) < 0.01", lb)
        e = item_xy(p, lb, where="end")
        drag(p, e["x"], e["y"], e["x"] - 1.0 * e["pps"], e["y"])
        ctx.wait("the end trimmed to 7.0", lambda: (lambda q: q and abs(q["p"] + q["l"] - 7.0) < 0.002 and abs(q["p"] - 4.0) < 0.002)(item_props(ctx, w, "B")), timeout=15, every=0.5)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: trim item end", f"undo top: {undo_top(ctx, w)!r}")
        p.wait("the trimmed item on the page", "(l) => Math.abs(ssDaw.lanes[l][0].l - 3) < 0.01", lb)
        s = item_xy(p, lb, where="start")
        drag(p, s["x"], s["y"], s["x"] + 0.5 * s["pps"], s["y"])
        ctx.wait("the start trimmed to 4.5", lambda: (lambda q: q and abs(q["p"] - 4.5) < 0.002 and abs(q["p"] + q["l"] - 7.0) < 0.002)(item_props(ctx, w, "B")), timeout=15, every=0.5)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: trim item start", f"undo top: {undo_top(ctx, w)!r}")
        # split at the edit cursor (6.0)
        set_cursor(ctx, w, 6.0)
        p.wait("the cursor on the page", "() => ssDaw.cur && ssDaw.cur.me && Math.abs((ssDaw.cur.me.cur || 0) - 6) < 0.01")
        p.wait("the trimmed start on the page", "(l) => Math.abs(ssDaw.lanes[l][0].p - 4.5) < 0.01", lb)
        m = item_xy(p, lb)
        click(p, m["x"], m["y"])
        p.wait("the item selected", "() => !document.querySelector('#song .dedit button').disabled")
        p.pg.click("#song .dedit button:has-text('Split')")
        ctx.wait("two items on B: 4.5-6 and 6-7", lambda: sorted((i["pos"], i["len"]) for i in (items(ctx, w, "B") or [])) == [(4.5, 1.5), (6.0, 1.0)], timeout=15, every=0.5)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: split item", f"undo top: {undo_top(ctx, w)!r}")
        # one Undo (Ctrl+Z: StudioSync's Undo) takes the split back, and only the split
        undo_split(ctx, w, lambda: ss_undo(ctx, w), "StudioSync's Undo (Ctrl+Z)")
        if "d" in ctx.on and w != "d":
            ctx.wait("the desktop to have B's item at 4.5", lambda: sorted((i["pos"], i["len"]) for i in (items(ctx, "d", "B") or [])) == [(4.5, 2.5)], timeout=20, every=1)
        p.no_errors()


@scenario("e2 mute and colour from the page", "dawedit: mute, colour", needs=("l",), wants=("d",))
def mute_colour(ctx):
    w = solo(ctx)
    _song(ctx, w)
    with page(ctx, w, "project/arrange") as p:
        edit_mode(p)
        la = lane_of(p, ctx, "A")
        p.wait("A's item on the page", "(l) => (ssDaw.lanes[l] || []).length === 1", la)
        m = item_xy(p, la)
        click(p, m["x"], m["y"])
        p.wait("the item selected", "() => !document.querySelector('#song .dedit button').disabled")
        t0 = time.time()
        p.pg.click("#song .dedit button:has-text('Mute')")
        ctx.wait("the item muted in REAPER", lambda: item_props(ctx, w, "A")["m"] == 1, timeout=10, every=0.3)
        ctx.note(f"muted in REAPER {time.time() - t0:.1f} s after the click")
        ctx.check(undo_top(ctx, w) == "StudioSync web page: mute item", f"undo top: {undo_top(ctx, w)!r}")
        if "d" in ctx.on and w != "d":
            t0 = time.time()
            ctx.wait("the desktop's copy muted", lambda: item_props(ctx, "d", "A")["m"] == 1, timeout=20, every=0.5)
            ctx.note(f"muted on the desktop {time.time() - t0:.1f} s later")
        p.wait("the page's Unmute", "() => [...document.querySelectorAll('#song .dedit button')].some((b) => b.textContent === 'Unmute')")
        p.pg.click("#song .dedit button:has-text('Unmute')")
        ctx.wait("unmuted", lambda: item_props(ctx, w, "A")["m"] == 0, timeout=10, every=0.3)
        # a colour (the colour box's change, as picking one does), then No colour
        p.ev("() => { const c = document.querySelector('#song .ecol'); c.value = '#ff8800'; c.dispatchEvent(new Event('change')); }")
        want = ctx.do(w, "return LV.out(reaper.ColorToNative(255, 136, 0) | 0x1000000)")
        ctx.wait("the colour in REAPER", lambda: int(item_props(ctx, w, "A")["c"]) == want, timeout=10, every=0.3)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: item colour", f"undo top: {undo_top(ctx, w)!r}")
        if "d" in ctx.on and w != "d":
            ctx.wait("the desktop's copy coloured", lambda: int(item_props(ctx, "d", "A")["c"]) == want, timeout=20, every=0.5)
        p.wait("No colour enabled", "() => { const b = [...document.querySelectorAll('#song .dedit button')].find((b) => b.textContent === 'No colour'); return b && !b.disabled; }")
        p.pg.click("#song .dedit button:has-text('No colour')")
        ctx.wait("the colour gone", lambda: int(item_props(ctx, w, "A")["c"]) == 0, timeout=10, every=0.3)
        ss_undo(ctx, w)  # (Ctrl+Z: StudioSync's Undo)
        try:
            ctx.wait("Undo brings the colour back", lambda: (item_props(ctx, w, "A") or {}).get("c") == want, timeout=12, every=0.5)
        except Fail:
            raise Fail(f"one Undo of the page's No colour: A {[(i['pos'], i['len']) for i in items(ctx, w, 'A') or []]} {item_props(ctx, w, 'A')} (want the item with colour {want})")
        p.no_errors()


@scenario("e3 markers and regions from the page", "dawedit: markers, regions", needs=("l",), wants=("d",))
def markers_regions(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: clear_markers(ctx, w))
    clear_markers(ctx, w)
    _song(ctx, w)
    with page(ctx, w, "project/arrange") as p:
        edit_mode(p)
        set_cursor(ctx, w, 6.0)
        p.wait("the cursor on the page", "() => ssDaw.cur && ssDaw.cur.me && Math.abs((ssDaw.cur.me.cur || 0) - 6) < 0.01")
        p.pg.click("#song .dedit button:has-text('+ Marker')")
        ctx.wait("a marker at 6.0 in REAPER", lambda: [m for m in markers(ctx, w) if not m["r"] and m["p"] == 6.0], timeout=10, every=0.3)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: add marker", f"undo top: {undo_top(ctx, w)!r}")
        # drag it to 8.0 in the ruler
        p.wait("the marker on the page", "() => (ssDaw.head.markers || []).some((m) => m.e == null && Math.abs(m.p - 6) < 0.01)")
        p.pg.click("#song .dfit")
        x0, x1, y = time_x(p, 6.0), time_x(p, 8.0), ruler_y(p)
        drag(p, x0, y, x1, y)
        ctx.wait("the marker at 8.0", lambda: [m for m in markers(ctx, w) if not m["r"] and m["p"] == 8.0], timeout=10, every=0.3)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: move marker", f"undo top: {undo_top(ctx, w)!r}")
        # rename it (the page's prompt)
        p.wait("the moved marker on the page", "() => (ssDaw.head.markers || []).some((m) => m.e == null && Math.abs(m.p - 8) < 0.01)")
        click(p, time_x(p, 8.0), y)
        p.wait("Rename enabled", "() => { const b = [...document.querySelectorAll('#song .dedit button')].find((b) => b.textContent === 'Rename'); return b && !b.disabled; }")
        p.answers.append("WC verse")
        p.pg.click("#song .dedit button:has-text('Rename')")
        ctx.wait("the marker named WC verse", lambda: [m for m in markers(ctx, w) if m["n"] == "WC verse" and m["p"] == 8.0], timeout=10, every=0.3)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: rename marker", f"undo top: {undo_top(ctx, w)!r}")
        # + Region over the selected item (2.0-6.0)
        la = lane_of(p, ctx, "A")
        m = item_xy(p, la)
        click(p, m["x"], m["y"])
        p.wait("the item selected", "() => !document.querySelector('#song .dedit button').disabled")
        p.pg.click("#song .dedit button:has-text('+ Region')")
        ctx.wait("a region 2.0-6.0", lambda: [r for r in markers(ctx, w) if r["r"] and r["p"] == 2.0 and r["e"] == 6.0], timeout=10, every=0.3)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: add region", f"undo top: {undo_top(ctx, w)!r}")
        # move the whole region by dragging its middle in the ruler, 2 s right
        p.wait("the region on the page", "() => (ssDaw.head.markers || []).some((m) => m.e != null && Math.abs(m.p - 2) < 0.01)")
        xr, yr = time_x(p, 3.0), ruler_y(p, True)
        drag(p, xr, yr, xr + (time_x(p, 4.0) - time_x(p, 2.0)), yr)
        ctx.wait("the region at 4.0-8.0", lambda: [r for r in markers(ctx, w) if r["r"] and r["p"] == 4.0 and r["e"] == 8.0], timeout=10, every=0.3)
        ctx.check(undo_top(ctx, w) == "StudioSync web page: move region", f"undo top: {undo_top(ctx, w)!r}")
        if "d" in ctx.on and w != "d":
            ctx.wait("the desktop to have the region and WC verse", lambda: (lambda ms: any(r["r"] and r["p"] == 4.0 and r["e"] == 8.0 for r in ms) and any(m["n"] == "WC verse" for m in ms))(markers(ctx, "d")), timeout=30, every=1)
        ctx.note(f"markers now: {markers(ctx, w)}")
        p.no_errors()


@scenario("e4 View sends nothing; an edit without Edit is refused", "dawedit: View / Edit", needs=("l",))
def view_refused(ctx):
    w = solo(ctx)
    _song(ctx, w)
    with page(ctx, w, "project/arrange") as p:
        la = lane_of(p, ctx, "A")
        p.wait("A's item on the page", "(l) => (ssDaw.lanes[l] || []).length === 1", la)
        p.pg.click("#song .dfit")
        ctx.check(not p.ev("() => ssDaw.editing()"), "the page opened in Edit")
        a = item_xy(p, la)
        drag(p, a["x"], a["y"], a["x"] + 2.0 * a["pps"], a["y"])
        sleep(3)
        ctx.check(items(ctx, w, "A")[0]["pos"] == 2.0, f"a drag in View moved the item: {items(ctx, w, 'A')}")
        # the page's own action without its edit flag (a stale tab, an older page): dawedit refuses it
        it = p.ev("(l) => ssDaw.lanes[l][0]", la)
        p.act("daw", {"edit": {"id": "wcview1", "op": "mute", "on": True, "lane": la, "idx": 0, "p": it["p"], "l": it["l"]}})
        r = p.wait("dawedit's answer", "() => { const r = ssTabs.topics.dawedit; return r && r.id === 'wcview1' ? r : null; }", timeout=10)
        ctx.note(f"the answer: {r}")
        ctx.check(r.get("why") and "View" in r["why"], f"an edit without edit=true wasn't refused: {r}")
        ctx.check(item_props(ctx, w, "A")["m"] == 0, "the item was muted anyway")
        p.no_errors()


# ---- two computers: the rules REAPER's own edits follow ----

def _claim(ctx, w, shorts, on=True):
    return ctx.do(w, f"return LV.out(LV.claim(SONG, {names(ctx, *shorts)}, {'true' if on else 'false'}))")


@scenario("e5 a bandmate's claimed track: the page's move asks, and goes back", "dawedit: claims", needs=("d", "l"))
def claimed_refused(ctx):
    """The room in Claims for the scenario (back to Open after); the desktop claims track B. The laptop's page drags A's item onto B: Live sync
    checks it as REAPER's own edit (mirror.watch's rule), so it asks James for it (dawedit's answer names him, the page says so), and with
    nobody answering the item goes back onto A on both computers."""
    _song(ctx, "l")
    sleep(SETTLE)
    mode = lambda m: ctx.do("d", f"local band = LV.lib(); local sync = require('sync'); local cfg = {{ root = LV.studio_root(), user = reaper.GetExtState('BandSync', 'user') }}; sync.set_mode(cfg, SONG, 'main', {lua_str(m)}, cfg.user); return LV.out(true)")
    ctx.cleanups.append(lambda: _claim(ctx, "d", ["B"], False))
    ctx.cleanups.append(lambda: mode("everyone"))
    mode("open")
    _claim(ctx, "d", ["B"], True)
    tb = T(ctx, "B").lower()
    ctx.wait("the laptop to read the room as Claims and B as James's", lambda: ctx.do("l", f"local band = LV.lib(); local sync = require('sync'); local cfg = band.settings(); sync.authority(cfg, SONG, 'main'); return LV.out(sync.mode(cfg, SONG, 'main') == 'open' and sync.is_claimed({lua_str(T(ctx, 'B'))}) and sync.owner_of({lua_str(T(ctx, 'B'))}) or false)"), timeout=90, every=3)
    with page(ctx, "l", "project/arrange") as p:
        edit_mode(p)
        la, lb = lane_of(p, ctx, "A"), lane_of(p, ctx, "B")
        p.wait("A's item on the page", "(l) => (ssDaw.lanes[l] || []).length === 1", la)
        a = item_xy(p, la)
        drag(p, a["x"], a["y"], a["x"], lane_y(p, lb))
        r = p.wait("dawedit's answer", "() => { const r = ssTabs.topics.dawedit; return r && r.id && (r.why || r.ask || r.ok) ? r : null; }", timeout=10)
        ctx.note(f"the answer: {r}; the page says: {said(p)!r}")
        asked = r.get("ask") == "James" or "James" in (r.get("why") or "")
        t0 = time.time()
        try:
            ctx.wait("the item back on A on both computers", lambda: all(len(items(ctx, w, "A") or []) == 1 and not items(ctx, w, "B") for w in ("l", "d")), timeout=75, every=2)
            back = f"back on A {time.time() - t0:.0f} s after the drag, with nobody answering"
        except Fail:
            back = f"not back on A after 75 s: laptop {ctx.shape('l').replace(ctx.prefix, '')} / desktop {ctx.shape('d').replace(ctx.prefix, '')}"
        ctx.note(back)
        ctx.check(asked, f"moving onto James's claimed track didn't ask or name James: {r}; then {back}")
        ctx.check(back.startswith("back"), back)
        p.no_errors()


@scenario("e6 REAPER's own Undo of a page's split", "dawedit: one Ctrl+Z (REAPER's)", needs=("l",))
def native_undo(ctx):
    """REAPER's own Edit > Undo (a key not set to StudioSync's) of a page's edit: Live sync turns it into StudioSync's Undo of your own last
    act; that act must be the split alone."""
    w = solo(ctx)
    add(ctx, w, "A", "B")
    ctx.do(w, f"LV.midi_item(P, {lua_str(T(ctx, 'B'))}, 4.5, 2.5) return LV.out(true)")
    ctx.quiet()
    with page(ctx, w, "project/arrange") as p:
        edit_mode(p)
        lb = lane_of(p, ctx, "B")
        p.wait("B's item on the page", "(l) => (ssDaw.lanes[l] || []).length === 1", lb)
        set_cursor(ctx, w, 6.0)
        p.wait("the cursor on the page", "() => ssDaw.cur && ssDaw.cur.me && Math.abs((ssDaw.cur.me.cur || 0) - 6) < 0.01")
        m = item_xy(p, lb)
        click(p, m["x"], m["y"])
        p.wait("the item selected", "() => !document.querySelector('#song .dedit button').disabled")
        p.pg.click("#song .dedit button:has-text('Split')")
        ctx.wait("two items on B", lambda: len(items(ctx, w, "B") or []) == 2, timeout=15, every=0.5)
        ctx.quiet()
        undo_split(ctx, w, lambda: ctx.do(w, "reaper.Main_OnCommand(40029, 0) return LV.out(true)"), "REAPER's Edit > Undo")
        p.no_errors()


# ---- rt-c5: the page more like REAPER (docs/rt/rt-c5.md) ----

def _lanes_song(ctx, w):
    """A: fixed lanes, two of them, its lanes expanded; lane 0 plays (an item at 2-6), lane 1 doesn't (an item at 2-6 there too)."""
    _song(ctx, w)
    ctx.do(w, f"""
local t = LV.track(P, {lua_str(T(ctx, 'A'))})
LV.midi_item(P, {lua_str(T(ctx, 'A'))}, 2.0, 4.0)
reaper.SetMediaTrackInfo_Value(t, "I_FREEMODE", 2)
reaper.SetMediaTrackInfo_Value(t, "I_NUMFIXEDLANES", 2)
reaper.SetMediaItemInfo_Value(reaper.GetTrackMediaItem(t, 0), "I_FIXEDLANE", 0)
reaper.SetMediaItemInfo_Value(reaper.GetTrackMediaItem(t, 1), "I_FIXEDLANE", 1)
reaper.SetMediaTrackInfo_Value(t, "C_LANEPLAYS:0", 1)
reaper.SetMediaTrackInfo_Value(t, "C_LANEPLAYS:1", 0)
reaper.SetMediaTrackInfo_Value(t, "C_LANESCOLLAPSED", 0)
reaper.UpdateTimeline()
return LV.out(true)""")
    ctx.quiet()


def _lanes_state(ctx, w):
    return ctx.do(w, f"""
local t = LV.track(P, {lua_str(T(ctx, 'A'))})
local o = {{ mode = reaper.GetMediaTrackInfo_Value(t, "I_FREEMODE"), n = reaper.GetMediaTrackInfo_Value(t, "I_NUMFIXEDLANES"),
  collapsed = reaper.GetMediaTrackInfo_Value(t, "C_LANESCOLLAPSED"), items = {{}} }}
for i = 0, reaper.CountTrackMediaItems(t) - 1 do
  local it = reaper.GetTrackMediaItem(t, i)
  o.items[#o.items + 1] = {{ lane = reaper.GetMediaItemInfo_Value(it, "I_FIXEDLANE"), fi = reaper.GetMediaItemInfo_Value(it, "D_FADEINLEN") }}
end
return LV.out(o)""")


@scenario("e7 fixed lanes expanded, and a fade handle on the lower lane", "rt-c5: fixed lanes", needs=("l",))
def lanes_expanded(ctx):
    """REAPER shows every fixed lane while a track's lanes are expanded: the page draws both rows, the one that doesn't play dim (lo); collapsed,
    only the lane that plays. On the lower row the fade handle sits at that row's top: dragging it sets the item's fade-in in REAPER."""
    w = solo(ctx)
    _lanes_song(ctx, w)
    ctx.note(f"A in REAPER: {_lanes_state(ctx, w)}")
    with page(ctx, w, "project/arrange") as p:
        la = lane_of(p, ctx, "A")
        rows = p.wait("A's two rows on the page", "(l) => { const t = ssDaw.head.tracks[l], it = ssDaw.lanes[l] || []; return t && t.nl === 2 && it.length === 2 ? it.map((x) => [x.ln, x.lo || 0]) : null; }", la)
        ctx.check(sorted(rows) == [[0, 0], [1, 1]], f"rows and the lane that doesn't play: {rows}")
        # the fade handle on the lower row: its top-left corner, dragged a second right (Edit on)
        edit_mode(p)
        r = p.ev("""(l) => { const i = (ssDaw.lanes[l] || []).findIndex((x) => x.ln === 1); if (i < 0) return null;
          const it = ssDaw.lanes[l][i], h = ssDaw.laneH(l), b = document.querySelector('.dcv').getBoundingClientRect();
          const top = ssDaw.laneY(l) + 1 + (h - 2) / 2;
          return { x: b.left + ssDaw.xOf(it.p) + 3, y: b.top + top + 4, pps: ssDaw.view().pps }; }""", la)
        if not r:
            raise Fail("no item on A's lower row")
        click(p, r["x"] + 20, r["y"] + 4)
        drag(p, r["x"], r["y"], r["x"] + 1.0 * r["pps"], r["y"])
        ctx.wait("a fade-in on the lower lane's item in REAPER", lambda: any(i["lane"] == 1 and i["fi"] > 0.4 for i in _lanes_state(ctx, w)["items"]), timeout=15, every=0.5)
        ctx.note(f"after the drag: {_lanes_state(ctx, w)}; undo top {undo_top(ctx, w)!r}")
        # collapsed: only the lane that plays
        ctx.do(w, f"reaper.SetMediaTrackInfo_Value(LV.track(P, {lua_str(T(ctx, 'A'))}), 'C_LANESCOLLAPSED', 1) reaper.UpdateTimeline() return LV.out(true)")
        p.wait("A collapsed on the page: one item, no rows", "(l) => { const t = ssDaw.head.tracks[l]; return t && !t.nl && (ssDaw.lanes[l] || []).length === 1; }", la, timeout=25)
        p.no_errors()


@scenario("e8 take lanes and fade shapes on the page", "rt-c5: takes, fades", needs=("l",))
def takes_fades(ctx):
    """Options > Show all takes in lanes: B's item with two takes comes to the page with both (tk) and which is active (ta); off again, the
    active take alone. A fade-in of shape 4 (type 4 in REAPER's menu, 3 in the API) set in REAPER shows on the page; the page's own shape box
    sets type 7 back in REAPER.
    B keeps its takes (its band_keep_takes): otherwise StudioSync's "takes become lanes" pass (lib/prints.lua, on by default) splits an item
    with two takes into fixed lanes within a pass, and the page never sees two takes (the 11-29 run: e8 timed out on "B's two takes")."""
    w = solo(ctx)
    _song(ctx, w)
    tl0 = ctx.do(w, "return LV.out(reaper.GetToggleCommandStateEx(0, 40435))")
    ctx.cleanups.append(lambda: ctx.do(w, f"if reaper.GetToggleCommandStateEx(0, 40435) ~= {tl0} then reaper.Main_OnCommand(40435, 0) end return LV.out(true)"))
    ctx.do(w, f"""
local name = {lua_str(T(ctx, 'B'))}
reaper.GetSetMediaTrackInfo_String(LV.track(P, name), "P_EXT:band_keep_takes", "1", true)
LV.midi_item(P, name, 4.5, 2.5)
local it = reaper.GetTrackMediaItem(LV.track(P, name), 0)
local tk = reaper.AddTakeToMediaItem(it)
reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", "wc take 2", true)
reaper.SetActiveTake(reaper.GetTake(it, 0))
local a = reaper.GetTrackMediaItem(LV.track(P, {lua_str(T(ctx, 'A'))}), 0)
reaper.SetMediaItemInfo_Value(a, "D_FADEINLEN", 1.0)
reaper.SetMediaItemInfo_Value(a, "C_FADEINSHAPE", 3)
if reaper.GetToggleCommandStateEx(0, 40435) ~= 1 then reaper.Main_OnCommand(40435, 0) end
reaper.UpdateArrange()
return LV.out(true)""")
    ctx.quiet()
    takes = lambda: ctx.do(w, f"local t = LV.track(P, {lua_str(T(ctx, 'B'))}); return LV.out({{ items = reaper.CountTrackMediaItems(t), takes = reaper.CountTakes(reaper.GetTrackMediaItem(t, 0)), lanes = reaper.GetMediaTrackInfo_Value(t, 'I_FREEMODE') }})")
    held = takes()
    ctx.note(f"B in REAPER after the set-up: {held}")
    if held["takes"] != 2:
        raise Fail(f"the check's set-up: B's item doesn't have two takes in REAPER ({held}), so the page can't show them")
    with page(ctx, w, "project/arrange") as p:
        la, lb = lane_of(p, ctx, "A"), lane_of(p, ctx, "B")
        tk = p.wait("B's two takes on the page", "(l) => { const it = (ssDaw.lanes[l] || [])[0]; return ssDaw.head.tl === 1 && it && it.tk && it.tk.length === 2 ? [it.ta || 0, it.tk.map((t) => t.n || '')] : null; }", lb, timeout=25)
        ctx.check(tk[0] == 0 and tk[1][1] == "wc take 2", f"the takes and the active one: {tk}")
        ctx.do(w, "if reaper.GetToggleCommandStateEx(0, 40435) == 1 then reaper.Main_OnCommand(40435, 0) end return LV.out(true)")
        p.wait("takes in lanes off: the active take alone", "(l) => { const it = (ssDaw.lanes[l] || [])[0]; return !ssDaw.head.tl && it && !it.tk; }", lb, timeout=25)
        f = p.wait("A's fade on the page", "(l) => { const it = (ssDaw.lanes[l] || [])[0]; return it && Math.abs((it.fi || 0) - 1) < 0.01 ? [it.fi, it.fis || 0] : null; }", la)
        ctx.check(f[1] == 3, f"the fade's shape on the page: {f}")
        edit_mode(p)
        m = item_xy(p, la)
        click(p, m["x"], m["y"])
        p.wait("the item selected", "() => !document.querySelector('#song .eshape').disabled")
        p.pg.select_option("#song .dedit select.eshape >> nth=0", "6")
        shape = lambda: ctx.do(w, f"return LV.out(reaper.GetMediaItemInfo_Value(reaper.GetTrackMediaItem(LV.track(P, {lua_str(T(ctx, 'A'))}), 0), 'C_FADEINSHAPE'))")
        ctx.wait("type 7 (6) in REAPER", lambda: shape() == 6, timeout=10, every=0.3)
        p.wait("and on the page", "(l) => ((ssDaw.lanes[l] || [])[0] || {}).fis === 6", la)
        p.no_errors()


RULER = {0: 40365, 1: 40366, 2: 40367, 3: 40368, 4: 40369, 5: 40370, 8: 41973}  # View: Time unit for ruler: ...


@scenario("e9 the ruler's time formats on the page", "rt-c5: time formats", needs=("l",))
def time_formats(ctx):
    """REAPER's ruler in seconds, samples, h:m:s:f and absolute frames: the page's ruler mode follows (rf) and its time reads the same way.
    The ruler goes back to how it was."""
    w = solo(ctx)
    _song(ctx, w)
    rf0 = ctx.do(w, "return LV.out(LV.lib() and require('dawview').ruler_mode() or false)")
    if rf0 in RULER.keys():
        ctx.cleanups.append(lambda: ctx.do(w, f"reaper.Main_OnCommand({RULER[rf0]}, 0) return LV.out(true)"))
    set_cursor(ctx, w, 61.25)
    with page(ctx, w, "project/arrange") as p:
        for rf, cmd, pat in ((3, 40368, r"^\d+\.\d{3}$"), (4, 40369, r"^\d+$"), (5, 40370, r"^\d+:\d\d:\d\d:\d\d$"), (8, 41973, r"^\d+$")):
            ctx.do(w, f"reaper.Main_OnCommand({cmd}, 0) return LV.out(true)")
            got = p.wait(f"the page's ruler in mode {rf}", "(rf) => ssDaw.head && ssDaw.head.rf === rf ? (document.querySelector('#song .dtime') || {}).textContent : null", rf, timeout=25)
            want = ctx.do(w, "return LV.out(reaper.format_timestr_pos(61.25, '', -1))")
            import re
            ctx.check(re.match(pat, got.strip()), f"mode {rf}: the page's time {got!r} isn't in that format")
            ctx.note(f"mode {rf}: page {got.strip()!r}, REAPER {want!r}")
        p.no_errors()


@scenario("e10 Edit greyed in a Driver room, with why", "rt-c5: Edit greyed", needs=("d", "l"))
def edit_greyed(ctx):
    """The room in Driver only: on the computer that isn't driving, the page's Edit is greyed and says "View only: <driver> is in control"
    (the Mixer's too); back to Open, Edit comes back."""
    _song(ctx, "l")
    mode = lambda m: ctx.do("d", f"local band = LV.lib(); local sync = require('sync'); local cfg = {{ root = LV.studio_root(), user = reaper.GetExtState('BandSync', 'user') }}; sync.set_mode(cfg, SONG, 'main', {lua_str(m)}, cfg.user); return LV.out(true)")
    ctx.cleanups.append(lambda: mode("everyone"))
    mode("driver")
    drv = ctx.do("l", "local band = LV.lib(); local sync = require('sync'); local cfg = band.settings(); return LV.out(sync.driver(cfg, SONG, 'main') or false)")
    me = {w: ctx.do(w, "return LV.out(reaper.GetExtState('BandSync', 'user'))") for w in ("d", "l")}
    w = "l" if me["l"] != drv else "d"
    ctx.note(f"driver {drv!r}; checking {NAMES[w]}'s page ({me[w]!r})")
    with page(ctx, w, "project/arrange") as p:
        ro = p.wait("Edit greyed", "() => ssDaw.head && ssDaw.head.ro && document.querySelector('#song .dme').disabled ? [ssDaw.head.ro, document.querySelector('#song .dmwhy').textContent] : null", timeout=30)
        ctx.check("in control" in ro[0] and ro[0] == ro[1], f"the words: {ro}")
        p.go("project/mixer")
        p.wait("the Mixer's Edit greyed too", "() => { const b = document.querySelector('.mixer .dme'); return b && b.disabled; }")
        p.go("project/arrange")
        mode("everyone")
        p.wait("Edit back once the room is Open", "() => ssDaw.head && !ssDaw.head.ro && !document.querySelector('#song .dme').disabled", timeout=30)
        p.no_errors()


@scenario("e11 the Mixer refuses a move without the edit flag", "rt-c5: webmixer flag", needs=("l",))
def mixer_flag(ctx):
    """A Mixer move posted without edit: true (a stale tab, a page in View) is refused with dawedit's View words and nothing changes; the
    same move with the flag mutes the track."""
    w = solo(ctx)
    _song(ctx, w)
    muted = lambda: ctx.do(w, f"return LV.out(reaper.GetMediaTrackInfo_Value(LV.track(P, {lua_str(T(ctx, 'A'))}), 'B_MUTE'))")
    ctx.cleanups.append(lambda: ctx.do(w, f"reaper.SetMediaTrackInfo_Value(LV.track(P, {lua_str(T(ctx, 'A'))}), 'B_MUTE', 0) return LV.out(true)"))
    with page(ctx, w, "project/mixer") as p:
        o = p.wait("A's strip", "(n) => { const m = ssTabs.topics.mix; const s = m && (m.strips || []).find((x) => x.name === n); return s ? s.o : null; }", T(ctx, "A"))
        p.act("mixer", {"id": "wcmx1", "set": {"o": o, "k": "m", "v": 1, "done": True}})
        r = p.wait("the Mixer's answer", "() => { const r = ssTabs.topics.mixr; return r && r.id === 'wcmx1' ? r : null; }", timeout=10)
        ctx.check(r.get("why") and "View" in r["why"], f"a move without the flag wasn't refused: {r}")
        ctx.check(muted() == 0, "the track was muted anyway")
        p.act("mixer", {"id": "wcmx2", "set": {"o": o, "k": "m", "v": 1, "done": True, "edit": True}})
        r = p.wait("the Mixer's answer", "() => { const r = ssTabs.topics.mixr; return r && r.id === 'wcmx2' ? r : null; }", timeout=10)
        ctx.check(r.get("ok"), f"with the flag: {r}")
        ctx.wait("A muted in REAPER", lambda: muted() == 1, timeout=10, every=0.3)
        p.no_errors()
