"""rt-play2: How we play in the web view (docs/rt/rt-play2.md, lib/webpages.lua play_action, lib/webcall.lua la_press, lib/webui/play.js) on
each computer's own page (headless Chrome, fake media devices only: sets/_web.py), on the LK Checks song.

Safety, binding: live audio stays Deafened with Mute me on, on every computer, for the whole set. ensure_song sets both before anything; each
scenario checks both before, after every press and at the end (a check that fails says so loudly and puts them back on). Hold to talk and
talkback are never pressed here (a held talk opens the mic even while muted); the offline and browser tests cover them.

  rt1  Real time on and off from each computer's page (In time, the studio's own live audio): REAPER reads it on, every other computer sees
       it in that computer's status (live "ts"), then off, and the others see it go. Skipped without the studio's own live audio (the switch
       would start SonoBus, whose set-up asks in a box).
  rt2  Leave and join live audio from each computer's page while muted and deafened: "live audio left" set, the engine stopped there, the
       others see la "left" in its status, the top bar offers Join; Join clears it, the engine runs again where it ran before. Mute me and
       Deafen on throughout.
  rt3  Desktop only: a page on another device (Tailscale address + phone-link token, as a phone gets it) presses Real time and Leave; both are
       refused in the log and nothing changes.
"""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lk import setup, SONG
from sets._lv import peer_ips
from sets._web import page, CHROME_ARGS

PRE = """
local band = LV.lib()
local b = band.binding(P)
local cfg = band.for_tab(band.settings(), b)
"""


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def quiet(ctx):
    """Mute me and Deafen on every computer of the run: True when both already were everywhere; put back on (and said) where not."""
    good = True
    for w in ctx.on:
        r = lv(ctx, w, """
local m, d = reaper.GetExtState("BandSync", "live audio mute") == "1", reaper.GetExtState("BandSync", "live audio deaf") == "1"
if not (m and d) then
  reaper.SetExtState("BandSync", "live audio deaf", "1", true); reaper.SetExtState("BandSync", "live audio mute", "1", true)
  pcall(require("liveaudio").apply)
end
return LV.out({ m = m, d = d })""")
        if not (r["m"] and r["d"]):
            good = False
            ctx.note(f"{NAMES[w]}: Mute me {r['m']}, Deafen {r['d']}: both put back on")
    return good


def must_be_quiet(ctx, when):
    ctx.check(quiet(ctx), f"Mute me / Deafen weren't both on everywhere {when} (put back on)")


def user_of(ctx, w):
    return lv(ctx, w, "return LV.out(cfg.user)")


def seen_by(ctx, viewer, user, field):
    """What `viewer` reads in `user`'s status for this room (presence.peers): the field's value, or None."""
    r = lv(ctx, viewer, f"""
for _, st in ipairs(require("presence").peers(cfg, b.song, b.room)) do if st.user == {lua_str(user)} then return LV.out(st[ {lua_str(field)} ] or false) end end
return LV.out(false)""")
    return r or None


def others(ctx, w):
    return [o for o in ctx.on if o != w]


