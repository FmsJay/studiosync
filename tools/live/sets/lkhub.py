"""rt-linkchecks 2.7: a song's hub by who reaches whom (docs/rt/rt-hubrank.md "To check on three real computers" 1-6), rt-hubsmall's
items 1 and 3 (the hub block's `stalls`; a computer neither side lists), rt-hubfix's handover, and an hour with no hub flapping (h9, meant
as a background run: `-k h9`). Partial reach is made only inside LinuxBox: iptables rules for one peer's Tailscale address on the direct
link's port 47281 (tools/lab/netlab.sh through lab.sh net x; James's OK for LinuxBox), always undone after. Live audio stays muted and
deafened: what's read is the counters and lists, never sound. "LK Checks"' home is the desktop (it published it); for the ranking itself
(h2) the desktop hands the song's hub to a name nobody runs ("LK Away"), so the home is away, and hands it back to itself after."""
import json, os, subprocess, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import sleep, USER, peer_ips, x_syncthing, _LAB
from sets._lk import SONG, setup

AWAY = "LK Away"
ORDER = ("d", "l", "x")


def view(ctx, w):
    """w's published hub view of the song: {hub, why, home, far, passed, lag, ...}."""
    r = ctx.do(w, "local band = LV.lib(); return LV.out(require('hub').view(band.settings(), SONG) or false)")
    return r if isinstance(r, dict) else {}


def views(ctx):
    return {w: view(ctx, w) for w in ctx.on}


def sees(ctx, of_w, by_w):
    """Whom of_w's direct link reaches, as by_w has its status over the link (presence live): a list, or None."""
    r = ctx.do(by_w, f"local band = LV.lib(); local l = require('presence').live(band.settings(), SONG, 'main') or {{}}; local s = l[ {lua_str(USER[of_w])} ]; return LV.out(s and s.hub and s.hub.sees or false)")
    return r if isinstance(r, list) else None


def health(ctx, w):
    return ctx.do(w, "local band = LV.lib(); local ok, r = pcall(require('hub').health_row, band.settings(), { song = SONG, room = 'main' }); return LV.out(ok and (type(r) == 'table' and r[4] or r) or ('error: ' .. tostring(r)))")


def hub_lines(ctx, marks, ws=None):
    out = {}
    for w in (ws or ctx.on):
        out[w] = [l[9:200] for l in ctx.log_since(w, marks) if ("you're the hub for '" + SONG) in l or ("'" + SONG + "': ") in l and "hub" in l]
    return out


def ts_ip(w):
    """w's Tailscale IPv4 (desktop or laptop), asked now (they change)."""
    if w == "d":
        return subprocess.run(["tailscale", "ip", "-4"], capture_output=True, text=True, timeout=20).stdout.split()[0]
    return subprocess.run(["ssh", "-o", "LogLevel=ERROR", "-o", "ConnectTimeout=8", "-o", "BatchMode=yes", "laptop", "tailscale ip -4"],
                          capture_output=True, text=True, timeout=20).stdout.split()[0]


def x_block(ip, port="47281"):
    r = subprocess.run(["bash", str(_LAB), "net", "x", "block", ip, port], capture_output=True, text=True, timeout=60)
    return r.stdout.strip()


def x_undo():
    r = subprocess.run(["bash", str(_LAB), "net", "x", "undo"], capture_output=True, text=True, timeout=60)
    return r.stdout.strip()


def blocked(ctx, w, port="47281"):
    """LinuxBox's direct link to w cut (inside LinuxBox only); every rule undone after the scenario."""
    ip = ts_ip(w)
    ctx.cleanups.append(x_undo)
    out = x_block(ip, port)
    ctx.note(f"LinuxBox: {NAMES[w]}'s {ip} port {port} blocked ({out.count('changed:')} rule(s))")
    return ip


def same_hub(ctx, timeout=120):
    def ok():
        v = views(ctx)
        hs = {w: x.get("hub") for w, x in v.items()}
        return v if len(set(hs.values())) == 1 and None not in hs.values() else None
    return ctx.wait("one hub in every view", ok, timeout=timeout, every=3)


