"""L3 Follow (docs/rt/remaining-2026-11-29.md L3; docs/rt/rt-follow.md "REAPER and browser re-checks" 1-6), on "LV Checks".

LinuxBox leads (it plays and records); the desktop follows the transport (its audio device runs; the laptop's is closed, so it can't play);
the laptop follows the view. Every play is at 5000 s, past everything, metronome off on both; a "recording" is REAPER recording a track's
own output (record mode Output) on a track with no items: silence, never an input, so no microphone is ever read. LinuxBox's "prompt at the
end of recording" is turned off for the scenario and put back (a modal there would block it).

  f1  follow a person: the desktop picks LinuxBox while it plays: Connecting, then Following; the desktop starts at LinuxBox's spot; LinuxBox
      stops, the desktop stops (rt-follow 1).
  f2  both of James's computers as one: folded (Mine too both ways), LinuxBox follows "James": the follow goes to the desktop when it plays,
      to the laptop when the desktop's song tab goes behind (rt-follow 2).
  f3  Record together: LinuxBox records; the desktop, following with a track armed, records in line (its take where LinuxBox's starts);
      with "Record with them" off it plays along and records nothing (rt-follow 3).
  f4  the exact view: LinuxBox zooms (horizontal and vertical), scrolls a track to the top, opens a MIDI item: the laptop's arrange shows
      the same, the same item opens in its MIDI editor and closes when LinuxBox's does (rt-follow 4).
  f5  pause on your own scroll: the desktop scrolls vertically while following: paused; LinuxBox's play and stop still come; Resume goes
      back to LinuxBox's view (rt-follow 5).
  f6  the web: the desktop's Play page has the Follow list (LinuxBox in it) and no Play/Record/Stop together; its Project page's View >
      Watch LinuxBox follows LinuxBox's zoom and scroll a few times a second (rt-follow 6).
"""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import SONG, T, names, add, USER, sleep
from sets._ld import setup, lv, until, fold, must_be_quiet
from sets._web import page

FAR = 5000  # seconds: past everything in the song


def follow(ctx, w, choice, user=None):
    """w's Follow set as the Play page sets it (follow.set_choice). -> its words."""
    return lv(ctx, w, f"""local f = require("follow"); local peers = require("presence").peers(cfg, b.song, b.room)
local r, why = f.set_choice(P, cfg, peers, {lua_str(choice)}, {lua_str(user) if user else 'nil'}, nil)
return LV.out(r or ("refused: " .. tostring(why)))""")


def fstate(ctx, w):
    return ctx.do(w, """local k = tostring(P)
return LV.out({ state = reaper.GetExtState("BandSync", "follow state " .. k), seen = reaper.GetExtState("BandSync", "follow seen " .. k),
  computer = reaper.GetExtState("BandSync", "follow " .. k), paused = reaper.GetExtState("BandSync", "follow paused " .. k) })""")


def transport(ctx, w):
    return ctx.do(w, "return LV.out({ ps = reaper.GetPlayStateEx(P), pos = reaper.GetPlayPositionEx(P), cur = reaper.GetCursorPositionEx(P) })")


def play(ctx, w, at=FAR):
    return ctx.do(w, f"reaper.SetEditCurPos2(P, {at}, false, false); reaper.OnPlayButtonEx(P); return LV.out(true)")


def stop(ctx, w):
    return ctx.do(w, "reaper.OnStopButtonEx(P); return LV.out(true)")


def quiet_transport(ctx, ws):
    """Metronome off and transport stopped on ws for the scenario; both put back after (metronome as it was)."""
    for w in ws:
        was = ctx.do(w, "local m = reaper.GetToggleCommandStateEx(0, 40364); if m == 1 then reaper.Main_OnCommand(40364, 0) end; return LV.out(m)")
        def back(w=w, was=was):
            ctx.do(w, f"reaper.OnStopButtonEx(P); if reaper.GetToggleCommandStateEx(0, 40364) ~= {was} and {was} >= 0 then reaper.Main_OnCommand(40364, 0) end; return LV.out(true)")
        ctx.cleanups.append(back)
        stop(ctx, w)


