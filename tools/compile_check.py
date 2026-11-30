"""Compile every Lua file in the repo (lupa, Lua 5.4) and exit non-zero on the first that doesn't: run before a
release, so a broken file can't ship (0.33.2 did: a string split across lines in a lib/ page module).
WP11 (docs/rt/rt-wp11.md): also fails when a .lua the release ships (StudioSync - *.lua, lib/*.lua: tools/make_index.py's list) calls
ReaImGui ("ImGui_", require "imgui", band.imgui): StudioSync no longer depends on it."""
import glob, os, re, sys
import lupa.lua54 as lupa  # (REAPER embeds Lua 5.4; plain lupa is 5.5 here. Round 3 review, 0.59.48)

os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
check = lupa.LuaRuntime().eval('function(s, n) local f, e = load(s, "@" .. n) return e or "ok" end')
bad = 0
for p in sorted(glob.glob("*.lua") + glob.glob("lib/*.lua") + glob.glob("tests/**/*.lua", recursive=True)):
    r = check(open(p, encoding="utf-8").read(), p)
    if r != "ok":
        bad += 1
        print(r)
IMGUI = re.compile(r'ImGui_|require\s*\(?\s*["\']imgui["\']|band\.imgui')
for p in sorted(glob.glob("StudioSync - *.lua") + glob.glob("lib/*.lua")):
    for n, line in enumerate(open(p, encoding="utf-8").read().splitlines(), 1):
        if IMGUI.search(line):
            bad += 1
            print(f"{p}:{n}: ReaImGui is gone (WP11): {line.strip()[:120]}")
print(f"{bad} file(s) don't compile or call ReaImGui" if bad else "all compile, none calls ReaImGui")
sys.exit(1 if bad else 0)
