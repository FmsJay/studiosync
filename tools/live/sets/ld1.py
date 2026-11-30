"""L1 Loading and opening (docs/rt/remaining-2026-11-29.md L1; docs/rt/rt-setup.md "REAPER re-checks" 1-3, 5-8, 10), on "LV Checks".

  a0  studios with no project open: LinuxBox with no studio tab, its own web page is the lobby: Your studios listed, Smiley's projects
      shown, nothing opened by looking (rt-setup 10, now the web lobby).
  a1  the load guard's premise on a big project (tools/bigproject.lua's, 150 tracks / 520 JS plug-ins / 4,000 items, in a tab of its own on
      LinuxBox, never a studio song): REAPER says it's loading (GetCurrentProjectInLoadSave) to a defer loop while the load runs; the tab is
      closed without saving (rt-setup 1, second half).
  a2  reload under Live sync: the desktop adds tracks with MIDI items; the bandmate's tab is loaded again from its own file (which never had
      them: never saved), with an edit fired straight after the load, before the tab settles. The log says it was loaded again; no deletion
      goes out from it; the tracks come back to it and the edit reaches everyone (rt-setup 1 first half, 2).
  a3  REAPER's start with three studio tabs: couldn't automate (it needs a REAPER restart, which this set may not do).
  a4  peak builder with the audio device closed: the laptop (its device closed) gets the desktop's take with its waveform built while the
      song's tab is behind, without a modal box (it keeps answering); LinuxBox in front too (rt-setup 5).
  a5  peak files out of syncing: each studio's .stignore has (?d)*.reapeaks before anything it lets through, and the once-per-studio purge
      ran (rt-setup 6).
  a6  the web Project page draws a bandmate's new take as a waveform (not a flat line) once its peaks exist (rt-setup 7).
  a7  24-bit WAV: reaper.ini's reccfg is 65766177180001CC and the studio song records 24-bit WAV, unless the computer chose FLAC (rt-setup 8).
"""
import os, pathlib, re, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import SONG, T, names, add, USER, sleep, B
from sets._ld import setup, no_song, rmark, rsince, until, must_be_quiet
from sets._web import page

WAV24_HEX = "65766177180001CC"
WAV24_B64 = "ZXZhdxgAAQ=="


# ---- a0 ----------------------------------------------------------------------------------------------------------------------------------
no_song("LV a0studioswith")


@scenario("a0 studios with no project open: the web lobby", "rt-setup 10", needs=("l",))
def lobby(ctx):
    # (the lobby is Autostart's: it answers the page while no studio project is in front. LinuxBox has Autostart off (remaining Q7), and closing
    # every studio tab would close other checks' songs, so the laptop gets an empty tab of this tool's in front, closed again after)
    w = "l"
    ctx.cleanups.append(lambda: ctx.raw(w, "local n = LV.close_empty(); local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end return LV.out(n)", 60))
    r = ctx.raw(w, """reaper.Main_OnCommand(40859, 0)
local p = reaper.EnumProjects(-1)
LV.load_into(p, LV.empty_rpp())
local _, s = reaper.GetProjExtState(reaper.EnumProjects(-1), "BandSync", "song")
return LV.out({ song = s, auto = reaper.GetExtState("BandSync", "autostart beat") })""")
    ctx.check(r["song"] == "", f"the new tab in front is a studio song: {r}")
    with page(ctx, w, "studio/overview") as p:
        env = p.wait("the page to read no project", "() => { const e = ssTabs.topics.env || {}; return e.song ? null : (Object.keys(e).length ? e : null); }", timeout=60)
        lob = p.wait("the lobby's studios", "() => { const l = ssTabs.topics.lobby || {}; return (l.studios || []).length ? l : null; }", timeout=40)
        studios = [s.get("name") for s in lob.get("studios") or []]
        ctx.note(f"the laptop's lobby with an empty tab in front: studios {studios}")
        ctx.check(any("Smiley" in str(n) for n in studios), f"Smiley Studios isn't in the lobby's studios: {studios}")
        h = p.wait("Home's projects with no project in front", "() => { const h = ssTabs.topics.home || {}; return (h.projects || []).length ? h : null; }", timeout=40)
        projs = [x.get("name") for x in h.get("projects") or []]
        ctx.check(SONG in projs, f"{SONG} isn't among the projects the lobby shows: {projs[:12]}")
        ctx.check(not h.get("song"), f"Home says a project is open: {h.get('song')}")
        p.no_errors()
    front = ctx.raw(w, "local _, s = reaper.GetProjExtState(reaper.EnumProjects(-1), 'BandSync', 'song'); return LV.out(s)")
    ctx.check(front == "", f"looking at the lobby brought a studio song to the front: {front}")


