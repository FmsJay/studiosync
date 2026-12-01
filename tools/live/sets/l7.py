"""rt-l7: public guest links without Tailscale (docs/rt/rt-l7.md; docs/rt/remaining-2026-11-29.md L7; rt-guestnet "REAPER and phone checks"
1 and 3-7). Desktop only (`--on d`), plus James's S23 through tools/devices (adb on its own server, Chrome over CDP) for the public guest.

Sound: the desktop plays a source track of 1 kHz bursts at -60 dBFS (a generated WAV, track at -30 dB; metronome off; live audio stays
deafened and muted). A guest page never opens a microphone: tools/devices/guestfake.js answers getUserMedia with the page's own output
through a 20 ms delay and +50 dB (a fake "cable" from output to input), sends nothing to the speaker, and the guest's volume at the host is
0.001 (-60 dB), so what the guest sends back is about -70 dBFS on the desktop's output. A take that lands in time puts the guest's copy of
the bursts on top of the source's. The public link, its code and the computer's name are never printed.

  l7 tailnet guest       a tailnet guest link (:8443) in headless Chrome on the desktop: joins, hears, is heard, its take lands in time
                         (check 7, and a dry run of everything the phone does)
  l7 public guest        Public links on; a public link; its code refused on :8443; the S23 off the tailnet (its Tailscale off, back by
                         itself) on mobile data opens it, Joins, runs the loopback test, hears, is heard, records a take that lands in
                         time; the host lists it as public; the same link in a second browser (desktop Chrome through the public address)
                         is "used already"; Public links off ends the phone's session; Funnel gone (checks 1, 3-6)
"""
import contextlib, os, sys, time, urllib.error, urllib.request
from live import scenario, Skip, Fail, NoAnswer, lua_str
from sets._lv import SONG, setup, T

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "devices"))
import devlib as D  # noqa: E402
import guestnet as G  # noqa: E402

GAIN = 0.001          # the guest's volume at the host (-60 dB)
SRC_DBFS, SRC_VOL = -30.0, 10 ** (-30 / 20)  # the bursts in the WAV, and the source track's volume: -60 dBFS at the master
PLAY_S = 22.0         # the desktop plays from 0 this long (the bursts run 0.5 .. 20.7 s)
IN_TIME_MS = 30       # a take's bursts within this of the source's (the page's own err for a measured round trip is 8 ms)
CABLE_S = float(os.environ.get("L7_CABLE_S", "0.02"))  # the fake cable's own delay (the loopback test measures it with the rest)
# The phone's Tailscale off this long (it reconnects by itself): 0 by default. Not needed for an off-tailnet path: the S23's Chrome resolves
# names itself (public DNS; tailnet names don't resolve there at all, seen 11-30) and the Tailscale VPN routes only tailnet addresses, so the
# public link already goes to Funnel's relay over mobile data. vpn_routes() checks that each run. Turning it off needs James's OK.
OFF_S = int(os.environ.get("L7_OFF_S", "0"))


def _redacted(fn):
    """Exceptions (Playwright's carry the URL) come out with the link taken out."""
    def run(ctx):
        try:
            return fn(ctx)
        except (Skip, Fail, NoAnswer) as e:
            raise type(e)(G.redact(e, getattr(ctx, "link", None)))
        except Exception as e:  # noqa: BLE001
            raise Fail(G.redact(f"{type(e).__name__}: {e}", getattr(ctx, "link", None))[:1500])
    run.__name__ = fn.__name__
    return run


# ---- the desktop's side --------------------------------------------------------------------------------------------------------------------
def audio_alive(ctx):
    """The desktop's audio hook is being called (REAPER's device running, not stalled): its count moves in 1 s. On 11-30 the desktop's ASIO
    stalled (Audio_IsRunning 1, the play position frozen, the hook's count still) and every guest heard nothing: refused here instead."""
    import re
    n = lambda: int(re.search(r'"post":(\d+)', ctx.do("d", "return LV.out(reaper.StudioSync_LiveAudioStatus())")).group(1))  # noqa: E731
    a = n()
    time.sleep(1)
    if n() == a:
        raise NoAnswer("the desktop's REAPER audio isn't running (its audio hook isn't called): Options > Preferences > Audio, or reset the device")


