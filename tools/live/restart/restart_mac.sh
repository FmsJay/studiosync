#!/bin/bash
# tools/live/restart/restart_mac.sh: the Mac's REAPER (re)started for the live checks, run by `live.py restart --on m` as `ssh mac bash -s`.
# live.py has already asked a running REAPER to quit with every tab clean (nothing saved). Here: wait for it to go (SIGTERM after 45 s:
# never a save), then, with REAPER closed, live audio Deafened and Mute me on in reaper-extstate.ini (the Mac has a real microphone), then
# REAPER started as a person starts it (open -g -a REAPER: in the logged-in session, not in front) and checked to be the only one.
# Its __startup.lua starts the dev eval hook (rt-mac). Says one last line: "Mac restarted ..." or why not.
R="$HOME/Library/Application Support/REAPER"
running() { pgrep -x REAPER >/dev/null; }
for _ in $(seq 1 45); do running || break; sleep 1; done
if running; then
  echo "REAPER didn't quit in 45 s: SIGTERM (nothing saved)"
  pkill -TERM -x REAPER
  for _ in $(seq 1 30); do running || break; sleep 1; done
fi
if running; then echo "REAPER still running (pid $(pgrep -x REAPER | tr '\n' ' ')): not starting another"; exit 1; fi
sleep 3  # (REAPER writes reaper-extstate.ini as it quits)
python3 - "$R/reaper-extstate.ini" <<'PY' || { echo "couldn't set live audio deafened and muted: not starting REAPER"; exit 1; }
import os, sys
ini = sys.argv[1]
old = open(ini, encoding="utf-8", errors="surrogateescape").read()
lines = old.split("\n")
if "[BandSync]" not in lines:
    lines += ["[BandSync]"]
start = lines.index("[BandSync]")
end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("[")), len(lines))
want = {"live audio deaf": "1", "live audio mute": "1"}
for i in range(start + 1, end):
    k = lines[i].split("=", 1)[0]
    if k in want:
        lines[i] = f"{k}={want.pop(k)}"
for k, v in want.items():
    lines.insert(start + 1, f"{k}={v}")
new = "\n".join(lines)
if new != old:
    assert len(new) >= len(old)
    tmp = ini + ".rt-mac.tmp"
    open(tmp, "w", encoding="utf-8", errors="surrogateescape").write(new)
    os.replace(tmp, ini)
PY
grep -q '^live audio deaf=1' "$R/reaper-extstate.ini" && grep -q '^live audio mute=1' "$R/reaper-extstate.ini" || { echo "live audio not deafened and muted in reaper-extstate.ini: not starting REAPER"; exit 1; }
open -g -a REAPER
for _ in $(seq 1 60); do running && break; sleep 1; done
sleep 20  # (a second REAPER would show up in these seconds)
n=$(pgrep -x REAPER | wc -l | tr -d ' ')
if [ "$n" = "1" ]; then echo "Mac restarted (pid $(pgrep -x REAPER)), live audio deafened and muted before it started"
elif [ "$n" = "0" ]; then echo "REAPER didn't start"; exit 1
else echo "WARNING: $n REAPERs running (pids $(pgrep -x REAPER | tr '\n' ' ')): check before testing"; exit 1; fi
