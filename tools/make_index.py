"""Write/extend the ReaPack index.xml for StudioSync.

Usage (repo root):  python tools/make_index.py [--changelog "text"]
Then commit, tag v<VERSION>, and push the tag: every <source> URL points at that tag, so a
published version never changes under a bandmate. Older <version> entries are kept, so ReaPack
can pin or roll back. (reapack-index needs Ruby + pandoc; one package doesn't need that machinery.)
"""
import argparse, datetime, pathlib, re, urllib.parse
import xml.etree.ElementTree as ET

REPO = "FmsJay/studiosync"
ROOT = pathlib.Path(__file__).resolve().parent.parent
INDEX = ROOT / "index.xml"

version = re.search(r'VERSION = "([^"]+)"', (ROOT / "lib" / "band.lua").read_text(encoding="utf-8")).group(1)
ap = argparse.ArgumentParser()
ap.add_argument("--changelog", default="")
args = ap.parse_args()

def url(rel):
    return f"https://github.com/{REPO}/raw/v{version}/{urllib.parse.quote(rel)}"

# lib/files.txt: every code file and its length without carriage returns, so a computer running StudioSync from the shared folder takes an
# update only once all of it has arrived (lib/band.lua band.files_complete; review, 0.58.89)
# (each row's hash: 64-bit FNV-1a, full review, 0.59.44. Signed updates: a SHA-256 row for every file that ships, and lib/files.txt.sig signed
# with the studio owner's key when it's on this computer: tools/sign_release.py, docs/realtime-roadmap.md "Signed updates")
import sign_release
_key = sign_release.key_path()
sign_release.write(ROOT, sign_release.load_seed(_key) if _key.exists() else None)
print("lib/files.txt: " + (f"signed with {_key}" if _key.exists() else f"unsigned (no update key at {_key})"))

if INDEX.exists():
    index = ET.parse(INDEX).getroot()
    pkg = index.find("category/reapack")
else:
    index = ET.Element("index", version="1", name="StudioSync")
    cat = ET.SubElement(index, "category", name="StudioSync")
    pkg = ET.SubElement(cat, "reapack", name="StudioSync.lua", type="script",
                        desc="StudioSync: record together remotely over a shared folder")
    meta = ET.SubElement(pkg, "metadata")
    ET.SubElement(meta, "link", rel="website").text = f"https://github.com/{REPO}"

for old in pkg.findall("version"):
    if old.get("name") == version:  # re-running for the same version replaces it
        pkg.remove(old)