# ---- a1 ----------------------------------------------------------------------------------------------------------------------------------
no_song("LV a1theloadguar")
CLOSE_BIG = """
for i = 0, 99 do local q, fn = reaper.EnumProjects(i); if not q then break end
  if fn:find("StudioSync Big Test", 1, true) then LV.load_into(q, LV.empty_rpp()) end end
local n = LV.close_empty(); local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end
return LV.out(n)"""
BIG = (pathlib.Path(__file__).resolve().parents[2] / "bigproject.lua").read_text(encoding="utf-8")


@scenario("a1 the load guard's busy signal during a big load", "rt-setup 1 (GetCurrentProjectInLoadSave)", needs=("x",), wants=("d",))
def big_load(ctx):
    for w in ctx.on:
        _big_load(ctx, w)


def _big_load(ctx, w):
    ctx.check("]==]" not in BIG, "bigproject.lua can't go in a long string")
    # (this set's own folder, emptied after: the rt-bigproj folder beside it is left alone)
    ctx.cleanups.append(lambda: ctx.raw(w, """local dir = reaper.GetResourcePath() .. "/StudioSync/tests/bigproject-ld1"
os.remove(dir .. "/StudioSync Big Test.rpp"); os.remove(dir .. "/big_silence.wav"); os.remove(dir .. "/big_silence.wav.reapeaks"); os.remove(dir .. "/peaks/big_silence.wav.reapeaks"); os.remove(dir .. "/peaks"); os.remove(dir)
return LV.out(true)"""))
    ctx.cleanups.append(lambda: ctx.raw(w, CLOSE_BIG, 120))
    # the file is written first (its own step), then a defer loop counts REAPER's "loading" answers while another defer opens it in a new tab
    r = ctx.raw(w, f"""
local G = load([==[{BIG}]==])()
local dir = reaper.GetResourcePath() .. "/StudioSync/tests/bigproject-ld1"
reaper.RecursiveCreateDirectory(dir, 0)
local m = G.model({{ big_every = 0 }})
local text = G.rpp(m)
local f = assert(io.open(dir .. "/StudioSync Big Test.rpp", "wb")); f:write(text); f:close()
local w = assert(io.open(dir .. "/" .. m.opts.wav, "wb")); w:write(G.wav(m.opts.wav_secs)); w:close()
local s = G.stats(m)
return LV.out({{ mb = #text / 1048576, tracks = s.tracks, fx = s.fx, items = s.items }})""", 120)
    ctx.note(f"{NAMES[w]}: the big project written: {r}")
    ctx.raw(w, """
local dir = reaper.GetResourcePath() .. "/StudioSync/tests/bigproject-ld1"
local S = { polls = 0, busy = 0, during = 0, loading = false }
reaper.SetExtState("rt-live", "bigload", "", false)
local function poll()
  S.polls = S.polls + 1
  if S.loading then S.during = S.during + 1 end
  local ok, p = pcall(reaper.GetCurrentProjectInLoadSave)
  if ok and p then S.busy = S.busy + 1 end
  if not S.done then reaper.defer(poll) end
end
poll()
reaper.defer(function()
  -- (an empty tab of this tool's first, so the big file loads into a tab LV.close_empty closes without a box)
  reaper.Main_OnCommand(40859, 0)
  local t0 = reaper.time_precise()
  S.loading = true
  reaper.Main_openProject("noprompt:" .. dir .. "/StudioSync Big Test.rpp")
  S.loading = false
  S.secs = reaper.time_precise() - t0
  local p, fn = reaper.EnumProjects(-1)
  S.tracks = reaper.CountTracks(p)
  reaper.defer(function()
    S.done = true
    reaper.SetExtState("rt-live", "bigload", LV.json({ secs = S.secs, polls = S.polls, busy = S.busy, during = S.during, tracks = S.tracks }), false)
  end)
end)
return LV.out(true)""", 60)
    got = until(ctx, f"the big load to finish on {NAMES[w]}", lambda: (lambda s: s and s != "" and s)(ctx.raw(w, "return LV.out(reaper.GetExtState('rt-live', 'bigload'))", 300)),
                timeout=420, every=5)
    import json
    got = json.loads(got)
    ctx.note(f"{NAMES[w]}: loaded {got['tracks']} tracks in {got['secs']:.1f} s; defer callbacks during the load: {got['during']}, "
             f"of which REAPER said it was loading: {got['busy']}")
    # the big tab closed without saving: its file swapped for this tool's empty one (noprompt), then the clean tab closed
    closed = ctx.raw(w, CLOSE_BIG, 120)
    ctx.note(f"{NAMES[w]}: {closed} tab(s) closed")
    ctx.check(got["tracks"] >= 150, f"the big project didn't load: {got['tracks']} tracks")
    if got["during"] == 0:
        ctx.note("REAPER ran no defer callback while it loaded: loadguard.busy() can't fire there, so the settle (1.5 s quiet after the load) "
                 "is what holds the first look (rt-setup's stated fallback)")
    else:
        ctx.check(got["busy"] > 0, f"defer callbacks ran during the load ({got['during']}) but GetCurrentProjectInLoadSave never answered: the guard's busy test is blind")


