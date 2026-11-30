"""rt-c6's checks (docs/rt/rt-c6.md; package C6 of docs/rt/remaining-2026-11-29.md): what only REAPER and its real web server can confirm.

  e1  eight pages of one browser on the desktop's own page share ONE event stream: the server's open connections go up by one, not eight
      (Chromium keeps six connections to a host: a seventh page used to hang); every page has the state and a change published now; the page
      holding the stream closes and another takes over; a page opened later is told everything so far.
  e2  REAPER's own windows: the docked view plus six pop-outs (opened by a nav topic with pop, as a REAPER action would ask) load, each its
      page's files, on one event stream between them; a seventh doesn't open inside REAPER (refused, or handed to the external browser:
      accepted and noted). The view is closed and put back as it was after.
  e3  a screen-control ask on the strip and the bell: a page says it shows an ask (the sharer's page's own message), the "ctl" note shows on
      every page, Deny goes back to the sharer through "share answer" and the rtc model.
  e4  the pill reads "live" with the song in front; Chat and the pill with no studio project in front (the laptop, an empty tab of this
      tool's, Autostart answering): Chat shows the studio's chat only, the pill says Sync off. Nothing is posted.
  e5  Try a bandmate's from another device (the desktop's tailnet address with the phone-link token): the sub opens with no Try, Add, Print or
      Stop; a hand-sent try is refused in the log.

Pages are headless Chrome (Playwright, the installed Chrome, fake media devices: no camera or microphone is ever opened). WC_LOCAL_PAGES
(sets/_web.py) serves this checkout's page files instead of the deployed ones in e1, e3, e4 and e5 (e2 is REAPER's own view: the deployed
files only)."""
import json, os, pathlib, time
from live import scenario, Skip, Fail, NoAnswer, lua_str, NAMES
from sets._lv import SONG, peer_ips
from sets._web import CHROME_ARGS, page, reach, _server
from sets._ld import setup as ld_setup

setup = ld_setup
STAMP = time.strftime("%H%M%S")


def status(ctx, w="d"):
    """The web server's own counts: open connections (event streams: every other answer closes its connection) and requests served."""
    s = ctx.raw(w, "local ok, s = pcall(reaper.StudioSync_WebUIStatus); return LV.out(ok and s or '')")
    try:
        j = json.loads(s)
    except Exception:
        raise NoAnswer(f"{NAMES[w]}: the web UI's status didn't read: {str(s)[:120]}")
    return int(j.get("clients") or 0), int(j.get("served") or 0)


def clients_now(ctx, w="d", reads=4):
    """The connections open now, the lowest of a few reads (an action or a file in flight counts for a moment)."""
    low = None
    for _ in range(reads):
        c = status(ctx, w)[0]
        low = c if low is None else min(low, c)
        time.sleep(0.4)
    return low


def publish(ctx, topic, obj, w="d"):
    """A topic straight into the server, as Lua publishes it (StudioSync_WebUIPublish: topic, json)."""
    return ctx.raw(w, f"reaper.StudioSync_WebUIPublish({lua_str(topic)}, {lua_str(json.dumps(obj))}) return LV.out(true)")


def streams_now(ctx, w="d"):
    """The event streams open now, dead ones reaped first. The server's thread for a stream notices a closed page only when a write to it fails
    (a change, or its ping every 15 s; on Windows the first write after the close can still succeed), and counts it until then: e2 on 0.67.3
    read a baseline with the closed docked view's stream still in it, and "seven windows add -1". So two changes go out first, a second
    apart. (The lvc6reap topic is the checks' own; set back to null after.)"""
    for i in range(2):
        publish(ctx, "lvc6reap", {"at": time.time(), "i": i}, w)
        time.sleep(1.2)
    return clients_now(ctx, w)


