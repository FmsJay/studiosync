"""rt-webchecks 5: the web Sheet and Beat pages on a real REAPER (headless Chrome, fake devices; sets/_web.py): sections from the project's
regions, lyrics saved to this person's own sheet file, per-section merge with "Use this version", the teleprompter following the position,
and the Beat page's bar.beat against REAPER's own play position on the link clock, and a count-in started together. The check list is the
Sheet and Beat paragraphs of docs/realtime-roadmap.md (commit 2746c01). Single-computer parts: `--on l --song "WC Checks"`; the two-computer
merge and count-in: `--on d,l`."""
import json, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import sleep, add, T
from sets._web import page, pages, wsetup

SONG = "WC Checks"
setup = wsetup
REGIONS = [("WC Verse", 0.0, 4.0), ("WC Chorus", 4.0, 8.0), ("WC Verse", 8.0, 12.0)]  # (120 bpm, 4/4: a bar is 2 s)
ME = {"d": "James", "l": "James-Laptop", "x": "LinuxBox"}


def solo(ctx):
    return "l" if "l" in ctx.on else ctx.on[0]


def regions(ctx, w, on=True):
    """The three test regions put in (one "Insert region" undo point), or every region named WC ... taken away."""
    body = "".join(f"reaper.AddProjectMarker2(P, true, {a}, {z}, {lua_str(n)}, -1, 0)\n" for n, a, z in REGIONS) if on else ""
    return ctx.do(w, f"""
LV.block(P, {lua_str('Insert region' if on else 'Remove regions (live check clean-up)')}, function()
  for i = reaper.CountProjectMarkers(P) - 1, 0, -1 do
    local _, rgn, _, _, name, num = reaper.EnumProjectMarkers3(P, i)
    if name:find("^WC ") then reaper.DeleteProjectMarker(P, num, rgn) end
  end
  {body}
end)
return LV.out(reaper.CountProjectMarkers(P))""")


def sheet_dir(ctx, w):
    return ctx.do(w, "local band = LV.lib(); return LV.out(band.project_dir and band.project_dir(band.settings(), SONG) or (LV.studio_root() .. '/' .. SONG))") + "/sheet"


def read_file(ctx, w, path):
    return ctx.do(w, f"local f = io.open({lua_str(path)}, 'rb'); if not f then return LV.out(false) end; local s = f:read('a'); f:close(); return LV.out(s)")


def remove_file(ctx, w, path):
    return ctx.do(w, f"return LV.out(os.remove({lua_str(path)}) ~= nil)")


def write_file(ctx, w, path, text):
    return ctx.do(w, f"""
local p = {lua_str(path)}
reaper.RecursiveCreateDirectory(p:match('^(.*)/'), 0)
local f = assert(io.open(p .. '.tmp', 'wb')); f:write({lua_str(text)}); f:close()
os.remove(p); return LV.out(os.rename(p .. '.tmp', p) ~= nil)""")


def set_cursor(ctx, w, t):
    ctx.do(w, f"reaper.SetEditCurPos2(P, {t}, false, false) return LV.out(true)")


def card_of(p, title):
    """The section card titled `title` (the nth of that name: 'WC Verse#2'), as the page shows it."""
    name, _, nth = title.partition("#")
    return p.ev("""([name, nth]) => {
      const cs = [...document.querySelectorAll('.sheetpage .scard')].filter((c) => (c.querySelector('.stitle') || {}).textContent === name || (c.querySelector('.sname') || {}).value === name);
      const c = cs[(nth || 1) - 1]; if (!c) return null;
      return { where: (c.querySelector('.swhere') || {}).textContent || '', meta: c.querySelector('.smeta').textContent, text: c.querySelector('.stext').value,
        alts: [...c.querySelectorAll('.salt summary')].map((s) => s.textContent), n: cs.length };
    }""", [name, int(nth or 1)])


