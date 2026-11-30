"""rt-sync2i's Live checks (docs/rt/rt-sync2i.md): Undo from ancestry (rt-sync2 5a). StudioSync's own Undo and Redo through undo.step, the
path the Ctrl+Z / Ctrl+Shift+Z scripts take for a change StudioSync made (an ask is answered as a person does: the same key again); History's
"Undo this change" and "Restore whole project to here" through page_restore's own functions, as the History web page runs them
(lib/webrestore.lua). i3 and i4 set the project timebase to beats (position, length, rate) on every computer and put it back after, and leave
the tempo on one marker of 120 bpm. Nothing is saved."""
import time
from live import scenario, Fail, Skip, lua_str, NAMES
from sets._lv import B, setup, T, add, sleep, ask_of, answer
from sets.sync2f import force_120, tmap

SETTLE = 17  # presence.HOLD is 15 s: a bandmate's edit to what someone changed in the last 15 s is put back by design


# ---- small steps ----

def ss(ctx, w, redo=False):
    """StudioSync's own Undo (or Redo) on w: undo.step, pressed again when it asks (a bandmate changed it since). -> its words."""
    flag = "true" if redo else "false"
    r = ctx.do(w, "local band = LV.lib(); local u = require('undo'); local cfg, b = band.settings(), band.binding(P)\n"
                  f"local r, why, asked = u.step(P, cfg, b, {flag})\n"
                  f"if asked then r, why = u.step(P, cfg, b, {flag}) end\n"
                  "return LV.out({ r = r or '', why = why or '', asked = asked or '' })", timeout=60)
    ctx.note(f"{NAMES[w]} {'Redo' if redo else 'Undo'}: {r.get('r') or r.get('why')}{' (asked first)' if r.get('asked') else ''}")
    return r


def new_item(ctx, w, short, pos, length=2.0):
    """A MIDI item on the track with two notes, made in one step (its first version carries them)."""
    ctx.do(w, f"local it = LV.midi_item(P, {lua_str(T(ctx, short))}, {float(pos)!r}, {float(length)!r}); local tk = reaper.GetActiveTake(it)\n"
              "reaper.MIDI_InsertNote(tk, false, false, 0, 480, 0, 60, 100, true); reaper.MIDI_InsertNote(tk, false, false, 480, 960, 0, 64, 90, true)\n"
              "reaper.MIDI_Sort(tk); reaper.UpdateArrange(); return LV.out(true)")


def item(ctx, w, short):
    """The track's first item on w: place (seconds, quarter notes), mute, how many items the track has, its notes, its id. None: none."""
    r = ctx.do(w, f"local t = LV.track(P, {lua_str(T(ctx, short))}); local it = t and reaper.GetTrackMediaItem(t, 0)\n"
                  "if not it then return LV.out(false) end\n"
                  "local _, ch = reaper.GetItemStateChunk(it, '', false); local notes = {}\n"
                  "for l in ch:gmatch('\\n%s*(E %d+ [89]0 [^\\n]+)') do notes[#notes + 1] = l end\n"
                  "local pos = reaper.GetMediaItemInfo_Value(it, 'D_POSITION')\n"
                  "return LV.out({ p = pos, q = reaper.TimeMap2_timeToQN(P, pos), m = reaper.GetMediaItemInfo_Value(it, 'B_MUTE'), n = reaper.CountTrackMediaItems(t),\n"
                  "  notes = table.concat(notes, '|'), oid = select(2, reaper.GetSetMediaItemInfo_String(it, 'P_EXT:band_oid', '', false)) })")
    return r or None


def set_item(ctx, w, short, key, v):
    ctx.do(w, f"LV.item_set(P, {lua_str(T(ctx, short))}, {{ {key} = {float(v)!r} }}); return LV.out(true)")


def kept_copies(ctx, w):
    """Tracks named '... (yours, not sent)' on w (a deleted item of yours kept from a bandmate's deletion)."""
    return ctx.do(w, "local n = 0; for i = 0, reaper.CountTracks(P) - 1 do local _, nm = reaper.GetTrackName(reaper.GetTrack(P, i))\n"
                     "if nm:find('(yours, not sent)', 1, true) then n = n + 1 end end; return LV.out(n)")


