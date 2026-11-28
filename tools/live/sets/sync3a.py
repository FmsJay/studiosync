"""rt-sync3a's Live checks (docs/rt/rt-sync3a.md): markers and regions as objects, the tempo map the timeline alone.
a: a marker added on the desktop while LinuxBox, cut off, changes the tempo: both on both, the marker on its beat. b: markers added at once
on both: each once, on both. c: a region renamed on one while it's moved on the other (cut off): renamed and moved, on both. d: StudioSync's
Undo of a marker delete brings it back on both. e: updating sends nothing: every marker here has its id and record, and a minute of nobody
editing sends no marker change. Each needs this build on both computers (lib/marks.lua): on 0.65.5 it stops at once, "needs this build".
The markers are named with the scenario's prefix and deleted after it; the tempo is put back to 120. Nothing is saved."""
import time
from live import scenario, Fail, Skip, lua_str, NAMES
from sets._lv import SONG, B, T, sleep, ss_undo
from sets.sync2f import cross

SETTLE = 17  # presence.HOLD is 15 s: a bandmate's edit to what someone changed in the last 15 s is put back by design


def needs_build(ctx):
    for w in ctx.on:
        if not ctx.do(w, "local band, dir = LV.lib(); return LV.out(reaper.file_exists(dir .. '/lib/marks.lua'))"):
            raise Skip(f"{NAMES[w]}'s StudioSync has no lib/marks.lua: needs this build (rt-sync3a)")
    ctx.cleanups.append(lambda: tidy(ctx))


def tidy(ctx):
    """The scenario's markers deleted (on the desktop: it goes to the others as any deletion) and the tempo back to 120, then quiet."""
    try:
        ctx.do("d", f"""
LV.block(P, "Remove marker", function()
  for i = reaper.CountProjectMarkers(P) - 1, 0, -1 do
    local _, _, _, _, name = reaper.EnumProjectMarkers3(P, i)
    if name:sub(1, {len(ctx.prefix)}) == {lua_str(ctx.prefix)} then reaper.DeleteProjectMarkerByIndex(P, i) end
  end
end)
LV.tempo_reset(P, 120)
return LV.out(true)""")
        time.sleep(8)
    except Exception as e:
        ctx.note(f"tidy: {e}")


def add_mark(ctx, w, short, pos, end=None):
    """A marker (or, with `end`, a region) named by the scenario's prefix, at `pos` s, as REAPER's "Insert marker" names its undo point."""
    rgn = end is not None
    return ctx.do(w, f"""LV.block(P, {lua_str('Insert region' if rgn else 'Insert marker')}, function()
  reaper.AddProjectMarker2(P, {'true' if rgn else 'false'}, {pos}, {end if rgn else pos}, {lua_str(T(ctx, short))}, -1, 0)
end)
return LV.out(true)""")


def marks(ctx, w):
    """The scenario's markers on w: { short name: { pos, end, qn, region, n (how many of that name) } }."""
    r = ctx.do(w, f"""local out = {{}}
for i = 0, reaper.CountProjectMarkers(P) - 1 do
  local _, rgn, pos, rend, name = reaper.EnumProjectMarkers3(P, i)
  if name:sub(1, {len(ctx.prefix)}) == {lua_str(ctx.prefix)} then
    local k = name:sub({len(ctx.prefix) + 1})
    local was = out[k]
    out[k] = {{ pos = pos, ["end"] = rend, qn = reaper.TimeMap2_timeToQN(P, pos), region = rgn, n = (was and was.n or 0) + 1 }}
  end
end
return LV.out(out)""")
    return r if isinstance(r, dict) else {}


def bpm(ctx, w):
    return ctx.do(w, "local m = LV.tempo_map(P); return LV.out(m[1] and m[1].bpm)")


def agree(ctx, what, fn, timeout=120):
    """Wait until fn(marks on w) holds on every computer of the run; -> the last reading."""
    last = {}

    def ok():
        nonlocal last
        last = {w: marks(ctx, w) for w in ctx.on}
        return all(fn(last[w], w) for w in ctx.on)
    try:
        ctx.wait(what, ok, timeout=timeout, every=3)
    except Fail:
        raise Fail(f"{what}: " + "; ".join(f"{NAMES[w]} {last.get(w)}" for w in ctx.on))
    return last


@scenario("a a marker added while the tempo changes", "rt-sync3a a", needs=("d", "x"))
def marker_vs_tempo(ctx):
    needs_build(ctx)
    undo = cross(ctx)
    ctx.do("x", "LV.tempo_reset(P, 100); return LV.out(true)")  # (LinuxBox, cut off: the first tempo to 100)
    add_mark(ctx, "d", "Hook", 20)  # (the desktop, at 120: quarter note 40)
    sleep(8)
    undo()
    got = agree(ctx, "the marker on both, on quarter note 40", lambda m, w: "Hook" in m and m["Hook"]["n"] == 1 and abs(m["Hook"]["qn"] - 40) < 1e-5)
    for w in ctx.on:
        ctx.check(abs((bpm(ctx, w) or 0) - 100) < 1e-9, f"{NAMES[w]}'s tempo is {bpm(ctx, w)}, not LinuxBox's 100 (the tempo change was lost)")
    ctx.note("Hook at " + ", ".join(f"{NAMES[w]} {got[w]['Hook']['pos']:.6f} s" for w in ctx.on) + "; tempo 100 on both")