def unfollow_after(ctx, w):
    ctx.cleanups.append(lambda: follow(ctx, w, ""))


def playing(ctx, w):
    return transport(ctx, w)["ps"] & 1 == 1


@scenario("f1 follow a person: start at their spot, stop with them", "rt-follow 1", needs=("d", "x"))
def follow_person(ctx):
    quiet_transport(ctx, ["d", "x"])
    unfollow_after(ctx, "d")
    play(ctx, "x")
    sleep(1)
    ctx.note("desktop: " + follow(ctx, "d", USER["x"]))
    first = fstate(ctx, "d")
    ctx.note(f"desktop's line straight after picking: {first['state'] or '(none yet)'}: {first['seen']}")
    t0 = time.time()
    st = until(ctx, "the desktop to say Following", lambda: (lambda s: s if s["state"] == "live" else None)(fstate(ctx, "d")), timeout=30, every=0.3)
    ctx.note(f"Following {time.time() - t0:.1f} s after the pick ({st['seen']})")
    until(ctx, "the desktop to start playing with LinuxBox", lambda: playing(ctx, "d"), timeout=10, every=0.3)
    d, x = transport(ctx, "d"), transport(ctx, "x")
    gap = abs((d["pos"] - x["pos"]))
    ctx.note(f"playing: desktop at {d['pos']:.2f} s, LinuxBox at {x['pos']:.2f} s (read one after the other)")
    ctx.check(gap < 1.5, f"the desktop didn't start at LinuxBox's spot: {d['pos']:.2f} vs {x['pos']:.2f}")
    sleep(2)
    stop(ctx, "x")
    t1 = time.time()
    until(ctx, "the desktop to stop with LinuxBox", lambda: not playing(ctx, "d"), timeout=10, every=0.3)
    ctx.note(f"the desktop stopped {time.time() - t1:.1f} s after LinuxBox; cursors: desktop {transport(ctx, 'd')['cur']:.2f}, LinuxBox {transport(ctx, 'x')['cur']:.2f}")


@scenario("f2 both of James's computers as one: the follow moves to the active one", "rt-follow 2", needs=("d", "l", "x"))
def follow_folded(ctx):
    fold(ctx)
    quiet_transport(ctx, ["d", "x"])
    unfollow_after(ctx, "x")
    # (follow.active: the one recording or playing, else the one with the song in front; you stay on the one you're on until another of
    # theirs plays. The laptop can't play here (its audio device is closed), so: the laptop in front and the desktop's song behind first)
    other = ctx.raw("d", """for i = 0, 99 do local q = reaper.EnumProjects(i); if not q then break end
  if q ~= LV.proj(SONG) then reaper.SelectProjectInstance(q); return LV.out(true) end end return LV.out(false)""")
    if not other:
        raise Skip("the desktop has no other tab to put in front")
    ctx.cleanups.append(lambda: ctx.raw("d", "local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end return LV.out(true)"))
    ctx.raw("l", "local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end return LV.out(true)")
    sleep(35)  # (the desktop's status says its song is behind: written every 30 s, sooner over the link)
    key = ctx.raw("x", "LV.lib(); return LV.out(require('persons').of(LV.studio_root(), 'James'))")
    ctx.note("LinuxBox: " + follow(ctx, "x", key))
    until(ctx, "LinuxBox to follow the laptop (its song in front, the desktop's behind)", lambda: fstate(ctx, "x")["computer"] == USER["l"], timeout=60, every=2)
    ctx.raw("d", "local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end return LV.out(true)")
    play(ctx, "d")
    t0 = time.time()
    until(ctx, "LinuxBox's follow to go to the desktop (playing)", lambda: fstate(ctx, "x")["computer"] == USER["d"], timeout=30, every=0.5)
    ctx.note(f"moved to the desktop {time.time() - t0:.1f} s after it started playing; line: {fstate(ctx, 'x')['seen']}")
    until(ctx, "LinuxBox to play with the desktop", lambda: playing(ctx, "x"), timeout=15, every=0.5)
    stop(ctx, "d")
    until(ctx, "LinuxBox to stop with the desktop", lambda: not playing(ctx, "x"), timeout=15, every=0.5)


