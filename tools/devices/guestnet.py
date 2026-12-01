"""Public guest links on the S23, off the tailnet (rt-l7, docs/rt/rt-l7.md; docs/rt/rt-guestnet.md "REAPER and phone checks"). GPL-3.0-or-later.

The phone side of tools/live/sets/l7.py, on top of s23.py (adb on its own server, Chrome over CDP, new tabs only):
  * off_tailnet(secs): the phone's Tailscale disconnected (its own IPNReceiver broadcast) with the reconnect ALREADY scheduled on the phone
    (a nohup'd `sleep; am broadcast CONNECT_VPN`, twice for safety), so it comes back by itself even though adb goes with it.
  * open_guest(pw, link, plan): the link in a new background tab of the phone's Chrome with guestfake.js injected first (a fake "cable" as
    the microphone, nothing to the speaker), a user's activation given as DevTools gives it (no tap), and the page's driver started. The
    code isn't used by opening (public links redeem on Join). The tab stays for reattach().
  * reattach(pw): after the phone is back, the guest tab found again (by its path), its log read, its localStorage keys cleared, the tab
    closed.
  * public_ip(host): the Funnel address the internet sees for host (public DNS, 1.1.1.1), for a desktop Chrome that must not use the tailnet.
  * Sound: src_wav() writes the source track's bursts; take_offset() finds them in the guest's take as REAPER placed it.
Never a microphone or camera (guestfake.js refuses video and answers audio with the page's own output); never a tap outside the page; the
link (its code and the computer's name) is never printed.
"""
import contextlib
import json
import os
import re
import subprocess
import sys
import time

import numpy as np
from scipy import signal
from scipy.io import wavfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import s23  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
FAKE_JS = open(os.path.join(HERE, "guestfake.js"), encoding="utf-8").read()
TS = "com.tailscale.ipn"


def redact(s, link):
    """Text with the link, its code and its host taken out."""
    s = str(s)
    if link:
        host = link.split("/")[2].split(":")[0]
        code = link.rsplit("g=", 1)[-1]
        s = s.replace(link, "<public link>").replace(code, "<code>").replace(host, "<host>")
    return s


# ---- the phone's Tailscale ------------------------------------------------------------------------------------------------------------------
def ts_broadcast(action):
    return s23.shell("am broadcast -a %s.%s -n %s/.IPNReceiver" % (TS, action, TS))


def vpn_up():
    """Is the phone's Tailscale VPN up (as Android sees it)?"""
    out = s23.shell("dumpsys connectivity | grep -c 'VPN:com.tailscale.ipn' ; true")
    try:
        return int(out.strip().splitlines()[0]) > 0
    except (ValueError, IndexError):
        return None


def vpn_routes():
    """Where the phone's Tailscale VPN sends traffic: 'tailnet only' when its routes are tailnet addresses (100.64/10, fd7a:115c:a1e0::/48)
    and no default route, so anything else (Funnel's relay) goes over the phone's own network. -> words."""
    out = s23.shell("dumpsys connectivity | grep -m1 'VPN:com.tailscale.ipn'")
    m = re.search(r"Routes: \[([^\]]*)\]", out)
    if not m:
        return "no Tailscale VPN up"
    routes = [r.split(" ->")[0].strip() for r in m.group(1).split(",") if r.strip()]
    other = [r for r in routes if not (r.startswith("100.") or r.startswith("fd7a:115c:a1e0"))]
    return "its VPN routes tailnet addresses only (%d routes, no default route): the public link goes to Funnel over the phone's own network" % len(routes)         if not other else "its VPN also routes %s: the path may be Tailscale's" % ",".join(other)


def off_tailnet(secs):
    """The phone's Tailscale off now and back on by itself after `secs` (scheduled on the phone first; a second try 60 s later). adb (over
    the tailnet) drops with it. -> the phone's clock when it went off."""
    back = "am broadcast -a %s.CONNECT_VPN -n %s/.IPNReceiver" % (TS, TS)
    s23.shell("nohup sh -c 'sleep %d; %s; sleep 60; %s' >/dev/null 2>&1 &" % (int(secs), back, back), timeout=15)
    time.sleep(1)
    with contextlib.suppress(Exception):
        ts_broadcast("DISCONNECT_VPN")
    return time.time()


def wait_back(secs=600):
    """The phone on adb again (it reconnects by itself). -> seconds waited, or None."""
    t0 = time.time()
    while time.time() - t0 < secs:
        with contextlib.suppress(Exception):
            if s23.connect():
                return round(time.time() - t0)
        time.sleep(10)
    return None


def ensure_devtools():
    """Chrome's DevTools socket exists only once its browser has started an activity (seen 11-30: Chrome's process restarted in the
    background, no socket). Then Chrome's own main activity is started (no URL; behind the lock screen when locked) and waited for.
    -> True when this started it (home() afterwards), False when it was there already. Raises when it doesn't come."""
    if s23.state()["devtools"]:
        return False
    s23.shell("am start -n com.android.chrome/com.google.android.apps.chrome.Main")
    t0 = time.time()
    while not s23.state()["devtools"]:
        if time.time() - t0 > 40:
            raise TimeoutError("the phone's Chrome opened no DevTools socket")
        time.sleep(2)
    return True