def source(ctx):
    """The source track with the bursts (its WAV in the project's recording folder, deleted afterwards). -> the bursts' project times."""
    folder = ctx.do("d", 'return LV.out(reaper.GetProjectPathEx(P, ""))')
    os.makedirs(folder, exist_ok=True)
    wav = os.path.join(folder, "LV-l7-src-%s.wav" % time.strftime("%H%M%S"))
    times = G.src_wav(wav, dbfs=SRC_DBFS)
    ctx.files.append(wav)
    name = T(ctx, "Src")
    ctx.do("d", f"""
LV.add_tracks(P, {{ {lua_str(name)} }})
local tr = LV.track(P, {lua_str(name)})
LV.block(P, "Insert media items", function()
  local it = reaper.AddMediaItemToTrack(tr)
  local tk = reaper.AddTakeToMediaItem(it)
  reaper.SetMediaItemTake_Source(tk, reaper.PCM_Source_CreateFromFile({lua_str(wav.replace(chr(92), '/'))}))
  reaper.SetMediaItemInfo_Value(it, "D_POSITION", 0)
  reaper.SetMediaItemInfo_Value(it, "D_LENGTH", {times[-1] + 2.0})
  reaper.SetMediaTrackInfo_Value(tr, "D_VOL", {SRC_VOL})
end)
return LV.out(true)""")
    return times


def play(ctx):
    """The desktop plays the song from 0 (metronome off for it); stopped by the returned function (also a cleanup)."""
    was = ctx.do("d", """
local was = { cur = reaper.GetCursorPositionEx(P), met = reaper.GetToggleCommandStateEx(0, 40364) }
if was.met == 1 then reaper.Main_OnCommand(40364, 0) end
reaper.SetEditCurPos2(P, 0, false, false)
reaper.OnPlayButtonEx(P)
return LV.out(was)""")
    done = []

    def stop():
        if done:
            return
        done.append(1)
        ctx.do("d", f"reaper.OnStopButtonEx(P); reaper.SetEditCurPos2(P, {was['cur']}, false, false); if {was['met']} == 1 and "
                    "reaper.GetToggleCommandStateEx(0, 40364) == 0 then reaper.Main_OnCommand(40364, 0) end return LV.out(true)")
    ctx.cleanups.append(stop)
    return stop


def heard_while_playing(ctx, gid, secs):
    """Play PLAY_S, reading the guest's row (its level at the host, after its 0.001 volume) every 0.5 s. -> the loudest level and lives."""
    stop = play(ctx)
    peak, live, t0 = 0.0, 0, time.time()
    try:
        while time.time() - t0 < secs:
            r = D.guest_row(gid) or {}
            peak = max(peak, float(r.get("peak") or 0))
            live += 1 if r.get("live") else 0
            time.sleep(0.5)
    finally:
        stop()
    return peak, live


def take_item(ctx, gname):
    return ctx.do("d", f"""
local tr = LV.track(P, {lua_str(gname + ' (guest)')})
if not tr or reaper.CountTrackMediaItems(tr) == 0 then return LV.out(false) end
local it = reaper.GetTrackMediaItem(tr, reaper.CountTrackMediaItems(tr) - 1)
local tk = reaper.GetActiveTake(it)
local src = tk and reaper.GetMediaItemTake_Source(tk)
return LV.out({{ pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION"), len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH"),
  offs = tk and reaper.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS") or 0, rate = tk and reaper.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE") or 1,
  file = src and reaper.GetMediaSourceFileName(src, "") or "" }})""")


def in_time(ctx, gname, times, wait_s=90):
    """The guest's take on '<name> (guest)' against the source's bursts. -> (ok, the measure)."""
    it = ctx.wait("the guest's take on its track", lambda: take_item(ctx, gname), timeout=wait_s, every=3)
    if it["file"] and os.path.basename(it["file"]).lower().endswith(".wav"):
        ctx.files.append(it["file"])
    r = G.take_offset(it["file"], it["pos"], it["offs"], it["rate"], times)
    r["item"] = {k: round(v, 3) for k, v in it.items() if k != "file"}
    # (placement is judged on the take's first bursts: the page places a take by its first frame. What happens later inside the take, the
    # guest's playback read faster or slower by its pace control, or a hole, moves the rest as it would for a real guest playing along; it is
    # measured as drift (ms per s, a straight-line fit) and the last burst's offset, and reported, not judged here)
    offs = r.get("offsets_ms", [])
    r["first3_ms"] = offs[:3]
    if len(offs) >= 2:
        import numpy as np
        src = [t for t in times]
        got_t = np.arange(len(offs))  # (bursts are ~1 s apart: per-burst slope ~ ms per s)
        r["drift_ms_per_s"] = round(float(np.polyfit(got_t, offs, 1)[0]) / (sum(G.GAPS) / len(G.GAPS)), 2)
        r["last_ms"] = offs[-1]
    ok = r["n"] >= 10 and len(offs) >= 3 and max(abs(v) for v in offs[:3]) <= IN_TIME_MS
    return ok, r


