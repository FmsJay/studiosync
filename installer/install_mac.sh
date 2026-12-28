#!/bin/bash
set -u
[ "$(uname -s)" = Darwin ] || { echo "This is the Mac setup. On Linux, use the invitation's Linux line; on Windows, its Windows line."; exit 1; }
MACOS="$(sw_vers -productVersion 2>/dev/null)"
if [ -n "$MACOS" ] && [ "${MACOS%%.*}" -lt 12 ] 2>/dev/null; then
echo "This Mac runs macOS $MACOS. StudioSync needs macOS 12 (Monterey) or newer: the Syncthing, Tailscale and Google Drive it sets up no longer"
echo "support older versions. Update macOS if this Mac can (Apple menu > About This Mac > Software Update), or set StudioSync up on another computer."
exit 1
fi
REPO="FmsJay/studiosync"
TAG="${BS_TAG:-main}"
REAPACK="v1.2.6"
ARCH="x86_64"; [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] && ARCH="arm64"
RES="$HOME/Library/Application Support/REAPER"
WORK="$(mktemp -d /tmp/studiosync_setup.XXXXXX)"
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
{ while IFS= read -r -t 1 _ </dev/tty; do :; done; } 2>/dev/null
say "StudioSync setup"
echo "This installs what StudioSync needs and sets it up. It asks a few questions first (unless they were given up"
echo "front); macOS asks for your password to install some apps, and to allow a few things (all explained as they"
echo "come). Nothing already installed is changed."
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
say "Starting a studio of your own right now? Type s. Neither yet? Just press Return: start one or join one later, on StudioSync's Studio page."
HOSTING=n
while :; do
text=""; read -e -r -p "Invitation: " text </dev/tty
while IFS= read -r -t 1 l </dev/tty; do text="$text"$'\n'"$l"; done
trimmed="$(printf '%s' "$text" | tr -d '[:space:]')"
[ -z "$trimmed" ] && { LATER=1; break; }
case "$trimmed" in s|S|start|Start) HOSTING=y; break;; esac
if read_invite "$text"; then
BS_HOST_ID="$INV_ID"; BS_BAND_ID="$INV_BAND"; BS_BAND_NAME="$INV_NAME"; [ -n "$INV_KEY" ] && [ -z "${BS_TS_KEY:-}" ] && BS_TS_KEY="$INV_KEY"
[ -n "$INV_TS" ] && [ -z "${BS_TS_INVITE:-}" ] && BS_TS_INVITE="$INV_TS"
ok "Joining ${INV_NAME:-their studio}"; break
fi
warn "That isn't an invitation. Paste it again (the line starting studiosync-join is enough), type s to start a studio, or press Return for later."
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
typed="$(ask "Your name, as the studio will see it (you can change it later)" "$(plain "$(id -F 2>/dev/null | cut -d' ' -f1)")")"
USERNAME_BS="$(plain "$typed")"
[ -n "$USERNAME_BS" ] && [ "$USERNAME_BS" != "$typed" ] && say "Using the name '$USERNAME_BS' (plain letters only)."
[ -z "$USERNAME_BS" ] && [ -n "$typed" ] && warn "Names here are in Latin letters (A to Z), digits, spaces, - and _: type yours that way."
done
FOLDER_ID="$(printf '%s' "${BS_BAND_ID:-}" | LC_ALL=C tr 'A-Z' 'a-z' | LC_ALL=C tr -cd 'a-z0-9-')"
if [ -n "$JOINING" ] && [ -z "$FOLDER_ID" ]; then
FOLDER_ID="$(ask "The studio's ID, if whoever set it up gave you one (press Return if not)" bandsync | LC_ALL=C tr -cd 'a-z0-9-')"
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
ROOT="$(printf '%s' "$ROOT" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/\\\(.\)/\1/g')"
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
say "The free plug-in pack (about 425 MB): synths, guitar and bass amps, a tuner, EQ, compressor, reverb, delay, tape,"
say "drum kits and keys (Surge XT, Dexed, OB-Xf, Airwindows, Dragonfly, Chow, BYOD, ZL and more), so everyone hears the same sounds."
fi
PLUGINS="${BS_PLUGINS:-$(ask "Install it? (recommended) (y/n)" y)}"
EXTRAS="${BS_EXTRAS:-n}"
if yes "$PLUGINS" && [ -z "${BS_EXTRAS:-}" ]; then
say "The bigger extras (about 1.4 GB): a grand piano, a real drum kit, amp capture players, vocal tuning, a 303 bass, mallets, and the Odin 2 and Monique synths."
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
n="$(ask "Its number, or Return for none")"
[ -z "$n" ] && break
case "$n" in *[!0-9]*) ;; *) [ "$n" -ge 1 ] && [ "$n" -le 14 ] && { PERSONA="$(echo $PERSONA_IDS | cut -d' ' -f"$n")"; break; };; esac
warn "A number from the list, or Return."
done;;
*) PERSONA="$(printf '%s' "$BS_REAPERSONA" | tr '[:upper:]' '[:lower:]' | LC_ALL=C tr -cd 'a-z0-9_')";;
esac
REAPERSONA=n; { [ -n "$PERSONA" ] || yes "${BS_REAPERSONA:-n}"; } && REAPERSONA=y
echo
fi
say "Downloads show no progress here: a pause of a few minutes on a big one is normal."
PINS="
b370cfa0806fc803fd4ec34495eb86c5751ab7788368f6ac6d15cdbd05dd9194 https://github.com/AidaDSP/AIDA-X/releases/download/1.1.1/AIDA-X-1.1.1-macos-universal-10.15.dmg
997a0508b00a583d8563eb0e330c7e318fe43e7f4f3b06ba3d389221aeb7254a https://github.com/Chowdhury-DSP/BYOD/releases/download/v1.3.0/BYOD-Mac-1.3.0.dmg
11705e4cfb023525e8b6830fb29feb046eac05688428a12a8fdad48dc9a9fdcf https://github.com/Chowdhury-DSP/ChowMatrix/releases/download/v1.3.0/ChowMatrix-Mac-1.3.0.dmg
628552f795f1c6e4c53c861da8828f5812db219f1ddc1360e6837eda70926425 https://github.com/NicoFerni/snaptune/releases/download/v2.6.1/SnapTune-2.6.1-macOS.zip
7a38ed5a54aea2300ee430decbd261d5c6539573ff6e7d56071bc49ce3d6df0d https://github.com/ZL-Audio/ZLCompressor/releases/download/0.6.1/ZL.Compressor-0.6.1-macOS-arm64.dmg
f3398bf867c30713c20a3e295a1b204b7dee725c4bd33f9705b0a52ddc6b4e8e https://github.com/ZL-Audio/ZLCompressor/releases/download/0.6.1/ZL.Compressor-0.6.1-macOS-x86-64.dmg
12122f35b25d3707aac19e83ee9d57a47e7257962c92e40650392bb2e1b95fff https://github.com/ZL-Audio/ZLEqualizer/releases/download/1.4.2/ZL.Equalizer.2-1.4.2-macOS-arm64.dmg
734eecee702bdb3d59651618393805fa9d3bbc97fe0df046b4a77090aacad25f https://github.com/ZL-Audio/ZLEqualizer/releases/download/1.4.2/ZL.Equalizer.2-1.4.2-macOS-x86-64.dmg
be28c12705cf01ca19a5785356237d6fcf140dd64cb691dc194bd5f83ff42f89 https://github.com/asb2m10/dexed/releases/download/v1.1.1/Dexed-1.1.1-macOS.dmg
c7670f3b2e405b9037d49b1941a4d8c3762fff326cecc0c58ac4faeca171f07b https://github.com/cfillion/reapack/releases/download/v1.2.6/reaper_reapack-arm64.dylib
48b261974e36671384ca902a3b3d5a614178f40b1beb7c138c741410ea5d7d9e https://github.com/cfillion/reapack/releases/download/v1.2.6/reaper_reapack-x86_64.dylib
9b37e2b6cb6c0a839ee9c65e1a958834ca647b3edfc4bd144115c483b4d64f82 https://github.com/jatinchowdhury18/AnalogTapeModel/releases/download/v2.11.4/ChowTapeModel-Mac-2.11.4.dmg
e0b854b92a4e51ce5851320fb1a9f91ab1a4309f997de070e175b3e5cab4adaf https://github.com/michaelwillis/dragonfly-reverb/releases/download/3.2.10/dragonfly-reverb-3.2.10-macos-universal.dmg
04c9430614515ed608c3c4da017acf9186844396248764918ebedcaf9f107e6d https://github.com/midilab/jc303/releases/download/v0.14.1/jc303-0.14.1-macos_universal-plugins.zip
b535ec02ca12cbbffc094c1dade69149d3ac711b3da77a5a874b77699370b6f5 https://github.com/TheWaveWarden/odin2/releases/download/v2.4.2/Odin2.4.2MacInstaller.pkg
8e6ba86f4aac958871884d9285f4f063844900a04b25251bf95044334b103dba https://github.com/reaper-oss/sws/releases/download/v2.14.0.7/reaper_sws-arm64.dylib
7347a74485c537e74c0ddc53437845bf46a599317475fad21c82cd8a0269d89b https://github.com/reaper-oss/sws/releases/download/v2.14.0.7/reaper_sws-x86_64.dylib
e9cea7a409fd167e05314d423a298ecb3b2c915eba2f8a514ee0c48a70f39173 https://github.com/sdatkinson/NeuralAmpModelerPlugin/releases/download/v0.7.13/NeuralAmpModeler-v0.7.13-mac.dmg
adeca7f1b888a70577d332199e604e51e21aa157b306cadfec1b0971f9bf244a https://github.com/surge-synthesizer/OB-Xf/releases/download/v1.1.1/ob-xf-macOS-v1.1.1.dmg
7a3097c486c002d6533b55bae6ffd3024e9ccbc266e79ef008d2763719925843 https://github.com/surge-synthesizer/monique-monosynth/releases/download/Nightly/moniquemonosynth-macOS-2024-08-07-df7d339.dmg
b56e8d51a8dc2382ae668c9ff4e96bae38dbd452af4e584d5a5ef50ab2d09b07 https://github.com/surge-synthesizer/releases-xt/releases/download/1.3.4/surge-xt-macOS-1.3.4.dmg
a67d6e753a40476c6aa8a3a2c95102082ff11e393a889a303c885d19b17d80fc https://github.com/syncthing/syncthing-macos/releases/download/v2.2.0-1/Syncthing-2.2.0-1.dmg
e4c10effa1fa4ea0eec26c1a0931c2ceca9100c6fffbdc93713e8502d2b7c15a https://github.com/tiagolr/ripplerx/releases/download/v1.5.20/ripplerx-macos-v1.5.20.zip
88b60035570f680e29ccc2465711dd1ea9886d80c6c1bcca5f8bf09b2cd49b9c https://github.com/xunil-cloud/CloudReverb/releases/download/v0.5/CloudReverb-v0.5-macOS.zip
645da47e8c766bc49e249467dc70c143cb618583aa0f408dfc42f5274049383e https://raw.githubusercontent.com/juliansader/ReaExtensions/2100b96d99b8621f6145a0f02000036c23b3d938/js_ReaScriptAPI/v1.310/reaper_js_ReaScriptAPI64.dylib
484765a944ee7fe39b71db1a16b3ec8e6311c1d8f93d141720942762b4679d70 https://raw.githubusercontent.com/juliansader/ReaExtensions/2100b96d99b8621f6145a0f02000036c23b3d938/js_ReaScriptAPI/v1.310/reaper_js_ReaScriptAPI64ARM.dylib
"
pin_of() { printf '%s\n' "$PINS" | awk -v u="$1" '$2 == u { print $1 }'; }
genuine() {
local s
case "$2" in
"") return 1;;
??????????)
case "$1" in
*.pkg) s="$(pkgutil --check-signature "$1")" && printf '%s\n' "$s" | grep -Eq 'issued by Apple for distribution|certificate trusted by' &&
printf '%s\n' "$s" | grep -q "1[.] Developer ID Installer: .*($2)";;
*) codesign --verify --strict -R "=anchor apple generic and certificate leaf[subject.OU] = \"$2\"" "$1" 2>/dev/null;;
esac;;
*) [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" = "$2" ];;
esac
}
fetch() {
curl -fsSL "$1" -o "$2" && genuine "$2" "${3:-$(pin_of "$1")}" && return 0
rm -f "$2"; return 1
}
gh_asset() {
printf '%s\n' "$PINS" | grep -F "https://github.com/$1/" | grep -E -e "$2" | sed 's/^[^ ]* //' | head -1
}
from_dmg() {
local dmg="$WORK/$2.dmg" mnt="$WORK/mnt_$2"
fetch "$1" "$dmg" "${4:-}" || { warn "$2 didn't download, or it isn't the file its maker published: install it by hand"; return 1; }
mkdir -p "$mnt"
PAGER=cat hdiutil attach -noverify -nobrowse -mountpoint "$mnt" "$dmg" </dev/tty | grep -v '^/dev/' || true
[ -d "$mnt" ] && [ -n "$(ls -A "$mnt" 2>/dev/null)" ] || { warn "$2: couldn't open the disk image"; return 1; }
local pkg app
pkg="$(find "$mnt" -maxdepth 1 -name '*.pkg' | head -1)"
app="$(find "$mnt" -maxdepth 1 -name "${3:-*}.app" | head -1)"
local rc=1
if [ -n "$pkg" ]; then password_note; sudo installer -pkg "$pkg" -target / >/dev/null; rc=$?
elif [ -n "$app" ]; then ditto "$app" "/Applications/$(basename "$app")"; rc=$?
fi
hdiutil detach "$mnt" -quiet
[ $rc -eq 0 ] && ok "$2 installed" || warn "$2 didn't install: install it by hand"
}
GH_CACHE="$HOME/Library/Caches/StudioSync/github"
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
have() { [ -d "/Applications/$1.app" ]; }
gh_asset_tag() {
gh_release "$1" "tags/$2" | grep -E -e "$3" | head -1
}
plugin_found() { find /Library/Audio/Plug-Ins "$HOME/Library/Audio/Plug-Ins" -maxdepth 2 -name "$1" 2>/dev/null | grep -q .; }
have_plugin() { plugin_found "$2" && ok "$1 is already installed"; }
plugin_dmg() {
[ -n "$1" ] || { warn "$2: no download found, skipped"; return 1; }
if plugin_found "$3"; then ok "$2 is already installed"; return 0; fi
local dmg="$WORK/$2.dmg" mnt="$WORK/mnt_plugin"
say "Installing $2 ..."
fetch "$1" "$dmg" "${4:-}" || { warn "$2 didn't download, or it isn't the file its maker published: install it by hand"; return 1; }
mkdir -p "$mnt"
PAGER=cat hdiutil attach -noverify -nobrowse -mountpoint "$mnt" "$dmg" </dev/tty | grep -v '^/dev/' || true
[ -d "$mnt" ] && [ -n "$(ls -A "$mnt" 2>/dev/null)" ] || { warn "$2: couldn't open the disk image"; return 1; }
local pkg; pkg="$(find "$mnt" -maxdepth 2 -name '*.pkg' | head -1)"
if [ -n "$pkg" ]; then password_note; sudo installer -pkg "$pkg" -target / >/dev/null
else
local d="$HOME/Library/Audio/Plug-Ins"
mkdir -p "$d/VST3" "$d/Components" "$d/CLAP"
find "$mnt" -maxdepth 3 -name '*.vst3' -prune | while read -r b; do ditto "$b" "$d/VST3/$(basename "$b")"; done
find "$mnt" -maxdepth 3 -name '*.component' -prune | while read -r b; do ditto "$b" "$d/Components/$(basename "$b")"; done
find "$mnt" -maxdepth 3 -name '*.clap' -prune | while read -r b; do ditto "$b" "$d/CLAP/$(basename "$b")"; done
fi
hdiutil detach "$mnt" -quiet
plugin_found "$3" && ok "$2 installed" || warn "$2 didn't install: install it by hand"
}
plugin_zip() {
[ -n "$1" ] || { warn "$2: no download found, skipped"; return 1; }
if plugin_found "$3"; then ok "$2 is already installed"; return 0; fi
local z="$WORK/$2.zip" x="$WORK/plugin_zip" d="$HOME/Library/Audio/Plug-Ins"
say "Installing $2 ..."
fetch "$1" "$z" || { warn "$2 didn't download, or it isn't the file its maker published: install it by hand"; return 1; }
rm -rf "$x"; mkdir -p "$x"; ditto -x -k "$z" "$x" || { warn "$2: couldn't unpack it"; rm -rf "$z" "$x"; return 1; }
mkdir -p "$d/VST3" "$d/Components" "$d/CLAP"
find "$x" -name '*.vst3' -prune | while read -r b; do ditto "$b" "$d/VST3/$(basename "$b")"; done
find "$x" -name '*.component' -prune | while read -r b; do ditto "$b" "$d/Components/$(basename "$b")"; done
find "$x" -name '*.clap' -prune | while read -r b; do ditto "$b" "$d/CLAP/$(basename "$b")"; done
rm -rf "$z" "$x"
plugin_found "$3" && ok "$2 installed" || warn "$2 didn't install: install it by hand"
}
told_pw=""
password_note() {
[ -n "$told_pw" ] && return
told_pw=1
say "Installing apps needs your Mac password (the one you log in with). Type it at 'Password:' below: nothing shows"
say "while you type, that's normal. It's asked once and used only to install."
}
find_reaper_app() {
local p c
p="$(pgrep -x REAPER | head -1)"
[ -n "$p" ] && c="$(ps -o comm= -p "$p" 2>/dev/null | sed -n 's#^\(.*\.app\)/Contents/MacOS/.*#\1#p')" && [ -d "$c" ] && { echo "$c"; return 0; }
for c in "${BS_REAPER:-/-}" "${BS_REAPER:-/-}/REAPER.app" /Applications/REAPER.app /Applications/REAPER64.app "$HOME/Applications/REAPER.app"; do
case "$c" in *.app) [ -d "$c/Contents/MacOS" ] && { echo "$c"; return 0; };; esac
done
c="$(mdfind 'kMDItemCFBundleIdentifier == "com.cockos.reaper"' 2>/dev/null | head -1)"; [ -n "$c" ] && [ -d "$c" ] && { echo "$c"; return 0; }
return 1
}
if [ -z "${BS_PLUGINS_ONLY:-}" ]; then
if ! find_reaper_app >/dev/null && [ -z "${BS_REAPER:-}" ]; then
BS_REAPER="$(ask "REAPER wasn't found. If it's somewhere else (a portable copy), drag its folder or REAPER.app here; or press Return to install it")"
BS_REAPER="$(printf '%s' "$BS_REAPER" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/\\\(.\)/\1/g')"; BS_REAPER="${BS_REAPER/#\~/$HOME}"; BS_REAPER="${BS_REAPER%/}"
[ -n "$BS_REAPER" ] && ! find_reaper_app >/dev/null && warn "No REAPER in $BS_REAPER: installing one."
fi
if REAPER_APP="$(find_reaper_app)"; then ok "REAPER is already installed ($REAPER_APP)"
else
say "Installing REAPER (a 60-day evaluation; see reaper.fm for the license) ..."
dmg="$(curl -fsSL https://www.reaper.fm/download.php | grep -o 'files/[0-9.x]*/reaper[0-9]*_universal\.dmg' | head -1)"
from_dmg "https://www.reaper.fm/$dmg" REAPER REAPER Y3T58622SG
fi
ST=""; ST_RUN_HOME=""
p="$(pgrep -x syncthing | head -1)"
if [ -n "$p" ]; then
ST="$(ps -o comm= -p "$p" 2>/dev/null)"; [ -x "$ST" ] || ST=""
ST_RUN_HOME="$(ps -o args= -p "$p" 2>/dev/null | sed -E -n 's/.*--?(home|config)[= ]+(.*)$/\2/p' | sed -E 's/ --?[a-z].*$//; s/^"(.*)"$/\1/')"
[ -f "$ST_RUN_HOME/config.xml" ] || ST_RUN_HOME=""
fi
if [ -z "$ST" ]; then
for c in /Applications/Syncthing.app/Contents/Resources/syncthing/syncthing "$(command -v syncthing 2>/dev/null)" /opt/homebrew/bin/syncthing /usr/local/bin/syncthing; do
[ -n "$c" ] && [ -x "$c" ] && { ST="$c"; break; }
done
fi
if [ -n "$ST" ]; then ok "Syncthing is already installed"
elif command -v brew >/dev/null && say "Installing Syncthing (Homebrew) ..." && brew install --cask syncthing-app </dev/null >/dev/null 2>&1 && have Syncthing; then ok "Syncthing installed"
else say "Installing Syncthing ..."; from_dmg "$(gh_asset syncthing/syncthing-macos '\.dmg$')" Syncthing Syncthing; fi
if yes "$LIVE"; then
if have Tailscale; then ok "Tailscale is already installed"
else
say "Installing Tailscale (asks for your password) ..."
password_note
fetch https://pkgs.tailscale.com/stable/Tailscale-latest-macos.pkg "$WORK/Tailscale.pkg" W5364U7YZB && sudo installer -pkg "$WORK/Tailscale.pkg" -target / >/dev/null && ok "Tailscale installed" || warn "Tailscale didn't install: get it from tailscale.com/download"
fi
fi
if yes "$SOLO"; then
if have "Google Drive"; then ok "Google Drive is already installed"
else say "Installing Google Drive for desktop (asks for your password) ..."; from_dmg https://dl.google.com/drive-file-stream/GoogleDrive.dmg GoogleDrive "Google Drive" EQHXZ8M8AV; fi
fi
TS="/Applications/Tailscale.app/Contents/MacOS/Tailscale"
TS_TAGGED=""
if yes "$LIVE" && [ -x "$TS" ]; then
open -a Tailscale
for i in $(seq 1 "$({ yes "$HOSTING" || [ -n "${BS_TS_KEY:-}" ]; } && echo 120 || echo 5)"); do
"$TS" status --json 2>/dev/null | grep -q '"BackendState"' && break
[ $i -eq 5 ] && say "Waiting for Tailscale: if macOS asks, allow its system extension (System Settings > General > Login Items & Extensions) and its VPN configuration."
sleep 1
done
tsst="$("$TS" status --json 2>/dev/null | tr -d '\n ')"
TS_RUNNING=""; echo "$tsst" | grep -q '"BackendState":"Running"' && TS_RUNNING=1
if [ -n "${BS_TS_KEY:-}" ]; then
if "$TS" status --json --peers=false 2>/dev/null | tr -d '\n ' | grep -q '"tag:bandsync-guest"'; then ok "Tailscale is already on the studio's network as a guest"
elif "$TS" login --authkey="$BS_TS_KEY" --timeout=120s >/dev/null 2>&1; then ok "Tailscale joined the studio's network as a guest, until your invitation ends"
else warn "Tailscale couldn't join with the invitation's key (it works once, within 2 days of the invitation): ask for a new invitation."; fi
TS_TAGGED=1
elif echo "$tsst" | grep -q '"Tags":\["tag:bandsync"' || { [ -n "$TS_RUNNING" ] && ! echo "$tsst" | grep -q '"KeyExpiry"'; }; then
ok "Tailscale signed in, and stays signed in"; TS_TAGGED=1
elif [ -n "$TS_RUNNING" ]; then
ok "Tailscale is signed in (it signs out by itself every few months: see the end to keep it signed in)"
elif ! yes "$HOSTING"; then
TS_TAGGED=1; TS_LATER=1
elif [ -z "$tsst" ]; then
say "Tailscale needs its system extension allowed first: System Settings > General > Login Items & Extensions (and its VPN configuration)."
else
say "Signing in to Tailscale: a browser page opens; sign in there (a free account: the one your studio's Tailscale uses, if it has one). (macOS may first ask"
say "to allow Tailscale's VPN configuration: click Allow.)"
out="$WORK/ts_up.txt"; : > "$out"
"$TS" up --reset --timeout=300s >"$out" 2>&1 &
pid=$!; url=""
for i in $(seq 1 30); do url="$(grep -o 'https://login.tailscale.com/[^ ]*' "$out" | head -1)"; [ -n "$url" ] && break; kill -0 $pid 2>/dev/null || break; sleep 1; done
[ -n "$url" ] && open "$url"
if wait $pid; then ok "Tailscale signed in"
else warn "Tailscale sign-in didn't finish: open Tailscale (in Applications, or its menu-bar icon) and sign in."; fi
fi
ts_running() {
local v; v="$("$TS" status --json 2>/dev/null | plutil -extract BackendState raw -o - - 2>/dev/null)" ||
v="$("$TS" status --json --peers=false 2>/dev/null | tr -d '\n ' | grep -o '"BackendState":"[A-Za-z]*"' | cut -d'"' -f4)"
[ "$v" = Running ]
}
ts_expires() {
if plutil -help 2>&1 | grep -q raw; then "$TS" status --json 2>/dev/null | plutil -extract Self.KeyExpiry raw -o - - >/dev/null 2>&1
else "$TS" status --json --peers=false 2>/dev/null | grep -q '"KeyExpiry"'; fi
}
if [ -z "$TS_TAGGED" ] && ! ts_running; then
say "Sign in to Tailscale now (its menu-bar icon > Log in). Waiting for it; press Return to skip and do it later."
while ! ts_running; do read -t 3 -r </dev/tty && break; done
ts_running && ok "Tailscale signed in"
fi
TS_ASKED="$HOME/Library/Application Support/StudioSync/tailscale-expiry-asked"
if [ -z "$TS_TAGGED" ] && ts_running && ts_expires && [ ! -f "$TS_ASKED" ]; then
mkdir -p "$(dirname "$TS_ASKED")" && touch "$TS_ASKED"
say "One click keeps this Mac signed in to Tailscale for good. In the page that opens: this Mac's ... menu >"
say "Disable key expiry. Waiting for it; press Return to skip (it then signs out by itself every few months)."
open "https://login.tailscale.com/admin/machines"
while ts_expires; do read -t 3 -r </dev/tty && break; done
ts_expires || { ok "Tailscale stays signed in"; TS_TAGGED=1; }
fi
fi
if yes "$SOLO" && have "Google Drive"; then
drives() { ls -d "$HOME"/Library/CloudStorage/GoogleDrive-*/"My Drive" 2>/dev/null; }
mydrive() {
[ -n "${PICKED:-}" ] && [ -d "$PICKED" ] && { echo "$PICKED"; return; }
local d; while IFS= read -r d; do [ -d "$d/$DRIVE_NAME" ] && { echo "$d"; return; }; done < <(drives)
drives | head -1
}
account() { echo "$1" | sed -n 's#.*/GoogleDrive-\([^/]*\)/My Drive$#\1#p'; }
if [ -n "$LATER" ]; then DRIVE_OK=1
elif ! yes "$HOSTING" && ! { [ -n "$(mydrive)" ] && [ -d "$(mydrive)/$DRIVE_NAME" ]; }; then
DRIVE_LATER=1
elif [ -z "$(mydrive)" ]; then
open -a "Google Drive"
say "Sign in to Google Drive in its window, with the Google account the studio's Drive folder is shared with (yours,"
say "or the studio's own account if you have one). Allow its extension if macOS asks."
say "Waiting for it; press Return to skip and do it later."
while [ -z "$(mydrive)" ]; do read -t 3 -r </dev/tty && break; done
fi
MD="$(mydrive)"; { [ -n "${DRIVE_LATER:-}" ] || [ -n "$LATER" ]; } && MD=""
if [ -n "$MD" ] && [ ! -d "$MD/$DRIVE_NAME" ] && [ "$(drives | wc -l)" -gt 1 ]; then
say "Google Drive has several accounts signed in here. Which one is the studio's (it gets the studio's folder)?"
i=0; while IFS= read -r d; do i=$((i + 1)); echo "    $i) $(account "$d")"; done < <(drives)
n="$(ask "Number" 1)"
PICKED="$(drives | sed -n "${n}p")"; [ -n "$PICKED" ] && MD="$PICKED"
fi
if [ -n "$MD" ] && [ -d "$MD/$DRIVE_NAME" ]; then ok "Google Drive: the studio's '$DRIVE_NAME' folder is there"; DRIVE_OK=1
elif [ -n "$MD" ] && yes "$HOSTING"; then
mkdir -p "$MD/$DRIVE_NAME" && ok "Google Drive: made '$DRIVE_NAME' in your My Drive (share it at the end)"; DRIVE_OK=1
elif [ -n "$MD" ]; then
say "Add the studio's Drive folder: in the page that opens, right-click '$DRIVE_NAME' > Organize > Add shortcut > My Drive."
say "(If it isn't there yet, whoever set up first shares it with you.) Waiting; press Return to skip."
open "https://drive.google.com/drive/shared-with-me?authuser=$(account "$MD")"
while [ ! -d "$MD/$DRIVE_NAME" ]; do read -t 3 -r </dev/tty && break; done
[ -d "$MD/$DRIVE_NAME" ] && { ok "Google Drive: the studio's '$DRIVE_NAME' folder is there"; DRIVE_OK=1; }
fi
fi
fi
if yes "$PLUGINS"; then
have_plugin "Surge XT" "Surge XT*" || plugin_dmg "$(gh_asset surge-synthesizer/releases-xt 'macOS-[0-9.]+\.dmg$')" "Surge XT" "Surge XT*"
have_plugin "Dexed" "Dexed*" || plugin_dmg "$(gh_asset asb2m10/dexed 'macOS\.dmg$')" "Dexed" "Dexed*"
have_plugin "Airwindows Consolidated" "Airwindows*" || plugin_dmg "$(gh_asset_tag baconpaul/airwin2rack DAWPlugin 'macOS.*\.dmg$')" "Airwindows Consolidated" "Airwindows*" 547U7G7MZC
have_plugin "Dragonfly Reverb" "Dragonfly*" || plugin_dmg "$(gh_asset michaelwillis/dragonfly-reverb 'macos-universal\.dmg$')" "Dragonfly Reverb" "Dragonfly*"
have_plugin "Chow Tape Model" "CHOW*" || plugin_dmg "$(gh_asset jatinchowdhury18/AnalogTapeModel 'Mac.*\.dmg$')" "Chow Tape Model" "CHOW*"
have_plugin "BYOD" "BYOD*" || plugin_dmg "$(gh_asset Chowdhury-DSP/BYOD 'Mac-.*\.dmg$')" "BYOD" "BYOD*"
arch="$( [ "$ARCH" = arm64 ] && echo arm64 || echo x86-64 )"
have_plugin "ZL Equalizer 2" "ZL Equalizer*" || plugin_dmg "$(gh_asset ZL-Audio/ZLEqualizer "macOS-$arch\.dmg$")" "ZL Equalizer 2" "ZL Equalizer*"
have_plugin "ZL Compressor" "ZL Compressor*" || plugin_dmg "$(gh_asset ZL-Audio/ZLCompressor "macOS-$arch\.dmg$")" "ZL Compressor" "ZL Compressor*"
have_plugin "ChowMatrix" "ChowMatrix*" || plugin_dmg "$(gh_asset Chowdhury-DSP/ChowMatrix 'Mac-.*\.dmg$')" "ChowMatrix" "ChowMatrix*"
have_plugin "CloudReverb" "CloudReverb*" || plugin_zip "$(gh_asset xunil-cloud/CloudReverb 'CloudReverb-v[0-9.]+-macOS\.zip$')" "CloudReverb" "CloudReverb*"
have_plugin "OB-Xf" "OB-Xf*" || plugin_dmg "$(gh_asset surge-synthesizer/OB-Xf 'ob-xf-macOS-v[0-9.]+\.dmg$')" "OB-Xf" "OB-Xf*"
if yes "$EXTRAS"; then
have_plugin "Neural Amp Modeler" "NeuralAmpModeler*" || plugin_dmg "$(gh_asset sdatkinson/NeuralAmpModelerPlugin 'mac\.dmg$')" "Neural Amp Modeler" "NeuralAmpModeler*"
have_plugin "AIDA-X" "AIDA-X*" || plugin_dmg "$(gh_asset AidaDSP/AIDA-X 'macos-universal.*\.dmg$')" "AIDA-X" "AIDA-X*"
have_plugin "SnapTune" "SnapTune*" || plugin_zip "$(gh_asset NicoFerni/snaptune 'SnapTune-[0-9.]+-macOS\.zip$')" "SnapTune" "SnapTune*"
have_plugin "JC303" "JC303*" || plugin_zip "$(gh_asset midilab/jc303 'jc303-[0-9.]+-macos_universal-plugins\.zip$')" "JC303" "JC303*"
have_plugin "RipplerX" "RipplerX*" || plugin_zip "$(gh_asset tiagolr/ripplerx 'ripplerx-macos-v[0-9.]+\.zip$')" "RipplerX" "RipplerX*"
have_plugin "Monique" "Monique*" || plugin_dmg "$(gh_asset surge-synthesizer/monique-monosynth 'macOS-.*\.dmg$')" "Monique" "Monique*"
odin="$(gh_asset TheWaveWarden/odin2 'MacInstaller\.pkg$')"
if plugin_found "Odin2*"; then ok "Odin 2 is already installed"
elif fetch "$odin" "$WORK/odin2.pkg"; then password_note; sudo installer -pkg "$WORK/odin2.pkg" -target / >/dev/null && ok "Odin 2 installed"
else warn "Odin 2 didn't download: install it by hand"; fi
piano="$HOME/Documents/StudioSync Instruments/Salamander Grand Piano"
if [ -d "$piano" ]; then ok "Salamander Grand piano is already there"
else
say "Downloading the Salamander Grand piano (about 715 MB) ..."
mkdir -p "$(dirname "$piano")"
if curl -fsSL "https://github.com/sfzinstruments/SalamanderGrandPiano/archive/refs/heads/master.zip" -o "$WORK/salamander.zip" &&
ditto -x -k "$WORK/salamander.zip" "$(dirname "$piano")" && mv "$(dirname "$piano")/SalamanderGrandPiano-master" "$piano"; then
ok "Salamander Grand piano in $piano: play it with sforzando (free, plogue.com/products/sforzando.html)"
else warn "the piano didn't download"; fi
fi
drums="$HOME/Documents/StudioSync Instruments/MuldjordKit drums"
if [ -d "$drums" ]; then ok "MuldjordKit drums are already there"
else
say "Downloading the MuldjordKit drums (about 330 MB) ..."
mkdir -p "$(dirname "$drums")"
if curl -fsSL "https://github.com/sfzinstruments/DrumGizmo.MuldjordKit/archive/refs/heads/master.zip" -o "$WORK/muldjordkit.zip" &&
ditto -x -k "$WORK/muldjordkit.zip" "$(dirname "$drums")" && mv "$(dirname "$drums")/DrumGizmo.MuldjordKit-master" "$drums"; then
ok "MuldjordKit drums in $drums: load its .sfz file in sforzando"
else warn "the drums didn't download"; fi
fi
TELL_DECENT=1
fi
fi
if [ -n "${BS_PLUGINS_ONLY:-}" ]; then
[ -n "${TELL_DECENT:-}" ] && say "Decent Sampler (free, lots of free instruments) can't be installed for you: its maker asks for an email address first. decentsamples.com/product/decent-sampler-plugin"
ok "Done: restart REAPER so it finds them."
exit 0
fi
REAPER_APP="$(find_reaper_app)" || { warn "REAPER isn't installed: get it from reaper.fm and run this again."; exit 1; }
[ -f "$(dirname "$REAPER_APP")/reaper.ini" ] && RES="$(dirname "$REAPER_APP")"
ok "REAPER: $REAPER_APP (settings in $RES)"
PLUG="$RES/UserPlugins"
need=""
[ -f "$PLUG/reaper_reapack-$ARCH.dylib" ] || need="$need reaper_reapack-$ARCH.dylib=https://github.com/cfillion/reapack/releases/download/$REAPACK/reaper_reapack-$ARCH.dylib"
JSF="reaper_js_ReaScriptAPI64.dylib"; [ "$ARCH" = arm64 ] && JSF="reaper_js_ReaScriptAPI64ARM.dylib"
ls "$PLUG"/reaper_js_ReaScriptAPI* >/dev/null 2>&1 || need="$need $JSF=https://raw.githubusercontent.com/juliansader/ReaExtensions/2100b96d99b8621f6145a0f02000036c23b3d938/js_ReaScriptAPI/v1.310/$JSF"
ls "$PLUG"/reaper_sws* >/dev/null 2>&1 || need="$need reaper_sws-$ARCH.dylib=https://github.com/reaper-oss/sws/releases/download/v2.14.0.7/reaper_sws-$ARCH.dylib"
if [ -n "$need" ]; then
if pgrep -x REAPER >/dev/null; then
say "REAPER has to restart to load its new extensions: quit REAPER now (Cmd+Q; save if it asks). It's reopened"
say "afterwards, with your project."
REOPEN=true
waited=0
while pgrep -x REAPER >/dev/null; do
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
xattr -d com.apple.quarantine "$PLUG"/reaper_*.dylib 2>/dev/null
[ -n "$ST" ] && [ -x "$ST" ] || ST="/Applications/Syncthing.app/Contents/Resources/syncthing/syncthing"
STHOME="${BS_SYNCTHING_HOME:-${ST_RUN_HOME:-$HOME/Library/Application Support/Syncthing}}"
ST_HOME_TOLD=""; [ -z "${BS_SYNCTHING_HOME:-}" ] && [ "$STHOME" != "$HOME/Library/Application Support/Syncthing" ] && ST_HOME_TOLD="$STHOME"
[ -x "$ST" ] || { warn "Syncthing wasn't found: install it from syncthing.net and run this again."; exit 1; }
stcli() { "$ST" cli --home "$STHOME" "$@" 2>&1; }
if [ -n "${BS_SYNCTHING_HOME:-}" ]; then
[ -f "$STHOME/config.xml" ] || "$ST" generate --home "$STHOME" >/dev/null
"$ST" serve --no-browser --home "$STHOME" >/dev/null 2>&1 &
elif ! pgrep -x syncthing >/dev/null; then
say "Starting Syncthing. macOS asks to let it find devices on your local network: click Allow."
case "$ST" in
*/Syncthing.app/*) open -a "${ST%%/Contents/*}";;
*) [ -f "$STHOME/config.xml" ] || "$ST" generate --home "$STHOME" >/dev/null
nohup "$ST" serve --no-browser --home "$STHOME" >/dev/null 2>&1 </dev/null & ;;
esac
fi
up=""; for i in $(seq 1 60); do stcli show system >/dev/null && { up=1; break; }; sleep 1; done
[ -n "$up" ] || { warn "Syncthing didn't answer; finish its setup by hand (see installer/SKILL.md)"; exit 1; }
is_id() { [[ "$1" =~ ^[A-Z0-9]{7}(-[A-Z0-9]{7}){7}$ ]]; }
MY_ID="$("$ST" device-id --home "$STHOME" 2>/dev/null | tail -1 | tr -d '[:space:]')"
is_id "$MY_ID" || MY_ID="$(stcli show system 2>/dev/null | sed -n 's/.*"myID": *"\([A-Z0-9-]*\)".*/\1/p' | head -1)"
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
if [ "$TAG" = main ]; then
V="$(curl -fsSL "https://github.com/$REPO/raw/main/index.xml" 2>/dev/null | awk '/<reapack name="StudioSync.lua"/{f=1} f&&/<\/reapack>/{f=0} f' |
grep -o 'version name="[0-9.]*"' | grep -o '[0-9][0-9.]*' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)"
[ -n "$V" ] || V="$(echo "github.com/FmsJay/studiosync/raw/v0.76.0/installer/install_mac.sh" | sed 's#.*/raw/v##; s#/.*##')"
TAG="v$V"
fi
ZREF="heads/$TAG"; case "$TAG" in v[0-9]*) ZREF="tags/$TAG";; esac
curl -fsSL "https://codeload.github.com/$REPO/zip/refs/$ZREF" -o "$WORK/bandsync.zip" && ditto -x -k "$WORK/bandsync.zip" "$WORK/src"
HELPER="$(find "$WORK/src" -path '*/installer/studiosync_setup.lua' | head -1)"
[ -n "$HELPER" ] || { warn "StudioSync's setup files didn't download: check the internet connection, then run this again."; exit 1; }
HDIR="$(dirname "$HELPER")"
install_hop() {
local from="$1" n=0 k dest
[ -e "$from/StudioSync Hop.clap" ] || { warn "The StudioSync Hop plug-in isn't in this StudioSync download (plugin/dist): playing a collaborator's plug-ins needs it."; return 0; }
for k in "clap:$2" "vst3:$3"; do
dest="${k#*:}/StudioSync Hop.${k%%:*}"
[ -e "$from/StudioSync Hop.${k%%:*}" ] || continue
diff -rq "$from/StudioSync Hop.${k%%:*}" "$dest" >/dev/null 2>&1 && continue
mkdir -p "${k#*:}" && rm -rf "$dest" && ditto "$from/StudioSync Hop.${k%%:*}" "$dest" || { warn "StudioSync Hop couldn't be put in ${k#*:}: run this again."; return 0; }
xattr -dr com.apple.quarantine "$dest" 2>/dev/null
n=$((n + 1))
done
for k in LICENSE THIRD-PARTY-NOTICES.md; do
[ -f "$from/../../../$k" ] && cp -f "$from/../../../$k" "$2/StudioSync Hop $k"
done
[ $n -gt 0 ] && ok "StudioSync Hop plug-in installed (restart REAPER, or rescan plug-ins, so it finds it)" || ok "StudioSync Hop plug-in is already installed"
}
install_hop "$(dirname "$HDIR")/plugin/dist/mac" "$HOME/Library/Audio/Plug-Ins/CLAP" "$HOME/Library/Audio/Plug-Ins/VST3"
request() {
local panel=false; [ "$1" = verify ] && panel=true
local jsfx=false; yes "$PLUGINS" && jsfx=true
local persona=false; yes "$REAPERSONA" && persona=true
local js='s/\\/\\\\/g; s/"/\\"/g'
local bid="" bname="" inv="" tsi=""; [ -n "$JOINING" ] && { tsi="$(printf '%s' "${BS_TS_INVITE:-}" | grep -xE "$TS_LINK_RE" | head -1)"; bid="$FOLDER_ID"; bname="$BAND_NAME"; inv="$(printf '%s' "$HOST_ID" | LC_ALL=C tr -cd 'A-Z0-9-')"; }
printf '{"sync_root":"%s","user":"%s","mode":"%s","repo_url":"https://github.com/%s/raw/main/index.xml","open_panel":%s,"jsfx":%s,"reapersona":%s,"persona":"%s","syncthing_path":"%s","syncthing_home":"%s","band_id":"%s","band_name":"%s","host_id":"%s","ts_invite":"%s"}' \
    "$(printf '%s' "$ROOT" | sed -e "$js")" "$USERNAME_BS" "$1" "$REPO" "$panel" "$jsfx" "$persona" "$PERSONA" "$(printf '%s' "$ST" | sed -e "$js")" "$(printf '%s' "$ST_HOME_TOLD" | sed -e "$js")" "$bid" "$bname" "$inv" "$tsi" > "$HDIR/studiosync_setup.json"
rm -f "$HDIR/studiosync_setup_result.json" "$HDIR/studiosync_setup_started"
if [ -n "${REOPEN:-}" ] && ! pgrep -x REAPER >/dev/null; then
open -a "$REAPER_APP"
for i in $(seq 1 60); do pgrep -x REAPER >/dev/null && break; sleep 1; done
sleep 8
fi
local HOME_DIR="$RES/StudioSync" HANDED=""; [ -d "$RES/BandSync" ] && HOME_DIR="$RES/BandSync"
local REQ="$HOME_DIR/install-request"
if pgrep -x REAPER >/dev/null && grep -q "BandSync autostart" "$RES/Scripts/__startup.lua" 2>/dev/null; then
mkdir -p "$HOME_DIR"; printf '%s' "$HELPER" > "$REQ"
for i in $(seq 1 20); do [ -f "$REQ" ] || { HANDED=1; break; }; sleep 1; done
rm -f "$REQ"
fi
if [ -z "$HANDED" ]; then
if pgrep -x REAPER >/dev/null; then
say "REAPER is about to run StudioSync's setup step. First close any ReaPack window in REAPER (like its"
say "'Transaction report'): one left open makes REAPER quit. Then press Return."
read -r </dev/tty
fi
open -a "$REAPER_APP" "$HELPER"
fi
GONE=""
local i=0 at=""
while [ ! -f "$HDIR/studiosync_setup_result.json" ]; do
i=$((i + 1))
[ -z "$at" ] && [ -f "$HDIR/studiosync_setup_started" ] && at=$i
if [ -n "$at" ]; then [ $((i - at)) -gt 420 ] && break; elif [ $i -gt 2700 ]; then break; fi
if [ $i -gt 15 ] && ! pgrep -x REAPER >/dev/null; then GONE=1; break; fi
[ $i -eq 30 ] && say "Waiting for StudioSync to arrive through ReaPack. ReaPack opens its own windows on a first run (Manage repositories, Notice, Transaction report): press OK on them (another window may be covering them)."
[ -z "$at" ] && [ $i -gt 90 ] && [ $((i % 120)) -eq 0 ] && say "Still waiting ($((i / 60)) minutes). A first start scans every plug-in on this Mac before anything else runs: 10 minutes or more with a big collection (REAPER's window names each one). Nothing is stuck while REAPER is open."
sleep 1
done
[ -f "$HDIR/studiosync_setup_result.json" ]
}
say "Setting up StudioSync inside REAPER. REAPER opens now; the first time, it scans your plug-ins (a while) and asks a few things:"
say "  'Select your audio device now?': No is fine for now (pick your audio interface in Settings > Audio before you play). ReaPack's 'Manage repositories' and 'Transaction report': OK."
say "macOS may ask to let REAPER use the microphone: click Allow, or your takes record silence."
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
[ -n "${TELL_DECENT:-}" ] && echo "  - Decent Sampler (free sampler with lots of free instruments) can't be installed for you: its maker asks for an email address first. Get it at decentsamples.com/product/decent-sampler-plugin."
if yes "$HOSTING"; then
echo "  - To bring in a collaborator: StudioSync's Studio page > Invite collaborators, and send them what it copies (their installer is"
echo "    then already paired with you). When they've run it, a note in StudioSync's window says 'Let them in': press it."
echo "    (Your Syncthing device ID, if they ask for it:  $MY_ID)"
fi
if yes "$LIVE" && [ -z "$TS_TAGGED" ] && ts_running 2>/dev/null; then
echo "  - Tailscale: at login.tailscale.com/admin/machines > this Mac > ... > Disable key expiry (otherwise it signs out every"
echo "    few months, maybe right before a session)."
elif yes "$LIVE" && [ -z "$TS_TAGGED" ]; then
echo "  - Tailscale (skipped above): sign in from its menu-bar icon, then at login.tailscale.com/admin/machines > this"
echo "    Mac > ... > Disable key expiry (otherwise it signs out every few months, maybe right before a session)."
fi
if yes "$LIVE" && yes "$HOSTING"; then
echo "  - Tailscale, once for the whole studio (if not done yet): in REAPER, StudioSync's window > Settings > Advanced: add a"
echo "    Tailscale access token, then press Set up the tags (it adds the policy line for you)."
echo "    Then each collaborator's installer signs their machine in as a studio machine that never has to sign in again."
fi
if yes "$SOLO" && yes "$HOSTING" && [ -n "${DRIVE_OK:-}" ]; then
echo "  - Google Drive: share the '$DRIVE_NAME' folder in your My Drive with each collaborator (Editor), at drive.google.com."
elif yes "$SOLO" && [ -n "${DRIVE_LATER:-}" ]; then
echo "  - Google Drive (the studio's backup copy, optional): once it's shared with you, at drive.google.com: Shared with me >"
echo "    right-click '$DRIVE_NAME' > Organize > Add shortcut > My Drive."
elif yes "$SOLO" && [ -z "${DRIVE_OK:-}" ]; then
echo "  - Google Drive (skipped above): sign in, then at drive.google.com: Shared with me > right-click '$DRIVE_NAME' >"
echo "    Organize > Add shortcut > My Drive."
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
