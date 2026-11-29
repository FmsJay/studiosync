"""rt-linkchecks 2.9: Ask to join and the studiosync:// links (docs/rt/rt-invite.md "Check in REAPER" 1-4, round 2's 3-4, rt-fix7's 3), on
the real web pages (headless Chrome, sets/_web.py) of the desktop (the asker) and LinuxBox (the one asked). LinuxBox keeps Live sync running
in a second scratch song, "LK Join" (made by the desktop the first time), so its page and its link reading work while "LK Checks" is closed
there; asked to join, it opens "LK Checks" in a new tab. The link handler is ticked on LinuxBox only (xdg-mime: James's OK for LinuxBox,
never the desktop or the laptop) the way Settings does it (urlhandler.install + ExtState "link handler"), and unticked after.
2.8 (the first copy over the link) isn't here: it needs a new studio, which adds a Syncthing folder on the desktop (services.new_band)."""
import subprocess, time
from live import scenario, Skip, Fail, lua_str, NAMES, SSH
from sets._lv import sleep, USER
from sets._lk import SONG, setup
from sets._web import page, pages, reach, CHROME_ARGS

JOIN = "LK Join"
_last_ask = {"at": 0.0}


def rmark(ctx, w):
    return ctx.raw(w, "return LV.out(LV.log_mark())")


def rsince(ctx, w, mark):
    return ctx.raw(w, f"return LV.out(LV.log_since({mark}))") or []


def x_has(ctx, song):
    return ctx.raw("x", f"local p = LV.proj({lua_str(song)}); return LV.out(p and {{ open = true, live = LV.live_running(p) }} or false)")


def x_close(ctx, song):
    return ctx.raw("x", f"return LV.out(LV.close_song({lua_str(song)}))", 60)


def x_open(ctx, song):
    return ctx.raw("x", f"LV.use_studio(); LV.close_empty(); return LV.out(LV.open_song({lua_str(song)}))", 120)


def ensure_join(ctx):
    """'LK Join' in the studio (published by the desktop once, as live.py song makes a song) and open with Live sync on LinuxBox; 'LK Checks'
    closed there. Its tab on the desktop is closed again (one less tab)."""
    r = ctx.raw("d", f"""
reaper.SetExtState("BandSync", "live audio deaf", "1", true); reaper.SetExtState("BandSync", "live audio mute", "1", true)
local root = LV.studio_root()
if reaper.file_exists(root .. "/" .. {lua_str(JOIN)} .. "/session.json") then return LV.out("there") end
local r = LV.publish_song({lua_str(JOIN)})
local band = LV.lib(); local sync = require("sync"); local cfg = {{ root = root, user = reaper.GetExtState("BandSync", "user") }}
sync.set_mode(cfg, {lua_str(JOIN)}, "main", "everyone", cfg.user)
return LV.out(r)""", 120)
    if r != "there":
        ctx.note(f"desktop: {JOIN} {r}")
        sleep(15)
        ctx.raw("d", f"return LV.out(LV.close_song({lua_str(JOIN)}))", 60)
    if not x_has(ctx, JOIN):
        ctx.note(f"LinuxBox: {JOIN} {x_open(ctx, JOIN)}")
        ctx.wait(f"Live sync running in {JOIN} on LinuxBox", lambda: (x_has(ctx, JOIN) or {}).get("live"), timeout=90, every=3)
    if x_has(ctx, SONG):
        ctx.note(f"LinuxBox: {SONG} {x_close(ctx, SONG)}")
    ctx.cleanups.append(lambda: x_has(ctx, SONG) or x_open(ctx, SONG))


def dm_count(ctx, text):
    """How many of the desktop's DM files mention `text` (its studio folder's _band/dm)."""
    return ctx.raw("d", f"""local root = LV.studio_root() .. "/_band/dm"; local n = 0
local function walk(d, depth)
  reaper.EnumerateFiles(d, -1); reaper.EnumerateSubdirectories(d, -1)
  local i = 0; while true do local f = reaper.EnumerateFiles(d, i); if not f then break end; i = i + 1
    local h = io.open(d .. "/" .. f, "rb"); if h then local s = h:read("a"); h:close(); local _, c = s:gsub({lua_str(text.replace("'", "%'"))}, ""); n = n + c end end
  if depth < 3 then local j = 0; while true do local s = reaper.EnumerateSubdirectories(d, j); if not s then break end; j = j + 1; walk(d .. "/" .. s, depth + 1) end end
end
walk(root, 0); return LV.out(n)""")