def hear_from(dump, rate_db=-75.0):
    """From the page's own tap: seconds whose 1 kHz level reached rate_db (the bursts arrive at about -60 dBFS)."""
    return [h for h in (dump or {}).get("hear", []) if h[1] >= rate_db]


def lines(dump, what):
    return [r for r in (dump or {}).get("log", []) if r[1] == what]


# ---- the tailnet guest, on the desktop ---------------------------------------------------------------------------------------------------
@scenario("l7 tailnet guest", "rt-guestnet 7 (+dry run)", needs=("d",))
@_redacted
def tailnet_guest(ctx):
    desk_guest(ctx, public=False)


@scenario("l7 public guest from the desktop", "rt-guestnet 3-4 (internet path, no phone)", needs=("d",))
@_redacted
def public_desk_guest(ctx):
    desk_guest(ctx, public=True)


def desk_guest(ctx, public):
    """A guest in headless Chrome on the desktop: a tailnet link, or a public one reached as the internet does (public DNS: Funnel's relay)."""
    from playwright.sync_api import sync_playwright
    ctx.files, ctx.link = [], None
    ctx.cleanups.append(lambda: _remove(ctx))
    audio_alive(ctx)
    times = source(ctx)
    gname = T(ctx, "Pub" if public else "Tail")
    args = D.chrome_args() + ["--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream"]
    if public:
        public_on(ctx)
        ctx.cleanups.append(lambda: public_off(ctx) if D.state().get("guestweb", {}).get("public_on") else None)
    gid, ctx.link = D.make_guest(gname, minutes=15, gain=GAIN, public=public)
    ctx.cleanups.append(lambda: D.guest_row(gid) and D.kick_guest(gid))
    ctx.check((":10000/" if public else ":8443/") in ctx.link, "the link isn't on its port")
    url = ctx.link
    if public and os.environ.get("L7_DIRECT"):  # (diagnosis: the public listener itself, without Funnel in front)
        url = "http://127.0.0.1:47320/guest.html?g=" + ctx.link.rsplit("g=", 1)[-1]
    elif public:
        host = ctx.link.split("/")[2].split(":")[0]
        ip = G.public_ip(host)
        ctx.check(ip, "public DNS has no address for the computer")
        args.append("--host-resolver-rules=MAP %s %s" % (host, ip))
    with sync_playwright() as pw:
        b = pw.chromium.launch(executable_path=D.CHROME, headless=True, args=args)
        try:
            pg = b.new_context().new_page()
            pg.add_init_script(G.FAKE_JS)
            pg.goto(url, wait_until="domcontentloaded", timeout=30000)
            pg.evaluate("(p) => { window.__l7.run(p); }", {"delay_s": 0, "loop_test": True, "play_wait_s": 60, "rec_after_s": 1, "cable_s": CABLE_S})
            ctx.wait("the guest live on the host's row", lambda: (D.guest_row(gid) or {}).get("live"), timeout=40, every=1)
            ctx.wait("the page's loopback test", lambda: lines(pg.evaluate("window.__l7.dump()"), "ready to record"), timeout=30, every=1)
            peak, live = heard_while_playing(ctx, gid, PLAY_S)
            try:
                ok_time, m = in_time(ctx, gname, times, wait_s=60)
            except Fail as e:
                ok_time, m = False, str(e)
            extra = {}
            if public and not os.environ.get("L7_DIRECT"):  # (checks 5-6 here too: the same link in another browser; Public links off ends it)
                extra["listed_public"] = bool((D.guest_row(gid) or {}).get("pub"))
                try:
                    extra["second_browser"] = second_browser(ctx, pw, ctx.link)
                except Exception as e:  # noqa: BLE001
                    extra["second_browser"] = {"error": G.redact(e, ctx.link)[:200]}
                t1 = time.time()
                public_off(ctx)
                end = None
                while time.time() - t1 < 30 and not end:
                    end = "session has ended" in (pg.text_content("#msg") or "")
                    time.sleep(0.25)
                extra.update(ended_in_s=round(time.time() - t1, 2) if end else None, page_conn=pg.text_content("#conn"), page_msg=pg.text_content("#msg"),
                             guest_gone=D.guest_row(gid) is None, funnel_gone=funnel_gone())
            dump = pg.evaluate("window.__l7.dump()")
        finally:
            b.close()
    hears = hear_from(dump)
    rt = [r[2] for r in lines(dump, "round trip")]
    ctx.note(f"heard at the host: peak {peak:.6f} (about {G_db(peak)} dBFS after the guest's 0.001 volume), live in {live} reads")
    ctx.note(f"the page heard the bursts in {len(hears)} s (loudest {max([h[1] for h in hears], default=-180)} dB at 1 kHz); round trip {rt}")
    ctx.note(f"take: {m}")
    ctx.note(f"getUserMedia calls: {dump.get('gum')} (the fake cable); worklet: {dump.get('stats')}")
    ctx.note(G.redact("page log: " + "; ".join(f"{r[0] / 1000:.1f}s {r[1]}={str(r[2])[:100]}" for r in dump["log"] if r[1] in ("conn", "msg", "said", "live")), ctx.link)[:3000])
    bad = [w for w, ok in (("joined", lines(dump, "live") and lines(dump, "live")[0][2]), ("heard at the host", peak > 1e-4),
                           ("hears the studio", len(hears) >= 8), ("the take in time", ok_time)) if not ok]
    if extra:
        ctx.note(G.redact(f"public: {extra}", ctx.link))
        if not extra["listed_public"]:
            bad.append("listed as public")
        if "used already" not in str((extra.get("second_browser") or {}).get("msg", "")):
            bad.append("second browser 'used already'")
        if not (extra.get("ended_in_s") is not None and extra.get("guest_gone") and extra.get("funnel_gone")):
            bad.append("Public links off ends it")
    ctx.check(not bad, "failed: " + ", ".join(bad))


