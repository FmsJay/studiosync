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


SIDE_TAB = """
local function side_tab(name)
  for i = 0, 99 do
    local q = reaper.EnumProjects(i); if not q then return nil end
    local _, s = reaper.GetProjExtState(q, "BandSync", "song"); local _, r = reaper.GetProjExtState(q, "BandSync", "room")
    if s == b.song and r == name then return q end
  end
end
"""


@scenario("k8 Rooms: Bring into with a change unticked", "rt-chathist rooms 2 (L9)", needs=())
def bring_ticks(ctx):
    """A side room of main with three new tracks in it (History > Changes > Open in side room, as k4; the tracks added in the side room's tab
    with its Live sync running), then Session > Rooms on the page: Bring into main…, untick the second track's change, Bring into main,
    Bring in. Main gets the two ticked tracks and not the unticked one, which stays in the side room. Clean-up as k4 (the side room's tab
    closed without saving, the room archived); the brought tracks go with the scenario's own."""
    w = solo(ctx)
    add(ctx, w, "Base")
    ctx.quiet()
    sleep(3)
    names_of = "local o = {} for _, r in ipairs(require('rooms').list(cfg, b.song)) do o[#o + 1] = r.name end return LV.out(o)"
    rooms0 = set(lv(ctx, w, names_of) or [])
    made = []

    def tidy():
        for name in made:
            lv(ctx, w, SIDE_TAB + f"""
local q = side_tab({lua_str(name)})
if q then LV.load_into(q, LV.empty_rpp()); reaper.SelectProjectInstance(q); reaper.Main_OnCommand(40860, 0) end
reaper.SelectProjectInstance(P)
require("rooms").bin(cfg, b.song, {lua_str(name)}, cfg.user)
return LV.out(true)""", timeout=60)
    ctx.cleanups.append(tidy)
    with page(ctx, w, "history/changes") as p:
        p.wait("the changes", "() => document.querySelectorAll('.hclist .hcrow').length > 0", timeout=90)
        p.pg.locator(".hclist .hchead").first.click()
        p.pg.click(".hcopts button:has-text('Open in side room')")
        name = ctx.wait("a new Check room", lambda: next((n for n in (lv(ctx, w, names_of) or []) if n not in rooms0 and n.startswith("Check ")), None),
                        timeout=60, every=2)
        made.append(name)
    ctx.note(f"side room {name!r} of main")
    ctx.wait("the side room's tab with Live sync", lambda: lv(ctx, w, SIDE_TAB + f"local q = side_tab({lua_str(name)}) return LV.out(q ~= nil and LV.live_running(q))"),
             timeout=90, every=2)
    sleep(5)
    lv(ctx, w, SIDE_TAB + f"""
local q = side_tab({lua_str(name)})
reaper.SelectProjectInstance(q)
LV.add_tracks(q, {{ {lua_str(T(ctx, 'One'))}, {lua_str(T(ctx, 'Two'))}, {lua_str(T(ctx, 'Three'))} }})
return LV.out(true)""")
    sleep(10)  # (the side room's Live sync publishes them to that room alone)
    # (whoever is in control of main brings into it: the song's host when nobody took control. This computer takes control of main for the
    # check, through sync.set_driver as Take control does, and main's driver.json is put back as it was after)
    drv = lv(ctx, w, """local f = sync.room_dir(cfg, b.song, "main") .. "/driver.json"
local was = band.read_json(f)
local d = sync.driver(cfg, b.song, "main", band.read_json(band.session_path(cfg, b.song)))
if d ~= cfg.user then sync.set_driver(cfg, b.song, "main", cfg.user) end
return LV.out({ was = was and LV.json(was) or "", driver = d or "", me = cfg.user })""")
    if drv["driver"] != drv["me"]:
        ctx.note(f"{NAMES[w]} took control of main for the check (it was {drv['driver']}'s)")

        def driver_back():
            lv(ctx, w, f"""local f = sync.room_dir(cfg, b.song, "main") .. "/driver.json"
local was = {lua_str(drv['was'])}
if was == "" then os.remove(f) else band.write_json(f, band.json_decode(was)) end
return LV.out(true)""")
        ctx.cleanups.append(driver_back)
    in_main = lambda: set(lv(ctx, w, "local o = {} for i = 0, reaper.CountTracks(P) - 1 do o[#o + 1] = select(2, reaper.GetTrackName(reaper.GetTrack(P, i))) end return LV.out(o)") or [])
    ctx.check(not ({T(ctx, s) for s in ("One", "Two", "Three")} & in_main()), "the side room's tracks reached main before Bring into")
    with page(ctx, w, "session/rooms") as p:
        p.wait("Bring into main…", "() => [...document.querySelectorAll('button')].some((b) => b.textContent === 'Bring into main…')", timeout=60)
        p.pg.locator("button", has_text="Bring into main…").first.click()
        ticks = p.wait("a tick per change", "() => { const l = [...document.querySelectorAll('.pticks label')]; return l.length ? l.map((x) => [x.textContent.trim(), x.querySelector('input').checked]) : null; }", timeout=60)
        ctx.note(f"the ticks: {ticks}")
        mine = [t for t in ticks if any(s in t[0] for s in ("One", "Two", "Three"))]
        ctx.check(len(mine) == 3 and all(t[1] for t in mine), f"a ticked change for each of the three tracks: {ticks}")
        ctx.check(p.ev("() => { const b = [...document.querySelectorAll('button.pgo')].find((x) => x.textContent === 'Bring into main'); return !!b && !b.disabled; }"),
                  "Bring into main isn't on offer (someone else in control of main?)")
        p.pg.locator(".pticks label", has_text=T(ctx, "Two")).locator("input").uncheck()
        p.pg.wait_for_timeout(11000)  # (a redraw or two: the untick is kept across them)
        ctx.check(not p.ev("(n) => [...document.querySelectorAll('.pticks label')].find((x) => x.textContent.includes(n)).querySelector('input').checked", T(ctx, "Two")),
                  "the untick didn't survive the page's redraws")
        p.pg.locator("button.pgo", has_text="Bring into main").first.click()
        q = p.wait("the ask", "() => { const a = document.querySelector('.pask'); return a && !a.hidden ? a.textContent : null; }", timeout=10)
        ctx.note(f"the ask: {q!r}")
        ctx.check(q.startswith(f"Bring {len(ticks) - 1} change(s)"), f"the ask counts the ticked ones ({len(ticks) - 1}): {q!r}")
        p.pg.locator(".pask button", has_text="Bring in").click()
        said = p.wait("the page to say what happened", "() => { const s = [...document.querySelectorAll('.psaid')].map((x) => x.textContent).find((t) => t && !t.startsWith('compared')); return s || null; }", timeout=30)
        ctx.note(f"the page says: {said!r}")
        ctx.check("brought 2 change(s)" in said, f"the page's words after Bring in: {said!r}")
        p.no_errors()
    got = ctx.wait("One and Three in main", lambda: (lambda m: m if {T(ctx, 'One'), T(ctx, 'Three')} <= m else None)(in_main()), timeout=60, every=2)
    sleep(5)
    ctx.check(T(ctx, "Two") not in in_main(), "the unticked Two came into main too")
    side = lv(ctx, w, SIDE_TAB + f"local q = side_tab({lua_str(name)}) local o = {{}} for i = 0, reaper.CountTracks(q) - 1 do o[#o + 1] = select(2, reaper.GetTrackName(reaper.GetTrack(q, i))) end return LV.out(o)")
    ctx.check(T(ctx, "Two") in side, f"Two isn't in the side room any more: {side}")
    lv(ctx, w, "reaper.SelectProjectInstance(P) return LV.out(true)")


