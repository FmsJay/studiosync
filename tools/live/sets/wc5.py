"""rt-chathist (WP5 of docs/rt/rt-parity.md, docs/rt/rt-chathist.md): Chat's notes and likes, History's leftovers, Rooms' counts and Who's away on
a real REAPER through each computer's own web page (headless Chrome, fake devices; sets/_web.py). Each scenario runs on the first computer of the
run (`--on l --song "WC Checks"`, or `--on d,l`); k7 needs the desktop (its page at its Tailscale address, as a phone gets it). What a scenario
writes carries "wc5" and is taken away after: its notes' event files and resolved ticks, the side room it opened (its tab closed without saving,
the room archived), the Everyone filter put back to everyone. Nothing is recorded, played or sent outside the studio."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, add, sleep, peer_ips
from sets._web import page, wsetup

SONG = "WC Checks"
setup = wsetup
MARK = "wc5"
STAMP = time.strftime("%H%M%S")

PRE = """
local band = LV.lib()
local b = band.binding(P)
local cfg = band.for_tab(band.settings(), b)
local sync = require("sync")
"""


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def solo(ctx):
    return ctx.on[0]


def my_events(ctx, w, kind):
    """This set's notes or likes in the room's history on w: [{ id, text, pos, take, item, len }] (the event files, read afresh)."""
    r = lv(ctx, w, f"""
