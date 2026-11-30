"""L4 Borrow a plug-in for real (docs/rt/remaining-2026-11-29.md L4; docs/rt/rt-borrow.md "Check in REAPER" 1-7, 9), on "LV Checks".

The desktop tries and borrows; the laptop owns the plug-in. The plug-in is one only the laptop has installed (its published list, not the
desktop's: PLUGIN below, James's own small effect), on test tracks this set makes and deletes. Driven through each computer's own web page
(the desktop's Try tab, the laptop's toast topic) as a person's clicks send it; the Hop and REAPER's chains read back through the dev hook.
Nothing is played or heard: the "hear it" half is tools/ears' (remaining L4), and the laptop's audio device is closed anyway.

  b1  the ask: the laptop's pages get it (tryask, the toast) and its panel's bar (ExtState "try asks"); Deny ends the desktop's try ("said
      no"); asked again, Allow loads it: its knobs reach the desktop's Try tab (rt-borrow 1).
  b2  Add to track: pressed while playing, nothing changes until Stop; stopped, the plug-in is in the desktop's chain in front of the Hop,
      offline, named as on the laptop; the laptop's own copy of the track gets it, loaded; the log says it's on the track for real (rt-borrow 2).
  b3  a knob turned on the Try tab reaches the laptop's copy of the song's plug-in once stopped (the freeze) (rt-borrow 3; the print half:
      couldn't automate with the laptop's audio device closed, noted).
  b4  deleting the StudioSync Hop is Stop: the desktop removes its Hop by hand: the record goes, the laptop's hidden track goes, the track's
      band_local_fx no longer names it, the log says so; the owner deleting a try's hidden track ends the desktop's try (rt-borrow 6).
  b5  the band replacing the chain re-adds the Hop: the laptop adds ReaEQ to the borrowed track; once it reaches the desktop the Hop is
      back in place and the hop not stopped (rt-borrow 7); ReaEQ has an id of its own, not the Hop's old one, and the borrowed plug-in
      keeps its id (rt-fxid).
  b6  a >48 KB state refused; fallback to the print; installed since: couldn't automate here (said why) (rt-borrow 4, 5, 9).
"""
import json, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import SONG, T, names, add, USER, sleep
from sets._ld import setup, lv, until, rmark, rsince, no_song
from sets._web import pages, page

PLUGIN = "vowelmorph (portableworkstation)"  # (on the laptop only: its published list has it, the desktop's REAPER doesn't)
OWNER = "l"


def have(ctx):
    r = ctx.do("d", f"""local band = LV.lib(); local plugins = require("plugins"); local cfg = band.settings()
local here = false
for _, p in ipairs(plugins.installed()) do if plugins.key(p.name) == {lua_str(PLUGIN)} then here = true end end
local theirs = false
for _, l in ipairs(plugins.lists(cfg)) do if l.user == {lua_str(USER[OWNER])} then for _, n in ipairs(l.names) do if n == {lua_str(PLUGIN)} then theirs = true end end end end
return LV.out({{ here = here, theirs = theirs, hop = require("hops").available() }})""")
    if r["here"]:
        raise Skip(f"{PLUGIN} is installed on the desktop now: nothing to borrow")
    if not r["theirs"] or not r["hop"]:
        raise Skip(f"the laptop's list hasn't {PLUGIN}, or the desktop has no live hops: {r}")


def select_track(ctx, short):
    ctx.do("d", f"local t = LV.track(P, {lua_str(T(ctx, short))}); reaper.SetOnlyTrackSelected(t); return LV.out(true)")


def model(D):
    return D.topic("tryfx") or {}


def tries(D):
    return model(D).get("tries") or []


def hop_records(ctx):
    """The desktop's hop records for the song (hops.records: ProjExtState "StudioSync hops" / "list", hop key -> record)."""
    return ctx.do("d", """local band = LV.lib(); local o = {}
local _, v = reaper.GetProjExtState(P, "StudioSync hops", "list")
for k, r in pairs(band.json_decode(v) or {}) do if type(r) == "table" then o[#o + 1] = { key = k, id = r.id, try = r.try, borrowed = r.borrowed, hop = r.hop, fx = r.fx or r.key, token = r.token } end end
return LV.out(o)""")