REC_SETUP = """
local t = LV.track(P, %s)
reaper.SetMediaTrackInfo_Value(t, "I_RECMODE", 1)   -- (Output (stereo): the track's own output, silent, never an input)
reaper.SetMediaTrackInfo_Value(t, "I_RECMON", 0)
reaper.SetMediaTrackInfo_Value(t, "I_RECARM", 1)
local other = {}
for k = 0, reaper.CountTracks(P) - 1 do local tr = reaper.GetTrack(P, k)
  if reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") == 1 and tr ~= t then other[#other + 1] = select(2, reaper.GetTrackName(tr)) end end
return LV.out(other)"""


def armed_only(ctx, w, short):
    other = ctx.do(w, REC_SETUP % lua_str(T(ctx, short)))
    if other:
        ctx.do(w, f"reaper.SetMediaTrackInfo_Value(LV.track(P, {lua_str(T(ctx, short))}), 'I_RECARM', 0) return LV.out(true)")
        raise Skip(f"{NAMES[w]} has other armed tracks in the song ({other[:4]}): recording there could read a real input")
    ctx.cleanups.append(lambda: ctx.do(w, f"local t = LV.track(P, {lua_str(T(ctx, short))}); if t then reaper.SetMediaTrackInfo_Value(t, 'I_RECARM', 0) end return LV.out(true)"))


def items_of(ctx, w, short):
    return ctx.do(w, f"""local t = LV.track(P, {lua_str(T(ctx, short))}); local o = {{}}
for j = 0, (t and reaper.CountTrackMediaItems(t) or 0) - 1 do local it = reaper.GetTrackMediaItem(t, j); local tk = reaper.GetActiveTake(it)
  o[#o + 1] = {{ p = reaper.GetMediaItemInfo_Value(it, "D_POSITION"), l = reaper.GetMediaItemInfo_Value(it, "D_LENGTH"),
    f = tk and reaper.GetMediaSourceFileName(reaper.GetMediaItemTake_Source(tk)) or "" }} end
return LV.out(o)""") or []


def remove_takes(ctx, ws, shorts):
    """The recorded takes' items deleted (as a person's "Remove items"), then their files, on every computer (best effort: a file REAPER
    still holds stays, said in the report)."""
    files = {w: [i["f"] for s in shorts for i in items_of(ctx, w, s) if i["f"]] for w in ws}
    for s in shorts:
        try:
            ctx.do(ws[0], f"local t = LV.track(P, {lua_str(T(ctx, s))}); if t then LV.delete_items_on(P, {lua_str(T(ctx, s))}) end return LV.out(true)")
        except Exception as e:
            ctx.note(f"removing the takes on {s}: {e}")
    sleep(8)
    left = []
    for w, fs in files.items():
        for f in fs:
            r = ctx.raw(w, f"local f = {lua_str(f)}; os.remove(f); os.remove(f .. '.reapeaks'); return LV.out(not reaper.file_exists(f))")
            if not r:
                left.append(f"{NAMES[w]}: {f}")
    ctx.note(f"recorded files removed ({sum(len(v) for v in files.values())})" + (f"; still there: {left}" if left else ""))


