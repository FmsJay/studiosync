"""rt-webchecks 1: History playback on a real REAPER (docs/rt/rt-history2.md checks 1-6) through the web History page (headless Chrome, fake
devices, its sound muted; sets/_web.py). h5 and h6 are rt-c7's (docs/rt/rt-c7.md): Restore this… opens that version's row, and the tab
"Open this point in REAPER" opens is closed from the page. Listen renders the point in StudioSync's own hidden background REAPER (lib/bgrender.lua) and the
page plays it in the browser: "Play through REAPER" is unticked first, so nothing ever plays out of REAPER's output. The job's prep.lua and
job.rpp are read while it renders (they're deleted after). Single computer: `--on l --song "WC Checks"`."""
import json, pathlib, re, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import T, add, sleep, ss_undo
from sets._web import page, wsetup

SONG = "WC Checks"
setup = wsetup
EVID = pathlib.Path(__file__).resolve().parents[1] / "reports" / "shots"


def solo(ctx):
    return "l" if "l" in ctx.on else ctx.on[0]


def tempo(ctx, w):
    return [round(m["bpm"], 3) for m in ctx.do(w, "return LV.out(LV.tempo_map(P))")]


def markers(ctx, w):
    return ctx.do(w, """
local o, i = {}, 0
while true do
  local n, rgn, pos, rend, name = reaper.EnumProjectMarkers3(P, i)
  if n == 0 then break end
  if name:find("^WC ") then o[#o + 1] = { name = name, pos = math.floor(pos * 1000 + 0.5) / 1000, r = rgn } end
  i = i + 1
end
return LV.out(o)""")


def clear_marks(ctx, w):
    ctx.do(w, """
LV.block(P, "Remove markers (live check clean-up)", function()
  for i = reaper.CountProjectMarkers(P) - 1, 0, -1 do
    local _, rgn, _, _, name, num = reaper.EnumProjectMarkers3(P, i)
    if name:find("^WC ") then reaper.DeleteProjectMarker(P, num, rgn) end
  end
end)
return LV.out(true)""")


def add_marker(ctx, w, name, pos):
    ctx.do(w, f"LV.block(P, 'Insert marker', function() reaper.AddProjectMarker2(P, false, {pos}, 0, {lua_str(name)}, -1, 0) end) return LV.out(true)")


def jobs(ctx, w):
    """The background REAPER's preview jobs now: { dir: { rpp, prep } } (read while they render: tidied after)."""
    r = ctx.do(w, """
local band = LV.lib()
local tmp = require("bgrender").TMP
local o = {}
for _, d in ipairs(band.subdirs(tmp)) do
  if d:find("^hear%-") then
    local rpp, prep = band.read(tmp .. "/" .. d .. "/job.rpp"), band.read(tmp .. "/" .. d .. "/prep.lua")
    if rpp or prep then o[d] = { rpp = rpp and rpp:sub(1, 400000) or false, prep = prep and prep:sub(1, 400000) or false } end
  end
end
return LV.out(o)""", timeout=40)
    return r if isinstance(r, dict) else {}


def keep(name, text):
    EVID.mkdir(parents=True, exist_ok=True)
    p = EVID / f"{time.strftime('%Y%m%d-%H%M%S')}-{name}"
    p.write_text(text or "", encoding="utf-8")
    return p.name


def frames(p):
    """Every frame of the time lapse: [(index, t)] (moving the page's own range, as a person drags it)."""
    n = p.ev("() => Number(ssHistory.range.max)")
    out = []
    for i in range(n + 1):
        t = p.ev("(i) => { const r = ssHistory.range; r.value = String(i); r.dispatchEvent(new Event('input')); const q = ssHistory.point(); return q && q.t; }", i)
        out.append((i, t))
    return out


def go_point(p, i):
    return p.ev("(i) => { const r = ssHistory.range; r.value = String(i); r.dispatchEvent(new Event('input')); return ssHistory.point(); }", i)


