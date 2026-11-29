"""rt-linkchecks 2.5 and 2.6: signed studio files sent over the direct link first (docs/rt/rt-linkfirst.md, its 8 REAPER checks) and
rt-linkmove's checks not yet run (round 3's "the panel" reads the link's copies, round 6's B and C, and F's switch-off). LinuxBox's Syncthing
is paused (its REST API, inside the VM: James's OK for LinuxBox only) to prove the link carried a file, and always resumed after. Each
computer's stream trace (ExtState "stream trace") is on for the run and back to "" after. Needs the desktop and LinuxBox."""
import json, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, names, add, order, sleep, USER, x_syncthing
from sets._lk import SONG, setup, set_mode, in_mode, item, item_set_lua, log_find, mode_now, drop_claims

STUDIO = "local band = LV.lib(); local root = LV.studio_root(); local sid = tostring(band.info(root).id)\n"


def trace_on(ctx, ws):
    for w in ws:
        ctx.do(w, "reaper.SetExtState('BandSync', 'stream trace', '1', true) return LV.out(true)")
    ctx.cleanups.append(lambda: [ctx.do(w, "reaper.SetExtState('BandSync', 'stream trace', '', true) return LV.out(true)") for w in ws])


def trace_mark(ctx, w):
    return ctx.do(w, "local band = LV.lib(); local p = require('direct').trace_path(); local f = p ~= '' and io.open(p, 'rb'); local n = f and f:seek('end') or 0; if f then f:close() end; return LV.out(n)")


def trace_since(ctx, w, mark, find=None):
    return ctx.do(w, f"""local band = LV.lib(); local p = require('direct').trace_path(); local f = p ~= '' and io.open(p, 'rb')
if not f then return LV.out({{}}) end
local n = f:seek('end'); if n < {mark} then f:seek('set', 0) else f:seek('set', {mark}) end
local o = {{}}; for l in f:read('a'):gmatch('[^\\n]+') do if {('l:find(' + lua_str(find) + ', 1, true)') if find else 'true'} then o[#o + 1] = l:sub(1, 240) end end
f:close(); return LV.out(o)""")


def paused(ctx):
    """LinuxBox's Syncthing paused for the scenario (resumed after, whatever happens)."""
    ctx.cleanups.append(lambda: x_syncthing(False))
    if not x_syncthing(True):
        raise Fail("LinuxBox's Syncthing didn't take the pause (REST)")
    ctx.note("LinuxBox's Syncthing paused")
    sleep(2)


def _x_edit(ctx, short, pos):
    ctx.do("x", item_set_lua(ctx, short, {"D_POSITION": pos}, "Move media items").replace(" return true", " return LV.out(true)"))


def _put_back_or_out(ctx, short, pos, was, timeout=20):
    """After LinuxBox's move to `pos`: 'out' when it reached the desktop, 'back' when LinuxBox put it back to `was`."""
    end = time.time() + timeout
    while time.time() < end:
        if (item(ctx, "d", short) or {}).get("p") == pos:
            return "out"
        if (item(ctx, "x", short) or {}).get("p") == was:
            return "back"
        sleep(0.5)
    return f"neither in {timeout} s: desktop {item(ctx, 'd', short)}, LinuxBox {item(ctx, 'x', short)}"


# ---- rt-linkfirst ----

@scenario("s1 keys published", "rt-linkfirst 1", needs=("d", "x"), wants=("l",))
def keys_published(ctx):
    for w in ctx.on:
        r = ctx.do(w, STUDIO + """local signed = require("signed"); local cfg = band.settings()
local p = root .. "/_band/devices/" .. cfg.user:gsub("[^%w%-_ ]", "") .. ".json"
local d = band.read_json(p) or {}
return LV.out({ user = cfg.user, key = type(d.key) == "string" and #d.key or 0, sig = reaper.file_exists(p .. ".sig"), keyfile = signed.key_path() and reaper.file_exists(signed.key_path()) or false })""")
        ctx.note(f"{NAMES[w]}: {r}")
        ctx.check(r["key"] > 0 and r["sig"] and r["keyfile"], f"{NAMES[w]}: devices file key {r['key']}, .sig {r['sig']}, device-key {r['keyfile']}")