ver = ET.SubElement(pkg, "version", name=version, author="James",
                    time=datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
if args.changelog:
    ET.SubElement(ver, "changelog").text = args.changelog
for f in sorted(ROOT.glob("StudioSync - *.lua")):
    ET.SubElement(ver, "source", main="main", file=f.name).text = url(f.name)  # registered as actions
for f in sorted((ROOT / "lib").glob("*.lua")):
    rel = f"lib/{f.name}"
    ET.SubElement(ver, "source", file=rel).text = url(rel)
for f in sorted((ROOT / "lib" / "mac").glob("*")):  # compiled helpers (tools/mac/build.sh): Macs only
    rel = f"lib/mac/{f.name}"
    ET.SubElement(ver, "source", file=rel, platform="darwin").text = url(rel)

for f in sorted(p for p in (ROOT / "lib" / "toolbar_icons").rglob("*.png")):  # the toolbar button's image, copied into REAPER's toolbar_icons by the panel
    rel = f.relative_to(ROOT).as_posix()
    ET.SubElement(ver, "source", file=rel).text = url(rel)
for f in sorted((ROOT / "lib" / "listen").glob("*")):  # the listening page's little file server (lib/listen.lua)
    rel = f"lib/listen/{f.name}"
    plat = {"listen_server.ps1": {"platform": "windows"}}.get(f.name, {})  # (the Perl one for Macs and Linux: harmless on Windows)
    ET.SubElement(ver, "source", file=rel, **plat).text = url(rel)
for f in sorted((ROOT / "lib" / "webui").glob("*")):  # the web UI's pages, served by the extension (lib/webui.lua, extension/webui.cpp)
    rel = f"lib/webui/{f.name}"
    ET.SubElement(ver, "source", file=rel).text = url(rel)

# Extensions > StudioSync and View > StudioSync (extension/reaper_menu.cpp): a package of its own, with a version of its own that goes up
# only when the extension changes (EXT_VERSION), so StudioSync's updates don't try to replace a file REAPER has loaded. Each platform gets
# its build, when there is one (a new platform's build: raise EXT_VERSION).
EXT_VERSION = "1.0.47"  # (1.0.47: guest takes in time (the hook's block position in the status, StudioSync_WebUIStatus gblock), the controller's first click counts (the shared window comes forward on Allow), the strip opens as the strip (rt-l7fix); 1.0.46: the live audio relay lease no longer flaps when two computers can't hear each other (a handover is an offer, taken when its term is the highest valid one), a computer whose audio isn't running never holds it, and a test-only ears_want (rt-lease); 1.0.45: live audio no longer crashes REAPER when a jitter buffer has wrapped (AOO searched past the blocks in use: the Mac crashed on its audio thread), every packet's counts and sizes checked first, sinks never freed under a running callback (rt-aoocrash); 1.0.44: Linux answers REAPER's load boxes while StudioSync reopens a band song (StudioSync_AnswerLoadBoxes), so a missing plug-in can't hold REAPER at start (rt-linuxstart); 1.0.43: the StudioSync action always opens the web view (the panel and its Classic panel action are gone, WP11); 1.0.42: the toolbar button and the StudioSync menu open the web view unless ui = panel, StudioSync_WebUIDock(2) opens the strip, the StudioSync: Classic panel action and menu item (WP10); the docked web view's errors in plain words (WP8); 1.0.41: the hub forwards live audio instead of mixing it, elected by a lease, behind a version gate; the read-rate control in pace.h; name lookups off the send thread, status out of the receive lock, StudioSync_LiveAudioTrace; screen share's pointer, Ask for control (Windows SendInput, only inside the shared window), StudioSync_RemoteControlStatus and /api/input; the web UI shell's env and nav; 1.0.40: live audio keeps a ratio per stream, settles after a re-buffer, bounds a learned ratio to +-0.6 % (2 % cap), and the fast loop leaves a roomy buffer alone; 1.0.39: live audio on a link that holds packets: the read rate doesn't steer a stream to its size or chase a level that jumps, the buffer goes to what the link holds, browser guests' buffers go to the hold at both ends; 1.0.38: live audio read from each stream's own buffer, packet-age level, VM clock fix, browser guest ring, Jam WAV header; 1.0.37: clock steps out of the rate estimate, per-stream read-rate correction (live audio played 1.5-2 % fast); 1.0.36: hub watch stall tolerance, Jam over Opus, selective acks, CGNAT/UPnP, NatIce, DirectLan; 1.0.35: hopnet pacing, upload spool and WebUIUploadHash, live audio resync/counters, LiveAudioEars, LiveAudioOutPair, guest drift; 1.0.34: Play (skip time selection) noted for Play together; 1.0.33: signature check on its own thread; 1.0.32: hub watch stall tolerance, .opus as audio/ogg; 1.0.31: three freezes in the link without Tailscale; 1.0.30: audio hooks get their buffers in REAPER, more listeners at once; 1.0.29: listening links, full-quality jam copy, sealed join welcome; 1.0.28: hub membership, heard-here peers, Jam capture; 1.0.27: clock hold, not-here count, Hop 0.2.0; 1.0.26: NAT relay fixes; 1.0.25: share sound, NAT relay, page-here flag, byte ranges, more media kinds; 1.0.24: the direct link over the NAT links; 1.0.23: live audio latency first, clock over 10 minutes; 1.0.22: live audio clock measured by StudioSync, buffer backoff, mix gap memory; 1.0.21: live audio drift correction, no lost audio on pauses, quiet re-buffer; 1.0.20: sockets not inherited, direct link lanes per peer, hub load as thread CPU time; 1.0.19: hub live mix, phone mix download, NAT transport; 1.0.18: live hops over a real internet link; 1.0.17: Linux docked web UI draws, phone link cookie; 1.0.16: Play stream, phone uploads, Linux docked web UI; 1.0.15: adaptive jitter buffer, hop stall recovery; 1.0.14: live audio send control, docked view media permission; 1.0.13: Hop loopback, docked web UI, live audio; 1.0.1: macOS and Linux builds, from .github/workflows/extension.yml; 1.0.2: toolbar button, icon map; 1.0.3: on any main toolbar; 1.0.4: lit while the panel is open, however it opened; 1.0.5: the action is called just StudioSync; 1.0.6: an amber dot while something stopped syncing; 1.0.7: the direct link, extension/direct.cpp; 1.0.8: its small messages, shared clock, streamed takes and the audio spike; 1.0.9: signed updates; 1.0.10: streams in 64 KB frames, file times for finding takes; 1.0.11: stream trace, live size, WAV header held back; 1.0.12: stream frames in flight, send anything, link speed)
EXT_FILES = {"reaper_studiosync-x64.dll": "win64", "reaper_studiosync.dylib": "darwin",  # (the Mac build is universal: arm64 + x86_64)
             "reaper_studiosync-x86_64.so": "linux64", "reaper_studiosync-aarch64.so": "linux-aarch64"}
cat = index.find("category")
ext = next((p for p in cat.findall("reapack") if p.get("type") == "extension"), None)
if ext is None:
    ext = ET.SubElement(cat, "reapack", name="StudioSync menus.ext", type="extension",
                        desc="StudioSync in REAPER's Extensions and View menus")
    ET.SubElement(ET.SubElement(ext, "metadata"), "link", rel="website").text = f"https://github.com/{REPO}"
if not any(v.get("name") == EXT_VERSION for v in ext.findall("version")):
    ev = ET.SubElement(ext, "version", name=EXT_VERSION, author="James",
                       time=datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
    ET.SubElement(ev, "changelog").text = "The direct link: changes, messages (chat, cues, claims, presence, live MIDI) and takes as they record reach the others over Tailscale in well under a second, on a clock shared by the studio; and signed updates: a studio's owner signs each version, and every computer checks it before it runs."
    for name, plat in EXT_FILES.items():
        if (ROOT / "extension" / name).exists():
            ET.SubElement(ev, "source", platform=plat, file=name).text = url(f"extension/{name}")

ET.indent(index)
ET.ElementTree(index).write(INDEX, encoding="utf-8", xml_declaration=True)
print(f"index.xml: StudioSync {version}, {len(ver)} entries")