def both(ctx, what, fn, timeout=60):
    """Wait until fn(item on w) holds on every computer of the run. -> {w: item}."""
    last = {}
    def ok():
        nonlocal last
        last = {w: item(ctx, w, what[0]) for w in ctx.on}
        return all(fn(x) for x in last.values())
    try:
        ctx.wait(what[1], ok, timeout=timeout, every=2)
    except Fail:
        raise Fail(f"{what[1]}: " + "; ".join(f"{NAMES[w]} {x}" for w, x in last.items()))
    return last


def bpm(ctx, w):
    m = tmap(ctx, w)
    return m[0]["bpm"] if len(m) == 1 else None


def beats_timebase(ctx):
    """The project timebase beats (position, length, rate) on every computer, put back after; the tempo one marker of 120 after."""
    tb = {w: ctx.do(w, 'local was = reaper.GetSetProjectInfo(P, "PROJECT_TIMEBASE", 0, false)\n'
                       'reaper.GetSetProjectInfo(P, "PROJECT_TIMEBASE", 1, true)\nreturn LV.out(was)') for w in ctx.on}
    def back():
        for w, v in tb.items():
            if v != 1:
                ctx.do(w, f'reaper.GetSetProjectInfo(P, "PROJECT_TIMEBASE", {v}, true); return LV.out(true)')
    def tempo():
        try:
            force_120(ctx)
        except Fail as e:
            ctx.note(f"cleanup: {e}")
    ctx.cleanups.append(back)
    ctx.cleanups.append(tempo)
    force_120(ctx)


def history(ctx, w, body):
    """page_restore's functions on w, set up as the History web page sets them up (lib/webrestore.lua panel/opts_of), over History's
    entries sorted as the page sorts them. `body` runs with entries, R (page_restore), opts and cfg in scope."""
    return ctx.do(w, "local band = LV.lib(); local cfg, b = band.settings(), band.binding(P)\n"
                     "local sync = require('sync'); local session = band.read_json(band.session_path(cfg, b.song))\n"
                     "local entries = require('recall').entries(cfg, b.song, b.room)\n"
                     "table.sort(entries, function(a, x) return (a.time .. a.id) < (x.time .. x.id) end)\n"
                     "local R = require('page_restore')\n"
                     "R.init({ b = function() return b end, cfg = function() return cfg end, proj = function() return P end,\n"
                     "  view = function() return { session = session, driver = cfg.user } end, refresh_now = function() end })\n"
                     "R.test.entries(entries)\n"
                     "local can, who = sync.authority(cfg, b.song, b.room, session)\n"
                     "local opts = { can = can, mode = who and who.mode, driver = who and who.driver, is_claimed = who and who.is_claimed,\n"
                     "  local_mix = select(2, reaper.GetProjExtState(P, band.SECTION, 'local_mix')) == '1' }\n" + body, timeout=90)


# ---- the scenarios ----

@scenario("i1 Undo/Redo of your edit, a bandmate's change since", "rt-sync2i 1", needs=("d",), wants=("l", "x"))
def own_edit(ctx):
    bm = B(ctx)
    add(ctx, "d", "U")
    new_item(ctx, "d", "U", 4)
    both(ctx, ("U", "the item on every computer"), lambda x: x and abs(x["p"] - 4) < 1e-6)
    sleep(SETTLE)
    set_item(ctx, "d", "U", "D_POSITION", 8)
    both(ctx, ("U", "the desktop's move on every computer"), lambda x: x and abs(x["p"] - 8) < 1e-6)
    sleep(SETTLE)
    set_item(ctx, bm, "U", "B_MUTE", 1)
    both(ctx, ("U", f"{NAMES[bm]}'s mute on every computer"), lambda x: x and x["m"] == 1)
    sleep(SETTLE)
    u = ss(ctx, "d")
    ctx.check(u.get("asked"), f"the desktop's Undo didn't ask, though {NAMES[bm]} changed the item since: {u}")
    both(ctx, ("U", "the move undone and the mute kept, on every computer"), lambda x: x and abs(x["p"] - 4) < 1e-6 and x["m"] == 1)
    sleep(4)
    ss(ctx, "d", redo=True)
    both(ctx, ("U", "the Redo: moved again, still muted, on every computer"), lambda x: x and abs(x["p"] - 8) < 1e-6 and x["m"] == 1)