@scenario("s2 keys learnt", "rt-linkfirst 2", needs=("d", "x"), wants=("l",))
def keys_learnt(ctx):
    did = ctx.do("d", "local band = LV.lib(); return LV.out(require('services').my_device_id() or false)")
    ctx.check(did, "the desktop's Syncthing id isn't readable")
    for w in ctx.on:
        if w == "d":
            continue
        known = ctx.do(w, STUDIO + "return LV.out(require('signed').known_keys(root))")
        ctx.note(f"{NAMES[w]} knows {len(known or {})} computer key(s)")
        ctx.check(isinstance(known, dict) and did in known, f"{NAMES[w]}'s signed keys don't list the desktop's Syncthing id")


def _ab(ctx):
    add(ctx, "d", "A")
    ctx.do("d", f"LV.midi_item(P, {lua_str(T(ctx, 'A'))}, 2, 4) return LV.out(true)")
    ctx.quiet()
    sleep(5)


@scenario("s3-s5 grant and mode at once (LinuxBox's Syncthing paused); the record after", "rt-linkfirst 3, 4, 5, 8", needs=("d", "x"))
def grant_mode(ctx):
    admin = ctx.do("d", f"local band = LV.lib(); return LV.out(require('groups').may_manage(LV.studio_root(), {lua_str(USER['x'])}) and true or false)")
    if admin:
        raise Skip("LinuxBox is an admin of Smiley Studios: Admins only lets it edit anyway, so a grant can't be told from no grant")
    trace_on(ctx, ["d", "x"])
    _ab(ctx)
    marks = ctx.log_marks(["d", "x"])
    in_mode(ctx, "admins")
    ctx.cleanups.append(lambda: ctx.do("d", f"local band = LV.lib(); require('grants').set(band.settings(), SONG, 'main', {lua_str(USER['x'])}, false); return LV.out(true)"))
    paused(ctx)
    tm = trace_mark(ctx, "x")
    _x_edit(ctx, "A", 3)
    r = _put_back_or_out(ctx, "A", 3, 2)
    ctx.note(f"Admins only, no grant: LinuxBox's move -> {r}")
    ctx.check(r == "back", f"before the grant LinuxBox's edit should be put back: {r}")
    sleep(3)
    t0 = time.time()
    said = ctx.do("d", f"local band = LV.lib(); return LV.out(require('grants').set(band.settings(), SONG, 'main', {lua_str(USER['x'])}, true) or false)")
    ctx.note(f"grant: {said}")
    got = ctx.wait("the grant in LinuxBox's trace", lambda: trace_since(ctx, "x", tm, "/grants/"), timeout=10, every=0.3)
    ctx.note(f"LinuxBox's trace {time.time() - t0:.1f} s after the grant: {got[-1]}")
    ctx.check(any("signed in" in l for l in got), f"the grant wasn't taken on LinuxBox: {got[-3:]}")
    sleep(1)
    _x_edit(ctx, "A", 4)
    r = _put_back_or_out(ctx, "A", 4, 2)
    ctx.note(f"granted: LinuxBox's move -> {r} ({time.time() - t0:.1f} s after the grant, Syncthing paused)")
    ctx.check(r == "out", f"with the grant LinuxBox's edit should go out: {r}")
    # revoke the same way
    ctx.do("d", f"local band = LV.lib(); require('grants').set(band.settings(), SONG, 'main', {lua_str(USER['x'])}, false); return LV.out(true)")
    sleep(2)
    _x_edit(ctx, "A", 5)
    r = _put_back_or_out(ctx, "A", 5, 4)
    ctx.note(f"revoked: LinuxBox's move -> {r}")
    ctx.check(r == "back", f"after the revoke LinuxBox's edit should be put back: {r}")
    # mode at once: Admins only -> Open, Syncthing still paused
    tm = trace_mark(ctx, "x")
    t0 = time.time()
    ctx.do("d", "local band = LV.lib(); local cfg = band.settings(); require('sync').set_mode(cfg, SONG, 'main', 'everyone', cfg.user); return LV.out(true)")
    got = ctx.wait("the mode in LinuxBox's trace", lambda: [l for l in trace_since(ctx, "x", tm, "/mode.json") if "signed in" in l], timeout=10, every=0.3)
    ctx.note(f"mode.json taken on LinuxBox {time.time() - t0:.1f} s after the switch")
    sleep(1)
    _x_edit(ctx, "A", 6)
    r = _put_back_or_out(ctx, "A", 6, 4)
    ctx.note(f"Open: LinuxBox's move -> {r}")
    ctx.check(r == "out", f"after Open (Syncthing paused) LinuxBox's edit should go out: {r}")
    # the record: Syncthing resumed, the grants file and its signature arrive; no error
    x_syncthing(False)
    ctx.note("LinuxBox's Syncthing resumed")
    gpath = f"/{SONG}/rooms/main/grants/{USER['d']}.json"
    ctx.wait("the grants file and .sig in LinuxBox's folder", lambda: ctx.do("x", f"local r = LV.studio_root() .. {lua_str(gpath)}; return LV.out(reaper.file_exists(r) and reaper.file_exists(r .. '.sig'))"), timeout=180, every=3)
    sleep(3)
    for w in ("d", "x"):
        bad = [l[9:200] for l in ctx.log_since(w, marks) if "direct link, signed:" in l or "ERROR" in l]
        ctx.check(not bad, f"{NAMES[w]}'s log: {bad[:3]}")