def ask_from_page(ctx, p, to, song):
    """The desktop's Home: Ask... on the project's row, pick `to`, Ask to join (the page's own buttons)."""
    p.wait(f"{song}'s row with Ask...", "(s) => [...document.querySelectorAll('#home .hprojects li.hproj')].some((li) => (li.querySelector('.hpname') || {}).textContent === s && li.querySelector('.iaskp'))", song, timeout=30)
    if not p.ev("(s) => { const li = [...document.querySelectorAll('#home .hprojects li.hproj')].find((l) => (l.querySelector('.hpname') || {}).textContent === s); return !!li.querySelector('.ipickbox'); }", song):
        p.ev("(s) => { const li = [...document.querySelectorAll('#home .hprojects li.hproj')].find((l) => (l.querySelector('.hpname') || {}).textContent === s); li.querySelector('.iaskp').click(); }", song)
    p.wait("the pick box", "(s) => { const li = [...document.querySelectorAll('#home .hprojects li.hproj')].find((l) => (l.querySelector('.hpname') || {}).textContent === s); const b = li && li.querySelector('.ipickbox button'); return b && !b.disabled; }", song)
    ok = p.ev("([s, u]) => { const li = [...document.querySelectorAll('#home .hprojects li.hproj')].find((l) => (l.querySelector('.hpname') || {}).textContent === s); const sel = li.querySelector('.ipickbox select'); if (![...sel.options].some((o) => o.value === u)) return [...sel.options].map((o) => o.value); sel.value = u; li.querySelector('.ipickbox button').click(); return true; }", [song, to])
    ctx.check(ok is True, f"{to} isn't in the Ask to join list: {ok}")
    _last_ask["at"] = time.time()


def bar_row(p, song):
    return p.ev("(s) => { const r = [...document.querySelectorAll('#home .ijoinbar .ijoinrow')].find((x) => x.textContent.includes('asks you to join ' + s)); return r ? r.textContent : null; }", song)


def _gap():
    left = 62 - (time.time() - _last_ask["at"])
    if left > 0:
        sleep(left)  # (one ask a minute to the same person: invite.ASK_GAP)


def _not_inside(ctx, p):
    p.wait("LinuxBox not counted inside LK Checks on the desktop", "(u) => { const t = ssTabs.topics.invite || {}; return t.people && !(t.inside || []).includes(u); }", USER["x"], timeout=90)


@scenario("i1 Ask to join: the bar, Decline, a second ask within a minute refused", "rt-invite 1, 2 (Decline, twice)", needs=("d", "x"))
def ask_decline(ctx):
    ensure_join(ctx)
    n0 = dm_count(ctx, "can't join right now")
    with pages(ctx, ["d", "x"], "studio/overview") as ps:
        D, X = ps["d"], ps["x"]
        _not_inside(ctx, D)
        ask_from_page(ctx, D, USER["x"], SONG)
        last = D.wait("the desktop's answer", "() => { const l = (ssTabs.topics.invite || {}).last; return l && Date.now() / 1000 - l.at < 30 ? l : null; }", timeout=15)
        ctx.note(f"the desktop's page: {last}")
        ctx.check(last.get("ok"), f"the ask wasn't made: {last}")
        row = X.wait("the join bar on LinuxBox's Home", "(s) => { const r = [...document.querySelectorAll('#home .ijoinbar .ijoinrow')].find((x) => x.textContent.includes('asks you to join ' + s)); return r ? r.textContent : null; }", SONG, timeout=60)
        ctx.note(f"LinuxBox's Home: {row!r}")
        ctx.check(row.startswith(USER["d"]) or "asks you to join" in row, f"the bar: {row!r}")
        # a second ask within the minute: refused, with a reason
        sleep(3.5)
        first = _last_ask["at"]
        ask_from_page(ctx, D, USER["x"], SONG)
        _last_ask["at"] = first  # (refused: the minute runs from the first ask)
        second = D.wait("the second ask's answer", "(t0) => { const l = (ssTabs.topics.invite || {}).last; return l && l.at > t0 ? l : null; }", int(last["at"]), timeout=15)
        ctx.note(f"the second ask: {second}")
        ctx.check(second.get("ok") is False and second.get("text"), f"a second ask within a minute wasn't refused with a reason: {second}")
        # Decline: nothing opens; the asker's DM gets "can't join right now"
        X.ev("(s) => { const r = [...document.querySelectorAll('#home .ijoinbar .ijoinrow')].find((x) => x.textContent.includes('asks you to join ' + s)); [...r.querySelectorAll('button')].find((b) => b.textContent === 'Decline').click(); }", SONG)
        sleep(8)
        ctx.check(not x_has(ctx, SONG), f"{SONG} opened on LinuxBox after Decline")
        ctx.wait("'can't join right now' in the desktop's DM", lambda: dm_count(ctx, "can't join right now") > n0, timeout=60, every=3)
        D.no_errors()
        X.no_errors()