def local_pages(c, ctx, w):
    for name in filter(None, os.environ.get("WC_LOCAL_PAGES", "").split(",")):
        f = pathlib.Path(__file__).resolve().parents[3] / "lib" / "webui" / name
        c.route(f"**/{name}*", _server(f))
        ctx.note(f"{NAMES[w]}'s pages: {name} from this checkout (WC_LOCAL_PAGES), not the deployed copy")


@scenario("e1 eight pages of one browser on one event stream", "rt-c6 one stream (rt-ui9 / rt-uifix1: a seventh page hung)", needs=("d",))
def one_stream(ctx):
    from playwright.sync_api import sync_playwright
    w = "d"
    ctx.cleanups.append(lambda: (publish(ctx, "lvc6", None), publish(ctx, "lvc6reap", None)))
    with reach(w) as base, sync_playwright() as pw:
        b = pw.chromium.launch(headless=True, args=CHROME_ARGS, channel="chrome")
        try:
            c = b.new_context(permissions=[], viewport={"width": 900, "height": 700})
            local_pages(c, ctx, w)
            before = streams_now(ctx, w)
            ctx.note(f"connections open before: {before} (the docked view's stream and any other browser's count here)")
            routes = ["#session/here", "?pop=chat", "?pop=project/mixer", "?pop=project/sheet", "?pop=project/beat", "?pop=plugins", "?pop=call", "#history"]
            pgs, errs = [], []
            for r in routes:
                pg = c.new_page()
                pg.on("pageerror", lambda e: errs.append(str(e)))
                pg.goto(base + r, wait_until="domcontentloaded", timeout=30000)
                pgs.append(pg)
            for i, pg in enumerate(pgs):
                try:
                    pg.wait_for_function("() => window.ssTabs && ssTabs.topics.env && document.readyState === 'complete'", timeout=30000)
                except Exception:
                    raise Fail(f"page {i + 1} of 8 ({routes[i]}) didn't load or get the state: the seventh-page hang?")
            if not pgs[0].evaluate("() => !!window.ssStream"):
                raise Skip("the deployed app.js has no shared stream yet (needs the release with rt-c6, or WC_LOCAL_PAGES=app.js,tabs.js)")
            ctx.check(all(pg.evaluate("() => ssStream.shared") for pg in pgs), "a page without Web Locks or BroadcastChannel (its own stream)")
            lead = [i for i, pg in enumerate(pgs) if pg.evaluate("() => ssStream.leader")]
            ctx.check(len(lead) == 1, f"pages holding the stream: {lead}")
            after = streams_now(ctx, w)
            ctx.note(f"connections open with eight pages: {after}")
            ctx.check(after - before == 1, f"eight pages should add one event stream, not {after - before}")
            publish(ctx, "lvc6", {"stamp": STAMP + "a"})
            for i, pg in enumerate(pgs):
                try:
                    pg.wait_for_function("(s) => (ssTabs.topics.lvc6 || {}).stamp === s", arg=STAMP + "a", timeout=10000)
                except Exception:
                    raise Fail(f"page {i + 1} ({routes[i]}) didn't get a change published now")
            ctx.check(pgs[7].evaluate("() => ssTabs.act('health', { want: true }).then(() => true, () => false)"), "the eighth page's action didn't go through")
            # the page with the stream closes: another takes it over
            pgs.pop(lead[0]).close()
            end = time.time() + 15
            while time.time() < end and sum(1 for pg in pgs if pg.evaluate("() => ssStream.leader")) != 1:
                time.sleep(0.5)
            ctx.check(sum(1 for pg in pgs if pg.evaluate("() => ssStream.leader")) == 1, "nobody took the stream over")
            publish(ctx, "lvc6", {"stamp": STAMP + "b"})
            for pg in pgs:
                pg.wait_for_function("(s) => (ssTabs.topics.lvc6 || {}).stamp === s", arg=STAMP + "b", timeout=10000)
            ctx.check(streams_now(ctx, w) - before == 1, "after the handover: still one stream")
            late = c.new_page()
            late.goto(base + "?pop=chat", wait_until="domcontentloaded", timeout=30000)
            late.wait_for_function("(s) => window.ssTabs && (ssTabs.topics.lvc6 || {}).stamp === s && !ssStream.own", arg=STAMP + "b", timeout=20000)
            ctx.note("a page opened later had everything so far from the page with the stream, with no stream of its own")
            ctx.check(not errs, f"page errors: {errs[:3]}")
        finally:
            b.close()
    time.sleep(2)
    ctx.check(streams_now(ctx, w) <= before, "the stream didn't end with the browser")


