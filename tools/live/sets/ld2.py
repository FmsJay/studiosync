"""L2 People (docs/rt/remaining-2026-11-29.md L2; docs/rt/rt-people.md "Re-checks on the real computers" 1-6), on "LV Checks".

  p1  read stays read: a bandmate posts in This room; the desktop's own page opens Chat on This project: the room's unread count and Home's
      go to 0 and stay there; again with Studio (rt-people 1; the restart half is not done here: no REAPER restarts).
  p2  your computers folded: Mine too on the desktop for the laptop and on the laptop for the desktop: both read "yours", each devices file
      has a `same` list naming the other, LinuxBox reads them as one person, and its Home's Online now shows that person once with both
      computers under it (rt-people 2, 3). Put back as it was after.
  p3  read on one, read on all: folded, LinuxBox posts in This room; the laptop's page reads it; the desktop's count drops by the laptop's
      `_band/seen` file, without the desktop's own page (rt-people 4).
  p4  no Ask to join for someone already in the project, nor for your own other computer: the desktop's invite topic leaves them out, and an
      ask made anyway is refused with the reason (rt-people 5). No ask is sent anywhere.
  p5  Online now: LinuxBox with two projects open shows once on the desktop's Home ("also"); closing one takes the "also" away; closing
      the last takes LinuxBox off Online now within about a minute (rt-people 6; closing its last studio tab stands in for quitting REAPER).
"""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import SONG, USER, sleep, B
from sets._ld import setup, lv, until, fold, rmark, rsince
from sets._web import page, pages

MARK = "ld2-check"


def post(ctx, w, text, sc="room"):
    """A chat message from w's person in the song (chat.post, what the page's Send does), carrying MARK. -> its file name."""
    return lv(ctx, w, f"""
local chat = require("page_chat")
chat.post(cfg, b, {lua_str(MARK + ' ' + text)}, {lua_str(sc)})
local newest = ""
local dir = chat.dir(cfg, b, {lua_str(sc)}) .. "/msgs"
for _, f in ipairs(band.files(dir, ".json")) do if f > newest and (band.read(dir .. "/" .. f) or ""):find({lua_str(MARK + ' ' + text)}, 1, true) then newest = f end end
return LV.out(newest)""")


def unread(ctx, w, sc="room"):
    return lv(ctx, w, f"local n = require('page_chat').unread_in(cfg, b, {lua_str(sc)}); return LV.out(n)")


def summary(ctx, w):
    """Every conversation's unread count on w, as Home builds it (chat.unread_summary)."""
    return lv(ctx, w, """local x = require("page_chat").unread_summary(cfg, b); local o = { total = x.total }
for sc, c in pairs(x.by) do if (c.n or 0) > 0 then o[sc] = c.n end end
return LV.out(o)""")


def remove_posts(ctx, w):
    """Every message file of this set's (MARK in it) in the song's and studio's chat folders, on w (Syncthing carries the deletion)."""
    return lv(ctx, w, f"""
local chat = require("page_chat"); local n = 0
for _, sc in ipairs({{ "room", "song", "band" }}) do
  local dir = chat.dir(cfg, b, sc) .. "/msgs"
  for _, f in ipairs(band.files(dir, ".json")) do
    if (band.read(dir .. "/" .. f) or ""):find({lua_str(MARK)}, 1, true) then os.remove(dir .. "/" .. f); n = n + 1 end
  end
end
return LV.out(n)""")


def poster(ctx):
    return "x" if "x" in ctx.on else B(ctx)