@scenario("i2 Ask to join: Join opens the project in a new tab with Live sync", "rt-invite 2 (Join)", needs=("d", "x"))
def ask_join(ctx):
    ensure_join(ctx)
    _gap()
    with pages(ctx, ["d", "x"], "studio/overview") as ps:
        D, X = ps["d"], ps["x"]
        _not_inside(ctx, D)
        ask_from_page(ctx, D, USER["x"], SONG)
        X.wait("the join bar on LinuxBox's Home", "(s) => [...document.querySelectorAll('#home .ijoinbar .ijoinrow')].some((x) => x.textContent.includes('asks you to join ' + s))", SONG, timeout=60)
        t0 = time.time()
        X.ev("(s) => { const r = [...document.querySelectorAll('#home .ijoinbar .ijoinrow')].find((x) => x.textContent.includes('asks you to join ' + s)); [...r.querySelectorAll('button')].find((b) => b.textContent === 'Join').click(); }", SONG)
        ctx.wait(f"{SONG} open on LinuxBox with Live sync running", lambda: (x_has(ctx, SONG) or {}).get("live"), timeout=90, every=2)
        ctx.note(f"{SONG} open with Live sync on LinuxBox {time.time() - t0:.0f} s after Join")
        D.no_errors()
        X.no_errors()


def _xsh(cmd, timeout=60):
    from live import _x_ip
    r = subprocess.run(SSH + [f"studio@{_x_ip()}", cmd], capture_output=True, text=True, timeout=timeout)
    return (r.stdout + r.stderr).strip()


def _handler(ctx, on):
    return ctx.raw("x", f"""local band = LV.lib(); local uh = require("urlhandler")
local ok, why
if {'true' if on else 'false'} then ok, why = uh.install(uh.here(LV.scripts_dir()), uh.real_io()) else ok, why = uh.uninstall(uh.here(LV.scripts_dir()), uh.real_io()) end
if ok then reaper.SetExtState(band.SECTION, "link handler", {'"1"' if on else '""'}, true) end
return LV.out(ok and true or tostring(why))""")


def _member_link(ctx, song):
    return ctx.raw("x", f"local band = LV.lib(); return LV.out(require('invite').member_link(band.info(LV.studio_root()).id, {lua_str(song)}, 'main'))")