@scenario("f3 Record together: in line when armed, play along when not", "rt-follow 3", needs=("d", "x"))
def record_together(ctx):
    quiet_transport(ctx, ["d", "x"])
    unfollow_after(ctx, "d")
    pe = ctx.raw("x", "local v = reaper.SNM_GetIntConfigVar('promptendrec', -1); if v > 0 then reaper.SNM_SetIntConfigVar('promptendrec', 0) end; return LV.out(v)")
    if pe < 0:
        raise Skip("LinuxBox's 'prompt at the end of recording' can't be read (SWS)")
    ctx.cleanups.append(lambda: ctx.raw("x", f"reaper.SNM_SetIntConfigVar('promptendrec', {pe}) return LV.out(true)"))
    if ctx.raw("d", "return LV.out(reaper.SNM_GetIntConfigVar('promptendrec', -1))") != 0:
        raise Skip("the desktop asks at the end of recording: a modal there would block it")
    norec = ctx.raw("d", "return LV.out(reaper.GetExtState('BandSync', 'follow no rec'))")
    ctx.cleanups.append(lambda: ctx.raw("d", f"if {lua_str(norec)} == '' then reaper.DeleteExtState('BandSync', 'follow no rec', true) else reaper.SetExtState('BandSync', 'follow no rec', {lua_str(norec)}, true) end return LV.out(true)"))
    ctx.raw("d", "reaper.DeleteExtState('BandSync', 'follow no rec', true) return LV.out(true)")
    add(ctx, "x", "Lead")
    add(ctx, "d", "Fol")
    ctx.quiet()
    ctx.cleanups.append(lambda: remove_takes(ctx, ["d", "x"], ["Lead", "Fol"]))
    armed_only(ctx, "x", "Lead")
    armed_only(ctx, "d", "Fol")
    ctx.note("desktop: " + follow(ctx, "d", USER["x"]))
    until(ctx, "the desktop to say Following", lambda: fstate(ctx, "d")["state"] == "live", timeout=30, every=0.5)
    marks = ctx.log_marks(["d"])
    ctx.do("x", f"reaper.SetEditCurPos2(P, {FAR}, false, false); reaper.Main_OnCommandEx(1013, 0, P); return LV.out(true)")
    until(ctx, "the desktop to record with LinuxBox", lambda: transport(ctx, "d")["ps"] & 4 == 4, timeout=15, every=0.3)
    sleep(4)
    stop(ctx, "x")
    until(ctx, "the desktop to stop recording", lambda: transport(ctx, "d")["ps"] == 0, timeout=15, every=0.3)
    sleep(2)
    fol = items_of(ctx, "d", "Fol")
    lead = until(ctx, "LinuxBox's take on the desktop", lambda: items_of(ctx, "d", "Lead"), timeout=60, every=2)
    ctx.note(f"LinuxBox's take at {lead[0]['p']:.2f} s ({lead[0]['l']:.1f} s); the desktop's at {[round(i['p'], 2) for i in fol]} ({[round(i['l'], 1) for i in fol]})")
    ctx.check(len(fol) == 1, f"the desktop's armed track didn't get one take: {fol}")
    # (in line = on the same timeline: the follower records from where the leader's playhead is when the cue lands, so its take starts that
    # much later and ends with the leader's)
    late = fol[0]["p"] - lead[0]["p"]
    end_gap = (fol[0]["p"] + fol[0]["l"]) - (lead[0]["p"] + lead[0]["l"])
    ctx.note(f"the desktop's take starts {late:.2f} s into LinuxBox's and ends {end_gap:+.2f} s from its end")
    ctx.check(-0.3 < late < 3.5 and abs(end_gap) < 0.5, f"the desktop's take isn't in line with LinuxBox's: {fol[0]['p']:.2f}+{fol[0]['l']:.2f} vs {lead[0]['p']:.2f}+{lead[0]['l']:.2f}")
    # play along: "Record with them" off
    ctx.raw("d", "reaper.SetExtState('BandSync', 'follow no rec', '1', true) return LV.out(true)")
    ctx.do("x", f"reaper.SetEditCurPos2(P, {FAR + 20}, false, false); reaper.Main_OnCommandEx(1013, 0, P); return LV.out(true)")
    until(ctx, "the desktop to play along", lambda: playing(ctx, "d"), timeout=15, every=0.3)
    ps = transport(ctx, "d")["ps"]
    sleep(3)
    stop(ctx, "x")
    until(ctx, "the desktop to stop", lambda: transport(ctx, "d")["ps"] == 0, timeout=15, every=0.3)
    sleep(2)
    ctx.check(ps & 4 == 0, f"the desktop recorded with 'Record with them' off (play state {ps})")
    ctx.check(len(items_of(ctx, "d", "Fol")) == 1, f"a take was made on the desktop with 'Record with them' off: {items_of(ctx, 'd', 'Fol')}")
    said = [l for l in ctx.log_since("d", marks) if "playing along" in l or "record" in l.lower()]
    ctx.note(f"desktop's log: {said[-3:]}")