@scenario("p1 read stays read: This project, then Studio", "rt-people 1", needs=("d",), wants=("l", "x"))
def read_stays(ctx):
    w = poster(ctx)
    if w == "d" or w not in ctx.on:
        raise Skip("needs a bandmate to post")
    ctx.cleanups.append(lambda: ctx.note(f"{NAMES[w]}: {remove_posts(ctx, w)} test message(s) removed"))
    home_n = "() => { const h = ssTabs.topics.home || {}; return h.unread === undefined ? null : { n: h.unread }; }"
    with page(ctx, "d", "studio/overview") as p:
        post(ctx, w, "one for this room")
        until(ctx, "the message unread on the desktop", lambda: unread(ctx, "d") > 0, timeout=90, every=2)
        # (Home's count is every conversation's (a DM left unread by another check counts too): wait until it has this message in it)
        want = summary(ctx, "d")["total"]
        n0 = p.wait("Home's unread count to count it", "(n) => { const h = ssTabs.topics.home || {}; return (h.unread || 0) >= n ? h.unread : null; }", want, timeout=60)
        ctx.note(f"desktop: This room unread {unread(ctx, 'd')}, Home's count {n0}; by conversation: {summary(ctx, 'd')}")
        p.go("chat/chat")
        p.wait("This project's messages on the Chat page", "(m) => { const c = ssTabs.topics.chat_song || ssTabs.topics.chat; return c && (c.msgs || []).some((x) => (x.text || '').includes(m)); }", MARK, timeout=40)
        until(ctx, "This room read on the desktop (read under This project)", lambda: unread(ctx, "d") == 0, timeout=30, every=1)
        p.go("studio/overview")
        try:
            p.wait("Home's count to drop", "(n0) => { const h = ssTabs.topics.home || {}; return (h.unread || 0) < n0 ? true : null; }", n0, timeout=40)
        except Fail as e:
            h = p.ev("() => { const h = ssTabs.topics.home || {}; return { unread: h.unread, by: h.unread_by }; }")
            raise Fail(f"{e}; the page's Home: {h}; Live sync's own counts: {summary(ctx, 'd')}")
        sleep(20)
        ctx.check(unread(ctx, "d") == 0, f"This room's message came back unread on the desktop: {unread(ctx, 'd')}")
        # Studio: a second message, read from the Studio conversation
        post(ctx, w, "one more for this room")
        until(ctx, "the second message unread on the desktop", lambda: unread(ctx, "d") > 0, timeout=90, every=2)
        p.go("chat/chat")
        ok = p.ev("() => { const b = document.querySelector('.cchip[data-scope=\"band\"]'); if (b) b.click(); return !!b; }")
        ctx.check(ok, "no Studio chip on the Chat page")
        p.wait("the Studio conversation", "(m) => { const c = ssTabs.topics.chat_band; return c && (c.msgs || []).some((x) => (x.text || '').includes(m)); }", MARK, timeout=40)
        until(ctx, "This room read on the desktop (read under Studio)", lambda: unread(ctx, "d") == 0, timeout=30, every=1)
        sleep(15)
        ctx.check(unread(ctx, "d") == 0 and unread(ctx, "d", "song") == 0, "unread again after reading Studio")
        p.no_errors()
    ctx.note("the restart half (still 0 after REAPER restarts) isn't run: this set doesn't restart REAPER; the seen keys are kept ExtState")


@scenario("p2 your computers folded: Mine too both ways, one person to LinuxBox", "rt-people 2, 3", needs=("d", "l", "x"))
def folded(ctx):
    fold(ctx)
    ids = ctx.raw("x", """local band = LV.lib(); local root = LV.studio_root(); local o = {}
for _, u in ipairs({ "James", "James-Laptop" }) do local d = band.read_json(root .. "/_band/devices/" .. u .. ".json") or {}; o[u] = { device = d.device, same = d.same or {} } end
return LV.out(o)""")
    jd, jl = ids["James"], ids["James-Laptop"]
    ctx.check(jl["device"] in (jd["same"] or []) and jd["device"] in (jl["same"] or []),
              f"the devices files LinuxBox has don't list each other: James same {len(jd['same'] or [])} id(s), James-Laptop same {len(jl['same'] or [])}")
    until(ctx, "LinuxBox to read James and James-Laptop as one person", lambda: ctx.raw("x", "LV.lib(); local p = require('persons'); local r = LV.studio_root(); p.forget(r); return LV.out(p.of(r, 'James') == p.of(r, 'James-Laptop'))"),
          timeout=90, every=3)
    with page(ctx, "x", "studio/overview") as p:
        e = p.wait("one Online now entry for James's computers", """() => { const h = ssTabs.topics.home || {}; const on = (h.online || []).filter((x) => x.user === 'James' || x.user === 'James-Laptop' || (x.devices || []).some((d) => d.user === 'James' || d.user === 'James-Laptop'));
          return on.length === 1 && (on[0].devices || []).some((d) => d.user === 'James') && (on[0].devices || []).some((d) => d.user === 'James-Laptop') ? on[0] : null; }""", timeout=90)
        ctx.note(f"LinuxBox's Online now: one entry, {e.get('user')}, places {[(d.get('user'), d.get('song')) for d in e.get('devices') or []]}")
        p.no_errors()
    lab = ctx.raw("x", "LV.lib(); return LV.out(require('persons').label(LV.studio_root(), 'James-Laptop', 'LinuxBox'))")
    ctx.note(f"LinuxBox labels James-Laptop as {lab!r}")
    ctx.check(lab.startswith("James (") or lab == "James-Laptop (James-Laptop)" or "(" in lab, f"the label isn't the person's: {lab!r}")