def _sheet_cleanup(ctx, w):
    d = sheet_dir(ctx, w)
    for f in (f"{ME[w]}.json", "LV_Bee.json"):
        remove_file(ctx, w, f"{d}/{f}")
    regions(ctx, w, False)


@scenario("s1 sections from regions, lyrics saved", "sheet: sections, saving", needs=("l",), wants=("d",))
def sections_saved(ctx):
    w = solo(ctx)
    d = sheet_dir(ctx, w)
    ctx.cleanups.append(lambda: _sheet_cleanup(ctx, w))
    remove_file(ctx, w, f"{d}/{ME[w]}.json")
    regions(ctx, w)
    with page(ctx, w, "project/sheet") as p:
        p.wait("three sections", "() => document.querySelectorAll('.sheetpage .scard').length === 3")
        got = [(card_of(p, t) or {}).get("where") for t in ("WC Verse", "WC Chorus", "WC Verse#2")]
        ctx.note(f"sections: WC Verse {got[0]!r}, WC Chorus {got[1]!r}, WC Verse (2) {got[2]!r}")
        ctx.check(got == ["bar 1", "bar 3", "bar 5"], f"the sections' bars: {got}")
        ids = [s["id"] for s in p.topic("sheet")["sections"]]
        ctx.check(ids == ["r:WC Verse:1", "r:WC Chorus:1", "r:WC Verse:2"], f"the section ids: {ids}")
        # type lyrics with chords into the Chorus and who plays what; saved 1.5 s after typing stops
        box = p.pg.locator(".sheetpage .scard").nth(1)
        box.locator(".stext").click()
        box.locator(".stext").type("[Am]Here comes the [F]sun\nand I say", delay=15)
        box.locator(".splays").click()
        box.locator(".splays").type("Bee bass, James guitar", delay=15)
        t0 = time.time()
        f = ctx.wait("the sheet file with the Chorus", lambda: (lambda s: s and "Here comes" in s and "Bee bass" in s and s)(read_file(ctx, w, f"{d}/{ME[w]}.json")), timeout=15, every=0.5)
        ctx.note(f"saved to sheet/{ME[w]}.json {time.time() - t0:.1f} s after the last key")
        j = json.loads(f)
        sec = j["sections"].get("r:WC Chorus:1") or {}
        ctx.check(sec.get("text") == "[Am]Here comes the [F]sun\nand I say" and sec.get("plays") == "Bee bass, James guitar", f"the Chorus in the file: {sec}")
        ctx.check(j.get("user") == ME[w], f"the file's user: {j.get('user')}")
        p.wait("Edited by you", "() => [...document.querySelectorAll('.sheetpage .smeta')].some((m) => m.textContent.startsWith('Edited by you'))")
        # what a bandmate's page sees: the merged topic names the writer
        s = [x for x in p.topic("sheet")["sections"] if x["id"] == "r:WC Chorus:1"][0]
        ctx.check(s.get("by") == ME[w], f"the merged section's writer: {s.get('by')}")
        p.no_errors()


