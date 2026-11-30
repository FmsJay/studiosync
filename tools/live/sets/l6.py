"""L6 screen share: pointer, Ask for control, control, take-back, refusals, Show its window, pop-out (docs/rt/rt-l6.md; docs/rt/rt-share.md second round "To check in REAPER" 1-9).

The desktop shares REAPER to the laptop. Both ends are their computer's own web page (sets/_web.py: the laptop's through its ssh tunnel), in
the desktop's headless Chrome with fake media devices; the call is signalled through each REAPER's real Live sync and the link. Control goes
the product's own way: the laptop page's real pointer and key events on the watched picture -> the call's data channel -> the desktop page ->
POST /api/input -> the desktop extension's SendInput into the desktop's REAPER. Every effect is read back from REAPER (selection, volume, name,
the arrange view, FX windows) or from the extension's own status, not from a screenshot.

What stands in: the desktop page's getDisplayMedia (the browser's picker can't be driven headless) gives a drawn canvas of exactly the shared
window's visible frame (DWM's, as a browser captures it) and says which surface it is ('window', 'monitor'); the extension's shape check then
does its real work against REAPER's (or the plug-in's) window.

James's OK (remaining Q3, binding): input goes into the desktop's REAPER only on the test song and only while he isn't using the desktop.
Before every phase that moves the desktop's pointer or injects, gate() waits until nobody but this set has touched the desktop for 5 minutes
(GetLastInputInfo, minus this set's own injections) and the mouse isn't on another computer through Synergy; after 30 minutes of his use it
stops the set (the rest read "couldn't automate" with that reason). `L6_NO_INJECT=1` runs every scenario only up to its first gate (what
needs no input on the desktop). REAPER's window is raised above whatever covers it for those phases (input only ever lands on REAPER's own windows) and the
window that was in front before is raised again after.

  s1  status: StudioSync_RemoteControlStatus answers sys true, nothing shared (item 1)
  s2  the arrow: the laptop gets the desktop's pointer at the right place over REAPER; off REAPER it goes; resting 5 s it goes (item 2)
  s3  control: Ask, Allow from the page; a click selects a track, a fader drag changes its volume, the wheel moves the arrange view, keys
      rename a track; Take back; Allow from the strip's note (the panel's bar's successor) (item 3)
  s4  every take-back path, each with a key held down on the laptop that mustn't stay down on the desktop: own mouse, Ctrl+Alt+Esc, Take
      back, StudioSync_RemoteControlStop (the panel's Stop went with WP11), the laptop's Stop controlling, 3 minutes idle, the page going
      quiet (the lease), the page closed (item 4)
  s5  refusals: a window over REAPER takes no click; REAPER's own dialog (the FX chain, opened from the laptop) takes keys; Alt+Tab, Alt+Esc,
      Alt+F4 do nothing (item 5)
  s6  other shares: a window that isn't REAPER's gives no arrow and no control; the whole screen gives the arrow, never control (item 6)
  s7  Show its window: the laptop tries the desktop's plug-in, asks to see its window, the desktop shows it, the laptop watches at once,
      gets control and moves one of its sliders (item 7)
  s8  pop-out: the share moves to its own window with its tools, full screen there, back when it closes (item 8)
  s9  mixed monitor scaling (item 9): the desktop's three monitors are all 100 %; changing that is a display setting: couldn't automate
"""
import contextlib, json, os, subprocess, sys, time
from live import scenario, Skip, Fail, NoAnswer, lua_str, NAMES
from sets._lv import SONG, T, add, USER, sleep
from sets._web import CHROME_ARGS, Page, reach, wsetup
from sets import _win as W

setup = wsetup
WATCHER = "l"
PLUGIN = "bandsync live mix"  # (the desktop's, published; the laptop hasn't it: the one plug-in it can try from the desktop, a JSFX of sliders)

# ---- James's OK: only while nobody else uses the desktop ------------------------------------------------------------------------------
IDLE_NEED, ACTIVE_MAX = int(os.environ.get("L6_IDLE_S", "300")), 1800  # (L6_IDLE_S: a shorter wait when James says start now)
_ours = [0.0]   # when this set last injected or moved the desktop's pointer (time.time())
_user = [0.0]   # when someone else last did
_stopped = [None]


def ours():
    _ours[0] = time.time()


def _observe():
    """Move _user[0] up to the last input that was someone else's. With the hook in (W.start_watch), whose an event was is its tag: the
    extension's RC_MAGIC (what the laptop drives through the share, and what it lets go when control ends) and this set's L6_TAG are ours,
    anything else (a hand, Synergy, RustDesk) isn't. Input the hook didn't see at all (Windows can keep an elevated window's input from a
    hook) counts as someone else's unless this set had just injected. Without the hook: anything later than 3 s after our own last
    injection. (The 11-30 run waited 30 min after s4's 3-minute path: the extension's key-up when control ended, RC_MAGIC, read as James.)"""
    gl = W.last_input()
    if W._hook["on"]:
        f = W.seen["foreign"]
        if gl > max(W.seen["any"], _ours[0]) + 1.5:
            f = max(f, gl)
        _user[0] = max(_user[0], f)
    elif gl > _ours[0] + 3:
        _user[0] = max(_user[0], gl)


def _whose():
    k = W.seen["kinds"]
    return (f"hook {'in' if W._hook['on'] else 'NOT in (GetLastInputInfo only)'}; since it went in: {W.seen['n_ours']} events ours, "
            f"{k.get('physical', 0)} physical and {k.get('injected', 0)} injected by other programs")


def gate(ctx, what):
    """Wait until the desktop has had no input but this set's for IDLE_NEED s and its mouse is on its own screens (not Synergy's other
    computer); stop the set after ACTIVE_MAX s of waiting."""
    if _stopped[0]:
        raise Skip(_stopped[0])
    if os.environ.get("L6_NO_INJECT"):
        raise Skip(f"stopped before '{what}' (L6_NO_INJECT: the run checks only what needs no input on the desktop)")
    if not W._hook["on"] and not W.start_watch():
        ctx.note("the input hook didn't go in: telling ours from James's by injection times only")
    t0, said, told = time.time(), False, 0
    while True:
        _observe()
        idle = time.time() - _user[0]
        synergy = W.title(W.foreground()) == "SynergyDesk"
        if idle >= IDLE_NEED and not synergy:
            if said:
                ctx.note(f"{what}: went ahead after waiting {round(time.time() - t0)} s ({_whose()})")
            return
        if time.time() - t0 > ACTIVE_MAX:
            _stopped[0] = (f"James was using the desktop (or its mouse was on another computer through Synergy) for {ACTIVE_MAX // 60} min: "
                           f"the set stopped injecting, as his OK says ({_whose()})")
            raise Skip(_stopped[0])
        if not said or time.time() - told > 300:
            ctx.note(f"{what}: waiting: last input not ours {round(idle)} s ago" + (", the mouse is on another computer (Synergy)" if synergy else "") + f" ({_whose()})")
            said, told = True, time.time()
        time.sleep(15)


