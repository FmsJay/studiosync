"""rt-webchecks 3: the web Chat (docs/rt/rt-chat2.md) on a real REAPER (headless Chrome, fake devices; sets/_web.py): a direct message and a
file dropped on the Studio chip, each through the real Syncthing to the other computer's disk; a program refused, by name and by its first
bytes; channels made, renamed and archived. Files are small (a 9 KB WAV of silence); the 150 MB upload waits. Single computer (its pages)
with the desktop's disk read for the round trip: `--on l --song "WC Checks"`; the two-computer parts (the desktop's own page, a link-only DM
file and Save): `--on d,l`. Everything this set writes carries "wc-check" and is taken away after."""
import base64, hashlib, json, pathlib, struct, time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import sleep, USER
from sets._web import page, pages, wsetup

SONG = "WC Checks"
setup = wsetup
MARK = "wc-check"
DESK_ROOT = "J:/Portable Workstation/StudioSync Smiley Studios"  # (the desktop's copy of the studio folder: read only, for the round trip)


def solo(ctx):
    return "l" if "l" in ctx.on else ctx.on[0]


def wav_bytes(secs=0.1, rate=44100):
    """A WAV of silence (no tone: nothing to hear even if someone opens it)."""
    n = int(secs * rate)
    data = b"\x00\x00" * n
    return b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 1, 1, rate, rate * 2, 2, 16) + b"data" + struct.pack("<I", len(data)) + data


def root(ctx, w):
    return ctx.do(w, "local band = LV.lib(); return LV.out(band.settings().root)")


def ls(ctx, w, rel):
    """{name: size} of the files in <studio>/rel on w."""
    r = ctx.do(w, f"""
local band = LV.lib(); local d = band.settings().root .. "/" .. {lua_str(rel)}
local o = {{}}
for i = 0, 999 do local f = reaper.EnumerateFiles(d, i); if not f then break end; local h = io.open(d .. "/" .. f, "rb"); if h then o[f] = h:seek("end"); h:close() end end
return LV.out(o)""")
    return r if isinstance(r, dict) else {}


def read(ctx, w, rel):
    return ctx.do(w, f"local band = LV.lib(); return LV.out(band.read(band.settings().root .. '/' .. {lua_str(rel)}) or false)")


def desk(rel):
    """The desktop's copy of a studio file (its disk, read here: nothing runs on the desktop)."""
    p = pathlib.Path(DESK_ROOT) / rel
    return p.read_bytes() if p.exists() else None


def desk_ls(rel):
    p = pathlib.Path(DESK_ROOT) / rel
    return {f.name: f.stat().st_size for f in p.iterdir() if f.is_file()} if p.is_dir() else {}


def remove_mine(ctx, w, rel):
    """Every file under <studio>/rel/msgs and rel/files of this set's own (its text or name has MARK), on w."""
    return ctx.do(w, f"""
local band = LV.lib(); local base = band.settings().root .. "/" .. {lua_str(rel)}
local n = 0
for _, sub in ipairs({{ "msgs", "files" }}) do
  local d = base .. "/" .. sub
  local names = {{}}
  for i = 0, 9999 do local f = reaper.EnumerateFiles(d, i); if not f then break end; names[#names + 1] = f end
  for _, f in ipairs(names) do
    local t = sub == "msgs" and (band.read(d .. "/" .. f) or "") or f
    if t:find({lua_str(MARK)}, 1, true) then os.remove(d .. "/" .. f); n = n + 1 end
  end
end
return LV.out(n)""")


def chips(p):
    return p.ev("() => [...document.querySelectorAll('.cchip')].map((b) => ({ t: b.textContent, scope: b.dataset.scope || null, person: b.dataset.person || null }))")


def drop_file(p, selector, name, data):
    """A file dropped on an element, as a drag from the desktop drops it (a DataTransfer with the File)."""
    return p.ev("""([sel, name, b64]) => {
      const el = document.querySelector(sel); if (!el) return 'no ' + sel;
      const bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
      const dt = new DataTransfer(); dt.items.add(new File([bytes], name, { type: 'application/octet-stream' }));
      for (const t of ['dragenter', 'dragover', 'drop']) el.dispatchEvent(new DragEvent(t, { bubbles: true, cancelable: true, dataTransfer: dt }));
      return true;
    }""", [selector, name, base64.b64encode(data).decode()])


