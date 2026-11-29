"""rt-people2 (WP3 of docs/rt/rt-parity.md, docs/rt/rt-people2.md "Live check"): Invite a collaborator made on the desktop's own web page
(Studio > People), joined from LinuxBox's own page (Studio > Paste a join code), then taken out again, all in a scratch studio of its own
("LK Invite Test", never Chilio's or Smiley's) made the way lkfirst's is (services.new_band: a new Syncthing folder on the desktop, the OK
James gave lkfirst on 11-28). Also an invite link and Revoke from the page. Afterwards LinuxBox is taken out (removal.remove, as Who's here's
Remove), both tabs are closed, the scratch folder goes out of both computers' Syncthing (`cli config folders <id> delete` from inside REAPER,
as lkfirst), its folders to the Recycle Bin / trash, and each computer is back in Smiley Studios: the studio is as it was.
LinuxBox's Autostart is off, so its page is answered by Live sync in "LK Join" (lkjoin's ensure_join) and this tool ticks its joins as Autostart
would. Never printed: the invitation text, the invite link or any code (only their length and whether they hold the expected line)."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import sleep, USER
from sets._lk import setup
from sets._web import pages
from sets.lkjoin import ensure_join
from sets.lkfirst import st_cli, BIN

STUDIO = "LK Invite Test"
ROOT = f'(LV.studio_root():match("^(.*)[/\\\\][^/\\\\]+$") .. "/StudioSync " .. {lua_str(STUDIO)})'


def remove_scratch(ctx, w, fid):
    """The scratch studio out of w's list of studios and Syncthing, w back in Smiley Studios, its folder to the bin (lkfirst's remove_scratch,
    for this studio)."""
    r = ctx.raw(w, f"""local band = LV.lib()
local root = {ROOT}
band.use_band(LV.studio_root())
local keep = {{}}
for r0 in reaper.GetExtState("BandSync", "bands"):gmatch("[^|]+") do if not r0:find("StudioSync " .. {lua_str(STUDIO)}, 1, true) then keep[#keep + 1] = r0 end end
reaper.SetExtState("BandSync", "bands", table.concat(keep, "|"), true)
local pend = band.ext_json(band.SECTION, "joins pending") or {{}}
for r0 in pairs(pend) do if tostring(r0):find("StudioSync " .. {lua_str(STUDIO)}, 1, true) then pend[r0] = nil end end
band.set_ext_json(band.SECTION, "joins pending", pend, true)
local out = {{}}
""" + (st_cli(f"config folders {fid} delete") if fid else "local r = 'no id'\n") + """
out.st = r
""" + BIN + """out.gone = not reaper.file_exists(root .. "/_band/band.json") and #band.subdirs(root) == 0
return LV.out(out)""", 120)
    ctx.note(f"{NAMES[w]}: scratch studio removed: {r}")
    return r


def _x_trash():
    import subprocess
    from live import _x_ip, SSH
    subprocess.run(SSH + [f"studio@{_x_ip()}", f"sleep 5; for d in ~/'StudioSync {STUDIO}'*; do [ -e \"$d\" ] && gio trash \"$d\"; done; true"], capture_output=True, timeout=60)


def x_tick(ctx):
    return ctx.raw("x", "local band = LV.lib(); require('joins').tick(os.time()); return LV.out(true)")


def lobby_said(p, since):
    return p.wait("the page's answer", "(t0) => { const l = ssTabs.topics.lobby || {}; return l.said && l.said.at >= t0 ? l.said : null; }", since, timeout=30)


def secrets_in_state(p):
    """Whether the page's own /api/state (what any device with the studio's web token reads) holds a join code, a signed invitation or a link code."""
    return p.ev("""() => fetch('api/state').then((r) => r.text()).then((s) => ['studiosync-invite:', 'studiosync-join:', 'tskey-auth-', '&c='].filter((k) => s.includes(k)))""")


@scenario("k1 Invite a collaborator from the desktop's page, joined from LinuxBox's page, taken out again; an invite link and Revoke",
          "rt-people2 (WP3)", needs=("d", "x"))
def invite_join(ctx):
    setup(ctx)
    ensure_join(ctx)
    fid = {"id": None}
    ctx.cleanups.append(lambda: _x_trash())
    ctx.cleanups.append(lambda: [remove_scratch(ctx, w, fid["id"]) for w in ("x", "d")])
    r = ctx.raw("d", f"""local band = LV.lib(); local cfg = band.settings()