VIEW = """
local function top_track()
  for i = 0, reaper.CountTracks(P) - 1 do local tr = reaper.GetTrack(P, i)
    local y, h = reaper.GetMediaTrackInfo_Value(tr, "I_TCPY"), reaper.GetMediaTrackInfo_Value(tr, "I_TCPH")
    if h > 0 and y + h > 0 then return select(2, reaper.GetTrackName(tr)), y end end
end
local a, z = reaper.GetSet_ArrangeView2(P, false, 0, 0, 0, 0)
local ed = reaper.MIDIEditor_GetActive(); local tk = ed and reaper.MIDIEditor_GetTake(ed)
local edn = tk and reaper.ValidatePtr(tk, "MediaItem_Take*") and select(2, reaper.GetTrackName(reaper.GetMediaItemTake_Track(tk))) or false
local tn, ty = top_track()
return LV.out({ a = a, z = z, vz = reaper.SNM_GetIntConfigVar("vzoom2", -1), top = tn or false, ty = ty or 0, ed = edn })"""


def view(ctx, w):
    return ctx.do(w, VIEW)


@scenario("f4 the exact view: zoom, vertical zoom and scroll, the MIDI editor", "rt-follow 4", needs=("l", "x"))
def exact_view(ctx):
    shorts = [f"V{i:02d}" for i in range(1, 31)]
    add(ctx, "x", *shorts)
    ctx.do("x", f"LV.midi_item(P, {lua_str(T(ctx, 'V20'))}, 10, 4) return LV.out(true)")
    ctx.quiet(timeout=150)
    vz0 = {w: ctx.raw(w, "return LV.out(reaper.SNM_GetIntConfigVar('vzoom2', -1))") for w in ("l", "x")}
    unfollow_after(ctx, "l")
    for w in ("l", "x"):  # (after the follow is let go: each REAPER's own vertical zoom back)
        ctx.cleanups.insert(0, lambda w=w: ctx.raw(w, f"if {vz0[w]} >= 0 then reaper.SNM_SetIntConfigVar('vzoom2', {vz0[w]}); reaper.TrackList_AdjustWindows(true) end return LV.out(true)"))
    ctx.cleanups.append(lambda: ctx.do("x", "local ed = reaper.MIDIEditor_GetActive(); if ed then reaper.MIDIEditor_OnCommand(ed, 2) end return LV.out(true)"))
    ctx.cleanups.append(lambda: ctx.do("l", "local ed = reaper.MIDIEditor_GetActive(); if ed then reaper.MIDIEditor_OnCommand(ed, 2) end return LV.out(true)"))
    ctx.note("laptop: " + follow(ctx, "l", USER["x"]))
    until(ctx, "the laptop to say Following", lambda: fstate(ctx, "l")["state"] == "live", timeout=30, every=0.5)
    vz = 6 if vz0["x"] != 6 else 8
    ctx.do("x", f"""reaper.GetSet_ArrangeView2(P, true, 0, 0, 100, 130)
reaper.SNM_SetIntConfigVar("vzoom2", {vz}); reaper.TrackList_AdjustWindows(true); reaper.UpdateArrange()
local h = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000); local tr = LV.track(P, {lua_str(T(ctx, 'V20'))})
local ok, pos = reaper.JS_Window_GetScrollInfo(h, "v")
if ok then reaper.JS_Window_SetScrollPos(h, "v", pos + math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_TCPY"))) end
return LV.out(true)""")
    sleep(1)
    xv = view(ctx, "x")
    ctx.note(f"LinuxBox: view {xv['a']:.1f}-{xv['z']:.1f} s, vertical zoom {xv['vz']}, top track {str(xv['top']).replace(ctx.prefix, '')} at {xv['ty']:.0f} px")
    def same():
        lv_ = view(ctx, "l")
        return lv_ if abs(lv_["a"] - xv["a"]) < 0.5 and abs(lv_["z"] - xv["z"]) < 0.5 and lv_["vz"] == xv["vz"] and lv_["top"] == xv["top"] else None
    try:
        got = until(ctx, "the laptop's arrange to match LinuxBox's", same, timeout=20, every=0.5)
    except Fail:
        got = view(ctx, "l")
        raise Fail(f"the laptop's view {got['a']:.1f}-{got['z']:.1f} s, vzoom {got['vz']}, top {str(got['top']).replace(ctx.prefix, '')} "
                   f"vs LinuxBox's {xv['a']:.1f}-{xv['z']:.1f}, {xv['vz']}, {str(xv['top']).replace(ctx.prefix, '')}")
    ctx.note(f"the laptop: the same view, vertical zoom and top track ({str(got['top']).replace(ctx.prefix, '')} at {got['ty']:.0f} px)")
    ctx.do("x", f"""local t = LV.track(P, {lua_str(T(ctx, 'V20'))}); local it = reaper.GetTrackMediaItem(t, 0)
reaper.SelectAllMediaItems(P, false); reaper.SetMediaItemSelected(it, true); reaper.Main_OnCommand(40153, 0); return LV.out(true)""")
    until(ctx, "LinuxBox's MIDI editor open", lambda: view(ctx, "x")["ed"] == T(ctx, "V20"), timeout=10, every=0.5)
    until(ctx, "the same item open in the laptop's MIDI editor", lambda: view(ctx, "l")["ed"] == T(ctx, "V20"), timeout=20, every=0.5)
    ctx.do("x", "local ed = reaper.MIDIEditor_GetActive(); if ed then reaper.MIDIEditor_OnCommand(ed, 2) end return LV.out(true)")
    until(ctx, "the laptop's MIDI editor to close with LinuxBox's", lambda: not view(ctx, "l")["ed"], timeout=20, every=0.5)