# ---- a2 ----------------------------------------------------------------------------------------------------------------------------------
TRACK_RE = re.compile(r"^\s*<TRACK\b.*?^\s*NAME\s+(\"[^\"]*\"|\S+)", re.M | re.S)


@scenario("a2 reload under Live sync: no deletions, edits during the load kept", "rt-setup 1, 2", needs=("d",), wants=("l", "x"))
def reload(ctx):
    b = B(ctx)
    if b not in ctx.on:
        raise Skip("needs the laptop or LinuxBox as the bandmate")
    bigs = [f"Big{i}" for i in range(1, 9)]
    add(ctx, "d", *bigs)
    ctx.do("d", "for _, n in ipairs(%s) do LV.midi_item(P, n, 0, 4) end return LV.out(true)" % names(ctx, *bigs))
    ctx.quiet(timeout=120)
    # the bandmate's tab file: what it holds that the tab doesn't would come back as new on a reload (L8's older-file reopen, not this check)
    info = ctx.do(b, """
local _, fn = reaper.EnumProjects(-1)
local fname = select(2, reaper.EnumProjects(-1))
for i = 0, 99 do local q, f = reaper.EnumProjects(i); if not q then break end; if q == P then fname = f end end
local h = io.open(fname, "rb"); local txt = h and h:read("a") or ""; if h then h:close() end
local names = {}
for k = 0, reaper.CountTracks(P) - 1 do names[#names + 1] = select(2, reaper.GetTrackName(reaper.GetTrack(P, k))) end
local filenames = {}
for nm in txt:gmatch("<TRACK[^\\n]*\\n%s*NAME ([^\\n]*)") do filenames[#filenames + 1] = nm end
local low = txt:lower(); local bound = low:find("bandsync", 1, true) ~= nil and low:find(SONG:lower(), 1, true) ~= nil -- (REAPER writes EXTSTATE sections in capitals)
return LV.out({ file = fname, size = #txt, tab = names, filenames = filenames, bound = bound })""")
    tabn = set(info["tab"])
    fnames = [n.strip().strip('"') for n in info["filenames"]]
    extra = [n for n in fnames if n and n not in tabn and not n.startswith("LV ")]
    ctx.note(f"{NAMES[b]}'s tab file {pathlib.PurePath(info['file']).name}: {info['size']} bytes, {len(fnames)} NAME lines; the tab has {len(tabn)} tracks")
    if not info["bound"]:
        raise Skip(f"{NAMES[b]}'s tab file doesn't carry the song's binding: loading it would unbind the tab from {SONG}")
    if extra:
        raise Skip(f"{NAMES[b]}'s tab file holds tracks the song no longer has ({extra[:5]}): a reload would test L8's older-file reopen, not this")
    ctx.check(not any(T(ctx, n) in fnames for n in bigs), f"{NAMES[b]}'s file already has this scenario's tracks: the reload proves nothing")
    marks = ctx.log_marks([b])
    t0 = int(time.time()) - 2
    # the reload, then an edit straight after it, before the tab settles (Live sync waits 1.5 s quiet: loadguard)
    r = ctx.do(b, f"""
local file = {lua_str(info['file'])}
local t0 = reaper.time_precise()
local p = LV.load_into(P, file)
local secs = reaper.time_precise() - t0
local P2 = LV.need(SONG)
LV.add_tracks(P2, {{ {lua_str(T(ctx, 'During'))} }})
return LV.out({{ secs = secs, same_tab = p == P2, n = reaper.CountTracks(P2) }})""", 90)
    ctx.note(f"{NAMES[b]}: loaded again in {r['secs']:.2f} s, an edit made {('in the same tab' if r['same_tab'] else 'in ANOTHER tab')} straight after ({r['n']} tracks then)")
    try:
        line = until(ctx, f"{NAMES[b]}'s log to say the song was loaded again", lambda: ctx.log_since(b, marks, "was loaded again in its tab"), timeout=60, every=2)
        ctx.note(f"{NAMES[b]}: {line[0][:160]}")
    except Fail:
        line = None  # (the rest still checked: what went out matters most)
    got = ctx.quiet(timeout=150)
    want = [T(ctx, n) for n in bigs + ["During"]]
    for n in want:
        ctx.check(n in got, f"{n} isn't on every computer after the reload: {got[:300]}")
    sleep(10)
    gone = [e for e in ctx.do(b, f"return LV.out(LV.events_since(SONG, {lua_str(USER[b])}, {t0}))") or [] if e.get("gone") or e.get("type") in ("delete", "gone")]
    ctx.check(not gone, f"{NAMES[b]} sent deletions after its reload: {gone[:5]}")
    ctx.note(f"no deletion went out from {NAMES[b]}; the eight tracks came back and the edit made during the load reached everyone")
    sent = [l for l in ctx.log_since(b, marks) if "went to the others" in l]
    ctx.note(f"{NAMES[b]} sent after the reload: {sent[:4]}")
    ctx.check(line, f"{NAMES[b]}'s Live sync never said the song was loaded again (loadguard.reloaded stays false: the guard saw no load)")