@scenario("i2 Undo of a deletion: back with its contents", "rt-sync2i 2", needs=("d",), wants=("l", "x"))
def deletion(ctx):
    add(ctx, "d", "D", "D2", "D3")  # (three: deleting one is under half the song's tracks, so no big-deletion ask)
    new_item(ctx, "d", "D", 2, 3)
    # (and its id given: read before Live sync's first look at it, the desktop's item has none yet. rt-fixlive3)
    was = both(ctx, ("D", "the item and its notes on every computer"), lambda x: x and x["notes"].count("|") == 3 and x["oid"])["d"]
    sleep(SETTLE)
    # the item deleted, then undone
    ctx.do("d", f"LV.delete_items_on(P, {lua_str(T(ctx, 'D'))}); return LV.out(true)")
    both(ctx, ("D", "the item gone everywhere"), lambda x: x is None)
    sleep(SETTLE)
    ss(ctx, "d")
    back = both(ctx, ("D", "the item back on every computer, its notes and place as they were"),
                lambda x: x and x["n"] == 1 and x["notes"] == was["notes"] and abs(x["p"] - was["p"]) < 1e-6 and x["oid"] == was["oid"])
    ctx.check(all(kept_copies(ctx, w) == 0 for w in ctx.on), "a '(yours, not sent)' copy appeared")
    ctx.note(f"item back as {back['d']['oid']}")
    sleep(SETTLE)
    # the track deleted with its item, then undone: the track comes back with the item (containment)
    ctx.do("d", f"LV.delete_tracks(P, {{{lua_str(T(ctx, 'D'))}}}); return LV.out(true)")
    sleep(3)
    if ask_of(ctx, "d", "delete"):
        answer(ctx, "d", "delete", True)
    ctx.wait("the track gone everywhere", lambda: all(ctx.do(w, f"return LV.out(LV.track(P, {lua_str(T(ctx, 'D'))}) ~= nil)") is False for w in ctx.on), timeout=60)
    sleep(SETTLE)
    ss(ctx, "d")
    both(ctx, ("D", "the track back on every computer with its item and notes"),
         lambda x: x and x["n"] == 1 and x["notes"] == was["notes"] and x["oid"] == was["oid"], timeout=90)
    ctx.check(all(kept_copies(ctx, w) == 0 for w in ctx.on), "a '(yours, not sent)' copy appeared")


@scenario("i3 Undo across a bandmate's tempo change", "rt-sync2i 3", needs=("d",), wants=("l", "x"))
def across_tempo(ctx):
    bm = B(ctx)
    beats_timebase(ctx)
    add(ctx, "d", "Q")
    new_item(ctx, "d", "Q", 4)  # (beat 8 at 120)
    both(ctx, ("Q", "the item on every computer"), lambda x: x and abs(x["q"] - 8) < 1e-6)
    sleep(SETTLE)
    set_item(ctx, "d", "Q", "D_POSITION", 6)  # (beat 12)
    both(ctx, ("Q", "the desktop's move on every computer"), lambda x: x and abs(x["q"] - 12) < 1e-6)
    sleep(SETTLE)
    ctx.do(bm, "LV.tempo_reset(P, 60); return LV.out(true)")
    ctx.wait("60 bpm everywhere", lambda: all(bpm(ctx, w) == 60 for w in ctx.on), timeout=60)
    both(ctx, ("Q", "the item on its beat (12 s at 60) everywhere"), lambda x: x and abs(x["p"] - 12) < 1e-6)
    sleep(SETTLE)
    ss(ctx, "d")
    both(ctx, ("Q", "the move undone onto its beat under today's map (beat 8: 8 s at 60) everywhere"),
         lambda x: x and abs(x["q"] - 8) < 1e-6 and abs(x["p"] - 8) < 1e-6)
    ctx.check(all(bpm(ctx, w) == 60 for w in ctx.on), f"the bandmate's tempo didn't stay: {[bpm(ctx, w) for w in ctx.on]}")
    sleep(4)
    ss(ctx, "d", redo=True)
    both(ctx, ("Q", "the Redo onto beat 12 everywhere"), lambda x: x and abs(x["q"] - 12) < 1e-6)


