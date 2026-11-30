"""rt-drivefreeze: the cloud copy's background worker killed or stuck, and REAPER keeps answering (docs/rt/rt-drivefreeze.md).
k1: the worker process killed: the next job starts a new one; REAPER's longest pause stays under 1 s.
k2: a cloud drive that holds every step (the worker's own `slow` test hook, 600 s a step, in its local job folder: Google Drive itself is
never touched) until three workers are given up on: the copy pauses, the log and Health say so, nothing runs on REAPER's thread (its
longest pause stays under 1 s); then the hook goes and the copy carries on. Each runs on every computer of the run with a cloud copy.
Edits are the scenario's own tracks (deleted after). Nothing plays, nothing is recorded, nothing is saved."""
import base64, json, subprocess, time
from live import scenario, Skip, Fail, NAMES, SSH, _sh_host
from sets._lv import setup, add  # noqa: F401  (setup: run before each scenario by live.py)

MAX_GAP = 1.0  # s REAPER's thread may go without a defer tick (it froze 165 s on the Mac 11-29)

# A defer loop in the hook's Lua: the longest gap between two of REAPER's defer ticks since it started, in ExtState rt-live/gap.
PROBE = """
LV_GAP = (LV_GAP or 0) + 1
local me, t0 = LV_GAP, reaper.time_precise()
local last, worst = t0, 0
reaper.SetExtState("rt-live", "gap", "0", false)
local function tick()
  if LV_GAP ~= me then return end
  local t = reaper.time_precise()
  if t - last > worst then worst = t - last; reaper.SetExtState("rt-live", "gap", string.format("%.3f", worst), false) end
  last = t
  if t - t0 < 1500 then reaper.defer(tick) end
end
reaper.defer(tick)
return LV.out(true)"""
GAP = 'return LV.out(tonumber(reaper.GetExtState("rt-live", "gap")) or -1)'
STOP = "LV_GAP = (LV_GAP or 0) + 1\n" + GAP
# The cloud copy's job folder here (the one with the newest heartbeat), its worker's heartbeat, and the copy's state.
JOB = """
local band = LV.lib()
local bg = require("drivebg")
local t = bg.tmp()
reaper.EnumerateSubdirectories(t, -1)
local best, at, tok = nil, -1, nil
for i = 0, 9999 do
  local d = reaper.EnumerateSubdirectories(t, i)
  if not d then break end
  if d:match("^bandsync%-drive%-%x+$") then
    local s = band.read(t .. "/" .. d .. "/beat") or ""
    local k, a = s:match("^(%S+) (%d+)")
    if tonumber(a) and tonumber(a) > at then best, at, tok = t .. "/" .. d, tonumber(a), k end
  end
end
local st = band.json_decode(reaper.GetExtState(band.SECTION, "drive status"))
return LV.out({ dir = best, beat_age = best and os.time() - at or nil, token = tok, status = st, worker = reaper.GetExtState(band.SECTION, "drive worker") })"""
HEALTH = """
local band = LV.lib()
local st = band.json_decode(reaper.GetExtState(band.SECTION, "drive status"))
local row = require("drive").health_row(st, os.time(), "the cloud drive")
return LV.out({ row = row, worker = reaper.GetExtState(band.SECTION, "drive worker"), status = st })"""
PS_KILL = ("$n = 0; Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | Where-Object { $_.CommandLine -like '*bandsync-drive-*worker.ps1*' } | "
           "ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue; $n++ }; $n")


def kill_workers(w):
    """Kill the cloud copy's worker processes on w. -> how many (Windows; None elsewhere, where pkill doesn't say)."""
    if w in ("d", "l"):
        enc = base64.b64encode(PS_KILL.encode("utf-16-le")).decode()
        cmd = ["powershell", "-NoProfile", "-NonInteractive", "-EncodedCommand", enc]
        r = subprocess.run(cmd if w == "d" else SSH + ["laptop", " ".join(cmd)], capture_output=True, text=True, timeout=60)
        try:
            return int((r.stdout.strip().splitlines() or ["0"])[-1])
        except ValueError:
            return 0
    host, _ = _sh_host(w)
    subprocess.run(SSH + [host, "pkill -f 'bandsync-drive-[0-9a-f]*/worker.sh'; true"], capture_output=True, text=True, timeout=60)
    return None


def timed(ctx, w, body):
    """ctx.do, and how long the hook took to answer (s): the round trip, ssh included for the laptop, LinuxBox and the Mac."""
    t = time.time()
    v = ctx.do(w, body)
    return v, time.time() - t


def cloud_computers(ctx):
    out = {}
    for w in ctx.on:
        j = ctx.do(w, JOB)
        if j.get("dir") and isinstance(j.get("status"), dict):
            out[w] = j
        else:
            ctx.note(f"{NAMES[w]}: no cloud copy here (no worker folder or no pass recorded): skipped")
    if not out:
        raise Skip("no computer in the run has a cloud copy (drive_root off, or no pass yet)")
    return out


def log_count(lines, text):
    return sum(1 for l in lines if text in l)