def G_db(v):
    return round(D.db(v), 1) if v > 0 else -240


def _remove(ctx):
    """The WAVs this scenario made or got (the source, the guest's take), once their tracks are gone. Only files in the song's folder."""
    for f in ctx.files:
        with contextlib.suppress(OSError):
            if "LV Checks" in f.replace("\\", "/"):
                os.remove(f)
    ctx.files = []


# ---- the public guest on the S23 ----------------------------------------------------------------------------------------------------------
def public_on(ctx):
    D.act("audience", public={"on": True, "sure": True})
    ctx.wait("Public links on", lambda: D.state().get("guestweb", {}).get("public_on"), timeout=30, every=1)


def public_off(ctx):
    D.act("audience", public={"on": False})
    ctx.wait("Public links off", lambda: not D.state().get("guestweb", {}).get("public_on"), timeout=30, every=1)


def funnel_10000():
    import subprocess
    r = subprocess.run(["tailscale", "funnel", "status"], capture_output=True, text=True, timeout=20)
    return ":10000" in r.stdout


def funnel_gone(timeout=20):
    """Funnel :10000 closed within timeout s: Public links off closes it audience.CLOSE_AFTER (5) s after ending the guests (rt-l7fix)."""
    t = time.time()
    while time.time() - t < timeout:
        if not funnel_10000():
            return True
        time.sleep(1)
    return False


def code_on_8443(link):
    """The public code on the tailnet port (from the desktop, on the tailnet): -> the HTTP status (403 expected; nothing used up)."""
    host = link.split("/")[2].split(":")[0]
    url = "https://%s:8443/guest.html?g=%s" % (host, link.rsplit("g=", 1)[-1])
    try:
        with urllib.request.urlopen(urllib.request.Request(url), timeout=15) as r:
            return r.status
    except urllib.error.HTTPError as e:
        return e.code
    except Exception as e:  # noqa: BLE001
        return type(e).__name__