@scenario("f5 your own scroll pauses the view; play and stop still come; Resume", "rt-follow 5", needs=("d", "x"))
def pause(ctx):
    shorts = [f"P{i:02d}" for i in range(1, 31)]
    add(ctx, "x", *shorts)
    ctx.quiet(timeout=150)
    quiet_transport(ctx, ["d", "x"])
    unfollow_after(ctx, "d")
    ctx.note("desktop: " + follow(ctx, "d", USER["x"]))
    until(ctx, "the desktop to say Following", lambda: fstate(ctx, "d")["state"] == "live", timeout=30, every=0.5)
    ctx.do("x", "reaper.GetSet_ArrangeView2(P, true, 0, 0, 200, 260) return LV.out(true)")
    until(ctx, "the desktop's view to follow", lambda: abs(view(ctx, "d")["a"] - 200) < 0.5, timeout=15, every=0.5)
    ctx.do("d", """local h = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000); local ok, pos = reaper.JS_Window_GetScrollInfo(h, "v")
reaper.JS_Window_SetScrollPos(h, "v", pos + 300); return LV.out(ok)""")
    st = until(ctx, "the desktop's follow to pause", lambda: (lambda s: s if s["state"] == "paused" else None)(fstate(ctx, "d")), timeout=10, every=0.3)
    ctx.note(f"desktop: {st['seen']}")
    ctx.do("x", "reaper.GetSet_ArrangeView2(P, true, 0, 0, 300, 330) return LV.out(true)")
    sleep(3)
    ctx.check(abs(view(ctx, "d")["a"] - 300) > 1, "the desktop's view still followed while paused")
    play(ctx, "x")
    until(ctx, "the desktop to play with LinuxBox while paused", lambda: playing(ctx, "d"), timeout=15, every=0.3)
    stop(ctx, "x")
    until(ctx, "the desktop to stop with LinuxBox while paused", lambda: not playing(ctx, "d"), timeout=15, every=0.3)
    ctx.do("x", "reaper.GetSet_ArrangeView2(P, true, 0, 0, 300, 330) return LV.out(true)")
    ctx.do("d", 'reaper.DeleteExtState("BandSync", "follow paused " .. tostring(P), false) return LV.out(true)')  # (the Play page's Resume)
    until(ctx, "Following again after Resume", lambda: fstate(ctx, "d")["state"] == "live", timeout=15, every=0.5)
    until(ctx, "the desktop back on LinuxBox's view", lambda: abs(view(ctx, "d")["a"] - 300) < 0.5, timeout=15, every=0.5)