local dir = sync.room_dir(cfg, b.song, b.room) .. "/events"
reaper.EnumerateFiles(dir, -1)
local o = {{}}
for i = 0, 99999 do
  local f = reaper.EnumerateFiles(dir, i); if not f then break end
  local ev = band.read_json(dir .. "/" .. f)
  if type(ev) == "table" and ev.type == {lua_str(kind)} and ev.user == cfg.user and (ev.text or ""):find({lua_str(MARK)}, 1, true) or (type(ev) == "table" and ev.type == "like" and {lua_str(kind)} == "like" and ev.user == cfg.user and ev.time and ev.time >= os.date("!%Y-%m-%dT%H:%M:%SZ", os.time() - 120)) then
    o[#o + 1] = {{ id = ev.id, text = ev.text, pos = ev.pos, take = ev.take, item = ev.item, len = ev.len, file = f }}
  end
end
return LV.out(o)""")
    return r if isinstance(r, list) else []


def drop_events(ctx, w, ids):
    """Clean-up: this set's note / like event files and their resolved ticks, on w."""
    def go():
        lv(ctx, w, f"""
local dir = sync.room_dir(cfg, b.song, b.room) .. "/events"
for _, id in ipairs({{{",".join(lua_str(i) for i in ids)}}}) do
  os.remove(dir .. "/" .. id .. ".json")
  os.remove(band.song_dir(cfg, b.song) .. "/chat/resolved/" .. id .. ".json")
end
return LV.out(true)""")
    return go


def all_tab(p):
    p.pg.click(".cchip[data-scope=song]")
    p.pg.click(".ckinds button:has-text('All')")
    p.wait("the notes form", "() => { const f = document.querySelector('.cnoteform'); return !!f && !f.hidden; }", timeout=20)


@scenario("k1 Note at cursor and Note on the selected take, from the page", "rt-chathist chat 1", needs=())
def note_here(ctx):
    w = solo(ctx)
    add(ctx, w, "Notes")
    ctx.do(w, f"reaper.SelectAllMediaItems(P, false); reaper.SetEditCurPos2(P, 3.25, false, false); LV.midi_item(P, {lua_str(T(ctx, 'Notes'))}, 8, 4) reaper.SelectAllMediaItems(P, false) return LV.out(true)")
    ids = []
    ctx.cleanups.append(lambda: drop_events(ctx, w, ids)())
    with page(ctx, w, "chat/chat") as p:
        all_tab(p)
        p.wait("Note at cursor (no take selected)", "() => [...document.querySelectorAll('.cnoteform button')].some((b) => b.textContent === 'Note at cursor')", timeout=20)
        text = f"{MARK} at the cursor {STAMP}"
        p.pg.fill(".cnoteform input", text)
        p.pg.click(".cnoteform button[type=submit]")
        ev = ctx.wait("the note in the room's history", lambda: next((e for e in my_events(ctx, w, "note") if e["text"] == text), None), timeout=20, every=1)
        ids.append(ev["id"])
        ctx.note(f"note {ev['id']}: pos {ev['pos']}, take {ev.get('take')}")
        ctx.check(abs((ev["pos"] or -1) - 3.25) < 0.01 and not ev.get("take") and not ev.get("item"), f"Note at cursor isn't at the edit cursor: {ev}")
        # select the take: the button says so, and the note goes on it
        ctx.do(w, f"local t = LV.track(P, {lua_str(T(ctx, 'Notes'))}); reaper.SelectAllMediaItems(P, false); reaper.SetMediaItemSelected(reaper.GetTrackMediaItem(t, 0), true); reaper.SetEditCurPos2(P, 9, false, false); reaper.UpdateArrange() return LV.out(true)")
        p.wait("Note on selected take", "() => [...document.querySelectorAll('.cnoteform button')].some((b) => b.textContent === 'Note on selected take')", timeout=20)
        ctx.note(f"the page says: {p.ev('() => document.querySelector(\".cnotesel\").textContent')!r}")
        text2 = f"{MARK} on the take {STAMP}"
        p.pg.fill(".cnoteform input", text2)
        p.pg.click(".cnoteform button[type=submit]")
        ev2 = ctx.wait("the note on the take", lambda: next((e for e in my_events(ctx, w, "note") if e["text"] == text2), None), timeout=20, every=1)
        ids.append(ev2["id"])
        ctx.note(f"note {ev2['id']}: pos {ev2['pos']}, take {ev2.get('take')}, item {ev2.get('item')}")
        ctx.check(ev2.get("take") or ev2.get("item"), f"the note isn't on the selected take: {ev2}")
        ctx.check(abs((ev2["pos"] or -1) - 9) < 0.01, f"the note on the take isn't at the cursor over it: {ev2}")
        p.wait("both notes in All", "(t) => document.querySelector('.clist.call').textContent.includes(t)", text2, timeout=30)
        p.no_errors()


@scenario("k2 Like the selected take; resolve a note; Go", "rt-chathist chat 2", needs=())
def like_resolve_go(ctx):
    w = solo(ctx)
    add(ctx, w, "Likes")
    ctx.do(w, f"local it = LV.midi_item(P, {lua_str(T(ctx, 'Likes'))}, 6, 4); reaper.SelectAllMediaItems(P, false); reaper.SetMediaItemSelected(it, true); reaper.SetEditCurPos2(P, 7, false, false) return LV.out(true)")
    ids = []
    ctx.cleanups.append(lambda: drop_events(ctx, w, ids)())
    before = {e["id"] for e in my_events(ctx, w, "like")}
    with page(ctx, w, "chat/chat") as p:
        all_tab(p)
        p.wait("Like selected take on", "() => { const b = [...document.querySelectorAll('.cnoteform button')].find((x) => x.textContent === 'Like selected take'); return b && !b.disabled; }", timeout=20)
        p.pg.click(".cnoteform button:has-text('Like selected take')")
        like = ctx.wait("the like in the room's history", lambda: next((e for e in my_events(ctx, w, "like") if e["id"] not in before), None), timeout=20, every=1)
        ids.append(like["id"])
        ctx.note(f"like {like['id']}: take {like.get('take')}, item {like.get('item')}, pos {like.get('pos')}")
        ctx.check(like.get("take") or like.get("item"), f"the like isn't on the take: {like}")
        # a note to resolve and Go to
        ctx.do(w, "reaper.SelectAllMediaItems(P, false); reaper.SetEditCurPos2(P, 21.5, false, false) return LV.out(true)")
        text = f"{MARK} resolve me {STAMP}"
        p.pg.fill(".cnoteform input", text)
        p.pg.click(".cnoteform button[type=submit]")
        ev = ctx.wait("the note", lambda: next((e for e in my_events(ctx, w, "note") if e["text"] == text), None), timeout=20, every=1)
        ids.append(ev["id"])
        p.wait("the note in All", "(t) => [...document.querySelectorAll('.clist.call li')].some((l) => l.textContent.includes(t))", text, timeout=40)
        p.ev("(t) => [...document.querySelectorAll('.clist.call li')].find((l) => l.textContent.includes(t)).querySelector('input[type=checkbox]').click()", text)
        rel = f"/chat/resolved/{ev['id']}.json"
        ctx.wait("the resolved tick on disk", lambda: lv(ctx, w, f"return LV.out(reaper.file_exists(band.song_dir(cfg, b.song) .. {lua_str(rel)}))"), timeout=20, every=1)
        p.wait("the note greyed as resolved", "(t) => { const l = [...document.querySelectorAll('.clist.call li')].find((x) => x.textContent.includes(t)); return l && l.classList.contains('cresolved'); }", text, timeout=20)
        p.ev("(t) => [...document.querySelectorAll('.clist.call li')].find((l) => l.textContent.includes(t)).querySelector('input[type=checkbox]').click()", text)
        ctx.wait("opened again: the tick gone", lambda: not lv(ctx, w, f"return LV.out(reaper.file_exists(band.song_dir(cfg, b.song) .. {lua_str(rel)}))"), timeout=20, every=1)
        # Go: the edit cursor to the note's spot
        ctx.do(w, "reaper.SetEditCurPos2(P, 0, false, false) return LV.out(true)")
        p.ev("(t) => [...document.querySelectorAll('.clist.call li')].find((l) => l.textContent.includes(t)).querySelector('.cgo').click()", text)
        at = ctx.wait("the edit cursor at the note", lambda: (lambda c: c if abs(c - 21.5) < 0.01 else None)(ctx.do(w, "return LV.out(reaper.GetCursorPositionEx(P))")), timeout=20, every=1)
        ctx.note(f"Go: the edit cursor at {at}")
        p.no_errors()


@scenario("k3 the Everyone filter is REAPER's own", "rt-chathist chat 3", needs=())
def everyone(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: ctx.do(w, 'reaper.DeleteExtState("BandSync", "show only", false) return LV.out(true)'))
    with page(ctx, w, "chat/chat") as p:
        names = p.wait("the Everyone box's names", "() => { const o = [...document.querySelectorAll('.conly option')].map((x) => x.value).filter(Boolean); return o.length ? o : null; }", timeout=20)
        who = names[-1]
        ctx.note(f"the box offers {names}; picking {who}")
        p.pg.select_option(".conly", who)
        ctx.wait("REAPER's show only", lambda: ctx.do(w, 'return LV.out(reaper.GetExtState("BandSync", "show only"))') == who, timeout=20, every=1)
        p.wait("the page shows it back from Live sync", "(n) => (ssTabs.topics.chat_index || {}).only === n", who, timeout=20)
        p.pg.select_option(".conly", "")
        ctx.wait("Everyone again", lambda: ctx.do(w, 'return LV.out(reaper.GetExtState("BandSync", "show only"))') == "", timeout=20, every=1)
        # the panel's box writes the same: the page follows it
        ctx.do(w, f'reaper.SetExtState("BandSync", "show only", {lua_str(who)}, false) return LV.out(true)')
        p.wait("the page follows REAPER's", "(n) => document.querySelector('.conly').value === n", who, timeout=20)
        p.no_errors()


@scenario("k4 History: Open in side room from a change", "rt-chathist history 1", needs=())
def open_side(ctx):
    w = solo(ctx)
    add(ctx, w, "Hist")
    ctx.quiet()
    sleep(3)
    rooms0 = set(lv(ctx, w, "local o = {} for _, r in ipairs(require('rooms').list(cfg, b.song)) do o[#o + 1] = r.name end return LV.out(o)") or [])
    made = []

    def tidy():
        for name in made:
            lv(ctx, w, f"""
for i = 0, 99 do
  local q = reaper.EnumProjects(i); if not q then break end
  local _, s = reaper.GetProjExtState(q, "BandSync", "song"); local _, r = reaper.GetProjExtState(q, "BandSync", "room")
  if s == b.song and r == {lua_str(name)} then LV.load_into(q, LV.empty_rpp()); reaper.SelectProjectInstance(q); reaper.Main_OnCommand(40860, 0); break end
end
reaper.SelectProjectInstance(P)
require("rooms").bin(cfg, b.song, {lua_str(name)}, cfg.user)
return LV.out(true)""", timeout=60)
    ctx.cleanups.append(tidy)
    with page(ctx, w, "history/changes") as p:
        p.wait("the changes", "() => document.querySelectorAll('.hclist .hcrow').length > 0", timeout=90)
        p.pg.locator(".hclist .hchead").first.click()
        p.pg.click(".hcopts button:has-text('Open in side room')")
        name = ctx.wait("a new Check room", lambda: next((n for n in (lv(ctx, w, "local o = {} for _, r in ipairs(require('rooms').list(cfg, b.song)) do o[#o + 1] = r.name end return LV.out(o)") or [])
                                                         if n not in rooms0 and n.startswith("Check ")), None), timeout=60, every=2)
        made.append(name)
        meta = lv(ctx, w, f"return LV.out(require('rooms').meta(cfg, b.song, {lua_str(name)}))")
        ctx.note(f"room {name!r}: {meta}")
        ctx.check(isinstance(meta, dict) and meta.get("parent") == "main", f"the room isn't a side room of main: {meta}")
        said = p.wait("the page says so", "() => (ssTabs.topics.hchanges || {}).said || null", timeout=30)
        ctx.note(f"the page says: {said[:200]!r}")
        ctx.check("is the project as it was" in said, f"the page's words: {said}")
        p.no_errors()


@scenario("k5 History: Since I was last here, and the last session", "rt-chathist history 2", needs=())
def since_here(ctx):
    w = solo(ctx)
    key = lv(ctx, w, "return LV.out(b.song .. '/' .. b.room)")
    was = ctx.do(w, f'return LV.out(reaper.GetExtState("BandSync", "last here " .. {lua_str(key)}))')
    ctx.cleanups.append(lambda: ctx.do(w, f'reaper.SetExtState("BandSync", "last here " .. {lua_str(key)}, {lua_str(was)}, true) return LV.out(true)'))
    since = ctx.do(w, 'local t = os.date("!%Y-%m-%dT%H:%M:%SZ", os.time() - 86400 * 7) return LV.out(t)')
    ctx.do(w, f'reaper.SetExtState("BandSync", "last here " .. {lua_str(key)}, {lua_str(since)}, true) return LV.out(true)')
    me = ctx.do(w, 'return LV.out(LV.lib().settings().user)')
    with page(ctx, w, "history/changes") as p:
        p.wait("the since box on offer", "() => { const b = document.querySelector('.hchanges .hcfilters input[type=checkbox]'); return b && !b.disabled; }", timeout=60)
        p.pg.click(".hchanges .hcfilters input[type=checkbox]")
        rows = p.wait("the rows filtered", "() => { const h = ssTabs.topics.hchanges; return h && h.f && h.f.since && h.rows ? h.rows.map((r) => ({ who: r.who, t: r.t })) : null; }", timeout=60)
        st = p.ev("() => ssTabs.topics.hchanges.since")
        ctx.note(f"since {since} ({st}): {len(rows)} row(s), from {sorted({r['who'] for r in rows})}")
        ctx.check(all(r["who"] != me and r["t"] > st for r in rows), f"a row of yours or from before: {[r for r in rows if r['who'] == me or r['t'] <= st][:4]}")
        p.go("history/versions")
        rc = p.ev("() => ssTabs.topics.hchanges.recap || null")
        ctx.note(f"the last session: {rc and rc.get('by')} {rc and (rc.get('lines') or [])[:3]}")
        if rc:
            p.wait("the last session's fold", "() => { const d = document.querySelector('.hcrecap'); return d && !d.hidden && d.querySelector('summary').textContent.startsWith('Last session:'); }", timeout=20)
        p.no_errors()


@scenario("k6 Rooms: Send selected's count; Who's away", "rt-chathist rooms 1, D9", needs=())
def count_away(ctx):
    w = solo(ctx)
    meta = lv(ctx, w, "return LV.out(require('rooms').meta(cfg, b.song, b.room) or false)")
    with page(ctx, w, "session/here") as p:
        s = p.wait("the session topic", "() => ssTabs.topics.session && Array.isArray(ssTabs.topics.session.offline) ? ssTabs.topics.session.offline : null", timeout=30)
        ctx.note(f"who's away here: {s}")
        if s:
            p.wait("the fold", "(n) => { const d = document.getElementById('paway'); return d && !d.hidden && d.querySelector('summary').textContent === 'Show who’s away (' + n + ')'; }", len(s), timeout=20)
        else:
            ctx.check(p.ev("() => { const d = document.getElementById('paway'); return !d || d.hidden; }"), "a fold with nobody away")
        here = p.ev("() => (ssTabs.topics.presence.people || []).map((x) => x.user)")
        ctx.check(not [x for x in s if x["user"] in here], f"someone here is listed as away: {s} / {here}")
        if not (isinstance(meta, dict) and meta.get("parent")):
            ctx.note("the main room: no Send selected (its count is checked from a side room only)")
            p.no_errors()
            return
        p.go("session/rooms")
        n = ctx.do(w, "return LV.out(reaper.CountSelectedMediaItems(P))")
        p.wait("Send selected with REAPER's count", "(n) => [...document.querySelectorAll('.prooms button')].some((b) => b.textContent.startsWith('Send selected (' + n + ')'))", n, timeout=30)
        p.no_errors()


def _remote_url(ctx):
    tok = ctx.do("d", "local ok, s = pcall(reaper.StudioSync_WebUIStatus); return LV.out(ok and type(s) == 'string' and s:match('\"token\":\"(%x+)\"') or '')")
    if not tok:
        raise Skip("the web UI's phone-link token isn't readable here")
    return f"http://{peer_ips()[0]}:47281/?t={tok}"


@scenario("k7 a page on another device: notes, filter, Open and ticks refused", "rt-chathist security", needs=("d",))
def remote_refused(ctx):
    from playwright.sync_api import sync_playwright
    from sets._web import CHROME_ARGS
    w = "d"
    ctx.cleanups.append(lambda: ctx.do(w, 'reaper.DeleteExtState("BandSync", "show only", false) return LV.out(true)'))
    url = _remote_url(ctx)
    before = len(my_events(ctx, w, "note"))
    marks = ctx.log_marks([w])
    with sync_playwright() as pw:
        b = pw.chromium.launch(headless=True, args=CHROME_ARGS, channel="chrome")
        try:
            pg = b.new_context(permissions=[]).new_page()
            pg.goto(url + "#chat/chat", wait_until="domcontentloaded", timeout=30000)
            pg.wait_for_function("() => window.ssTabs && ssTabs.topics.chat_index", timeout=30000)
            ctx.check(pg.evaluate("() => ssEnv.where") == "remote", "the tailnet page doesn't read as remote")
            for o in ({"mark": {"kind": "note", "text": f"{MARK} remote {STAMP}"}}, {"only": "Nobody"}, {"go": "x"}, {"resolve": "x", "on": True}):
                pg.evaluate("(o) => ssTabs.act('chat', Object.assign({ scope: 'song' }, o))", o)
            ctx.wait("the chat actions refused", lambda: len(ctx.log_since(w, marks, "only from this computer's own page") or []) >= 4, timeout=20, every=1)
            pg.evaluate("() => ssTabs.act('history', { changes: { open: { to: 'x' } } })")
            pg.evaluate("() => ssTabs.act('history', { mixes: { review: { check: 'x' } } })")
            pg.evaluate("() => ssTabs.act('session', { rooms: { bring: true, pick: ['x'] } })")
            sleep(4)
        finally:
            b.close()
    ctx.check(ctx.do(w, 'return LV.out(reaper.GetExtState("BandSync", "show only"))') == "", "the remote page set the Everyone filter")
    ctx.check(len(my_events(ctx, w, "note")) == before, "the remote page's note was made")
    ctx.note("the remote page was headless Chrome on the desktop at its Tailscale address with the phone-link token, as a phone gets it")