def chain(ctx, w, short):
    """[{name, offline, enabled}] of the track's FX on w, and its band_local_fx; False while the track isn't found there (a poll reads it as
    not yet: b5 on 0.67.0 met one while the band's chain change landed on the desktop)."""
    return ctx.do(w, f"""local band = LV.lib(); local t = LV.track(P, {lua_str(T(ctx, short))}); if not t then return LV.out(false) end
local o = {{}}
-- (offline: it doesn't load here, as StudioSync tells (prints.fx_here): a VST that isn't installed doesn't read as offline to REAPER)
local prints = require("prints")
for i = 0, reaper.TrackFX_GetCount(t) - 1 do local _, n = reaper.TrackFX_GetFXName(t, i, ""); o[#o + 1] = {{ name = n, offline = not prints.fx_here(t, i), on = reaper.TrackFX_GetEnabled(t, i), guid = reaper.TrackFX_GetFXGUID(t, i) }} end
return LV.out({{ fx = o, tag = band.track_ext(t, "band_local_fx") }})""")


def hidden(ctx, w):
    """The hidden hop tracks w hosts: [{name, fx}]."""
    return ctx.raw(w, """local band = LV.lib(); local o = {}
for i = 0, 99 do local p = reaper.EnumProjects(i); if not p then break end
  for k = 0, reaper.CountTracks(p) - 1 do local t = reaper.GetTrack(p, k)
    local _, v = reaper.GetSetMediaTrackInfo_String(t, "P_EXT:band_local", "", false)
    if v == "hop" then local fx = {}; for j = 0, reaper.TrackFX_GetCount(t) - 1 do fx[#fx + 1] = select(2, reaper.TrackFX_GetFXName(t, j, "")) end
      o[#o + 1] = { name = select(2, reaper.GetTrackName(t)), guid = reaper.GetTrackGUID(t), fx = fx } end end end
return LV.out(o)""") or []


def asks_on_owner(ctx):
    r = ctx.raw(OWNER, "local s = reaper.GetExtState('BandSync', 'try asks'); return LV.out(s)")
    return json.loads(r) if r else []


def stop_all(ctx, D):
    """Every try and borrowed hop of the desktop's stopped from its Try tab (Stop / Stop the hop), as a clean-up."""
    for t in tries(D):
        try:
            D.act("tryfx", {"stop": t["id"]})
        except Exception as e:
            ctx.note(f"stop {t.get('id')}: {e}")


def start_try(ctx, D, short):
    select_track(ctx, short)
    D.act("tryfx", {"want": True})
    D.act("tryfx", {"try": {"user": USER[OWNER], "key": PLUGIN}})
    return D.wait("the try on the desktop's Try tab", "(k) => ((ssTabs.topics.tryfx || {}).tries || []).find((t) => t.fx === k || (t.fx || '').toLowerCase() === k) || null", PLUGIN, timeout=30)


def owner_ask(ctx, O):
    a = O.wait("the ask on the laptop's page (the toast's topic)", "(k) => ((ssTabs.topics.tryask || {}).asks || []).find((a) => a.key === k) || null", PLUGIN, timeout=60)
    return a


LOADED = "(k) => { const t = ((ssTabs.topics.tryfx || {}).tries || []).find((t) => t.fx === k); return t && t.params && t.params.length ? t : null; }"
ASKED = "(k) => ((ssTabs.topics.tryask || {}).asks || []).find((a) => a.key === k) || null"


def end_uses(ctx, O):
    """The owner's Stop on every try of theirs (hoptry.end_use: the session's yes goes with it, so the next try asks again)."""
    O.act("tryfx", {"want": True})
    sleep(2)
    for u in (O.topic("tryfx") or {}).get("uses") or []:
        O.act("tryfx", {"end_use": u["token"]})
        ctx.note(f"the laptop stopped {u.get('user')} trying {u.get('key')} (its yes for the session goes)")


def fresh_allow(ctx, D, O):
    """No yes left over on the laptop from an earlier check in this Live sync session: a try that loads without asking is stopped by the
    owner (which takes the yes away), so the next try asks."""
    start_try(ctx, D, "Try")
    end = time.time() + 30
    while time.time() < end:
        if O.ev(ASKED, PLUGIN):
            return
        if D.ev(LOADED, PLUGIN):
            ctx.note("the laptop still had a yes for this plug-in from an earlier check: stopped from its side first")
            end_uses(ctx, O)
            D.wait("the desktop's try to end", "(k) => !((ssTabs.topics.tryfx || {}).tries || []).some((t) => t.fx === k)", PLUGIN, timeout=60)
            sleep(3)
            start_try(ctx, D, "Try")
            return
        sleep(1)