# ---- the desktop's REAPER window ---------------------------------------------------------------------------------------------------
def main_hwnd(ctx):
    return int(ctx.raw("d", "return LV.out(reaper.JS_Window_AddressFromHandle(reaper.GetMainHwnd()))"))


def _raise(h):
    sw = W.u32.SetWindowPos
    for z in (-1, -2):  # (topmost, then not: on top of the others without taking the focus)
        sw(W.W.HWND(h), W.W.HWND(z), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010)


def raise_reaper(ctx):
    h, prev = main_hwnd(ctx), W.foreground()
    _raise(h)
    if prev and prev != h:
        ctx.cleanups.append(lambda: W.is_window(prev) and _raise(prev))
    return h


def status(ctx):
    return json.loads(ctx.raw("d", "return LV.out(reaper.StudioSync_RemoteControlStatus())"))


GEO = """
local t = LV.track(P, %s); if not t then return LV.out(false) end
local main = reaper.GetMainHwnd()
local tv = reaper.JS_Window_FindChildByID(main, 1000)
local _, l, tp, r, b = reaper.JS_Window_GetRect(tv)
local _, ml = reaper.JS_Window_GetClientRect(main)
local y0, h = tp + reaper.GetMediaTrackInfo_Value(t, "I_TCPY"), reaper.GetMediaTrackInfo_Value(t, "I_TCPH")
local pts = {}
for _, dy in ipairs({ 6, 14, 22, 30, h // 2, h - 22, h - 10 }) do
  local y = math.floor(y0 + dy)
  if dy < h and y > tp and y < b then
    local last
    for x = ml + 2, l - 2, 3 do local _, info = reaper.GetThingFromPoint(x, y); if info ~= last then pts[#pts + 1] = { x, y, info }; last = info end end
  end
end
return LV.out({ tv = { l, tp, r, b }, y0 = y0, h = h, pts = pts, sel = reaper.IsTrackSelected(t), vol = reaper.GetMediaTrackInfo_Value(t, "D_VOL") })"""


def geo(ctx, short):
    return ctx.do("d", GEO % lua_str(T(ctx, short)))