def no_reaper_play(p):
    """'Play through REAPER' unticked (it plays out of REAPER's own output): the preview plays in this muted browser only."""
    p.ev("() => { try { localStorage.setItem('ss-hist-rp', '0'); } catch (e) {} const b = [...document.querySelectorAll('.hhopt input[type=checkbox]')]"
         ".find((x) => /Play through REAPER/.test(x.parentElement.textContent)); if (b && b.checked) b.click(); return !b || !b.checked; }")


def hh(p):
    return p.topic("hhear") or {}


def _story(ctx, w):
    """Takes and a marker at 120 bpm, then (after the point) a tempo change to 60, a track move and a marker more. -> (t_then, t_last)."""
    ctx.cleanups.append(lambda: (ctx.do(w, "LV.tempo_reset(P, 120) return LV.out(true)"), clear_marks(ctx, w)))
    clear_marks(ctx, w)
    ctx.do(w, "LV.tempo_reset(P, 120) return LV.out(true)")
    add(ctx, w, "Take", "Keys")
    ctx.do(w, f"LV.midi_item(P, {lua_str(T(ctx, 'Take'))}, 2.0, 2.0) return LV.out(true)")
    add_marker(ctx, w, "WC then", 4.0)
    ctx.quiet()
    sleep(4)
    t_then = ctx.do(w, "return LV.out(os.time())")  # (the computer's own clock, as History's times are: the laptop's ran 3 s behind the desktop's)
    sleep(4)
    ctx.do(w, "LV.tempo_reset(P, 60) return LV.out(true)")
    sleep(3)
    ctx.do(w, f"LV.move_tracks(P, {{{lua_str(T(ctx, 'Keys'))}}}, {lua_str(T(ctx, 'Take'))}) return LV.out(true)")
    add_marker(ctx, w, "WC now", 10.0)
    ctx.quiet()
    sleep(4)
    return t_then, time.time()


def read_all(ctx, p, since):
    """History read to its end (recall reads a long history a slice a tick: the time lapse grows meanwhile), its last frame at or after `since`."""
    t0 = time.time()
    state = "() => { const h = ssTabs.topics.hist; if (!h) return null; const f = h.frames || []; return { read: h.read, n: f.length, last: f.length ? f[f.length - 1].t : null }; }"
    try:
        h = p.wait("History read to the end", "(since) => { const h = ssTabs.topics.hist; if (!h || !h.read || !h.read.done || !(h.frames || []).length) return null;"
                   " const t = h.frames[h.frames.length - 1].t; return t >= since ? { got: h.read.got, of: h.read.of, frames: h.frames.length } : null; }", since, timeout=120)
    except Fail:
        raise Fail(f"History didn't read past {since:.0f} (its computer's clock) in 120 s: the topic says {p.ev(state)}")
    ctx.note(f"History read: {h} after {time.time() - t0:.0f} s")
    p.wait("the lapse's frames", "(n) => Number(ssHistory.range.max) >= n - 1", h["frames"], timeout=30)