@scenario("rt1 Real time on and off from each computer's page", "rt-play2 1", needs=())
def realtime(ctx):
    must_be_quiet(ctx, "at the start")
    for w in ctx.on:
        r = lv(ctx, w, """
return LV.out({ builtin = require("live").builtin_audio(cfg.root), on = require("streams").in_time_on(P) or require("live").realtime_on(P) or require("livex").their_on(P),
  kind = select(2, reaper.GetProjExtState(P, "BandSync", "rt kind")), listen = reaper.GetExtState("BandSync", "stream listen"),
  ts = require("services").tailscale_up() })""")
        if not r["builtin"]:
            raise Skip(f"{NAMES[w]}: the studio's own live audio is off: the switch would start SonoBus, whose set-up asks in a box")
        if not r["ts"]:
            raise Skip(f"{NAMES[w]}: no Tailscale here: In time can't carry")
        if r["on"]:
            raise Skip(f"{NAMES[w]}: Real time mode is already on there")
        # (In time picked as this song's way, so the switch doesn't go to Their time; the way and the listen setting put back after)
        ctx.cleanups.append(lambda w=w, r=r: lv(ctx, w, f"""
if require("streams").in_time_on(P) then require("streams").set_in_time(P, false) end
reaper.SetProjExtState(P, "BandSync", "rt kind", {lua_str(r['kind'])})
reaper.SetExtState("BandSync", "stream listen", {lua_str(r['listen'])}, true)
return LV.out(true)"""))
        lv(ctx, w, 'reaper.SetProjExtState(P, "BandSync", "rt kind", "intime") return LV.out(true)')
        me = user_of(ctx, w)
        with page(ctx, w, "session/play") as p:
            p.wait("How we play's switch", "() => { const t = ssTabs.topics.play; return !!(t && t.rtm && t.rtm.kinds); }", timeout=30)
            ctx.check(not p.ev("() => document.querySelector('.prt input').checked"), f"{NAMES[w]}'s page: the switch read on before it was")
            p.pg.click(".prt input")
            ctx.wait(f"In time on, on {NAMES[w]}", lambda: lv(ctx, w, "return LV.out(require('streams').in_time_on(P))"), timeout=20, every=1)
            p.wait("the switch to read on, In time picked", "() => { const t = ssTabs.topics.play.rtm; return t.on && t.kind === 'intime' && document.querySelector('.prt input').checked; }", timeout=20)
            must_be_quiet(ctx, f"after Real time on from {NAMES[w]}'s page")
            for o in others(ctx, w):
                ctx.wait(f"{NAMES[o]} to see {me} in real time (In time)", lambda o=o: seen_by(ctx, o, me, "live") == "ts", timeout=90, every=3)
            p.pg.click(".prt input")
            ctx.wait(f"Real time off, on {NAMES[w]}", lambda: not lv(ctx, w, "return LV.out(require('streams').in_time_on(P))"), timeout=20, every=1)
            p.wait("the switch to read off", "() => !ssTabs.topics.play.rtm.on && !document.querySelector('.prt input').checked", timeout=20)
            for o in others(ctx, w):
                ctx.wait(f"{NAMES[o]} to see {me} out of real time", lambda o=o: not seen_by(ctx, o, me, "live"), timeout=90, every=3)
            p.no_errors()
        must_be_quiet(ctx, f"after {NAMES[w]}'s turn")