@scenario("s8 no 'direct link, signed:' errors today", "rt-linkfirst 8", needs=("d", "x"), wants=("l",))
def signed_errors(ctx):
    for w in ctx.on:
        bad = ctx.do(w, "return LV.out(LV.log_tail(5, 'direct link, signed:'))")
        ctx.note(f"{NAMES[w]}: {len(bad)} line(s)" + (f": {bad[-1][:200]}" if bad else ""))
        ctx.check(not bad, f"{NAMES[w]}'s log today has 'direct link, signed:' lines: {bad[-2:]}")


# ---- rt-linkmove ----

@scenario("L3 the link's copies of a given claim and a grant (Syncthing paused)", "rt-linkmove round 3 'The panel' 2, 4", needs=("d", "x"))
def linked_copies(ctx):
    """The desktop gives LinuxBox's person a claim on a track (sync.give_claims, the panel's Give control of): with LinuxBox's Syncthing paused,
    LinuxBox's `linked files` ExtState lists it within seconds and the copy is under its direct/<studio>/.linked; nothing in its studio folder.
    A grant the same. Syncthing resumed: the lines leave `linked files` once the folder's files come. (The ImGui panel itself isn't read.)"""
    trace_on(ctx, ["d", "x"])
    add(ctx, "d", "G")
    ctx.quiet()
    ctx.cleanups.append(lambda: drop_claims(ctx))
    paused(ctx)
    ctx.cleanups.append(lambda: ctx.do("d", f"local band = LV.lib(); local sync = require('sync'); local cfg = band.settings(); local dir = sync.room_dir(cfg, SONG, 'main') .. '/claims'; local n = 0; local i = 0; reaper.EnumerateFiles(dir, -1); while true do local f = reaper.EnumerateFiles(dir, i); if not f then break end; i = i + 1; if f:find('^given%-' .. cfg.user:gsub('[^%w%-_ ]', '') .. '%-') then local g = band.read_json(dir .. '/' .. f); if g and type(g.tracks) == 'table' and g.tracks[1] and g.tracks[1]:sub(1, 3) == 'LV ' then os.remove(dir .. '/' .. f); os.remove(dir .. '/' .. f .. '.sig'); n = n + 1 end end end; return LV.out(n)"))
    t0 = time.time()
    r = ctx.do("d", f"local band = LV.lib(); local cfg = band.settings(); return LV.out(tostring((require('sync').give_claims(cfg, SONG, 'main', {lua_str(USER['x'])}, {{ {lua_str(T(ctx, 'G'))} }}, {{}}, {{}}))))")
    ctx.note(f"given: {r}")
    line = ctx.wait("the given claim in LinuxBox's linked files", lambda: [l for l in (ctx.do("x", "return LV.out(reaper.GetExtState('BandSync', 'linked files'))") or "").split("\n") if "/claims/given-" in l], timeout=15, every=0.3)
    ctx.note(f"in LinuxBox's linked files {time.time() - t0:.1f} s after: {line[0][-90:]}")
    rel = line[0].split("\t")[1]
    r = ctx.do("x", STUDIO + f"""local rel = {lua_str(rel)}
return LV.out({{ folder = reaper.file_exists(root .. '/' .. rel), linked = reaper.file_exists(band.home() .. '/direct/' .. sid .. '/.linked/' .. rel) }})""")
    ctx.note(f"LinuxBox: {r}")
    ctx.check(r["linked"] and not r["folder"], f"the copy should be under .linked and not in the folder: {r}")
    tg = time.time()
    who = None
    for w in ("x", "l"):  # (a grant to someone who isn't an admin: an admin's is refused, they edit anyway)
        if ctx.do("d", f"local band = LV.lib(); return LV.out(require('grants').set(band.settings(), SONG, 'main', {lua_str(USER[w])}, true) or false)"):
            who = USER[w]
            break
    if not who:
        raise Skip("everyone here is an admin of Smiley Studios: a grant is refused for each")
    ctx.cleanups.append(lambda: ctx.do("d", f"local band = LV.lib(); require('grants').set(band.settings(), SONG, 'main', {lua_str(who)}, false); return LV.out(true)"))
    ctx.note(f"granted {who}")
    ctx.wait("the grant in LinuxBox's linked files", lambda: "/grants/" in (ctx.do("x", "return LV.out(reaper.GetExtState('BandSync', 'linked files'))") or ""), timeout=15, every=0.3)
    ctx.note(f"the grant in LinuxBox's linked files {time.time() - tg:.1f} s after")
    x_syncthing(False)
    ctx.note("LinuxBox's Syncthing resumed")
    ctx.wait("the lines gone from linked files once the folder has the files",
             lambda: not any(k in (ctx.do("x", "return LV.out(reaper.GetExtState('BandSync', 'linked files'))") or "") for k in (rel, "/grants/")), timeout=240, every=5)
    r = ctx.do("x", STUDIO + f"return LV.out(reaper.file_exists(band.home() .. '/direct/' .. sid .. '/.linked/' .. {lua_str(rel)}))")
    ctx.check(not r, "the .linked copy is still there after the folder's file came")


