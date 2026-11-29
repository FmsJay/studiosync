"""rt-linkchecks 2.8: the first copy of a studio over the direct link (docs/rt/rt-joinlink.md "REAPER checks" 1-5 and 7), in a scratch studio of
its own ("LK Join Test", never Chilio's or Smiley's): the desktop makes it (services.new_band: a new Syncthing folder on the desktop, James's
OK of 11-28), publishes a song with three generated takes in it (no microphone: LV.record_take's sine), and invites a member (joins.make).
LinuxBox joins with the token (services.parse_join, services.join_band, joins.request, as Paste join code does), its Syncthing paused at once
so whatever arrives before the resume came by the link. LinuxBox's Autostart is off, so this tool ticks its joins as Autostart would
(joins.tick every second). Afterwards: both tabs closed, the folder taken out of both computers' Syncthing (`cli config folders <id> delete`
from inside REAPER), the scratch studio's folders to the Recycle Bin (desktop) and the trash (LinuxBox), and each computer back in Smiley
Studios. Needs the desktop and LinuxBox, and nothing else running on either song."""
import time
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import sleep, USER, x_syncthing
from sets._lk import SONG, setup

STUDIO = "LK Join Test"
FSONG = "LK First"

# The scratch studio's root, found as services.new_band names it: beside the test studio's folder.
ROOT = f'(LV.studio_root():match("^(.*)[/\\\\][^/\\\\]+$") .. "/StudioSync " .. {lua_str(STUDIO)})'
FIND = f"""local function fproj() for i = 0, 99 do local p = reaper.EnumProjects(i); if not p then return nil end
  local _, s = reaper.GetProjExtState(p, "BandSync", "song"); local _, r = reaper.GetProjExtState(p, "BandSync", "root")
  if s == {lua_str(FSONG)} and r:find("StudioSync " .. {lua_str(STUDIO)}, 1, true) then return p end end end
"""


def st_cli(args):
    """Lua: run `syncthing cli <args>` from inside REAPER (its own Syncthing, as lib/services.lua does) -> output."""
    return f"""local services = require("services"); local st = services.syncthing_path()
local exe = st and (st:find(" ") and ('"' .. st .. '"') or st)
local r = exe and reaper.ExecProcess(exe .. " cli " .. {lua_str(args)}, 15000) or "no syncthing"
"""


BIN = r"""
if reaper.GetOS():match("^Win") then
  local win = root:gsub("/", "\\")
  out.bin = reaper.ExecProcess('powershell -NoProfile -Command "Add-Type -AssemblyName Microsoft.VisualBasic; [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory(' .. "'" .. win .. "', 'OnlyErrorDialogs', 'SendToRecycleBin')" .. '"', 60000)
else
  out.bin = reaper.ExecProcess('gio trash "' .. root .. '"', 30000)
end
"""


def remove_scratch(ctx, w, fid):
    """The scratch studio's folder out of w's Syncthing, its tab closed, w back in Smiley Studios, its folder to the bin."""
    r = ctx.raw(w, FIND + f"""local band = LV.lib()
local p = fproj(); if p then LV.load_into(p, LV.empty_rpp()); LV.close_empty() end
local root = {ROOT}
band.use_band(LV.studio_root())
-- (out of this computer's list of studios first: while listed, its own writes (devices file, holds) made the folder again after the bin)
local keep = {{}}
for r0 in reaper.GetExtState("BandSync", "bands"):gmatch("[^|]+") do if not r0:find("StudioSync " .. {lua_str(STUDIO)}, 1, true) then keep[#keep + 1] = r0 else reaper.DeleteExtState("BandSync", "joining " .. r0, true) end end
reaper.SetExtState("BandSync", "bands", table.concat(keep, "|"), true)
local jbt = band.json_decode(reaper.GetExtState("BandSync", "join boots")) or {{}}
for r0 in pairs(jbt) do if r0:find("StudioSync " .. {lua_str(STUDIO)}, 1, true) then jbt[r0] = nil end end
reaper.SetExtState("BandSync", "join boots", band.json_encode(jbt), true)
local out = {{}}
""" + (st_cli(f"config folders {fid} delete") if fid else "local r = 'no id'\n") + f"""
out.st = r
if not reaper.GetOS():match("^Win") then reaper.DeleteExtState("BandSync", "joins pending", true) end
""" + BIN + """out.gone = not reaper.file_exists(root .. "/_band/band.json") and #band.subdirs(root) == 0
return LV.out(out)""", 120)
    ctx.note(f"{NAMES[w]}: scratch studio removed: {r}")
    return r


