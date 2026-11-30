"""rt-mac: how long an edit takes to reach the Mac (the one computer off the home network) and back (docs/rt/rt-mac.md).
s1: five new tracks made on the desktop, each timed until it shows on the Mac, then five made on the Mac, timed until they show on the desktop;
then one deletion each way. Times are on the studio's shared link clock (direct.shared_now: both ends read the same clock), from just after
the edit's undo block to the first defer pass on the other computer that sees it. Runs as a bandmate's edits in "LV Checks"; the tracks
are the scenario's own and deleted after it. Nothing plays, nothing is recorded, nothing is saved."""
import statistics, time
from live import scenario, Fail, lua_str, NAMES
from sets._lv import SONG, setup, T, names, sleep

ROUNDS = 5


def trip(ctx, a, z, short, gone=False):
    """An edit on a (a new track `short`, or with `gone` its deletion), timed until z shows it. -> seconds on the shared clock."""
    ctx.do(z, f"return LV.out(LV.watch(P, {lua_str(T(ctx, short))}, {'true' if gone else 'false'}))")
    if gone:
        sent = ctx.do(a, f"LV.delete_tracks(P, {names(ctx, short)}) return LV.out(LV.now())")
    else:
        sent = ctx.do(a, f"LV.add_tracks(P, {names(ctx, short)}) return LV.out(LV.now())")
    seen = ctx.wait(f"{short} {'gone' if gone else 'there'} on {NAMES[z]}", lambda: ctx.do(z, "return LV.out(LV.seen())") or None, timeout=200, every=1)
    if seen == "timeout":
        raise Fail(f"{short}: not {'gone' if gone else 'there'} on {NAMES[z]} after 180 s")
    return float(seen) - float(sent)


def clock(ctx, w):
    return ctx.do(w, "LV.lib() local ok, d = pcall(require, 'direct') return LV.out(ok and d.shared_now and d.shared_now() ~= nil or false)")


def summary(xs):
    return f"median {statistics.median(xs):.2f} s, min {min(xs):.2f}, max {max(xs):.2f} ({', '.join(f'{x:.2f}' for x in xs)})"


@scenario("s1 an edit's trip: desktop to Mac and back", "rt-mac latency", needs=("d", "m"))
def latency(ctx):
    shared = {w: clock(ctx, w) for w in ("d", "m")}
    ctx.note("shared link clock: " + ", ".join(f"{NAMES[w]} {'yes' if v else 'NO (whole seconds from os.time)'}" for w, v in shared.items()))
    out = {}
    for a, z in (("d", "m"), ("m", "d")):
        xs = []
        for i in range(ROUNDS):
            xs.append(trip(ctx, a, z, f"{a}{i}"))
            sleep(2)
        out[(a, z)] = xs
        ctx.note(f"new track, {NAMES[a]} -> {NAMES[z]}: {summary(xs)}")
    for a, z in (("d", "m"), ("m", "d")):
        ctx.note(f"deletion, {NAMES[a]} -> {NAMES[z]}: {trip(ctx, a, z, f'{a}0', gone=True):.2f} s")
    ctx.check(all(x >= -0.5 for xs in out.values() for x in xs), f"a trip read negative: the two ends' clocks disagree ({out})")
