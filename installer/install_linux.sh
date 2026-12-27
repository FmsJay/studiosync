#!/bin/bash
set -u
REPO="FmsJay/studiosync"
TAG="${BS_TAG:-main}"
REAPER_VERSION="7.86"
REAPACK="v1.2.6"
SWS="v2.14.0.7"
JSAPI="v1.310"
case "$(uname -m)" in
x86_64|amd64) ARCH=x86_64;;
aarch64|arm64) ARCH=aarch64;;
armv7*|armv8l|armhf) ARCH=armv7l;;
*) echo "StudioSync's Linux setup runs on x86_64, aarch64 or armv7l computers; this one is $(uname -m)."; exit 1;;
esac
[ "$ARCH" = aarch64 ] && [ "$(getconf LONG_BIT 2>/dev/null)" = 32 ] && ARCH=armv7l
case "$ARCH" in x86_64) GOARCH=amd64; DEBARCH=amd64;; aarch64) GOARCH=arm64; DEBARCH=arm64;; *) GOARCH=arm; DEBARCH=armhf;; esac
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
BIN="$HOME/.local/bin"
[ "$(uname -s)" = Linux ] || { echo "This is the Linux setup. On a Mac, use the invitation's Mac line; on Windows, its Windows line."; exit 1; }
[ "$(id -u)" = 0 ] && { echo "Run this as yourself, not as root (no sudo in front of it): everything goes in your own home folder, and it asks before the one step that needs sudo."; exit 1; }
WORK="$(mktemp -d "${TMPDIR:-/tmp}/studiosync_setup.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
say()  { printf '\033[36m%s\033[0m\n' "$*"; }
ok()   { printf '\033[32m  OK  %s\033[0m\n' "$*"; }
warn() { printf '\033[33m  !!  %s\033[0m\n' "$*"; }
ask()  { local a; read -e -r -p "$1${2:+ [$2]} " a </dev/tty; echo "${a:-${2:-}}"; }
plain() {
local t
t="$(printf '%s' "$1" | perl -CS -MUnicode::Normalize -e 'my %m = (0xC6,"AE",0xE6,"ae",0xD8,"O",0xF8,"o",0xDF,"ss",0xDE,"Th",0xFE,"th",0xD7,"x",0xD0,"D",0xF0,"d",0x152,"OE",0x153,"oe",0x141,"L",0x142,"l",0x110,"D",0x111,"d",0x126,"H",0x127,"h",0x131,"i",0x132,"IJ",0x133,"ij",0x138,"k",0x13F,"L",0x140,"l",0x149,"n",0x14A,"N",0x14B,"n",0x166,"T",0x167,"t",0x17F,"s"); local $/; $_ = NFD(<STDIN>); s/\p{Mn}//g; s{([^\x00-\x7f])}{$m{ord $1} // ""}ge; print' 2>/dev/null)" ||
t="$(printf '%s' "$1" | iconv -f UTF-8 -t ASCII//TRANSLIT 2>/dev/null)"
printf '%s' "$t" | LC_ALL=C tr -cd 'A-Za-z0-9 _-' | sed 's/^ *//; s/ *$//'
}
yes()  { case "$1" in [yY]*) return 0;; *) return 1;; esac; }
{ while IFS= read -r -t 0.3 _ </dev/tty; do :; done; } 2>/dev/null
detach() { setsid "$@" >/dev/null 2>&1 </dev/null & }
browse() { say "  Opening $1"; command -v xdg-open >/dev/null && detach xdg-open "$1"; }
told_pw=""
sudo_ok() {
command -v sudo >/dev/null || { warn "$1 needs sudo, which this computer doesn't have: skipped"; return 1; }
case "${BS_SUDO:-}" in
[yY]*) ;;
[nN]*) return 1;;
*) yes "$(ask "$1 needs your password (sudo: it installs system-wide). Do it now? (y/n)" y)" || return 1;;
esac
[ -n "$told_pw" ] && return 0
told_pw=1
say "Type your login password when sudo asks: nothing shows while you type, that's normal. It's used only to install."
}
say "StudioSync setup"
echo "This installs what StudioSync needs and sets it up. It asks a few questions first (unless they were given up front)."
echo "Everything goes in for you only, in your home folder; the one thing that needs your password (sudo) is asked first,"
echo "and can be skipped. Nothing already installed is changed."
echo
if [ -n "${BS_PLUGINS_ONLY:-}" ]; then
PLUGINS=y; EXTRAS="${BS_EXTRAS:-n}"
say "Getting StudioSync's plug-in pack$(yes "$EXTRAS" && echo ' and the extras') ..."
else
say "A studio is the group you work with: StudioSync shares your projects with them as you work."
ID_RE='^[A-Z0-9]{7}(-[A-Z0-9]{7}){7}$'
TS_LINK_RE='https://(login|console)\.tailscale\.com/[A-Za-z0-9/_.?=-]+'
read_invite() {
local re1='studiosync-join:([A-Z0-9-]+):([A-Za-z0-9-]+):([^[:cntrl:]]*)'
local re2="-HostId[[:space:]]+([A-Z0-9-]+)[[:space:]]+-BandId[[:space:]]+([A-Za-z0-9-]+)[[:space:]]+-BandName[[:space:]]+'([^']*)'"
local re3="BS_HOST_ID=([A-Z0-9-]+)[[:space:]]+BS_BAND_ID=([A-Za-z0-9-]+)[[:space:]]+BS_BAND_NAME='([^']*)'"
local line bare
INV_ID=""; INV_BAND=""; INV_NAME=""; INV_KEY="$(printf '%s' "$1" | grep -o 'tskey-auth-[A-Za-z0-9-]*' | head -1)"; INV_TS="$(printf '%s' "$1" | grep -oE "$TS_LINK_RE" | head -1)"
while IFS= read -r line; do
if [[ "$line" =~ $re1 ]] || [[ "$line" =~ $re2 ]] || [[ "$line" =~ $re3 ]]; then
echo "${BASH_REMATCH[1]}" | grep -Eq "$ID_RE" && { INV_ID="${BASH_REMATCH[1]}"; INV_BAND="${BASH_REMATCH[2]}"; INV_NAME="${BASH_REMATCH[3]}"; return 0; }
fi
done <<< "$1"
bare="$(printf '%s' "$1" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')"
echo "$bare" | grep -Eq "$ID_RE" && { INV_ID="$bare"; return 0; }
return 1
}
LATER=""
if [ "${BS_HOSTING:-}" = later ]; then HOSTING=n; LATER=1
elif [ -n "${BS_HOSTING:-}" ]; then HOSTING="$BS_HOSTING"
elif [ -n "${BS_HOST_ID:-}" ]; then HOSTING=n
else
say "Did someone send you an invitation to their studio? Paste it here (all of it, or just its line starting studiosync-join)."
say "Starting a studio of your own right now? Type s. Neither yet? Just press Enter: start one or join one later, on StudioSync's Studio page."
HOSTING=n
while :; do
text=""; read -r -p "Invitation: " text </dev/tty
while IFS= read -r -t 1 l </dev/tty; do text="$text"$'\n'"$l"; done
trimmed="$(printf '%s' "$text" | tr -d '[:space:]')"
[ -z "$trimmed" ] && { LATER=1; break; }
case "$trimmed" in s|S|start|Start) HOSTING=y; break;; esac
if read_invite "$text"; then
BS_HOST_ID="$INV_ID"; BS_BAND_ID="$INV_BAND"; BS_BAND_NAME="$INV_NAME"; [ -n "$INV_KEY" ] && [ -z "${BS_TS_KEY:-}" ] && BS_TS_KEY="$INV_KEY"
[ -n "$INV_TS" ] && [ -z "${BS_TS_INVITE:-}" ] && BS_TS_INVITE="$INV_TS"
ok "Joining ${INV_NAME:-their studio}"; break
fi
warn "That isn't an invitation. Paste it again (the line starting studiosync-join is enough), type s to start a studio, or press Enter for later."
done
fi
JOINING=""; ! yes "$HOSTING" && [ -z "$LATER" ] && JOINING=1
HOST_ID="$(echo "${BS_HOST_ID:-}" | tr '[:lower:]' '[:upper:]')"
if [ -n "$JOINING" ]; then
echo "$HOST_ID" | grep -Eq "$ID_RE" || { warn "The invitation's device ID isn't a whole one: ask for a new invitation."; exit 1; }
elif [ -n "$LATER" ]; then
say "No studio yet: when you want one, StudioSync's Studio page has Start a studio and Join a studio."
else
say "Starting a studio: at the end, StudioSync's Studio page has Invite collaborators, which makes the message to send each collaborator."
fi
USERNAME_BS="$(plain "${BS_USER:-}")"
while [ -z "$USERNAME_BS" ]; do
full="$(getent passwd "$USER" 2>/dev/null | cut -d: -f5 | cut -d, -f1 | cut -d' ' -f1)"
typed="$(ask "Your name, as the studio will see it (you can change it later)" "$(plain "${full:-$USER}")")"
USERNAME_BS="$(plain "$typed")"
[ -n "$USERNAME_BS" ] && [ "$USERNAME_BS" != "$typed" ] && say "Using the name '$USERNAME_BS' (plain letters only)."
[ -z "$USERNAME_BS" ] && [ -n "$typed" ] && warn "Names here are in Latin letters (A to Z), digits, spaces, - and _: type yours that way."
done
FOLDER_ID="$(printf '%s' "${BS_BAND_ID:-}" | LC_ALL=C tr 'A-Z' 'a-z' | LC_ALL=C tr -cd 'a-z0-9-')"
if [ -n "$JOINING" ] && [ -z "$FOLDER_ID" ]; then
FOLDER_ID="$(ask "The studio's ID, if whoever set it up gave you one (press Enter if not)" bandsync | LC_ALL=C tr -cd 'a-z0-9-')"
[ -n "$FOLDER_ID" ] || FOLDER_ID=bandsync
fi
case "$FOLDER_ID" in bandsync|bandsync-*|studiosync-*|"") ;; *) warn "That studio ID ($FOLDER_ID) isn't a StudioSync one: ask for a new invitation."; exit 1 ;; esac
BAND_NAME="$(plain "${BS_BAND_NAME:-}")"
if yes "$HOSTING" && [ -z "$BAND_NAME" ]; then
while [ -z "$BAND_NAME" ]; do
typed="$(ask "Name your studio" "My studio")"; BAND_NAME="$(plain "$typed")"
[ -z "$BAND_NAME" ] && warn "Names here are in Latin letters (A to Z), digits, spaces, - and _: type it that way."
done
fi
[ -n "$BAND_NAME" ] || BAND_NAME="the studio"
DEF_ROOT="$HOME/StudioSync"; [ -d "$HOME/BandSync" ] && DEF_ROOT="$HOME/BandSync"
if [ "$FOLDER_ID" != bandsync ]; then DEF_ROOT="$HOME/StudioSync $BAND_NAME"; fi
[ -n "$LATER" ] && DEF_ROOT="$HOME/StudioSync"
while :; do
ROOT="${BS_ROOT:-$DEF_ROOT}"
ROOT="$(printf '%s' "$ROOT" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e "s/^'\(.*\)'$/\1/")"
ROOT="${ROOT/#\~/$HOME}"
ROOT="${ROOT%/}"
case "$ROOT" in /*) break;; esac
warn "BS_ROOT isn't a full folder path (it should start with / or ~): using $DEF_ROOT instead."
BS_ROOT=""
done
[ -z "$LATER" ] && say "$BAND_NAME's shared folder: $ROOT"
if [ -z "$FOLDER_ID" ] && [ -z "$LATER" ]; then
if [ -f "$ROOT/_band/band.json" ]; then FOLDER_ID="$(sed -n 's/.*"id"[^"]*"\([^"]*\)".*/\1/p' "$ROOT/_band/band.json" | head -1)"
elif [ -n "$(ls -A "$ROOT" 2>/dev/null)" ]; then FOLDER_ID=bandsync; fi
if [ -z "$FOLDER_ID" ]; then
SLUG="$(printf '%s' "$BAND_NAME" | tr '[:upper:]' '[:lower:]' | LC_ALL=C sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')"
FOLDER_ID="studiosync-${SLUG:-group}-$(printf '%04x' $((RANDOM * 2)))"
fi
fi
DRIVE_NAME="StudioSync"; [ "$FOLDER_ID" != bandsync ] && DRIVE_NAME="StudioSync - $BAND_NAME"
LIVE="${BS_LIVE:-y}"
SOLO="${BS_SOLO:-y}"
if [ -z "${BS_PLUGINS:-}" ]; then
say "The free plug-in pack: synths, guitar and bass amps, a tuner, EQ, compressor, reverb, delay, tape, drum kits and keys"
say "(Surge XT, Dexed, OB-Xf, Airwindows, Dragonfly, Chow, BYOD, ZL and more: the ones with a Linux version), so everyone hears the same sounds."
fi
PLUGINS="${BS_PLUGINS:-$(ask "Install it? (recommended) (y/n)" y)}"
EXTRAS="${BS_EXTRAS:-n}"
if yes "$PLUGINS" && [ -z "${BS_EXTRAS:-}" ]; then
say "The bigger extras (about 1.2 GB): a grand piano, a real drum kit, an amp capture player, vocal tuning, a 303 bass, mallets, and the Odin 2 and Monique synths."
[ -n "$JOINING" ] && say "Without them you still hear parts made with them, but can't play or change those sounds. You can add them later: StudioSync's Plug-ins page."
EXTRAS="$(ask "Install the extras too? (y/n)" n)"
fi
PERSONA_IDS="pro_tools pro_tools_intro logic garageband ableton fl_studio cubase nuendo studio_one bitwig cakewalk reason audacity audition"
PERSONA=""
case "${BS_REAPERSONA:-}" in
[yY]*|[nN]|[nN][oO]) ;;
"")
say "Used to another music app? REAPER can take on its shortcuts, mouse and look (ReaPersona, free; switch back any time):"
i=0; for n in "Pro Tools" "Pro Tools Intro (the free one)" "Logic Pro" "GarageBand" "Ableton Live" "FL Studio" "Cubase" "Nuendo" "Studio One or Fender Studio Pro" "Bitwig Studio" "Cakewalk or Sonar" "Reason" "Audacity" "Adobe Audition"; do
i=$((i + 1)); printf '  %2d) %s\n' "$i" "$n"; done
while :; do
n="$(ask "Its number, or Enter for none")"
[ -z "$n" ] && break
case "$n" in *[!0-9]*) ;; *) [ "$n" -ge 1 ] && [ "$n" -le 14 ] && { PERSONA="$(echo "$PERSONA_IDS" | cut -d' ' -f"$n")"; break; };; esac
warn "A number from the list, or Enter."
done;;
*) PERSONA="$(printf '%s' "$BS_REAPERSONA" | tr '[:upper:]' '[:lower:]' | LC_ALL=C tr -cd 'a-z0-9_')";;
esac
REAPERSONA=n; { [ -n "$PERSONA" ] || yes "${BS_REAPERSONA:-n}"; } && REAPERSONA=y
echo
fi
say "Downloads show no progress here: a pause of a few minutes on a big one is normal."
PINS="
8310143c94d325f0180daf5f9ffbd5a22ebee3f9526dd36b79f221ba9613f386 https://github.com/AidaDSP/AIDA-X/releases/download/1.1.1/AIDA-X-1.1.1-linux-arm64.tar.xz
e653b947582ef777efc09946ceaac04d34d14c4edbcbe6cdef1ccb588dc55448 https://github.com/AidaDSP/AIDA-X/releases/download/1.1.1/AIDA-X-1.1.1-linux-armhf.tar.xz
3fbdf688fdd9d19a958921949a8e866bbc6abd686035d02849fe28b153238f66 https://github.com/AidaDSP/AIDA-X/releases/download/1.1.1/AIDA-X-1.1.1-linux-x86_64.tar.xz
c1803ae57b717bab04ef2072c10284bcb7d44fbe352d42645075b0c6875c9aeb https://github.com/Chowdhury-DSP/BYOD/releases/download/v1.3.0/BYOD-Linux-x64-1.3.0.deb
332749bba2fcfefeb68c105b9f55fd71aa7a8bfb524f592cbb68cc6c0581a767 https://github.com/Chowdhury-DSP/ChowMatrix/releases/download/v1.3.0/ChowMatrix-Linux-x64-1.3.0.deb
be5ad3a6174f9d3eaeae27f6f6820e03a631559f4c6f46db0852acd046667d82 https://github.com/NicoFerni/snaptune/releases/download/v2.6.1/SnapTune-2.6.1-Linux-arm64.tar.gz
1e4c3acf992aac27e1c5d458481066ef1184a26acb02c46ea59cd8a5d7b6795c https://github.com/NicoFerni/snaptune/releases/download/v2.6.1/SnapTune-2.6.1-Linux.tar.gz
772c0db9b65c340dab24b3942c8e962a268befbe0a1bb1bb9927f33a59b1ca45 https://github.com/ZL-Audio/ZLCompressor/releases/download/0.6.1/ZL.Compressor-0.6.1-Linux-arm64.zip
00d7201fc9643f7b7c49d9791d1e5fc73528835a5dba40a3866fd4a274767ae6 https://github.com/ZL-Audio/ZLCompressor/releases/download/0.6.1/ZL.Compressor-0.6.1-Linux-x86-64.zip
94e8287fc7817f30bd14772b289bada45a1c7fe4c73028eeb31f7a520e4304c3 https://github.com/ZL-Audio/ZLEqualizer/releases/download/1.4.2/ZL.Equalizer.2-1.4.2-Linux-arm64.zip
2484e7c6037c1e2d2409e5c6cc37c7ae4bbeadc8ec5ab6d1fbbb4084002a5963 https://github.com/ZL-Audio/ZLEqualizer/releases/download/1.4.2/ZL.Equalizer.2-1.4.2-Linux-x86-64.zip
54127bb66a88e5dff23001d2c4141b47da233f71290b02be070e3f7326cb7ba6 https://github.com/asb2m10/dexed/releases/download/v1.1.1/Dexed-1.1.1-lnx.zip
fa833c2e3367760c4103457ae2dd10bbd84543e80f6750bd695dd4f2e60fa2a3 https://github.com/cfillion/reapack/releases/download/v1.2.6/reaper_reapack-aarch64.so
2a2b6c310c26e9799f264897aea042d1200a7d09f07d7194659710c48fed643a https://github.com/cfillion/reapack/releases/download/v1.2.6/reaper_reapack-armv7l.so
35d80f63d8174c964af589c7d87c4728aa18f06899dce873e33f8d552d1bc7e0 https://github.com/cfillion/reapack/releases/download/v1.2.6/reaper_reapack-x86_64.so
71aaae1c454ac83ac16b248d4cc99c12bf6d11452a87376fcb6b1e79060e3a5c https://github.com/jatinchowdhury18/AnalogTapeModel/releases/download/v2.11.4/ChowTapeModel-Linux-x64-2.11.4.deb
6c830ad1b1cc028b0f3c4f4c0a4b073d7193ba1c8783528ed9365df1fc9b23c2 https://github.com/michaelwillis/dragonfly-reverb/releases/download/3.2.10/dragonfly-reverb-3.2.10-linux-arm64.tar.xz
f92983910c1d9b039ba7838631f4a3a08917c7dc34eef11e58e331194791a20e https://github.com/michaelwillis/dragonfly-reverb/releases/download/3.2.10/dragonfly-reverb-3.2.10-linux-armhf.tar.xz
59f1593120de82e31dd194e2ab1536af14fec2b3ec6ec45abf6d9c8ac02ef430 https://github.com/michaelwillis/dragonfly-reverb/releases/download/3.2.10/dragonfly-reverb-3.2.10-linux-x86_64.tar.xz
9c85a7df9389f9ad5ea3f52cda980fa93aa4fefcf1b61f2ee6f0f5660f1deff8 https://github.com/midilab/jc303/releases/download/v0.14.1/jc303-0.14.1-linux_x64-plugins.zip
3dfe42fccd2cd4fee7d7a7e93f905bd1c90a1b4c53ad81c4eedc318c5162534c https://github.com/TheWaveWarden/odin2/releases/download/v2.4.2/Odin2-synth_2.4-2.deb
615b66ae9e38e01aabb2e5e2a21fb0ffe3c1bab9587c1a2620f62c6e80e9a409 https://github.com/reaper-oss/sws/releases/download/v2.14.0.7/reaper_sws-aarch64.so
c7476b0aaba07079e0a48b5041a34f1d154495a018d21e082dd968a32826f6d7 https://github.com/reaper-oss/sws/releases/download/v2.14.0.7/reaper_sws-armv7l.so
4cf0629aeeff346c1ed9a355ce826febfacf9775bd6f49f09b1b4f9f053b8644 https://github.com/reaper-oss/sws/releases/download/v2.14.0.7/reaper_sws-x86_64.so
2ddf18c7a008549feeecb1b652dbb0104ecec1557ce2b3ac4141d205e021511c https://github.com/surge-synthesizer/OB-Xf/releases/download/v1.1.1/ob-xf-Linux-v1.1.1.deb
a9a9a9b42e111bd41ee24157368ca2499cace806c505f7f8ccd9aeec03f251b7 https://github.com/surge-synthesizer/monique-monosynth/releases/download/Nightly/MoniqueMonosynth-2024-08-07-df7d339-Linux.zip
a6e55064487f624147d515b9ae5fc79a568b69746675b2083abde628ca7bb151 https://github.com/surge-synthesizer/releases-xt/releases/download/1.3.4/surge-xt-linux-x64-1.3.4.deb
7482a95771c7ac7adf1b59dd1c471ca11ab54387c35557a209d09a7b363dcda4 https://github.com/syncthing/syncthing/releases/download/v2.2.0/syncthing-linux-amd64-v2.2.0.tar.gz
0a847131e3e4f7667c4b4850c92efd89956252173e6b10a8c214cd1fbf5a02aa https://github.com/syncthing/syncthing/releases/download/v2.2.0/syncthing-linux-arm-v2.2.0.tar.gz
b318c3e4952685cc339587a5039a704e5f6c74fe39dd734b5623306f83ae4a36 https://github.com/syncthing/syncthing/releases/download/v2.2.0/syncthing-linux-arm64-v2.2.0.tar.gz
e39e0296d120c3eb4a844dfa3a72b8ed8f6091c3bacdde03d1172d985e69570f https://github.com/tiagolr/ripplerx/releases/download/v1.5.20/ripplerx-linux-v1.5.20.zip
81cda6a9979cdbaf4d7a261338e59b87c2d4f4a123d05049a5aeaaabe399e6d1 https://github.com/xunil-cloud/CloudReverb/releases/download/v0.5/CloudReverb-v0.5-Linux-x86_64.zip
5b06fd605ebcfed82cea39dabec180fa9905edc58a0d08c629d0672eba5f49ae https://raw.githubusercontent.com/juliansader/ReaExtensions/2100b96d99b8621f6145a0f02000036c23b3d938/js_ReaScriptAPI/v1.310/reaper_js_ReaScriptAPI64.so
c2f9d8616bd1dc6175993b82451e1c6e352c6761e7ae6d72400a3f3dfb03bedb https://www.reaper.fm/files/7.x/reaper786_linux_x86_64.tar.xz
5b33b51db5dac1f74172b449eb765b9778df4dbdcb164d930a947d8cb3476656 https://www.reaper.fm/files/7.x/reaper786_linux_aarch64.tar.xz
aa664586eb50316821934274ada173b66103808262d9d51454e850c4d96c6080 https://www.reaper.fm/files/7.x/reaper786_linux_armv7l.tar.xz
4207f322e10ad26b3054abe7c99dfb54da09843c8d0a50d0a82f8eff4972a0d1 https://raw.githubusercontent.com/tailscale/tailscale/v1.106.7/scripts/installer.sh
"
pin_of() { printf '%s\n' "$PINS" | awk -v u="$1" '$2 == u { print $1 }'; }
genuine() {
[ -n "$2" ] || return 1
[ "$2" = unsigned ] || [ "$(sha256sum "$1" | cut -d' ' -f1)" = "$2" ]
}
fetch() {
curl -fsSL "$1" -o "$2" && genuine "$2" "${3:-$(pin_of "$1")}" && return 0
rm -f "$2"; return 1
}
gh_asset() {
printf '%s\n' "$PINS" | grep -F "https://github.com/$1/" | grep -E -e "$2" | sed 's/^[^ ]* //' | head -1
}
GH_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/studiosync/github"
gh_release() {
local c h tag at
c="$GH_CACHE/$(printf '%s_%s' "$1" "$2" | tr -c 'A-Za-z0-9._-' '_')"; h="$WORK/gh_headers"
if [ -s "$c" ] && [ -z "$(find "$c" -mmin +60 2>/dev/null)" ]; then cat "$c"; return 0; fi
mkdir -p "$GH_CACHE"; : > "$h"
curl -fsSL -D "$h" "https://api.github.com/repos/$1/releases/$2" 2>/dev/null | grep -o '"browser_download_url": *"[^"]*"' | sed 's/.*"\(http[^"]*\)"/\1/' > "$c.part"
if [ ! -s "$c.part" ]; then
if tr -d '\r' < "$h" | grep -qi '^x-ratelimit-remaining: *0$' && [ ! -f "$WORK/gh_told" ]; then
: > "$WORK/gh_told";
at="$(tr -d '\r' < "$h" | sed -n 's/^[Xx]-[Rr]ate[Ll]imit-[Rr]eset: *//p' | head -1)"
at="$(date -d "@$at" +%H:%M 2>/dev/null || date -r "$at" +%H:%M 2>/dev/null)"
warn "GitHub's limit of 60 lookups an hour from this network is used up${at:+ (until $at)}: several computers installing at once? Reading GitHub's download pages instead." >&2
fi
tag="${2#tags/}"
curl -fsSL "https://github.com/$1/releases/expanded_assets/$tag" 2>/dev/null | grep -o 'href="/[^"]*/releases/download/[^"]*"' | sed 's#^href="#https://github.com#; s#"$##' > "$c.part"
fi
[ -s "$c.part" ] && mv -f "$c.part" "$c" && cat "$c" && return 0
rm -f "$c.part"; return 1
}
gh_asset_tag() {
gh_release "$1" "tags/$2" | grep -E -e "$3" | head -1
}
unpack() {
mkdir -p "$2"
case "$1" in
*.deb) if command -v dpkg-deb >/dev/null; then dpkg-deb -x "$1" "$2"
else (cd "$2" && ar x "$1" && tar -xf data.tar.* && rm -f data.tar.* control.tar.* debian-binary); fi;;
*.zip) if command -v unzip >/dev/null; then unzip -q -o "$1" -d "$2" </dev/null; else python3 -I -m zipfile -e "$1" "$2"; fi;;
*) tar -xf "$1" -C "$2";;
esac
}
find_reaper() {
local p c
p="$(pgrep -x reaper | head -1)"
if [ -n "$p" ]; then
[ -f "/proc/$p/root/.flatpak-info" ] && { echo flatpak; return 0; }
c="$(tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | sed -n 's/^APPIMAGE=//p' | head -1)"; [ -n "$c" ] && [ -x "$c" ] && { echo "$c"; return 0; }
c="$(readlink -f "/proc/$p/exe" 2>/dev/null)"; [ -x "$c" ] && { echo "$c"; return 0; }
fi
if [ -n "${BS_REAPER:-}" ]; then
for c in "$BS_REAPER" "$BS_REAPER/reaper"; do [ -f "$c" ] && [ -x "$c" ] && { echo "$c"; return 0; }; done
fi
c="$(command -v reaper 2>/dev/null)" && c="$(readlink -f "$c")" && [ -x "$c" ] && { echo "$c"; return 0; }
for c in "$HOME/opt/REAPER/reaper" /opt/REAPER/reaper "$HOME/REAPER/reaper"; do [ -x "$c" ] && { echo "$c"; return 0; }; done
command -v flatpak >/dev/null && flatpak info fm.reaper.Reaper >/dev/null 2>&1 && { echo flatpak; return 0; }
for c in "$HOME"/Applications/*[Rr][Ee][Aa][Pp][Ee][Rr]*.AppImage "$HOME"/*[Rr][Ee][Aa][Pp][Ee][Rr]*.AppImage "$HOME"/Downloads/*[Rr][Ee][Aa][Pp][Ee][Rr]*.AppImage; do
[ -f "$c" ] && [ -x "$c" ] && { echo "$c"; return 0; }
done
return 1
}
if [ -z "${BS_PLUGINS_ONLY:-}" ]; then
if ! find_reaper >/dev/null && [ -z "${BS_REAPER:-}" ]; then
BS_REAPER="$(ask "REAPER wasn't found. If it's somewhere else (a portable copy), type the folder it's in; or press Enter to install it")"
BS_REAPER="$(printf '%s' "$BS_REAPER" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e "s/^'\(.*\)'$/\1/")"; BS_REAPER="${BS_REAPER/#\~/$HOME}"
[ -n "$BS_REAPER" ] && ! find_reaper >/dev/null && warn "No REAPER in $BS_REAPER: installing one."
fi
if REAPER_BIN="$(find_reaper)"; then ok "REAPER is already installed ($REAPER_BIN)"
else
say "Installing REAPER $REAPER_VERSION into ~/opt/REAPER (a 60-day evaluation; see reaper.fm for the license) ..."
rtar="$WORK/reaper.tar.xz"
if fetch "https://www.reaper.fm/files/${REAPER_VERSION%%.*}.x/reaper${REAPER_VERSION//./}_linux_$ARCH.tar.xz" "$rtar" && tar -xJf "$rtar" -C "$WORK"; then
sh "$WORK/reaper_linux_$ARCH/install-reaper.sh" --install "$HOME/opt" --integrate-user-desktop --quiet >"$WORK/reaper_install.log" 2>&1 </dev/null
if [ -x "$HOME/opt/REAPER/reaper" ]; then
mkdir -p "$BIN"; [ -e "$BIN/reaper" ] || ln -s "$HOME/opt/REAPER/reaper" "$BIN/reaper"
ok "REAPER installed (in your applications menu, and as 'reaper' in a new terminal)"
else warn "REAPER didn't install:"; tail -5 "$WORK/reaper_install.log"; fi
rm -rf "$rtar" "$WORK/reaper_linux_$ARCH"
else warn "REAPER didn't download: get it from reaper.fm"; fi
fi
st_running_home() {
local p v e h d best=""
for p in $(pgrep -x syncthing); do
v="$(tr '\0' '\n' < "/proc/$p/cmdline" 2>/dev/null | awk 'f { print; exit } /^--?(home|config)=/ { sub(/^[^=]*=/, ""); print; exit } /^--?(home|config)$/ { f = 1 }')"
e="$(tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null)"
[ -n "$v" ] || v="$(printf '%s\n' "$e" | sed -n 's/^ST\(HOME\|CONF\)DIR=//p' | head -1)"
if [ -z "$v" ]; then
h="$(printf '%s\n' "$e" | sed -n 's/^HOME=//p' | head -1)"; h="${h:-$HOME}"
for d in "$(printf '%s\n' "$e" | sed -n 's/^XDG_STATE_HOME=//p' | head -1)" "$h/.local/state" "$(printf '%s\n' "$e" | sed -n 's/^XDG_CONFIG_HOME=//p' | head -1)" "$h/.config"; do
[ -n "$d" ] && [ -f "$d/syncthing/config.xml" ] && { [ -z "$best" ] || [ "$d/syncthing/config.xml" -nt "$best/config.xml" ]; } && best="$d/syncthing"
done
v="$best"
fi
[ -n "$v" ] && [ -f "$v/config.xml" ] && { echo "$v"; return 0; }
done
return 1
}
st_old() { "$1" --version 2>/dev/null | head -1 | grep -Eq ' v(0\.|1\.([0-9]|1[0-8])\.)'; }
ST="$(command -v syncthing 2>/dev/null)"; [ -z "$ST" ] && [ -x "$BIN/syncthing" ] && ST="$BIN/syncthing"
ST_RUN_HOME="$(st_running_home)"
p="$(pgrep -x syncthing | head -1)"; [ -z "$ST" ] && [ -n "$p" ] && c="$(readlink -f "/proc/$p/exe" 2>/dev/null)" && [ -x "$c" ] && ST="$c"
if [ -n "$ST" ] && [ -z "$ST_RUN_HOME" ] && st_old "$ST"; then
warn "This computer's Syncthing ($("$ST" --version 2>/dev/null | head -1 | cut -d' ' -f2)) is too old for StudioSync: the current one goes in your home folder beside it."
ST=""; [ -x "$BIN/syncthing" ] && ! st_old "$BIN/syncthing" && ST="$BIN/syncthing"
fi
if [ -n "$ST" ]; then ok "Syncthing is already installed${ST_RUN_HOME:+ (and running, with its settings in $ST_RUN_HOME)}"
else
say "Installing Syncthing ..."
if command -v brew >/dev/null && brew install syncthing </dev/null >/dev/null 2>&1 && [ -x "$(brew --prefix)/bin/syncthing" ]; then
ST="$(brew --prefix)/bin/syncthing"; ok "Syncthing installed (Homebrew)"
else
if fetch "$(gh_asset syncthing/syncthing "linux-$GOARCH-v")" "$WORK/syncthing.tar.gz" && tar -xzf "$WORK/syncthing.tar.gz" -C "$WORK" && mkdir -p "$BIN" && install -m 755 "$WORK"/syncthing-linux-*/syncthing "$BIN/syncthing"; then
ST="$BIN/syncthing"; ok "Syncthing installed (into ~/.local/bin)"
else
pm=""; for c in apt-get dnf zypper pacman; do command -v $c >/dev/null && { pm=$c; break; }; done
if [ -n "$pm" ] && sudo_ok "Syncthing from your distribution (its download didn't work)"; then
case "$pm" in pacman) sudo pacman -S --noconfirm syncthing;; *) sudo "$pm" install -y syncthing;; esac </dev/null >/dev/null 2>&1
ST="$(command -v syncthing 2>/dev/null)"
fi
[ -n "$ST" ] && ok "Syncthing installed" || warn "Syncthing didn't install: get it from syncthing.net"
fi
fi
fi
if yes "$LIVE"; then
if command -v tailscale >/dev/null; then ok "Tailscale is already installed"
elif sudo_ok "Tailscale (hearing each other live, and playing together)"; then
say "Installing Tailscale with its official script ..."
if fetch https://raw.githubusercontent.com/tailscale/tailscale/v1.106.7/scripts/installer.sh "$WORK/tailscale.sh" && sh "$WORK/tailscale.sh" </dev/null && sudo tailscale set --operator="$USER" </dev/null; then ok "Tailscale installed"
else warn "Tailscale didn't install: see tailscale.com/download/linux"; fi
fi
fi
TS="$(command -v tailscale 2>/dev/null)"
TS_TAGGED=""
TS_OP_ASKED=""
ts_operator() {
[ -n "$TS_OP_ASKED" ] && return 1
TS_OP_ASKED=1
sudo_ok "Letting you sign in to Tailscale without sudo (tailscale set --operator=$USER)" && sudo "$TS" set --operator="$USER" </dev/null
}
ts_run() {
local out="$1" pid url i; shift
: > "$out"
"$TS" "$@" >"$out" 2>&1 </dev/null &
pid=$!; url=""
for i in $(seq 1 30); do url="$(grep -o 'https://login.tailscale.com/[^ ]*' "$out" | head -1)"; [ -n "$url" ] && break; kill -0 $pid 2>/dev/null || break; sleep 1; done
[ -n "$url" ] && browse "$url"
wait $pid && return 0
grep -qi 'access denied' "$out" && ts_operator && ts_run "$out" "$@"
}
ts_running() { "$TS" status --json --peers=false 2>/dev/null | tr -d '\n ' | grep -q '"BackendState":"Running"'; }
ts_expires() { "$TS" status --json --peers=false 2>/dev/null | grep -q '"KeyExpiry"'; }
if yes "$LIVE" && [ -n "$TS" ]; then
for i in 1 2 3 4 5; do "$TS" status --json 2>/dev/null | grep -q '"BackendState"' && break; sleep 1; done
tsst="$("$TS" status --json --peers=false 2>/dev/null | tr -d '\n ')"
TS_RUNNING=""; echo "$tsst" | grep -q '"BackendState":"Running"' && TS_RUNNING=1
out="$WORK/ts.txt"
if [ -n "${BS_TS_KEY:-}" ]; then
if "$TS" status --json --peers=false 2>/dev/null | tr -d '\n ' | grep -q '"tag:bandsync-guest"'; then ok "Tailscale is already on the studio's network as a guest"
elif ts_run "$out" login --authkey="$BS_TS_KEY" --timeout=120s; then ok "Tailscale joined the studio's network as a guest, until your invitation ends"
else warn "Tailscale couldn't join with the invitation's key (it works once, within 2 days of the invitation): ask for a new invitation."; fi
TS_TAGGED=1
elif echo "$tsst" | grep -q '"Tags":\["tag:bandsync"' || { [ -n "$TS_RUNNING" ] && ! echo "$tsst" | grep -q '"KeyExpiry"'; }; then
ok "Tailscale signed in, and stays signed in"; TS_TAGGED=1
elif [ -n "$TS_RUNNING" ]; then
ok "Tailscale is signed in (it signs out by itself every few months: see the end to keep it signed in)"
elif ! yes "$HOSTING"; then
TS_TAGGED=1; TS_LATER=1
else
say "Signing in to Tailscale: a browser page opens; sign in there (a free account: the one your studio's Tailscale uses, if it has one)."
if ts_run "$out" up --reset --timeout=300s; then ok "Tailscale signed in"
else warn "Tailscale sign-in didn't finish: run  tailscale up  in a terminal and sign in on the page it shows."; fi
fi
if [ -z "$TS_TAGGED" ] && ! ts_running; then
say "Sign in to Tailscale now: in another terminal run  tailscale up  and sign in on the page it shows. Waiting for it; press Enter to skip and do it later."
while ! ts_running; do read -t 3 -r </dev/tty && break; done
ts_running && ok "Tailscale signed in"
fi
TS_ASKED="$STATE/StudioSync/tailscale-expiry-asked"
if [ -z "$TS_TAGGED" ] && ts_running && ts_expires && [ ! -f "$TS_ASKED" ]; then
mkdir -p "$(dirname "$TS_ASKED")" && touch "$TS_ASKED"
say "One click keeps this computer signed in to Tailscale for good. In the page that opens: this computer's ... menu >"
say "Disable key expiry. Waiting for it; press Enter to skip (it then signs out by itself every few months)."
browse "https://login.tailscale.com/admin/machines"
while ts_expires; do read -t 3 -r </dev/tty && break; done
ts_expires || { ok "Tailscale stays signed in"; TS_TAGGED=1; }
fi
fi
fi
PLUG_SKIPPED=""
skip_plugin() { PLUG_SKIPPED="${PLUG_SKIPPED:+$PLUG_SKIPPED; }$1"; }
plugin_found() { find "$HOME/.vst3" "$HOME/.clap" "$HOME/.lv2" /usr/lib/vst3 /usr/local/lib/vst3 /usr/lib/clap /usr/lib/lv2 /usr/local/lib/lv2 -maxdepth 1 -name "$1" 2>/dev/null | grep -q .; }
have_plugin() { plugin_found "$2" && ok "$1 is already installed"; }
plugin_pkg() {
if plugin_found "$3"; then ok "$2 is already installed"; return 0; fi
[ -n "$1" ] || { warn "$2: no Linux download found, skipped"; skip_plugin "$2 (no download found)"; return 1; }
local f="$WORK/plugin_${1##*/}" x="$WORK/plugin_x" b n=0
say "Installing $2 ..."
fetch "$1" "$f" "${4:-}" || { warn "$2 didn't download, or it isn't the file its maker published: install it by hand"; return 1; }
rm -rf "$x"; unpack "$f" "$x" || { warn "$2: couldn't unpack it"; rm -rf "$f" "$x"; return 1; }
mkdir -p "$HOME/.vst3" "$HOME/.clap"
while IFS= read -r b; do cp -rf "$b" "$HOME/.vst3/"; n=$((n + 1)); done < <(find "$x" -name '*.vst3' -prune)
while IFS= read -r b; do cp -rf "$b" "$HOME/.clap/"; n=$((n + 1)); done < <(find "$x" -name '*.clap' -prune)
if [ $n -eq 0 ]; then mkdir -p "$HOME/.lv2"; while IFS= read -r b; do cp -rf "$b" "$HOME/.lv2/"; done < <(find "$x" -name '*.lv2' -type d -prune); fi
for b in "$x"/usr/share/*/; do
[ -d "$b" ] || continue
case "$(basename "$b")" in doc|applications|icons|pixmaps|man|metainfo|mime|lintian) ;; *) mkdir -p "$HOME/.local/share" && cp -rf "${b%/}" "$HOME/.local/share/";; esac
done
rm -rf "$f" "$x"
plugin_found "$3" && ok "$2 installed" || warn "$2 didn't install: install it by hand"
}
fetch_tgz() {
if [ -d "$3" ]; then ok "$2 is already there"; return 0; fi
mkdir -p "$(dirname "$3")"
if curl -fsSL "$1" | tar -xz -C "$(dirname "$3")" && mv "$(dirname "$3")/$4" "$3"; then return 0; fi
rm -rf "$(dirname "$3")/${4:?}"; warn "$2 didn't download"; return 1
}
if yes "$PLUGINS"; then
DA="$ARCH"; [ "$ARCH" = aarch64 ] && DA=arm64; [ "$ARCH" = armv7l ] && DA=armhf
ZA=""; [ "$ARCH" = x86_64 ] && ZA=x86-64; [ "$ARCH" = aarch64 ] && ZA=arm64
if [ "$ARCH" = x86_64 ]; then
have_plugin "Surge XT" "Surge XT*" || plugin_pkg "$(gh_asset surge-synthesizer/releases-xt 'linux-x64-[0-9.]+\.deb$')" "Surge XT" "Surge XT*"
have_plugin "Dexed" "Dexed*" || plugin_pkg "$(gh_asset asb2m10/dexed '-lnx\.zip$')" "Dexed" "Dexed*"
have_plugin "Airwindows Consolidated" "Airwindows*" || plugin_pkg "$(gh_asset_tag baconpaul/airwin2rack DAWPlugin 'Linux\.zip$')" "Airwindows Consolidated" "Airwindows*" unsigned
have_plugin "Chow Tape Model" "CHOW*" || plugin_pkg "$(gh_asset jatinchowdhury18/AnalogTapeModel 'Linux-x64.*\.deb$')" "Chow Tape Model" "CHOW*"
have_plugin "BYOD" "BYOD*" || plugin_pkg "$(gh_asset Chowdhury-DSP/BYOD 'Linux-x64.*\.deb$')" "BYOD" "BYOD*"
have_plugin "ChowMatrix" "ChowMatrix*" || plugin_pkg "$(gh_asset Chowdhury-DSP/ChowMatrix 'Linux-x64.*\.deb$')" "ChowMatrix" "ChowMatrix*"
have_plugin "CloudReverb" "CloudReverb*" || plugin_pkg "$(gh_asset xunil-cloud/CloudReverb 'CloudReverb-v[0-9.]+-Linux-x86_64\.zip$')" "CloudReverb" "CloudReverb*"
have_plugin "OB-Xf" "OB-Xf*" || plugin_pkg "$(gh_asset surge-synthesizer/OB-Xf 'ob-xf-Linux-v[0-9.]+\.deb$')" "OB-Xf" "OB-Xf*"
else skip_plugin "Surge XT, Dexed, Airwindows, Chow Tape Model, BYOD, ChowMatrix, OB-Xf and CloudReverb (no $ARCH build)"; fi
have_plugin "Dragonfly Reverb" "Dragonfly*" || plugin_pkg "$(gh_asset michaelwillis/dragonfly-reverb "linux-$DA\.tar\.xz$")" "Dragonfly Reverb" "Dragonfly*"
if [ -n "$ZA" ]; then
have_plugin "ZL Equalizer 2" "ZL Equalizer*" || plugin_pkg "$(gh_asset ZL-Audio/ZLEqualizer "Linux-$ZA\.zip$")" "ZL Equalizer 2" "ZL Equalizer*"
have_plugin "ZL Compressor" "ZL Compressor*" || plugin_pkg "$(gh_asset ZL-Audio/ZLCompressor "Linux-$ZA\.zip$")" "ZL Compressor" "ZL Compressor*"
else skip_plugin "ZL Equalizer 2 and ZL Compressor (no $ARCH build)"; fi
if yes "$EXTRAS"; then
skip_plugin "Neural Amp Modeler (no Linux build: AIDA-X plays amp captures instead)"
have_plugin "AIDA-X" "AIDA-X*" || plugin_pkg "$(gh_asset AidaDSP/AIDA-X "linux-$DA\.tar\.xz$")" "AIDA-X" "AIDA-X*"
if [ "$ARCH" = x86_64 ]; then plugin_pkg "$(gh_asset TheWaveWarden/odin2 '\.deb$')" "Odin 2" "Odin2*"
else skip_plugin "Odin 2 (no $ARCH build)"; fi
if [ "$ARCH" = x86_64 ]; then
have_plugin "SnapTune" "SnapTune*" || plugin_pkg "$(gh_asset NicoFerni/snaptune 'SnapTune-[0-9.]+-Linux\.tar\.gz$')" "SnapTune" "SnapTune*"
have_plugin "JC303" "JC303*" || plugin_pkg "$(gh_asset midilab/jc303 'jc303-[0-9.]+-linux_x64-plugins\.zip$')" "JC303" "JC303*"
have_plugin "RipplerX" "RipplerX*" || plugin_pkg "$(gh_asset tiagolr/ripplerx 'ripplerx-linux-v[0-9.]+\.zip$')" "RipplerX" "RipplerX*"
have_plugin "Monique" "Monique*" || plugin_pkg "$(gh_asset surge-synthesizer/monique-monosynth '-Linux\.zip$')" "Monique" "Monique*"
elif [ "$ARCH" = aarch64 ]; then
have_plugin "SnapTune" "SnapTune*" || plugin_pkg "$(gh_asset NicoFerni/snaptune 'SnapTune-[0-9.]+-Linux-arm64\.tar\.gz$')" "SnapTune" "SnapTune*"
skip_plugin "JC303, RipplerX and Monique (no $ARCH build)"
else skip_plugin "SnapTune, JC303, RipplerX and Monique (no $ARCH build)"; fi
DOCS="$(xdg-user-dir DOCUMENTS 2>/dev/null)"; { [ -n "$DOCS" ] && [ "$DOCS" != "$HOME" ]; } || DOCS="$HOME/Documents"
piano="$DOCS/StudioSync Instruments/Salamander Grand Piano"
[ -d "$piano" ] || say "Downloading the Salamander Grand piano (about 715 MB) ..."
fetch_tgz "https://codeload.github.com/sfzinstruments/SalamanderGrandPiano/tar.gz/refs/heads/master" "the Salamander Grand piano" "$piano" SalamanderGrandPiano-master &&
ok "Salamander Grand piano in $piano"
drums="$DOCS/StudioSync Instruments/MuldjordKit drums"
[ -d "$drums" ] || say "Downloading the MuldjordKit drums (about 330 MB) ..."
fetch_tgz "https://codeload.github.com/sfzinstruments/DrumGizmo.MuldjordKit/tar.gz/refs/heads/master" "the MuldjordKit drums" "$drums" DrumGizmo.MuldjordKit-master &&
ok "MuldjordKit drums in $drums"
TELL_DECENT=1; TELL_SFIZZ=1
fi
[ -n "$PLUG_SKIPPED" ] && warn "Not on Linux here: $PLUG_SKIPPED"
fi
if [ -n "${BS_PLUGINS_ONLY:-}" ]; then
[ -n "${TELL_DECENT:-}" ] && say "Decent Sampler (free, lots of free instruments) can't be installed for you: its maker asks for an email address first. decentsamples.com/product/decent-sampler-plugin"
ok "Done: restart REAPER so it finds them."
exit 0
fi
REAPER_BIN="$(find_reaper)" || { warn "REAPER isn't installed: get it from reaper.fm and run this again."; exit 1; }
FLATPAK_APP="$HOME/.var/app/fm.reaper.Reaper"
EXE_DIR="$(dirname "$REAPER_BIN")"
REAPER_RUN=("$REAPER_BIN")
if [ "$REAPER_BIN" = flatpak ]; then REAPER_RUN=(flatpak run fm.reaper.Reaper); RES="$FLATPAK_APP/config/REAPER"
elif [ -f "$EXE_DIR/reaper.ini" ]; then RES="$EXE_DIR"
elif [ -f "$CFG/REAPER/reaper.ini" ]; then RES="$CFG/REAPER"
elif [ -f "$HOME/.REAPER/reaper.ini" ]; then RES="$HOME/.REAPER"
else RES="$CFG/REAPER"; fi
ok "REAPER: $REAPER_BIN (settings in $RES)"
PLUG="$RES/UserPlugins"
need=""
[ -f "$PLUG/reaper_reapack-$ARCH.so" ] || need="$need reaper_reapack-$ARCH.so=https://github.com/cfillion/reapack/releases/download/$REAPACK/reaper_reapack-$ARCH.so"
JS_NONE=""
if ! ls "$PLUG"/reaper_js_ReaScriptAPI* >/dev/null 2>&1; then
if [ "$ARCH" = x86_64 ]; then need="$need reaper_js_ReaScriptAPI64.so=https://raw.githubusercontent.com/juliansader/ReaExtensions/2100b96d99b8621f6145a0f02000036c23b3d938/js_ReaScriptAPI/$JSAPI/reaper_js_ReaScriptAPI64.so"
else JS_NONE=1; fi
fi
ls "$PLUG"/reaper_sws* >/dev/null 2>&1 || need="$need reaper_sws-$ARCH.so=https://github.com/reaper-oss/sws/releases/download/$SWS/reaper_sws-$ARCH.so"
if [ -n "$need" ]; then
if pgrep -x reaper >/dev/null; then
say "REAPER has to restart to load its new extensions: quit REAPER now (File > Quit, or Ctrl+Q; save if it asks). It's reopened"
say "afterwards, with your project."
REOPEN=true
waited=0
while pgrep -x reaper >/dev/null; do
sleep 1; waited=$((waited + 1))
[ $((waited % 30)) -eq 0 ] && say "Still waiting for REAPER to close (answer its save question if it asked one) ..."
done
fi
mkdir -p "$PLUG"
for n in $need; do
f="$PLUG/${n%%=*}"
if fetch "${n#*=}" "$f.part" && mv -f "$f.part" "$f"; then ok "${n%%=*} installed"
else rm -f "$f.part"; warn "${n%%=*} didn't download"; fi
done
else ok "ReaPack, js_ReaScriptAPI and SWS are already installed"; fi
[ -n "$ST" ] && [ -x "$ST" ] || { warn "Syncthing wasn't found: install it from syncthing.net and run this again."; exit 1; }
SNAP_ST="$HOME/snap/syncthing/current"
if [ -n "${BS_SYNCTHING_HOME:-}" ]; then STHOME="$BS_SYNCTHING_HOME"
elif [ -n "$ST_RUN_HOME" ]; then STHOME="$ST_RUN_HOME"
elif case "$ST" in /snap/*) true;; *) false;; esac; then
STHOME="$SNAP_ST/.local/state/syncthing"; [ -f "$SNAP_ST/.config/syncthing/config.xml" ] && [ ! -f "$STHOME/config.xml" ] && STHOME="$SNAP_ST/.config/syncthing"
elif [ -f "$CFG/syncthing/config.xml" ] && [ ! -f "$STATE/syncthing/config.xml" ]; then STHOME="$CFG/syncthing"
else STHOME="$STATE/syncthing"; fi
ST_HOME_TOLD=""; [ -z "${BS_SYNCTHING_HOME:-}" ] && { [ "$REAPER_BIN" = flatpak ] || { [ "$STHOME" != "$STATE/syncthing" ] && [ "$STHOME" != "$CFG/syncthing" ]; }; } && ST_HOME_TOLD="$STHOME"
stcli() { "$ST" cli --home "$STHOME" "$@" 2>&1; }
[ -f "$STHOME/config.xml" ] || { "$ST" generate --home "$STHOME" >/dev/null 2>&1 && ok "Syncthing set up for the first time"; }
if [ -n "${BS_SYNCTHING_HOME:-}" ]; then
detach "$ST" serve --no-browser --home "$STHOME"
elif ! pgrep -x syncthing >/dev/null; then
started=""
if systemctl --user show-environment >/dev/null 2>&1; then
if ! systemctl --user cat syncthing.service >/dev/null 2>&1; then
mkdir -p "$CFG/systemd/user"
printf '%s\n' '[Unit]' 'Description=Syncthing (StudioSync'"'"'s shared folder)' 'Documentation=man:syncthing(1)' 'StartLimitIntervalSec=60' 'StartLimitBurst=4' '' \
        '[Service]' "ExecStart=\"$ST\" serve --no-browser --no-restart \"--home=$STHOME\"" 'Restart=on-failure' 'RestartSec=1' 'SuccessExitStatus=3 4' 'RestartForceExitStatus=3 4' '' \
        '[Install]' 'WantedBy=default.target' > "$CFG/systemd/user/syncthing.service"
systemctl --user daemon-reload </dev/null
fi
systemctl --user enable --now syncthing.service >/dev/null 2>&1 </dev/null && { started=1; ok "Syncthing started (and starts by itself whenever you log in)"; }
fi
[ -n "$started" ] || { detach "$ST" serve --no-browser --home "$STHOME"; ok "Syncthing started (StudioSync's Live sync starts it from now on)"; }
fi
up=""; for i in $(seq 1 60); do stcli show system >/dev/null && { up=1; break; }; sleep 1; done
[ -n "$up" ] || { warn "Syncthing didn't answer; finish its setup by hand (see installer/SKILL.md)"; exit 1; }
MY_ID="$("$ST" device-id --home "$STHOME" 2>/dev/null | tail -1 | tr -d '[:space:]')"
is_id() { [[ "$1" =~ ^[A-Z0-9]{7}(-[A-Z0-9]{7}){7}$ ]]; }
is_id "$MY_ID" || MY_ID="$("$ST" --device-id --home "$STHOME" 2>/dev/null | tail -1 | tr -d '[:space:]')"
is_id "$MY_ID" || MY_ID="$(stcli show system 2>/dev/null | sed -n 's/.*"myID": *"\([A-Z0-9-]*\)".*/\1/p' | head -1)"
is_id "$MY_ID" || warn "couldn't read this computer's Syncthing ID (it's in Syncthing's web page: Actions > Show ID)"
if [ -z "${BS_ROOT:-}" ] && [ -n "${FOLDER_ID:-}" ] && HAD="$(stcli config folders "$FOLDER_ID" path get)" && [ -d "$HAD" ] && [ "$HAD" != "$ROOT" ]; then
ROOT="${HAD%/}"; say "$BAND_NAME's shared folder is already here: $ROOT"
fi
mkdir -p "$ROOT"
if yes "$HOSTING" && [ ! -f "$ROOT/_band/band.json" ]; then
mkdir -p "$ROOT/_band"
printf '{ "name": "%s", "id": "%s", "drive": "%s", "owner": "%s" }\n' "$BAND_NAME" "$FOLDER_ID" "$DRIVE_NAME" "$USERNAME_BS" > "$ROOT/_band/band.json"
fi
if [ -n "$JOINING" ] && ! grep -q -e '^// StudioSync end$' -e '^// BandSync end$' "$ROOT/.stignore" 2>/dev/null; then
printf '%s\n' '// StudioSync: what this computer downloads (written by StudioSync, up to the line below)' '!/_*' '!/plugins' '!/drummaps' '!/*/session.json' '!/*/folder.json' '!/*/live.json' '!/*/invites' '!/*/inbox' '!/*/rooms/*/room.json' '!/*/rooms/*/summary' '!/*/rooms/*/status' '(?d)/*/*' '// StudioSync end' >> "$ROOT/.stignore" && ok "this computer gets each song in full once it's opened (the rest: their listing)"
fi
LABEL="StudioSync $BAND_NAME"
if [ -n "$LATER" ]; then :
elif stcli config folders list | grep -qx "$FOLDER_ID"; then ok "$BAND_NAME's shared folder is already set up"
else
stcli config folders list | grep -q . || stcli config defaults folder path set "$(dirname "$ROOT")" >/dev/null
stcli config folders add --id "$FOLDER_ID" --label "$LABEL" --path "$ROOT" >/dev/null && ok "$BAND_NAME's shared folder -> $ROOT"
fi
if [ -z "$LATER" ]; then
stcli config folders "$FOLDER_ID" order set smallestFirst >/dev/null
stcli config folders "$FOLDER_ID" fswatcher-delays set 1 >/dev/null
fi
stcli config devices "$MY_ID" name set "$USERNAME_BS" >/dev/null
if [ -n "$JOINING" ]; then
stcli config devices list | grep -qx "$HOST_ID" || stcli config devices add --device-id "$HOST_ID" --name "Collaborator" --introducer >/dev/null
stcli config folders "$FOLDER_ID" devices list | grep -qx "$HOST_ID" || stcli config folders "$FOLDER_ID" devices add --device-id "$HOST_ID" >/dev/null
CONNECTED=""
stcli show connections 2>/dev/null | tr -d '\n ' | grep -q "\"$HOST_ID\":{[^}]*\"connected\":true" && CONNECTED=1
if [ -n "$CONNECTED" ]; then ok "paired with your collaborator, and connected"
else ok "paired with your collaborator (they still have to let you in: see the end)"; fi
fi
[ -n "${BS_NO_REAPER:-}" ] && { ok "stopping before REAPER, as asked. This computer's Syncthing ID: $MY_ID"; exit 0; }
[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || { warn "There's no desktop here (over SSH?): REAPER can't open. Run this again in a terminal on the computer's own desktop."; exit 1; }
if [ "$TAG" = main ]; then
V="$(curl -fsSL "https://github.com/$REPO/raw/main/index.xml" 2>/dev/null | awk '/<reapack name="StudioSync.lua"/{f=1} f&&/<\/reapack>/{f=0} f' |
grep -o 'version name="[0-9.]*"' | grep -o '[0-9][0-9.]*' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)"
[ -n "$V" ] || V="$(echo "github.com/FmsJay/studiosync/raw/v0.74.1/installer/install_linux.sh" | sed 's#.*/raw/v##; s#/.*##')"
TAG="v$V"
fi
ZREF="heads/$TAG"; case "$TAG" in v[0-9]*) ZREF="tags/$TAG";; esac
SRC="$WORK/src"; [ "$REAPER_BIN" = flatpak ] && { SRC="$FLATPAK_APP/cache/studiosync_setup"; rm -rf "$SRC"; trap 'rm -rf "$WORK" "$SRC"' EXIT; }
mkdir -p "$SRC"
curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/$ZREF" | tar -xz -C "$SRC"
HELPER="$(find "$SRC" -path '*/installer/studiosync_setup.lua' | head -1)"
[ -n "$HELPER" ] || { warn "StudioSync's setup files didn't download: check the internet connection, then run this again."; exit 1; }
HDIR="$(dirname "$HELPER")"
install_hop() {
local from="$1" n=0 k dest
[ -e "$from/StudioSync Hop.clap" ] || { warn "The StudioSync Hop plug-in isn't in this StudioSync download (plugin/dist): playing a collaborator's plug-ins needs it."; return 0; }
for k in "clap:$2" "vst3:$3"; do
dest="${k#*:}/StudioSync Hop.${k%%:*}"
[ -e "$from/StudioSync Hop.${k%%:*}" ] || continue
diff -rq "$from/StudioSync Hop.${k%%:*}" "$dest" >/dev/null 2>&1 && continue
mkdir -p "${k#*:}" && rm -rf "$dest" && cp -R "$from/StudioSync Hop.${k%%:*}" "$dest" || { warn "StudioSync Hop couldn't be put in ${k#*:}: run this again."; return 0; }
n=$((n + 1))
done
for k in LICENSE THIRD-PARTY-NOTICES.md; do
[ -f "$from/../../../$k" ] && cp -f "$from/../../../$k" "$2/StudioSync Hop $k"
done
[ $n -gt 0 ] && ok "StudioSync Hop plug-in installed (restart REAPER, or rescan plug-ins, so it finds it)" || ok "StudioSync Hop plug-in is already installed"
}
case "$ARCH" in x86_64|aarch64) install_hop "$(dirname "$HDIR")/plugin/dist/linux-$ARCH" "$HOME/.clap" "$HOME/.vst3";;
*) warn "There's no StudioSync Hop plug-in for $ARCH: everything else works; playing a collaborator's plug-ins doesn't.";; esac
handoff() {
local p sid
p="$(pgrep -x reaper | head -1)"
if [ -z "$p" ] || [ ! -r "/proc/$p/environ" ]; then detach "${REAPER_RUN[@]}" -nonewinst "$1"; return; fi
sid="$(tr '\0' '\n' < "/proc/$p/environ" | sed -n 's/^XDG_SESSION_ID=//p' | head -1)"
if [ -n "$sid" ]; then detach env XDG_SESSION_ID="$sid" "${REAPER_RUN[@]}" -nonewinst "$1"
else detach env -u XDG_SESSION_ID "${REAPER_RUN[@]}" -nonewinst "$1"; fi
}
request() {
local panel=false; [ "$1" = verify ] && panel=true
local jsfx=false; yes "$PLUGINS" && jsfx=true
local persona=false; yes "$REAPERSONA" && persona=true
local js='s/\\/\\\\/g; s/"/\\"/g'
local bid="" bname="" inv="" tsi=""; [ -n "$JOINING" ] && { tsi="$(printf '%s' "${BS_TS_INVITE:-}" | grep -xE "$TS_LINK_RE" | head -1)"; bid="$FOLDER_ID"; bname="$BAND_NAME"; inv="$(printf '%s' "$HOST_ID" | LC_ALL=C tr -cd 'A-Z0-9-')"; }
printf '{"sync_root":"%s","user":"%s","mode":"%s","repo_url":"https://github.com/%s/raw/main/index.xml","open_panel":%s,"jsfx":%s,"reapersona":%s,"persona":"%s","syncthing_path":"%s","syncthing_home":"%s","band_id":"%s","band_name":"%s","host_id":"%s","ts_invite":"%s"}' \
    "$(printf '%s' "$ROOT" | sed -e "$js")" "$USERNAME_BS" "$1" "$REPO" "$panel" "$jsfx" "$persona" "$PERSONA" "$(printf '%s' "$ST" | sed -e "$js")" "$(printf '%s' "$ST_HOME_TOLD" | sed -e "$js")" "$bid" "$bname" "$inv" "$tsi" > "$HDIR/studiosync_setup.json"
local result="$HDIR/studiosync_setup_result.json" started="$HDIR/studiosync_setup_started" was_up="" asked=1 i=0 at=""
rm -f "$result" "$started"
if [ -n "${REOPEN:-}" ] && ! pgrep -x reaper >/dev/null; then
detach "${REAPER_RUN[@]}"
for i in $(seq 1 60); do pgrep -x reaper >/dev/null && break; sleep 1; done
sleep 8; i=0
fi
pgrep -x reaper >/dev/null && was_up=1
handoff "$HELPER"
GONE=""
while [ ! -f "$result" ]; do
i=$((i + 1))
[ -z "$at" ] && [ -f "$started" ] && at=$i
if [ -n "$at" ]; then [ $((i - at)) -gt 420 ] && break; elif [ "$i" -gt 2700 ]; then break; fi
if [ -n "$was_up" ] && [ $asked -lt 4 ] && [ "$i" -eq $((20 * asked)) ] && [ ! -f "$started" ]; then
say "REAPER hasn't picked up the setup step yet: handing it over again."
handoff "$HELPER"
asked=$((asked + 1))
fi
if [ "$i" -gt 15 ] && ! pgrep -x reaper >/dev/null; then GONE=1; break; fi
[ "$i" -eq 90 ] && say "Still waiting for StudioSync to arrive through ReaPack. Look in REAPER for its first-start windows and answer them: the audio device question, then OK on ReaPack's Manage repositories, Notice and Transaction report (another window may be covering them)."
[ -z "$at" ] && [ "$i" -gt 90 ] && [ $((i % 120)) -eq 0 ] && say "Still waiting ($((i / 60)) minutes). A first start scans every plug-in on this computer before anything else runs: 10 minutes or more with a big collection (REAPER's window names each one). Nothing is stuck while REAPER is open."
sleep 1
done
[ -f "$result" ]
}
say "Setting up StudioSync inside REAPER. REAPER opens now; the first time, it scans your plug-ins (a while) and asks a few things:"
say "  the audio device: ALSA, or JACK if you use it (PipeWire's works); set it in Options > Preferences > Audio > Device before you play."
say "  ReaPack's 'Manage repositories' and 'Transaction report': OK. A new REAPER shows its evaluation reminder first: wait for it, then Still evaluating."
if request "${BS_SCRIPTS:-reapack}"; then
if grep -q '"ok": *false' "$HDIR/studiosync_setup_result.json"; then warn "REAPER setup step had problems:"; cat "$HDIR/studiosync_setup_result.json"
else ok "REAPER: name, shared folder and StudioSync repository set"; fi
elif [ -n "$GONE" ]; then warn "REAPER closed unexpectedly during setup. Open REAPER (and your project: File > Recent projects), then run this again."; exit 1
else
PENDING=1; trap - EXIT
if [ -f "$HDIR/studiosync_setup_started" ]; then warn "StudioSync's setup step is still running inside REAPER (ReaPack is taking its time): it finishes by itself, and StudioSync's window opens when it's done."
else warn "REAPER hasn't got to StudioSync's setup step yet: it's still on its first-start windows (the audio device, ReaPack's Manage repositories, Notice and Transaction report), which other windows may be hiding. Answer them: setup then carries on by itself, and StudioSync's window opens when it's done."; fi
warn "Run this again only if StudioSync's window never appears."
fi
if [ -z "${PENDING:-}" ]; then
count="$(grep -o '"registered_actions": *[0-9]*' "$HDIR/studiosync_setup_result.json" | grep -o '[0-9]*$')"
bver="$(grep -o '"version": *"[^"]*"' "$HDIR/studiosync_setup_result.json" | sed 's/.*"\([^"]*\)"$/\1/')"
[ "${count:-0}" -ge 5 ] && ok "StudioSync ${bver:-} installed: $count actions (StudioSync's window opens in REAPER)" || warn "StudioSync's scripts haven't arrived yet: in REAPER, Extensions > ReaPack > Synchronize packages"
fi
echo
say "Done. What's left (these need you):"
pnote="$(grep -o '"persona_note": *"[^"]*"' "$HDIR/studiosync_setup_result.json" 2>/dev/null | sed -e 's/^"persona_note": *"//' -e 's/"$//')"
[ -n "$pnote" ] && echo "  - $pnote"
[ -n "${PLUG_SKIPPED:-}" ] && echo "  - The plug-in pack, without what has no Linux version: $PLUG_SKIPPED. A project that uses one shows it as offline here."
[ -n "${TELL_SFIZZ:-}" ] && echo "  - The piano and drums are SFZ instruments: play them with sfizz (free, Linux packages for most distributions: sfz.tools/sfizz/downloads). sforzando has no Linux version."
[ -n "${TELL_DECENT:-}" ] && echo "  - Decent Sampler (free sampler with lots of free instruments, Linux included) can't be installed for you: its maker asks for an email address first. Get it at decentsamples.com/product/decent-sampler-plugin."
[ "$REAPER_BIN" = flatpak ] && echo "  - This REAPER is the Flatpak one: StudioSync runs inside its sandbox, which can't see programs running outside it. If StudioSync's Health page says Syncthing isn't running when it is, use REAPER from reaper.fm instead (move the Flatpak one aside and run this again: it installs that one in ~/opt/REAPER)."
[ -n "$JS_NONE" ] && echo "  - js_ReaScriptAPI has no $ARCH build: StudioSync works without it, minus drawing on the tracks."
if yes "$HOSTING"; then
echo "  - To bring in a collaborator: StudioSync's Studio page > Invite collaborators, and send them what it copies (their installer is"
echo "    then already paired with you). When they've run it, a note in StudioSync's window says 'Let them in': press it."
echo "    (Your Syncthing device ID, if they ask for it:  $MY_ID)"
fi
if yes "$LIVE" && [ -z "$TS" ]; then
echo "  - Tailscale (optional: Hop, listening links and a few other extras need it) isn't installed. When you want it: press Get Tailscale"
echo "    on StudioSync's Studio page (your computer asks for your password)."
elif yes "$LIVE" && [ -z "$TS_TAGGED" ] && ts_running; then
echo "  - Tailscale: at login.tailscale.com/admin/machines > this computer > ... > Disable key expiry (otherwise it signs out"
echo "    every few months, maybe right before a session)."
elif yes "$LIVE" && [ -z "$TS_TAGGED" ]; then
echo "  - Tailscale (skipped above): run  tailscale up  in a terminal and sign in, then at login.tailscale.com/admin/machines >"
echo "    this computer > ... > Disable key expiry (otherwise it signs out every few months, maybe right before a session)."
fi
if yes "$LIVE" && yes "$HOSTING"; then
echo "  - Tailscale, once for the whole studio (if not done yet): in REAPER, StudioSync's window > Settings > Advanced: add a"
echo "    Tailscale access token, then press Set up the tags (it adds the policy line for you)."
echo "    Then each collaborator's installer signs their machine in as a studio machine that never has to sign in again."
fi
if yes "$SOLO" && [ -z "$LATER" ]; then
echo "  - Google Drive (the studio's backup copy, optional) has no Linux app, so it's skipped here; rclone (rclone.org/drive) can stand in."
yes "$HOSTING" && echo "    At drive.google.com you can still make '$DRIVE_NAME' in My Drive and share it with each collaborator (Editor)."
fi
if yes "$HOSTING"; then
echo "  - In REAPER, open your song's project: StudioSync's Studio page offers to share it with your studio."
elif [ -n "$LATER" ]; then
echo "  - When you want a studio: StudioSync's Studio page (in REAPER) has Start a studio, and Join a studio for an invitation someone sends you."
[ -n "${TS_LATER:-}" ] && echo "  - Tailscale (optional: Hop, listening links and a few other extras need it): press Get Tailscale on StudioSync's Studio page. It opens your invitation to the studio's network and the sign-in."
elif [ -f "$ROOT/_band/band.json" ]; then
echo "  - You're already in $BAND_NAME: nothing more to do here. Open a project on StudioSync's Studio page."
else
echo "  - Tell whoever invited you that you're set up: they press 'Let $USERNAME_BS in' in their StudioSync window (or add your Syncthing ID"
echo "    by hand: $MY_ID). Then the studio's projects arrive by themselves: open one on StudioSync's Studio page."
[ -n "${TS_LATER:-}" ] && echo "  - Tailscale (optional: Hop, listening links and a few other extras need it): press Get Tailscale on StudioSync's Studio page. It opens your invitation to the studio's network and the sign-in."
fi