def spot(g, *infos):
    """A point of the track's row whose thing is one of infos -> (x, y) in the middle of that run, or None."""
    pts = g["pts"]
    for i, (x, y, info) in enumerate(pts):
        if info in infos:
            x2 = pts[i + 1][0] if i + 1 < len(pts) and pts[i + 1][1] == y else g["tv"][0]
            return ((x + x2 - 3) // 2, y)
    return None


def track_read(ctx, short):
    return ctx.do("d", f"""local t = LV.track(P, {lua_str(T(ctx, short))}); if not t then return LV.out(false) end
return LV.out({{ sel = reaper.IsTrackSelected(t), vol = reaper.GetMediaTrackInfo_Value(t, "D_VOL"), name = select(2, reaper.GetTrackName(t)) }})""")


def unselect(ctx):
    ctx.do("d", "for i = 0, reaper.CountTracks(P) - 1 do reaper.SetTrackSelected(reaper.GetTrack(P, i), false) end return LV.out(true)")


def test_track(ctx, short, fill=0):
    """The scenario's track at the top of the song, tall (its fader and name show), scrolled into view, nothing selected. fill: that many
    more tall test tracks under it, so the arrange view has something to scroll (a song that fits its view doesn't move for the wheel)."""
    add(ctx, "d", short, *[f"Fill{i}" for i in range(1, fill + 1)], at=0)
    ctx.do("d", f"""for _, n in ipairs({{ {", ".join(lua_str(T(ctx, x)) for x in [short] + [f"Fill{i}" for i in range(1, fill + 1)])} }}) do
  reaper.SetMediaTrackInfo_Value(LV.track(P, n), "I_HEIGHTOVERRIDE", 110) end
reaper.TrackList_AdjustWindows(false)
local tv = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000); reaper.JS_Window_SetScrollPos(tv, "v", 0)
reaper.CSurf_OnScroll(0, -500); reaper.UpdateArrange()
for i = 0, reaper.CountTracks(P) - 1 do reaper.SetTrackSelected(reaper.GetTrack(P, i), false) end
return LV.out(true)""")
    sleep(1)


# ---- the two pages ---------------------------------------------------------------------------------------------------------------------
INIT = """try { localStorage.setItem('ss-call-open', '1'); localStorage.setItem('ss-share-sound', 'none'); } catch (e) {}"""
# (the desktop's screen: a drawn canvas the size of what the test says is shared next, window.__l6next = {w, h, surface}; it waits for that)
STUB = """
navigator.mediaDevices.getDisplayMedia = async (c) => {
  window.__l6gdm = (window.__l6gdm || 0) + 1;
  for (let i = 0; i < 600 && !window.__l6next; i++) await new Promise((r) => setTimeout(r, 100));
  const n = window.__l6next || { w: 1280, h: 720, surface: 'window' }; window.__l6next = null;
  const cv = document.createElement('canvas'); cv.width = n.w; cv.height = n.h;
  const g = cv.getContext('2d'); let k = 0;
  const draw = () => { g.fillStyle = '#234'; g.fillRect(0, 0, n.w, n.h); g.fillStyle = '#fc0'; g.fillRect((k++ * 9) % Math.max(1, n.w - 60), n.h / 2, 60, 60); };
  draw(); setInterval(draw, 66);
  const st = cv.captureStream(15), t = st.getVideoTracks()[0], gs = t.getSettings.bind(t);
  t.getSettings = () => Object.assign(gs(), { displaySurface: n.surface, width: n.w, height: n.h });
  return st;
};"""
NOSLEEP = ["--disable-background-timer-throttling", "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows"]


def _closed():
    """The pages closed: a share still on ends by its lease within 3 s, and anything the laptop held is let go then (the extension's
    injection, ours)."""
    time.sleep(3.5)
    ours()


@contextlib.contextmanager
def two_pages(ctx, route="studio/overview"):
    """{d: Page, l: Page} on each computer's own web UI, the Video section open, share sound off; the desktop's screen stubbed."""
    from playwright.sync_api import sync_playwright
    with contextlib.ExitStack() as st:
        bases = {w: st.enter_context(reach(w)) for w in ("d", WATCHER)}
        st.callback(_closed)  # (last in, first out: this runs after the browser below has closed)
        pw = st.enter_context(sync_playwright())
        b = pw.chromium.launch(headless=True, args=CHROME_ARGS + NOSLEEP, channel="chrome")
        st.callback(b.close)
        out = {}
        for w in ("d", WATCHER):
            c = b.new_context(permissions=[], viewport={"width": 1600, "height": 1000})
            c.add_init_script(INIT + (STUB if w == "d" else ""))
            pg = c.new_page()
            p = Page(ctx, w, pg, bases[w])
            p.context = c
            pg.goto(bases[w] + "#" + route, wait_until="domcontentloaded", timeout=30000)
            pg.wait_for_function("() => window.ssTabs && ssTabs.route && window.ssCallTest", timeout=30000)
            out[w] = p
        D, L = out["d"], out[WATCHER]
        D.wait("the laptop's page in the desktop's Video section", "(u) => [...document.querySelectorAll('.call-people .name')].some((x) => x.textContent === u)", USER[WATCHER], timeout=60)
        L.wait("the desktop's page in the laptop's Video section", "(u) => [...document.querySelectorAll('.call-people .name')].some((x) => x.textContent === u)", USER["d"], timeout=60)
        yield out


BTN = """([scope, label]) => { const b = [...document.querySelectorAll(scope + ' button')].find((x) => x.textContent === label && !x.hidden);
  if (!b) return 'none'; if (b.disabled) return 'disabled'; b.click(); return 'ok'; }"""
HAS = """([scope, label]) => { const b = [...document.querySelectorAll(scope + ' button')].find((x) => x.textContent === label && !x.hidden); return b ? (b.disabled ? 'disabled' : 'ok') : 'none'; }"""
SESSION = """() => { const s = [...ssCallTest.state().sessions.values()].find((s) => s.kind === 'screen' && s.role === 'callee');
  return s ? { id: s.id, state: s.state, tile: !!s.tile, cur: s.cur ? { x: s.cur.x, y: s.cur.y, age: Date.now() - s.cur.at } : null, ctl: s.ctl || null } : null; }"""
ONPIC = """([x, y]) => { const s = [...ssCallTest.state().sessions.values()].find((s) => s.kind === 'screen' && s.role === 'callee' && s.tile); if (!s) return null;
  const v = s.tile.video; v.scrollIntoView({ block: 'center' }); const r = v.getBoundingClientRect(), k = Math.min(r.width / v.videoWidth, r.height / v.videoHeight),
  w = v.videoWidth * k, h = v.videoHeight * k; return { x: r.left + (r.width - w) / 2 + x * w, y: r.top + (r.height - h) / 2 + y * h }; }"""


def press(p, scope, label):
    r = p.ev(BTN, [scope, label])
    if r != "ok":
        raise Fail(f"{NAMES[p.w]}'s page: '{label}' in {scope} is {r}")


def session(L):
    return L.ev(SESSION)


def share(ctx, D, L, n):
    """The desktop shares (n: {w, h, surface}, or None to set later) to the laptop, which watches. -> when the laptop watches."""
    D.ev("(n) => { window.__l6next = n; }", n)
    r = D.ev("""(u) => { const li = [...document.querySelectorAll('.call-people li')].find((li) => (li.querySelector('.name') || {}).textContent === u);
      const b = li && [...li.querySelectorAll('button')].find((b) => b.textContent === 'Share screen'); if (!b) return 'none'; if (b.disabled) return 'disabled'; b.click(); return 'ok'; }""", USER[WATCHER])
    ctx.check(r == "ok", f"the desktop's Share screen for the laptop: {r}")
    L.wait("the laptop asked to watch", "() => [...document.querySelectorAll('.ring button')].some((b) => b.textContent === 'Watch')", timeout=60)
    press(L, ".ring", "Watch")
    L.wait("the laptop watching the desktop's screen", "() => { const s = [...ssCallTest.state().sessions.values()].find((s) => s.kind === 'screen' && s.role === 'callee'); return s && s.state === 'live' && s.tile && s.tile.video.videoWidth > 0; }", timeout=60)


def stop_share(ctx, D, L):
    if D.ev(HAS, ["#sharebar", "Stop"]) == "ok":
        press(D, "#sharebar", "Stop")
    L.wait("the laptop's watching to end", "() => ![...ssCallTest.state().sessions.values()].some((s) => s.kind === 'screen' && s.role === 'callee')", timeout=30)
    ours()


def reaper_share(ctx):
    fl, ft, fw, fh = W.frame(main_hwnd(ctx))
    return {"w": fw, "h": fh, "surface": "window"}, (fl, ft, fw, fh)


def wait_status(ctx, what, fn, timeout=15):
    r = ctx.wait(what, lambda: (lambda s: s if fn(s) else None)(status(ctx)), timeout=timeout, every=0.5)
    ours()  # (control ending lets go of what the laptop held: the extension's key-ups are ours, within half a second of this)
    return r


def pic_of(fr, sx, sy):
    fl, ft, fw, fh = fr
    return [(sx - fl) / fw, (sy - ft) / fh]


def lmouse(L, pic, how="click", to=None, steps=8):
    """The laptop's real mouse on the watched picture (pic: 0-1). how: click | dbl | right | drag (to: the end) | wheel (to: dy)."""
    xy = L.ev(ONPIC, pic)
    if not xy:
        raise Fail("the laptop has no watched picture")
    m = L.pg.mouse
    m.move(xy["x"], xy["y"])
    if how == "click":
        m.click(xy["x"], xy["y"])
    elif how == "dbl":
        m.dblclick(xy["x"], xy["y"])
    elif how == "right":
        m.click(xy["x"], xy["y"], button="right")
    elif how == "drag":
        e = L.ev(ONPIC, to)
        m.down()
        for i in range(1, steps + 1):
            m.move(xy["x"] + (e["x"] - xy["x"]) * i / steps, xy["y"] + (e["y"] - xy["y"]) * i / steps)
            L.pg.wait_for_timeout(40)
        m.up()
    elif how == "wheel":
        m.wheel(0, to)
    ours()
    L.pg.wait_for_timeout(400)
    ours()


def activate(ctx, L, fr, at):
    """REAPER in front, by the laptop's clicks on a harmless spot (a track's blank TCP), then nothing selected. The first click into REAPER
    while another program is in front only brings it forward and does nothing else (the 11-30 runs: s3's first click and s5's first FX click
    did nothing, their retries worked), so every check's own click comes after this."""
    main = main_hwnd(ctx)
    for _ in range(3):
        lmouse(L, pic_of(fr, *at))
        sleep(0.5)
        if W.u32.GetAncestor(W.W.HWND(W.foreground()), 2) == main or W.foreground() == main:
            break
    unselect(ctx)
    ctx.check(W.foreground() == main, f"REAPER didn't come to the front from the laptop's clicks (in front: {W.title(W.foreground())!r})")


def knob(g):
    """The middle of the track's volume control: x the middle of its run, y the middle of the rows it shows on."""
    rows = [(x, y) for x, y, _ in [p for p in g["pts"] if p[2] == "tcp.volume"]]
    if not rows:
        return None
    ys = sorted({y for _, y in rows})
    y = ys[len(ys) // 2]
    x, _ = spot({"pts": [p for p in g["pts"] if p[1] == y], "tv": g["tv"]}, "tcp.volume")
    return (x, y)


def owners(h):
    """A window's owner chain from its root: [(title, handle)], to see whether REAPER's main window owns it (the extension's rule for keys)."""
    out, r = [], W.u32.GetAncestor(W.W.HWND(h), 2)
    for _ in range(8):
        if not r:
            break
        out.append((W.title(int(r))[:50], int(r)))
        r = W.u32.GetWindow(r, 4)  # (GW_OWNER)
    return out


def ask_allow(ctx, D, L, via="page"):
    """The laptop asks for control; the desktop allows from its page's ring (via='page') or the strip's note (via='strip')."""
    L.wait("Ask for control offered", "() => [...document.querySelectorAll('.board-bar button')].some((b) => b.textContent === 'Ask for control' && !b.hidden && !b.disabled)", timeout=20)
    press(L, ".board-bar", "Ask for control")
    if via == "page":
        D.wait("the desktop's Allow", "() => [...document.querySelectorAll('.ring button')].some((b) => b.textContent === 'Allow')", timeout=20)
        press(D, ".ring", "Allow")
    else:
        js = "() => { const n = window.ssNotes && ssNotes.get(); return n && (n.notes || []).find((x) => x.kind === 'ctl') || null; }"
        note = D.wait("the ask on the desktop's strip (a 'ctl' note)", js, timeout=20)
        if D.ev("() => !document.querySelector('.ssnotelist') || document.querySelector('.ssnotelist').hidden"):
            D.pg.click(".ssbell")
        D.pg.click(f'.ssnotelist .ssnote[data-kind="ctl"][data-id="{note["id"]}"] button[data-a="yes"]')
    st = wait_status(ctx, "control on for the laptop", lambda s: s["on"] and s["who"] == USER[WATCHER])
    L.wait("the laptop told it's in control", "() => [...ssCallTest.state().sessions.values()].some((s) => s.kind === 'screen' && s.ctl && s.ctl.you)", timeout=15)
    return st


def lkey(L, key, down=None):
    k = L.pg.keyboard
    if down is None:
        k.press(key)
    elif down:
        k.down(key)
    else:
        k.up(key)
    ours()
    L.pg.wait_for_timeout(250)
    ours()


def log_errors(ctx, mark):
    bad = [l for l in ctx.log_since("d", mark) if any(w in l.lower() for w in ("error", "traceback", "failed"))]
    if bad:
        ctx.note(f"desktop log lines with error words: {bad[:4]}")
    return bad


# ---- s1 ---------------------------------------------------------------------------------------------------------------------------------
@scenario("s1 remote control status", "rt-share 2nd 1", needs=("d", "l"))
def s1(ctx):
    for w in ctx.on:
        s = json.loads(ctx.raw(w, "return LV.out(reaper.StudioSync_RemoteControlStatus and reaper.StudioSync_RemoteControlStatus() or 'null')"))
        ctx.note(f"{NAMES[w]}: {s}")
        ctx.check(s and s["sys"] is True and s["area"] is False and s["on"] is False, f"{NAMES[w]}'s status: {s}")


# ---- s2 ---------------------------------------------------------------------------------------------------------------------------------
@scenario("s2 the sharer's arrow", "rt-share 2nd 2", needs=("d", "l"))
def s2(ctx):
    was = W.cursor()
    ctx.cleanups.append(lambda: W.set_cursor(*was))
    with two_pages(ctx) as ps:
        D, L = ps["d"], ps[WATCHER]
        n, fr = reaper_share(ctx)
        share(ctx, D, L, n)
        st = wait_status(ctx, "the extension's shared area to match REAPER's window", lambda s: s["area"] and s["can"])
        ctx.note(f"shared REAPER's window {fr}: {st}")
        gate(ctx, "s2 pointer moves")
        for fx, fy in ((0.3, 0.4), (0.72, 0.6)):
            W.set_cursor(fr[0] + fx * fr[2], fr[1] + fy * fr[3]); ours()
            c = L.wait(f"the laptop's arrow at {fx}, {fy}", "([x, y]) => { const s = [...ssCallTest.state().sessions.values()].find((s) => s.kind === 'screen' && s.role === 'callee'); "
                       "return s && s.cur && Math.abs(s.cur.x - x) < 0.01 && Math.abs(s.cur.y - y) < 0.01 ? s.cur : null; }", [fx, fy], timeout=10)
            ctx.note(f"pointer at {fx}, {fy} of REAPER: the laptop's arrow at {round(c['x'], 4)}, {round(c['y'], 4)}")
        W.set_cursor(-960, 540); ours()  # (the left screen: off REAPER's window)
        L.wait("the arrow gone off REAPER's window", "() => { const s = [...ssCallTest.state().sessions.values()].find((s) => s.kind === 'screen' && s.role === 'callee'); return s && s.cur === null; }", timeout=10)
        W.set_cursor(fr[0] + fr[2] / 2, fr[1] + fr[3] / 2); ours()
        L.wait("the arrow back", "() => { const s = [...ssCallTest.state().sessions.values()].find((s) => s.kind === 'screen' && s.role === 'callee'); return s && s.cur; }", timeout=10)
        sleep(6)
        s = session(L)
        ctx.check(s["cur"] and s["cur"]["age"] > 5000, f"after resting 6 s the arrow should be past its 5 s (the tile draws it only younger): {s['cur']}")
        ctx.note(f"resting: the arrow's last move {s['cur']['age']} ms ago, so it isn't drawn")
        stop_share(ctx, D, L)
        wait_status(ctx, "the share over in the extension", lambda s: not s["area"])
        D.no_errors(); L.no_errors()


# ---- s3 ---------------------------------------------------------------------------------------------------------------------------------
VIEW = """local tv = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000)
local t0, t1 = reaper.GetSet_ArrangeView2(P, false, 0, 0, 0, 0); local _, pos, page, _, max = reaper.JS_Window_GetScrollInfo(tv, "v")
local h = 0; for i = 0, reaper.CountTracks(P) - 1 do h = h + reaper.GetMediaTrackInfo_Value(reaper.GetTrack(P, i), "I_TCPH") end
return LV.out({ t0 = t0, t1 = t1, v = pos, page = page, max = max, h = h })"""


@scenario("s3 control: click, fader, wheel, keys", "rt-share 2nd 3", needs=("d", "l"))
def s3(ctx):
    test_track(ctx, "Ctl", fill=8)
    mark = ctx.log_marks(["d"])
    view0 = ctx.do("d", VIEW)
    ctx.cleanups.append(lambda: ctx.do("d", f"""local tv = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000)
reaper.GetSet_ArrangeView2(P, true, 0, 0, {view0['t0']}, {view0['t1']}); reaper.JS_Window_SetScrollPos(tv, "v", {view0['v']}); reaper.UpdateArrange(); return LV.out(true)"""))
    with two_pages(ctx) as ps:
        D, L = ps["d"], ps[WATCHER]
        n, fr = reaper_share(ctx)
        share(ctx, D, L, n)
        wait_status(ctx, "REAPER's window shared and matching", lambda s: s["area"] and s["can"])
        gate(ctx, "s3 control")
        raise_reaper(ctx)
        sleep(0.5)
        g = geo(ctx, "Ctl")
        name_at, vol_at = spot(g, "tcp.label", "tcp.name"), spot(g, "tcp.volume")
        blank = spot(g, "tcp")
        ctx.note(f"the track's row: {[(p[0], p[1], p[2]) for p in g['pts']][:24]}")
        ctx.check(blank and vol_at and name_at, f"the track's row lacks a blank TCP, its label or its volume (tcp, tcp.label, tcp.volume): {sorted({p[2] for p in g['pts']})}")
        for p in (blank, vol_at, name_at):
            ctx.check(W.root_at(*p) == main_hwnd(ctx), f"REAPER isn't on top at {p}: {W.title(W.root_at(*p))}")
        # before Allow: a click does nothing
        lmouse(L, pic_of(fr, *blank))
        ctx.check(not track_read(ctx, "Ctl")["sel"], "a click before Allow selected the track")
        st = ask_allow(ctx, D, L, "page")
        ctx.check("is in control" in D.ev("() => document.querySelector('#sharebar').textContent"), "the desktop's bar doesn't say who is in control")
        ctx.note(f"Allowed from the page: {st}")
        activate(ctx, L, fr, blank)
        # click
        lmouse(L, pic_of(fr, *blank))
        ctx.wait("the click to select the track", lambda: track_read(ctx, "Ctl")["sel"], timeout=5, every=0.5)
        ctx.note("the laptop's click selected the track")
        # fader: this layout's volume is a small knob (about 21 px); dragged up from its middle, then right
        k = knob(g) or vol_at
        changed = lambda: (lambda r: r["vol"] if abs(r["vol"] - 1) > 0.01 else None)(track_read(ctx, "Ctl"))
        v, how = None, None
        for how, to in (("up", (k[0], k[1] - 60)), ("right", (k[0] + 60, k[1]))):
            lmouse(L, pic_of(fr, *k), "drag", pic_of(fr, *to), steps=12)
            try:
                v = ctx.wait(f"the fader drag ({how}) to change the volume", changed, timeout=3, every=0.5)
                break
            except Fail:
                ctx.note(f"a drag {how} from the volume knob at {k} left the volume at {track_read(ctx, 'Ctl')['vol']}")
        if v is None:  # (tell a drag that doesn't take from input that doesn't reach the knob at all)
            lmouse(L, pic_of(fr, *k), "wheel", -120)
            sleep(1)
            w = track_read(ctx, "Ctl")["vol"]
            raise Fail(f"the laptop's drags on the volume knob at {k} didn't change the volume; the wheel over it then left it at {round(w, 3)} "
                       + ("(so input reaches the knob: REAPER's knob drag doesn't take the extension's absolute moves; see rt-l6.md)" if abs(w - 1) > 0.01
                          else "(input doesn't reach the knob at all)"))
        ctx.note(f"the laptop's fader drag ({how}): volume 1.0 -> {round(v, 3)}")
        # wheel over the arrange view: on this rig plain wheel is "View: Scroll vertically" (reaper-kb.ini KEY 255 248 989); a persona may map
        # it to a zoom, so any move counts: the vertical scroll, the time shown, or the tracks' heights (vertical zoom)
        tv = g["tv"]
        w0 = ctx.do("d", VIEW)
        ctx.check(w0["max"] - w0["page"] > 20, f"the arrange view has nothing to scroll (page {w0['page']}, max {w0['max']}): the set's filler tracks didn't take")
        moved = lambda r: (abs(r["t0"] - w0["t0"]) > 1e-6 or abs(r["t1"] - w0["t1"]) > 1e-6 or r["v"] != w0["v"] or r["h"] != w0["h"])
        lmouse(L, pic_of(fr, (tv[0] + tv[2]) // 2, (tv[1] + tv[3]) // 2), "wheel", 300)
        v1 = ctx.wait("the wheel to move the arrange view", lambda: (lambda r: r if moved(r) else None)(ctx.do("d", VIEW)), timeout=5, every=0.5)
        ctx.note(f"the laptop's wheel (3 notches down): arrange view {w0} -> {v1}")
        ctx.do("d", f"""local tv = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000)
reaper.GetSet_ArrangeView2(P, true, 0, 0, {w0['t0']}, {w0['t1']}); reaper.JS_Window_SetScrollPos(tv, "v", 0); reaper.CSurf_OnScroll(0, -500)
reaper.UpdateArrange(); return LV.out(true)""")  # (back to the top: the track's name is typed on next)
        sleep(0.5)
        # keys: double-click the name, End, z9, Enter
        g = geo(ctx, "Ctl")
        name_at = spot(g, "tcp.label", "tcp.name") or name_at
        lmouse(L, pic_of(fr, *name_at), "dbl")
        sleep(0.6)
        for k in ("End", "z", "9", "Enter"):
            lkey(L, k)
        want = T(ctx, "Ctl") + "z9"
        try:
            ctx.wait("keys to rename the track", lambda: track_read(ctx, "Ctl" + "z9"), timeout=6, every=0.5)
        except Fail:
            raise Fail(f"the typed name didn't land: the track reads {track_read(ctx, 'Ctl')}; foreground {W.title(W.foreground())[:60]}")
        ctx.note(f"the laptop's keys renamed the track to '{want}'")
        # Take back, then Allow from the strip
        press(D, "#sharebar", "Take back")
        st = wait_status(ctx, "control back", lambda s: not s["on"])
        ctx.note(f"Take back: why '{st['why']}'")
        st = ask_allow(ctx, D, L, "strip")
        ctx.note(f"Allowed from the strip's note: {st}")
        press(L, ".board-bar", "Stop controlling")
        wait_status(ctx, "control back after Stop controlling", lambda s: not s["on"])
        stop_share(ctx, D, L)
        log_errors(ctx, mark)
        D.no_errors(); L.no_errors()


# ---- s4 ---------------------------------------------------------------------------------------------------------------------------------
PATHS = ("own mouse", "Ctrl+Alt+Esc", "Take back", "RemoteControlStop", "Stop controlling", "3 minutes idle", "page quiet (lease)", "page closed")


@scenario("s4 every take-back path", "rt-share 2nd 4", needs=("d", "l"))
def s4(ctx):
    test_track(ctx, "Back")
    results = {}
    with two_pages(ctx) as ps:
        D, L = ps["d"], ps[WATCHER]
        n, fr = reaper_share(ctx)
        share(ctx, D, L, n)
        wait_status(ctx, "REAPER's window shared", lambda s: s["area"] and s["can"])
        g = None
        for path in PATHS:
            gate(ctx, f"s4 {path}")
            raise_reaper(ctx)
            if g is None:
                sleep(0.5)
                g = geo(ctx, "Back")
                blank = spot(g, "tcp") or spot(g, "tcp.label", "tcp.name")
                ctx.check(blank, f"no TCP found for the track: {g['pts'][:10]}")
            st = ask_allow(ctx, D, L, "page")
            activate(ctx, L, fr, blank)  # (REAPER in front: keys go only to it)
            lmouse(L, pic_of(fr, *blank))
            ctx.wait("the click to select the track", lambda: track_read(ctx, "Back")["sel"], timeout=5, every=0.5)
            hold = path != "Ctrl+Alt+Esc"  # (Shift held with Ctrl+Alt+Esc would read as Ctrl+Shift+Esc: Task Manager)
            if hold:
                lkey(L, "Shift", True)
                ctx.wait("the laptop's Shift held down on the desktop", lambda: W.key_down(W.VK_SHIFT), timeout=4, every=0.2)
            t0 = time.time()
            if path == "own mouse":
                sleep(2.5)  # (past the 2 s grace after Allow)
                W.own_mouse_move(30, 0); W.own_mouse_move(-30, 0); ours()
            elif path == "Ctrl+Alt+Esc":
                W.own_keys([W.VK_CONTROL, W.VK_MENU, W.VK_ESCAPE]); ours()
            elif path == "Take back":
                press(D, "#sharebar", "Take back")
            elif path == "RemoteControlStop":
                ctx.raw("d", "reaper.StudioSync_RemoteControlStop() return LV.out(true)")
            elif path == "Stop controlling":
                press(L, ".board-bar", "Stop controlling")
            elif path == "3 minutes idle":
                pass
            elif path == "page quiet (lease)":
                D.pg.route("**/api/input", lambda r: r.abort())
            elif path == "page closed":
                D.pg.close()
            st = wait_status(ctx, f"control back ({path})", lambda s: not s["on"], timeout=200 if path == "3 minutes idle" else 10)
            took = round(time.time() - t0, 1)
            if path == "3 minutes idle":
                _observe()
            up = not W.key_down(W.VK_SHIFT)
            if hold:
                L.pg.keyboard.up("Shift")
            unselect(ctx)
            if session(L):
                lmouse(L, pic_of(fr, *blank))
                sleep(1)
            else:
                ctx.note(f"{path}: the laptop's watching ended with it (nothing left to click on)")
            clicked = track_read(ctx, "Back")["sel"]
            results[path] = {"why": st["why"], "secs": took, "shift_up": up, "click_after": clicked}
            ctx.note(f"{path}: back in {took} s, why '{st['why']}', Shift {'let go' if up else 'STILL DOWN'}, a click after {'SELECTED the track' if clicked else 'did nothing'}")
            if not up:
                W.own_keys([W.VK_SHIFT], 0.05)  # (let go here, so nothing stays down)
            if path == "page quiet (lease)":
                D.pg.unroute("**/api/input")
                stop_share(ctx, D, L)
                share(ctx, D, L, n)
                wait_status(ctx, "REAPER's window shared again", lambda s: s["area"] and s["can"])
        L.no_errors()
    bad = {p: r for p, r in results.items() if not r["shift_up"] or r["click_after"] or (p == "page closed" and r["secs"] > 3.5)}
    ctx.check(not bad, f"take-back paths that failed: {bad}")


# ---- s5 ---------------------------------------------------------------------------------------------------------------------------------
COVER = r"""
import sys, tkinter as tk
x, y, out = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
r = tk.Tk(); r.overrideredirect(True); r.attributes('-topmost', True); r.geometry(f'160x60+{x - 80}+{y - 30}')
n = [0]
def hit(e): n[0] += 1; open(out, 'w').write(str(n[0]))
tk.Label(r, text='l6 cover', bg='#c33', fg='white').pack(fill='both', expand=True); r.bind_all('<Button>', hit)
open(out, 'w').write('0'); r.after(60000, r.destroy); r.mainloop()
"""


@scenario("s5 refusals: a window over REAPER, REAPER's dialog, Alt+Tab/Alt+F4", "rt-share 2nd 5", needs=("d", "l"))
def s5(ctx):
    test_track(ctx, "Ref")
    tmp = os.path.join(os.environ.get("TEMP", "."), f"l6-cover-{os.getpid()}")
    with two_pages(ctx) as ps:
        D, L = ps["d"], ps[WATCHER]
        n, fr = reaper_share(ctx)
        share(ctx, D, L, n)
        wait_status(ctx, "REAPER's window shared", lambda s: s["area"] and s["can"])
        gate(ctx, "s5 refusals")
        h = raise_reaper(ctx)
        sleep(0.5)
        g = geo(ctx, "Ref")
        blank, fxb = spot(g, "tcp") or spot(g, "tcp.label", "tcp.name"), spot(g, "tcp.fx")
        ctx.check(blank and fxb, f"no TCP / FX button found: {g['pts'][:14]}")
        ask_allow(ctx, D, L, "page")
        # a window over REAPER: the click lands nowhere
        with open(tmp + ".py", "w") as f:
            f.write(COVER)
        cov = subprocess.Popen([sys.executable, tmp + ".py", str(blank[0]), str(blank[1]), tmp + ".txt"])
        ctx.cleanups.append(lambda: (cov.poll() is None and cov.kill(), [os.path.exists(p) and os.remove(p) for p in (tmp + ".py", tmp + ".txt")]))
        ctx.wait("the cover window over REAPER", lambda: W.root_at(*blank) != h and os.path.exists(tmp + ".txt"), timeout=10, every=0.3)
        ctx.note(f"a window over REAPER at {blank}: {W.title(W.root_at(*blank))!r}")
        lmouse(L, pic_of(fr, *blank))
        sleep(1)
        hits, sel = open(tmp + ".txt").read().strip(), track_read(ctx, "Ref")["sel"]
        cov.kill(); cov.wait(5)
        ctx.note(f"the laptop's click there: the cover got {hits} click(s), the track {'selected' if sel else 'not selected'}")
        ctx.check(hits == "0" and not sel, f"a click on a window over REAPER went through: cover {hits}, selected {sel}")
        sleep(0.5)
        activate(ctx, L, fr, blank)
        # REAPER's own dialog: the FX button opens its chain; Escape (a key into REAPER's dialog) closes it
        lmouse(L, pic_of(fr, *fxb))
        chain = "local t = LV.track(P, %s); return LV.out(reaper.TrackFX_GetChainVisible(t))" % lua_str(T(ctx, "Ref"))
        close = "local t = LV.track(P, %s); if t then reaper.TrackFX_Show(t, 0, 0) end; return LV.out(true)" % lua_str(T(ctx, "Ref"))
        ctx.cleanups.append(lambda: ctx.do("d", close))
        cv = ctx.wait("the FX chain to open from the laptop's click", lambda: (lambda v: v if v != -1 else None)(ctx.do("d", chain)), timeout=6, every=0.5)
        fg = W.foreground()
        own = owners(fg)
        owned = any(hh == h for _, hh in own)
        ctx.note(f"the laptop opened the track's FX chain (chain visible: {cv}); in front: {W.title(fg)!r}, owner chain {own} "
                 f"({'owned by REAPER main' if owned else 'NOT owned by REAPER main'})")
        lkey(L, "Escape")
        try:
            ctx.wait("Escape from the laptop to close REAPER's FX window", lambda: not W.u32.IsWindowVisible(W.W.HWND(fg)) or W.foreground() != fg, timeout=4, every=0.5)
            ctx.note(f"Escape from the laptop reached REAPER's dialog (now in front {W.title(W.foreground())!r}, chain {ctx.do('d', chain)})")
        except Fail:
            raise Fail(f"Escape from the laptop didn't reach REAPER's FX window {W.title(fg)!r}: " + (
                "it is owned by REAPER's main window, so the extension passes keys to it: look at REAPER's handling" if owned else
                "it isn't owned by REAPER's main window, and the extension passes keys only to the shared window and what it owns (remotectl.cpp belongs)"))
        ctx.do("d", close)
        sleep(0.5)
        # Alt+Tab, Alt+Esc, Alt+F4 from the laptop, REAPER's main window in front: nothing changes
        activate(ctx, L, fr, blank)
        for combo in (("Alt", "Tab"), ("Alt", "Escape"), ("Alt", "F4")):
            lkey(L, combo[0], True); lkey(L, combo[1]); lkey(L, combo[0], False)
        sleep(1)
        alive = ctx.raw("d", "return LV.out(true)")
        front = W.foreground()
        lkey(L, "Escape")  # (each lone Alt press and release toggles REAPER's menu bar: this leaves it)
        ctx.note(f"after Alt+Tab, Alt+Esc, Alt+F4: in front {W.title(front)!r}, REAPER answers {alive}")
        ctx.check(front == h and alive is True, f"Alt+Tab/Esc/F4 changed something: front {W.title(front)!r}")
        press(L, ".board-bar", "Stop controlling")
        stop_share(ctx, D, L)
        D.no_errors(); L.no_errors()


# ---- s6 ---------------------------------------------------------------------------------------------------------------------------------
@scenario("s6 a non-REAPER window; the whole screen", "rt-share 2nd 6", needs=("d", "l"))
def s6(ctx):
    was = W.cursor()
    ctx.cleanups.append(lambda: W.set_cursor(*was))
    other = {"w": 820, "h": 610, "surface": "window"}
    with two_pages(ctx) as ps:
        D, L = ps["d"], ps[WATCHER]
        n, fr = reaper_share(ctx)
        share(ctx, D, L, other)
        sleep(3)
        st, ask = status(ctx), L.ev(HAS, [".board-bar", "Ask for control"])
        ctx.note(f"a window that isn't REAPER's (820x610): {st}; the laptop's Ask for control {ask}")
        ctx.check(not st["can"] and not st["cur"] and ask == "disabled", f"a non-REAPER window: {st}, Ask {ask}")
        stop_share(ctx, D, L)
        share(ctx, D, L, {"w": 1920, "h": 1080, "surface": "monitor"})
        st = wait_status(ctx, "the screen shared", lambda s: s["area"])
        sleep(2)
        ask = L.ev(HAS, [".board-bar", "Ask for control"])
        ctx.note(f"the whole screen: {st}; the laptop's Ask for control {ask}")
        ctx.check(ask == "disabled" and not st["can"], f"whole screen: control possible ({ask}, {st})")
        gate(ctx, "s6 pointer")
        W.set_cursor(480, 270); ours()  # (REAPER's screen, a quarter in)
        c = L.wait("the arrow on REAPER's screen", "() => { const s = [...ssCallTest.state().sessions.values()].find((s) => s.kind === 'screen' && s.role === 'callee'); return s && s.cur && Math.abs(s.cur.x - 0.25) < 0.01 && Math.abs(s.cur.y - 0.25) < 0.01 ? s.cur : null; }", timeout=10)
        ctx.note(f"the whole screen: the arrow at {round(c['x'], 3)}, {round(c['y'], 3)} for the pointer at a quarter of REAPER's screen")
        stop_share(ctx, D, L)
        share(ctx, D, L, other)
        W.set_cursor(fr[0] + fr[2] / 2, fr[1] + fr[3] / 2); ours()
        sleep(2)
        s = session(L)
        ctx.note(f"a non-REAPER window with the pointer over REAPER: the laptop's arrow {s['cur']}")
        ctx.check(s["cur"] is None, f"an arrow for a window that isn't REAPER's: {s['cur']}")
        stop_share(ctx, D, L)
        D.no_errors(); L.no_errors()


# ---- s7 ---------------------------------------------------------------------------------------------------------------------------------
HOPS = """local o = {}
for pi = 0, 99 do local pr = reaper.EnumProjects(pi); if not pr then break end
for k = 0, reaper.CountTracks(pr) - 1 do local t = reaper.GetTrack(pr, k)
  local _, v = reaper.GetSetMediaTrackInfo_String(t, "P_EXT:band_local", "", false)
  if v == "hop" then for j = 0, reaper.TrackFX_GetCount(t) - 1 do local w = reaper.TrackFX_GetFloatingWindow(t, j)
    local ps = {}; for i = 0, math.min(reaper.TrackFX_GetNumParams(t, j), 12) - 1 do ps[#ps + 1] = reaper.TrackFX_GetParam(t, j, i) end
    o[#o + 1] = { guid = reaper.GetTrackGUID(t), fxi = j, fx = select(2, reaper.TrackFX_GetFXName(t, j, "")), win = w and reaper.JS_Window_AddressFromHandle(w) or false, params = ps } end end end end
return LV.out(o)"""


@scenario("s7 a plug-in's window via Try, controlled", "rt-share 2nd 7", needs=("d", "l"))
def s7(ctx):
    add(ctx, "d", "Try")
    ctx.quiet()
    ctx.do(WATCHER, f"local t = LV.track(P, {lua_str(T(ctx, 'Try'))}); reaper.SetOnlyTrackSelected(t); return LV.out(true)")
    with two_pages(ctx, "plugins/try") as ps:
        D, L = ps["d"], ps[WATCHER]
        try:
            for p in (D, L):
                p.act("tryfx", {"want": True})
            L.act("tryfx", {"try": {"user": USER["d"], "key": PLUGIN}})
            end, a = time.time() + 60, None
            while time.time() < end:
                a = D.ev("(k) => ((ssTabs.topics.tryask || {}).asks || []).find((a) => a.key === k) || null", PLUGIN)
                if a or L.ev("(k) => ((ssTabs.topics.tryfx || {}).tries || []).some((t) => t.fx === k && t.params && t.params.length)", PLUGIN):
                    break
                sleep(1)
            if a:
                D.act("tryfx", {"allow": a["token"]})
            t = L.wait("the laptop's try loaded (its knobs)", "(k) => ((ssTabs.topics.tryfx || {}).tries || []).find((t) => t.fx === k && t.params && t.params.length) || null", PLUGIN, timeout=90)
            ctx.note(f"the laptop tries the desktop's {t.get('name') or PLUGIN} (token {t.get('token')})")
            L.wait("Show its window on the laptop's Try tab", "() => [...document.querySelectorAll('button')].some((b) => b.textContent === 'Show its window')", timeout=15)
            press(L, "body", "Show its window")
            D.wait("the desktop asked to show its window", "() => [...document.querySelectorAll('.ring button')].some((b) => b.textContent === 'Show it')", timeout=30)
            words = D.ev("() => document.querySelector('.call-rings').textContent")
            press(D, ".ring", "Show it")
            hop = ctx.wait("the plug-in's floating window on the desktop", lambda: next((h for h in ctx.do("d", HOPS) if h["win"]), None), timeout=15, every=0.5)
            fl, ft, fw, fh = W.frame(int(hop["win"]))
            ctx.note(f"asked: {words[:120]!r}; shown: {hop['fx']} at {fl},{ft} {fw}x{fh}")
            D.ev("(n) => { window.__l6next = n; }", {"w": fw, "h": fh, "surface": "window"})
            L.wait("the laptop watching it at once (no Watch)", "() => { const s = [...ssCallTest.state().sessions.values()].find((s) => s.kind === 'screen' && s.role === 'callee'); return s && s.state === 'live' && s.tile && s.tile.video.videoWidth > 0; }", timeout=60)
            st = wait_status(ctx, "the plug-in's window shared and matching", lambda s: s["area"] and s["can"])
            ctx.note(f"the extension: {st}; the desktop's bar: {D.ev('() => document.querySelector(\"#sharebar\").textContent')[:100]!r}")
            gate(ctx, "s7 control of the plug-in")
            _raise(int(hop["win"]))
            ask_allow(ctx, D, L, "page")
            before = hop["params"]
            moved = None
            for fy in (0.18, 0.26, 0.34, 0.42, 0.5, 0.58):
                if W.root_at(fl + fw * 0.6, ft + fh * fy) != W.root_at(fl + 5, ft + 5):
                    continue
                lmouse(L, [0.5, fy], "drag", [0.85, fy])
                now = next((h for h in ctx.do("d", HOPS) if h["guid"] == hop["guid"] and h["fxi"] == hop["fxi"]), None)
                if now and now["params"] != before:
                    moved = (fy, before, now["params"])
                    break
            ctx.check(moved, f"no slider of the plug-in moved from the laptop's drags (params {before})")
            ctx.note(f"the laptop's drag at {moved[0]} of the window moved a slider: {[round(x, 3) for x in moved[1]]} -> {[round(x, 3) for x in moved[2]]}")
            press(L, ".board-bar", "Stop controlling")
            stop_share(ctx, D, L)
        finally:
            for tr in (L.topic("tryfx") or {}).get("tries") or []:
                try:
                    L.act("tryfx", {"stop": tr["id"]})
                except Exception as e:
                    ctx.note(f"stop {tr.get('id')}: {e}")
        D.no_errors(); L.no_errors()


# ---- s8 ---------------------------------------------------------------------------------------------------------------------------------
@scenario("s8 pop-out, full screen there, back", "rt-share 2nd 8", needs=("d", "l"))
def s8(ctx):
    with two_pages(ctx) as ps:
        D, L = ps["d"], ps[WATCHER]
        n, fr = reaper_share(ctx)
        share(ctx, D, L, n)
        with L.context.expect_page(timeout=15000) as pi:
            press(L, ".board-bar", "Pop out")
        pop = pi.value
        pop.wait_for_function("() => !!document.querySelector('.pop-share .tile video') && document.documentElement.classList.contains('ss-pop-share')", timeout=15000)
        L.wait("the share out of the main page", "() => !document.querySelector('.call-big .tile')", timeout=10)
        tools = pop.evaluate("() => [...document.querySelectorAll('.pop-share .board-bar button')].map((b) => b.textContent)")
        ctx.note(f"popped out ({pop.url.split('?')[1][:40]}...): its tools {tools}")
        ctx.check("Ask for control" in tools and "Full screen" in tools, f"the pop-out's tools: {tools}")
        pop.evaluate("() => [...document.querySelectorAll('.pop-share .board-bar button')].find((b) => b.textContent === 'Full screen').click()")
        full = pop.wait_for_function("() => document.fullscreenElement && document.fullscreenElement.classList.contains('tile')", timeout=5000)
        ctx.note("full screen in the pop-out: the tile fills it")
        pop.evaluate("() => document.exitFullscreen()")
        pop.close()
        L.wait("the share back in the Video section", "() => !!document.querySelector('.call-big .tile video')", timeout=10)
        s = session(L)
        ctx.check(s and s["state"] == "live", f"after the pop-out closed: {s}")
        stop_share(ctx, D, L)
        D.no_errors(); L.no_errors()


@scenario("s9 mixed monitor scaling", "rt-share 2nd 9", needs=("d",))
def s9(ctx):
    raise Skip("the desktop's three monitors are all 100 % (96 dpi); a 150 % monitor means changing Windows' display scaling, a system "
               "setting this set doesn't touch")