@scenario("i3 the link handler on LinuxBox: one REAPER, a link opens the project, two links two clicks, untick", "rt-invite 3; round 2 3, 4; rt-fix7 3", needs=("x",), wants=("d",))
def handler(ctx):
    ensure_join(ctx)
    ctx.cleanups.append(lambda: _handler(ctx, False))
    r = _handler(ctx, True)
    ctx.check(r is True, f"install: {r}")
    q = _xsh("xdg-mime query default x-scheme-handler/studiosync")
    ctx.note(f"xdg-mime default: {q!r}")
    ctx.check("studiosync-link.desktop" in q, f"xdg-mime default: {q!r}")
    link = _member_link(ctx, SONG)
    mx = rmark(ctx, "x")
    out = _xsh(f"DISPLAY=:0 xdg-open '{link}' >/dev/null 2>&1; sleep 4; pgrep -u $(id -u) -x reaper | wc -l")
    ctx.note(f"reaper processes after the click: {out.splitlines()[-1] if out else out}")
    ctx.check(out.splitlines()[-1].strip() == "1", f"a second REAPER started: {out}")
    ctx.wait(f"{SONG} open on LinuxBox from the link", lambda: (x_has(ctx, SONG) or {}).get("open"), timeout=60, every=2)
    said = [l[9:200] for l in rsince(ctx, "x", mx) if "(a link)" in l]
    ctx.note(f"LinuxBox's log: {said[-2:]}")
    ctx.check(said, "no '(a link)' line in LinuxBox's log")
    # two links, two clicks at once: one pending file each, read about LINK_EVERY (2 s) apart
    x_close(ctx, SONG)
    sleep(5)
    mx = rmark(ctx, "x")
    l2 = _member_link(ctx, JOIN)
    out = _xsh(f"DISPLAY=:0 xdg-open '{link}' >/dev/null 2>&1 & DISPLAY=:0 xdg-open '{l2}' >/dev/null 2>&1 & sleep 0.6; ls ~/.config/REAPER/StudioSync/link/ 2>/dev/null; wait")
    ctx.note(f"the link folder just after: {out!r}")
    ctx.wait("both links read", lambda: len([l for l in rsince(ctx, "x", mx) if "(a link)" in l]) >= 2, timeout=60, every=1)
    said = [l[:200] for l in rsince(ctx, "x", mx) if "(a link)" in l]
    ctx.note(f"read: {[l[9:120] for l in said]}")
    ctx.check((x_has(ctx, SONG) or {}).get("open"), f"{SONG} didn't open from the first link")
    # untick
    r = _handler(ctx, False)
    ctx.check(r is True, f"uninstall: {r}")
    q = _xsh("xdg-mime query default x-scheme-handler/studiosync; grep -c studiosync ~/.config/mimeapps.list 2>/dev/null; ls ~/.local/share/applications/studiosync-link.desktop 2>&1 | tail -1")
    ctx.note(f"after untick: {q!r}")
    ctx.check("studiosync-link.desktop" not in q.splitlines()[0] if q else True, f"still the default after untick: {q!r}")
    ctx.check("No such file" in q, f"the .desktop file is still there: {q!r}")


@scenario("i4 without the handler: join.html's Open in REAPER", "rt-invite 4", needs=("x",), wants=("d",))
def join_html(ctx):
    from playwright.sync_api import sync_playwright
    ensure_join(ctx)
    link = _member_link(ctx, SONG)
    q = link.split("?", 1)[1]
    with reach("x") as base, sync_playwright() as pw:
        b = pw.chromium.launch(headless=True, args=CHROME_ARGS, channel="chrome")
        try:
            pg = b.new_context(permissions=[]).new_page()
            errs = []
            pg.on("pageerror", lambda e: errs.append(str(e)))
            pg.goto(base + "join.html?" + q, wait_until="domcontentloaded", timeout=30000)
            pg.wait_for_function("() => document.getElementById('go') && !document.getElementById('go').disabled", timeout=15000)
            what = pg.text_content("#what")
            ctx.note(f"join.html says: {what!r}")
            ctx.check(SONG in (what or ""), f"join.html: {what!r}")
            t0 = time.time()
            pg.click("#go")
            pg.wait_for_function("() => (document.getElementById('note').textContent || '').length > 0", timeout=15000)
            ctx.note(f"after Open in REAPER: {pg.text_content('#note')!r}")
            ctx.wait(f"{SONG} open on LinuxBox", lambda: (x_has(ctx, SONG) or {}).get("live"), timeout=90, every=2)
            ctx.note(f"{SONG} open with Live sync {time.time() - t0:.0f} s after the press")
            ctx.check(not errs, f"page errors: {errs[:3]}")
        finally:
            b.close()
