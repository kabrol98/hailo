#!/usr/bin/env bash
# Render the same continuous take from any imported checkout. Movie Maker
# advances one physics tick per frame. Never use this for performance data.
set -euo pipefail
cd "$(dirname "$0")/../../.."
project=$(cd "${1:?pass the project path}" && pwd)
mkdir -p "${2:?pass a destination}"
dest=$(cd "$2" && pwd)
take=${3:?pass a take name}
day=${4:-day}
shift 3
if [ "$#" -gt 0 ]; then shift; fi
key="$take-$day"
if [ -e "$dest/$key.mp4" ]; then
    echo "Already captured $dest/$key.mp4" >&2
    exit 1
fi
level=jungle
zone=""
case "$take" in
    overlook|crossing) zone=jungle ;;
    pass|spire) level=desert; zone=desert ;;
    convoy|lake) level=arctic; zone=frost ;;
    precinct|arcade|square) level=city; zone=meridian ;;
    airlock|hatchery|clutch|heart|membrane|seal) level=ship; zone=hulk ;;
esac
if [ -n "$zone" ]; then
    case "$day" in
        day) time=0.20 ;;
        dusk) time=0.55 ;;
        night) time=0.75 ;;
        *) echo "Unknown time $day" >&2; exit 1 ;;
    esac
    set -- "--zone=$zone" "--clock=$time" --clock-scale=0 "$@"
fi
lock=/tmp/hailo-gpu.lock
mkdir "$lock" || { echo 'GPU busy' >&2; exit 1; }
trap 'rm -f "$lock/pid" "$lock/owner"; rmdir "$lock"' EXIT
echo $$ > "$lock/pid"
echo "Verdant Hold film $key" > "$lock/owner"
raw=$(mktemp -d "$dest/$key.XXXXXX")
export HOME="$raw/home"
export LOG_DIR="$dest"
export GODOT=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
mkdir -p "$HOME"
tools/ci/godot_run.sh --name="$key" --timeout=900 --expect="ROUTE DONE $take" -- \
    --path "$project" --embedded --debug --resolution 1600x900 --fixed-fps 60 \
    --write-movie "$raw/frame.png" --script "$PWD/docs/art/environment/route.gd" -- \
    --autotest --godmode "--level=$level" --preset=high --materials=hd --models=kit \
    "--tod=$day" "--take=$take" "$@" </dev/null
first=$(awk '/^FIRST FRAME / {print $3; exit}' "$dest/$key.log")
ticks=$(awk '/^END TICK / {print $3; exit}' "$dest/$key.log")
test -n "$first" && test -n "$ticks"
offset=$(awk -v n="$first" 'BEGIN {printf "%.9f", n/60}')
length=$(awk -v n="$ticks" 'BEGIN {printf "%.9f", n/60}')
ffmpeg -nostdin -v error -framerate 60 -start_number "$first" -i "$raw/frame%08d.png" \
    -ss "$offset" -i "$raw/frame.wav" -map 0:v -map 1:a -t "$length" \
    -vf scale=out_color_matrix=bt709 -c:v libx264 -threads 6 -preset fast -crf 14 \
    -pix_fmt yuv420p -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    -c:a aac -b:a 256k -movflags +faststart "$raw/clip.mp4"
ffmpeg -nostdin -v error -xerror -i "$raw/clip.mp4" -f null -
ffprobe -v error -show_entries stream=codec_name,width,height,duration,avg_frame_rate,nb_frames \
    -of compact "$raw/clip.mp4"
mv "$raw/clip.mp4" "$dest/$key.mp4"
rm -rf "$raw"