@scenario("L6B a file over 32 KB in parts (Syncthing paused)", "rt-linkmove round 6 B", needs=("d", "x"))
def big_file(ctx):
    """The desktop writes the song's session.json over 32 KB (what Publish session writes, with 700 markers in it, written the way Publish
    writes it: band.write_json, so it's signed and queued for the link; the song tab isn't saved and gets no markers). LinuxBox (Syncthing
    paused) takes it in parts: `signed in` in its trace within seconds, its .linked copy the same size. The old session.json is written back
    after."""
    trace_on(ctx, ["d", "x"])
    paused(ctx)
    old = ctx.do("d", "local band = LV.lib(); local cfg = band.settings(); return LV.out(band.read_raw(band.session_path(cfg, SONG)) or false)")
    ctx.check(old, "the song has no session.json on the desktop")
    ctx.cleanups.append(lambda: ctx.do("d", f"local band = LV.lib(); local cfg = band.settings(); band.write_json(band.session_path(cfg, SONG), band.json_decode({lua_str(old)})); return LV.out(true)"))
    tm = trace_mark(ctx, "x")
    t0 = time.time()
    n = ctx.do("d", """local band = LV.lib(); local cfg = band.settings()
local s = band.read_json(band.session_path(cfg, SONG))
s.markers = {}
for i = 0, 699 do s.markers[#s.markers + 1] = { pos = i * 2, name = "lk marker " .. i, region = false, num = i + 1 } end
band.write_json(band.session_path(cfg, SONG), s)
return LV.out(#band.read_raw(band.session_path(cfg, SONG)))""")
    ctx.note(f"the desktop's session.json: {n} bytes")
    ctx.check(n > 32768, f"session.json is only {n} bytes")
    rel = f"{SONG}/session.json"
    got = ctx.wait("session.json in LinuxBox's trace", lambda: [l for l in trace_since(ctx, "x", tm, rel) if "signed in" in l or "not taken" in l], timeout=20, every=0.5)
    ctx.note(f"LinuxBox's trace {time.time() - t0:.1f} s after: {got[-1]}")
    ctx.check(any("signed in" in l for l in got), f"not taken: {got[-2:]}")
    size = ctx.do("x", STUDIO + f"local f = io.open(band.home() .. '/direct/' .. sid .. '/.linked/' .. {lua_str(rel)}, 'rb'); local n = f and f:seek('end') or 0; if f then f:close() end; return LV.out(n)")
    ctx.note(f"LinuxBox's .linked copy: {size} bytes")
    ctx.check(abs(size - n) <= 2, f"the .linked copy is {size} bytes, the desktop's file {n}")