def allow_and_load(ctx, D, O):
    t = start_try(ctx, D, "Try")
    end, a = time.time() + 60, None
    while time.time() < end and not a:  # (an ask, or loaded at once with a yes the laptop still has from this session)
        a = O.ev(ASKED, PLUGIN)
        if not a and D.ev(LOADED, PLUGIN):
            ctx.note("loaded without an ask: the laptop said yes earlier in this Live sync session")
            return D.ev(LOADED, PLUGIN)
        if not a:
            sleep(1)
    ctx.check(a, "no ask reached the laptop's page within 60 s, and nothing loaded")
    O.act("tryfx", {"allow": a["token"]})
    t = D.wait("the plug-in's knobs on the desktop's Try tab", "(k) => { const t = ((ssTabs.topics.tryfx || {}).tries || []).find((t) => t.fx === k); return t && t.params && t.params.length ? t : null; }", PLUGIN, timeout=90)
    return t


import contextlib


@contextlib.contextmanager
def both_pages(ctx):
    """The desktop's Try tab and the laptop's page; every try and hop stopped from the desktop's page before they close (a clean-up after
    the pages closed can't reach them), and the laptop's hidden track waited out."""
    with pages(ctx, ["d", OWNER], "plugins/try") as ps:
        D, O = ps["d"], ps[OWNER]
        try:
            yield D, O
        finally:
            try:
                end_uses(ctx, O)
            except Exception as e:
                ctx.note(f"the laptop's Stop: {e}")
            stop_all(ctx, D)
            try:
                until(ctx, "the laptop's hidden hop tracks to go", lambda: not hidden(ctx, OWNER), timeout=30, every=2)
            except Fail as e:
                ctx.note(f"after stopping: {e}")


def common(ctx, D, O):
    have(ctx)
    add(ctx, "d", "Try")
    ctx.quiet()
    ctx.cleanups.append(lambda: ctx.note(f"the laptop's hidden hop tracks after: {[h['name'] for h in hidden(ctx, OWNER)]}"))
    D.act("tryfx", {"want": True})
    O.act("tryfx", {"want": True})


@scenario("b1 the ask: toast and bar, Deny, then Allow loads it", "rt-borrow 1", needs=("d", "l"))
def ask(ctx):
    with both_pages(ctx) as (D, O):
        common(ctx, D, O)
        O.go("studio/overview")  # (the toast shows on any tab)
        fresh_allow(ctx, D, O)
        a = owner_ask(ctx, O)
        bar = asks_on_owner(ctx)
        ctx.note(f"the laptop: toast topic {a.get('user')} asks for {a.get('key')}; the panel's bar ExtState: {[(x.get('user'), x.get('key')) for x in bar]}")
        ctx.check(any(x.get("key") == PLUGIN for x in bar), f"the laptop's panel bar (ExtState 'try asks') hasn't the ask: {bar}")
        toast = O.wait("the toast on the laptop's Home", "(k) => [...document.querySelectorAll('button')].some((b) => b.textContent === 'Deny' && b.getClientRects().length) || null", PLUGIN, timeout=20)
        O.act("tryfx", {"refuse": a["token"]})
        end = D.wait("the desktop's try to end with 'said no'", "() => { const m = ssTabs.topics.tryfx || {}; return (m.ended || []).find((s) => s.includes('said no')) || null; }", timeout=60)
        ctx.note(f"desktop: {end}")
        sleep(3)
        ctx.check(not hidden(ctx, OWNER), f"the laptop hosts a hidden track after Deny: {hidden(ctx, OWNER)}")
        t = allow_and_load(ctx, D, O)
        ctx.note(f"Allowed: {t.get('total')} knobs on the desktop's Try tab ({t.get('name')})")
        hs = hidden(ctx, OWNER)
        ctx.check(any(any("vowelmorph" in f.lower() for f in h["fx"]) for h in hs), f"the laptop's hidden track hasn't the plug-in: {hs}")
        D.no_errors()
        O.no_errors()


