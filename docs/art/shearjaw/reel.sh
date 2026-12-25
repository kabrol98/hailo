#!/usr/bin/env bash
# Build and test the creature. Only "game" writes to assets/.
set -euo pipefail
cd "$(dirname "$0")/../../.."
src=docs/art/shearjaw
dest=build/shearjaw
export GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
mkdir -p "$dest" "$dest/home" "$dest/logs"
touch build/.gdignore

build_model() {
    # Use an installed SDK when a newer Xcode preview SDK and the
    # command-line compiler on this Mac disagree. Respect explicit overrides.
    local sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk
    if [ "$(uname -s)" = Darwin ] && [ -d "$sdk" ]; then
        export SDKROOT="${SDKROOT:-$sdk}"
    fi
    blender -b --factory-startup --python-exit-code 1 -P "$src/sculpt.py" -- "$@"
}

audit_model() {
    blender -b "$dest/Shearjaw.blend" --python-exit-code 1 -P "$src/audit.py"
}

controls() {
    blender -b "$dest/Shearjaw.blend" --python-exit-code 1 -P "$src/controls.py"
}

engine() {
    HOME="$PWD/$dest/home" LOG_DIR="$dest/logs" tools/ci/godot_run.sh "$@" </dev/null
}

package_model() {
    engine --name=package --timeout=360 --expect='SHEARJAW OK' -- \
        --headless --script "$src/package.gd" -- "$@"
}

game_model() {
    package_model --game
    # Only replace the shipping asset after the reloaded scene passed.
    mkdir -p assets/shearjaw
    cp "$dest/Game.scn" assets/shearjaw/Shearjaw.scn
}

smoke() {
    engine --name=inspect --timeout=60 --expect='SHEARJAW VIEWER OK' -- \
        --headless --fixed-fps 60 --script "$src/inspect.gd" -- --test
    engine --name=smoke --timeout=120 --expect='SHEARJAW ENCOUNTER OK' --expect='SHEARJAW FIELD OK' -- \
        --headless --fixed-fps 60 --script "$src/field.gd" -- \
        --autotest --level=jungle --preset=ultra --materials=hd --tod=day --smoke
    engine --name=duel --timeout=120 --expect='SHEARJAW DUEL OK' --expect='SHEARJAW FIELD OK' -- \
        --headless --fixed-fps 60 --script "$src/field.gd" -- \
        --level=jungle --preset=ultra --materials=hd --tod=night --dueltest
    engine --name=game --timeout=120 --expect='SHEARJAW ENCOUNTER OK' --expect='SHEARJAW FIELD OK' -- \
        --headless --fixed-fps 60 --script "$src/field.gd" -- \
        --autotest --level=jungle --preset=high --tod=day --smoke --game
    for fps in 30 60 120; do
        engine --name="contacts-$fps" --timeout=150 --expect='SHEARJAW CONTACTS OK' --expect='SHEARJAW FIELD OK' -- \
            --headless --fixed-fps "$fps" --script "$src/field.gd" -- \
            --autotest --level=jungle --preset=ultra --materials=hd --tod=day --contacts
    done
}

field() {
    engine --name=viewer --timeout=120 --expect='SHEARJAW VIEWER OK' -- \
        --embedded --debug --resolution 1600x900 --audio-driver Dummy --fixed-fps 60 \
        --script "$src/inspect.gd" -- --proof
    for tod in day dusk night; do
        engine --name="field-$tod" --timeout=240 --expect="SHEARJAW FIELD OK $tod" -- \
            --embedded --debug --resolution 1920x1080 --audio-driver Dummy --fixed-fps 60 \
            --script "$src/field.gd" -- --autotest --level=jungle --materials=hd --preset=ultra \
            "--tod=$tod" --stills
    done
}

sound() {
    uv run --script "$src/sound.py"
}

