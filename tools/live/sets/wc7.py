"""rt-wp79 (WP7 of docs/rt/rt-parity.md, docs/rt/rt-wp79.md): the Studio tab's Projects leftovers on a real REAPER through each computer's own
web page (headless Chrome, fake devices; sets/_web.py). Only the safe ones: Keep every project on and off again (read back in REAPER and in the
studio's ignore file, which ends as it was), Open a room (a side room this set makes, opened from the project's menu, then its tab closed
without saving and the room archived), New from template (when the studio has one: the new tab is closed without saving), and Remove this
folder on a folder this set makes. Delete my local copy is never pressed: no real project is deleted. Run on any computers: `--on d,l`
(c2-c4 on the first one only)."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._web import page, wsetup

SONG = "WC Checks"
setup = wsetup
STAMP = time.strftime("%H%M%S")

PRE = """
local band = LV.lib()
local b = band.binding(P)
local cfg = band.for_tab(band.settings(), b)
"""


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def solo(ctx):
    return ctx.on[0]


def menu_button(p, song, label):
    """Press a button in a project's ⋯ menu on the Studio tab (opening the menu first, as a person does)."""
    return p.ev("""([song, label]) => {
  const li = [...document.querySelectorAll('.hproj')].find((x) => x.querySelector('.hpname').textContent === song);
  if (!li) return 'no card';
  const det = li.querySelector('details.hpmore'); if (det) det.open = true;
  const b = [...li.querySelectorAll('.hpmenu button')].find((x) => x.textContent === label);
  if (!b) return 'no button: ' + [...li.querySelectorAll('.hpmenu button')].map((x) => x.textContent).join(', ');
  b.click(); return true; }""", [song, label])


@scenario("c1 Keep every project: on and off from the page", "rt-wp79 WP7 1", needs=())
def keep_all(ctx):
    for w in ctx.on:
        before = lv(ctx, w, 'return LV.out(require("songsync").keep_all())')
        ign = lv(ctx, w, 'return LV.out(band.read(cfg.root .. "/.stignore") or "")')
        ctx.cleanups.append(lambda w=w, before=before: lv(ctx, w, f'require("songsync").set_keep_all(cfg, {str(before).lower()}) return LV.out(true)'))
        with page(ctx, w, "studio/overview") as p:
            p.wait("the lobby", "() => !!ssTabs.topics.lobby && !!document.querySelector('.hkeepall') && !document.querySelector('.hkeepall').hidden", timeout=45)
            shown = p.ev("() => document.querySelector('.hkeepall input').checked")
            ctx.check(shown == before, f"{NAMES[w]}: the page shows Keep every project {shown}, REAPER says {before}")
            for want in (not before, before):  # (there and back at once: on, a project or two may start coming in full for those seconds)
                p.ev("() => { document.querySelector('.hkeepall input').click(); return 1; }")
                ctx.wait(f"{NAMES[w]}: keep_all read back as {want}", lambda: lv(ctx, w, 'return LV.out(require("songsync").keep_all())') == want, timeout=20, every=1)
                p.wait(f"the lobby saying {want}", "(v) => !!(ssTabs.topics.lobby || {}).keep_all === v", want, timeout=30)
                ctx.note(f"{NAMES[w]}: Keep every project {not want} -> {want} from the page, read back in REAPER and on the topic")
            after = lv(ctx, w, 'return LV.out(band.read(cfg.root .. "/.stignore") or "")')
            ctx.check(after == ign, f"{NAMES[w]}: the studio's ignore file isn't back as it was ({len(ign)} -> {len(after)} bytes)")
            p.no_errors()


@scenario("c2 Open a room from the project's menu", "rt-wp79 WP7 2", needs=())
def open_room(ctx):
    w = solo(ctx)
    # (a name of this try's own: a retry within the same minute found the last try's archived room and couldn't make one. 0.66.10 run)
    name = "WC7 " + time.strftime("%H%M%S") + "-" + str(int(time.time() * 1000) % 1000)

    def close_tab():
        lv(ctx, w, f"""
for i = 0, 99 do
  local q = reaper.EnumProjects(i); if not q then break end
  local _, s = reaper.GetProjExtState(q, "BandSync", "song"); local _, r = reaper.GetProjExtState(q, "BandSync", "room")
  if s == b.song and r == {lua_str(name)} then LV.load_into(q, LV.empty_rpp()); reaper.SelectProjectInstance(q); reaper.Main_OnCommand(40860, 0); break end
end
reaper.SelectProjectInstance(P)
return LV.out(true)""", timeout=60)

    def tidy():
        close_tab()
        lv(ctx, w, f'require("rooms").bin(cfg, b.song, {lua_str(name)}, cfg.user) return LV.out(true)')
    ctx.cleanups.append(tidy)  # (before the room is made: whatever fails after, it's closed and archived)
    made = lv(ctx, w, f"""
local p, why = require("rooms").create(P, cfg, b, {lua_str(name)})
reaper.SelectProjectInstance(P)
return LV.out(p and true or tostring(why))""", timeout=90)
    ctx.check(made is True, f"{NAMES[w]}: the side room wasn't made: {made}")
    close_tab()  # (closed again: the page opens it)
    ctx.check(not lv(ctx, w, f'return LV.out(require("rooms").tab(b.song, {lua_str(name)}) ~= nil)'), f"{NAMES[w]}: the room's tab is still open")
    with page(ctx, w, "studio/overview") as p:
        p.wait("the room in the project's menu", "([s, r]) => { const h = ssTabs.topics.home; const x = h && (h.projects || []).find((q) => q.name === s); return !!(x && (x.roomnames || []).includes(r)); }",
               [ctx.song, name], timeout=90)
        r = menu_button(p, ctx.song, "Open room " + name)
        ctx.check(r is True, f"{NAMES[w]}: {r}")
        ctx.wait(f"{NAMES[w]}: the room's tab open in REAPER", lambda: lv(ctx, w, f'return LV.out(require("rooms").tab(b.song, {lua_str(name)}) ~= nil)'), timeout=60, every=2)
        # (the opened tab's own Live sync answers the page from now on: 0.66.10 kept "opening..." in the old tab's script, so the page was never
        # told. From 0.66.11 it's in ExtState and the new one says it too; either way the page must show the room it's in now)
        said = p.wait("the page says it's opening, or shows the room", """(r) => { const h = ssTabs.topics.home; if (!h) return null;
  if (h.opened && h.opened.room === r) return 'said: ' + (h.opened.said || 'opening ' + h.opened.song + ' / ' + h.opened.room);
  return h.room === r ? 'shows: in ' + h.song + ' / ' + h.room : null; }""", name, timeout=45)
        ctx.note(f"{NAMES[w]}: Open room {name} from the page: its tab opened; the page {said[:160]!r}")
        p.no_errors()