DOCK_STATE = """
local id = reaper.NamedCommandLookup("_STUDIOSYNC_WEBUI_DOCK")
return LV.out({ dock = reaper.StudioSync_WebUIDock ~= nil, open = id ~= 0 and reaper.GetToggleCommandState(id) == 1 })"""
POPS = [("chat", "chat"), ("project", "mixer"), ("project", "sheet"), ("project", "beat"), ("plugins", "project"), ("project", "arrange")]


@scenario("e2 REAPER's docked view and six pop-outs on one stream", "rt-c6 pop-outs in REAPER (rt-ui8, rt-ui9)", needs=("d",))
def reaper_windows(ctx):
    w = "d"
    st = ctx.raw(w, DOCK_STATE)
    if not st["dock"]:
        raise Skip("this REAPER's extension has no docked view")
    was_open = st["open"]
    ctx.cleanups.append(lambda: publish(ctx, "lvc6reap", None))

    def put_back():
        ctx.raw(w, "reaper.StudioSync_WebUIDock(0) return LV.out(true)")
        time.sleep(2)
        if was_open:
            ctx.raw(w, "reaper.StudioSync_WebUIDock(1) return LV.out(true)")
    ctx.cleanups.append(put_back)
    ctx.raw(w, "reaper.StudioSync_WebUIDock(0) return LV.out(true)")  # (closed first: its pop-outs go with it, and the count starts clean)
    time.sleep(3)
    before, served0 = streams_now(ctx, w), status(ctx, w)[1]
    r = ctx.raw(w, "return LV.out(reaper.StudioSync_WebUIDock(1))")
    ctx.check(r == 1, f"the docked view didn't open: {r} ({ctx.raw(w, 'return LV.out(reaper.GetExtState([[BandSync]], [[web ui dock error]]))')})")
    ctx.wait("the docked view's page loaded (its files served, its stream open)", lambda: status(ctx, w)[1] - served0 > 20 and clients_now(ctx, w, 2) - before >= 1, timeout=40, every=1)
    time.sleep(3)  # (the page's own first look: its tabs, its first state)
    for i, (pg, sub) in enumerate(POPS):
        s0 = status(ctx, w)[1]
        publish(ctx, "nav", {"page": pg, "sub": sub, "at": int(ctx.raw(w, "return LV.out(os.time())")), "id": f"lvc6{STAMP}{i}", "pop": True})
        try:
            ctx.wait(f"pop-out {i + 1} ({pg}/{sub}) loaded its page", lambda: status(ctx, w)[1] - s0 > 20, timeout=30, every=1)
        except Fail:
            raise Fail(f"pop-out {i + 1} ({pg}/{sub}) didn't load a page: no window, or its files waited (the seventh-page hang)")
        time.sleep(1.5)
    time.sleep(3)
    now = streams_now(ctx, w)
    ctx.note(f"connections: {before} with the view closed, {now} with the docked view and six pop-outs")
    ctx.check(now - before == 1, f"seven REAPER windows should hold one event stream, not {now - before}")
    # A seventh pop-out must not open inside REAPER (it has six slots, extension/webui_dock.cpp POPS). Past them REAPER hands the window to the
    # external browser, which James accepts (11-30): another browser, its own connections and its own stream. Told apart by the stream: a
    # page inside REAPER shares REAPER's one stream, the external browser's page opens one of its own. A route not popped yet: chat/chat
    # again would name the first pop-out's window, which would load afresh inside REAPER.
    s0 = status(ctx, w)[1]
    publish(ctx, "nav", {"page": "plugins", "sub": "find", "at": int(ctx.raw(w, "return LV.out(os.time())")), "id": f"lvc6{STAMP}x", "pop": True})
    time.sleep(6)
    loaded = status(ctx, w)[1] - s0
    if loaded < 10:
        ctx.note("the seventh pop-out was refused by the page (nothing loaded)")
    else:
        after7 = streams_now(ctx, w)
        ctx.check(after7 - before >= 2, f"a seventh pop-out loaded a page ({loaded} files) with no stream of its own ({after7 - before} in all): "
                  "inside REAPER, an eighth window or one of the six loaded again (an external browser that already had a StudioSync page "
                  "open would share that page's stream and read the same: look at its tabs)")
        ctx.note(f"the seventh pop-out opened in the external browser (REAPER's six slots full): {loaded} files, its own stream; accepted. "
                 "That browser tab stays open: close it by hand")