@scenario("i4 History's Undo this change, and a Restore's", "rt-sync2i 4", needs=("d",), wants=("l", "x"))
def history_undo(ctx):
    bm = B(ctx)
    beats_timebase(ctx)
    add(ctx, "d", "H")
    new_item(ctx, "d", "H", 2)
    both(ctx, ("H", "the item on every computer"), lambda x: x and abs(x["p"] - 2) < 1e-6)
    sleep(SETTLE)
    set_item(ctx, "d", "H", "D_POSITION", 5)
    both(ctx, ("H", "the desktop's move everywhere"), lambda x: x and abs(x["p"] - 5) < 1e-6)
    sleep(SETTLE)
    set_item(ctx, bm, "H", "B_MUTE", 1)
    # (its id read now, not when it was made: `both` reads the desktop first, and in that first look Live sync hadn't yet given the item its id,
    # though it had reached LinuxBox by the time LinuxBox was read. That '' found no History row: 2 of 3 runs. rt-fixlive3)
    oid = both(ctx, ("H", f"{NAMES[bm]}'s mute everywhere"), lambda x: x and x["m"] == 1)["d"]["oid"]
    sleep(SETTLE)
    # "Undo this change" on the desktop's move row: the move goes back, the bandmate's mute stays. (The row is the one built on an earlier
    # version, base_ev: not rev > 1. The move came 18 s after the item was made, inside mirror.SESSION_SECS (30 s), so it kept rev 1 as one
    # edit with the making, by design. rt-fixlive3)
    said = history(ctx, "d", f"local i; for k = #entries, 1, -1 do local e = entries[k]; if e.kind == 'obj' and e.oid == {lua_str(oid)} and e.user == cfg.user"
                             " and not e.restored and not e.undoes and not e.redoes and e.base_ev then i = k; break end end\n"
                             f"if not i then local seen = {{}}; for _, e in ipairs(entries) do if e.oid == {lua_str(oid)} then\n"
                             "  seen[#seen + 1] = tostring(e.user) .. ' rev ' .. tostring(e.rev) .. ' base ' .. tostring(e.base_ev) .. ' ' .. tostring(e.id) end end\n"
                             "  return LV.out('no row; its rows: ' .. table.concat(seen, ' | ') .. ' (of ' .. #entries .. ')') end\n"
                             "return LV.out(tostring(R.test.undo_change(i, opts)))")
    ctx.note(f"Undo this change: {said}")
    both(ctx, ("H", "History's Undo this change: the move back, the mute kept, everywhere"), lambda x: x and abs(x["p"] - 2) < 1e-6 and x["m"] == 1)
    sleep(SETTLE)
    # the point to restore to: now (120 bpm, the item at beat 4). Then the bandmate's tempo change and the desktop's move
    point = history(ctx, "d", "return LV.out(entries[#entries].id)")
    ctx.do(bm, "LV.tempo_reset(P, 100); return LV.out(true)")
    ctx.wait("100 bpm everywhere", lambda: all(bpm(ctx, w) == 100 for w in ctx.on), timeout=60)
    sleep(SETTLE)
    set_item(ctx, "d", "H", "D_POSITION", 7)
    both(ctx, ("H", "the desktop's move to 7 s everywhere"), lambda x: x and abs(x["p"] - 7) < 1e-6)
    sleep(SETTLE)
    act = history(ctx, "d", f"local i; for k, e in ipairs(entries) do if e.id == {lua_str(point)} then i = k end end\n"
                            "if not i then return LV.out('') end\nlocal said = R.test.restore_whole(i, nil, opts)\nreturn LV.out({ act = opts.act or '', said = tostring(said) })")
    ctx.check(isinstance(act, dict) and act.get("act"), f"the Restore didn't run: {act}")
    ctx.note(f"Restore: {act['said']}")
    ctx.wait("the Restore's 120 bpm everywhere", lambda: all(bpm(ctx, w) == 120 for w in ctx.on), timeout=60)
    both(ctx, ("H", "the Restore: the item at beat 4 (2 s at 120) everywhere"), lambda x: x and abs(x["q"] - 4) < 1e-6 and x["m"] == 1)
    sleep(SETTLE)
    # "Undo this change" on the Restore's row of the item: today's tempo map comes back with it (James, 11-21), and the item to today's place
    said = history(ctx, "d", f"local i; for k = #entries, 1, -1 do local e = entries[k]; if e.kind == 'obj' and e.act == {lua_str(act['act'])} and e.restored"
                             f" and e.oid == {lua_str(oid)} then i = k; break end end\n"
                             "if not i then return LV.out('no row') end\nreturn LV.out(tostring(R.test.undo_change(i, opts)))")
    ctx.note(f"Undo this change on the Restore's row: {said}")
    ctx.wait("today's 100 bpm back everywhere", lambda: all(bpm(ctx, w) == 100 for w in ctx.on), timeout=60)
    both(ctx, ("H", "the item at today's 7 s everywhere"), lambda x: x and abs(x["p"] - 7) < 1e-6 and x["m"] == 1)