@scenario("f6 the web: the Play page's Follow, the Project page's Watch", "rt-follow 6", needs=("d", "x"))
def web(ctx):
    unfollow_after(ctx, "d")
    with page(ctx, "d", "session/play") as p:
        t = p.wait("the Play page's Follow list with LinuxBox", "(u) => { const t = ssTabs.topics.play || {}; return (t.people || []).some((x) => (x.users || []).includes(u) || x.key === u) ? t : null; }", USER["x"], timeout=40)
        ctx.note(f"Play page: line {t.get('line')!r}; people {[x.get('key') for x in t.get('people') or []]}")
        old = p.ev("() => [...document.querySelectorAll('button')].map((b) => b.textContent).filter((s) => /(Start|Record|Stop) together/.test(s))")
        ctx.check(not old, f"the Play page still has the old buttons: {old}")
        p.no_errors()
        p.go("project/arrange")
        p.wait("the Project page's View list with Watch LinuxBox", "(u) => [...document.querySelectorAll('.dfollow select option')].some((o) => o.value === u)", USER["x"], timeout=40)
        p.ev("(u) => { const s = document.querySelector('.dfollow select'); s.value = u; s.dispatchEvent(new Event('change')); }", USER["x"])
        try:
            until(ctx, "LinuxBox to see the desktop's page watching it", lambda: ctx.do("x", f"""local band = LV.lib(); local b = band.binding(P); local cfg = band.for_tab(band.settings(), b)
for _, st in ipairs(require("presence").peers(cfg, b.song, b.room)) do if st.user == {lua_str(USER['d'])} then return LV.out(st.watch or false) end end return LV.out(false)""") == USER["x"],
                  timeout=60, every=2)
        except Fail as e:
            own = ctx.do("d", """local band = LV.lib(); local b = band.binding(P); local cfg = band.for_tab(band.settings(), b)
local st = band.read_json(band.song_dir(cfg, b.song) .. "/rooms/" .. (b.room or "main") .. "/status/" .. cfg.user .. ".json") or {}
return LV.out({ watch = st.watch or false, dawview = st.dawview or false, time = st.time or false })""")
            sel = p.ev("() => document.querySelector('.dfollow select').value")
            raise Fail(f"{e}; the desktop's own status file: {own}; the page's selects: {sel}")
        # (inside the song: the page keeps its view within the song's length, so a view past its end can't be shown as theirs)
        ln = max(10.0, float(p.ev("() => (ssDaw.head && ssDaw.head.len) || 10")))
        ctx.note(f"the song is {ln:.1f} s long on the page")
        for a, z in ((round(ln * 0.2, 2), round(ln * 0.5, 2)), (round(ln * 0.1, 2), round(ln * 0.3, 2))):
            ctx.do("x", f"reaper.GetSet_ArrangeView2(P, true, 0, 0, {a}, {z}) return LV.out(true)")
            t0 = time.time()
            try:
                got = p.wait(f"the page's canvas at LinuxBox's {a}-{z} s", "([u, a]) => { const c = ssDaw.cur; const pp = c && (c.people || []).find((x) => x.user === u); return pp && pp.live && pp.view && Math.abs(pp.view[0] - a) < 0.2 && Math.abs(ssDaw.view().x0 - a) < 0.2 ? pp.view : null; }",
                             [USER["x"], a], timeout=15)
            except Fail as e:
                seen = p.ev("(u) => { const c = ssDaw.cur; const pp = c && (c.people || []).find((x) => x.user === u); return { pp: pp || null, x0: ssDaw.view().x0 }; }", USER["x"])
                raise Fail(f"{e}; the page has {seen}")
            ctx.note(f"the page followed LinuxBox to {got} {time.time() - t0:.1f} s after the hook call returned (link view: within its ssh round trip)")
        p.no_errors()