@scenario("h1 Listen: the point's tempo map, markers and track order", "rt-history2 1, 3, 5, 6", needs=("l",))
def listen_then(ctx):
    w = solo(ctx)
    t_then, t_last = _story(ctx, w)
    ctx.check(tempo(ctx, w) == [60.0], f"the tempo isn't 60 now: {tempo(ctx, w)}")
    with page(ctx, w, "history/playback") as p:
        no_reaper_play(p)
        read_all(ctx, p, t_then + 2)  # (the tempo change went 4 s after t_then: History has read that far)
        fs = frames(p)
        # the last frame is the song now: as many lanes as REAPER has tracks (markers and regions, objects since rt-sync3a, made lanes of their own)
        go_point(p, len(fs) - 1)
        lanes = p.ev(r"() => +((document.querySelector('#history, body').innerText.match(/Tracks (\d+)/) || [])[1] || -1)")
        n = ctx.do(w, "return LV.out(reaper.CountTracks(P))")
        ctx.note(f"the last frame: Tracks {lanes}; REAPER has {n}")
        before = [i for i, t in fs if t and t <= t_then]
        ctx.check(before, f"no frame before the tempo change (t_then {t_then:.0f}; frames {fs[-6:]})")
        i = before[-1]
        pt = go_point(p, i)
        ctx.note(f"point: frame {i} of {len(fs) - 1} ({pt and pt.get('when')})")
        # check 6: the lapse's counts say the tempo map at each frame ("Tempo 120 bpm"; "A to B" is a map with several markers)
        words = {}
        for j, t in fs[i:]:
            go_point(p, j)
            words[j] = p.ev("() => document.body.innerText.match(/Tempo [0-9.]+( to [0-9.]+)? bpm/)?.[0] || ''")
        ctx.note(f"the lapse's tempo from the point on: {words}")
        ctx.check(words[i] == "Tempo 120 bpm", f"the point's frame doesn't say Tempo 120 bpm: {words[i]!r}")
        ctx.check(any(v == "Tempo 60 bpm" for v in words.values()), f"no frame after the point says Tempo 60 bpm: {words}")
        go_point(p, i)
        # Listen
        seen = {}
        p.pg.click(".hhbox button.hhlisten")
        end = time.time() + 240
        while time.time() < end:
            for d, j in jobs(ctx, w).items():
                if j.get("prep") and j.get("rpp"):
                    seen[d] = j
            s = (hh(p).get("then") or {})
            if s.get("state") in ("ready", "failed"):
                break
            time.sleep(0.7)
        s = hh(p).get("then") or {}
        ctx.note(f"the preview: {s.get('state')} {s.get('why') or ''} (tempo {s.get('tempo')}, length {s.get('len')} s)")
        ctx.check(s.get("state") == "ready", f"the preview wasn't made: {s}")
        ctx.check(seen, "the job's prep.lua and job.rpp weren't seen while it rendered")
        d, j = sorted(seen.items())[-1]
        ctx.note(f"job {d}: kept as {keep('hear-prep.lua', j['prep'])} and {keep('hear-job.rpp', j['rpp'])}")
        tl = re.search(r"^local TL, ME, AI = (.*)$", j["prep"], re.M)
        ctx.note(f"prep's TL: {(tl.group(1) if tl else '(none)')[:600]}")
        tlt = tl.group(1) if tl else ""
        ctx.check("120" in tlt, "the prep doesn't put the map then (120 bpm) in")
        rpp_marks = re.findall(r'^\s*MARKER \d+ \S+ "([^"]*)"', j["rpp"], re.M)
        # (the markers then come from the marker objects since rt-c2: the prep's list has WC then, not WC now, each with its number)
        tl_names = re.findall(r'\["name"\]="([^"]*)"', tlt)  # (histhear.lit's form)
        marks_then = "WC then" in tlt and "WC now" not in tlt
        ctx.note(f"markers in job.rpp (today's, replaced by prep): {rpp_marks}; in the prep's TL: {'WC then' in tlt}/{'WC now' in tlt} {tl_names}")
        # check 3: the track order then (Take above Keys) in the copy the background REAPER renders
        names = re.findall(r'^\s*NAME "?(LV [^"\n]*?)"?\s*$', j["rpp"], re.M)
        order = [n.replace(ctx.prefix, "") for n in names if n.startswith(ctx.prefix)]
        ctx.note(f"tracks in job.rpp: {order}")
        ctx.check(order == ["Take", "Keys"], f"the copy's track order isn't then's (Take, Keys): {order}")
        # check 5's half: the preview is served as audio/ogg (extension 1.0.34+), and plays in the page
        src = p.ev("() => { const a = [...document.querySelectorAll('.hhplayer audio')].find((x) => x.src); return a ? a.getAttribute('src') : null; }")
        ctx.check(src, "no preview in the page's player")
        ct = p.ev("(u) => fetch(u, { method: 'GET', headers: { Range: 'bytes=0-15' } }).then((r) => r.headers.get('content-type'))", src)
        ctx.note(f"api/file content-type: {ct}")
        ctx.check(ct and ct.startswith("audio/ogg"), f"the preview is served as {ct}, not audio/ogg")
        # check 6: Listen played: the lapse at the point, an orange playhead following the audio
        p.ev("() => { window.__ph = []; const o = ssHistory.playhead; ssHistory.playhead = (...a) => { window.__ph.push(a); return o(...a); }; }")
        played = p.ev("() => { const a = [...document.querySelectorAll('.hhplayer audio')].find((x) => x.src); a.muted = true; return a.play().then(() => true, (e) => String(e)); }")
        p.pg.wait_for_timeout(2500)
        ph = p.ev("() => window.__ph")
        ctx.note(f"audio play: {played}; playhead calls: {json.dumps(ph)[:300]}")
        ctx.check(played is True, f"the preview didn't play in the page: {played}")
        pos = [a[0] for a in ph if a and isinstance(a[0], (int, float))]
        ctx.check(len(pos) >= 3 and pos[-1] > pos[0], f"the playhead didn't follow the audio: {ph[:6]}")
        # (by time, not the frame's number: a rebuild of the lapse meanwhile can merge frames and renumber them. Still before the tempo change)
        now_pt = p.ev("() => ssHistory.point()")
        ctx.check(now_pt and now_pt.get("t") <= t_then, f"the lapse left the point when the preview played: {pt} -> {now_pt}")
        p.no_errors()
        ctx.check(lanes == n, f"the lapse's last frame has {lanes} lanes, REAPER {n} tracks (each marker or region a lane of its own?)")
        ctx.check(marks_then, f"the preview's markers aren't then's (WC then without WC now): TL {tl_names} (rt-c2: History's preview takes the marker objects then)")