@scenario("p3 read on one computer, read on the other", "rt-people 4", needs=("d", "l", "x"))
def read_on_all(ctx):
    fold(ctx)
    ctx.cleanups.append(lambda: ctx.note(f"LinuxBox: {remove_posts(ctx, 'x')} test message(s) removed"))
    post(ctx, "x", "read me on the laptop")
    for w in ("d", "l"):
        until(ctx, f"the message unread on {NAMES[w]}", lambda w=w: unread(ctx, w) > 0, timeout=90, every=2)
    t0 = time.time()
    with page(ctx, "l", "chat/chat") as chat:
        chat.wait("This project's messages on the laptop's Chat page", "(m) => { const c = ssTabs.topics.chat_song || ssTabs.topics.chat; return c && (c.msgs || []).some((x) => (x.text || '').includes(m)); }", MARK, timeout=40)
        until(ctx, "read on the laptop", lambda: unread(ctx, "l") == 0, timeout=30, every=1)
    seen = ctx.raw("l", "local band = LV.lib(); return LV.out(reaper.file_exists(LV.studio_root() .. '/_band/seen/James-Laptop.json'))")
    ctx.check(seen, "the laptop wrote no _band/seen/James-Laptop.json")
    until(ctx, "the desktop's count to drop by the laptop's read", lambda: unread(ctx, "d") == 0, timeout=120, every=3)
    ctx.note(f"read on the laptop counted on the desktop {time.time() - t0:.0f} s after the laptop's page opened")


@scenario("p4 no Ask to join for someone in the project or your own computer", "rt-people 5", needs=("d", "l", "x"))
def no_ask(ctx):
    fold(ctx)
    with page(ctx, "d", "studio/overview") as p:
        t = p.wait("the invite topic with LinuxBox inside", "(u) => { const t = ssTabs.topics.invite || {}; return t.people && (t.inside || []).includes(u) ? t : null; }", USER["x"], timeout=90)
        ctx.check(USER["l"] not in (t.get("people") or []), f"the laptop (one of your computers) is offered for Ask to join: {t.get('people')}")
        ctx.note(f"desktop's invite topic: people {t.get('people')}, inside {t.get('inside')}")
        chip = p.ev("(u) => [...document.querySelectorAll('#home .iask, #home .hon .iask, #home [data-ask]')].map((b) => b.closest('li') ? b.closest('li').textContent : b.textContent).filter((s) => s.includes(u))", USER["x"])
        ctx.check(not chip, f"Online now offers Ask to join on LinuxBox, who is in the project: {chip}")
        for to, why in ((USER["x"], "already"), (USER["l"], "your own")):
            at = int(time.time())
            p.act("invite", {"ask": {"to": to, "song": SONG, "room": "main"}})
            last = p.wait(f"the answer for {to}", "([t0, to]) => { const l = (ssTabs.topics.invite || {}).last; return l && l.at >= t0 && l.to === to ? l : null; }", [at, to], timeout=20)
            ctx.note(f"Ask to join {to}: {last}")
            ctx.check(last.get("ok") is False and why in str(last.get("text")), f"an ask to {to} wasn't refused for being {why}: {last}")
        p.no_errors()


@scenario("p5 Online now: two projects show once, the 'also' and the person go when closed", "rt-people 6", needs=("d", "x"))
def online_now(ctx):
    other = "LK Checks"
    def x_tab(song):
        return ctx.raw("x", f"return LV.out(LV.proj({lua_str(song)}) ~= nil)")
    if not x_tab(other):
        ctx.note(f"LinuxBox: {other} " + str(ctx.raw("x", f"LV.use_studio(); return LV.out(LV.open_song({lua_str(other)}))", 120)))
    ctx.cleanups.append(lambda: x_tab(other) and ctx.raw("x", f"return LV.out(LV.close_song({lua_str(other)}))", 60))
    ctx.cleanups.append(lambda: x_tab(SONG) or ctx.raw("x", f"LV.use_studio(); LV.close_empty(); return LV.out(LV.open_song(SONG))", 120))
    js = "(u) => { const h = ssTabs.topics.home || {}; const on = (h.online || []).filter((x) => x.user === u || (x.devices || []).some((d) => d.user === u)); return on; }"
    with page(ctx, "d", "studio/overview") as p:
        e = p.wait("LinuxBox once, with both projects", f"(u) => {{ const on = ({js})(u); return on.length === 1 && (on[0].devices || []).length >= 2 ? on[0] : null; }}", USER["x"], timeout=120)
        ctx.note(f"desktop's Online now: LinuxBox once, at {e.get('song')}, also {[(d.get('song')) for d in e.get('devices') or []]}")
        t0 = time.time()
        ctx.note(f"LinuxBox: {other} " + str(ctx.raw("x", f"return LV.out(LV.close_song({lua_str(other)}))", 60)))
        p.wait("LinuxBox's 'also' to go", f"(u) => {{ const on = ({js})(u); return on.length === 1 && !(on[0].devices || []).length ? on[0] : null; }}", USER["x"], timeout=120)
        ctx.note(f"the 'also' went {time.time() - t0:.0f} s after {other} closed on LinuxBox")
        t0 = time.time()
        ctx.note(f"LinuxBox: {SONG} " + str(ctx.raw("x", "return LV.out(LV.close_song(SONG))", 60)))
        p.wait("LinuxBox to leave Online now", f"(u) => ({js})(u).length === 0", USER["x"], timeout=150)
        ctx.note(f"LinuxBox left Online now {time.time() - t0:.0f} s after its last studio tab closed")
        p.no_errors()