def borrowed(ctx, D, O):
    """A try loaded, then Add to track while playing (nothing until Stop), then stopped: -> the desktop's chain after."""
    t = allow_and_load(ctx, D, O)
    ctx.do("d", "local m = reaper.GetToggleCommandStateEx(0, 40364); if m == 1 then reaper.Main_OnCommand(40364, 0) end; reaper.SetEditCurPos2(P, 5000, false, false); reaper.OnPlayButtonEx(P); return LV.out(m)")
    ctx.cleanups.append(lambda: ctx.do("d", "reaper.OnStopButtonEx(P) return LV.out(true)"))
    marks = ctx.log_marks(["d", OWNER])
    D.act("tryfx", {"keep": t["id"]})
    sleep(5)
    before = chain(ctx, "d", "Try")
    ctx.check(not any("vowelmorph" in f["name"].lower() for f in before["fx"]), f"the plug-in went in while playing: {before['fx']}")
    ctx.do("d", "reaper.OnStopButtonEx(P) return LV.out(true)")
    got = until(ctx, "the plug-in in the desktop's chain", lambda: (lambda c: c if c and any("vowelmorph" in f["name"].lower() for f in c["fx"]) else None)(chain(ctx, "d", "Try")), timeout=40, every=1)
    names_ = [f["name"] for f in got["fx"]]
    ctx.note(f"desktop's chain once stopped: {[(f['name'], 'offline' if f['offline'] else 'online') for f in got['fx']]}")
    pi = next(i for i, n in enumerate(names_) if "vowelmorph" in n.lower())
    hi = next((i for i, n in enumerate(names_) if "StudioSync Hop" in n), -1)
    ctx.check(hi > pi, f"the plug-in isn't in front of the Hop: {names_}")
    ctx.check(got["fx"][pi]["offline"], "the borrowed plug-in reads as loaded on the desktop (prints.fx_here), where it isn't installed")
    try:
        said = until(ctx, "the desktop's log to say it's on the track for real", lambda: ctx.log_since("d", marks, "for real now"), timeout=20, every=1)
    except Fail as e:
        raise Fail(f"{e}; the desktop's log: {[l[9:200] for l in ctx.log_since('d', marks, 'added to the track')]}")
    ctx.note(f"desktop: {said[0][:140]}")
    return got, marks


@scenario("b2 Add to track: at Stop, offline in front of the Hop, the owner's song gets it", "rt-borrow 2", needs=("d", "l"))
def add_to_track(ctx):
    with both_pages(ctx) as (D, O):
        common(ctx, D, O)
        got, marks = borrowed(ctx, D, O)
        ctx.raw(OWNER, "local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end return LV.out(true)")
        theirs = until(ctx, "the laptop's copy of the track to have the plug-in, loaded", lambda: (lambda c: c if c and any("vowelmorph" in f["name"].lower() and not f["offline"] for f in c["fx"]) else None)(chain(ctx, OWNER, "Try")),
                       timeout=90, every=2)
        ctx.note(f"laptop's copy of the track: {[(f['name'], 'offline' if f['offline'] else 'loaded') for f in theirs['fx']]}")
        ctx.check(not any("StudioSync Hop" in f["name"] for f in theirs["fx"]), f"the desktop's own Hop reached the laptop's song: {theirs['fx']}")
        hs = until(ctx, "the laptop hosting the song's plug-in on a hidden track", lambda: hidden(ctx, OWNER), timeout=60, every=2)
        ctx.note(f"laptop's hidden tracks now: {[(h['name'], h['fx']) for h in hs]}")
        recs = hop_records(ctx)
        ctx.note(f"desktop's hop records: {[(r.get('fx'), 'borrowed' if r.get('borrowed') else 'try' if r.get('try') else 'hop') for r in recs]}")
        ctx.check(any(r.get("borrowed") for r in recs), f"the try didn't become a borrowed hop: {recs}")
        D.no_errors()