# ---- a3 ----------------------------------------------------------------------------------------------------------------------------------
no_song("LV a3REAPERsstar")


@scenario("a3 REAPER's start with three studio tabs", "rt-setup 3", needs=())
def three_tabs(ctx):
    raise Skip("needs REAPER restarted with three studio tabs open; this set may not restart a REAPER (James or the orchestrator restarts)")


# ---- a4 ----------------------------------------------------------------------------------------------------------------------------------
PEAKS_OF = """
local function peaks_of(name)
  local t = LV.track(P, name); local it = t and reaper.GetTrackMediaItem(t, 0); local tk = it and reaper.GetActiveTake(it)
  local src = tk and reaper.GetMediaItemTake_Source(tk)
  if not src then return { item = false } end
  local fn = reaper.GetMediaSourceFileName(src)
  local pk = reaper.GetPeakFileName(fn, "")
  local ok = reaper.file_exists(fn) and pk ~= "" and reaper.file_exists(pk)
  local h = ok and io.open(pk, "rb"); local size = h and h:seek("end") or 0; if h then h:close() end
  -- (only the peak file is read: PCM_Source_BuildPeaks(src, 0) would start a build of its own when one is missing)
  return { item = true, media = reaper.file_exists(fn), built = ok and size > 0, size = size, where = pk }
end
"""