@scenario("c3 New from template (when the studio has one)", "rt-wp79 WP7 3", needs=())
def from_template(ctx):
    w = solo(ctx)
    ts = lv(ctx, w, 'return LV.out(require("extras").templates(cfg))') or []
    if not ts:
        raise Skip(f"{NAMES[w]}: the studio has no template (Mixes > Save as studio template makes one)")
    n0 = ctx.raw(w, "local n = 0 while reaper.EnumProjects(n) do n = n + 1 end return LV.out(n)")

    def tidy():  # (the new untitled tab: emptied and closed, nothing saved; the test song back in front)
        ctx.raw(w, f"""
local n = 0 while reaper.EnumProjects(n) do n = n + 1 end
if n > {n0} then local q = reaper.EnumProjects(n - 1); LV.load_into(q, LV.empty_rpp()); reaper.SelectProjectInstance(q); reaper.Main_OnCommand(40860, 0) end
local p = LV.proj(SONG); if p then reaper.SelectProjectInstance(p) end
return LV.out(true)""", 60)
    ctx.cleanups.append(tidy)
    with page(ctx, w, "studio/overview") as p:
        p.wait("New from template", "() => { const s = document.querySelector('.htmpl'); return s && !s.hidden && s.options.length > 1; }", timeout=45)
        p.ev("(t) => { const s = document.querySelector('.htmpl'); s.value = t; s.dispatchEvent(new Event('change')); return 1; }", ts[0])
        ctx.wait(f"{NAMES[w]}: a new tab", lambda: ctx.raw(w, "local n = 0 while reaper.EnumProjects(n) do n = n + 1 end return LV.out(n)") > n0, timeout=30, every=1)
        said = p.wait("the page says so", "() => { const s = (ssTabs.topics.lobby || {}).said; return s && /template/.test(s.text) ? s.text : null; }", timeout=30)
        ctx.note(f"{NAMES[w]}: New from template {ts[0]!r}: a new tab; the page says {said!r}")
        p.no_errors()
    tidy()


@scenario("c4 Remove this folder (one this set makes)", "rt-wp79 WP7 4", needs=())
def remove_folder(ctx):
    w = solo(ctx)
    name = "WC7 Folder " + STAMP
    path = f'cfg.root .. "/_band/folders/" .. {lua_str(name)} .. ".json"'
    ctx.cleanups.append(lambda: lv(ctx, w, f'if reaper.file_exists({path}) then band.remove({path}) end return LV.out(true)'))
    with page(ctx, w, "studio/overview") as p:
        p.wait("the projects bar", "() => !!document.querySelector('.hnewfolder')", timeout=45)
        p.ev("(n) => { document.querySelector('.hnewfolder').click(); const f = document.querySelector('.hform input[maxlength=\"60\"]'); f.value = n; f.form.requestSubmit(); return 1; }", name)
        ctx.wait(f"{NAMES[w]}: the folder's file made", lambda: lv(ctx, w, f"return LV.out(reaper.file_exists({path}))"), timeout=30, every=1)
        p.ev("() => { document.querySelector('.hseg button[data-view=folders]').click(); return 1; }")
        p.wait("the empty folder with Remove", "(n) => !!document.querySelector('.hfolderhead[data-folder=\"' + n + '\"] .hrmfolder')", name, timeout=45)
        p.ev("(n) => { document.querySelector('.hfolderhead[data-folder=\"' + n + '\"] .hrmfolder').click(); return 1; }", name)  # (its confirm(): accepted by sets/_web.py)
        ctx.wait(f"{NAMES[w]}: the folder's file gone", lambda: not lv(ctx, w, f"return LV.out(reaper.file_exists({path}))"), timeout=30, every=1)
        p.wait("the folder gone from the page", "(n) => !(ssTabs.topics.home.folders || []).includes(n)", name, timeout=45)
        ctx.note(f"{NAMES[w]}: folder {name!r} made and removed from the page")
        p.no_errors()