def alerts(p):
    """Collect the page's alert() texts (window.__alerts) instead of Playwright's dialog handler answering them."""
    p.ev("() => { window.__alerts = []; window.alert = (t) => { window.__alerts.push(String(t)); }; }")


def topic_msgs(p, topic):
    t = p.topic(topic) or {}
    return t.get("msgs") or []


@scenario("c1 a file on the Studio chip, through Syncthing; programs refused", "rt-chat2 5, 6", needs=("l",))
def studio_file(ctx):
    w = solo(ctx)
    ctx.cleanups.append(lambda: remove_mine(ctx, w, "_band/chat"))
    wav = wav_bytes()
    name = f"{MARK}-{int(time.time())}.wav"
    with page(ctx, w, "chat/chat") as p:
        alerts(p)
        p.wait("the Studio chip", "() => !!document.querySelector('.cchip[data-scope=band]')", timeout=20)
        p.pg.click(".cchip[data-scope=band]")
        before = ls(ctx, w, "_band/chat/files")
        r = drop_file(p, ".cchip[data-scope=band]", name, wav)
        ctx.check(r is True, f"the drop: {r}")
        key = ctx.wait("the file in the studio's chat folder", lambda: next((f for f in ls(ctx, w, "_band/chat/files") if f not in before and f.endswith(name)), None), timeout=30, every=1)
        ctx.note(f"_band/chat/files/{key} ({ls(ctx, w, '_band/chat/files')[key]} bytes)")
        ctx.check(ls(ctx, w, "_band/chat/files")[key] == len(wav), "its size isn't the WAV's")
        m = p.wait("the message on the page", "(n) => { for (const k in ssTabs.topics) { const t = ssTabs.topics[k]; if (t && Array.isArray(t.msgs)) { const m = t.msgs.find((x) => x.file && x.file.name === n); if (m) return { text: m.text, file: m.file, user: m.user }; } } return null; }", name, timeout=20)
        ctx.note(f"the page shows: {m}")
        # the real Syncthing round trip: the desktop's disk
        t0 = time.time()
        got = ctx.wait("the file on the desktop's disk", lambda: desk(f"_band/chat/files/{key}"), timeout=180, every=2)
        ctx.note(f"on the desktop's disk {time.time() - t0:.0f} s later")
        ctx.check(hashlib.sha256(got).hexdigest() == hashlib.sha256(wav).hexdigest(), "the desktop's copy isn't the same bytes")
        # programs: an .exe by name (refused on the page), and a program's bytes named .wav (refused by Live sync)
        files0 = set(ls(ctx, w, "_band/chat/files"))
        drop_file(p, ".cchip[data-scope=band]", f"{MARK}.exe", b"MZ" + b"\x00" * 200)
        al = p.wait("the page's refusal of the .exe", "() => window.__alerts.length ? window.__alerts.slice() : null", timeout=10)
        ctx.note(f"the .exe: {al}")
        ctx.check(any(".exe" in a and "never programs" in a for a in al), f"the .exe wasn't refused on the page: {al}")
        p.ev("() => { window.__alerts = []; }")
        drop_file(p, ".cchip[data-scope=band]", f"{MARK}-x.wav", b"MZ" + b"\x90" * 4000)
        al = p.wait("Live sync's refusal of the renamed program", "() => window.__alerts.length ? window.__alerts.slice() : null", timeout=40)
        ctx.note(f"the program named .wav: {al}")
        ctx.check(any(f"{MARK}-x.wav" in a for a in al), f"the renamed program wasn't refused: {al}")
        sleep(2)
        left = [f for f in ls(ctx, w, "_band/chat/files") if f not in files0]
        ctx.check(not left, f"a refused file was left in the folder: {left}")
        p.no_errors()