@scenario("k9 a client link in the desktop's cloud folder: comments into Notes", "rt-chathist history 3 (L9)", needs=("d",))
def client_link(ctx):
    """A test mix (a generated 2 s WAV named as Render current mix names one) in the song's mixes folder, a client link made for it in the
    desktop's real cloud folder (review.make through the hook: the page's Make a client link also opens the folder in Explorer, a window over
    James's work, so it isn't pressed), a comment added to comments.txt as a client does, then History > Mixes on the desktop's page: the link
    listed as ours, Look for comments pressed, the comment in Notes with the client's name and studio-notes.txt written. Everything it made
    is deleted after: the link's folder, its record, the mix and the note."""
    import pathlib, shutil
    w = "d"
    mix = time.strftime("%Y-%m-%d %H%M%S") + " wc5test.wav"
    r = lv(ctx, w, f"""
local drive = require("drive")
if not drive.root(cfg) then return LV.out({{ none = true }}) end
local dir = band.song_dir(cfg, b.song) .. "/mixes"
reaper.RecursiveCreateDirectory(dir, 0)
LV.write_wav(dir .. "/" .. {lua_str(mix)}, 2)
return LV.out({{ mix = dir .. "/" .. {lua_str(mix)}, cloud = drive.name(cfg) }})""")
    if r.get("none"):
        raise Skip("the desktop has no cloud folder for this studio (Settings > Options)")
    made = {}

    def tidy():
        ids = made.get("ids") or []
        if ids:
            drop_events(ctx, w, ids)()
        info = lv(ctx, w, f"""
local review = require("review")
local link = {{ name = review.link_name(b.song, {lua_str(mix)}) }}
return LV.out({{ folder = review.folder(cfg, link) or "", rec = band.song_dir(cfg, b.song) .. "/clients/" .. link.name .. ".json", name = link.name }})""")
        f = pathlib.Path(info["folder"]) if info["folder"] else None
        if f and f.name == info["name"] and f.name.endswith("wc5test") and f.parent.name == "_Client review" and f.is_dir():
            shutil.rmtree(f)
        for p in (info["rec"], r["mix"]):
            pathlib.Path(p).unlink(missing_ok=True)
    ctx.cleanups.append(tidy)
    m = lv(ctx, w, f"""
local review = require("review")
local folder, link = review.make(cfg, b, {lua_str(mix)})
if not folder then return LV.out({{ why = tostring(link) }}) end
local f = assert(io.open(folder .. "/comments.txt", "ab")); f:write("Name: wc5 client\\n0:01 {MARK} the bass is quiet here {STAMP}\\n"); f:close()
return LV.out({{ name = link.name, has_mix = reaper.file_exists(folder .. "/" .. {lua_str(mix)}) }})""")
    ctx.check("name" in m and m.get("has_mix"), f"review.make in the cloud folder: {m}")
    ctx.note(f"a client link made in the desktop's {r['cloud']} folder for the test mix, a comment added as the client")
    marks = ctx.log_marks([w])
    with page(ctx, w, "history/mixes") as p:
        p.wait("the link listed as ours", "(n) => [...document.querySelectorAll('.hclist .hcrow')].some((li) => li.textContent.startsWith(n) && [...li.querySelectorAll('button')].some((b) => b.textContent === 'Look for comments' && !b.disabled))",
               mix, timeout=60)
        p.pg.locator(".hclist .hcrow", has_text=mix).locator("button", has_text="Look for comments").click()
        # (this mix's answer, not a line left from an earlier try; and Live sync's own look (every 60 s while Mixes shows, webmixes.REVIEW_CHECK)
        # may bring the comment in before the press, which then finds 0 new: 0.67.6, rt-l8)
        said = p.wait("the page's answer for this link", "(m) => { const s = [...document.querySelectorAll('p')].find((x) => /new client comment/.test(x.textContent) && x.textContent.includes(m)); return s ? s.textContent : null; }",
                      mix, timeout=30)
        ctx.note(f"the page says: {said!r}")
        own_look = [l for l in ctx.log_since(w, marks, "came into Notes") if mix in l]
        if own_look:
            ctx.note("Live sync's own look brought the comment in first: " + own_look[0][:160])
        ctx.check(said.startswith("1 new client comment") or (said.startswith("0 new") and own_look), f"the comment came in: {said!r}, own look {own_look}")
        p.no_errors()
    notes = [e for e in my_events(ctx, w, "note") if STAMP in (e.get("text") or "") and "bass is quiet" in (e.get("text") or "")]
    made["ids"] = [e["id"] for e in notes]
    ctx.check(len(notes) == 1, f"the client's comment as one note: {notes}")
    sn = lv(ctx, w, f"""
local review = require("review")
local d = review.data(cfg, b.song, {{ name = {lua_str(m['name'])}, mix = {lua_str(mix)}, room = b.room }})
local f = d and io.open(d.folder .. "/studio-notes.txt", "rb"); local s = f and f:read("a") or ""; if f then f:close() end
return LV.out(s)""")
    ctx.check("wc5 client (client)" in sn, f"studio-notes.txt doesn't list the client's note: {sn[:300]!r}")
    ctx.note("studio-notes.txt names the client's note")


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