def home():
    """The phone's home screen back in front (after ensure_devtools started Chrome): Android's own HOME intent, no key or tap."""
    s23.shell("am start -a android.intent.action.MAIN -c android.intent.category.HOME")


def allow_net(secs):
    """With the screen off the phone dozes and Android blocks a background Chrome's network (blocked=DOZE|APP_BACKGROUND, seen 11-30:
    every page answered ERR_NAME_NOT_RESOLVED). Chrome is put on Android's TEMPORARY power allowlist for `secs` (`cmd deviceidle
    tempwhitelist`, as a push message does; it ends by itself, nothing is kept). -> Chrome's blocked_state line."""
    s23.shell("cmd deviceidle tempwhitelist -d %d com.android.chrome" % int(secs * 1000))
    uid = s23.shell("pm list packages -U com.android.chrome").strip().rsplit("uid:", 1)[-1]
    return (re.search(r"blocked_state=\{[^}]*\}", s23.shell("dumpsys netpolicy | grep -E 'UID=%s[^0-9]'" % uid)) or [""])[0]


# ---- the guest tab ---------------------------------------------------------------------------------------------------------------------------
def open_guest(pw, link, plan):
    """The link in a new tab with guestfake.js and the driver armed with `plan`. Chrome is NOT brought to the front (the phone may be locked,
    and James's screen stays as it is): the page runs as a background tab. The page gets a user's activation the way DevTools gives it
    (Runtime.evaluate with userGesture), so its own Join can start the AudioContext later with nobody attached; no tap, no key.
    -> the page's first look."""
    url = s23.forward()
    b = pw.chromium.connect_over_cdp(url, timeout=30000)
    pg = None
    try:
        ctx = b.contexts[0]
        pg = ctx.new_page()
        pg.add_init_script(FAKE_JS)
        pg.goto(link, wait_until="domcontentloaded", timeout=45000)
        deadline = time.time() + 20
        while time.time() < deadline and "press Join" not in (pg.text_content("#conn") or "") and "ready" not in (pg.text_content("#conn") or ""):
            time.sleep(0.5)
        look = {"conn": pg.text_content("#conn"), "address_has_code": "g=" in pg.url, "fake": pg.evaluate("!!window.__l7"),
                "cookie_visible": "ss_pguest" in pg.evaluate("document.cookie"), "hidden": pg.evaluate("document.hidden")}
        cdp = ctx.new_cdp_session(pg)
        r = cdp.send("Runtime.evaluate", {"expression": "window.__l7.run(%s); navigator.userActivation ? navigator.userActivation.hasBeenActive : null"
                                          % json.dumps(plan), "userGesture": True, "returnByValue": True})
        look["activated"] = (r.get("result") or {}).get("value")
        cdp.detach()
    except Exception:
        if pg:  # (a tab that never got going is closed here: nothing of ours left on the phone)
            with contextlib.suppress(Exception):
                pg.close()
        raise
    finally:
        with contextlib.suppress(Exception):
            b.close()
        with contextlib.suppress(Exception):
            s23.unforward()
    return look


def reattach(pw):
    """The guest tab again after the phone is back: -> its dump (None when it's gone). The tab is closed, the page's own localStorage keys
    removed."""
    url = s23.forward()
    dump = None
    b = pw.chromium.connect_over_cdp(url, timeout=30000)
    try:
        for p in b.contexts[0].pages:
            if p.url.split("?")[0].endswith("/guest.html") and ":10000/" in p.url:
                with contextlib.suppress(Exception):
                    dump = p.evaluate("window.__l7 ? window.__l7.dump() : null")
                with contextlib.suppress(Exception):
                    p.evaluate("Object.keys(localStorage).filter((k) => k.startsWith('ss-guest')).forEach((k) => localStorage.removeItem(k))")
                with contextlib.suppress(Exception):
                    p.close()
    finally:
        with contextlib.suppress(Exception):
            b.close()
        with contextlib.suppress(Exception):
            s23.unforward()
    return dump


def guest_tabs(pw):
    """How many guest tabs (ours) the phone's Chrome has open (no URLs read beyond the path test)."""
    url = s23.forward()
    try:
        b = pw.chromium.connect_over_cdp(url, timeout=30000)
        n = sum(1 for p in b.contexts[0].pages if p.url.split("?")[0].endswith("/guest.html"))
        b.close()
        return n
    finally:
        s23.unforward()


# ---- the desktop's view from the internet ---------------------------------------------------------------------------------------------------
def public_ip(host):
    """host as public DNS answers it (Funnel's relay while Funnel is on). -> an IPv4 address or None."""
    r = subprocess.run(["nslookup", host, "1.1.1.1"], capture_output=True, text=True, timeout=20)
    ans = r.stdout.split("Name:", 1)[-1] if "Name:" in r.stdout else ""  # (the answer, after the server's own lines)
    ips = [i for i in re.findall(r"\b(\d+\.\d+\.\d+\.\d+)\b", ans) if not i.startswith("100.")]
    return ips[0] if ips else None