@scenario("k1 the worker killed: a new one, REAPER answering", "rt-drivefreeze 1", needs=("d",), wants=("l", "x", "m"))
def killed(ctx):
    for w, j in cloud_computers(ctx).items():
        ctx.do(w, PROBE)
        marks = ctx.log_marks([w])
        n = kill_workers(w)
        ctx.note(f"{NAMES[w]}: killed {n if n is not None else 'the'} worker process(es); token was {str(j.get('token'))[:6]}")
        trips = []
        for i in range(6):  # (an edit starts a short round of the open song's rooms: a job, and so a worker)
            add(ctx, w, f"k1{w}{i}")
            got, rt = timed(ctx, w, JOB)
            trips.append(rt)
            if got.get("token") and got.get("token") != j.get("token") and (got.get("beat_age") or 99) < 10:
                break
            time.sleep(15)
        else:
            raise Fail(f"{NAMES[w]}: no new worker after 90 s of edits (beat {got.get('beat_age')} s old, token {str(got.get('token'))[:6]})")
        gap = ctx.do(w, STOP)
        lines = ctx.log_since(w, marks)
        ctx.note(f"{NAMES[w]}: new worker {str(got.get('token'))[:6]}; REAPER's longest pause {gap:.3f} s; hook round trips {max(trips):.2f} s at most")
        ctx.check(0 <= gap < MAX_GAP, f"{NAMES[w]}: REAPER's thread paused {gap:.3f} s (over {MAX_GAP} s)")
        ctx.check(log_count(lines, "passes run in REAPER again") == 0, f"{NAMES[w]}: the old fallback ran: {lines[-5:]}")


@scenario("k2 a stuck drive: paused, Health says so, REAPER answering", "rt-drivefreeze 2", needs=("d",), wants=("l", "x", "m"))
def stuck(ctx):
    for w, j in cloud_computers(ctx).items():
        d = j["dir"]
        ctx.do(w, PROBE)
        marks = ctx.log_marks([w])

        def undo(w=w, d=d):  # (the hook gone and its sleeping workers stopped, pass or fail)
            ctx.do(w, f"os.remove({json.dumps(d + '/slow')}) return LV.out(true)")
            kill_workers(w)
        ctx.cleanups.append(undo)
        ctx.do(w, f"local f = assert(io.open({json.dumps(d + '/slow')}, 'wb')) f:write('600') f:close() return LV.out(true)")
        kill_workers(w)  # (a worker reads `slow` as it starts)
        trips, lines, t_end, i = [], [], time.time() + 480, 0
        while time.time() < t_end:
            add(ctx, w, f"k2{w}{i}")
            i += 1
            for _ in range(7):
                time.sleep(5)
                _, rt = timed(ctx, w, GAP)
                trips.append(rt)
            lines = ctx.log_since(w, marks)
            if log_count(lines, "the cloud copy is paused") or log_count(lines, "passes run in REAPER again"):
                break
        h = ctx.do(w, HEALTH)
        gap = ctx.do(w, GAP)
        row = h.get("row") or []
        ctx.note(f"{NAMES[w]}: {log_count(lines, 'background worker')} worker failures logged; REAPER's longest pause {gap:.3f} s; "
                 f"hook round trips {max(trips or [0]):.2f} s at most; Health: {row[3] if len(row) > 3 else row}")
        ctx.check(log_count(lines, "passes run in REAPER again") == 0, f"{NAMES[w]}: passes went back to REAPER's thread: {lines[-6:]}")
        ctx.check(log_count(lines, "the cloud copy is paused") >= 1, f"{NAMES[w]}: never paused in 8 minutes: {[l for l in lines if 'worker' in l][-6:]}")
        ctx.check(len(row) > 4 and "paused" in str(row[3]) and "stopped answering" in str(row[4]), f"{NAMES[w]}: Health's cloud copy row: {row}")
        ctx.check(0 <= gap < MAX_GAP, f"{NAMES[w]}: REAPER's thread paused {gap:.3f} s while the worker was stuck (over {MAX_GAP} s)")
        # the hook goes: after the pause a new worker answers and the copy carries on
        undo()
        ctx.cleanups.remove(undo)
        t_end = time.time() + 300
        while time.time() < t_end:
            add(ctx, w, f"k2{w}{i}")
            i += 1
            time.sleep(30)
            lines = ctx.log_since(w, marks)
            if log_count(lines, "answers again"):
                break
        h = ctx.do(w, HEALTH)
        gap = ctx.do(w, STOP)
        row = h.get("row") or []
        ctx.note(f"{NAMES[w]}: after the hook went: {'carried on' if log_count(lines, 'answers again') else 'NOT carried on'}; Health: {row[3] if len(row) > 3 else row}")
        ctx.check(log_count(lines, "answers again") >= 1, f"{NAMES[w]}: the copy never carried on after the hook went (5 minutes): {lines[-6:]}")
        ctx.check(h.get("worker") == "" and "paused" not in str(row[3] if len(row) > 3 else ""), f"{NAMES[w]}: Health still says: {row}")
        ctx.check(0 <= gap < MAX_GAP, f"{NAMES[w]}: REAPER's thread paused {gap:.3f} s (over {MAX_GAP} s)")
