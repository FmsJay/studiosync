"""rt-linkchecks 2.3: the colour try without Hold (docs/rt/rt-nohold.md, REAPER checks 2 and 3; the Mac's `B` colour suffix left out). The
bandmate (the laptop, else LinuxBox) tries a look through StudioSync's own colours module (colours.try_first around the colour change, as the
panel's buttons with "Try it on this computer first" ticked do; Keep and Put back are colours.keep / colours.put_back, the panel's buttons).
The desktop watches what arrives. Restart mid-try (check 3) can't Ctrl+S the song (live checks never save a project): it opens, in the trying
computer's song tab, a copy of the song's own file holding what a save mid-try would have held (the tried colours on the tracks and the
project's "colour try" note), with this REAPER's memory of the try gone, as a REAPER started again finds it. The copy is deleted after."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, names, add, order, sleep, B, USER
from sets._lk import SONG, setup, SETTLE, log_find, same_on

RED, GREEN, BLUE, GREY = (200, 40, 40), (40, 180, 60), (40, 80, 220), (120, 120, 120)


def _native(rgb):
    return f"(reaper.ColorToNative({rgb[0]}, {rgb[1]}, {rgb[2]}) | 0x1000000)"


def look(ctx, w):
    """{track short name: colour}, plus 'item' (the item on C1)."""
    r = ctx.do(w, f"""
