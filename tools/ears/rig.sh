#!/bin/bash
# StudioSync "ears" on the test rig (docs/rt/rt-ears.md): desktop (d), laptop (l), LinuxBox (x), the Mac (m), each REAPER's dev eval hook.
#   rig.sh setup                     ears.jsfx into each REAPER's Effects/StudioSync Ears/, the pattern into a scratch folder on each
#                                    (the Mac: the scratch folder only; it never plays or arms anything: it has a real microphone)
#   rig.sh run d|l|x|m 'EARS={...}'  one ears.lua call on that computer (tagged result; retried if a shared hook hands back another's)
#   rig.sh live TAG SENDER [HUB]     polls on every computer of the run, the pattern fired on SENDER, the poll files fetched into $OUT
#                                    TAP="l x" (receivers): also each one's ears tap of SENDER's Play (its hub mix with HUB) and SENDER's
#                                    own, armed before the polls: each starts at its stream's first sound (ears.lua tap wait=), so the
#                                    taps hold the pattern however slow a hook is (a tap started by hand ended before the sound in rt-r1
#                                    r6, rt-r3 r8 and r13); the WAVs and .json fetched too. ARM (300 s armed), SLACK (60 s of slow hooks)
#                                    POLL=0: taps only (the poller holds REAPER's main thread 20 ms of every ~33 ms while it runs)
#   rig.sh cleanup                   ears.jsfx and the scratch folders off every computer of the run
# RIG="d l x" (default): the computers in the run; SONG="Cross Test" (default): the song every call works in (rt-l5: "LV Checks").
# Every call goes through tools/live/live.py's transport, which takes each hook's dev/.evallock (the laptop's path didn't: rt-ears "Left").
# Before "live": the sender needs `track add=true`, `load`, `live role=send`; the receivers `live role=recv volume=0` (0.01 through a hub).
# Afterwards: `live role=restore` everywhere (Deafen back on), `hub peer='' serve=0`, `track add=false`.
# Never a microphone; never audio on a speaker above -40 dB (receivers at volume 0, or 0.01 for a hub's mix).
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
LIVE="$HERE/../live/live.py"
OUT="${OUT:-$HERE/out}"                                     # (local results; keep it outside the repo: OUT=/some/scratch rig.sh ...)
RIG="${RIG:-d l x}"
SONG="${SONG:-Cross Test}"
D_FX="J:/Portable Workstation/DAW/REAPER/Effects/StudioSync Ears"
L_FX="D:/Portable Workstation/DAW/REAPER/Effects/StudioSync Ears"
L_TMP="C:/Users/FMSJa/AppData/Local/Temp/rt-ears"
X="studio@${X_IP:-192.168.86.129}"; X_FX="/home/studio/REAPER/Effects/StudioSync Ears"; X_TMP="/tmp/rt-ears"
M_TMP="/tmp/rt-ears"
declare -A PEER=([d]=james-main.tail99132c.ts.net:47281 [l]=james-laptop.tail99132c.ts.net:47281 [x]=linuxbox.tail99132c.ts.net:47281
                 [m]=chilis-macbook-pro.tail99132c.ts.net:47281)
declare -A TMP=([d]="$(cygpath -m "$OUT" 2>/dev/null || echo "$OUT")" [l]="$L_TMP" [x]="$X_TMP" [m]="$M_TMP")

run() { # run d|l|x|m 'EARS={...}' [seconds]
  local w="$1" pre="$2" t="${3:-30}" src="$OUT/.ears_$1.lua" out=""
  mkdir -p "$OUT"
  { printf '%s\n' "$pre"; printf 'if EARS and EARS.song == nil then EARS.song = [==[%s]==] end\n' "$SONG"; cat "$HERE/ears.lua"; } > "$src"
  for try in 1 2 3; do
    out=$(python "$LIVE" eval "$w" "$(cygpath -m "$src" 2>/dev/null || echo "$src")" --timeout "$t" 2>&1)
    case "$out" in *EARS*) printf '%s\n' "$out" | grep EARS; return 0 ;; esac
    echo "(not this call's result, try $try: $(printf '%s' "$out" | tail -1 | cut -c1-160))" >&2; sleep 2
  done
  return 1
}

fetch() { # fetch w file: one computer's scratch file into $OUT (the desktop's is there already)
  case "$1" in
    l) scp -q "laptop:$L_TMP/$2" "$OUT/" ;;
    x) scp -q "$X:$X_TMP/$2" "$OUT/" ;;
    m) scp -q "mac:$M_TMP/$2" "$OUT/" ;;
  esac
}