def second_browser(ctx, pw, link):
    """The same link in a fresh desktop Chrome that reaches the computer as the internet does (public DNS: Funnel's relay). -> what it says."""
    host = link.split("/")[2].split(":")[0]
    ip = G.public_ip(host)
    if not ip:
        raise Fail("public DNS has no address for the computer while Public links are on")
    b = pw.chromium.launch(executable_path=D.CHROME, headless=True, args=D.chrome_args() + [
        "--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream", "--host-resolver-rules=MAP %s %s" % (host, ip)])
    try:
        pg = b.new_context().new_page()
        pg.add_init_script(G.FAKE_JS)
        resp = pg.goto(link, wait_until="domcontentloaded", timeout=30000)
        if resp and resp.status == 403:  # (a redeemed code doesn't even show the page again: the server's own "used already" text)
            return {"page": 403, "msg": (pg.text_content("body") or "").strip()[:200], "via_public": True}
        ctx.wait("the page's 'press Join'", lambda: "press Join" in (pg.text_content("#conn") or ""), timeout=20, every=0.5)
        pg.click("#join")
        msg = ctx.wait("the page's answer to Join", lambda: pg.text_content("#msg"), timeout=20, every=0.5)
        return {"page": resp.status if resp else None, "msg": msg, "via_public": True}
    finally:
        b.close()