def hand(ctx, to):
    return ctx.do("d", f"local band = LV.lib(); local ok, why = require('hub').hand_song(band.settings(), SONG, {lua_str(to)}); return LV.out(ok and true or why)")


def _stay(ctx, marks, secs, ws=None):
    sleep(secs)
    lines = hub_lines(ctx, marks, ws)
    return {w: l for w, l in lines.items() if l}


@scenario("h1 baseline: one hub, each status sees the two others", "rt-hubrank 1; rt-hubfix part 2 1", needs=("d", "l", "x"))
def baseline(ctx):
    v = same_hub(ctx)
    ctx.note("views: " + " | ".join(f"{NAMES[w]}: {x.get('hub')} ({x.get('why')}), home {x.get('home')}, far {x.get('far')}" for w, x in v.items()))
    for w in ctx.on:
        ctx.check(not v[w].get("far"), f"{NAMES[w]}'s view has far {v[w].get('far')}")
        other = next(o for o in ctx.on if o != w)
        s = sees(ctx, w, other)
        want = sorted(USER[o] for o in ctx.on if o != w)
        ctx.note(f"{NAMES[w]}'s status (on {NAMES[other]}): sees {s}")
        ctx.check(s is not None and all(u in s for u in want), f"{NAMES[w]}'s status sees {s}, want {want}")
    for w in ctx.on:
        ctx.note(f"{NAMES[w]}'s Health: {str(health(ctx, w))[:200]}")


@scenario("h2 partial reach: the hub moves to the computer both reach; stays; no move back; a short drop", "rt-hubrank 2, 3, 4, 5", needs=("d", "l", "x"))
def partial_reach(ctx):
    ctx.cleanups.append(lambda: hand(ctx, USER["d"]))
    r = hand(ctx, AWAY)
    ctx.check(r is True, f"hand_song to {AWAY}: {r}")
    sleep(20)
    v = same_hub(ctx, 180)
    h = next(iter(v.values()))["hub"]
    hw = next(w for w in ORDER if USER[w] == h)
    cut = hw if hw != "x" else "d"  # (LinuxBox loses the hub, or the desktop when LinuxBox is the hub)
    third = next(w for w in ORDER if w not in ("x", cut))
    ctx.note(f"home {AWAY} (away); hub {h}; cutting LinuxBox from {NAMES[cut]}: {NAMES[third]} reaches both")
    marks = ctx.log_marks()
    t0 = time.time()
    blocked(ctx, cut)
    ctx.wait(f"{NAMES[cut]} and LinuxBox dropping each other from sees", lambda: (lambda a, b: a is not None and b is not None and USER["x"] not in a and USER[cut] not in b)(
        sees(ctx, cut, third), sees(ctx, "x", third)), timeout=60, every=2)
    ctx.note(f"dropped from each other's sees {time.time() - t0:.0f} s after the block")
    t1 = time.time()
    ctx.wait(f"every view naming {USER[third]} (ranked)", lambda: all(x.get("hub") == USER[third] for x in views(ctx).values()), timeout=120, every=2)
    v = views(ctx)
    ctx.note(f"{USER[third]} in every view {time.time() - t1:.0f} s after the sees dropped: " + " | ".join(f"{NAMES[w]} why {x.get('why')}" for w, x in v.items()))
    # ("ranked" names it; once it holds the role the next look says "kept", the holder's word, unless a home here was passed over: elect_song.
    # The first run read it a few seconds after the move and failed on "kept")
    ctx.check(v[third].get("why") in ("ranked", "kept"), f"{NAMES[third]}'s view says why {v[third].get('why')}, want ranked (or kept once it holds it)")
    sleep(5)
    lines = hub_lines(ctx, marks)
    ctx.note(f"hub lines: {lines}")
    ctx.check(len([l for l in lines[third] if "you're the hub" in l]) == 1, f"{NAMES[third]}: {lines[third]}")
    if cut != "x" or hw == cut:
        ctx.check(len([l for l in lines[hw] if "is its hub now" in l]) == 1, f"the old hub {NAMES[hw]}: {lines[hw]}")
    ctx.note(f"{NAMES[third]}'s Health: {str(health(ctx, third))[:240]}")
    # 3: it stays (LK_STAY s, 600 by default; the background h9 watches an hour)
    stay = int(os.environ.get("LK_STAY", "600"))
    m2 = ctx.log_marks()
    flaps = _stay(ctx, m2, stay)
    ctx.check(not flaps, f"hub lines during {stay} s with the block on: {flaps}")
    ctx.note(f"no hub lines for {stay} s with the block on")
    # 4: no move back
    x_undo()
    m3 = ctx.log_marks()
    ctx.wait("sees filled again", lambda: (lambda a: a is not None and USER["x"] in a)(sees(ctx, cut, third)), timeout=90, every=3)
    flaps = _stay(ctx, m3, 90)
    v = views(ctx)
    ctx.check(all(x.get("hub") == USER[third] for x in v.values()) and not flaps, f"after the block went: views {[x.get('hub') for x in v.values()]}, lines {flaps}")
    ctx.note(f"block removed: the hub stays {USER[third]}, no hub lines in 90 s")
    # 5: a short drop: the same link blocked 20 s
    m4 = ctx.log_marks()
    x_block(ts_ip(cut))
    sleep(20)
    x_undo()
    flaps = _stay(ctx, m4, 60, [third] + ([cut] if cut != third else []))
    ctx.check(not flaps, f"a 20 s drop wrote hub lines: {flaps}")
    ctx.note("a 20 s drop: no hub lines on the hub or the other computer")


