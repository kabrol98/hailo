#!/usr/bin/env bash
# Render a level's QA stills (every view x time of day, one Godot launch) and
# tile them into a labelled contact sheet with per-image luminance /
# saturation / contrast. On macOS it renders without a window, so it neither
# takes the focus nor stalls when something covers it.
#
# Usage:
#   tools/shots.sh <level>|--zone=<zone> [--tod=day,dusk,night] [--view=name:x,y,z,tx,ty,tz[,fov]]...
#                  [--views-file=views.json] [--only=fps,card] [--out=dir]
#                  [--settle=frames] [--timeout=secs] [--size=1600x900] [--windowed] [any other game flag, e.g. --preset=ultra]
#
# Defaults: --tod=day,dusk,night, --out=build/shots/<level>. Prints the sheet
# path last. Old view_*.png files in the output folder are removed first.
#
# Env:
#   GODOT       Godot binary (default: /Applications/Godot.app/Contents/MacOS/Godot, then godot)
#   SHOTS_HOME  HOME for the Godot runs, so your settings and scores aren't
#               touched (default: isolated per invocation)
set -uo pipefail

usage() { sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

repo=$(cd "$(dirname "$0")/.." && pwd)
if [ -z "${GODOT:-}" ]; then
	GODOT=/Applications/Godot.app/Contents/MacOS/Godot
	[ -x "$GODOT" ] || GODOT=godot
fi

level=""
zone=""
windowed=0
size=1600x900
tods="day,dusk,night"
out=""
limit=240
game_args=()
while [ $# -gt 0 ]; do
	case "$1" in
		-h|--help) usage; exit 0 ;;
		--tod=*) tods="${1#*=}" ;;
		--out=*) out="${1#*=}" ;;
		--zone=*) zone="${1#*=}" ;;
		--size=*) size="${1#*=}" ;;
		--windowed) windowed=1 ;;
		--timeout=*) limit="${1#*=}" ;;
		--*) game_args+=("$1") ;;   # --view=, --only=, --preset=, ... go to the game
		*)
			if [ -n "$level" ]; then echo "shots.sh: one level at a time (got '$level' and '$1')" >&2; exit 2; fi
			level="$1" ;;
	esac
	shift
done
if [ -z "$level$zone" ]; then usage >&2; exit 2; fi

out="${out:-$repo/build/shots/${level:-zone-$zone}}"
case "$out" in /*) ;; *) out="$PWD/$out" ;; esac
mkdir -p "$out"
rm -f "$out"/view_*.png
[ -d "$repo/build" ] && touch "$repo/build/.gdignore"
# godot.py takes a shared picture slot for the render only.
qa_home=$(mktemp -d) || exit 1
trap 'rm -rf "$qa_home"' EXIT
export HOME="${SHOTS_HOME:-$qa_home}"
mkdir -p "$HOME"

godot_run() { LOG_DIR="$out" GODOT="$GODOT" python3 "$repo/tools/godot.py" --quiet --home="$HOME" "$@"; }

if [ ! -d "$repo/.godot/imported" ]; then
	echo "importing the project first (one-off)..."
	(cd "$repo" && godot_run --name=import --timeout=900 -- --headless --import) || exit 1
fi

# macOS: Godot's embedded display renders to a layer nobody shows. No window
# opens, nothing takes the focus, and it can't stall behind another app's.
# (Without --debug it crashes at startup: 4.7.2.)
display=(--always-on-top)
if [ "$(uname)" = Darwin ] && [ $windowed -eq 0 ]; then
	display=(--embedded --debug --rendering-driver metal --audio-driver Dummy --resolution "$size")
fi
what=("--level=$level")
[ -n "$zone" ] && what=("--zone=$zone")
render_log="$out/render.log"
start=$(date +%s)
godot_run --name=render --timeout="$limit" --expect='^saved view ' -- --path "$repo" "${display[@]}" \
	-- --autotest --godmode --views "${what[@]}" --shots="$out" --tod="$tods" ${game_args[@]+"${game_args[@]}"} || exit 1
grep '^saved view ' "$render_log"
n=$(grep -c '^saved view ' "$render_log")
echo "rendered $n stills in $(( $(date +%s) - start ))s"

# one row per time of day
ntod=$(awk -F, '{print NF}' <<< "$tods")
cols=$(( (n + ntod - 1) / ntod ))
tile=480
[ "$cols" -gt 5 ] && tile=360
sheet="$out/sheet.jpg"
sheet_log="$out/sheet.log"
if ! godot_run --name=sheet --timeout=120 -- --headless --path "$repo" --script res://tools/contact_sheet.gd -- \
	--cols="$cols" --tile="$tile" --title="$level$zone  $tods" "$sheet" "$out"/view_*.png; then
	exit 1
fi
sed -n '/^image /,/^contact sheet:/p' "$sheet_log" | sed '$d'
echo "$sheet"
