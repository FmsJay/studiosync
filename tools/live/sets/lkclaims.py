"""rt-linkchecks 2.2: Claims (docs/rt/rt-claims.md "Not tested"): a whole mirror.watch holding a bandmate's REAPER edit for the 30 s ask, the
web page's Release and Keep buttons (the desktop's own Session > Who's here, headless Chrome), and rt-webchecks' open question: a web move onto
a claimed track that once answered `ok` with no ask and stayed "(yours, not sent)" (c4 repeats it with the evidence kept). The room is Claims
for each scenario and Open again after; the desktop claims by hand (a lasting claim), the bandmate (the laptop, else LinuxBox) edits."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, names, add, order, sleep, B, USER, ask_of, answer
from sets._lk import (SONG, setup, SETTLE, set_mode, in_mode, claim, owner_of, incoming, waiting, bar_answer, put_back, item, drop_claims,
                      log_find, mode_now)
from sets._web import page

ASK_WAIT = 30  # claimask.ASK_WAIT


def _ab(ctx, maker="d"):
    """Tracks A (an item at 2-6) and B; the desktop then claims B by hand in a Claims room, read so on the bandmate."""
    b = B(ctx)
    add(ctx, maker, "A", "B")
    ctx.do(maker, f"LV.midi_item(P, {lua_str(T(ctx, 'A'))}, 2, 4) return LV.out(true)")
    ctx.quiet()
    sleep(5)
    in_mode(ctx, "open")
    claim(ctx, "d", ["B"])
    ctx.wait(f"{NAMES[b]} to read B as {USER['d']}'s", lambda: owner_of(ctx, b, "B") == USER["d"], timeout=90, every=2)
    return b


def _move_lua(ctx, frm, to):
    return (f"local it = reaper.GetTrackMediaItem(LV.track(P, {lua_str(T(ctx, frm))}), 0); local dst = LV.track(P, {lua_str(T(ctx, to))})\n"
            "LV.block(P, 'Move media items', function() reaper.MoveMediaItemToTrack(it, dst) end) return LV.out(true)")


def where(ctx, w, shorts=("A", "B")):
    """Which of the tracks holds the item on w (the base names; a '(yours, not sent)' copy shows as 'B*')."""
    st = ctx.state(w)
    out = []
    for t in st["tracks"]:
        n = t["name"].replace(ctx.prefix, "")
        base = n.split(" (")[0]
        if t["items"] and base in shorts:  # (only these tracks; a "(yours, not sent)" copy of one shows as "B*")
            out.append(n if n in shorts else base + "*")
    return out


def _ask_seen(ctx, b, marks):
    q = ctx.wait("the desktop's incoming ask", lambda: [a for a in incoming(ctx, "d") if a.get("from") == USER[b]], timeout=20, every=0.5)
    ctx.note(f"the desktop is asked: {q[0]}; {NAMES[b]} waits: {waiting(ctx, b)}")
    return q[0]


@scenario("c1 a REAPER edit held for the ask, put back after 30 s", "rt-claims: mirror.watch holds 30 s", needs=("d",), wants=("l", "x"))
def held_30s(ctx):
    b = _ab(ctx)
    marks = ctx.log_marks(["d", b])
    t0 = time.time()
    ctx.do(b, _move_lua(ctx, "A", "B"))
    _ask_seen(ctx, b, marks)
    for at in (8, 20):  # (held: on the bandmate's B, nothing sent, nothing put back)
        sleep(max(0, at - (time.time() - t0)))
        ctx.check(where(ctx, b) == ["B"], f"{at} s after the edit {NAMES[b]} shows {where(ctx, b)} (held on B)")
        ctx.check(where(ctx, "d") == ["A"], f"{at} s after the edit the desktop shows {where(ctx, 'd')} (nothing sent)")
    ctx.wait("the edit put back on A", lambda: where(ctx, b) == ["A"], timeout=ASK_WAIT + 25, every=1)
    secs = time.time() - t0
    ctx.note(f"put back {secs:.0f} s after the edit")
    ctx.check(ASK_WAIT - 3 <= secs <= ASK_WAIT + 20, f"put back after {secs:.0f} s (the ask waits {ASK_WAIT} s)")
    pb = put_back(ctx, b).get("text") or ""
    lines = [l[9:200] for l in ctx.log_since(b, marks) if "James" in l]
    ctx.note(f"{NAMES[b]}'s bar: {pb[:200]!r}; log: {lines[-4:]}")
    ctx.check("didn't answer" in pb or any("didn't answer" in l for l in lines), "no \"didn't answer\" for the put-back")
    ctx.check(where(ctx, "d") == ["A"], f"the desktop: {where(ctx, 'd')}")


def _web_answer(ctx, release):
    b = _ab(ctx)
    marks = ctx.log_marks(["d", b])
    with page(ctx, "d", "session/here") as p:
        ctx.do(b, _move_lua(ctx, "A", "B"))
        q = _ask_seen(ctx, b, marks)
        li = p.wait("the ask on the desktop's page", "(f) => { const li = [...document.querySelectorAll('#asks li.ask')].find((l) => l.textContent.startsWith(f)); return li ? li.textContent : null; }",
                    USER[b], timeout=15)
        ctx.note(f"the page: {li!r}")
        ctx.check(" wants to edit " in li and "Release" in li and "Keep" in li, f"the page's ask: {li!r}")
        p.pg.click(f"#asks li.ask:has-text('{USER[b]}') button:has-text('{'Release' if release else 'Keep'}')")
        if release:
            ctx.wait("the bandmate's edit on the desktop", lambda: where(ctx, "d") == ["B"], timeout=20, every=0.5)
            ctx.wait(f"B {NAMES[b]}'s now", lambda: owner_of(ctx, "d", "B") == USER[b], timeout=30, every=1)
            ctx.check(where(ctx, b) == ["B"], f"{NAMES[b]}: {where(ctx, b)}")
        else:
            ctx.wait("the bandmate's edit put back", lambda: where(ctx, b) == ["A"], timeout=20, every=0.5)
            pb = put_back(ctx, b).get("text") or ""
            ctx.note(f"{NAMES[b]}'s bar: {pb[:200]!r}")
            ctx.check(f"{USER['d']} kept" in pb or log_find(ctx, b, marks, f"{USER['d']} kept"), f"no '{USER['d']} kept' on {NAMES[b]}")
            ctx.check(where(ctx, "d") == ["A"] and owner_of(ctx, "d", "B") == USER["d"], f"the desktop: {where(ctx, 'd')}, B {owner_of(ctx, 'd', 'B')}'s")
        p.wait("the ask gone from the page", "() => !document.querySelector('#asks li.ask')", timeout=10)
        dl = [l[9:200] for l in ctx.log_since("d", marks) if "web page" in l]
        ctx.note(f"the desktop's log: {dl[-2:]}")
        p.no_errors()


@scenario("c2 the web page's Release", "rt-claims: web Release", needs=("d",), wants=("l", "x"))
def web_release(ctx):
    _web_answer(ctx, True)


@scenario("c3 the web page's Keep", "rt-claims: web Keep", needs=("d",), wants=("l", "x"))
def web_keep(ctx):
    _web_answer(ctx, False)


@scenario("c4 a web move onto a claimed track, four times (rt-webchecks e5)", "rt-webchecks e5's first run", needs=("d",), wants=("l", "x"))
def web_move_repeat(ctx):
    """wcedit e5 four times, each from an Open room switched to Claims (as e5's first run was), the tracks made on the bandmate (as e5 did):
    the bandmate's page drags A's item onto B, claimed by the desktop by hand. Each try must ask the desktop (dawedit's reply `ask`), and with
    nobody answering go back onto A on both. A try that doesn't keeps its evidence: the reply, the bandmate's log, its bar, whose B was by its
    files at the drag."""
    from sets.wcedit import lane_of, item_xy, lane_y, drag, edit_mode
    b = B(ctx)
    tries = 4
    shorts = []
    for i in range(1, tries + 1):
        shorts += [f"A{i}", f"B{i}"]
    add(ctx, b, *shorts)
    for i in range(1, tries + 1):
        ctx.do(b, f"LV.midi_item(P, {lua_str(T(ctx, f'A{i}'))}, 2, 4) return LV.out(true)")
    ctx.quiet()
    sleep(SETTLE)
    ctx.cleanups.append(lambda: drop_claims(ctx))
    ctx.cleanups.append(lambda: set_mode(ctx, "everyone", []))
    bad = []
    with page(ctx, b, "project/arrange") as p:
        edit_mode(p)
        for i in range(1, tries + 1):
            a_, b_ = f"A{i}", f"B{i}"
            set_mode(ctx, "open")
            claim(ctx, "d", [b_])
            ctx.wait(f"{NAMES[b]} to read {b_} as {USER['d']}'s", lambda: owner_of(ctx, b, b_) == USER["d"], timeout=90, every=2)
            sleep(2)
            marks = ctx.log_marks(["d", b])
            la, lb = lane_of(p, ctx, a_), lane_of(p, ctx, b_)
            p.wait(f"{a_}'s item on the page", "(l) => (ssDaw.lanes[l] || []).length === 1", la)
            p.ev("() => { ssTabs.topics.dawedit = null; }")
            files_owner = owner_of(ctx, b, b_)
            a = item_xy(p, la)
            drag(p, a["x"], a["y"], a["x"], lane_y(p, lb))
            r = p.wait("dawedit's answer", "() => { const r = ssTabs.topics.dawedit; return r && r.id && (r.why || r.ask || r.ok) ? r : null; }", timeout=10)
            asked = r.get("ask") == USER["d"]
            t0 = time.time()
            try:
                ctx.wait("the item back on A on both", lambda: all(where(ctx, w, (a_, b_)) == [a_] for w in ("d", b)), timeout=75, every=2)
                back = f"back on {a_} in {time.time() - t0:.0f} s"
            except Fail:
                back = f"not back after 75 s: {NAMES[b]} {where(ctx, b, (a_, b_))}, desktop {where(ctx, 'd', (a_, b_))}"
            row = f"try {i}: reply {r}; {back}"
            ctx.note(row)
            if not asked or not back.startswith("back"):
                ev = {"try": i, "reply": r, "back": back, "files_owner_at_drag": files_owner, "bar": (put_back(ctx, b).get("text") or "")[:300],
                      "log_b": [l[:220] for l in ctx.log_since(b, marks)][-12:], "log_d": [l[:220] for l in ctx.log_since("d", marks)][-8:]}
                ctx.note(f"evidence: {ev}")
                bad.append(i)
            set_mode(ctx, "everyone")
            drop_claims(ctx)
            # (a "(yours, not sent)" copy left by a try that went wrong: deleted here so the next try starts clean)
            ctx.do(b, f"local n = 0; for k = reaper.CountTracks(P) - 1, 0, -1 do local t = reaper.GetTrack(P, k); local _, nm = reaper.GetTrackName(t); if nm:find({lua_str(T(ctx, b_))}, 1, true) and nm ~= {lua_str(T(ctx, b_))} then reaper.DeleteTrack(t); n = n + 1 end end return LV.out(n)")
            sleep(5)
        p.no_errors()
    ctx.check(not bad, f"tries {bad} of {tries} didn't ask and go back")


# ---- rt-c3 (docs/rt/rt-c3.md): claims by track id, region spans from REAPER's regions, a removed track not listed ----

def _c3_build(ctx):
    """rt-c3's lib on every computer of the run (sync.project_here), else Skip."""
    for w in ctx.on:
        if not ctx.do(w, "local band = LV.lib(); return LV.out(require('sync').project_here ~= nil)"):
            raise Skip(f"{NAMES[w]}'s StudioSync has no sync.project_here: needs rt-c3's build")


def _claim_oid(ctx, w, short):
    """The id w's own claims file keeps for `short` (its `oids`), or False."""
    return ctx.do(w, f"local band = LV.lib(); local c = band.json_decode(LV.claims_text(SONG, band.settings().user)) or {{}}; "
                     f"return LV.out((c.oids or {{}})[ {lua_str(T(ctx, short).lower())} ] or false)")


def _listed(ctx, w):
    """The names in w's claims list (webui.presence_model, what the web page's Claims list shows): {name: user}."""
    r = ctx.do(w, """local band = LV.lib(); local sync = require('sync'); local cfg = band.settings()
local _, who = sync.authority(cfg, SONG, 'main', band.read_json(band.session_path(cfg, SONG)))
local out = {}
for _, c in ipairs(require('webui').presence_model(SONG, 'main', { user = cfg.user }, {}, who).claims) do if c.name then out[c.name] = c.user end end
return LV.out(out)""")
    return r if isinstance(r, dict) else {}


def _owner_at(ctx, w, short, pos):
    """Whose `short`'s part at `pos` s is by w's claims (a region claim, when the track has none), or None."""
    return ctx.do(w, f"""local band = LV.lib(); local sync = require('sync'); local cfg = band.settings()
local _, who = sync.authority(cfg, SONG, 'main', band.read_json(band.session_path(cfg, SONG)))
local n = {lua_str(T(ctx, short))}
return LV.out(who.is_claimed(n, {pos}) and who.owner_of(n, {pos}) or false)""") or None


@scenario("c5 a claim survives a rename and a reorder by someone else", "rt-c3: claims by track id", needs=("d",), wants=("l", "x"))
def claim_by_id(ctx):
    """The desktop claims B by hand; in Open (claims kept, not holding) the bandmate renames B to B2 and moves it above A; back in Claims, B2
    is the desktop's on both computers, and the bandmate's fader move on B2 asks the desktop (answered Keep). The desktop's file follows to
    B2 with the same id."""
    _c3_build(ctx)
    b = B(ctx)
    add(ctx, "d", "A", "B")
    ctx.quiet()
    sleep(5)
    in_mode(ctx, "open")
    claim(ctx, "d", ["B"])
    ctx.wait(f"{NAMES[b]} to read B as {USER['d']}'s", lambda: owner_of(ctx, b, "B") == USER["d"], timeout=90, every=2)
    oid = _claim_oid(ctx, "d", "B")
    ctx.note(f"the desktop's claim on B carries the id {oid}")
    ctx.check(bool(oid), "the desktop's claim on B carries its track's id")
    set_mode(ctx, "everyone")
    ctx.do(b, f"LV.rename(P, {lua_str(T(ctx, 'B'))}, {lua_str(T(ctx, 'B2'))}) return LV.out(true)")
    ctx.do(b, f"LV.move_tracks(P, {names(ctx, 'B2')}, {lua_str(T(ctx, 'A'))}) return LV.out(true)")
    ctx.wait("B2 above A on the desktop", lambda: order(ctx, "d")[:2] == ["B2", "A"], timeout=30, every=1)
    for w in ("d", b):
        ow = owner_of(ctx, w, "B2")
        ctx.check(ow == USER["d"], f"{NAMES[w]}: B2 is {ow}'s (renamed and moved, still the desktop's)")
    set_mode(ctx, "open")
    ctx.do(b, f"LV.set_vol(P, {lua_str(T(ctx, 'B2'))}, 0.5) return LV.out(true)")
    q = ctx.wait("the desktop asked for B2", lambda: [a for a in incoming(ctx, "d") if a.get("from") == USER[b]], timeout=20, every=0.5)
    ctx.note(f"the desktop is asked: {q[0]}")
    bar_answer(ctx, "d", q[0]["id"], False)
    ctx.wait("the desktop's file to name B2", lambda: bool(_claim_oid(ctx, "d", "B2")), timeout=30, every=1)
    oid2 = _claim_oid(ctx, "d", "B2")
    ctx.check(oid2 == oid, f"the desktop's file: B2 with the same id ({oid2} vs {oid})")


@scenario("c6 a region claim's span is the region REAPER holds", "rt-c3: region spans from the marker objects", needs=("d",), wants=("l", "x"))
def region_span(ctx):
    """The desktop adds region R at 10-20 s, then moves it to 30-40 s (each goes out as a marker object), and claims R. On both computers a
    track's part at 35 s is the desktop's and at 15 s nobody's (session.json's region list, which nothing keeps current, isn't read)."""
    _c3_build(ctx)
    b = B(ctx)
    add(ctx, "d", "A")
    rname = T(ctx, "R")

    def tidy():
        try:
            ctx.do("d", f"""local band = LV.lib(); local sync = require("sync"); local cfg = band.settings()
local c = sync.my_claims(cfg, SONG, "main")
if c then local keep = {{}}; for _, r in ipairs(c.regions or {{}}) do if r ~= {lua_str(rname)} then keep[#keep + 1] = r end end; c.regions = keep; sync.set_claims(cfg, SONG, "main", c) end
LV.block(P, "Remove marker", function()
  for i = reaper.CountProjectMarkers(P) - 1, 0, -1 do local _, _, _, _, n = reaper.EnumProjectMarkers3(P, i); if n == {lua_str(rname)} then reaper.DeleteProjectMarkerByIndex(P, i) end end
end)
return LV.out(true)""")
        except Exception as e:
            ctx.note(f"region tidy: {e}")
    ctx.cleanups.append(tidy)
    ctx.do("d", f"LV.block(P, 'Insert region', function() reaper.AddProjectMarker2(P, true, 10, 20, {lua_str(rname)}, -1, 0) end) return LV.out(true)")
    ctx.quiet()
    ctx.do("d", f"""for i = 0, reaper.CountProjectMarkers(P) - 1 do
  local _, rgn, _, _, n, num = reaper.EnumProjectMarkers3(P, i)
  if rgn and n == {lua_str(rname)} then LV.block(P, "Move region", function() reaper.SetProjectMarker3(P, num, true, 30, 40, n, 0) end) break end
end
return LV.out(true)""")
    ctx.quiet()
    in_mode(ctx, "open")
    ctx.do("d", f"""local band = LV.lib(); local sync = require("sync"); local cfg = band.settings()
local c = sync.my_claims(cfg, SONG, "main"); c.regions = c.regions or {{}}; c.regions[#c.regions + 1] = {lua_str(rname)}; sync.set_claims(cfg, SONG, "main", c)
return LV.out(true)""")
    try:
        ctx.wait(f"{NAMES[b]} to read 35 s as {USER['d']}'s", lambda: _owner_at(ctx, b, "A", 35) == USER["d"], timeout=90, every=2)
    except Fail:
        for w in ("d", b):  # (evidence: where each computer has the region, and what it reads at 35 s and 15 s. rt-mac)
            ctx.note(f"{NAMES[w]}: region {ctx.do(w, f'''local out = {{}}
for i = 0, reaper.CountProjectMarkers(P) - 1 do local _, rgn, p0, p1, n = reaper.EnumProjectMarkers3(P, i); if n == {lua_str(rname)} then out[#out + 1] = {{ rgn = rgn, from = p0, to = p1 }} end end
return LV.out(out)''')}, 35 s {_owner_at(ctx, w, 'A', 35)}, 15 s {_owner_at(ctx, w, 'A', 15)}, room {mode_now(ctx, w)}")
        raise
    for w in ("d", b):
        at35, at15 = _owner_at(ctx, w, "A", 35), _owner_at(ctx, w, "A", 15)
        ctx.note(f"{NAMES[w]}: 35 s {at35}, 15 s {at15}")
        ctx.check(at35 == USER["d"] and at15 is None, f"{NAMES[w]}: 35 s is {at35}'s, 15 s {at15}'s (the region where it is now)")


@scenario("c7 a claim on a removed track isn't listed", "rt-c3: the web Claims list hides removed tracks", needs=("d",), wants=("l", "x"))
def removed_not_listed(ctx):
    """The desktop claims C by hand (a lasting claim, kept 10 minutes after its track goes) and deletes C. Its claim leaves the claims list on
    both computers (webui.presence_model, and the desktop's Session > Who's here page), and still reads as claimed on the desktop."""
    _c3_build(ctx)
    b = B(ctx)
    add(ctx, "d", "A", "A2", "C")
    ctx.quiet()
    in_mode(ctx, "open")
    claim(ctx, "d", ["C"])
    cn = T(ctx, "C")
    ctx.wait(f"C in {NAMES[b]}'s claims list", lambda: _listed(ctx, b).get(cn) == USER["d"], timeout=90, every=2)
    ctx.check(_listed(ctx, "d").get(cn) == USER["d"], "C listed on the desktop while it's there")
    ctx.do("d", f"LV.delete_tracks(P, {names(ctx, 'C')}) return LV.out(true)")
    sleep(2)
    if ask_of(ctx, "d", "delete"):  # (a song of few tracks: the big deletion's ask, answered Yes)
        answer(ctx, "d", "delete", True)
    ctx.wait(f"C gone on {NAMES[b]}", lambda: "C" not in order(ctx, b), timeout=30, every=1)
    for w in ("d", b):
        ctx.wait(f"C out of {NAMES[w]}'s claims list", lambda w=w: cn not in _listed(ctx, w), timeout=15, every=1)
    ow = owner_of(ctx, "d", "C")
    ctx.check(ow == USER["d"], f"still claimed on the desktop (for a track on its way back): {ow}")
    with page(ctx, "d", "session/here") as p:
        txt = p.wait("the Claims list drawn", "() => { const c = document.getElementById('claims'); return c && c.children.length ? c.textContent : null; }", timeout=15)
        ctx.note(f"the desktop's Claims list: {txt[:300]!r}")
        ctx.check(cn not in txt, "the desktop's page doesn't list C")
        p.no_errors()