@scenario("h6 the home hosts while one can't reach it", "rt-hubrank 6", needs=("d", "l", "x"))
def home_hosts(ctx):
    v = same_hub(ctx)
    ctx.check(all(x.get("home") == USER["d"] for x in v.values()), f"the song's home isn't the desktop: {[x.get('home') for x in v.values()]}")
    marks = ctx.log_marks()
    blocked(ctx, "d")
    ctx.wait("the desktop's view naming LinuxBox in far", lambda: USER["x"] in (view(ctx, "d").get("far") or []), timeout=90, every=2)
    sleep(40)
    v = views(ctx)
    ctx.note("views: " + " | ".join(f"{NAMES[w]}: {x.get('hub')} ({x.get('why')}) far {x.get('far')}" for w, x in v.items()))
    for w in ("d", "l"):
        ctx.check(v[w].get("hub") == USER["d"] and v[w].get("why") == "home", f"{NAMES[w]}'s view: {v[w].get('hub')} ({v[w].get('why')})")
    hrow = str(health(ctx, "d"))
    ctx.note(f"the desktop's Health: {hrow[:260]}")
    ctx.check(f"No direct link to this project's hub from: {USER['x']}" in hrow, "Health doesn't name LinuxBox in 'No direct link to this project's hub from'")
    lines = hub_lines(ctx, marks, ["d", "l"])
    ctx.check(not any(lines.values()), f"hub lines while the home hosts: {lines}")


@scenario("s1 the hub block's stalls counter (deafened: counters only)", "rt-hubsmall 1 (counters)", needs=("x",), wants=("d", "l"))
def stalls_counter(ctx):
    for w in ctx.on:
        st = ctx.do(w, "local band = LV.lib(); if not reaper.StudioSync_LiveAudioStatus then return LV.out(false) end; local s = band.json_decode(reaper.StudioSync_LiveAudioStatus()); return LV.out(s and s.hub or false)")
        ctx.note(f"{NAMES[w]}'s hub block: {json.dumps(st)[:300] if st else st}")
        ctx.check(isinstance(st, dict) and "stalls" in st, f"{NAMES[w]}'s hub block has no stalls: {st}")


