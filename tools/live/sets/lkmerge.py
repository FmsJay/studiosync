"""rt-linkchecks 2.1: rt-merge's REAPER checks 1-10 (docs/rt/rt-merge.md section 8) and the set-back fix (c7eed9d, check 7b), on the desktop
(d) and a bandmate (the laptop, else LinuxBox) in "LK Checks". Two edits "at once" run at one moment on the studio's shared link clock
(ctx.at_once), so neither computer had the other's change when it made its own. The room is Open unless a check says otherwise (7b: Claims,
7c: Driver only, each put back to Open after)."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, names, add, order, sleep, B, USER, ss_undo, answer, ask_of
from sets._lk import (SONG, setup, SETTLE, set_mode, in_mode, put_back, use_mine, notes, takes, add_note_lua, note_vel_lua, item, item_set_lua,
                      track_vol, log_find, same_on, incoming, waiting, bar_answer, drop_claims)

KEEPS = "as you did, at the same time: both changes are kept"
STANDS = "theirs stands where you both changed it"


def _midi(ctx, b):
    add(ctx, "d", "K")
    ctx.do("d", f"LV.midi_item(P, {lua_str(T(ctx, 'K'))}, 0, 4) return LV.out(true)")
    ctx.quiet()
    same_on(ctx, lambda w: takes(ctx, w, "K") == 1 and notes(ctx, w, "K") == [], "the empty MIDI item on both")
    sleep(5)


def _two_notes(ctx, b):
    """Both add a different note to one MIDI item at the same moment. -> the log marks taken just before."""
    _midi(ctx, b)
    marks = ctx.log_marks(["d", b])
    ctx.at_once({"d": add_note_lua(ctx, "K", 60, 0, 480), b: add_note_lua(ctx, "K", 64, 960, 1440)})
    got = same_on(ctx, lambda w: notes(ctx, w, "K"), "the same notes on both", timeout=45)
    pitches = sorted(n[0] for n in got)
    ctx.note(f"notes on both: {got}")
    ctx.check(pitches == [60, 64], f"both notes should stand: {got}")
    for w in ("d", b):
        ctx.check(takes(ctx, w, "K") == 1, f"{NAMES[w]} has {takes(ctx, w, 'K')} takes on the item (a \"'s version\" take?)")
    return marks


@scenario("m1 two notes at once", "rt-merge 1", needs=("d",), wants=("l", "x"))
def two_notes(ctx):
    b = B(ctx)
    marks = _two_notes(ctx, b)
    sleep(3)
    said = {w: log_find(ctx, w, marks, KEEPS) for w in ("d", b)}
    ctx.note("log: " + " | ".join(f"{NAMES[w]}: {l[0][9:200] if l else '(none)'}" for w, l in said.items()))
    ctx.check(any(said.values()), f"neither log says '...{KEEPS}'")
    ctx.check(all(said.values()), f"only one log says '...{KEEPS}': {[NAMES[w] for w, l in said.items() if l]}")


@scenario("m2 the same note's velocity at once; Use mine", "rt-merge 2", needs=("d",), wants=("l", "x"))
def same_note(ctx):
    b = B(ctx)
    _midi(ctx, b)
    ctx.do("d", add_note_lua(ctx, "K", 60, 0, 480, 96).replace(" return true", " return LV.out(true)"))
    same_on(ctx, lambda w: notes(ctx, w, "K") == [(60, 96, 0, 480)], "the note on both")
    sleep(5)
    marks = ctx.log_marks(["d", b])
    pb0 = {w: put_back(ctx, w).get("at") for w in ("d", b)}
    ctx.at_once({"d": note_vel_lua(ctx, "K", 60, 40), b: note_vel_lua(ctx, "K", 60, 110)})
    got = same_on(ctx, lambda w: notes(ctx, w, "K"), "one velocity on both", timeout=45)
    ctx.note(f"after both: {got}")
    v = got[0][1]
    ctx.check(len(got) == 1 and v in (40, 110), f"the note: {got}")
    loser = [w for w in ("d", b) if put_back(ctx, w).get("at") != pb0[w] and STANDS in (put_back(ctx, w).get("text") or "")]
    ctx.note("bars: " + " | ".join(f"{NAMES[w]}: {(put_back(ctx, w).get('text') or '')[:160]}" for w in ("d", b)))
    want_loser = "d" if v == 110 else b
    ctx.check(loser == [want_loser], f"the loser's bar ('{STANDS}') should be on {NAMES[want_loser]}'s only: on {[NAMES[w] for w in loser]}")
    r = use_mine(ctx, want_loser)
    ctx.note(f"Use mine on {NAMES[want_loser]}: {r}")
    mine = 40 if want_loser == "d" else 110
    got = same_on(ctx, lambda w: notes(ctx, w, "K"), "the loser's velocity everywhere after Use mine", timeout=30)
    ctx.check(got[0][1] == mine, f"after Use mine the velocity is {got[0][1]}, want the loser's {mine}")


@scenario("m3 Undo after a merge takes only your own note", "rt-merge 3", needs=("d",), wants=("l", "x"))
def undo_after_merge(ctx):
    b = B(ctx)
    _two_notes(ctx, b)
    sleep(4)
    ss_undo(ctx, "d")
    sleep(2)
    if ask_of(ctx, "d", "undo"):
        ctx.note(f"the desktop's Undo asked: {ask_of(ctx, 'd', 'undo').get('text')} (answered Yes)")
        answer(ctx, "d", "undo", True)
    got = same_on(ctx, lambda w: notes(ctx, w, "K"), "one note on both after the desktop's Undo", timeout=40)
    ctx.check([n[0] for n in got] == [64], f"the desktop's Undo should take only its own note (60): {got}")
    sleep(4)
    ss_undo(ctx, b)
    sleep(2)
    if ask_of(ctx, b, "undo"):
        ctx.note(f"{NAMES[b]}'s Undo asked: {ask_of(ctx, b, 'undo').get('text')} (answered Yes)")
        answer(ctx, b, "undo", True)
    got = same_on(ctx, lambda w: notes(ctx, w, "K") == [] and "empty", "no notes on both after the bandmate's Undo", timeout=40)


def _item(ctx, short="I", maker="d"):
    add(ctx, maker, short)
    ctx.do(maker, f"LV.midi_item(P, {lua_str(T(ctx, short))}, 2, 4) return LV.out(true)")
    ctx.quiet()
    sleep(5)


@scenario("m4 item: a move and a volume at once", "rt-merge 4", needs=("d",), wants=("l", "x"))
def item_two(ctx):
    b = B(ctx)
    _item(ctx)
    ctx.at_once({"d": item_set_lua(ctx, "I", {"D_POSITION": 6}, "Move media items"), b: item_set_lua(ctx, "I", {"D_VOL": 0.5})})
    got = same_on(ctx, lambda w: (lambda i: i and (i["p"], i["v"]))(item(ctx, w, "I")), "the item the same on both", timeout=45)
    ctx.check(got == (6, 0.5), f"both should stand (position 6, volume 0.5): {got}")


@scenario("m5 track: a rename and a fader at once", "rt-merge 5", needs=("d",), wants=("l", "x"))
def track_two(ctx):
    b = B(ctx)
    add(ctx, "d", "Tr")
    ctx.quiet()
    sleep(5)
    ctx.at_once({"d": f"LV.rename(P, {lua_str(T(ctx, 'Tr'))}, {lua_str(T(ctx, 'Tr2'))}) return true",
                 b: f"LV.set_vol(P, {lua_str(T(ctx, 'Tr'))}, 0.25) return true"})
    got = same_on(ctx, lambda w: (order(ctx, w), track_vol(ctx, w, "Tr2")), "the track the same on both", timeout=45)
    ctx.check(got == (["Tr2"], 0.25), f"both should stand (name Tr2, volume 0.25): {got}")


@scenario("m6 envelope: two points at once", "rt-merge 6", needs=("d",), wants=("l", "x"))
def env_two(ctx):
    b = B(ctx)
    add(ctx, "d", "E")
    ctx.quiet()
    ctx.do("d", f"LV.env_add(P, {lua_str(T(ctx, 'E'))}, {{ {{ 0, 1 }} }}) return LV.out(true)")

    def pts(w):
        return [(round(p["t"], 3), round(p["v"], 3)) for p in ctx.do(w, f"return LV.out(LV.env_points(P, {lua_str(T(ctx, 'E'))}))") or []]
    same_on(ctx, lambda w: pts(w) == [(0, 1)] and "one", "the envelope with one point on both", timeout=45)
    sleep(5)
    ctx.at_once({"d": f"LV.env_add(P, {lua_str(T(ctx, 'E'))}, {{ {{ 4, 0.5 }} }}) return true",
                 b: f"LV.env_add(P, {lua_str(T(ctx, 'E'))}, {{ {{ 8, 0.25 }} }}) return true"})
    sleep(3)  # (the 3 s settle)
    got = same_on(ctx, pts, "the points the same on both", timeout=45)
    ctx.check(got == [(0, 1), (4, 0.5), (8, 0.25)], f"both points should stand: {got}")


@scenario("m7 the same setting at once (Open): one place, one bar", "rt-merge 7", needs=("d",), wants=("l", "x"))
def same_setting(ctx):
    b = B(ctx)
    _item(ctx)
    pb0 = {w: put_back(ctx, w).get("at") for w in ("d", b)}
    ctx.at_once({"d": item_set_lua(ctx, "I", {"D_POSITION": 6}, "Move media items"), b: item_set_lua(ctx, "I", {"D_POSITION": 9}, "Move media items")})
    got = same_on(ctx, lambda w: (item(ctx, w, "I") or {}).get("p"), "one place on both", timeout=45)
    ctx.check(got in (6, 9), f"the item at {got}")
    sleep(2)
    bars = {w: put_back(ctx, w) for w in ("d", b)}
    told = [w for w in ("d", b) if bars[w].get("at") != pb0[w] and STANDS in (bars[w].get("text") or "")]
    ctx.note(f"the item at {got} on both; bars: " + " | ".join(f"{NAMES[w]}: {(bars[w].get('text') or '')[:140]}" for w in ("d", b)))
    want = "d" if got == 9 else b
    ctx.check(told == [want], f"'{STANDS}' should be on {NAMES[want]}'s bar only: on {[NAMES[w] for w in told]}")


@scenario("m7b set back in Claims: asked, not undone silently", "rt-merge 7b (c7eed9d)", needs=("d",), wants=("l", "x"))
def set_back(ctx):
    """Claims room. The desktop sets an item's volume 1 -> 0.5 (its auto-claim). The bandmate sets it back to 1: held and asked (the desktop's
    incoming ask), not sent; Keep (the panel's) puts it back to 0.5 there. Then the bandmate mutes the item (a setting the desktop didn't
    touch): straight out, no ask."""
    b = B(ctx)
    # (the item made by the bandmate: an item the claimer made in the last 10 minutes is all theirs, so any edit to it asks, rt-merge 3b; the
    # REAPER check's item was an older one. The first run here made it on the desktop, and the mute was put back, quietly, as a clash)
    _item(ctx, maker=b)
    in_mode(ctx, "open")
    ctx.do("d", item_set_lua(ctx, "I", {"D_VOL": 0.5}).replace(" return true", " return LV.out(true)"))
    same_on(ctx, lambda w: (item(ctx, w, "I") or {}).get("v") == 0.5 and "half", "volume 0.5 on both")
    ctx.wait("the desktop's auto-claim on the track, read on the bandmate",
             lambda: ctx.do(b, f"local band = LV.lib(); local sync = require('sync'); local cfg = band.settings(); local can, who = sync.authority(cfg, SONG, 'main'); local n = {lua_str(T(ctx, 'I'))}; return LV.out(who.is_claimed(n) and who.owner_of(n) or false)") == USER["d"], timeout=60)
    sleep(4)
    ctx.do(b, item_set_lua(ctx, "I", {"D_VOL": 1.0}).replace(" return true", " return LV.out(true)"))
    q = ctx.wait("the desktop's incoming ask", lambda: [a for a in incoming(ctx, "d") if a.get("from") == USER[b]], timeout=20, every=0.5)
    ctx.note(f"the desktop is asked: {q[0]}; the bandmate waits: {waiting(ctx, b)}")
    ctx.check((item(ctx, "d", "I") or {}).get("v") == 0.5, f"the set-back reached the desktop before any answer: {item(ctx, 'd', 'I')}")
    bar_answer(ctx, "d", q[0]["id"], False)
    ctx.wait("the bandmate's volume put back to 0.5 after Keep", lambda: (item(ctx, b, "I") or {}).get("v") == 0.5, timeout=20, every=1)
    sleep(3)
    marks = ctx.log_marks(["d", b])
    ctx.do(b, item_set_lua(ctx, "I", {"B_MUTE": 1}).replace(" return true", " return LV.out(true)"))
    try:
        ctx.wait("the bandmate's mute on the desktop", lambda: (item(ctx, "d", "I") or {}).get("m") == 1, timeout=60, every=1)
    except Fail:
        raise Fail(f"the bandmate's mute never reached the desktop in 60 s: {NAMES[b]} {item(ctx, b, 'I')}, desktop {item(ctx, 'd', 'I')}; "
                   f"{NAMES[b]}'s log since: {[l[9:200] for l in ctx.log_since(b, marks)][-6:]}; bar {put_back(ctx, b).get('text')!r}")
    ctx.check(not [a for a in incoming(ctx, "d") if a.get("from") == USER[b]], f"the mute asked: {incoming(ctx, 'd')}")
    ctx.note(f"the mute went out with no ask; {NAMES[b]}'s log: {[l[9:160] for l in ctx.log_since(b, marks)][-3:]}")


@scenario("m7c Driver only: put back with the driver's words", "rt-merge 7c", needs=("d",), wants=("l", "x"))
def driver_only(ctx):
    b = B(ctx)
    _item(ctx)
    drv = ctx.do("d", "local band = LV.lib(); local cfg = band.settings(); return LV.out(require('sync').driver(cfg, SONG, 'main', band.read_json(band.session_path(cfg, SONG))) or false)")
    ctx.note(f"the room's driver: {drv}")
    if drv == USER[b]:
        raise Skip(f"the bandmate {drv} is the driver here")
    in_mode(ctx, "driver")
    marks = ctx.log_marks([b])
    ctx.do(b, item_set_lua(ctx, "I", {"D_POSITION": 7}, "Move media items").replace(" return true", " return LV.out(true)"))
    ctx.wait("the bandmate's move put back", lambda: (item(ctx, b, "I") or {}).get("p") == 2, timeout=30, every=1)
    lines = [l for l in ctx.log_since(b, marks) if "Not sent" in l or "driver" in l]
    ctx.note(f"{NAMES[b]}'s log: {[l[9:200] for l in lines][-3:]}")
    ctx.check(any(f"only the driver ({drv}) edits in this room" in l for l in lines), f"no 'only the driver ({drv}) edits in this room' line: {lines[-3:]}")
    ctx.check(not any("claim it" in l for l in lines), "'claim it' said in Driver only")
    ctx.check((item(ctx, "d", "I") or {}).get("p") == 2, f"the move reached the desktop: {item(ctx, 'd', 'I')}")


@scenario("m8 delete against a trim at once", "rt-merge 8", needs=("d",), wants=("l", "x"))
def delete_trim(ctx):
    b = B(ctx)
    _item(ctx)
    ctx.at_once({"d": f"LV.delete_items_on(P, {lua_str(T(ctx, 'I'))}) return true", b: item_set_lua(ctx, "I", {"D_LENGTH": 2.5}, "Trim items")})
    same_on(ctx, lambda w: item(ctx, w, "I") is False and "gone", "the item gone on both", timeout=60)


@scenario("m9 no hold: an edit right after a bandmate's goes out", "rt-merge 9", needs=("d",), wants=("l", "x"))
def no_hold(ctx):
    b = B(ctx)
    _item(ctx)
    pb0 = put_back(ctx, b).get("at")
    ctx.do("d", item_set_lua(ctx, "I", {"D_POSITION": 5}, "Move media items").replace(" return true", " return LV.out(true)"))
    ctx.wait("the desktop's move on the bandmate", lambda: (item(ctx, b, "I") or {}).get("p") == 5, timeout=20, every=0.3)
    marks = ctx.log_marks([b])
    sleep(0.8)
    ctx.do(b, item_set_lua(ctx, "I", {"D_VOL": 0.7}).replace(" return true", " return LV.out(true)"))
    got = same_on(ctx, lambda w: (lambda i: i and (i["p"], i["v"]))(item(ctx, w, "I")), "both edits on both", timeout=30)
    ctx.check(got == (5, 0.7), f"after the bandmate's edit: {got}")
    ctx.check(put_back(ctx, b).get("at") == pb0, f"a put-back bar on the bandmate: {put_back(ctx, b).get('text')}")
    lines = log_find(ctx, b, marks, "is editing that item")
    ctx.note(f"{NAMES[b]}'s log: {[l[9:200] for l in lines][:2]}")
    ctx.check(any(f"{USER['d']} is editing that item" in l for l in lines), f"no '{USER['d']} is editing that item too' line on {NAMES[b]}")
    ctx.check(not log_find(ctx, b, marks, "Not sent"), "a 'Not sent' line on the bandmate")


@scenario("m10 web: mute an item a bandmate is editing in REAPER", "rt-merge 10", needs=("d",), wants=("l", "x"))
def web_mute(ctx):
    from sets._web import page
    from sets.wcedit import lane_of, item_xy, click, edit_mode
    b = B(ctx)
    _item(ctx)
    with page(ctx, b, "project/arrange") as p:
        edit_mode(p)
        la = lane_of(p, ctx, "I")
        p.wait("the item on the page", "(l) => (ssDaw.lanes[l] || []).length === 1", la)
        ctx.do("d", item_set_lua(ctx, "I", {"D_POSITION": 3}, "Move media items").replace(" return true", " return LV.out(true)"))
        ctx.wait("the desktop's move on the bandmate", lambda: (item(ctx, b, "I") or {}).get("p") == 3, timeout=20, every=0.3)
        p.wait("the moved item on the page", "(l) => (ssDaw.lanes[l] || []).length === 1 && Math.abs(ssDaw.lanes[l][0].p - 3) < 0.01", la)
        m = item_xy(p, la)
        click(p, m["x"], m["y"])
        p.wait("the item selected", "() => !document.querySelector('#song .dedit button').disabled")
        p.pg.click("#song .dedit button:has-text('Mute')")
        r = p.wait("dawedit's answer", "() => { const r = ssTabs.topics.dawedit; return r && r.id && (r.why || r.ask || r.ok) ? r : null; }", timeout=10)
        ctx.note(f"the page's answer: {r}")
        ctx.check(r.get("ok") and not r.get("why"), f"the mute was refused: {r}")
        same_on(ctx, lambda w: (item(ctx, w, "I") or {}).get("m") == 1 and "muted", "muted on both", timeout=30)
        p.no_errors()