@scenario("s2 a later version wins; Use this version", "sheet: per-section merge", needs=("l",))
def use_this_version(ctx):
    """A bandmate's own sheet file (as Syncthing brings it: stood in for by a file named for "LV Bee", written here) with a later edit of the
    Chorus: the page shows theirs, keeps yours under the section, and Use this version puts yours back as a new edit."""
    w = solo(ctx)
    d = sheet_dir(ctx, w)
    ctx.cleanups.append(lambda: _sheet_cleanup(ctx, w))
    regions(ctx, w)
    with page(ctx, w, "project/sheet") as p:
        p.wait("three sections", "() => document.querySelectorAll('.sheetpage .scard').length === 3")
        box = p.pg.locator(".sheetpage .scard").nth(1)
        box.locator(".stext").fill("")
        box.locator(".stext").type("[C]my chorus", delay=10)
        box.locator(".stext").blur() if hasattr(box.locator(".stext"), "blur") else p.pg.click(".sheetpage .prow")
        mine = ctx.wait("my Chorus in my file", lambda: (lambda s: s and "my chorus" in s and json.loads(s))(read_file(ctx, w, f"{d}/{ME[w]}.json")), timeout=15, every=0.5)
        at = mine["sections"]["r:WC Chorus:1"]["at"]
        bee = {"user": "LV Bee", "v": 1, "sections": {"r:WC Chorus:1": {"name": "WC Chorus", "text": "[G]Bee's chorus", "plays": "", "at": at + 0.5}}}
        write_file(ctx, w, f"{d}/LV_Bee.json", json.dumps(bee))
        p.wait("Bee's version in the Chorus", "() => { const c = document.querySelectorAll('.sheetpage .scard')[1]; return c && c.querySelector('.stext').value === \"[G]Bee's chorus\"; }", timeout=20)
        c = card_of(p, "WC Chorus")
        ctx.note(f"the Chorus now: meta {c['meta']!r}, kept: {c['alts']}")
        ctx.check(c["meta"].startswith("Edited by LV Bee"), f"meta: {c['meta']}")
        ctx.check(len(c["alts"]) == 1 and c["alts"][0].startswith("Your version") and "replaced by a later edit" in c["alts"][0], f"my version isn't kept under it: {c['alts']}")
        # Use this version
        p.pg.locator(".sheetpage .scard").nth(1).locator(".salt summary").click()
        p.pg.locator(".sheetpage .scard").nth(1).locator(".salt button:has-text('Use this version')").click()
        p.wait("mine back in the Chorus", "() => { const c = document.querySelectorAll('.sheetpage .scard')[1]; return c && c.querySelector('.stext').value === '[C]my chorus' && c.querySelector('.smeta').textContent.startsWith('Edited by you'); }", timeout=20)
        c = card_of(p, "WC Chorus")
        ctx.check(len(c["alts"]) == 1 and c["alts"][0].startswith("LV Bee"), f"Bee's version isn't kept under it now: {c['alts']}")
        f = json.loads(read_file(ctx, w, f"{d}/{ME[w]}.json"))
        ctx.check(f["sections"]["r:WC Chorus:1"]["at"] > at + 0.5, "Use this version didn't write a newer stamp than Bee's")
        ctx.check(json.loads(read_file(ctx, w, f"{d}/LV_Bee.json"))["sections"]["r:WC Chorus:1"]["text"] == "[G]Bee's chorus", "Bee's file was changed (only its writer may)")
        p.no_errors()


@scenario("s3 the teleprompter follows the position", "sheet: teleprompter", needs=("l",))
def teleprompter(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: _sheet_cleanup(ctx, w))
    regions(ctx, w)
    set_cursor(ctx, w, 1.0)
    with page(ctx, w, "project/sheet") as p:
        p.wait("three sections", "() => document.querySelectorAll('.sheetpage .scard').length === 3")
        p.pg.click(".sheetpage button:has-text('Teleprompter')")
        lit = lambda: p.ev("() => [...document.querySelectorAll('.tp .tpsec.now .tpname')].map((h) => h.textContent).join('|') + ' @ ' + document.querySelector('.tpwhere').textContent")
        got = p.wait("the Verse lit at 1.0 s", "() => { const n = document.querySelector('.tp .tpsec.now .tpname'); return n && n.textContent === 'WC Verse' && document.querySelector('.tpwhere').textContent.startsWith('1.3') ? true : null; }", timeout=15)
        ctx.note(f"at 1.0 s: {lit()}")
        set_cursor(ctx, w, 5.0)
        p.wait("the Chorus lit at 5.0 s", "() => { const n = document.querySelector('.tp .tpsec.now .tpname'); return n && n.textContent === 'WC Chorus' && document.querySelector('.tpwhere').textContent.startsWith('3.3') ? true : null; }", timeout=15)
        ctx.note(f"at 5.0 s: {lit()}")
        set_cursor(ctx, w, 9.0)
        p.wait("the second Verse lit at 9.0 s", "() => { const ns = [...document.querySelectorAll('.tp .tpsec')]; return ns.length === 3 && ns[2].classList.contains('now') && !ns[0].classList.contains('now') ? true : null; }", timeout=15)
        ctx.note(f"at 9.0 s: {lit()}")
        p.pg.click(".tp button:has-text('Done')")
        p.no_errors()