@scenario("s3 a computer neither side lists: vouched by the third", "rt-hubsmall 3 (laptop and LinuxBox late at each other)", needs=("d", "l", "x"))
def vouched(ctx):
    """The brief's limits put the rule inside LinuxBox and its Syncthing only, so the late pair is the laptop and LinuxBox (rt-hubsmall's text
    has the desktop and the laptop): the link's TCP between them blocked (UDP open), LinuxBox's Syncthing paused; the desktop reaches both.
    After about 45 s each says the other's status is late here but the desktop's computer reaches it, and each lists the other for live audio."""
    marks = ctx.log_marks()
    blocked(ctx, "l", "47281/tcp")
    ctx.cleanups.append(lambda: x_syncthing(False))
    ctx.check(x_syncthing(True), "LinuxBox's Syncthing didn't pause")
    want = {"l": f"live audio: {USER['x']}'s status is late here, but {USER['d']}'s computer reaches it",
            "x": f"live audio: {USER['l']}'s status is late here, but {USER['d']}'s computer reaches it"}
    t0 = time.time()
    got = {}
    end = time.time() + 180
    while time.time() < end and len(got) < 2:
        for w, text in want.items():
            if w not in got and [l for l in ctx.log_since(w, marks) if text in l]:
                got[w] = round(time.time() - t0)
        sleep(3)
    ctx.note(f"said after (s): { {NAMES[w]: s for w, s in got.items()} }")
    for w in ("l", "x"):
        o = "x" if w == "l" else "l"
        peers = ctx.do(w, "local band = LV.lib(); local s = band.json_decode(reaper.StudioSync_LiveAudioStatus() or '') or {}; local o = {}; for _, p in ipairs(s.peers or {}) do o[#o + 1] = p.name or p.user or p.peer end; return LV.out(o)")
        ctx.note(f"{NAMES[w]}'s live audio list: {peers}")
    ctx.check(len(got) == 2, f"not said on: {[NAMES[w] for w in want if w not in got]}")


@scenario("f3 hand the hub over: listeners follow through the new hub", "rt-hubfix 3", needs=("d", "l", "x"))
def handover(ctx):
    """The song's hub handed to the laptop, then back to the desktop: each time every view names it within seconds, and the live audio
    state of the others reads "hub" (through it) once it serves. Deafened: the states are read, not heard."""
    ctx.cleanups.append(lambda: hand(ctx, USER["d"]))

    def la(w):
        return ctx.do(w, "local band = LV.lib(); local s = band.json_decode(reaper.StudioSync_LiveAudioStatus() or '') or {}; return LV.out(s.hub and { state = s.hub.state, serve = s.hub.serve, fallbacks = s.hub.fallbacks } or false)")
    for to in ("l", "d"):
        t0 = time.time()
        r = hand(ctx, USER[to])
        ctx.check(r is True, f"hand_song to {USER[to]}: {r}")
        ctx.wait(f"every view naming {USER[to]}", lambda: all(x.get("hub") == USER[to] for x in views(ctx).values()), timeout=120, every=2)
        ctx.note(f"{USER[to]} in every view {time.time() - t0:.0f} s after the hand-over")
        sleep(10)
        ctx.note("live audio hub states: " + " | ".join(f"{NAMES[w]} {la(w)}" for w in ctx.on))


@scenario("h9 an hour without hub flaps (background)", "rt-hubfix part 2 3; rt-hubrank 3", needs=("d", "l", "x"))
def no_flap(ctx):
    secs = int(os.environ.get("LK_WATCH", "3600"))
    marks = ctx.log_marks()
    t0 = time.time()
    seen = {}
    while time.time() - t0 < secs:
        sleep(min(300, secs - (time.time() - t0)))
        seen = {w: l for w, l in hub_lines(ctx, marks).items() if l}
        ctx.note(f"{(time.time() - t0) / 60:.0f} min: hub lines {seen or 'none'}")
        if seen:
            break
    waiting = {w: [l[9:160] for l in ctx.log_since(w, marks) if "to have the newer StudioSync extension" in l] for w in ctx.on}
    ctx.check(not seen, f"hub lines within {secs} s: {seen}")
    ctx.check(not any(waiting.values()), f"'waiting for ... newer StudioSync extension' lines: {waiting}")