@scenario("L6C driver.json over the link; one written for someone else isn't taken", "rt-linkmove round 6 C", needs=("d", "x", "l"))
def driver_file(ctx):
    """LinuxBox's Syncthing paused. The laptop takes control (sync.set_driver as Take control does): LinuxBox's trace `signed in
    .../driver.json`. Then the laptop writes the seat for the desktop's person: LinuxBox's trace says not taken (not from someone who may).
    The desktop takes the seat back itself after."""
    trace_on(ctx, ["d", "x"])
    was = ctx.do("d", "local band = LV.lib(); local cfg = band.settings(); return LV.out(require('sync').driver(cfg, SONG, 'main', band.read_json(band.session_path(cfg, SONG))) or false)")
    ctx.note(f"the driver before: {was}")
    ctx.cleanups.append(lambda: ctx.do("d", "local band = LV.lib(); local cfg = band.settings(); require('sync').set_driver(cfg, SONG, 'main', cfg.user); return LV.out(true)"))
    paused(ctx)
    tm = trace_mark(ctx, "x")
    t0 = time.time()
    ctx.do("l", "local band = LV.lib(); local cfg = band.settings(); local sync = require('sync'); local was = sync.driver(cfg, SONG, 'main'); sync.set_driver(cfg, SONG, 'main', cfg.user); sync.post(cfg, SONG, 'main', { type = 'driver', from = was, driver = cfg.user }); return LV.out(true)")
    rel = f"{SONG}/rooms/main/driver.json"
    got = ctx.wait("driver.json in LinuxBox's trace", lambda: [l for l in trace_since(ctx, "x", tm, rel)], timeout=15, every=0.3)
    ctx.note(f"LinuxBox's trace {time.time() - t0:.1f} s after the laptop took control: {got[-1]}")
    ctx.check(any("signed in" in l for l in got), f"the laptop's driver.json wasn't taken: {got[-2:]}")
    tm = trace_mark(ctx, "x")
    ctx.do("l", f"local band = LV.lib(); local cfg = band.settings(); require('sync').set_driver(cfg, SONG, 'main', {lua_str(USER['d'])}); return LV.out(true)")
    got = ctx.wait("the handed seat in LinuxBox's trace", lambda: [l for l in trace_since(ctx, "x", tm, rel)], timeout=15, every=0.3)
    ctx.note(f"LinuxBox's trace for the seat written for {USER['d']} by the laptop: {got[-1]}")
    ctx.check(any("not taken" in l and "may" in l for l in got), f"a driver.json written for someone else was taken: {got[-2:]}")


@scenario("L6F the need list switched off on LinuxBox", "rt-linkmove round 6 F", needs=("d", "x"))
def need_list_off(ctx):
    """The need list is on by default (905f000). ExtState "link need list" = "0" on LinuxBox: no `event catch-up` or `media want` from a need
    list in its trace after the next 30 s (then back to "")."""
    trace_on(ctx, ["x"])
    ctx.cleanups.append(lambda: ctx.do("x", "reaper.SetExtState('BandSync', 'link need list', '', true) return LV.out(true)"))
    ctx.do("x", "reaper.SetExtState('BandSync', 'link need list', '0', true) return LV.out(true)")
    sleep(30)
    tm = trace_mark(ctx, "x")
    add(ctx, "d", "N")
    ctx.quiet()
    sleep(60)
    lines = [l for l in trace_since(ctx, "x", tm) if "event catch-up" in l or "media want" in l]
    ctx.note(f"LinuxBox's trace in 60 s with the need list off: {len(lines)} catch-up/media-want line(s)" + (f": {lines[:2]}" if lines else ""))
    ctx.check(not lines, f"need-list lines with it off: {lines[:3]}")