@scenario("c2 a direct message, through Syncthing", "rt-chat2 1 (one way)", needs=("l",), wants=("d",))
def dm(ctx):
    w = solo(ctx)
    other = "James" if w != "d" else "James-Laptop"
    text = f"hi @{other} ({MARK} {int(time.time())})"
    with page(ctx, w, "chat/chat") as p:
        p.wait(f"{other}'s chip", "(n) => !!document.querySelector('.cchip[data-person=\"' + n + '\"]')", other, timeout=20)
        p.pg.click(f".cchip[data-person='{other}']")
        sc = p.wait("the DM open", "(n) => { const b = document.querySelector('.cchip[data-person=\"' + n + '\"]'); return b && b.dataset.scope && b.getAttribute('aria-pressed') === 'true' ? b.dataset.scope : null; }", other, timeout=20)
        dmid = sc.split(":", 1)[1]
        ctx.cleanups.append(lambda: remove_mine(ctx, w, f"_band/dm/{dmid}"))
        mem = json.loads(read(ctx, w, f"_band/dm/{dmid}/members.json") or "{}")
        ctx.note(f"DM {dmid}: members {mem.get('members')}")
        ctx.check(sorted(mem.get("members") or []) == sorted([USER[w], other]), f"the DM's members: {mem}")
        p.pg.fill("#text", text)
        p.pg.press("#text", "Enter")
        f = ctx.wait("the message file", lambda: next((n for n, s in ls(ctx, w, f"_band/dm/{dmid}/msgs").items() if MARK in (read(ctx, w, f"_band/dm/{dmid}/msgs/{n}") or "") and str(int(time.time()))[:6] in (read(ctx, w, f"_band/dm/{dmid}/msgs/{n}") or "")), None), timeout=20, every=1)
        ctx.note(f"_band/dm/{dmid}/msgs/{f}")
        t0 = time.time()
        got = ctx.wait("the message on the desktop's disk", lambda: desk(f"_band/dm/{dmid}/msgs/{f}"), timeout=180, every=2)
        ctx.note(f"on the desktop's disk {time.time() - t0:.0f} s later: {got[:160]!r}")
        ctx.check(text.encode() in got or json.dumps(text)[1:-1].encode() in got, "the desktop's copy hasn't the words")
        p.no_errors()
    if "d" in ctx.on and w != "d":
        with page(ctx, "d", "chat/chat") as q:
            badge = q.wait("an @ badge on James-Laptop's chip", "() => { const b = document.querySelector('.cchip[data-person=\"James-Laptop\"]'); return b && /@/.test(b.textContent) ? b.textContent : null; }", timeout=30)
            ctx.note(f"the desktop's chip: {badge!r}")
            q.pg.click(".cchip[data-person='James-Laptop']")
            q.wait("the words on the desktop's page", "(t) => document.body.innerText.includes(t)", text, timeout=20)
            q.wait("the badge cleared", "() => { const b = document.querySelector('.cchip[data-person=\"James-Laptop\"]'); return b && !/@/.test(b.textContent); }", timeout=20)
            q.no_errors()


@scenario("c3 channels: made, renamed, archived", "rt-chat2 2", needs=("l",), wants=("d",))
def channels(ctx):
    w = solo(ctx)
    name = f"{MARK}-{int(time.time()) % 100000}"
    with page(ctx, w, "chat/chat") as p:
        p.wait("the conversation list", "() => document.querySelectorAll('.cchip').length > 2", timeout=20)
        if not p.ev("() => !!document.querySelector('.cchip.cadd') && [...document.querySelectorAll('.cchip.cadd')].some((b) => b.textContent === '+ Channel')"):
            raise Skip(f"{NAMES[w]}'s user isn't the studio's owner or an admin here (no + Channel): run with the desktop's page (--on d,l)")
        p.answers += [name]
        p.pg.click(".cchip.cadd:has-text('+ Channel')")
        sc = p.wait("the channel's chip", "(n) => { const b = [...document.querySelectorAll('.cchip')].find((x) => x.textContent.startsWith('#' + n)); return b ? b.dataset.scope : null; }", name, timeout=20)
        cid = sc.split(":", 1)[1]
        ctx.cleanups.append(lambda: ctx.do(w, f"local band = LV.lib(); local d = band.settings().root .. '/_band/channels/{cid}'; os.remove(d .. '/channel.json'); os.remove(d); return LV.out(true)"))
        ch = json.loads(read(ctx, w, f"_band/channels/{cid}/channel.json"))
        ctx.note(f"_band/channels/{cid}/channel.json: {ch}")
        ctx.check(ch.get("name") == name and not ch.get("archived"), f"the channel's file: {ch}")
        t0 = time.time()
        ctx.wait("the channel on the desktop's disk", lambda: desk(f"_band/channels/{cid}/channel.json"), timeout=180, every=2)
        ctx.note(f"on the desktop's disk {time.time() - t0:.0f} s later")
        p.pg.click(f".cchip[data-scope='{sc}']")
        p.answers += [name + "b"]
        p.pg.click("button.tab:visible:has-text('Rename')")
        ctx.wait("renamed", lambda: json.loads(read(ctx, w, f"_band/channels/{cid}/channel.json")).get("name") == name + "b", timeout=20, every=1)
        p.answers += [""]
        p.pg.click("button.tab:visible:has-text('Archive')")
        ctx.wait("archived", lambda: json.loads(read(ctx, w, f"_band/channels/{cid}/channel.json")).get("archived") is True, timeout=20, every=1)
        p.wait("typing refused in the archived channel", "() => { const i = document.querySelector('#text'); return i && i.disabled; }", timeout=20)
        r = p.act("chat", {"scope": sc, "text": f"{MARK} into an archived channel"})
        sleep(3)
        msgs = ls(ctx, w, f"_band/channels/{cid}/msgs")
        ctx.check(not msgs, f"a message went into the archived channel: {msgs}")
        p.no_errors()