@scenario("b markers added at once on both", "rt-sync3a b", needs=("d", "x"))
def markers_at_once(ctx):
    needs_build(ctx)
    ctx.at_once({
        "d": f"reaper.AddProjectMarker2(P, false, 24, 24, {lua_str(T(ctx, 'Desk'))}, -1, 0) return true",
        "x": f"reaper.AddProjectMarker2(P, false, 26, 26, {lua_str(T(ctx, 'Linux'))}, -1, 0) return true",
    })
    agree(ctx, "both markers, once each, on both", lambda m, w: m.get("Desk", {}).get("n") == 1 and m.get("Linux", {}).get("n") == 1)


@scenario("c a region renamed on one and moved on the other", "rt-sync3a c", needs=("d", "x"))
def rename_vs_move(ctx):
    needs_build(ctx)
    add_mark(ctx, "d", "R", 30, 34)
    agree(ctx, "the region on both", lambda m, w: m.get("R", {}).get("n") == 1)
    sleep(SETTLE)
    undo = cross(ctx)
    ctx.do("d", f"""local name = {lua_str(T(ctx, 'R'))}
for i = 0, reaper.CountProjectMarkers(P) - 1 do
  local _, rgn, pos, rend, n, num = reaper.EnumProjectMarkers3(P, i)
  if rgn and n == name then LV.block(P, "Edit region", function() reaper.SetProjectMarker4(P, num, true, pos, rend, {lua_str(T(ctx, 'R2'))}, 0, 0) end); break end
end
return LV.out(true)""")
    ctx.do("x", f"""local name = {lua_str(T(ctx, 'R'))}
for i = 0, reaper.CountProjectMarkers(P) - 1 do
  local _, rgn, pos, rend, n, num = reaper.EnumProjectMarkers3(P, i)
  if rgn and n == name then LV.block(P, "Move region", function() reaper.SetProjectMarker4(P, num, true, 36, 40, name, 0, 0) end); break end
end
return LV.out(true)""")
    sleep(8)
    undo()
    agree(ctx, "the region renamed R2 at 36-40 s, on both",
          lambda m, w: "R" not in m and m.get("R2", {}).get("n") == 1 and abs(m["R2"]["pos"] - 36) < 1e-5 and abs(m["R2"]["end"] - 40) < 1e-5)


@scenario("d StudioSync's Undo of a marker delete", "rt-sync3a d", needs=("d", "x"))
def undo_delete(ctx):
    needs_build(ctx)
    add_mark(ctx, "d", "U", 44)
    agree(ctx, "the marker on both", lambda m, w: m.get("U", {}).get("n") == 1)
    sleep(SETTLE)
    ctx.do("d", f"""local name = {lua_str(T(ctx, 'U'))}
for i = 0, reaper.CountProjectMarkers(P) - 1 do
  local _, rgn, _, _, n = reaper.EnumProjectMarkers3(P, i)
  if not rgn and n == name then LV.block(P, "Remove marker", function() reaper.DeleteProjectMarkerByIndex(P, i) end); break end
end
return LV.out(true)""")
    agree(ctx, "the marker gone on both", lambda m, w: "U" not in m)
    sleep(4)
    ss_undo(ctx, "d")
    agree(ctx, "the marker back at 44 s on both", lambda m, w: m.get("U", {}).get("n") == 1 and abs(m["U"]["pos"] - 44) < 1e-5)


@scenario("e updating sends nothing", "rt-sync3a e", needs=("d", "x"))
def updating_quiet(ctx):
    needs_build(ctx)
    for w in ctx.on:
        r = ctx.do(w, """local band = LV.lib(); local cfg, b = band.settings(), band.binding(P)
local mirror, marks = require('mirror'), require('marks')
local n, ids, recs, old = 0, 0, 0, 0
for _, x in ipairs(marks.read(P)) do
  n = n + 1
  if x.oid then ids = ids + 1; if x.oid:find('^K%-OLD') then old = old + 1 end; local _, h = mirror.known(P, x.oid); if h == x.hash then recs = recs + 1 end end
end
return LV.out({ n = n, ids = ids, recs = recs, old = old, converted = select(2, reaper.GetProjExtState(P, marks.SEC, 'converted')) })""")
        ctx.note(f"{NAMES[w]}: {r['n']} marker(s), {r['ids']} with an id ({r['old']} converted), {r['recs']} recorded as they read")
        ctx.check(r["converted"] == "1", f"{NAMES[w]} hasn't converted its markers")
        ctx.check(r["ids"] == r["n"] and r["recs"] == r["n"], f"{NAMES[w]}: a marker without an id or a record ({r})")
    since = int(time.time()) - 1
    sleep(60)  # (nobody edits: the looks that follow send nothing for any marker)
    sent = []
    for w, user in (("d", "James"), ("x", "LinuxBox")):
        evs = ctx.do(w, f"return LV.out(LV.events_since(SONG, {lua_str(user)}, {since}))")
        sent += [e["id"] for e in (evs or []) if e.get("obj") == "marker"]
    ctx.check(not sent, f"marker changes went out with nobody editing: {sent[:5]}")
    conv = ctx.do("d", """local band = LV.lib(); local cfg, b = band.settings(), band.binding(P)
local dir = require('sync').room_dir(cfg, b.song, b.room) .. '/events'; local per = {}
for _, f in ipairs(band.files(dir, '.json')) do local e = band.read_json(dir .. '/' .. f)
  if type(e) == 'table' and e.obj == 'marker' and type(e.oid) == 'string' and e.oid:find('^K%-OLD') and not e.base_ev then per[e.oid] = (per[e.oid] or 0) + 1 end end
local most = 0; for _, c in pairs(per) do if c > most then most = c end end
return LV.out(most)""")
    ctx.note(f"the room's conversions: at most {conv} first version(s) of one marker (one per computer that converted it at once)")
    ctx.check(conv <= 3, f"a converted marker has {conv} first versions: more than one per computer")
