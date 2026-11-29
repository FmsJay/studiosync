"""rt-notes: the web view's bell and strip (docs/rt/rt-notes.md, lib/webnotes.lua, lib/webui/notes.js) on each computer's own page (headless
Chrome, fake devices; sets/_web.py), with the panel closed first and checked still closed after. Each scenario runs on every computer of the
run, one after the other (`--on d,l,x`): what the panel's bar would show is put where the bar reads it (the print problem's and put-back's
ExtState, a log line), the note is found on the page, its real button pressed, and REAPER read back. n5 (a page naming a device) and n6
(another device's page) check the refusals. Nothing is let into a studio; Undo / Redo touch only the scenario's own track; Sync and exit saves
the test song (that is what it does) and ends with Stay, never Close or Quit."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, add, order, sleep, peer_ips
from sets._web import page, wsetup

setup = wsetup
STAMP = time.strftime("%H%M%S")

PRE = """
local band = LV.lib()
local b = band.binding(P)
local cfg = band.for_tab(band.settings(), b)
local function panel_alive() local t = tonumber(reaper.GetExtState("BandSync", "panel alive")); return t ~= nil and reaper.time_precise() - t < 4 end
"""


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def panel_closed(ctx, w):
    if lv(ctx, w, "local a = panel_alive(); if a then LV.run_script('StudioSync - Panel.lua') end return LV.out(a)"):
        ctx.note(f"{NAMES[w]}: the panel was open: closed for the check")
        ctx.wait("the panel closed", lambda: not lv(ctx, w, "return LV.out(panel_alive())"), timeout=20, every=1)


def still_closed(ctx, w):
    ctx.check(not lv(ctx, w, "return LV.out(panel_alive())"), f"{NAMES[w]}: the panel opened")


def note_js(kind):
    return f"() => {{ const n = window.ssNotes && ssNotes.get(); return !!n && (n.notes || []).some((x) => x.kind === {kind!r}); }}"


def press(p, kind, answer, where=".ssnotelist"):
    """Opens the bell's list and presses the note's button (the list is drawn from the topic: found afresh)."""
    if where == ".ssnotelist" and p.ev("() => document.querySelector('.ssnotelist').hidden"):
        p.pg.click(".ssbell")
    p.pg.click(f'{where} .ssnote[data-kind="{kind}"] button[data-a="{answer}"]')


@scenario("n1 print problem: OK / Try again on the page", "rt-notes 1", needs=())
def print_problem(ctx):
    for w in ctx.on:
        panel_closed(ctx, w)
        ctx.cleanups.append(lambda w=w: lv(ctx, w, 'reaper.DeleteExtState("BandSync", "print problem", false) return LV.out(true)'))
        put = f'band.set_ext_json(band.SECTION, "print problem", {{ text = "LV notes1 {STAMP}: a print didn\'t come out", at = os.time(), n = 1 }}, false) return LV.out(true)'
        lv(ctx, w, put)
        with page(ctx, w, "session/here") as p:
            p.wait("the print problem note", note_js("print"))
            ctx.check(p.ev("() => +document.querySelector('.ssbellcount').textContent") >= 1, f"{NAMES[w]}: the bell doesn't count it")
            lv(ctx, w, 'reaper.DeleteExtState("BandSync", "prints retry", false) return LV.out(true)')
            press(p, "print", "retry")
            ctx.wait("Try again: prints retry written, the note gone", lambda: lv(ctx, w,
                'return LV.out(reaper.GetExtState("BandSync", "prints retry") ~= "" and reaper.GetExtState("BandSync", "print problem") == "")'), timeout=15, every=1)
            p.wait("the note to leave the page", "() => !(ssNotes.get().notes || []).some((x) => x.kind === 'print')")
            lv(ctx, w, put)
            p.wait("the note again", note_js("print"))
            press(p, "print", "ok")
            ctx.wait("OK: hidden", lambda: lv(ctx, w, 'return LV.out(reaper.GetExtState("BandSync", "print problem") == "")'), timeout=15, every=1)
            p.no_errors()
        still_closed(ctx, w)


@scenario("n2 edits put back: Claim on the page", "rt-notes 2", needs=())
def put_back(ctx):
    for w in ctx.on:
        panel_closed(ctx, w)
        short = "Bass " + w
        add(ctx, w, short)
        name = T(ctx, short)
        ctx.cleanups.append(lambda w=w, name=name: lv(ctx, w, f'reaper.DeleteExtState("BandSync", "put back", false) return LV.out(LV.claim(b.song, {{ {lua_str(name)} }}, false, b.room))'))
        lv(ctx, w, f'band.set_ext_json(band.SECTION, "put back", {{ text = "LV notes1: your edit to " .. {lua_str(name)} .. " was put back", song = b.song, at = os.time(), claim = {lua_str(name)} }}, false) return LV.out(true)')
        with page(ctx, w, "session/here") as p:
            p.wait("the put-back note", note_js("putback"))
            label = p.ev("() => { const n = ssNotes.get().notes.find((x) => x.kind === 'putback'); return n.buttons.map((b) => b.label).join('|'); }")
            ctx.check(label == "OK|Claim " + name, f"{NAMES[w]}: its buttons: {label}")
            press(p, "putback", "claim")
            ctx.wait(f"{name} claimed on {NAMES[w]}", lambda: name in (lv(ctx, w, "local c = require('sync').my_claims(cfg, b.song, b.room) or {} return LV.out(c.tracks or {})") or []), timeout=20, every=1)
            ctx.check(lv(ctx, w, 'return LV.out(reaper.GetExtState("BandSync", "put back") == "")'), f"{NAMES[w]}: the note wasn't cleared")
            p.no_errors()
        still_closed(ctx, w)


def _local_ask(p, kind):
    return p.ev(f"() => {{ const n = (ssNotes.get().notes || []).find((x) => x.kind === 'local' && String(x.id).startsWith({kind + ':'!r})); return n ? n.text : null; }}")


def _answer_delete_if_asked(ctx, p, w):
    """Undoing a track in a song with few tracks is a big deletion: its own ask follows; Yes to it as well."""
    end = time.time() + 6
    while time.time() < end:
        if _local_ask(p, "delete"):
            ctx.note(f"{NAMES[w]}: the big-deletion ask followed: Yes")
            p.pg.click('.ssnotes .ssnote[data-kind="local"] button[data-a="yes"], .ssnotelist .ssnote[data-kind="local"] button[data-a="yes"]')
            return
        p.pg.wait_for_timeout(300)


@scenario("n3 Undo / Redo in the top bar, with their ask", "rt-notes 3", needs=())
def undo_redo(ctx):
    for w in ctx.on:
        panel_closed(ctx, w)
        add(ctx, w, "Undo " + w)
        ctx.quiet()
        sleep(4)
        with page(ctx, w, "session/here") as p:
            ctx.check(p.ev("() => !document.querySelector('.ssundo').hidden && !document.querySelector('.ssredo').hidden"), f"{NAMES[w]}: no Undo / Redo in the top bar")
            p.pg.click(".ssundo")
            t = p.wait("Undo's ask on the page", f"() => {{ const n = (ssNotes.get().notes || []).find((x) => x.kind === 'local'); return n && n.text; }}", timeout=20)
            ctx.note(f"{NAMES[w]}: {t[:120]}")
            press(p, "local", "no", ".ssnotes")
            p.wait("No: the ask gone", "() => !(ssNotes.get().notes || []).some((x) => x.kind === 'local')", timeout=15)
            sleep(3)
            ctx.check(("Undo " + w) in order(ctx, w), f"{NAMES[w]}: No changed something: {order(ctx, w)}")
            p.pg.click(".ssundo")
            p.wait("Undo's ask again", "() => (ssNotes.get().notes || []).some((x) => x.kind === 'local')", timeout=20)
            press(p, "local", "yes", ".ssnotes")
            _answer_delete_if_asked(ctx, p, w)
            ctx.wait("Yes: the track undone everywhere", lambda: all(("Undo " + w) not in order(ctx, v) for v in ctx.on), timeout=60)
            sleep(4)
            p.pg.click(".ssredo")
            p.wait("Redo's ask", "() => (ssNotes.get().notes || []).some((x) => x.kind === 'local')", timeout=20)
            press(p, "local", "yes", ".ssnotes")
            ctx.wait("Redo: the track back everywhere", lambda: all(("Undo " + w) in order(ctx, v) for v in ctx.on), timeout=60)
            p.no_errors()
        still_closed(ctx, w)


@scenario("n4 Sync and exit from the top bar, ending with Stay", "rt-notes 4", needs=())
def sync_and_exit(ctx):
    for w in ctx.on:
        panel_closed(ctx, w)
        with page(ctx, w, "session/here") as p:
            p.pg.click(".ssleaveb")
            p.wait("Sync and exit's box", "() => !document.querySelector('.ssleavebox').hidden")
            t0 = time.time()
            try:
                p.wait("it to finish", "() => { const j = ssNotes.get().leave; return j && j.finished; }", timeout=90)
            except Fail:
                ctx.note(f"{NAMES[w]}: not finished in 90 s: Stop waiting")
                p.pg.click('.ssleavebox button[data-a="Stop waiting"]')
                p.wait("finished after Stop waiting", "() => { const j = ssNotes.get().leave; return j && j.finished; }", timeout=20)
            lines = p.ev("() => (ssNotes.get().leave.lines || []).concat(ssNotes.get().leave.shut || []).join(' / ')")
            ctx.note(f"{NAMES[w]}: after {time.time() - t0:.0f} s: {lines}")
            ctx.check(p.ev("() => ssNotes.get().leave.buttons.includes('Stay')"), f"{NAMES[w]}: no Stay offered")
            p.pg.click('.ssleavebox button[data-a="Stay"]')
            p.wait("the box gone", "() => document.querySelector('.ssleavebox').hidden && !ssNotes.get().leave")
            p.no_errors()
        r = lv(ctx, w, "return LV.out({ open = P ~= nil, live = LV.live_running(P) })")
        ctx.check(r["open"] and r["live"], f"{NAMES[w]}: after Stay the song should stay open and syncing: {r}")
        still_closed(ctx, w)


@scenario("n5 Let <device> in: Autostart keeps the list, a page can't name a device", "rt-notes 5", needs=())
def join_asks(ctx):
    for w in ctx.on:
        panel_closed(ctx, w)
        real = lv(ctx, w, 'return LV.out(reaper.GetExtState("BandSync", "join asks"))')
        if real:
            ctx.note(f"{NAMES[w]}: a real join ask is waiting: not touched ({len(real)} bytes)")
            continue
        # (a stale list: Autostart's tools.join_tick writes the real one, empty here, within its 2 s pass, with the panel closed)
        lv(ctx, w, 'reaper.SetExtState("BandSync", "join asks", "[{\\"key\\":\\"LVFAKE\\",\\"id\\":\\"LVFAKE\\",\\"name\\":\\"LV\\",\\"text\\":\\"x\\"}]", false) return LV.out(true)')
        ctx.wait("Autostart's join list written again", lambda: lv(ctx, w, 'return LV.out(reaper.GetExtState("BandSync", "join asks") == "")'), timeout=15, every=1)
        marks = ctx.log_marks([w])
        with page(ctx, w, "session/here") as p:
            r = p.act("notes", {"kind": "join", "id": "MFZWI3D-BONSGYC-YLTMRWG-C43ENR5-QXGZDMM-FZWI3DP-BONSGYC-YLTMRWG", "answer": "let"})
            ctx.check(r is True, f"{NAMES[w]}: the action wasn't taken: {r}")
            ctx.wait("the answer refused (not an ask Syncthing listed)", lambda: ctx.log_since(w, marks, "that ask has gone"), timeout=15, every=1)
            p.no_errors()
        still_closed(ctx, w)


def _remote_url(ctx):
    tok = ctx.do("d", "local ok, s = pcall(reaper.StudioSync_WebUIStatus); return LV.out(ok and type(s) == 'string' and s:match('\"token\":\"(%x+)\"') or '')")
    if not tok:
        raise Skip("the web UI's phone-link token isn't readable here")
    return f"http://{peer_ips()[0]}:47281/?t={tok}"


@scenario("n6 a page on another device: notes shown, answers refused", "rt-notes 6", needs=("d",))
def remote_page(ctx):
    from playwright.sync_api import sync_playwright
    from sets._web import CHROME_ARGS
    w = "d"
    lv(ctx, w, f'band.set_ext_json(band.SECTION, "print problem", {{ text = "LV notes1 {STAMP} remote", at = os.time() }}, false) return LV.out(true)')
    ctx.cleanups.append(lambda: lv(ctx, w, 'reaper.DeleteExtState("BandSync", "print problem", false) return LV.out(true)'))
    url = _remote_url(ctx)
    marks = ctx.log_marks([w])
    with sync_playwright() as pw:
        b = pw.chromium.launch(headless=True, args=CHROME_ARGS, channel="chrome")
        try:
            pg = b.new_context(permissions=[]).new_page()
            pg.goto(url + "#session/here", wait_until="domcontentloaded", timeout=30000)
            pg.wait_for_function("() => window.ssNotes && ssNotes.get() && (ssNotes.get().notes || []).some((x) => x.kind === 'print')", timeout=30000)
            ctx.check(pg.evaluate("() => ssEnv.where") == "remote", "the tailnet page doesn't read as remote")
            ctx.check(pg.evaluate("() => document.querySelectorAll('.ssnotes button[data-a]').length") == 0, "answer buttons on a remote page")
            ctx.check(pg.evaluate("() => document.querySelector('.ssundo').hidden && document.querySelector('.ssleaveb').hidden"), "Undo or Sync and exit on a remote page")
            pg.evaluate("() => ssTabs.act('notes', { kind: 'print', id: 'print', answer: 'retry' })")
            ctx.wait("the answer refused", lambda: ctx.log_since(w, marks, "answer it on the computer itself"), timeout=15, every=1)
            ctx.check(lv(ctx, w, 'return LV.out(reaper.GetExtState("BandSync", "print problem") ~= "")'), "the remote page's answer was carried out")
        finally:
            b.close()
    ctx.note("the remote page was headless Chrome on the desktop at its Tailscale address with the phone-link token, as a phone gets it")


@scenario("n7 a toast for what StudioSync just did", "rt-notes 7", needs=())
def toast(ctx):
    for w in ctx.on:
        with page(ctx, w, "session/here") as p:
            p.pg.wait_for_timeout(1500)  # (the first look only notes where the log is)
            # (every toast the page is sent and shows, kept: a line logged just after ours replaces it, as the panel's toast does, and the
            # report says what was seen instead)
            p.ev("""() => { window.__lvToasts = []; const t = document.querySelector('.sstoast');
              new MutationObserver(() => { if (!t.hidden) window.__lvToasts.push(t.textContent); }).observe(t, { attributes: true, childList: true, characterData: true, subtree: true }); }""")
            words = f"LV notes1 {STAMP} toast on {w}"
            lv(ctx, w, f"band.log({lua_str(words)}) return LV.out(true)")
            try:
                p.wait("the toast", "(t) => window.__lvToasts.includes(t)", words, timeout=10)
            except Fail:
                ctx.note(f"{NAMES[w]}'s page showed: {p.ev('() => window.__lvToasts')}; its notes topic's toast: {p.topic('notes') and p.topic('notes').get('toast')}")
                raise
            p.wait("the toast to go", "() => document.querySelector('.sstoast').hidden", timeout=12)
            p.no_errors()
