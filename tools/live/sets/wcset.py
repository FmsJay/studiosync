"""rt-settings2 (WP6 of docs/rt/rt-parity.md): the web view's Settings leftovers on a real REAPER (headless Chrome, fake devices; sets/_web.py).
On each computer's own page (a page local to that computer), a few safe rows of This computer and Advanced are set from the page as a person
does it (a click, a pick, a number), read back in that REAPER through the row's own module, and put back as they were. Nothing here touches
the network, Tailscale, Syncthing, the studio's band.json or the cloud copy: only this computer's own ExtState keys (the MIDI view, a cloud
folder for studios you start, the latency check's input, what new tracks show). Also: Prepare this project's checklist is read (never
Continue), the topic carries no Tailscale token, and a refused change from the page is said on it. Any computers: `--on d,l` (or d alone)."""
import re
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._web import page, wsetup

SONG = "WC Checks"
setup = wsetup


def lua_get(ctx, w, expr):
    """A value read in w's REAPER through StudioSync's own modules (LV.lib sets the path), as JSON."""
    return ctx.raw(w, f"local band = LV.lib(); return LV.out({expr})")


# id, its Lua read-back, the ExtState key it writes (snapshotted first and put back exactly: set or not, and its text). The page changes each
# with a click on its switch. (drive_make shows only where this computer keeps the cloud copy: the laptop's is off, 0.66.9)
ROWS = [
    ("midi_view", 'require("midiview").on()', "show midi edits"),
    ("drive_make", 'require("drive").wanted()', "drive make"),
    ("track_new", 'require("people").shows("new")', "colour new"),
]


def snap(ctx, w, key):
    return ctx.raw(w, f'local band = LV.lib(); return LV.out({{ v = reaper.GetExtState("BandSync", {lua_str(key)}), h = reaper.HasExtState("BandSync", {lua_str(key)}) }})')


def restore(ctx, w, key, was):
    """The key exactly as it was (its text, or not there at all)."""
    if snap(ctx, w, key) == was:
        return
    body = (f'reaper.SetExtState("BandSync", {lua_str(key)}, {lua_str(was["v"])}, true)' if was.get("h")
            else f'reaper.DeleteExtState("BandSync", {lua_str(key)}, true)')
    ctx.raw(w, f"local band = LV.lib(); {body}; return LV.out(true)")
    ctx.note(f"{NAMES[w]}: ExtState '{key}' put back exactly as it was")


def row(p, id_):
    return p.ev("(id) => { const m = ssTabs.topics.settings; return (m && (m.rows || []).find((r) => r.id === id)) || null; }", id_)