@scenario("b3 a knob turned on the Try tab reaches the owner's copy (the freeze)", "rt-borrow 3", needs=("d", "l"))
def knob(ctx):
    with both_pages(ctx) as (D, O):
        common(ctx, D, O)
        borrowed(ctx, D, O)
        theirs = until(ctx, "the laptop's copy with the plug-in", lambda: (lambda c: c if c and any("vowelmorph" in f["name"].lower() for f in c["fx"]) else None)(chain(ctx, OWNER, "Try")), timeout=90, every=2)
        t = D.wait("the borrowed one's knobs", "(k) => { const t = ((ssTabs.topics.tryfx || {}).tries || []).find((t) => t.fx === k && t.borrowed); return t && t.params && t.params.length ? t : null; }", PLUGIN, timeout=60)
        p = t["params"][0]
        v = 0.25 if abs(float(p.get("v", 0)) - 0.25) > 0.05 else 0.75
        ctx.note(f"turning knob {p.get('i')} ({p.get('n')}) from {p.get('v')} to {v} on the desktop's Try tab")
        D.act("tryfx", {"set": {"id": t["id"], "p": p["i"], "v": v}})
        def theirs_v():
            return ctx.do(OWNER, f"""local t = LV.track(P, {lua_str(T(ctx, 'Try'))}); if not t then return LV.out(false) end
for i = 0, reaper.TrackFX_GetCount(t) - 1 do local _, n = reaper.TrackFX_GetFXName(t, i, ""); if n:lower():find("vowelmorph") then return LV.out(reaper.TrackFX_GetParamNormalized(t, i, {int(p['i'])})) end end
return LV.out(false)""")
        got = until(ctx, "the laptop's song copy to take the knob (2 s after stopped, then the band's change)", lambda: (lambda x: x if x is not False and abs(x - v) < 0.02 else None)(theirs_v()), timeout=90, every=2)
        ctx.note(f"the laptop's song copy reads {got:.3f}")
        ctx.note("the new print on the laptop: not checked (its audio device is closed here; prints are checked by tools/ears runs)")


@scenario("b4 deleting the Hop is Stop, both sides; the owner deleting the hidden track ends a try", "rt-borrow 6", needs=("d", "l"))
def delete_is_stop(ctx):
    with both_pages(ctx) as (D, O):
        common(ctx, D, O)
        t = allow_and_load(ctx, D, O)
        c = chain(ctx, "d", "Try")
        hi = next(i for i, f in enumerate(c["fx"]) if "StudioSync Hop" in f["name"])
        guid = c["fx"][hi]["guid"]
        ctx.check(guid in c["tag"], f"the Hop isn't tagged in band_local_fx: {c['tag']}")
        ctx.check(hidden(ctx, OWNER), "the laptop hosts no hidden track for the try")
        marks = ctx.log_marks(["d"])
        ctx.do("d", f"local t = LV.track(P, {lua_str(T(ctx, 'Try'))}); LV.block(P, 'Remove FX', function() reaper.TrackFX_Delete(t, {hi}) end) return LV.out(true)")
        t0 = time.time()
        until(ctx, "the laptop's hidden track to go", lambda: not hidden(ctx, OWNER), timeout=30, every=1)
        ctx.note(f"the laptop's hidden track went {time.time() - t0:.1f} s after the Hop was removed on the desktop")
        c2 = chain(ctx, "d", "Try")
        ctx.check(guid not in c2["tag"], f"band_local_fx still names the removed Hop: {c2['tag']}")
        ctx.check(not hop_records(ctx), f"the desktop still has a hop record: {hop_records(ctx)}")
        said = until(ctx, "the desktop to say the Hop was removed", lambda: (lambda m: [s for s in (m.get('ended') or []) if 'Hop was removed' in s] or ctx.log_since('d', marks, 'Hop was removed'))(model(D)), timeout=20, every=1)
        ctx.note(f"desktop: {str(said[0])[:160]}")
        # the owner's side: a new try, the laptop deletes its hidden track (its Stop)
        sleep(3)
        t = allow_and_load(ctx, D, O)
        hs = hidden(ctx, OWNER)
        ctx.raw(OWNER, f"""for i = 0, 99 do local p = reaper.EnumProjects(i); if not p then break end
  for k = reaper.CountTracks(p) - 1, 0, -1 do local tr = reaper.GetTrack(p, k)
    if reaper.GetTrackGUID(tr) == {lua_str(hs[0]['guid'])} then reaper.DeleteTrack(tr) end end end return LV.out(true)""")
        end = D.wait("the desktop's try to end ('stopped it')", "() => ((ssTabs.topics.tryfx || {}).ended || []).find((s) => s.includes('stopped it')) || null", timeout=60)
        ctx.note(f"desktop: {end}")