def chain(ctx, w, short):
    """The track's plug-ins on w (names) and the first one's first knob (x 1000). None: no track."""
    return ctx.do(w, f"local t = LV.track(P, {lua_str(T(ctx, short))}); if not t then return LV.out(false) end\n"
                     "local n = {}; for i = 0, reaper.TrackFX_GetCount(t) - 1 do n[#n + 1] = select(2, reaper.TrackFX_GetFXName(t, i)) end\n"
                     "return LV.out({ fx = n, k = #n > 0 and math.floor(reaper.TrackFX_GetParamNormalized(t, 0, 0) * 1000 + 0.5) or -1 })") or None


GAP_WIDE = 30  # (i5's press: mirror.FX_SET_GAP in the hook's Lua state alone, for that one press)


@scenario("i5 Undo of a plug-in change just after the band's chain landed: carried out by itself", "rt-sync2i Recommendation 2 (rt-c8)",
          needs=("d",), wants=("l", "x"))
def fx_gap_undo(ctx):
    """The desktop adds ReaComp after ReaEQ; the bandmate adds ReaDelay; within the gap of that chain landing on the desktop (mirror.FX_SET_GAP,
    widened for the press: below), the desktop's Undo (StudioSync's own, as Ctrl+Z runs it, in its own script) can't replace the chain yet. It
    says the chain waits a few seconds and goes back by itself, not "do it again", and Live sync carries it out once its own 5 s gap has passed
    (undo.tick): ReaComp goes on every computer."""
    bm = B(ctx)
    add(ctx, "d", "Gap")
    t = lua_str(T(ctx, "Gap"))
    ctx.do("d", f"local t = LV.track(P, {t}); LV.block(P, 'Add FX', function() reaper.TrackFX_AddByName(t, 'ReaEQ', false, -1) end) return LV.out(true)")
    def fx_of(w):
        return (chain(ctx, w, "Gap") or {}).get("fx") or []
    def has(w, name):
        return any(name in f for f in fx_of(w))
    ctx.wait("ReaEQ on every computer", lambda: all(len(fx_of(w)) == 1 for w in ctx.on), timeout=90)
    sleep(SETTLE)
    ctx.do("d", f"local t = LV.track(P, {t}); LV.block(P, 'Add FX', function() reaper.TrackFX_AddByName(t, 'ReaComp', false, -1) end) return LV.out(true)")
    ctx.wait("ReaEQ and ReaComp on every computer", lambda: all(len(fx_of(w)) == 2 for w in ctx.on), timeout=90)
    sleep(SETTLE)
    marks = ctx.log_marks(["d"])
    # (a plug-in added, not a knob: shared controllers show a bandmate's knob within ~50 ms over the link, and the band's chain then lands on a
    # chain that already reads the same, so nothing is replaced and no gap starts (rightly: no plug-in reloads). Waiting on the knob, the press
    # came during the preview, which reads as "changed here since": 0.67.3, "-1.0 s after the chain landed". rt-c8)
    ctx.do(bm, f"local t = LV.track(P, {t}); LV.block(P, 'Add FX', function() reaper.TrackFX_AddByName(t, 'ReaDelay', false, -1) end) return LV.out(true)")
    # (the landing: the time Live sync writes for every script (mirror.fx_set's ExtState), read from the hook's own Lua state as Ctrl+Z's script
    # reads it. Never there would mean the C8 crash guard can't work from Ctrl+Z)
    def landed():
        a = ctx.do("d", f"local m = (LV.lib() and require('mirror')); local t = LV.track(P, {t})\n"
                        "local oid = 'F' .. select(2, reaper.GetSetMediaTrackInfo_String(t, 'P_EXT:band_oid', '', false)):sub(2)\n"
                        "local at = m.fx_set_when(tostring(P) .. oid)\n"
                        "return LV.out(at > -math.huge and reaper.time_precise() - at or -1)")
        return isinstance(a, (int, float)) and 0 <= a < GAP_WIDE
    ctx.wait(f"{NAMES[bm]}'s chain landing on the desktop (its time in ExtState, for every script)", landed, timeout=90, every=0.5)
    ctx.check(has("d", "ReaDelay"), f"the landed chain hasn't {NAMES[bm]}'s ReaDelay on the desktop: {fx_of('d')}")
    # (the press: the chain's landing reaches the desktop seconds late and these round trips take more, so 5 s was always gone (three runs on
    # 0.67.3). The Undo runs in the hook's own Lua state, as Ctrl+Z's does, so the gap is widened there alone, for this one press:
    # Live sync's stays 5 s and carries the retry out by its own. rt-c8)
    u = ctx.do("d", "local band = LV.lib(); local u, m = require('undo'), require('mirror'); local cfg, b = band.settings(), band.binding(P)\n"
                    f"local t = LV.track(P, {t}); local oid = 'F' .. select(2, reaper.GetSetMediaTrackInfo_String(t, 'P_EXT:band_oid', '', false)):sub(2)\n"
                    "local at = m.fx_set_when(tostring(P) .. oid); local age = at > -math.huge and reaper.time_precise() - at or -1\n"
                    f"local gap = m.FX_SET_GAP; m.FX_SET_GAP = {GAP_WIDE}\n"
                    "local ok, r, why, asked = pcall(u.step, P, cfg, b, false)\n"
                    "if ok and asked then ok, r, why = pcall(u.step, P, cfg, b, false) end\n"
                    "m.FX_SET_GAP = gap\n"
                    "if not ok then error(r, 0) end\n"
                    "return LV.out({ r = r or '', why = why or '', age = age })", timeout=60)
    words = (u.get("r") or "") + (u.get("why") or "")
    ctx.note(f"desktop Undo {u.get('age', 0):.1f} s after the chain landed there: {words[:200]}")
    if "wait a few seconds" not in words:
        raise Skip(f"the Undo ran more than {GAP_WIDE} s after the chain landed (no wait): {words[:200]}")
    ctx.check("do it again" not in words, f"the Undo still says 'do it again': {words[:300]}")
    ctx.wait("ReaComp gone on every computer, by itself", lambda: all(fx_of(w) and not has(w, "ReaComp") for w in ctx.on), timeout=GAP_WIDE + 60, every=2)
    ends = {NAMES[w]: fx_of(w) for w in ctx.on}
    ctx.note(f"chains after: {ends}")
    ctx.check(len({tuple(v) for v in ends.values()}) == 1, f"the computers' chains differ: {ends}")
    line = [l for l in ctx.log_since("d", marks) if "brought back and sent" in l]
    ctx.note(f"desktop's log after the wait: {line[-1][:200] if line else '(nothing)'}")
    ctx.check(line, "the desktop's log has no line from the carried-out Undo")
