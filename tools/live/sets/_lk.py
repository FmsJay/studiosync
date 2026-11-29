"""Shared pieces for the rt-linkchecks sets (lkmerge, lkclaims, lkcolour, lklink, lkhub, lkjoin): the scratch song "LK Checks", room
modes, claims, the put-back bar, MIDI notes and item settings read and written as a person's edits."""
import json, time
from live import lua_str, Fail, Skip, NoAnswer, NAMES
from sets._lv import T, names, USER, sleep, B
from sets._web import wsetup

SONG = "LK Checks"  # this batch's own scratch song in Smiley Studios (never "LV Checks" or "WC Checks")


def setup(ctx):
    """wsetup, then the test studio made current on each computer (as live.py song does): these sets read band.settings(), and a closed test
    song leaves the desktop in Chilio's studio."""
    wsetup(ctx)
    for w in ctx.on:
        ctx.raw(w, "LV.use_studio() return LV.out(true)")


SETTLE = 17  # past presence.HOLD's old 15 s (it is 3 s since rt-merge): a margin before a bandmate edits what you just changed


def mode_now(ctx, w):
    return ctx.do(w, "local band = LV.lib(); return LV.out(require('sync').mode(band.settings(), SONG, 'main'))")


def set_mode(ctx, m, wait_on=None):
    """The room's mode, written by the desktop (the studio's owner) as the panel's Who controls does (sync.set_mode: signed, over the link).
    Then waits until every computer in `wait_on` reads it. 'open' is Claims, 'everyone' is Open, 'driver', 'admins'."""
    ctx.do("d", f"local band = LV.lib(); local cfg = band.settings(); require('sync').set_mode(cfg, SONG, 'main', {lua_str(m)}, cfg.user); return LV.out(true)")
    for w in (wait_on or ctx.on):
        ctx.wait(f"{NAMES[w]} to read the room as {m}", lambda w=w: mode_now(ctx, w) == m, timeout=90, every=2)


def in_mode(ctx, m):
    """The room in mode m for this scenario; back to Open, and this scenario's claims let go on every computer, afterwards."""
    ctx.cleanups.append(lambda: drop_claims(ctx))
    ctx.cleanups.append(lambda: set_mode(ctx, "everyone", []))
    set_mode(ctx, m)


def drop_claims(ctx):
    """Every claim on a test track ("LV ...") let go in each computer's own claims file (auto-claims included)."""
    for w in ctx.on:
        try:
            ctx.do(w, """
local band = LV.lib(); local sync = require("sync"); local cfg = band.settings()
local c = sync.my_claims(cfg, SONG, "main"); if not c then return LV.out(false) end
local keep, n = {}, 0
for _, t in ipairs(c.tracks or {}) do if t:sub(1, 3) == "LV " then n = n + 1 else keep[#keep + 1] = t end end
if n > 0 then c.tracks = keep; sync.set_claims(cfg, SONG, "main", c) end
return LV.out(n)""")
        except Exception as e:
            ctx.note(f"claims clean-up on {NAMES[w]}: {e}")


def claim(ctx, w, shorts, on=True):
    return ctx.do(w, f"return LV.out(LV.claim(SONG, {names(ctx, *shorts)}, {'true' if on else 'false'}))")


def owner_of(ctx, w, short):
    """Whose the track is by w's files (sync.authority), or None."""
    return ctx.do(w, f"""local band = LV.lib(); local sync = require('sync'); local cfg = band.settings()
local can, who = sync.authority(cfg, SONG, 'main', band.read_json(band.session_path(cfg, SONG)))
local n = {lua_str(T(ctx, short))}
return LV.out(who.is_claimed(n) and who.owner_of(n) or false)""") or None


# ---- the claim asks (lib/claimask.lua): what the panel's bar and the web page's Who's here show ----

def incoming(ctx, w):
    """Asks waiting on w's person: [{id, from, what, till}] (claimask.model, as Live sync publishes it for the panel)."""
    r = ctx.do(w, "local band = LV.lib(); return LV.out(band.ext_json(band.SECTION, 'claim asks ' .. tostring(P)) or {})")
    return (r or {}).get("incoming") or [] if isinstance(r, dict) else []


def waiting(ctx, w):
    r = ctx.do(w, "local band = LV.lib(); return LV.out(band.ext_json(band.SECTION, 'claim asks ' .. tostring(P)) or {})")
    return (r or {}).get("waiting") or [] if isinstance(r, dict) else []


def bar_answer(ctx, w, ask_id, release):
    """The panel's Release / Keep on an ask (claimask.bar writes exactly this ExtState; Live sync's tick carries it out)."""
    return ctx.do(w, f"local band = LV.lib(); reaper.SetExtState(band.SECTION, 'claim answer ' .. tostring(P), band.json_encode({{ id = {lua_str(ask_id)}, yes = {'true' if release else 'false'} }}), false); return LV.out(true)")


# ---- the put-back bar (sync.put_back's ExtState) ----

def put_back(ctx, w):
    """w's put-back bar: {text, n, at, mine, claim} or {}."""
    r = ctx.do(w, "local band = LV.lib(); return LV.out(band.ext_json(band.SECTION, 'put back') or {})")
    return r if isinstance(r, dict) else {}