@scenario("a4 peak builder: a bandmate's take gets its waveform with the audio device closed, tab behind", "rt-setup 5", needs=("d", "l"), wants=("x",))
def peak_builder(ctx):
    dev = ctx.do("l", "return LV.out(reaper.Audio_IsRunning())")
    if dev != 0:
        ctx.note("the laptop's audio device is running: REAPER's own builder may build these, so this checks less")
    # the laptop's song tab behind another tab (WC Checks or LK Checks, already open there), put back in front after
    other = ctx.raw("l", """for i = 0, 99 do local q = reaper.EnumProjects(i); if not q then break end
  if q ~= LV.proj(SONG) then reaper.SelectProjectInstance(q); return LV.out(select(2, reaper.GetProjExtState(q, "BandSync", "song"))) end end
return LV.out(false)""")
    if not other:
        raise Skip("the laptop has no other tab to put in front")
    ctx.cleanups.append(lambda: ctx.raw("l", "local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end return LV.out(true)"))
    add(ctx, "d", "Take")
    ctx.quiet()
    t0 = time.time()
    f = ctx.do("d", f"local it, file = LV.record_take(P, {lua_str(T(ctx, 'Take'))}, 2, 6, 'ld1a4'); return LV.out(file)")
    ctx.cleanups.append(lambda: ctx.do("d", f"os.remove({lua_str(f)}); return LV.out(true)"))
    ctx.note(f"the desktop recorded {pathlib.PurePath(f).name} (generated tone); the laptop's song tab is behind {other!r}")
    peaks = lambda w: ctx.do(w, PEAKS_OF + f"return LV.out(peaks_of({lua_str(T(ctx, 'Take'))}))")
    got = until(ctx, "the laptop's waveform for the take", lambda: (lambda r: r if r.get("built") else None)(peaks("l")), timeout=180, every=3)
    ctx.note(f"laptop (audio device {'closed' if dev == 0 else 'running'}, tab behind): peaks built {time.time() - t0:.0f} s after the take ({got['size']} bytes)")
    # (a computer whose audio device runs is left to REAPER's own builder by design (Live sync's peaks.want runs only with none): REAPER
    # builds when the item is drawn. Said, not checked: LinuxBox's REAPER, its item off screen, had none after 180 s on 0.66.12)
    if "x" in ctx.on:
        try:
            until(ctx, "LinuxBox's waveform", lambda: peaks("x").get("built"), timeout=60, every=3)
            ctx.note(f"LinuxBox (audio running, tab in front): peaks built {time.time() - t0:.0f} s after the take")
        except Fail:
            ctx.note("LinuxBox (audio running, tab in front, item off screen): no peak file after 60 s more: REAPER's own builder hasn't drawn it")
    front = ctx.raw("l", "return LV.out(reaper.EnumProjects(-1) ~= LV.proj(SONG))")
    ctx.check(front, "the laptop's song tab came to the front by itself: the 'tab behind' half isn't shown")


# ---- a5 ----------------------------------------------------------------------------------------------------------------------------------
@scenario("a5 peak files out of syncing: .stignore and the purge", "rt-setup 6", needs=("d",), wants=("l", "x"))
def stignore(ctx):
    for w in ctx.on:
        r = ctx.raw(w, """local root = LV.studio_root(); local band = LV.lib()
local h = io.open(root .. "/.stignore", "rb"); local s = h and h:read("a") or ""; if h then h:close() end
local lines = {}; for l in s:gmatch("[^\\r\\n]+") do lines[#lines + 1] = l end
return LV.out({ lines = lines, purged = reaper.GetExtState("BandSync", "peaks purged " .. root:lower()), auto = reaper.GetExtState("BandSync", "autostart") })""")
        lines = r["lines"]
        try:
            i = lines.index("(?d)*.reapeaks")
        except ValueError:
            raise Fail(f"{NAMES[w]}: no (?d)*.reapeaks in the studio's .stignore: {lines[:6]}")
        lets = [k for k, l in enumerate(lines) if l.startswith("!") and not l.startswith("!/_debug")]
        ctx.check(not lets or i < lets[0], f"{NAMES[w]}: (?d)*.reapeaks comes after a pattern that lets files through: {lines[:i + 1]}")
        ctx.note(f"{NAMES[w]}: .stignore line {i + 1} is (?d)*.reapeaks (above it: {lines[:i]})")
        if r["purged"] != "1":
            if w == "x":
                ctx.note("LinuxBox: the once-per-studio peak purge hasn't run: it runs from Autostart, which is off on LinuxBox (remaining Q7)")
            else:
                raise Fail(f"{NAMES[w]}: the once-per-studio peak purge hasn't run (ExtState 'peaks purged <root>' unset)")