@scenario("e3 a screen-control ask on the strip and the bell", "rt-c6 screen-control asks (rt-notes 'Untested / left')", needs=("d",), wants=("l",))
def control_ask(ctx):
    for w in ctx.on:
        call = f"lvc6-{STAMP}-{w}"
        ctx.cleanups.append(lambda w=w: ctx.raw(w, 'reaper.DeleteExtState("BandSync", "share answer", false) return LV.out(true)'))
        with page(ctx, w, "session/here") as p:
            r = p.act("rtc", {"t": "ctlask", "call": call, "user": "LV c6", "on": True})
            ctx.check(r is True, f"{NAMES[w]}: the ask wasn't taken: {r}")
            js = "(c) => { const n = window.ssNotes && ssNotes.get(); return !!n && (n.notes || []).some((x) => x.kind === 'ctl' && x.id === c); }"
            try:
                p.wait("the screen-control note", js, call, timeout=7)  # (an ask not renewed goes after 8 s: webcall.ASK_FOR)
            except Fail:
                raise Fail(f"{NAMES[w]}: no 'ctl' note (needs the release with rt-c6's lib/webnotes.lua)")
            words = p.ev("() => ssShell.words().words")
            ctx.check("LV c6 asks to control" in words, f"{NAMES[w]}: the strip's words don't name it: {words}")
            if p.ev("() => document.querySelector('.ssnotelist').hidden"):
                p.pg.click(".ssbell")
            p.pg.click(f'.ssnotelist .ssnote[data-kind="ctl"][data-id="{call}"] button[data-a="no"]')
            p.wait("the answer in the rtc model (the sharer's page acts on it)",
                   "(c) => ((ssTabs.topics.rtc || {}).answers || []).some((a) => a.call === c && a.yes === false)", call, timeout=15)
            p.wait("the note gone", "(c) => !(ssNotes.get().notes || []).some((x) => x.kind === 'ctl' && x.id === c)", call, timeout=15)
            ctx.check(ctx.raw(w, 'return LV.out(reaper.GetExtState("BandSync", "share answer") == "")'), f"{NAMES[w]}: 'share answer' wasn't taken by Live sync")
            p.no_errors()