def far_item(ctx, w):
    """An empty MIDI item at 990-1100 s on a track of the scenario's own, no instrument on it: the project reaches past 1000 s, so REAPER
    plays there (a laptop set to stop at the project's end stopped at once), with nothing to sound."""
    add(ctx, w, "Far")
    ctx.do(w, f"LV.midi_item(P, {lua_str(T(ctx, 'Far'))}, 990, 110) return LV.out(true)")


def _play_far(ctx, w):
    """REAPER plays where the song has nothing (1000 s: inside the Beat page's map, MAX_BEATS 6000), the metronome off for the moment: no sound. -> the clean-up."""
    far_item(ctx, w)
    st = ctx.do(w, """
local was = { cur = reaper.GetCursorPositionEx(P), met = reaper.GetToggleCommandStateEx(0, 40364) }
if was.met == 1 then reaper.Main_OnCommand(40364, 0) end
reaper.SetEditCurPos2(P, 1000, false, false)
reaper.OnPlayButtonEx(P)
return LV.out(was)""")
    return lambda: ctx.do(w, f"reaper.OnStopButtonEx(P); reaper.SetEditCurPos2(P, {st['cur']}, false, false); if {st['met']} == 1 and reaper.GetToggleCommandStateEx(0, 40364) == 0 then reaper.Main_OnCommand(40364, 0) end return LV.out(true)")


def audio_on(ctx, ws):
    """REAPER plays only with its audio device running: a computer whose device is closed (the laptop's, 11-28) stays put at Play."""
    off = [w for w in ws if not ctx.do(w, "return LV.out(reaper.Audio_IsRunning() == 1)")]
    if off:
        raise Skip(f"REAPER's audio device isn't running on {', '.join(NAMES[w] for w in off)} (Audio_IsRunning 0): Play does nothing there, "
                   "and starting the device is the person's own setting. Run where it runs (--on d)")


def reaper_line(ctx, w):
    """REAPER's play position with its moment on the computer's link clock (StudioSync_DirectNow), read together."""
    return ctx.do(w, "return LV.out({ t = reaper.StudioSync_DirectNow(), pos = reaper.GetPlayPositionEx(P), ps = reaper.GetPlayStateEx(P) })")


def page_line(p):
    return p.ev("() => ({ t: ssBeat.now(), pos: ssBeat.pos(), big: document.querySelector('.beatpage .bbig').textContent, state: document.querySelector('.beatpage .bstate').textContent, err: ssBeat.err() })")


@scenario("b1 Beat: bar.beat and section, stopped", "beat: stopped", needs=("l",))
def beat_stopped(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: _sheet_cleanup(ctx, w))
    regions(ctx, w)
    set_cursor(ctx, w, 5.0)
    with page(ctx, w, "project/beat") as p:
        p.wait("3.3 at 5.0 s", "() => document.querySelector('.beatpage .bbig').textContent === '3.3'", timeout=20)
        got = p.ev("() => ['bstate', 'bbig', 'bsec', 'bnext'].map((c) => document.querySelector('.beatpage .' + c).textContent)")
        ctx.note(f"the Beat page at 5.0 s: {got}")
        ctx.check(got[0] == "Stopped" and got[2] == "WC Chorus" and got[3].startswith("Next: WC Verse"), f"the page: {got}")
        dots = p.ev("() => [...document.querySelectorAll('.beatpage .bdots span')].map((d) => d.classList.contains('on') ? 1 : 0)")
        ctx.check(dots == [0, 0, 1, 0], f"the beat dots: {dots}")
        p.no_errors()