case "${1:-}" in
  setup)
    python "$HERE/ears.py" pattern "$OUT/pattern" >/dev/null
    for w in $RIG; do
      case "$w" in
        d) mkdir -p "$D_FX" && cp "$HERE/ears.jsfx" "$D_FX/" ;;
        l) ssh laptop "New-Item -ItemType Directory -Force '$L_FX','$L_TMP' | Out-Null" && scp -q "$HERE/ears.jsfx" "laptop:$L_FX/" && scp -q "$OUT/pattern/pattern.f32" "laptop:$L_TMP/" ;;
        x) ssh "$X" "mkdir -p '$X_FX' $X_TMP" && scp -q "$HERE/ears.jsfx" "$X:$X_FX/" && scp -q "$OUT/pattern/pattern.f32" "$X:$X_TMP/" ;;
        m) ssh mac "mkdir -p $M_TMP" ;;
      esac
    done
    echo "pattern.f32 is at ${TMP[d]}/pattern/pattern.f32 (desktop); $L_TMP/pattern.f32 (laptop), $X_TMP/pattern.f32 (LinuxBox) when in the run" ;;
  run) run "$2" "$3" "${4:-30}" ;;
  live) # live TAG SENDER [HUB]
    T="$2"; S="$3"; HB="${4:-}"; WAIT="${WAIT:-12}"
    hubarg() { [ -z "$HB" ] && return; if [ "$1" = "$HB" ]; then printf ", hub_peer='', hub_serve=1"; else printf ", hub_peer='%s', hub_serve=0" "${PEER[$HB]}"; fi; }
    TAP="${TAP:-}"; ARM="${ARM:-300}"; SLACK="${SLACK:-60}"; POLL="${POLL:-1}"
    # (rt-audio3: the taps are armed first, each waiting up to ARM s for the stream's first sound, so however long a hook takes to run a
    # call the tap holds the pattern; then the polls, long enough to outlast SLACK s of slow hooks; then WAIT s of silence and the fire)
    for r in $TAP; do
      st=play; [ -n "$HB" ] && [ "$r" != "$HB" ] && st=hub
      run "$r" "EARS={mode='tap', peer='$([ "$st" = hub ] && echo "${PEER[$HB]}" || echo "${PEER[$S]}")', stream='$st', secs=30, wait=$ARM, out=[[${TMP[$r]}/${T}_$r.wav]]}"
    done
    [ -n "$TAP" ] && run "$S" "EARS={mode='tap', peer='', stream='play', secs=30, wait=$ARM, out=[[${TMP[$S]}/${T}_$S.wav]]}"
    if [ "$POLL" = 1 ]; then
      for w in $RIG; do run "$w" "EARS={mode='poll', out=[[${TMP[$w]}/${T}_$w.jsonl]], secs=$((45 + WAIT + SLACK))$(hubarg "$w")}"; done
    fi
    sleep "$WAIT"
    run "$S" "EARS={mode='fire', slot=0}"
    sleep 45
    [ "$POLL" = 1 ] && for w in $RIG; do fetch "$w" "${T}_$w.jsonl"; done
    for w in $TAP $([ -n "$TAP" ] && echo "$S"); do fetch "$w" "${T}_$w.wav"; fetch "$w" "${T}_$w.wav.json"; done
    [ -n "$TAP" ] && echo "taps: python $HERE/ears.py wav $OUT/${T}_$S.wav $OUT/${T}_<receiver>.wav --pattern $OUT/pattern --stamps (speed against the two devices' real rates, steady, no_gaps; --gain 0.01 for a hub's mix)"
    [ "$POLL" = 1 ] && echo "compare: python $HERE/ears.py env $OUT/pattern $OUT/${T}_$S.jsonl $OUT/${T}_<receiver>.jsonl --peer <sender name> (or --hub --gain 0.01)"
    true ;;
  cleanup)
    for w in $RIG; do
      case "$w" in
        d) rm -rf "$D_FX" ;;
        l) ssh laptop "Remove-Item -Recurse -Force -ErrorAction SilentlyContinue '$L_FX','$L_TMP'" 2>/dev/null ;;
        x) ssh "$X" "rm -rf '$X_FX' $X_TMP" ;;
        m) ssh mac "rm -rf $M_TMP" ;;
      esac
    done ;;
  *) sed -n 2,18p "$0" ;;
esac
