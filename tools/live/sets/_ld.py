"""Shared pieces for the rt-livechk sets (ld1-ld4: docs/rt/remaining-2026-11-29.md L1-L4, docs/rt/rt-livechk.md): a scenario that runs
without the song open, the log read outside the song, and Mute me / Deafen checked as lkrt's quiet() does."""
import time
from live import lua_str, NAMES, NoAnswer
from sets._web import wsetup

NO_SONG = set()  # scenario prefixes ("LV a0lobby...") whose setup is skipped: they run with the song closed somewhere


def setup(ctx):
    """wsetup (the song open everywhere, Live sync running, Open room, live audio muted and deafened), except for NO_SONG scenarios, which
    only check live audio is muted and deafened everywhere (they never open the song)."""
    if any(ctx.prefix.startswith(p) for p in NO_SONG):
        for w in ctx.on:
            r = ctx.raw(w, 'return LV.out(reaper.GetExtState("BandSync", "live audio mute") == "1" and reaper.GetExtState("BandSync", "live audio deaf") == "1")')
            if not r:
                raise NoAnswer(f"{NAMES[w]}: live audio isn't muted and deafened: refusing to run")
        return
    wsetup(ctx)
    must_be_quiet(ctx, "at the start")


def no_song(prefix):
    NO_SONG.add(prefix)


def quiet(ctx, ws=None):
    """Mute me and Deafen on every computer: True when both already were everywhere; put back on (and said) where not (lkrt's quiet)."""
    good = True
    for w in ws or ctx.on:
        r = ctx.raw(w, """
local m, d = reaper.GetExtState("BandSync", "live audio mute") == "1", reaper.GetExtState("BandSync", "live audio deaf") == "1"
if not (m and d) then
  reaper.SetExtState("BandSync", "live audio deaf", "1", true); reaper.SetExtState("BandSync", "live audio mute", "1", true)
  LV.lib(); pcall(require("liveaudio").apply)
end
return LV.out({ m = m, d = d })""")
        if not (r["m"] and r["d"]):
            good = False
            ctx.note(f"{NAMES[w]}: Mute me {r['m']}, Deafen {r['d']}: both put back on")
    return good


def must_be_quiet(ctx, when, ws=None):
    ctx.check(quiet(ctx, ws), f"Mute me / Deafen weren't both on everywhere {when} (put back on)")


def rmark(ctx, w):
    return ctx.raw(w, "return LV.out(LV.log_mark())")


def rsince(ctx, w, mark, find=None):
    return ctx.raw(w, f"return LV.out(LV.log_since({mark}, {lua_str(find) if find else 'nil'}))") or []


PRE = """
local band = LV.lib()
local b = band.binding(P)
local cfg = band.for_tab(band.settings(), b)
"""


def lv(ctx, w, body, timeout=30):
    """Lua in the song's tab with band, b (its binding) and cfg (the tab's settings) set, as lkrt's lv."""
    return ctx.do(w, PRE + body, timeout)


def until(ctx, what, fn, timeout=60, every=2.0):
    return ctx.wait(what, fn, timeout=timeout, every=every)


# ---- a person's computers (lib/persons.lua): the desktop and the laptop as one, for a scenario, then apart again ----

def computers(ctx, w):
    return ctx.raw(w, "local band = LV.lib(); return LV.out(require('persons').computers(LV.studio_root(), band.settings().user))")


def state_of(ctx, w, user):
    for c in computers(ctx, w) or []:
        if c.get("user") == user:
            return c.get("state")
    return None


def mine_too(ctx, w, user, on):
    """Home's "Mine too" / "Not mine" for `user` on w (persons.set, what webhome's action calls). -> its words."""
    return ctx.raw(w, f"local band = LV.lib(); local r, why = require('persons').set(LV.studio_root(), {lua_str(user)}, {'true' if on else 'false'}); return LV.out(r or ('refused: ' .. tostring(why)))")


def fold(ctx, a="d", z="l"):
    """a's and z's computers folded (each says the other is theirs); unfolded again by a registered clean-up, back to what each listed before.
    -> True once both read "yours"."""
    from sets._lv import USER
    before = {w: ctx.raw(w, "local band = LV.lib(); return LV.out(band.ext_json(band.SECTION, 'my computers') or {})") for w in (a, z)}

    def undo():
        for w in (a, z):
            ctx.raw(w, f"""local band = LV.lib()
band.set_ext_json(band.SECTION, 'my computers', {to_lua(before[w])}, true)
reaper.SetExtState(band.SECTION, require('removal').PUBLISH_KEY, '0', false); require('persons').forget()
return LV.out(true)""")
        ctx.note("the computers' own lists put back as they were (" + ", ".join(f"{NAMES[w]}: {len(before[w])} id(s)" for w in (a, z)) + ")")
    ctx.cleanups.append(undo)
    ctx.note(f"{NAMES[a]}: " + str(mine_too(ctx, a, USER[z], True)))
    ctx.note(f"{NAMES[z]}: " + str(mine_too(ctx, z, USER[a], True)))
    t0 = time.time()
    until(ctx, f"{NAMES[a]} and {NAMES[z]} to read each other as yours", lambda: state_of(ctx, a, USER[z]) == "yours" and state_of(ctx, z, USER[a]) == "yours",
          timeout=150, every=3)
    ctx.note(f"folded: both read 'yours' {time.time() - t0:.0f} s after the second Mine too")
    return True


def to_lua(v):
    if isinstance(v, list):
        return "{" + ",".join(to_lua(x) for x in v) + "}"
    if isinstance(v, dict):
        return "{" + ",".join(f"[ {lua_str(k)} ]={to_lua(x)}" for k, x in v.items()) + "}" if v else "{}"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    return lua_str(str(v))