local root, why = require("services").new_band(cfg, {lua_str(STUDIO)})
if root then band.use_band(root) end
return LV.out({{ root = root or false, why = why, id = root and tostring(band.info(root).id) or false }})""", 60)
    ctx.note(f"desktop: new studio: {r}")
    ctx.check(r.get("root"), f"the scratch studio wasn't made: {r}")
    fid["id"] = r["id"]
    dmarks = ctx.log_marks(["d"])
    with pages(ctx, ["d", "x"], "studio/overview") as ps:
        D, X = ps["d"], ps["x"]
        # 1. the desktop's page: Studio > People, Make the invitation (a collaborator, has StudioSync)
        D.go("studio/people")
        D.wait("People in the scratch studio", "(s) => (document.querySelector('.people .hhello') || {}).textContent === 'People in ' + s", STUDIO, timeout=60)
        D.wait("Make the invitation enabled (Syncthing answering)", "() => { const b = document.querySelector('.people .pmake'); return b && !b.disabled; }", timeout=60)
        D.ev("() => { document.querySelector('.people input[name=pkind][value=member]').click(); document.querySelector('.people .pwho').value = 'has'; document.querySelector('.people .pmake').click(); }")
        text = D.wait("the invitation on the desktop's page", "() => { const t = document.querySelector('.people .ptext'); return t && t.value ? t.value : null; }", timeout=60)
        ctx.note(f"the desktop's page shows an invitation of {len(text)} characters; signed: {'studiosync-invite:' in text}")
        ctx.check("studiosync-invite:" in text, "the invitation has no signed invitation line (the link can't hear the ask here?)")
        leaked = secrets_in_state(D)
        ctx.check(not leaked, f"the desktop's /api/state holds {leaked}")
        logged = [l for l in ctx.log_since("d", dmarks) if "studiosync-invite:" in l or "studiosync-join:" in l]
        ctx.check(not logged, "the invitation text reached the desktop's log")
        # 2. LinuxBox's page: Paste a join code, Join
        t0 = int(time.time()) - 2
        X.go("studio/overview")
        X.ev("""(t) => { const bs = document.querySelectorAll('.hstudforms > button'); bs[1].click(); const a = document.querySelector('.hstudforms textarea');
          a.value = t; a.dispatchEvent(new Event('input')); document.querySelectorAll('.hstudforms form')[1].requestSubmit(); }""", text)
        said = lobby_said(X, t0)
        ctx.note(f"LinuxBox's page: {said}")
        ctx.check(said.get("ok") and "joined" in (said.get("text") or ""), f"LinuxBox's join: {said}")
        xmarks = ctx.log_marks(["x"])
        let_in = None
        t1 = time.time()
        while time.time() - t1 < 90:
            x_tick(ctx)
            if any("came in with an invitation" in l for l in ctx.log_since("d", dmarks)) or any("you're in" in l for l in ctx.log_since("x", xmarks)):
                let_in = time.time() - t1
                break
            sleep(1)
        ctx.note(f"desktop's log: {[l[9:160] for l in ctx.log_since('d', dmarks) if 'invitation' in l][-3:]}")
        ctx.check(let_in is not None, "LinuxBox wasn't let in by the invitation within 90 s")
        ctx.note(f"let in {let_in:.0f} s after the join")
        D.wait("the invitation shown as used by LinuxBox", "(u) => [...document.querySelectorAll('.people .pinv')].some((l) => l.textContent.includes('used by ' + u))", USER["x"], timeout=60)
        # 3. an invite link from the page, and Revoke it; another invitation, revoked
        if D.ev("() => !document.querySelector('.people .plinks').hidden"):
            n0 = D.ev("() => document.querySelectorAll('.people .pinv .prevoke').length")
            D.ev("() => document.querySelector('.people .plink[data-role=member]').click()")
            link = D.wait("the invite link on the page", "() => { const i = document.querySelector('.people .plinkout'); return i && i.value ? i.value : null; }", timeout=30)
            ctx.check(link.startswith("studiosync://join?") and "&c=" in link, "the invite link isn't a code link")
            ctx.check(not secrets_in_state(D), "the invite link reached /api/state")
            D.wait("its invitation listed, open", "(n) => document.querySelectorAll('.people .pinv .prevoke').length > n", n0, timeout=30)
            ids = D.ev("() => [...document.querySelectorAll('.people .pinv')].filter((l) => l.querySelector('.prevoke')).map((l) => l.dataset.id)")
            D.ev("(id) => document.querySelector('.people .pinv[data-id=\"' + id + '\"] .prevoke').click()", ids[0])
            D.wait("the revoked invitation gone from the list", "(id) => !document.querySelector('.people .pinv[data-id=\"' + id + '\"]')", ids[0], timeout=30)
            gone = ctx.raw("d", f"return LV.out(not reaper.file_exists({ROOT} .. '/_band/joins/' .. {lua_str(ids[0])} .. '.json'))")
            ctx.check(gone, "the revoked invitation's record is still in the studio")
        else:
            ctx.note("no invitation links on the desktop's page (the link can't hear the ask): skipped")
        D.no_errors()
        X.no_errors()
    # 4. LinuxBox taken out again (Who's here's Remove: removal.remove), then the scratch studio goes (cleanups). Its devices file (written by
    # its Live sync's removal.tick within 30 s, then Syncthing's hop) has to reach the desktop first: removal.remove needs its device.
    ctx.wait("LinuxBox's devices file in the scratch studio on the desktop", lambda: ctx.raw("d", f"local band = LV.lib(); return LV.out(require('removal').device_of({ROOT}, {lua_str(USER['x'])}) and true or false)"),
             timeout=240, every=5)
    r = ctx.raw("d", f"""local band = LV.lib(); local removal = require("removal")
local ok, why = removal.remove({ROOT}, {lua_str(USER['x'])}, {lua_str(USER['d'])})
return LV.out({{ ok = ok and true or false, why = why, marked = removal.mark({ROOT}, {lua_str(USER['x'])}) and true or false }})""")
    ctx.note(f"desktop: LinuxBox taken out of the scratch studio: {r}")
    ctx.check(r.get("marked"), f"LinuxBox isn't marked to leave the scratch studio: {r}")