# ---- rt-c7 ---------------------------------------------------------------------------------------------------------------------------------
PRE7 = """
local band = LV.lib()
local b = band.binding(P)
local cfg = band.for_tab(band.settings(), b)
local function docked() local id = reaper.NamedCommandLookup("_STUDIOSYNC_WEBUI_DOCK"); return id > 0 and reaper.GetToggleCommandState(id) == 1 end
local function nav() return band.json_decode(reaper.GetExtState("BandSync", "web nav")) or {} end
-- the tabs History's Open this point made (histhear.is_point), and whether one is in front
local function points()
  local o, i = { n = 0, front = false }, 0
  while true do
    local p, fn = reaper.EnumProjects(i)
    if not p then break end
    if require("histhear").is_point(fn) then o.n = o.n + 1; if p == reaper.EnumProjects(-1) then o.front = true end end
    i = i + 1
  end
  return o
end
"""
# A page that takes itself for REAPER's docked view (a stand-in WebView2 channel that goes nowhere): history.js opens a nav's version row only there
DOCKED = "window.chrome = window.chrome || {}; window.chrome.webview = { postMessage: () => {}, addEventListener: () => {} };"


@scenario("h5 Restore this… on the Project page opens that version's row in History > Versions", "rt-c7 1 (rt-onepanel1 'left')", needs=("l",))
def restore_row(ctx):
    w = solo(ctx)
    if not ctx.do(w, "return LV.out(reaper.StudioSync_WebUIDock ~= nil)"):
        raise Skip(f"{NAMES[w]}'s extension has no docked web view")
    was = ctx.do(w, PRE7 + "return LV.out(docked())")
    if not was:
        ctx.cleanups.append(lambda: ctx.do(w, "if reaper.StudioSync_WebUIDock then reaper.StudioSync_WebUIDock(0) end return LV.out(true)"))
    vs = ctx.do(w, PRE7 + "local o = {} for i, v in ipairs(require('recall').list(cfg, b.song, b.room)) do if i <= 3 then o[i] = v.file end end return LV.out(o)")
    if not vs:
        raise Skip("the test song has no saved versions yet")
    file = vs[-1]  # (not the newest: an open row that is the first one could be luck)
    with page(ctx, w, "history/versions") as p:
        p.pg.add_init_script(DOCKED)
        p.pg.goto(p.base + "?host=docked#history/changes", wait_until="domcontentloaded", timeout=30000)
        p.pg.wait_for_function("() => window.ssTabs && ssEnv.where === 'reaper'", timeout=30000)
        # (exactly what the Project page's { restore = file } does in Live sync's dawview.action; nothing is restored)
        said = ctx.do(w, PRE7 + f"return LV.out(require('dawview').action(P, cfg, b, {{ restore = {lua_str(file)} }}))")
        ctx.note(f"dawview said: {said!r}")
        ctx.wait("the nav names the version", lambda: (lambda x: isinstance(x, dict) and x.get("version") == file)(ctx.do(w, PRE7 + "return LV.out(nav())")), timeout=20, every=1)
        n = p.wait("the nav topic on the page", "(f) => { const n = ssTabs.topics.nav; return n && n.version === f ? n : null; }", file, timeout=20)
        ctx.check(n.get("page") == "history" and n.get("sub") == "versions", f"the nav: {n}")
        p.wait("History > Versions shown", "() => ssTabs.route() === 'history/versions'", timeout=20)
        row = p.wait("that version's row open", "() => { const h = [...document.querySelectorAll('.hversions .hchead')].find((x) => x.getAttribute('aria-expanded') === 'true');"
                     " return h ? h.textContent : null; }", timeout=30)
        label = ctx.do(w, PRE7 + f"for _, v in ipairs(require('recall').list(cfg, b.song, b.room)) do if v.file == {lua_str(file)} then return LV.out(v.label or v.file) end end return LV.out('')")
        ctx.note(f"open row: {row!r}; the version's label: {label!r}")
        ctx.check(label and label in row, f"the open row isn't {file} ({label!r}): {row!r}")
        ctx.check(p.ev("() => [...document.querySelectorAll('.hversions .hcopts button')].some((b) => b.textContent === 'Restore the whole project to here')"),
                  "the row's restores aren't shown under it")
        ctx.check(ctx.do(w, PRE7 + "return LV.out(docked())"), "the docked view didn't open")
        p.no_errors()