@scenario("b2 Beat: the page's beat is REAPER's, playing", "beat: playing, same beat", needs=(), wants=("d", "l"))
def beat_playing(ctx):
    w = "d" if "d" in ctx.on else solo(ctx)
    audio_on(ctx, [w])
    with page(ctx, w, "project/beat") as p:
        p.wait("the page's clock", "() => ssBeat.now() != null && ssTabs.topics.beatmap")
        ctx.cleanups.append(_play_far(ctx, w))
        p.wait("Playing", "() => document.querySelector('.beatpage .bstate').textContent === 'Playing'", timeout=15)
        sleep(2)
        offs = []
        for _ in range(5):
            r = reaper_line(ctx, w)
            q = page_line(p)
            if not (r["ps"] & 1 and q["t"] and q["pos"] is not None):
                continue
            offs.append(round((q["pos"] - (r["pos"] + (q["t"] - r["t"]))) * 1000, 1))  # (REAPER's position carried to the page's moment)
            sleep(0.5)
        ctx.note(f"page minus REAPER, ms (5 readings, the page's clock error {round(q['err'] or 0, 1)} ms): {offs}; the page showed {q['big']!r}")
        ctx.check(len(offs) >= 3, f"too few readings: {offs}")
        ctx.check(max(abs(o) for o in offs) <= 30, f"the page's beat is off REAPER's by up to {max(abs(o) for o in offs)} ms (want within 30)")
        p.no_errors()


@scenario("b3 Beat: a start together counts down and in", "beat: count-in", needs=(), wants=("d", "l", "x"))
def count_in(ctx):
    """A start together (as the panel's and the pages' Play together start it, but with the count-in's click off: no sound) from 1000 s, a
    bar's count-in: each Beat page in the run shows "Starting together" with seconds, then the count-in's beats, then bar.beat; the pages'
    count-ins begin within a few ms of each other on the shared clock."""
    w = "d" if "d" in ctx.on else solo(ctx)
    ws = ctx.on
    audio_on(ctx, ws)
    with pages(ctx, ws, "project/beat") as ps:
        for q in ps.values():
            q.wait("the page's clock", "() => ssBeat.now() != null && ssTabs.topics.beatmap")
        for x in ws:
            ctx.cleanups.append(lambda x=x: ctx.do(x, "reaper.OnStopButtonEx(P); reaper.SetEditCurPos2(P, 0, false, false) return LV.out(true)"))
        far_item(ctx, w)
        set_cursor(ctx, w, 1000)
        ctx.do(w, "local band = LV.lib(); require('together').start(P, band.settings(), { song = SONG, room = 'main' }, 1000, false, 1, false, 0) return LV.out(true)")
        seen = {x: [] for x in ws}
        end = time.time() + 25
        while time.time() < end:
            for x, q in ps.items():
                s = q.ev("() => [ssBeat.now(), document.querySelector('.beatpage .bstate').textContent, document.querySelector('.beatpage .bbig').textContent, ssTabs.topics.beat]")
                if not seen[x] or seen[x][-1][1:3] != s[1:3]:
                    seen[x].append(s)
            if all(any(v[1] == "Playing" for v in seen[x]) for x in ws):
                break
            time.sleep(0.05)
        for x in ws:
            ctx.note(f"{NAMES[x]}'s page: " + " -> ".join(f"{v[1]} {v[2]} @{v[0]:.2f}" for v in seen[x])[:600])
            b = next((v[3] for v in seen[x] if v[3] and v[3].get("cin")), None)
            ctx.note(f"{NAMES[x]}: the start's count-in (link clock): {b and b.get('cin')}; the first Playing line: {next((v[3] for v in seen[x] if v[3] and v[3].get('playing')), None)}")
            states = [v[1] for v in seen[x]]
            ctx.check("Starting together" in states, f"{NAMES[x]}: no 'Starting together' countdown: {states}")
            ctx.check("Count-in" in states, f"{NAMES[x]}: no count-in: {states}")
            cin = [v[2] for v in seen[x] if v[1] == "Count-in"]
            ctx.check(cin[:4] == ["4", "3", "2", "1"], f"{NAMES[x]}: the count-in's beats: {cin}")
            ctx.check(states[-1] == "Playing", f"{NAMES[x]}: not playing after the count-in: {states}")
        if len(ws) > 1:
            first = {x: next(v[0] for v in seen[x] if v[1] == "Count-in") for x in ws}
            # (each page's own reading of its computer's link clock: the studio's shared clock is what both start on)
            ctx.note("the count-in began on each page at its link clock: " + ", ".join(f"{NAMES[x]} {first[x]:.3f}" for x in ws))
        for q in ps.values():
            q.no_errors()