# ---- sound -------------------------------------------------------------------------------------------------------------------------------------
BURST_HZ = 1000.0
GAPS = [0.7, 1.1, 0.9, 1.3, 0.8, 1.2, 1.0, 0.75, 1.15, 0.95, 1.25, 0.85, 1.05, 0.7, 1.3, 0.9, 1.1, 0.8, 1.2, 1.0]  # (uneven: no whole-period aliasing)


def burst_times(start=0.5):
    t, out = start, []
    for g in GAPS:
        out.append(round(t, 4))
        t += g
    return out


def src_wav(path, sr=44100, dbfs=-30.0, burst_s=0.06):
    """The source track's audio: 1 kHz bursts (2 ms ramps) at burst_times(), dbfs peak, 16-bit mono. -> the burst times (s into the file)."""
    times = burst_times()
    n = int((times[-1] + 2.0) * sr)
    x = np.zeros(n)
    k = int(burst_s * sr)
    ramp = int(0.002 * sr)
    env = np.ones(k)
    env[:ramp] = np.linspace(0, 1, ramp)
    env[-ramp:] = np.linspace(1, 0, ramp)
    tt = np.arange(k) / sr
    amp = 10 ** (dbfs / 20)
    for t in times:
        i = int(round(t * sr))
        x[i:i + k] += amp * env * np.sin(2 * np.pi * BURST_HZ * tt)
    wavfile.write(path, sr, np.clip(x * 32767, -32768, 32767).astype(np.int16))
    return times


def _env(x, sr):
    b, a = signal.butter(4, [BURST_HZ * 0.8, BURST_HZ * 1.2], btype="band", fs=sr)
    e = np.abs(signal.hilbert(signal.filtfilt(b, a, x)))
    return e


def onsets(x, sr, rel=0.3):
    """Burst onsets in x (s): the first sample past rel x the loudest burst's envelope, each at least 0.4 s after the one before."""
    e = _env(x, sr)
    if not len(e) or e.max() <= 0:
        return []
    th = rel * np.percentile(e, 99.9)
    out, i, gap = [], 0, int(0.4 * sr)
    above = np.where(e > th)[0]
    for j in above:
        if not out or j - i > gap:
            out.append(j / sr)
            i = j
        else:
            i = j
    return out


def take_offset(wav, item_pos, startoffs, playrate, src_times_proj):
    """The guest's take as REAPER placed it against the source's bursts (project seconds). -> {n, offsets_ms (take - source, each burst
    matched to the nearest within 0.3 s), median_ms, spread_ms, level_db}."""
    sr, x = wavfile.read(wav)
    x = x.astype(np.float64)
    if x.dtype.kind in "iu" or np.max(np.abs(x)) > 4:
        x /= 32768.0
    if x.ndim > 1:
        x = x.mean(axis=1)
    got = [item_pos + (t - startoffs) / (playrate or 1.0) for t in onsets(x, sr)]
    offs = []
    for g in got:
        s = min(src_times_proj, key=lambda v: abs(v - g))
        if abs(s - g) < 0.3:
            offs.append(float(g - s) * 1000)
    lvl = 20 * np.log10(max(float(np.max(np.abs(x))), 1e-9)) if len(x) else -180
    if not offs:
        return {"n": 0, "found": len(got), "level_db": round(float(lvl), 1)}
    return {"n": len(offs), "found": len(got), "offsets_ms": [round(v, 1) for v in offs], "median_ms": round(float(np.median(offs)), 1),
            "spread_ms": round(float(np.max(offs) - np.min(offs)), 1), "level_db": round(float(lvl), 1)}


def _selftest():
    """Offline: a take made from the source, shifted 37 ms and placed with startoffs, reads back +37 ms."""
    import tempfile
    d = tempfile.mkdtemp(prefix="rt-l7-")
    src = os.path.join(d, "src.wav")
    times = src_wav(src, sr=48000)
    sr, x = wavfile.read(src)
    sh = int(0.037 * sr)
    y = np.concatenate([np.zeros(sh, dtype=x.dtype), x])[: len(x)]
    take = os.path.join(d, "take.wav")
    wavfile.write(take, sr, (y.astype(np.float32) / 32768.0) * 300)
    r = take_offset(take, 10.0, 2.0, 1.0, [10.0 - 2.0 + t for t in times])
    assert r["n"] >= len(times) - 3 and abs(r["median_ms"] - 37) < 2 and r["spread_ms"] < 3, r
    assert redact("https://a-b.ts.net:10000/guest.html?g=abc123 x", "https://a-b.ts.net:10000/guest.html?g=abc123") == "<public link> x"
    for f in (src, take):
        os.remove(f)
    os.rmdir(d)
    print("guestnet selftest ok", json.dumps(r)[:200])


if __name__ == "__main__":
    if sys.argv[1:] == ["selftest"]:
        _selftest()
    elif sys.argv[1:] == ["vpn"]:
        s23.connect()
        print(json.dumps({"vpn_up": vpn_up()}))