# ---- two computers ----

@scenario("c4 a DM file over the link only; Save", "rt-chat2 3", needs=("d", "l"))
def dm_file_link(ctx):
    """The laptop drops a WAV on James's chip with both in the song and room and the link up: it goes over the link only (nothing under the
    DM's files/ on either disk), the desktop's page shows its card, and Save puts it in Received files with the same bytes."""
    wav = wav_bytes(0.15)
    name = f"{MARK}-dm-{int(time.time())}.wav"
    with pages(ctx, ["d", "l"], "chat/chat") as ps:
        D, L = ps["d"], ps["l"]
        alerts(L)
        L.wait("James's chip", "() => !!document.querySelector('.cchip[data-person=\"James\"]')", timeout=20)
        L.pg.click(".cchip[data-person='James']")
        sc = L.wait("the DM open", "() => { const b = document.querySelector('.cchip[data-person=\"James\"]'); return b && b.dataset.scope ? b.dataset.scope : null; }", timeout=20)
        dmid = sc.split(":", 1)[1]
        ctx.cleanups.append(lambda: remove_mine(ctx, "l", f"_band/dm/{dmid}"))
        ctx.cleanups.append(lambda: remove_mine(ctx, "d", f"_band/dm/{dmid}"))
        drop_file(L, ".cchip[data-person='James']", name, wav)
        D.pg.click(".cchip[data-person='James-Laptop']") if D.ev("() => !!document.querySelector('.cchip[data-person=\"James-Laptop\"]')") else None
        card = D.wait("the file's card on the desktop's page", "(n) => [...document.querySelectorAll('#msgs li, .clist li')].some((li) => li.textContent.includes(n))", name, timeout=60)
        sleep(5)
        ctx.check(not [f for f in ls(ctx, "l", f"_band/dm/{dmid}/files") if name in f], "the laptop put the link-only file in the shared folder")
        ctx.check(not [f for f in ls(ctx, "d", f"_band/dm/{dmid}/files") if name in f], "the desktop has the file in the shared folder")
        D.pg.locator("li", has_text=name).locator("button:has-text('Save')").first.click()
        got = ctx.wait("the file in the desktop's Received files", lambda: ctx.do("d", f"local band = LV.lib(); local p = band.home() .. '/Received files/' .. {lua_str(name)}; local f = io.open(p, 'rb'); if not f then return LV.out(false) end; local s = f:read('a'); f:close(); return LV.out(#s)"), timeout=40, every=1)
        ctx.check(got == len(wav), f"Received files has {got} bytes, not {len(wav)}")
        ctx.cleanups.append(lambda: ctx.do("d", f"local band = LV.lib(); return LV.out(os.remove(band.home() .. '/Received files/' .. {lua_str(name)}) ~= nil)"))
        for q in ps.values():
            q.no_errors()
