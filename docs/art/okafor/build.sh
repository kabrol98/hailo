#!/usr/bin/env bash
# Rebuilds Sergeant Okafor from the scripts in this folder.
#   build.sh            everything, into build/okafor/okafor.scn (about two minutes)
#   build.sh draft      1K maps, for shape work
#   build.sh motion     only the clips; build.sh motion install puts them in the game
#   build.sh install    everything, then assets/characters/okafor.scn
#   build.sh blend      build/okafor/Okafor.blend from the last build
set -euo pipefail
cd "$(dirname "$0")/../../.."
src=docs/art/okafor
out=build/okafor
export UV_PROJECT_ENVIRONMENT="$PWD/$out/venv"
mode="${1:-full}"
mkdir -p "$out"
touch build/.gdignore
uv sync --quiet --project "$src"
py="$out/venv/bin/python"
size=4096
pack=()
case "$mode" in
    full|install) ;;
    draft) size=1024; pack=(--draft) ;;
    motion) pack=(--clips); if [ "${2:-}" = install ]; then pack+=(--install); fi ;;
    blend) exec blender -b --factory-startup --python-exit-code 1 -P "$src/blend.py" -- "$PWD/$out" ;;
    *) sed -n '2,8p' "$0"; exit 2 ;;
esac
if [ "$mode" = install ]; then pack=(--install); fi
if [ "$mode" != motion ]; then
    "$py" "$src/mesh.py"
    blender -b --factory-startup --python-exit-code 1 -P "$src/decimate.py" -- "$out/low.npz" | grep -E '^(OVER|DECIMATED)'
    "$py" "$src/unwrap.py" --size=$size
    "$py" "$src/bake.py" --size=$size
fi
"$py" "$src/motion.py"
LOG_DIR="$out/logs" python3 tools/godot.py --name=package --timeout=300 --expect='OKAFOR OK' -- \
    --headless --script "$src/package.gd" -- ${pack[@]+"${pack[@]}"}
