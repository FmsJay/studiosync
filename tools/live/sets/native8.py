"""rt-native (WP8 of docs/rt/rt-parity.md, docs/rt/rt-native.md): the radial menu and Open page as REAPER's own menus (gfx.showmenu), and
Autostart's extension box. A real menu blocks REAPER until it's answered, so no menu is opened here: each scenario runs the real script in the
hook's Lua with gfx.showmenu answering an item (the menu's text read back), and fromfolder's hand-over held off for that run (it would start
the script again in its own Lua, with a real menu). Single computer: the laptop when it's in the run (`--on l` or `--on d,l`).
  nv1  Open page for Chat, then History > Versions: the web view's nav names the page and the docked view is open.
  nv2  The radial menu's items: the verbs in it are band.panel_do's (lib/paneldo.lua handles each), the menu names the song, and its Chat
       item opens the web view on Chat.
  nv3  Autostart's extension box stays away on a computer whose extension is current (compat.ext_box says nothing)."""
import re
from live import scenario, Skip, Fail, lua_str, NAMES
from sets._lv import SONG, setup


def solo(ctx):
    return "l" if "l" in ctx.on else ctx.on[0]


PRE = """
local band = LV.lib()
local function docked() local id = reaper.NamedCommandLookup("_STUDIOSYNC_WEBUI_DOCK"); return id > 0 and reaper.GetToggleCommandState(id) == 1 end
local function nav() return band.json_decode(reaper.GetExtState("BandSync", "web nav")) or {} end
-- the script run here with gfx.showmenu answering item `idx`; -> the menu's text, or nil and the error
local function menu_run(script, idx)
  local g, ff = { init = gfx.init, quit = gfx.quit, showmenu = gfx.showmenu }, require("fromfolder")
  local handoff, menu = ff.handoff, nil
  gfx.init, gfx.quit = function() end, function() end
  gfx.showmenu = function(s) menu = s; return idx end
  ff.handoff = function() return false end
  local ok, err = pcall(dofile, LV.scripts_dir() .. "/" .. script)
  gfx.init, gfx.quit, gfx.showmenu, ff.handoff = g.init, g.quit, g.showmenu, handoff
  if not ok then return nil, tostring(err) end
  return menu
end
"""


def lv(ctx, w, body, timeout=30):
    return ctx.do(w, PRE + body, timeout)


def keep_dock(ctx, w):
    """Puts the docked web view back as it was (closed if it was closed) after the scenario."""
    if not lv(ctx, w, "return LV.out(docked())"):
        ctx.cleanups.append(lambda: lv(ctx, w, "if reaper.StudioSync_WebUIDock then reaper.StudioSync_WebUIDock(0) end return LV.out(true)"))


def need_dock(ctx, w):
    if not lv(ctx, w, "return LV.out(reaper.StudioSync_WebUIDock ~= nil)"):
        raise Skip(f"{NAMES[w]}'s extension has no docked web view")
    st = lv(ctx, w, "return LV.out({ live = LV.live_running(P), front = reaper.EnumProjects(-1) == P })")
    ctx.check(st["live"] and st["front"], f"{NAMES[w]}: Live sync running with the song in front: {st}")


def on_page(ctx, w, page, sub):
    def look():
        r = lv(ctx, w, "return LV.out({ nav = nav(), docked = docked() })")
        n = r.get("nav") if isinstance(r, dict) else None
        n = n if isinstance(n, dict) else {}  # (no nav yet: Lua's empty table comes back as [])
        return r if n.get("page") == page and n.get("sub") == sub and r.get("docked") else None
    return ctx.wait(f"the web view on {page}/{sub}", look, timeout=20, every=1)


@scenario("nv1 Open page: the web view at the page picked", "rt-native 1", needs=())
def open_page(ctx):
    w = solo(ctx)
    need_dock(ctx, w)
    keep_dock(ctx, w)
    for idx, page, sub, label in ((6, "chat", None, "Chat"), (8, "history", "versions", "History > Versions")):
        r = lv(ctx, w, f'local m, err = menu_run("StudioSync - Open page.lua", {idx}) return LV.out({{ ran = true, menu = m, err = err }})')
        ctx.check(r.get("menu") and not r.get("err"), f"Open page ran: {r}")
        items = r["menu"].split("|")
        ctx.check(len(items) == 13 and items[idx - 1] == label, f"item {idx} is {label}: {items}")  # (13: the Classic panel last, rt-ui11)
        on_page(ctx, w, page, sub)
    ctx.note("Open page: Chat and History > Versions opened in the docked view")


@scenario("nv2 radial menu: its verbs are band.panel_do's, and Chat opens the web view", "rt-native 2", needs=())
def radial_verbs(ctx):
    w = solo(ctx)
    r = lv(ctx, w, """
local m, err = menu_run("StudioSync - Radial menu.lua", 0)
local function read(p) local f = io.open(p, "r"); if not f then return "" end; local s = f:read("a"); f:close(); return s end
return LV.out({ ran = true, menu = m, err = err, radial = read(LV.scripts_dir() .. "/StudioSync - Radial menu.lua"), paneldo = read(LV.scripts_dir() .. "/lib/paneldo.lua"),
  song = band.binding(P) and band.binding(P).song })""")
    ctx.check(r.get("menu") and not r.get("err"), f"the radial menu ran (nothing picked): {r.get('err')}")
    items = r["menu"].split("|")
    ctx.check(len(items) == 8 and items[0] == "#StudioSync: " + str(r["song"]), f"eight items naming the song: {items}")
    verbs = re.findall(r'verb = "([a-z]+)"', r["radial"])
    ctx.check(sorted(verbs) == ["chat", "history", "realtime", "redo", "undo"], f"the radial's verbs: {verbs}")
    for v in verbs:
        ctx.check(f'want == "{v}"' in r["paneldo"] or f'want:match("^{v}' in r["paneldo"], f"lib/paneldo.lua doesn't carry out '{v}'")
    ctx.note("radial verbs, all carried out by lib/paneldo.lua: " + ", ".join(verbs))
    need_dock(ctx, w)
    keep_dock(ctx, w)
    chat = items.index("Chat") + 1
    # (ran = true: an empty Lua table comes back as [] from LV.json, and { err = nil } is empty)
    r = lv(ctx, w, f'local m, err = menu_run("StudioSync - Radial menu.lua", {chat}) return LV.out({{ ran = true, err = err }})')
    ctx.check(not r.get("err"), f"the radial menu's Chat ran: {r}")
    on_page(ctx, w, "chat", None)


@scenario("nv3 Autostart's extension box: none with a current extension", "rt-native 3", needs=())
def ext_box(ctx):
    w = solo(ctx)
    r = lv(ctx, w, """
local text = require("compat").ext_box(reaper.StudioSync_WebUIStart ~= nil, reaper.GetExtState("BandSync", "menu extension"), require("tools").EXT_WANT, reaper.GetOS())
return LV.out({ text = text or "", have = reaper.GetExtState("BandSync", "menu extension"), want = require("tools").EXT_WANT })""")
    ctx.check(r["text"] == "", f"{NAMES[w]} would show the extension box at REAPER's start (extension {r['have']}, wanted {r['want']}): {r['text'][:200]}")
    ctx.note(f"{NAMES[w]}: extension {r['have']} (wanted {r['want']}): no box")