@scenario("rt2 leave and join live audio from each computer's page, muted and deafened", "rt-play2 2", needs=())
def join_leave(ctx):
    must_be_quiet(ctx, "at the start")
    for w in ctx.on:
        st = lv(ctx, w, """
local la = require("liveaudio")
return LV.out({ on = la.enabled(cfg.root), avail = la.available(), running = la.status().running == true, left = reaper.GetExtState("BandSync", "live audio left") })""")
        if not (st["on"] and st["avail"]):
            raise Skip(f"{NAMES[w]}: live audio isn't on for the studio, or this extension hasn't it")
        ctx.cleanups.append(lambda w=w: lv(ctx, w, 'reaper.DeleteExtState("BandSync", "live audio left", false) return LV.out(true)'))
        if st["left"] == "1":
            ctx.note(f"{NAMES[w]}: had left live audio already: joined first")
            lv(ctx, w, "require('liveaudio').set_joined(true) return LV.out(true)")
        me = user_of(ctx, w)
        with page(ctx, w, "session/play") as p:
            p.wait("live audio on the Play page", "() => { const t = ssTabs.topics.play; return !!(t && t.la); }", timeout=30)
            ctx.check(p.ev("() => !!ssTabs.topics.play.la.mute && !!ssTabs.topics.play.la.deaf"), f"{NAMES[w]}'s page doesn't read Mute me and Deafen on")
            ctx.check(p.ev("() => document.querySelector('.pjoin').textContent") == "Leave live audio", f"{NAMES[w]}'s page: no Leave live audio")
            p.pg.click(".pjoin")
            ctx.wait(f"{NAMES[w]} to leave live audio", lambda: lv(ctx, w, 'return LV.out(reaper.GetExtState("BandSync", "live audio left") == "1")'), timeout=15, every=1)
            ctx.wait(f"the engine stopped on {NAMES[w]}", lambda: not lv(ctx, w, "return LV.out(require('liveaudio').status().running == true)"), timeout=20, every=1)
            must_be_quiet(ctx, f"after Leave on {NAMES[w]}'s page")
            p.wait("Join on the page and in the top bar", "() => document.querySelector('.pjoin').textContent === 'Join live audio' && "
                   "[...document.querySelectorAll('button')].some((b) => b.textContent === 'Join live audio' && !b.closest('.phow') && b.getClientRects().length)", timeout=20)
            for o in others(ctx, w):
                ctx.wait(f"{NAMES[o]} to see {me} has left live audio", lambda o=o: seen_by(ctx, o, me, "la") == "left", timeout=90, every=3)
            p.pg.click(".pjoin")
            ctx.wait(f"{NAMES[w]} to join again", lambda: lv(ctx, w, 'return LV.out(reaper.GetExtState("BandSync", "live audio left") == "")'), timeout=15, every=1)
            if st["running"]:
                ctx.wait(f"the engine running again on {NAMES[w]}", lambda: lv(ctx, w, "return LV.out(require('liveaudio').status().running == true)"), timeout=40, every=1)
            else:
                ctx.note(f"{NAMES[w]}: live audio wasn't running before the check, so its restart isn't checked")
            must_be_quiet(ctx, f"after Join on {NAMES[w]}'s page")
            for o in others(ctx, w):
                ctx.wait(f"{NAMES[o]} to see {me} back (deafened)", lambda o=o: seen_by(ctx, o, me, "la") not in ("left",), timeout=90, every=3)
            p.no_errors()
    must_be_quiet(ctx, "at the end")


def _remote_url(ctx):
    tok = ctx.do("d", "local ok, s = pcall(reaper.StudioSync_WebUIStatus); return LV.out(ok and type(s) == 'string' and s:match('\"token\":\"(%x+)\"') or '')")
    if not tok:
        raise Skip("the web UI's phone-link token isn't readable here")
    return f"http://{peer_ips()[0]}:47281/?t={tok}"


@scenario("rt3 a page on another device: Real time and Leave refused", "rt-play2 3", needs=("d",))
def remote_page(ctx):
    from playwright.sync_api import sync_playwright
    w = "d"
    must_be_quiet(ctx, "at the start")
    before = lv(ctx, w, 'return LV.out({ on = require("streams").in_time_on(P), left = reaper.GetExtState("BandSync", "live audio left") })')
    url = _remote_url(ctx)
    marks = ctx.log_marks([w])
    with sync_playwright() as pw:
        b = pw.chromium.launch(headless=True, args=CHROME_ARGS, channel="chrome")
        try:
            pg = b.new_context(permissions=[]).new_page()
            pg.goto(url + "#session/play", wait_until="domcontentloaded", timeout=30000)
            pg.wait_for_function("() => window.ssTabs && ssTabs.topics.play && ssTabs.topics.play.rtm", timeout=30000)
            ctx.check(pg.evaluate("() => ssEnv.where") == "remote", "the tailnet page doesn't read as remote")
            ctx.check(pg.evaluate("() => document.querySelector('.prt input').disabled"), "the switch is pressable on a remote page")
            pg.evaluate("() => ssTabs.act('play', { rt: true })")
            ctx.wait("Real time refused", lambda: ctx.log_since(w, marks, "How we play press was refused"), timeout=15, every=1)
            pg.evaluate("() => ssTabs.act('rtc', { t: 'la', k: 'join', on: false })")
            time.sleep(3)
        finally:
            b.close()
    after = lv(ctx, w, 'return LV.out({ on = require("streams").in_time_on(P), left = reaper.GetExtState("BandSync", "live audio left") })')
    ctx.check(after == before, f"the remote page changed something: before {before}, after {after}")
    must_be_quiet(ctx, "at the end")
    ctx.note("the remote page was headless Chrome on the desktop at its Tailscale address with the phone-link token, as a phone gets it")