# ---- a6 ----------------------------------------------------------------------------------------------------------------------------------
@scenario("a6 the web Project page draws a bandmate's new take as a waveform", "rt-setup 7", needs=("d",), wants=("l", "x"))
def page_waveform(ctx):
    b = B(ctx)
    if b not in ctx.on:
        raise Skip("needs the laptop or LinuxBox as the bandmate")
    add(ctx, b, "Wave")
    ctx.quiet()
    with page(ctx, "d", "project/arrange") as p:
        p.wait("the song on the Project page", "(n) => (ssDaw.head && ssDaw.lanes.length) ? true : null", T(ctx, "Wave"), timeout=40)
        t0 = time.time()
        f = ctx.do(b, f"local it, file = LV.record_take(P, {lua_str(T(ctx, 'Wave'))}, 1, 8, 'ld1a6'); return LV.out(file)")
        ctx.cleanups.append(lambda: ctx.do(b, f"os.remove({lua_str(f)}); return LV.out(true)"))
        tk = pathlib.PurePath(f).name
        js = "(n) => { for (const l of ssDaw.lanes) for (const it of (l || [])) if (it.n === n) return { k: it.k || '', p: it.p, l: it.l }; return null; }"
        first = p.wait("the take on the page", js, tk, timeout=120)
        ctx.note(f"the take on the desktop's page {time.time() - t0:.0f} s after it was made; waveform then: {'drawn' if re.search('[^0]', first['k']) else 'flat or none'}")
        try:
            got = p.wait("the take's waveform (not a flat line)", "(n) => { for (const l of ssDaw.lanes) for (const it of (l || [])) if (it.n === n && /[^0]/.test(it.k || '')) return it.k.length; return null; }", tk, timeout=120)
        except Fail as e:
            pk = ctx.do("d", PEAKS_OF + f"return LV.out(peaks_of({lua_str(T(ctx, 'Wave'))}))")
            raise Fail(f"{e}; the desktop's peak file for it: {'there' if pk.get('built') else 'none'} (media there: {pk.get('media')}, "
                       f"audio device running: {ctx.do('d', 'return LV.out(reaper.Audio_IsRunning())')})")
        ctx.note(f"waveform drawn {time.time() - t0:.0f} s after the take ({got} columns)")
        p.no_errors()


# ---- a7 ----------------------------------------------------------------------------------------------------------------------------------
@scenario("a7 24-bit WAV for new projects and the studio song", "rt-setup 8", needs=("d",), wants=("l", "x"))
def wav24(ctx):
    for w in ctx.on:
        r = ctx.do(w, """local band = LV.lib(); local recformat = require("recformat")
local h = io.open(reaper.get_ini_file(), "rb"); local ini = h and h:read("a") or ""; if h then h:close() end
local _, fmt = reaper.GetSetProjectInfo_String(P, "RECORD_FORMAT", "", false)
return LV.out({ ini = recformat.ini_value(ini, "reccfg") or false, flac = reaper.GetExtState("BandSync", "record wav") == "0",
  once = reaper.GetExtState("BandSync", "default format set"), song = fmt })""")
        ctx.note(f"{NAMES[w]}: reaper.ini reccfg {r['ini']}, the song records {r['song']!r}, chose FLAC {r['flac']}, set once {r['once']!r}")
        if r["flac"]:
            continue
        ctx.check(r["song"] == WAV24_B64, f"{NAMES[w]}: the studio song doesn't record 24-bit WAV: {r['song']!r}")
        if r["once"] != "1":
            if w == "x":
                ctx.note("LinuxBox: REAPER's default for new projects isn't set: recformat.once runs from Autostart, which is off on LinuxBox (remaining Q7)")
                continue
            raise Fail(f"{NAMES[w]}: recformat.once never ran")
        ctx.check(r["ini"] == WAV24_HEX or (r["ini"] and not r["ini"].upper().startswith("63616C66")),
                  f"{NAMES[w]}: reaper.ini's default is still FLAC (or unset): {r['ini']}")
