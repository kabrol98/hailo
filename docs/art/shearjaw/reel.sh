#!/bin/bash
# From the repository root. No Godot import required.
set -euo pipefail
src=docs/art/shearjaw
dest=build/shearjaw
mkdir -p "$dest"
blender -b --factory-startup --python-exit-code 1 -P "$src/sculpt.py"
blender -b "$dest/Shearjaw.blend" --python-exit-code 1 -P "$src/audit.py"
blender -b --factory-startup --python-exit-code 1 -P "$src/sculpt.py" -- --portrait
for camera in Track Player; do
    blender -b "$dest/Shearjaw.blend" --python-exit-code 1 \
        --python-expr "import bpy; bpy.context.scene.camera=bpy.data.objects['$camera']" \
        -o "//$camera-####" -a
done
ffmpeg -loglevel error -y -framerate 24 -i "$dest/Track-%04d.png" \
    -framerate 24 -i "$dest/Player-%04d.png" \
    -filter_complex '[0:v][1:v]hstack,split[real][slow];[slow]setpts=3*PTS[replay];[real][replay]concat=n=2:v=1:a=0,fps=24' \
    -c:v libx264 -crf 16 -pix_fmt yuv420p -movflags +faststart "$dest/pounce.mp4"
ffmpeg -v error -xerror -i "$dest/pounce.mp4" -f null -
mkdir -p "$dest/home"
HOME="$PWD/$dest/home" GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" \
    tools/ci/godot_run.sh --name=shearjaw --timeout=20 --expect='SHEARJAW OK' -- \
    --headless --script "$src/package.gd"