@scenario("b5 the band replacing the chain re-adds the Hop", "rt-borrow 7", needs=("d", "l"))
def chain_replaced(ctx):
    with both_pages(ctx) as (D, O):
        common(ctx, D, O)
        borrowed(ctx, D, O)
        until(ctx, "the laptop's copy with the plug-in", lambda: (lambda c: c if c and any("vowelmorph" in f["name"].lower() for f in c["fx"]) else None)(chain(ctx, OWNER, "Try")), timeout=90, every=2)
        pre = chain(ctx, "d", "Try")  # (rt-fxid: the ids before the band's change)
        marks = ctx.log_marks(["d", OWNER])
        added = ctx.do(OWNER, f"local t = LV.track(P, {lua_str(T(ctx, 'Try'))}); local i; LV.block(P, 'Add FX', function() i = reaper.TrackFX_AddByName(t, 'ReaEQ', false, -1) end) return LV.out(i)")
        ctx.note(f"the laptop added ReaEQ at {added}; its chain: {[(f['name'], 'offline' if f['offline'] else 'loaded') for f in (chain(ctx, OWNER, 'Try') or {}).get('fx', [])]}")
        try:
            got = until(ctx, "ReaEQ in the desktop's chain with the Hop back", lambda: (lambda c: c if c and any("ReaEQ" in f["name"] for f in c["fx"]) and any("StudioSync Hop" in f["name"] for f in c["fx"]) else None)(chain(ctx, "d", "Try")),
                        timeout=90, every=2)
        except Fail as e:
            dc = chain(ctx, "d", "Try")
            st = ctx.do("d", """local band = LV.lib(); local _, v = reaper.GetProjExtState(P, "StudioSync hops", "list")
return LV.out({ front = reaper.EnumProjects(-1) == P, play = reaper.GetPlayStateEx(P), list = v })""")
            ctx.note(f"desktop when it failed: song in front {st['front']}, play state {st['play']}, band_local_fx {dc and dc['tag']!r}, records {st['list'][:600]}")
            raise Fail(f"{e}; the desktop's chain: {[f['name'] for f in dc['fx']] if dc else 'no track'}; "
                       f"the laptop's log: {[l[9:170] for l in ctx.log_since(OWNER, marks)][-8:]}; the desktop's log: {[l[9:170] for l in ctx.log_since('d', marks)][-8:]}")
        ctx.note(f"desktop's chain after the band's change: {[f['name'] for f in got['fx']]}")
        # rt-fxid: mirror writes an FXID for each band plug-in. The song's plug-in at its place keeps its id; ReaEQ has its own, not the Hop's
        # old one (before rt-fxid, REAPER handed out the old chain's ids by place, so ReaEQ carried the Hop's GUID).
        ids = [(f["name"], f["guid"]) for f in got["fx"]]
        ctx.note(f"desktop's ids before: {[(f['name'], f['guid']) for f in pre['fx']] if pre else None}; after: {ids}")
        old_hop = next((f["guid"] for f in (pre or {}).get("fx", []) if "StudioSync Hop" in f["name"]), None)
        old_v = next((f["guid"] for f in (pre or {}).get("fx", []) if "vowelmorph" in f["name"].lower()), None)
        eq = next(f["guid"] for f in got["fx"] if "ReaEQ" in f["name"])
        ctx.check(old_hop and eq != old_hop, f"ReaEQ carries the Hop's old id {old_hop} (or no Hop before): {ids}")
        ctx.check(old_v and any("vowelmorph" in f["name"].lower() and f["guid"] == old_v for f in got["fx"]), f"the borrowed plug-in lost its id {old_v}: {ids}")
        ctx.check(len({g for _, g in ids}) == len(ids), f"two plug-ins share an id: {ids}")
        sleep(5)
        recs = hop_records(ctx)
        ctx.check(any(r.get("borrowed") for r in recs), f"the borrowed hop stopped after the band's chain change: {recs}")


no_song("LV b6bigstate")


@scenario("b6 big state refused, fallback to the print, installed since", "rt-borrow 4, 5, 9", needs=())
def not_here(ctx):
    raise Skip("a >48 KB state needs a laptop-only plug-in with a big state (none of the laptop-only ones is a sampler); the print fallback "
               "needs a print made on the laptop, whose audio device is closed; 'installed since' needs a plug-in installed on the desktop")