@scenario("l7 public guest", "rt-guestnet 1, 3-6", needs=("d",))
@_redacted
def public_guest(ctx):
    from playwright.sync_api import sync_playwright
    ctx.files, ctx.link = [], None
    ctx.cleanups.append(lambda: _remove(ctx))
    if not G.s23.connect():
        raise NoAnswer("the S23 isn't on adb")
    st = G.s23.state()
    why = G.s23.busy(st)
    if why:
        raise NoAnswer(f"the S23 is in use: {why}")
    wifi = G.s23.shell("settings get global wifi_on").strip()
    if wifi != "0":  # (James's OK: Wi-Fi off for the test, back on at the end)
        G.s23.shell("svc wifi disable")
        ctx.cleanups.append(lambda: G.s23.connect() and G.s23.shell("svc wifi enable"))
        ctx.note("the S23's Wi-Fi turned off for the test (back on at the end)")
    else:
        ctx.note("the S23's Wi-Fi was already off: on mobile data as found")
    audio_alive(ctx)
    times = source(ctx)
    # 1. Public links on, a public link
    was_on = bool(D.state().get("guestweb", {}).get("public_on"))
    public_on(ctx)
    ctx.cleanups.append(lambda: public_off(ctx) if D.state().get("guestweb", {}).get("public_on") else None)
    ctx.check(funnel_10000(), "Public links on, but Funnel has no :10000")
    gname = T(ctx, "S23")
    gid, ctx.link = D.make_guest(gname, minutes=30, gain=GAIN, public=True)
    ctx.cleanups.append(lambda: D.guest_row(gid) and D.kick_guest(gid))
    row = D.guest_row(gid) or {}
    res = {"link_on_10000": ":10000/" in ctx.link, "listed_public": bool(row.get("pub")), "was_on": was_on}
    res["code_on_8443"] = code_on_8443(ctx.link)
    ctx.note(f"made: {res}")
    # 3-4. the phone, off the tailnet
    plan = {"delay_s": 30, "loop_test": True, "play_wait_s": 200, "rec_after_s": 1, "hz": G.BURST_HZ, "loop_gain": 300}
    dump, back = None, None
    if G.ensure_devtools():  # (Chrome started for the test: the home screen back afterwards)
        ctx.cleanups.append(lambda: G.s23.connect() and G.home())
        ctx.note("the phone's Chrome had no DevTools socket: its main activity started (home screen back at the end)")
    ctx.note("Chrome's network with the screen off: " + G.allow_net(OFF_S + 900))
    with sync_playwright() as pw:
        look = G.open_guest(pw, ctx.link, plan)
        ctx.note(f"the phone's page before Join: {look}")
        t_off = G.off_tailnet(OFF_S) if OFF_S > 0 else time.time()  # (L7_OFF_S=0: a rehearsal with the phone on the tailnet)
        reattached = []

        def come_back():  # (outside the Playwright block: a fresh one)
            nonlocal dump, back
            if reattached:
                return
            reattached.append(1)
            back = G.wait_back(OFF_S + 600 - (time.time() - t_off))
            if back is None:
                ctx.note("the S23 didn't come back on adb in time: its tab and Tailscale need a look")
                return
            time.sleep(5)
            with sync_playwright() as pw2:
                dump = G.reattach(pw2)
        ctx.cleanups.append(come_back)
        ctx.note("the S23's Tailscale off; it reconnects by itself after %d s" % OFF_S if OFF_S > 0 else
                 "the S23's Tailscale left on: " + G.vpn_routes())
        ok_time, t_pub_off = False, None

        def step(name, fn):  # (a step that fails is recorded and the rest still runs: the phone's log is read back either way)
            try:
                return fn()
            except Exception as e:  # noqa: BLE001
                res.setdefault("errors", {})[name] = G.redact(f"{type(e).__name__}: {e}", ctx.link)[:300]
                return None
        if step("live", lambda: ctx.wait("the phone's guest live on the host's row", lambda: (D.guest_row(gid) or {}).get("live"), timeout=120, every=1)):
            res["live_after_s"] = round(time.time() - t_off)
            time.sleep(12)  # (its loopback test)
            hp = step("heard", lambda: heard_while_playing(ctx, gid, PLAY_S))
            if hp:
                res["heard_peak"], res["live_reads"] = round(hp[0], 6), hp[1]
            it = step("take", lambda: in_time(ctx, gname, times, wait_s=150))
            if it:
                ok_time, res["take"] = it
            res["row_public_live"] = bool((D.guest_row(gid) or {}).get("pub"))
        # 5. the same link, another browser
        res["second_browser"] = step("second browser", lambda: second_browser(ctx, pw, ctx.link))
        # 6. Public links off ends it
        t_pub_off = time.time()
        step("public off", lambda: public_off(ctx))
        res["public_off_s"] = round(time.time() - t_pub_off, 2)
        res["guest_gone"] = D.guest_row(gid) is None
        res["funnel_gone"] = funnel_gone()
        time.sleep(5)  # (the page's own end, before it's read)
    left = OFF_S - (time.time() - t_off)
    ctx.note(f"waiting {max(0, round(left))} s for the phone to come back")
    time.sleep(max(0, left))
    come_back()
    ctx.note(f"the phone back on adb {back} s after its reconnect was due; VPN up: {G.vpn_up() if back is not None else '?'}")
    ok, why = judge(res, dump, ok_time, t_off, t_pub_off)
    ctx.note(G.redact(f"result: {res}", ctx.link))
    if dump:
        ctx.note(G.redact("page log: " + "; ".join(f"{r[0] / 1000:.1f}s {r[1]}={str(r[2])[:120]}" for r in dump["log"] if r[1] not in ("pos",)), ctx.link)[:5000])
        ctx.note(f"page worklet stats: {dump.get('stats')}; 1 kHz seconds >= -75 dB: {len(hear_from(dump))}")
    ctx.check(ok, "failed: " + why)


def judge(res, dump, ok_time, t_off, t_pub_off):
    bad = []
    if not (res["link_on_10000"] and res["listed_public"]):
        bad.append("1 the link/listing")
    if res["code_on_8443"] != 403:
        bad.append(f"7 public code on :8443 answered {res['code_on_8443']}")
    if not res.get("heard_peak", 0) > 1e-4:
        bad.append("3 heard at the host")
    if not ok_time:
        bad.append("4 take in time")
    sb = res.get("second_browser") or {}
    if "used already" not in str(sb.get("msg", "")):
        bad.append("5 second browser")
    if not (res.get("guest_gone") and res.get("funnel_gone")):
        bad.append("6 off: guest/Funnel still there")
    if not dump:
        bad.append("the phone's page log (not read back)")
    else:
        if not (lines(dump, "live") and lines(dump, "live")[0][2]):
            bad.append("3 the phone joined")
        if len(hear_from(dump)) < 8:
            bad.append("3 the phone heard the studio")
        if not any("session has ended" in str(r[2]) for r in lines(dump, "msg")):
            bad.append("6 the phone's page said ended")
    return not bad, ", ".join(bad)