local band = LV.lib(); local o = {{}}
for k = 0, reaper.CountTracks(P) - 1 do
  local t = reaper.GetTrack(P, k); local _, n = reaper.GetTrackName(t)
  if n:sub(1, #{lua_str(ctx.prefix)}) == {lua_str(ctx.prefix)} then
    o[n:sub(#{lua_str(ctx.prefix)} + 1)] = band.track_colour(t)
    local it = reaper.GetTrackMediaItem(t, 0); if it then o["item"] = reaper.GetMediaItemInfo_Value(it, "I_CUSTOMCOLOR") end
  end
end
return LV.out(o)""")
    return r if isinstance(r, dict) else {}


def native(ctx, w, rgb):
    return ctx.do(w, f"return LV.out({_native(rgb)})")


def _try_lua(ctx, c1, c2, it):
    return f"""
local band = LV.lib(); local colours = require("colours")
local t1, t2 = LV.track(P, {lua_str(T(ctx, 'C1'))}), LV.track(P, {lua_str(T(ctx, 'C2'))})
local item = reaper.GetTrackMediaItem(t1, 0)
LV.block(P, "Colour tracks", function()
  colours.try_first(P, function()
    band.set_track_colour(t1, {_native(c1)}); band.set_track_colour(t2, {_native(c2)})
    reaper.SetMediaItemInfo_Value(item, "I_CUSTOMCOLOR", {_native(it)})
  end)
end)
return LV.out(colours.trying(P))"""


def _song(ctx):
    add(ctx, "d", "C1", "C2")
    ctx.do("d", f"LV.midi_item(P, {lua_str(T(ctx, 'C1'))}, 2, 4) return LV.out(true)")
    ctx.quiet()
    sleep(5)


def _nothing_arrived(ctx, b, marks, before, secs=8):
    sleep(secs)
    now = look(ctx, "d")
    ctx.check(now == before, f"the desktop's colours changed during the try: {before} -> {now}")
    lines = [l for l in ctx.log_since("d", marks) if USER[b] in l and ctx.prefix.strip() in l]
    ctx.check(not lines, f"the desktop's log has {NAMES[b]}'s change on a test track: {[l[9:160] for l in lines][:3]}")


def _cleanup_try(ctx, b):
    def go():
        ctx.do(b, "local band = LV.lib(); local colours = require('colours'); if colours.trying(P) then colours.put_back(P) end; return LV.out(true)")
    return go


@scenario("k1 a try sends nothing; edits meanwhile go out; Keep sends the look", "rt-nohold 2", needs=("d",), wants=("l", "x"))
def try_keep(ctx):
    b = B(ctx)
    _song(ctx)
    ctx.cleanups.append(_cleanup_try(ctx, b))
    before = look(ctx, "d")
    ctx.note(f"before: {before}")
    marks = ctx.log_marks(["d", b])
    ctx.check(ctx.do(b, _try_lua(ctx, RED, GREEN, BLUE)), "colours.trying is false after try_first")
    tried = look(ctx, b)
    ctx.check(tried.get("C1") == native(ctx, b, RED) and tried.get("item") == native(ctx, b, BLUE), f"the try on {NAMES[b]}: {tried}")
    _nothing_arrived(ctx, b, marks, before)
    # while trying: move the item and rename a tried track; both arrive, the renamed track keeping its old colour on the desktop
    ctx.do(b, f"""local it = reaper.GetTrackMediaItem(LV.track(P, {lua_str(T(ctx, 'C1'))}), 0)
LV.block(P, "Move media items", function() reaper.SetMediaItemInfo_Value(it, "D_POSITION", 5) end)
LV.rename(P, {lua_str(T(ctx, 'C2'))}, {lua_str(T(ctx, 'C2r'))}) return LV.out(true)""")
    ctx.wait("the move and the rename on the desktop", lambda: order(ctx, "d") == ["C1", "C2r"] and ctx.state("d")["tracks"][0]["items"][0]["pos"] == 5, timeout=30, every=1)
    sleep(3)
    d = look(ctx, "d")
    ctx.check(d.get("C2r") == before.get("C2") and d.get("C1") == before.get("C1") and d.get("item") == before.get("item"),
              f"the edits carried the tried colours to the desktop: {d} (before {before})")
    ctx.note(f"edits arrived, colours as before on the desktop: {d}")
    # Keep: the look goes to everyone
    t0 = time.time()
    ctx.do(b, "local band = LV.lib(); require('colours').keep(P); return LV.out(true)")
    want = {"C1": native(ctx, "d", RED), "C2r": native(ctx, "d", GREEN), "item": native(ctx, "d", BLUE)}
    ctx.wait("the kept look on the desktop", lambda: look(ctx, "d") == want, timeout=20, every=0.3)
    ctx.note(f"the kept look on the desktop {time.time() - t0:.1f} s after Keep")


@scenario("k2 Put back: the colours return, nothing arrives", "rt-nohold 2", needs=("d",), wants=("l", "x"))
def try_put_back(ctx):
    b = B(ctx)
    _song(ctx)
    ctx.cleanups.append(_cleanup_try(ctx, b))
    before_b, before = look(ctx, b), look(ctx, "d")
    marks = ctx.log_marks(["d", b])
    ctx.check(ctx.do(b, _try_lua(ctx, GREEN, BLUE, RED)), "colours.trying is false after try_first")
    ctx.check(look(ctx, b) != before_b, "the try changed nothing on the bandmate")
    sleep(4)
    ctx.do(b, "local band = LV.lib(); require('colours').put_back(P); return LV.out(true)")
    ctx.check(look(ctx, b) == before_b, f"Put back left {look(ctx, b)} on {NAMES[b]} (before {before_b})")
    ctx.check(not ctx.do(b, "local band = LV.lib(); return LV.out(require('colours').trying(P) or reaper.GetExtState('BandSync', 'colour try ' .. tostring(P)) ~= '' or select(2, reaper.GetProjExtState(P, 'BandSync', 'colour try')) ~= '')"),
              "the try is still noted after Put back")
    _nothing_arrived(ctx, b, marks, before)
    ctx.check(log_find(ctx, b, marks, "the look you tried is put back"), "no 'the look you tried is put back' in the bandmate's log")


def _reopen_copy(ctx, b, with_try):
    """The song's own file plus the test tracks as they are now, opened in b's song tab (a REAPER started again on a file saved now); with_try:
    the try's project note in it and this REAPER's memory of the try gone. The song's own file is never written. -> (own, copy)."""
    r = ctx.do(b, f"""
local band = LV.lib()
local own; for i = 0, 99 do local q, fn = reaper.EnumProjects(i); if q == P then own = fn end end
if not own or own == "" then error("the song's tab has no file", 0) end
local note = select(2, reaper.GetProjExtState(P, "BandSync", "colour try"))
if note == "" and {"true" if with_try else "false"} then error("no colour try note in the project", 0) end
local h = assert(io.open(own, "rb")); local s = h:read("a"); h:close()
local chunks = {{}}
for k = 0, reaper.CountTracks(P) - 1 do
  local t = reaper.GetTrack(P, k); local _, n = reaper.GetTrackName(t)
  if n:sub(1, #{lua_str(ctx.prefix)}) == {lua_str(ctx.prefix)} then chunks[#chunks + 1] = select(2, reaper.GetTrackStateChunk(t, "", false)) end
end
local body = s:gsub("%s*>%s*$", "")
local copy = own:gsub("%.[Rr][Pp][Pp]$", "") .. ".lk-try.rpp"
local h2 = assert(io.open(copy, "wb")); h2:write(body .. "\\n" .. table.concat(chunks, "\\n") .. "\\n>\\n"); h2:close()
reaper.DeleteExtState("BandSync", "colour try " .. tostring(P), false); reaper.DeleteExtState("BandSync", "colour try data " .. tostring(P), false)
package.loaded.colours = nil -- (the hook's own memory of the try, as the panel's would be after a restart)
local np = LV.load_into(P, copy)
reaper.DeleteExtState("BandSync", "colour try " .. tostring(np), false); reaper.DeleteExtState("BandSync", "colour try data " .. tostring(np), false)
if {"true" if with_try else "false"} then reaper.SetProjExtState(np, "BandSync", "colour try", note) end
return LV.out({{ own, copy, #chunks }})""", timeout=60)
    own, copy, n = r
    ctx.note(f"opened a copy with {n} test track(s)" + (" as saved mid-try" if with_try else " (no try)") + f": {copy}")

    def home():
        ctx.raw(b, f"""local p = LV.proj(SONG)
if p then local fn; for i = 0, 99 do local q, f = reaper.EnumProjects(i); if q == p then fn = f end end
  if fn ~= {lua_str(own)} then LV.load_into(p, {lua_str(own)}) end end
os.remove({lua_str(copy)}) return LV.out(true)""")
    ctx.cleanups.append(home)
    return own, copy


@scenario("k3 REAPER stopped mid-try (a saved file): put back on opening, nothing sent", "rt-nohold 3", needs=("d",), wants=("l", "x"))
def restart_mid_try(ctx):
    b = B(ctx)
    _song(ctx)
    before_b, before = look(ctx, b), look(ctx, "d")
    marks = ctx.log_marks(["d", b])
    ctx.check(ctx.do(b, _try_lua(ctx, BLUE, RED, GREEN)), "colours.trying is false after try_first")
    sleep(4)
    # what a save mid-try holds: the song's own file plus the test tracks as they are now (tried colours) and the try's project note; then
    # opened in the tab with this REAPER's memory of the try gone (a REAPER started again). The song's own file is never written.
    own, copy = _reopen_copy(ctx, b, True)
    ctx.wait("the bandmate's log: put back on opening", lambda: log_find(ctx, b, marks, "a colour look was being tried when REAPER stopped"), timeout=60, every=1)
    line = log_find(ctx, b, marks, "a colour look was being tried when REAPER stopped")[0]
    ctx.note(f"{NAMES[b]}: {line[9:200]}")
    ctx.wait("the bandmate's colours as before the try", lambda: look(ctx, b) == before_b, timeout=20, every=1)
    sleep(6)
    ctx.check(look(ctx, "d") == before, f"the desktop's colours changed: {before} -> {look(ctx, 'd')}")
    sent = [l[9:160] for l in ctx.log_since("d", marks) if USER[b] in l and ctx.prefix.strip() in l]
    if sent:  # (the reopened copy's own re-send, the same with no try: k3b)
        ctx.note(f"the desktop's lines from the reopen (k3b has the same with no try): {sent[:3]}")
    ctx.check(ctx.do(b, "return LV.out(select(2, reaper.GetProjExtState(P, 'BandSync', 'colour try')) == '')"), "the project's colour try note is still there")


@scenario("k3b control: the same reopened copy with no try", "rt-nohold 3 (control)", needs=("d",), wants=("l", "x"))
def reopen_control(ctx):
    """k3 without the colour try: the same copy of the song's file with the test tracks, opened in the bandmate's tab. Whatever goes out here
    is the reopen's (the emulation's), not the colour try's."""
    b = B(ctx)
    _song(ctx)
    marks = ctx.log_marks(["d", b])
    before = look(ctx, "d")
    sleep(4)
    _reopen_copy(ctx, b, False)
    sleep(25)
    sent = [l[9:160] for l in ctx.log_since(b, marks) if "went to the others" in l]
    dl = [l[9:160] for l in ctx.log_since("d", marks) if USER[b] in l and ctx.prefix.strip() in l]
    ctx.note(f"{NAMES[b]} sent: {sent}; the desktop's lines: {dl[:4]}")
    ctx.note("finding: the reopened copy's test tracks went out again as new versions (base 0) with the band's own content" if sent else "nothing went out")
    ctx.check(look(ctx, "d") == before, "the re-sent versions changed the desktop's tracks")
