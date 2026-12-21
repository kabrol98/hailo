#!/usr/bin/env bash
# Render a level's QA stills (every view x time of day, one Godot launch) and
# tile them into a labelled contact sheet with per-image luminance /
# saturation / contrast. Needs a real renderer and a display (not headless).
#
# Usage:
#   tools/shots.sh <level> [--tod=day,dusk,night] [--view=name:x,y,z,tx,ty,tz[,fov]]...
#                  [--views-file=views.json] [--only=fps,card] [--out=dir]
#                  [--settle=frames] [--timeout=secs] [any other game flag, e.g. --preset=ultra]
#
# Defaults: --tod=day,dusk,night, --out=build/shots/<level>. Prints the sheet
# path last. Old view_*.png files in the output folder are removed first.
#
# Env:
#   GODOT       Godot binary (default: /Applications/Godot.app/Contents/MacOS/Godot, then godot)
#   SHOTS_HOME  HOME for the Godot runs, so your settings and scores aren't
#               touched (default: build/qa-home)
set -uo pipefail

usage() { sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

repo=$(cd "$(dirname "$0")/.." && pwd)
if [ -z "${GODOT:-}" ]; then
	GODOT=/Applications/Godot.app/Contents/MacOS/Godot
	[ -x "$GODOT" ] || GODOT=godot
fi

level=""
tods="day,dusk,night"
out=""
limit=240
game_args=()
while [ $# -gt 0 ]; do
	case "$1" in
		-h|--help) usage; exit 0 ;;
		--tod=*) tods="${1#*=}" ;;
		--out=*) out="${1#*=}" ;;
		--timeout=*) limit="${1#*=}" ;;
		--*) game_args+=("$1") ;;   # --view=, --only=, --preset=, ... go to the game
		*)
			if [ -n "$level" ]; then echo "shots.sh: one level at a time (got '$level' and '$1')" >&2; exit 2; fi
			level="$1" ;;
	esac
	shift
done
if [ -z "$level" ]; then usage >&2; exit 2; fi

out="${out:-$repo/build/shots/$level}"
case "$out" in /*) ;; *) out="$PWD/$out" ;; esac
mkdir -p "$out"
rm -f "$out"/view_*.png
[ -d "$repo/build" ] && touch "$repo/build/.gdignore"
export HOME="${SHOTS_HOME:-$repo/build/qa-home}"
mkdir -p "$HOME"

# GNU timeout (gtimeout on a Mac with coreutils): Godot hangs on a parse error.
tbin=()
for t in timeout gtimeout; do
	if grep -q GNU <<< "$("$t" --version 2>/dev/null)"; then tbin=("$t" --kill-after=10); break; fi
done
[ ${#tbin[@]} -eq 0 ] && echo "shots.sh: no GNU timeout found (brew install coreutils); a hung Godot won't be stopped" >&2

run() {   # run <timeout> <log> <godot args...>
	local secs=$1 log=$2
	shift 2
	if [ ${#tbin[@]} -gt 0 ]; then
		"${tbin[@]}" "$secs" "$GODOT" "$@" > "$log" 2>&1
	else
		"$GODOT" "$@" > "$log" 2>&1
	fi
}

errors() { grep -E '^(SCRIPT |SHADER |USER )?ERROR:|Parse Error' "$1" | sort | uniq -c | head -10 >&2; }

if [ ! -d "$repo/.godot/imported" ]; then
	echo "importing the project first (one-off)..."
	run 900 "$out/import.log" --headless --path "$repo" --import || true
fi

render_log="$out/render.log"
start=$(date +%s)
# on top: macOS stops drawing a covered window and the run stalls
run "$limit" "$render_log" --path "$repo" --always-on-top -- --autotest --godmode --views --level="$level" \
	--shots="$out" --tod="$tods" ${game_args[@]+"${game_args[@]}"}
code=$?
grep '^saved view ' "$render_log"
n=$(grep -c '^saved view ' "$render_log")
if [ "$code" -eq 124 ] || [ "$code" -eq 137 ]; then
	echo "shots.sh: render timed out after ${limit}s (log: $render_log)." >&2
	echo "  Rendering stops while the Godot window is covered (e.g. by a fullscreen app)." >&2
	errors "$render_log"
	exit 1
elif [ "$code" -ne 0 ] || [ "$n" -eq 0 ]; then
	echo "shots.sh: render failed (exit $code, $n stills; log: $render_log)" >&2
	errors "$render_log"
	tail -5 "$render_log" >&2
	exit 1
fi
errors "$render_log"
echo "rendered $n stills in $(( $(date +%s) - start ))s"

# one row per time of day
ntod=$(awk -F, '{print NF}' <<< "$tods")
cols=$(( (n + ntod - 1) / ntod ))
tile=480
[ "$cols" -gt 5 ] && tile=360
sheet="$out/sheet.jpg"
sheet_log="$out/sheet.log"
if ! run 120 "$sheet_log" --headless --path "$repo" --script res://tools/contact_sheet.gd -- \
	--cols="$cols" --tile="$tile" --title="$level  $tods" "$sheet" "$out"/view_*.png; then
	echo "shots.sh: contact sheet failed (log: $sheet_log)" >&2
	tail -5 "$sheet_log" >&2
	exit 1
fi
sed -n '/^image /,/^contact sheet:/p' "$sheet_log" | sed '$d'
echo "$sheet"