# Movie Maker follows the project's base viewport even when the window has
# a different resolution. Render from a disposable copy so the regular game,
# user data and import cache are untouched. APFS clones share unchanged data.
capture_project() (
    local snapshot take=$1
    snapshot=$(mktemp -d "$PWD/$dest/capture-XXXXXX")
    trap 'rm -rf "$snapshot"' EXIT
    mkdir -p "$snapshot/$src" "$snapshot/$dest"
    cp -cR .godot assets scripts tests "$snapshot/" 2>/dev/null || cp -R .godot assets scripts tests "$snapshot/"
    cp main.tscn "$snapshot/"
    cp "$src"/.gdignore "$src"/*.gd "$src"/*.gd.uid "$snapshot/$src/"
    cp -R "$dest"/Shearjaw.scn "$dest"/sfx "$snapshot/$dest/"
    sed -e 's|^window/size/viewport_width=.*|window/size/viewport_width=2560|' \
        -e 's|^window/size/viewport_height=.*|window/size/viewport_height=1440|' project.godot > "$snapshot/project.godot"
    engine --name=encounter --timeout=1200 --expect='SHEARJAW ENCOUNTER OK' --expect='SHEARJAW FIELD OK' -- \
        --path "$snapshot" --embedded --debug --resolution 2560x1440 --fixed-fps 60 --write-movie "$take/encounter.png" \
        --script "$src/field.gd" -- --autotest --level=jungle --materials=hd --preset=ultra --tod=day --record
)

capture() {
    local take
    take=$(mktemp -d "$PWD/$dest/duel-XXXXXX")
    capture_project "$take"
    # Discard frames used to warm the navigation map and shaders, including
    # the matching duration at the start of the actual game audio track.
    local first seek
    first=$(awk '/DUEL START FRAME/{print $4;exit}' "$dest/logs/encounter.log")
    test -n "$first"
    seek=$(awk -v i="$first" 'BEGIN {printf "%.9f",i/60}')
    encode encounter -framerate 60 -start_number "$first" -i "$take/encounter%08d.png" \
        -ss "$seek" -i "$take/encounter.wav" -map 0:v -map 1:a -vf "scale=out_color_matrix=bt709" -shortest
    echo "Raw capture $take"
}

render() {
    python3 tools/gpu.py picture blender -b "$dest/Shearjaw.blend" --python-exit-code 1 -P "$src/film.py" -- "$@"
}

encode() {
    local path="$dest/$1.mp4"
    shift
    ffmpeg -nostdin -hide_banner -loglevel error -y "$@" \
        -c:v libx264 -threads 6 -preset slow -crf 15 -pix_fmt yuv420p \
        -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
        -c:a aac -b:a 256k -movflags +faststart "$path"
    ffmpeg -nostdin -v error -xerror -i "$path" -f null -
    ffprobe -v error -show_entries stream=codec_name,width,height,duration,avg_frame_rate,nb_frames \
        -of compact "$path"
}

cut_film() {
    # Read the same edit decision list as the camera rig and sound mix.
    local rate frames tail
    read -r rate frames tail < <(PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$src" python3 -c \
        'from timing import RATE, TOTAL, TAIL; print(RATE,TOTAL,TAIL)')
    test -e "$(printf '%s/master/%04d.png' "$dest" "$((frames-1))")"
    encode reel -framerate "$rate" -start_number 0 -i "$dest/master/%04d.png" -i "$dest/ambush.wav" \
        -map 0:v -map 1:a -vf "trim=end_frame=$frames,tpad=stop_mode=add:stop=$tail,scale=out_color_matrix=bt709"
    test "$(ffprobe -v error -select_streams v -show_entries stream=nb_frames -of csv=p=0 "$dest/reel.mp4")" -eq "$((frames+tail))"
}

cut_study() {
    # Native two-second action, then a quarter-speed replay. Keep the
    # unblurred study clean for stepping through each hand and foot contact.
    encode pounce -framerate 96 -start_number 0 -i "$dest/study/Track-%04d.png" \
        -framerate 96 -start_number 0 -i "$dest/study/Player-%04d.png" \
        -filter_complex '[0:v][1:v]hstack,split[real][slow];[real]fps=48[normal];[slow]setpts=4*PTS,fps=48,tpad=stop=2:stop_mode=clone,trim=end_frame=384[replay];[normal][replay]concat=n=2:v=1:a=0,scale=out_color_matrix=bt709' \
        -an -r 48
    test "$(ffprobe -v error -select_streams v -show_entries stream=nb_frames -of csv=p=0 "$dest/pounce.mp4")" -eq 480
}

cut_turntable() {
    local rate frames
    read -r rate frames < <(PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$src" python3 -c \
        'from timing import RATE, REVOLUTION; print(RATE,REVOLUTION)')
    test -e "$(printf '%s/turntable/%04d.png' "$dest" "$((frames-1))")"
    encode turntable -framerate "$rate" -start_number 0 -i "$dest/turntable/%04d.png" \
        -frames:v "$frames" -vf "scale=out_color_matrix=bt709" -an
    test "$(ffprobe -v error -select_streams v -show_entries stream=nb_frames -of csv=p=0 "$dest/turntable.mp4")" -eq "$frames"
}

# The viewer project deliberately contains no game assets or saves. Keep
# the two res:// paths used by the same viewer that runs in the checkout.
viewer_project() {
    local folder=$1
    mkdir -p "$folder/$src" "$folder/$dest"
    touch "$folder/build/.gdignore" "$folder/$src/.gdignore"
    mkdir -p "$folder/scripts/shearjaw"
    touch "$folder/scripts/shearjaw/.gdignore"
    for file in filaments discharge; do
        cp "scripts/shearjaw/$file.gd" "scripts/shearjaw/$file.gd.uid" "$folder/scripts/shearjaw/"
    done
    for file in inspect viewer; do
        cp "$src/$file.gd" "$src/$file.gd.uid" "$folder/$src/"
    done
    cp -R "$dest/audition" "$folder/$dest/"
    cat > "$folder/project.godot" <<'GODOT'
config_version=5
[application]
config/name="Shearjaw"
config/features=PackedStringArray("4.7", "Forward Plus")
[display]
window/size/viewport_width=1600
window/size/viewport_height=900
GODOT
    cat > "$folder/View Shearjaw.command" <<'LAUNCH'
#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
if [ -z "${GODOT:-}" ]; then
    GODOT=$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)
fi
exec "$GODOT" --path "$PWD" --script docs/art/shearjaw/inspect.gd
LAUNCH
    chmod +x "$folder/View Shearjaw.command"
    cat > "$folder/Read me.txt" <<'NOTE'
SHEARJAW    /    Verdant Hold

With Godot 4.7.2 on macOS, open View Shearjaw.command.
On other desktops, run this command here with the Godot executable.

godot --path . --script docs/art/shearjaw/inspect.gd

Select Ambush and turn on Sound to hear the sprint, launch and landing.
Drag to orbit, scroll to zoom and right-drag to pan. Use Space to pause.
Left and Right step through the pose. T spins the model. M toggles sound.
D cycles material views. H hides the controls. Escape closes the viewer.
NOTE
}

# Bake in an isolated copy. Never replace the working model, another take,
# or the artist's input file. Compare the reloaded rig with Blender before use.
bake_take() (
    local input=${1:?Pass the path to an edited Shearjaw control rig} folder
    test -s "$input" || { echo "No such control rig $input" >&2; exit 2; }
    folder=$(mktemp -d "$PWD/$dest/take-XXXXXX")
    echo "Take folder $folder"
    if [ ! -s "$dest/audition/Idle.wav" ]; then sound; fi
    viewer_project "$folder"
    cp "$src/package.gd" "$src/package.gd.uid" "$folder/$src/"
    blender -b --disable-autoexec "$input" --python-exit-code 1 -P "$src/controls.py" -- --bake "$folder/$dest"
    engine --name=take --timeout=360 --expect='SHEARJAW OK' --expect='poses from Blender' -- \
        --path "$folder" --headless --script "$src/package.gd" -- --take
    engine --name=take-viewer --timeout=60 --expect='SHEARJAW VIEWER OK' -- \
        --headless --path "$folder" --fixed-fps 60 --script "$src/inspect.gd" -- --test
    echo "Open $folder/View Shearjaw.command"
)

kit() (
    local scratch folder tod name=Shearjaw-kit
    scratch=$(mktemp -d "$PWD/$dest/export-XXXXXX")
    trap 'rm -rf "$scratch"' EXIT
    folder="$scratch/Shearjaw"
    viewer_project "$folder"
    cp "$dest/Shearjaw.scn" "$folder/$dest/"
    if [ "${1:-}" = --viewer ]; then
        name=Shearjaw-viewer
    else
        mkdir -p "$folder/Films" "$folder/Stills" "$folder/$dest/maps" "$folder/tools/ci"
        cp tools/ci/godot_run.sh "$folder/tools/ci/"
        cp tools/godot.py tools/gpu.py "$folder/tools/"
        touch "$folder/Films/.gdignore" "$folder/Stills/.gdignore"
        cp "$src/review.html" "$folder/Review.html"
        # Keep a local copy that points directly at the working renders.
        sed -e 's|Stills/godot-\([a-z]*\).png|field/\1/close.png|g' -e 's|Films/||g' -e 's|Stills/||g' \
            "$src/review.html" > "$dest/Review.html"
        cp "$dest"/{reel,encounter,pounce,turntable}.mp4 "$folder/Films/"
        cp "$dest/ambush.wav" "$folder/Films/"
        cp "$dest"/{portrait,flight,face,stalk,touchdown,front,profile,back,mouth,neutral}.png "$folder/Stills/"
        for tod in day dusk night; do
            cp "$dest/field/$tod/close.png" "$folder/Stills/godot-$tod.png"
        done
        cp "$dest"/Shearjaw.{glb,blend} "$dest/Shearjaw-controls.blend" "$folder/$dest/"
        cp "$dest"/maps/{albedo,normal,orm}.png "$folder/$dest/maps/"
        cp -R "$dest/sfx" "$folder/$dest/"
        mkdir -p "$folder/docs/art/thorn"
        cp docs/art/thorn/pigments.h "$folder/docs/art/thorn/"
        cp "$src"/*.{gd,gd.uid,sh,py,cpp,md,png} "$folder/$src/"
        cp scripts/shearjaw/*.{gd,gd.uid} "$folder/scripts/shearjaw/"
        cat >> "$folder/Read me.txt" <<'NOTE'

Open Review.html to watch all four films and inspect the stills offline.
Choose 360° and drag to turn the creature. Use the arrow keys to step.
Choose Pounce to compare both cameras. Select a beat to pause there
or step through the action with Left and Right. The clock shows time
in the original two-second jump, including during the slow replay.
Films contains the cinematic, Godot fight, pounce study and full rotation.
The file ambush.wav is the 24-bit stereo mix for reel.mp4.
Stills contains the full-resolution jungle and studio renders. The three
godot images show the same pose under day, dusk and night lighting in game.
Use build/shearjaw/Shearjaw-controls.blend for hands, feet and facial posing.
Shearjaw.blend contains the original deform skeleton and sampled actions.
The GLB, Godot scene, texture maps and audio are in the same folder.

To bake a new take, save your edits to a separate Blender file and use
the bake command in docs/art/shearjaw/README.md from this folder.
The live fight and the jungle set require the Verdant Hold checkout.
NOTE
    fi
    engine --name=standalone --timeout=60 --expect='SHEARJAW VIEWER OK' -- \
        --headless --path "$folder" --fixed-fps 60 --script "$src/inspect.gd" -- --test
    (cd "$scratch" && zip -1qr "$name.zip" Shearjaw -x 'Shearjaw/.godot/*')
    unzip -tqq "$scratch/$name.zip"
    mv "$scratch/$name.zip" "$dest/$name.zip"
    if [ -f scripts/main.gd ]; then
        # Finder shortcuts for the installed checkout. Keep the game out
        # of the standalone archive, which has its own viewer launcher.
        for mode in View Fight; do
            local option=--inspect
            if [ "$mode" = Fight ]; then option=--duel; fi
            cat > "$dest/$mode Shearjaw.command" <<LAUNCH
#!/usr/bin/env bash
set -eu
cd "\$(dirname "\$0")/../.."
exec bash $src/play.sh $option "\$@"
LAUNCH
            chmod +x "$dest/$mode Shearjaw.command"
        done
    fi
    echo "Verified $dest/$name.zip"
)

stage=${1:-all}
if [ "$#" -gt 0 ]; then shift; fi
case "$stage" in
    all)
        build_model
        audit_model
        controls
        package_model --compare
        sound
        smoke
        field
        capture
        render stills
        render studio
        render study
        cut_study
        render turntable
        cut_turntable
        render film
        cut_film
        kit
        ;;
    model) build_model "$@"; audit_model; controls; package_model --compare ;;
    controls) controls ;;
    bake) bake_take "$@" ;;
    package) package_model "$@" ;;
    audio) sound ;;
    audit) audit_model ;;
    game) game_model ;;
    smoke) smoke ;;
    field) field ;;
    encounter) capture ;;
    proof|stills|poses|studio|angles) render "$stage" "$@" ;;
    film) render film "$@"; cut_film ;;
    study) render study "$@"; cut_study ;;
    turntable) render turntable "$@"; cut_turntable ;;
    cut) cut_film ;;
    cut-study) cut_study ;;
    cut-turntable) cut_turntable ;;
    kit) kit "$@" ;;
    *) echo "Use all, model, controls, bake, package, game, audio, audit, smoke, field, encounter, proof, stills, poses, studio, angles, film, study, turntable, cut, cut-study, cut-turntable or kit." >&2; exit 2 ;;
esac
