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
    local role=$1
    shift
    mkdir -p "$out/home-$role"
    HOME="$PWD/$out/home-$role" LOG_DIR="$out/logs" tools/ci/godot_run.sh \
        --name="package-$role" --timeout=300 --expect="THORN OK $role" --expect='poses from Blender' -- \
        --headless --script "$src/package.gd" -- --kind="$role" "$@" </dev/null
}

for role in "$@"; do
    case "$role" in
        trooper|bulwark|lancer|howler|sentry|brood_mother|rime|lancer_spire|colossus|spine) ;;
        *) echo "Unknown role $role" >&2; exit 2 ;;
    esac
    case "$mode" in
        sculpt|game|draft)
            options=()
            if [ "$mode" = draft ]; then options=(--draft); fi
            blender -b --factory-startup --python-exit-code 1 -P "$src/build.py" -- "$role" \
                --angles="${ANGLES-Portrait,Front,Profile,Back,Head}" ${options[@]+"${options[@]}"}
            if [ "$mode" != sculpt ]; then pack_skin "$role" --game ${options[@]+"${options[@]}"}; fi ;;
        studio) pack_skin "$role" ;;
        pack) pack_skin "$role" --game ;;
        install)
            pack_skin "$role" --game
            mkdir -p assets/thorn
            cp "$out/$role/Game.scn" "assets/thorn/$role.scn" ;;
        *) echo "Usage: $0 [sculpt|game|draft|studio|pack|install] [role...]" >&2; exit 2 ;;
    esac
done
