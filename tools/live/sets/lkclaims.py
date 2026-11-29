"""rt-linkchecks 2.2: Claims (docs/rt/rt-claims.md "Not tested"): a whole mirror.watch holding a bandmate's REAPER edit for the 30 s ask, the
web page's Release and Keep buttons (the desktop's own Session > Who's here, headless Chrome), and rt-webchecks' open question: a web move onto
a claimed track that once answered `ok` with no ask and stayed "(yours, not sent)" (c4 repeats it with the evidence kept). The room is Claims
for each scenario and Open again after; the desktop claims by hand (a lasting claim), the bandmate (the laptop, else LinuxBox) edits."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, names, add, order, sleep, B, USER
from sets._lk import (SONG, setup, SETTLE, set_mode, in_mode, claim, owner_of, incoming, waiting, bar_answer, put_back, item, drop_claims,
                      log_find)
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