# ---- rt-linkfirst 7: a member taken out (LinuxBox, James's OK of 11-28: unshare and reshare LinuxBox, Smiley test folder only) ----

def _st_devices(ctx, w, fid):
    """The device ids w's Syncthing shares the studio's folder with (`cli config folders <id> devices list`, from inside REAPER)."""
    out = ctx.raw(w, f"""local band = LV.lib(); local st = require("services").syncthing_path()
local exe = st:find(" ") and ('"' .. st .. '"') or st
return LV.out(reaper.ExecProcess(exe .. " cli config folders {fid} devices list", 15000))""")
    return [l.strip() for l in (out or "").splitlines()[1:] if l.strip()]


@scenario("s7 a member taken out, then invited back (LinuxBox)", "rt-linkfirst 7", needs=("d", "x"), wants=("l",))
def removal_back(ctx):
    """The desktop (the owner) takes LinuxBox out (removal.remove, the panel's Remove): the mark reaches the others over the link at once; after
    the minute each computer stops syncing with LinuxBox's (Autostart's removal.tick on the desktop and laptop; LinuxBox's Autostart is off, so
    this tool ticks its removal and joins as Autostart would) and the studio's secret changes; LinuxBox's trace never takes the new band.json.
    Then a new invitation brings it back ("back": its folder joined again), the mark goes, the folder is shared with it again, and Live sync
    reaches it. Ends with LinuxBox in Smiley Studios, its folder syncing."""
    ws = [w for w in ("d", "l", "x") if w in ctx.on]
    trace_on(ctx, ws)
    info = ctx.raw("d", STUDIO + "local r = require('removal'); return LV.out({ id = sid, dev = r.device_of(root, " + lua_str(USER["x"]) + ") or false })")
    fid, xdev = info["id"], info["dev"]
    ctx.check(xdev, "LinuxBox's device id isn't in its devices file")
    ctx.note(f"folder {fid}; LinuxBox's computer {xdev[:7]}")
    ctx.check(xdev in _st_devices(ctx, "d", fid), "LinuxBox isn't shared on the desktop to begin with")
    marks = {w: ctx.raw(w, "return LV.out(LV.log_mark())") for w in ws}
    tm = {w: trace_mark(ctx, w) for w in ws}
    t0 = time.time()
    mark = ctx.raw("d", STUDIO + f"return LV.out(band.read_json(root .. '/_band/removed/' .. {lua_str(USER['x'])} .. '.json') or false)")
    if mark:  # (a run stopped half-way: carried on from its mark)
        ctx.note(f"a removal mark was there already (at {mark.get('at')}): carried on from it")
        tm = {w: 0 for w in ws}
    else:
        r = ctx.raw("d", STUDIO + f"local ok, why = require('removal').remove(root, {lua_str(USER['x'])}, band.settings().user); return LV.out(ok and true or why)")
        ctx.check(r is True, f"removal.remove: {r}")
        mark = {"at": time.time()}
        for w in [w for w in ws if w != "d"]:
            got = ctx.wait(f"the mark in {NAMES[w]}'s trace", lambda w=w: [l for l in trace_since(ctx, w, tm[w], "_band/removed/") if "signed in" in l], timeout=20, every=0.5)
            ctx.note(f"{NAMES[w]} took the mark {time.time() - t0:.1f} s after it was written: {got[0][:120]}")
    # LinuxBox ticks its removal (as Autostart would) until it says it's out and its folder counts as old
    def x_out():
        ctx.raw("x", "local band = LV.lib(); reaper.DeleteExtState('BandSync', 'removal look', false); require('removal').tick(os.time()); return LV.out(true)")
        return ctx.raw("x", STUDIO + "return LV.out(require('groups').is_old(root) and true or false)")
    ctx.wait("LinuxBox told it's out (its folder old)", x_out, timeout=180, every=5)
    for w in [w for w in ("d", "l") if w in ws]:
        ctx.wait(f"{NAMES[w]} no longer shares the folder with LinuxBox", lambda w=w: xdev not in _st_devices(ctx, w, fid), timeout=180, every=5)
        said = [l[9:200] for l in ctx.raw(w, f"return LV.out(LV.log_since({marks[w]}))") if "is out of" in l or "password" in l]
        ctx.note(f"{NAMES[w]}: unshared {time.time() - t0:.0f} s after the mark; {said[:2]}")
    sleep(20)
    band_in = [l for l in trace_since(ctx, "x", tm["x"], "_band/band.json") if "signed in" in l and float(l.split()[0]) >= float(mark["at"]) - 10]
    ctx.note(f"LinuxBox's trace for band.json since the removal: {band_in[-2:] or 'nothing taken'}")
    ctx.check(not band_in, f"LinuxBox took a band.json over the link after it was taken out: {band_in[-2:]}")
    # back: a new invitation, pasted on LinuxBox
    tok = ctx.raw("d", STUDIO + "local t = require('joins').make(root, 'member'); return LV.out(t or false)")
    ctx.check(tok, "joins.make gave no invitation")
    r = ctx.raw("x", f"""local band = LV.lib(); local services = require("services"); local cfg = band.settings()
local code = services.parse_join({lua_str(tok)}); local root, how = services.join_band(cfg, code)
package.loaded.joins = nil; package.loaded.joinboot = nil
local sent = root and require("joins").request(root, code.invite)
return LV.out({{ root = root or false, how = how or false, sent = sent or false }})""", 60)
    ctx.note(f"LinuxBox pasted the invitation: {r}")
    ctx.check(r.get("root") and r.get("how") == "back", f"join_band: {r}")
    t1 = time.time()

    def x_in():
        ctx.raw("x", "local band = LV.lib(); require('joins').tick(os.time()); return LV.out(true)")
        return xdev in _st_devices(ctx, "d", fid)
    ctx.wait("the desktop sharing the folder with LinuxBox again", x_in, timeout=120, every=2)
    ctx.note(f"shared again on the desktop {time.time() - t1:.0f} s after the paste")
    ctx.wait("the removal mark gone", lambda: not ctx.raw("d", STUDIO + f"return LV.out(reaper.file_exists(root .. '/_band/removed/' .. {lua_str(USER['x'])} .. '.json'))"), timeout=60, every=2)
    # LinuxBox in Smiley Studios again, its folder syncing, Live sync reaching it
    def x_back():
        ctx.raw("x", "local band = LV.lib(); reaper.DeleteExtState('BandSync', 'removal look', false); require('removal').tick(os.time()); require('joins').tick(os.time()); return LV.out(true)")
        st = ctx.raw("x", STUDIO + "local w; for _, b in ipairs(band.bands()) do if b.root == root then w = b.waiting or false end end; return LV.out({ old = require('groups').is_old(root) and true or false, waiting = w })")
        return st if st.get("old") is False and st.get("waiting") is False else None
    ctx.wait("LinuxBox back in Smiley Studios (not old, not waiting)", x_back, timeout=180, every=5)
    from sets._lv import _x
    st = _x('K=$(grep -ho "<apikey>[^<]*" ~/.local/state/syncthing/config.xml ~/.config/syncthing/config.xml 2>/dev/null | head -1 | cut -c9-); '
            f'curl -s -H "X-API-Key: $K" "localhost:8384/rest/db/status?folder={fid}" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get(\'state\'), d.get(\'needFiles\'), d.get(\'errors\'))"').stdout.strip()
    ctx.note(f"LinuxBox's Syncthing for the folder: {st}")
    add_ok = None
    add(ctx, "d", "Back")
    try:
        ctx.wait("the desktop's new track on LinuxBox", lambda: order(ctx, "x") == ["Back"], timeout=120, every=2)
        add_ok = True
    except Fail:
        add_ok = False
    ctx.note("the desktop's new track reached LinuxBox" if add_ok else f"the desktop's new track didn't reach LinuxBox in 120 s: {order(ctx, 'x')}")
    if "l" in ws:
        ctx.note(f"the laptop shares the folder with LinuxBox again: {xdev in _st_devices(ctx, 'l', fid)}")
    ctx.check(add_ok, "Live sync doesn't reach LinuxBox after it came back")
