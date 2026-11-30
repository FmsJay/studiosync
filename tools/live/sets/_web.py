"""The web pages of a computer's own StudioSync, driven with headless Chrome from the desktop (Playwright, the installed Chrome: nothing
downloaded; fake media devices: no camera or microphone is ever opened). Shared by the rt-webchecks sets (wcedit, wcsheet, wcdraw, wchist,
wcchat).

The desktop's page is its own http://127.0.0.1:47281/. The laptop's and LinuxBox's are reached as their own computer sees itself, a page on
127.0.0.1: an ssh tunnel to their 127.0.0.1:47281, and in front of it a small proxy on the desktop that writes the Host and Origin the
extension expects of a page on its own computer (webui_auth: Host 127.0.0.1:47281, Origin the same). So the page is "local" there (no phone
link token involved, nothing printed) and has what a page in that computer's own browser has."""
import contextlib, os, pathlib, socket, subprocess, threading, time
from live import Fail, Skip, NoAnswer, NAMES, SSH

CHROME_ARGS = ["--use-fake-ui-for-media-stream", "--use-fake-device-for-media-stream", "--mute-audio", "--autoplay-policy=user-gesture-required"]
LOCAL = "http://127.0.0.1:47281/"
PORT = {"l": 47291, "x": 47293, "m": 47295}  # the desktop-side proxy each remote computer's page is reached on (its tunnel is PORT + 1)


def _free(port):
    with socket.socket() as s:
        return s.connect_ex(("127.0.0.1", port)) != 0


def _pipe(a, b):
    try:
        while True:
            d = a.recv(65536)
            if not d:
                break
            b.sendall(d)
    except OSError:
        pass
    finally:
        for s in (a, b):
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass


def _head(sock, buf):
    while b"\r\n\r\n" not in buf:
        d = sock.recv(65536)
        if not d:
            return None, buf
        buf += d
    i = buf.index(b"\r\n\r\n") + 4
    return buf[:i], buf[i:]


def _fix(head):
    """A request's head as a page on the computer itself sends it: Host and Origin 127.0.0.1:47281."""
    out, n, up = [], 0, False
    for line in head.split(b"\r\n"):
        low = line.lower()
        if low.startswith(b"host:"):
            line = b"Host: 127.0.0.1:47281"
        elif low.startswith(b"origin:"):
            line = b"Origin: http://127.0.0.1:47281"
        elif low.startswith(b"content-length:"):
            n = int(line.split(b":", 1)[1].strip() or 0)
        elif low.startswith(b"upgrade:"):
            up = True
        out.append(line)
    return b"\r\n".join(out), n, up


def _serve(cli, tport):
    try:
        up = socket.create_connection(("127.0.0.1", tport), timeout=10)
        up.settimeout(None)
    except OSError:
        cli.close()
        return
    threading.Thread(target=_pipe, args=(up, cli), daemon=True).start()
    buf = b""
    try:
        while True:  # (each request on the connection: its head fixed, its body passed as it is)
            head, buf = _head(cli, buf)
            if head is None:
                break
            head, n, upgrade = _fix(head)
            up.sendall(head)
            while len(buf) < n:
                d = cli.recv(65536)
                if not d:
                    break
                buf += d
            up.sendall(buf[:n])
            buf = buf[n:]
            if upgrade:  # (a WebSocket: raw both ways from here)
                if buf:
                    up.sendall(buf)
                _pipe(cli, up)
                return
    except OSError:
        pass
    finally:
        for s in (cli, up):
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass


@contextlib.contextmanager
def reach(w):
    """-> the base URL of computer w's web UI as seen from the desktop (a page local to w)."""
    if w == "d":
        yield LOCAL
        return
    pport, tport = PORT[w], PORT[w] + 1
    if not (_free(pport) and _free(tport)):
        raise NoAnswer(f"{NAMES[w]}: ports {pport}/{tport} on the desktop are in use (another run's tunnel?)")
    if w in ("l", "m"):
        dest = ["laptop" if w == "l" else "mac"]
    else:
        from live import _x_ip
        dest = [f"studio@{_x_ip()}"]
    tun = subprocess.Popen(SSH + ["-o", "ExitOnForwardFailure=yes", "-N", "-L", f"127.0.0.1:{tport}:127.0.0.1:47281"] + dest,
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    lsn = socket.socket()
    lsn.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    lsn.bind(("127.0.0.1", pport))
    lsn.listen(32)
    stop = threading.Event()

    def accept():
        lsn.settimeout(0.5)
        while not stop.is_set():
            try:
                c, _ = lsn.accept()
            except (socket.timeout, OSError):
                continue
            threading.Thread(target=_serve, args=(c, tport), daemon=True).start()
    threading.Thread(target=accept, daemon=True).start()
    try:
        for _ in range(60):
            if not _free(tport):
                break
            if tun.poll() is not None:
                raise NoAnswer(f"{NAMES[w]}: the ssh tunnel to its web UI didn't start")
            time.sleep(0.25)
        yield f"http://127.0.0.1:{pport}/"
    finally:
        stop.set()
        lsn.close()
        tun.terminate()
        try:
            tun.wait(10)
        except subprocess.TimeoutExpired:
            tun.kill()


class Page:
    """One browser page on computer w's web UI, with what went wrong on it (page errors, console errors) kept for the report."""

    def __init__(self, ctx, w, pg, base):
        self.ctx, self.w, self.pg, self.base = ctx, w, pg, base
        self.errors = []
        pg.on("pageerror", lambda e: self.errors.append(f"pageerror: {e}"))
        pg.on("console", lambda m: m.type == "error" and self.errors.append(f"console: {m.text[:300]}"))
        pg.on("dialog", lambda d: self._dialog(d))
        self.answers = []  # what the next prompt()s answer (None: dismiss)

    def _dialog(self, d):
        a = self.answers.pop(0) if self.answers else ""
        self.ctx.note(f"{NAMES[self.w]}'s page asked: {d.message[:120]!r}" + ("" if a is None else f" -> {a!r}"))
        d.dismiss() if a is None else d.accept(a) if d.type == "prompt" else d.accept()

    def go(self, route):
        self.pg.evaluate("(r) => ssTabs.go(r)", route)
        self.pg.wait_for_function("(r) => ssTabs.route() === r", arg=route, timeout=15000)

    def ev(self, js, arg=None):
        return self.pg.evaluate(js, arg)

    def act(self, topic, obj):
        """An action exactly as the page's own ssTabs.act posts it."""
        return self.pg.evaluate("([t, o]) => ssTabs.act(t, o).then(() => true, (e) => String(e))", [topic, obj])

    def topic(self, name):
        return self.pg.evaluate("(n) => ssTabs.topics[n] === undefined ? null : ssTabs.topics[n]", name)

    def wait(self, what, js, arg=None, timeout=20):
        end, last = time.time() + timeout, None
        while time.time() < end:
            last = self.pg.evaluate(js, arg)
            if last:
                return last
            self.pg.wait_for_timeout(250)
        raise Fail(f"{NAMES[self.w]}'s page: timed out after {timeout} s waiting for {what} (last: {str(last)[:200]})")

    def shot(self, name):
        """A screenshot into the reports folder (evidence), -> its path."""
        import pathlib
        p = pathlib.Path(__file__).resolve().parents[1] / "reports" / "shots" / f"{time.strftime('%Y%m%d-%H%M%S')}-{name}.png"
        p.parent.mkdir(parents=True, exist_ok=True)
        self.pg.screenshot(path=str(p))
        self.ctx.note(f"screenshot: {p.name}")
        return str(p)

    def no_errors(self):
        errs = [e for e in self.errors if "favicon" not in e]
        self.ctx.check(not errs, f"{NAMES[self.w]}'s page had errors: {errs[:4]}")


def _server(f):
    """A route handler serving file f (Playwright hands a handler as many arguments as it names: the route alone here)."""
    return lambda route: route.fulfill(path=str(f), content_type="text/javascript" if f.suffix == ".js" else None)


@contextlib.contextmanager
def pages(ctx, ws, route, width=1280, height=820, mobile=False):
    """{w: Page} for each computer in ws, each on its own web UI at `route` (one Chrome, a context per page)."""
    from playwright.sync_api import sync_playwright
    with contextlib.ExitStack() as st:
        bases = {w: st.enter_context(reach(w)) for w in ws}
        pw = st.enter_context(sync_playwright())
        b = pw.chromium.launch(headless=True, args=CHROME_ARGS, channel="chrome")
        st.callback(b.close)
        out = {}
        for w in ws:
            opts = dict(permissions=[], viewport={"width": width, "height": height})
            if mobile:
                opts.update(is_mobile=True, has_touch=True, device_scale_factor=2)
            c = b.new_context(**opts)
            # WC_LOCAL_PAGES=sheet.js,draw.js: those page files from this checkout's lib/webui, not the computer's own (deployed) copy: a page
            # fix tried on the real REAPER before it's released. Said in the report.
            for name in filter(None, os.environ.get("WC_LOCAL_PAGES", "").split(",")):
                f = pathlib.Path(__file__).resolve().parents[3] / "lib" / "webui" / name
                c.route(f"**/{name}*", _server(f))
                ctx.note(f"{NAMES[w]}'s page: {name} from this checkout (WC_LOCAL_PAGES), not the deployed copy")
            pg = c.new_page()
            p = Page(ctx, w, pg, bases[w])
            pg.goto(bases[w] + "#" + route, wait_until="domcontentloaded", timeout=30000)
            pg.wait_for_function("() => window.ssTabs && ssTabs.route", timeout=30000)
            try:
                pg.wait_for_function("(r) => ssTabs.route() === r", arg=route, timeout=20000)
            except Exception:
                raise Fail(f"{NAMES[w]}'s page didn't show {route} (it shows {pg.evaluate('() => ssTabs.route()')}; tabs: "
                           f"{[t['name'] + ('' if t['ok'] else '(not here)') for t in pg.evaluate('() => ssTabs.list()')]})")
            out[w] = p
        yield out


@contextlib.contextmanager
def page(ctx, w, route, **kw):
    with pages(ctx, [w], route, **kw) as ps:
        yield ps[w]


def ensure_song(ctx):
    """The test song open on every computer of the run, live audio muted and deafened first, the room Open: the first computer makes the
    song when the studio hasn't got it (Publish session, as live.py song does on the desktop), the others open it."""
    for w in ctx.on:
        r = ctx.raw(w, """
reaper.SetExtState("BandSync", "live audio deaf", "1", true)
reaper.SetExtState("BandSync", "live audio mute", "1", true)
if LV.proj(SONG) then return LV.out("open") end
local root = LV.studio_root()
local r = reaper.file_exists(root .. "/" .. SONG .. "/session.json") and LV.open_song(SONG) or LV.publish_song(SONG)
local band = LV.lib(); local sync = require("sync")
local cfg = { root = root, user = reaper.GetExtState("BandSync", "user") }
if sync.mode(cfg, SONG, "main") ~= "everyone" then sync.set_mode(cfg, SONG, "main", "everyone", cfg.user); r = r .. ", room set to Open" end
return LV.out(r)""", 120)
        if r != "open":
            ctx.note(f"{NAMES[w]}: {r}")
            time.sleep(12)


def wsetup(ctx):
    from sets._lv import setup
    ensure_song(ctx)
    setup(ctx)