@scenario("h6 Open this point in REAPER, then Close this tab from the page", "rt-c7 2 (rt-ui3 'left')", needs=("l",))
def close_point(ctx):
    w = solo(ctx)
    # (whatever happens: no point tab left open, the song's tab back in front)
    ctx.cleanups.append(lambda: ctx.do(w, PRE7 + """
for _ = 1, 4 do
  local p, fn = reaper.EnumProjects(-1)
  if not require("histhear").is_point(fn) then break end
  require("histhear").close_point()
end
if P then reaper.SelectProjectInstance(P) end
return LV.out(points())"""))
    ctx.check(ctx.do(w, PRE7 + "return LV.out(points().n)") == 0, "a point's tab is open already")
    t_then, t_last = _story(ctx, w)
    with page(ctx, w, "history/playback") as p:
        no_reaper_play(p)
        read_all(ctx, p, t_then + 2)
        fs = frames(p)
        before = [i for i, t in fs if t and t <= t_then]
        ctx.check(before, "no frame before the tempo change")
        go_point(p, before[-1])
        p.pg.click(".hhopts button:has-text('Open this point in REAPER')")
        ctx.wait("the point's tab in front", lambda: (ctx.do(w, PRE7 + "return LV.out(points())") or {}).get("front"), timeout=60, every=1)
        ctx.check(ctx.do(w, PRE7 + "return LV.out(band.binding(reaper.EnumProjects(-1)) == nil)"), "the point's tab has a studio binding")
        # Autostart answers now (no studio project in front): the Studio tab says what the tab is, with Close this tab and no Share
        p.wait("the env topic says a point is in front", "() => { const e = ssTabs.topics.env; return e && e.front && e.front.point; }", timeout=30)
        p.go("studio/overview")
        bar = p.wait("Close this tab", "() => { const b = document.querySelector('.hshare'); return b && !b.hidden && b.querySelector('.hclosept') ? b.textContent : null; }", timeout=30)
        ctx.note(f"the bar: {bar!r}")
        ctx.check("point from History" in bar and "Share with" not in bar, f"the bar: {bar!r}")
        p.pg.click(".hshare .hclosept")
        ctx.wait("the point's tab closed", lambda: ctx.do(w, PRE7 + "return LV.out(points().n)") == 0, timeout=30, every=1)
        st = ctx.do(w, PRE7 + "return LV.out({ front = reaper.EnumProjects(-1) == P, live = LV.live_running(P) })")
        ctx.note(f"after Close: {st}")
        ctx.check(st["live"], f"the song's Live sync stopped: {st}")
        p.no_errors()