def use_mine(ctx, w):
    """The put-back bar's Use mine, as the panel calls it (mirror.use_mine with the bar's list and the room's authority)."""
    return ctx.do(w, """
local band = LV.lib(); local sync = require("sync"); local cfg = band.settings()
local pb = band.ext_json(band.SECTION, "put back") or {}
if type(pb.mine) ~= "table" or #pb.mine == 0 then return LV.out("no Use mine on the bar") end
local can, who = sync.authority(cfg, SONG, "main", band.read_json(band.session_path(cfg, SONG)))
local r = require("mirror").use_mine(P, cfg, SONG, "main", pb.mine, { can = can, mode = who.mode, driver = who.driver, is_claimed = who.is_claimed })
return LV.out(tostring(r))""", timeout=40)


# ---- MIDI notes and item settings ----

def notes(ctx, w, short, i=0):
    """[(pitch, vel, start ppq, end ppq)] of the track's item i's notes, sorted."""
    r = ctx.do(w, f"""
local t = LV.track(P, {lua_str(T(ctx, short))}); local it = t and reaper.GetTrackMediaItem(t, {i}); local tk = it and reaper.GetActiveTake(it)
if not tk then return LV.out(false) end
local o = {{}}
local _, n = reaper.MIDI_CountEvts(tk)
for k = 0, n - 1 do local _, _, _, s, e, _, p, v = reaper.MIDI_GetNote(tk, k); o[#o + 1] = {{ p, v, math.floor(s + 0.5), math.floor(e + 0.5) }} end
return LV.out(o)""")
    return sorted(tuple(x) for x in r) if isinstance(r, list) else None


def takes(ctx, w, short, i=0):
    return ctx.do(w, f"local t = LV.track(P, {lua_str(T(ctx, short))}); local it = t and reaper.GetTrackMediaItem(t, {i}); return LV.out(it and reaper.CountTakes(it) or -1)")


def add_note_lua(ctx, short, pitch, s=0, e=480, vel=96):
    return (f"local t = LV.track(P, {lua_str(T(ctx, short))}); local tk = reaper.GetActiveTake(reaper.GetTrackMediaItem(t, 0))\n"
            f"LV.block(P, 'Insert note', function() reaper.MIDI_InsertNote(tk, false, false, {s}, {e}, 0, {pitch}, {vel}, false) end) return true")


def note_vel_lua(ctx, short, pitch, vel):
    return (f"local t = LV.track(P, {lua_str(T(ctx, short))}); local tk = reaper.GetActiveTake(reaper.GetTrackMediaItem(t, 0))\n"
            "local _, n = reaper.MIDI_CountEvts(tk)\n"
            f"LV.block(P, 'Note velocity', function() for k = 0, n - 1 do local _, _, _, _, _, _, p = reaper.MIDI_GetNote(tk, k); "
            f"if p == {pitch} then reaper.MIDI_SetNote(tk, k, nil, nil, nil, nil, nil, nil, {vel}, false) end end end) return true")


def item(ctx, w, short, i=0):
    """{p, l, v (item volume), m, n (items on the track), name} or False."""
    return ctx.do(w, f"""
local t = LV.track(P, {lua_str(T(ctx, short))}); local it = t and reaper.GetTrackMediaItem(t, {i})
if not it then return LV.out(false) end
local function r(x) return math.floor(x * 10000 + 0.5) / 10000 end
return LV.out({{ p = r(reaper.GetMediaItemInfo_Value(it, "D_POSITION")), l = r(reaper.GetMediaItemInfo_Value(it, "D_LENGTH")),
  v = r(reaper.GetMediaItemInfo_Value(it, "D_VOL")), m = reaper.GetMediaItemInfo_Value(it, "B_MUTE"), n = reaper.CountTrackMediaItems(t) }})""")


def item_set_lua(ctx, short, props, label="Item properties"):
    sets = "; ".join(f"reaper.SetMediaItemInfo_Value(it, '{k}', {v})" for k, v in props.items())
    return (f"local t = LV.track(P, {lua_str(T(ctx, short))}); local it = reaper.GetTrackMediaItem(t, 0)\n"
            f"LV.block(P, {lua_str(label)}, function() {sets} end) return true")


def track_vol(ctx, w, short):
    return ctx.do(w, f"local t = LV.track(P, {lua_str(T(ctx, short))}); return LV.out(t and math.floor(reaper.GetMediaTrackInfo_Value(t, 'D_VOL') * 10000 + 0.5) / 10000 or false)")


def log_find(ctx, w, marks, text):
    return [l for l in ctx.log_since(w, marks) if text in l]


def both(ctx, fn, ws=None):
    """fn(w) on each computer -> {w: value}."""
    return {w: fn(w) for w in (ws or ctx.on)}


def same_on(ctx, fn, what, timeout=40, ws=None):
    """Wait until fn(w) is truthy and equal on every computer: -> the value."""
    def ok():
        v = both(ctx, fn, ws)
        vals = list(v.values())
        return vals[0] if vals[0] and all(x == vals[0] for x in vals) else None
    try:
        return ctx.wait(what, ok, timeout=timeout, every=1)
    except Fail:
        raise Fail(f"{what}: " + "; ".join(f"{NAMES[w]} {x}" for w, x in both(ctx, fn, ws).items()))