@scenario("settings2: this computer's rows from its own page", "rt-settings2 checks 1-3")
def computer_rows(ctx):
    for w in ctx.on:
        with page(ctx, w, "settings/computer") as p:
            p.wait("the settings topic", "() => !!(ssTabs.topics.settings && ssTabs.topics.settings.rows && ssTabs.topics.settings.rows.length)", timeout=30)
            done = 0
            for id_, read, key in ROWS:
                r = row(p, id_)
                if not r:
                    ctx.note(f"{NAMES[w]}: {id_} isn't shown here (left alone)")
                    continue
                # (no cloud copy kept here: the folder switch can't read on whatever it says; 0.66.9 still offers it, later builds don't)
                if id_ == "drive_make" and not lua_get(ctx, w, 'require("drive").keep_on()'):
                    ctx.note(f"{NAMES[w]}: drive_make skipped: this computer keeps no cloud copy (drive_root off)")
                    continue
                before, was = lua_get(ctx, w, read), snap(ctx, w, key)
                ctx.cleanups.append(lambda w=w, key=key, was=was: restore(ctx, w, key, was))
                p.go("settings/" + r["sec"])
                ok = p.ev("(id) => { const b = document.querySelector('.sstab[data-tab=\"settings\"] [data-id=\"' + id + '\"] input[type=checkbox]'); if (!b || b.disabled) return false; b.click(); return true; }", id_)
                ctx.check(ok, f"{NAMES[w]}: {id_}'s switch wasn't there to press")
                ctx.wait(f"{NAMES[w]}: {id_} read back as {not before}", lambda: lua_get(ctx, w, read) == (not before), timeout=20, every=1)
                p.wait(f"{id_} in the topic", "([id, v]) => { const r = (ssTabs.topics.settings.rows || []).find((x) => x.id === id); return r && r.value === v; }", [id_, not before], timeout=20)
                ctx.note(f"{NAMES[w]}: {id_} {before} -> {not before} from the page, read back in REAPER")
                put_back(ctx, w, id_, before, read, p)
                restore(ctx, w, key, was)
                done += 1
            # a number: the latency check's input (only which input the bursts would come back on; nothing plays)
            r = row(p, "latency_input")
            if r:
                before = lua_get(ctx, w, 'require("calibrate").model().input')
                ctx.cleanups.append(lambda w=w, before=before: ctx.raw(w, f'local band = LV.lib(); require("calibrate").set_input({int(before)}); return LV.out(true)'))
                p.go("settings/advanced")
                want = 7 if before != 7 else 8
                p.ev("([n]) => { const e = document.querySelector('.sstab[data-tab=\"settings\"] [data-id=\"latency_input\"] input'); e.value = String(n); e.dispatchEvent(new Event('change')); return 1; }", [want])
                ctx.wait(f"{NAMES[w]}: the latency input read back as {want}", lambda: lua_get(ctx, w, 'require("calibrate").model().input') == want, timeout=20, every=1)
                ctx.raw(w, f'local band = LV.lib(); require("calibrate").set_input({int(before)}); return LV.out(true)')
                ctx.note(f"{NAMES[w]}: latency input {before} -> {want} from the page, read back, put back")
                done += 1
            ctx.check(done >= 2, f"{NAMES[w]}: fewer than two rows could be checked ({done})")
            p.no_errors()


def put_back(ctx, w, id_, before, read, p):
    """The row as it was, from the page as a person would (restore() then makes its key exactly what it was)."""
    if lua_get(ctx, w, read) == before:
        return
    p.act("settings", {"set": {"id": id_, "value": before}})
    ctx.wait(f"{NAMES[w]}: {id_} back to {before}", lambda: lua_get(ctx, w, read) == before, timeout=20, every=1)


@scenario("settings2: no token on the topic; Prepare reads, never changes", "rt-settings2 checks 4-5")
def topic_and_prepare(ctx):
    for w in ctx.on:
        with page(ctx, w, "settings/advanced") as p:
            p.wait("the settings topic", "() => !!(ssTabs.topics.settings && ssTabs.topics.settings.rows)", timeout=30)
            raw = p.ev("() => JSON.stringify(ssTabs.topics.settings)")
            ctx.check(not re.search(r"tskey-(api|auth)-[A-Za-z0-9]", raw), f"{NAMES[w]}: a Tailscale key is in the settings topic")
            nets = lua_get(ctx, w, 'require("services").tailscale_token_nets()')
            r = row(p, "ts_add")
            ctx.check(r is not None and r.get("value") in (True, None), f"{NAMES[w]}: the token row says more than whether one is set: {r}")
            ctx.note(f"{NAMES[w]}: the topic says a token is {'set' if r and r.get('value') else 'not set'} ({len(nets or [])} network(s) kept); no key in it")
            # a refused change is said on the page: a value outside its row
            p.act("settings", {"set": {"id": "latency_input", "value": "lots"}})
            p.wait("the refusal said", "() => { const s = ssTabs.topics.settings.said; return s && s.bad && /not a number/.test(s.text); }", timeout=20)
            # Prepare this project: the checklist only (the page's Continue is never pressed)
            p.go("health/prepare")
            m = p.wait("the Prepare checklist", "() => { const m = ssTabs.topics.settings && ssTabs.topics.settings.prep; return m ? { n: (m.rows || []).length, todo: (m.rows || []).filter((r) => r.todo).length, shared: !!m.shared } : null; }", timeout=60)
            ctx.note(f"{NAMES[w]}: Prepare this project lists {m['n']} row(s), {m['todo']} it would change (shared: {m['shared']}); not continued")
            p.act("settings", {"prep": "close"})
            p.no_errors()