def _xsh_trash():
    """Whatever is left of the scratch studio's folders on LinuxBox to its trash (run last: after it's out of every list there)."""
    import subprocess
    from live import _x_ip, SSH
    subprocess.run(SSH + [f"studio@{_x_ip()}", f"sleep 5; for d in ~/'StudioSync {STUDIO}'*; do [ -e \"$d\" ] && gio trash \"$d\"; done; true"], capture_output=True, timeout=60)


def x_tick(ctx):
    return ctx.raw("x", "local band = LV.lib(); require('joins').tick(os.time()); return LV.out(true)")


@scenario("j1 the first copy over the link (LinuxBox joins a scratch studio)", "rt-joinlink 1-5, 7", needs=("d", "x"))
def first_copy(ctx):
    fid = {"id": None}
    ctx.cleanups.append(lambda: x_syncthing(False))
    ctx.cleanups.append(lambda: _xsh_trash())
    ctx.cleanups.append(lambda: [remove_scratch(ctx, w, fid["id"]) for w in ("x", "d")])
    # 1. the scratch studio, a song with three takes, an invitation
    r = ctx.raw("d", f"""local band = LV.lib(); local cfg = band.settings()
local root, why = require("services").new_band(cfg, {lua_str(STUDIO)})
return LV.out({{ root = root or false, why = why, id = root and tostring(band.info(root).id) or false }})""", 60)
    ctx.note(f"desktop: new studio: {r}")
    ctx.check(r.get("root"), f"the scratch studio wasn't made: {r}")
    fid["id"] = r["id"]
    r = ctx.raw("d", FIND + f"""local band = LV.lib()
band.use_band({ROOT})
reaper.Main_OnCommand(40859, 0)
local p = reaper.EnumProjects(-1)
reaper.SetExtState("BandSync", "prepared " .. tostring(p), "1", false)
reaper.SetExtState("BandSync", "publish as", {lua_str(FSONG)}, false)
LV.run_script("StudioSync - Publish session.lua")
reaper.DeleteExtState("BandSync", "publish as", false)
p = fproj(); if not p then return LV.out("not published") end
LV.add_tracks(p, {{ "Gtr", "Bass", "Keys" }})
for i, n in ipairs({{ "Gtr", "Bass", "Keys" }}) do LV.record_take(p, n, (i - 1) * 2, 3, "lk") end
return LV.out("published with three takes")""", 120)
    ctx.note(f"desktop: {r}")
    ctx.check(r == "published with three takes", r)
    ctx.wait("the takes in the scratch song's media folder", lambda: ctx.raw("d", f"local band = LV.lib(); local d = {ROOT} .. '/' .. {lua_str(FSONG)} .. '/rooms/main/media'; reaper.EnumerateFiles(d, -1); local n = 0; while reaper.EnumerateFiles(d, n) do n = n + 1 end; return LV.out(n >= 3 and n or false)"), timeout=120, every=3)
    tok = ctx.raw("d", f"local band = LV.lib(); local t = require('joins').make({ROOT}, 'member'); return LV.out(t or false)")
    ctx.check(tok, "joins.make gave no invitation (Tailscale?)")
    dmarks = ctx.log_marks(["d"])
    # 2. LinuxBox pastes it; its Syncthing paused right after the folder is added (so what comes before the resume came by the link)
    r = ctx.raw("x", f"""local band = LV.lib(); local services = require("services"); local cfg = band.settings()
local code = services.parse_join({lua_str(tok)})
if not code or not code.invite then return LV.out("not an invitation") end
local root, how = services.join_band(cfg, code)
return LV.out({{ root = root or false, how = how }})""", 60)
    ctx.note(f"LinuxBox: joined: {r}")
    ctx.check(r.get("root"), f"join_band: {r}")
    xroot = r["root"]
    ctx.check(x_syncthing(True), "LinuxBox's Syncthing didn't pause")
    xmarks = ctx.log_marks(["x"])
    t0 = time.time()
    # (fresh joins and joinboot modules in the hook, as a REAPER's Autostart has them: their memory of an earlier run's studio at the same path,
    # "ready" said once per root, kept this run's "ready to play" from being said)
    ctx.raw("x", f"local band = LV.lib(); package.loaded.joins = nil; package.loaded.joinboot = nil; local joins = require('joins'); local tok = joins.parse({lua_str(tok)}); return LV.out(joins.request({lua_str(xroot)}, tok))")
    ready = None
    while time.time() - t0 < 90:
        x_tick(ctx)
        lines = ctx.log_since("x", xmarks)
        if any("is ready to play" in l for l in lines):
            ready = time.time() - t0
            break
        sleep(1)
    xl = [l[9:220] for l in ctx.log_since("x", xmarks) if "first copy" in l or "ready to play" in l or "welcome" in l or "you're in" in l]
    dl = [l[9:220] for l in ctx.log_since("d", dmarks) if "over the link" in l or "first copy" in l or "invitation" in l or "let in" in l]
    ctx.note(f"LinuxBox's log: {xl}")
    ctx.note(f"desktop's log: {dl}")
    ctx.check(ready is not None, "LinuxBox never said 'ready to play' within 90 s")
    ctx.note(f"ready to play {ready:.1f} s after the ask")
    # 3. before Syncthing: let in, the song listed, band.json only in .boot, the takes in the room's media; the song opens and plays
    r = ctx.raw("x", f"""local band = LV.lib(); local root = {lua_str(xroot)}; local id = tostring(band.info(root).id)
local st = {{ folder_band = reaper.file_exists(root .. "/_band/band.json"), boot_band = reaper.file_exists(band.home() .. "/direct/" .. id .. "/.boot/_band/band.json") }}
for _, b in ipairs(band.bands()) do if b.root == root then st.waiting = b.waiting or false end end
local songs = {{}}; for _, s in ipairs(band.songs(band.settings()) or {{}}) do songs[#songs + 1] = s end; st.songs = songs
local d = root .. "/" .. {lua_str(FSONG)} .. "/rooms/main/media"; reaper.EnumerateFiles(d, -1); local n = 0; while reaper.EnumerateFiles(d, n) do n = n + 1 end; st.media = n
return LV.out(st)""")
    ctx.note(f"LinuxBox before Syncthing: {r}")
    ctx.check(r.get("waiting") is False, f"the studio still waits on LinuxBox: {r}")
    ctx.check(FSONG in (r.get("songs") or []), f"{FSONG} not on LinuxBox's Projects: {r}")
    ctx.check(r.get("boot_band") and not r.get("folder_band"), f"band.json should be in .boot only: {r}")
    ctx.check(r.get("media", 0) >= 3, f"the takes aren't in LinuxBox's media folder: {r}")
    r = ctx.raw("x", FIND + f"""local band = LV.lib()
band.use_band({lua_str(xroot)})
reaper.SetExtState("BandSync", "open project", {lua_str(FSONG)} .. "|main", false)
reaper.SetExtState("BandSync", "open quiet", "1", false)
reaper.DeleteExtState("BandSync", "open said", false)
LV.run_script("StudioSync - Open session.lua")
reaper.DeleteExtState("BandSync", "open quiet", false)
local p = fproj(); return LV.out(p and "opened" or ("not opened: " .. reaper.GetExtState("BandSync", "open said")))""", 120)
    ctx.note(f"LinuxBox: {FSONG} {r}")
    ctx.check(r == "opened", r)
    takes = """local p = fproj(); local o = {}
for k = 0, reaper.CountTracks(p) - 1 do local t = reaper.GetTrack(p, k); local _, n = reaper.GetTrackName(t); local it = reaper.GetTrackMediaItem(t, 0)
  local tk = it and reaper.GetActiveTake(it); local src = tk and reaper.GetMediaItemTake_Source(tk)
  local f = src and reaper.GetMediaSourceFileName(src, "") or ""
  o[#o + 1] = { n, src and reaper.GetMediaSourceLength(src) or 0, f ~= "" and reaper.file_exists(f) } end
return LV.out(o)"""
    t0 = time.time()
    try:
        r = ctx.wait("three playing takes in LinuxBox's song", lambda: (lambda o: o if isinstance(o, list) and sum(1 for t in o if t[1] > 2.5 and t[2]) >= 3 else None)(ctx.raw("x", FIND + takes)), timeout=90, every=2)
    except Fail:
        raise Fail(f"the three takes don't play on LinuxBox: {ctx.raw('x', FIND + takes)}")
    ctx.note(f"LinuxBox's song {time.time() - t0:.0f} s after opening: {r}")
    # 4. Syncthing resumed: band.json arrives; no conflict copies
    x_syncthing(False)
    ctx.wait("band.json in LinuxBox's folder", lambda: ctx.raw("x", f"return LV.out(reaper.file_exists({lua_str(xroot)} .. '/_band/band.json'))"), timeout=300, every=5)
    sleep(20)
    conf = ctx.raw("x", f"""local n, o = 0, {{}}
local function walk(d, depth) reaper.EnumerateFiles(d, -1); reaper.EnumerateSubdirectories(d, -1)
  local i = 0; while true do local f = reaper.EnumerateFiles(d, i); if not f then break end; i = i + 1; if f:find("sync%-conflict") then o[#o + 1] = d .. "/" .. f end end
  if depth < 5 then local j = 0; while true do local s = reaper.EnumerateSubdirectories(d, j); if not s then break end; j = j + 1; walk(d .. "/" .. s, depth + 1) end end end
walk({lua_str(xroot)}, 0); return LV.out(o)""")
    ctx.note(f"conflict copies on LinuxBox: {conf}")
    ctx.check(not conf, f"sync-conflict files: {conf}")
    # 5. Live sync on LinuxBox: a change on the desktop arrives within a second or two (Syncthing still paused)
    ctx.wait("Live sync running in the scratch song on LinuxBox", lambda: ctx.raw("x", FIND + "local p = fproj(); return LV.out(p and LV.live_running(p) or false)"), timeout=60, every=2)
    sleep(5)
    t1 = time.time()
    ctx.raw("d", FIND + "local p = fproj(); local t = LV.track(p, 'Gtr'); local it = reaper.GetTrackMediaItem(t, 0); LV.block(p, 'Move media items', function() reaper.SetMediaItemInfo_Value(it, 'D_POSITION', 8) end) return LV.out(true)")
    ctx.wait("the desktop's move on LinuxBox", lambda: ctx.raw("x", FIND + "local p = fproj(); local it = reaper.GetTrackMediaItem(LV.track(p, 'Gtr'), 0); return LV.out(math.abs(reaper.GetMediaItemInfo_Value(it, 'D_POSITION') - 8) < 0.01)"), timeout=30, every=0.5)
    ctx.note(f"the desktop's move on LinuxBox {time.time() - t1:.1f} s later ")
    ctx.note("left: .boot emptying ~10 min after band.json (GRACE) not waited for; check 6 (the token used again from a third computer) needs the laptop")