@scenario("s4 two computers: the later version wins on both; Use this version", "sheet: per-section merge (two computers)", needs=("d", "l"))
def merge_two(ctx):
    """The laptop's page writes the Chorus, then the desktop's page writes it too: both pages show the desktop's (the later) with the laptop's
    kept under it; the laptop presses Use this version and both pages show the laptop's words, over the direct link and the files."""
    ctx.cleanups.append(lambda: [_sheet_cleanup(ctx, w) for w in ("l", "d")])
    regions(ctx, "l")
    ctx.wait("the regions on the desktop", lambda: len([1 for _ in [0] if ctx.do("d", "return LV.out(reaper.CountProjectMarkers(P))") >= 3]), timeout=60, every=2)
    with pages(ctx, ["d", "l"], "project/sheet") as ps:
        D, L = ps["d"], ps["l"]
        for q in (D, L):
            q.wait("three sections", "() => document.querySelectorAll('.sheetpage .scard').length === 3", timeout=30)
        chorus = lambda q: q.ev("() => document.querySelectorAll('.sheetpage .scard')[1].querySelector('.stext').value")
        L.pg.locator(".sheetpage .scard").nth(1).locator(".stext").fill("[Am]laptop's chorus")
        L.pg.locator(".sheetpage .scard").nth(1).locator(".stext").blur()
        t0 = time.time()
        ctx.wait("the laptop's words on the desktop's page", lambda: chorus(D) == "[Am]laptop's chorus", timeout=30, every=0.3)
        ctx.note(f"the laptop's Chorus on the desktop's page {time.time() - t0:.1f} s after it left the box")
        sleep(2)
        D.pg.locator(".sheetpage .scard").nth(1).locator(".stext").fill("[G]desktop's chorus")
        D.pg.locator(".sheetpage .scard").nth(1).locator(".stext").blur()
        ctx.wait("the desktop's (later) words on the laptop's page", lambda: chorus(L) == "[G]desktop's chorus", timeout=30, every=0.3)
        for name, q, other in (("desktop", D, "James-Laptop"), ("laptop", L, "James-Laptop")):
            alts = q.wait(f"the laptop's version kept under it on the {name}'s page", "() => [...document.querySelectorAll('.sheetpage .scard')[1].querySelectorAll('.salt summary')].map((s) => s.textContent).join(' | ') || null", timeout=30)
            ctx.note(f"{name}'s page keeps: {alts}")
            ctx.check(("Your" if q is L else "James-Laptop") in alts, f"{name}'s page doesn't keep the laptop's version: {alts}")
        L.pg.locator(".sheetpage .scard").nth(1).locator(".salt summary").first.click()
        L.pg.locator(".sheetpage .scard").nth(1).locator(".salt button:has-text('Use this version')").first.click()
        ctx.wait("the laptop's words back on both pages", lambda: chorus(L) == "[Am]laptop's chorus" and chorus(D) == "[Am]laptop's chorus", timeout=30, every=0.5)
        for q in ps.values():
            q.no_errors()