@scenario("e4 the pill; Chat and the pill with no studio project in front", "rt-c6 pill (rt-ui2), Chat with no project (rt-ui2)", needs=("d", "l"))
def lobby_chat(ctx):
    with page(ctx, "d", "session/here") as p:
        p.wait("the pill to say live", "() => document.getElementById('conn').textContent === 'live'", timeout=15)
    # (the laptop: Autostart answers while no studio project is in front. LinuxBox has Autostart off. An empty tab of this tool's in front,
    # closed again after; nothing posted in the studio's chat)
    w = "l"
    ctx.cleanups.append(lambda: ctx.raw(w, "local n = LV.close_empty(); local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end return LV.out(n)", 60))
    r = ctx.raw(w, """reaper.Main_OnCommand(40859, 0)
LV.load_into(reaper.EnumProjects(-1), LV.empty_rpp())
local _, s = reaper.GetProjExtState(reaper.EnumProjects(-1), "BandSync", "song")
return LV.out(s)""")
    ctx.check(r == "", f"the new tab in front is a studio song: {r}")
    with page(ctx, w, "studio/overview") as p:
        p.wait("the lobby's env with the studio named", "() => { const e = ssTabs.topics.env || {}; return !!e.studio && !(e.front || {}).live && !(e.front || {}).project; }", timeout=60)
        conn = p.wait("the pill to say Sync off", "() => { const t = document.getElementById('conn').textContent; return t.startsWith('Sync off') ? t : null; }", timeout=20)
        ctx.note(f"the laptop's pill with no studio project in front: {conn}")
        p.wait("Chat's tab to show", "() => ssTabs.list().some((t) => t.name === 'chat' && t.ok)", timeout=20)
        p.go("chat/chat")
        p.wait("the conversation list (Autostart's chat_index)", "() => !!ssTabs.topics.chat_index", timeout=30)
        chips = p.wait("Here: the studio only", "() => { const s = [...document.querySelectorAll('.cchip[data-scope]')].map((b) => b.dataset.scope); return s.includes('band') && !s.includes('song') && !s.includes('room') ? s : null; }", timeout=20)
        ctx.note(f"chips: {chips}")
        p.wait("the studio's chat (chat_band) built for the page", "() => !!(ssTabs.topics.chat_band && Array.isArray(ssTabs.topics.chat_band.msgs))", timeout=30)
        p.no_errors()



@scenario("e5 Try a bandmate's from another device", "rt-c6 Try's knobs from another device (rt-ui10a)", needs=("d",))
def try_remote(ctx):
    from playwright.sync_api import sync_playwright
    w = "d"
    tok = ctx.do(w, "local ok, s = pcall(reaper.StudioSync_WebUIStatus); return LV.out(ok and type(s) == 'string' and s:match('\"token\":\"(%x+)\"') or '')")
    if not tok:
        raise Skip("the web UI's phone-link token isn't readable here")
    url = f"http://{peer_ips()[0]}:47281/?t={tok}"
    marks = ctx.log_marks([w])
    with sync_playwright() as pw:
        b = pw.chromium.launch(headless=True, args=CHROME_ARGS, channel="chrome")
        try:
            c = b.new_context(permissions=[])
            local_pages(c, ctx, w)
            pg = c.new_page()
            pg.goto(url + "#plugins/try", wait_until="domcontentloaded", timeout=30000)
            pg.wait_for_function("() => window.ssTabs && ssTabs.route", timeout=30000)
            ctx.check(pg.evaluate("() => ssEnv.where") == "remote", "the tailnet page doesn't read as remote")
            try:
                pg.wait_for_function("() => ssTabs.route() === 'plugins/try'", timeout=20000)
            except Exception:
                raise Fail(f"another device's page didn't open Try a bandmate's (it shows {pg.evaluate('() => ssTabs.route()')}): needs the release with rt-c6's tabs.js")
            ctx.check(pg.evaluate("() => !!document.querySelector('.tfaway') && document.querySelector('.tfsearch').hidden"), "the search to try one shows on another device")
            ctx.check(pg.evaluate("() => document.querySelectorAll('.tftry .tfhead button').length") == 0, "Add, Print or Stop shows on another device")
            pg.evaluate("() => ssTabs.act('tryfx', { try: { user: 'LV c6', key: 'VST: none' } })")
            ctx.wait("the hand-sent try refused", lambda: ctx.log_since(w, marks, "only from this computer's own page"), timeout=15, every=1)
        finally:
            b.close()
    ctx.note("the remote page was headless Chrome on the desktop at its Tailscale address with the phone-link token, as a phone gets it")
