#!/usr/bin/env bash
# Only "install" updates the game assets. The Stalker uses its own reel.
set -euo pipefail
cd "$(dirname "$0")/../../.."
src=docs/art/thorn
out=build/thorn
export GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk
if [ "$(uname -s)" = Darwin ] && [ -d "$sdk" ]; then
    export SDKROOT="${SDKROOT:-$sdk}"
fi
mkdir -p "$out/logs"
touch build/.gdignore
mode="${1:-game}"
if [ "$#" -gt 0 ]; then shift; fi
if [ "$#" -eq 0 ]; then set -- trooper bulwark lancer howler sentry brood_mother rime lancer_spire colossus spine; fi

pack_skin() {
    local role=$1 job=${job_name:-package-$1}
    shift
    mkdir -p "$out/home-$job"
    HOME="$PWD/$out/home-$job" LOG_DIR="$out/logs" tools/ci/godot_run.sh \
        --name="$job" --timeout=300 --expect="THORN OK $role" --expect='poses from Blender' -- \
        --headless --script "$src/package.gd" -- --kind="$role" "$@" </dev/null
}

if [ "$mode" = bake ]; then
    test "$#" -eq 1 && test -f "$1" || { echo "Pass one edited control .blend file" >&2; exit 2; }
    mkdir -p "$out/takes"
    take=$(mktemp -d "$out/takes/take-XXXXXXXX")
    blender -b --disable-autoexec "$1" --python-exit-code 1 -P "$src/pose_controls.py" -- --bake "$take"
    kind=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["kind"])' "$take/art.json")
    job_name=$(basename "$take")
    pack_skin "$kind" --game --take="res://$take"
    echo "Inspect with: bash $src/forge.sh view $take"
    exit 0
elif [ "$mode" = view ]; then
    test "$#" -eq 1 && test -f "$1/Game.scn" || { echo "Pass a baked take folder" >&2; exit 2; }
    mkdir -p "$out/home-view"
    export HOME="$PWD/$out/home-view"
    exec "$GODOT" --script "$src/take.gd" -- --take="$(cd "$1" && pwd)"
fi

for role in "$@"; do
    case "$role" in
        trooper|bulwark|lancer|howler|sentry|brood_mother|rime|lancer_spire|colossus|spine) ;;
        *) echo "Unknown role $role" >&2; exit 2 ;;
    esac
    case "$mode" in
        sculpt|game|draft)
            options=()
            if [ "$mode" = draft ]; then options=(--draft); fi
            python3 tools/gpu.py picture blender -b --factory-startup --python-exit-code 1 -P "$src/build.py" -- "$role" \
                --angles="${ANGLES-Portrait,Front,Profile,Back,Head}" ${options[@]+"${options[@]}"}
            if [ "$mode" != sculpt ]; then pack_skin "$role" --game ${options[@]+"${options[@]}"}; fi ;;
        studio) pack_skin "$role" ;;
        pack) pack_skin "$role" --game ;;
        controls)
            spec="$out/$role/art.json"
            test -f "$spec" || { echo "First build $role with: bash $src/forge.sh game $role" >&2; exit 2; }
            name=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["name"])' "$spec")
            blender -b --disable-autoexec "$out/$role/$name.blend" --python-exit-code 1 \
                -P "$src/pose_controls.py" -- "$role" ;;
        install)
            pack_skin "$role" --game
            mkdir -p assets/thorn
            cp "$out/$role/Game.scn" "assets/thorn/$role.scn" ;;
        *) echo "Usage: $0 [sculpt|game|draft|studio|pack|controls|install] [role...] or [bake|view] path" >&2; exit 2 ;;
    esac
done