@scenario("h4 Restore this point: the tempo map comes back; Undo", "rt-history2 4", needs=("l",))
def restore_then(ctx):
    w = solo(ctx)
    t_then, t_last = _story(ctx, w)
    # (rt-c2: a marker renamed since the point comes back renamed as it was: before, the Restore's plan left marker objects out, histhear.settle)
    ctx.do(w, """for i = 0, reaper.CountProjectMarkers(P) - 1 do
  local _, rgn, pos, rend, name, num = reaper.EnumProjectMarkers3(P, i)
  if not rgn and name == "WC then" then LV.block(P, "Edit marker", function() reaper.SetProjectMarker4(P, num, false, pos, rend, "WC renamed", 0, 0) end); break end
end
return LV.out(true)""")
    ctx.quiet()
    sleep(3)
    with page(ctx, w, "history/playback") as p:
        no_reaper_play(p)
        read_all(ctx, p, t_then + 2)  # (the tempo change went 4 s after t_then: History has read that far)
        fs = frames(p)
        before = [i for i, t in fs if t and t <= t_then]
        ctx.check(before, "no frame before the tempo change")
        go_point(p, before[-1])
        p.pg.click(".hhrestore summary")
        p.pg.locator(".hhrestore label:has-text('The whole project') input").check()
        p.pg.click(".hhrestore button:has-text('Check what changes')")
        words = p.wait("the Restore's words", "() => { const a = document.querySelector('.hhask'); return a && !a.hidden ? a.querySelector('p').textContent : null; }", timeout=30)
        ctx.note(f"the page asks: {words[:300]!r}")
        ctx.check("tempo map" in words, f"the words don't mention the tempo map: {words}")
        p.pg.click(".hhask button.hhyes")
        ctx.wait("the tempo back to 120", lambda: tempo(ctx, w) == [120.0], timeout=40, every=1)
        ms = [m["name"] for m in markers(ctx, w)]
        ctx.note(f"after the Restore: tempo {tempo(ctx, w)}, markers {ms}, said {(hh(p).get('said') or '')[:200]!r}")
        ctx.check(ms == ["WC then"], f"the markers aren't then's (WC then, renamed WC renamed since, back as it was; WC now gone): {ms}")
        ctx.quiet()
        sleep(3)
        # "Undo this change" on the Restore's row in History > Changes (one act: the map comes back with it)
        p.go("history/changes")
        p.wait("the changes", "() => document.querySelectorAll('.hclist .hcrow').length > 0", timeout=60)
        rows = p.ev("() => [...document.querySelectorAll('.hclist .hchead')].slice(0, 4).map((h) => h.textContent)")
        ctx.note(f"newest changes: {rows}")
        p.pg.locator(".hclist .hchead").first.click()
        p.wait("Undo this change enabled", "() => { const b = [...document.querySelectorAll('.hcopts button')].find((x) => x.textContent === 'Undo this change'); return b && !b.disabled; }", timeout=20)
        p.pg.click(".hcopts button:has-text('Undo this change')")
        words2 = p.wait("the Undo's words", "() => { const a = document.querySelector('.hcask'); return a && !a.hidden ? a.textContent : null; }", timeout=30)
        ctx.note(f"the page asks: {words2[:300]!r}")
        marks = ctx.log_marks([w])
        p.pg.locator(".hcask button").first.click()
        try:
            ctx.wait("Undo this change brings today's tempo back", lambda: tempo(ctx, w) == [60.0], timeout=40, every=1)
        except Fail:
            raise Fail(f"Undo this change on the Restore: tempo {tempo(ctx, w)} (want [60]); log: {[l[9:200] for l in ctx.log_since(w, marks)][-6:]}")
        ctx.note(f"after Undo this change: tempo {tempo(ctx, w)}, markers {[m['name'] for m in markers(ctx, w)]}")
        p.no_errors()
