#!/usr/bin/env bash
# Run the local preview in its own user directory, outside the player's save.
set -euo pipefail
cd "$(dirname "$0")/../../.."
src=docs/art/shearjaw
dest=build/shearjaw
export GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
mode=inspect
tod=day
for arg in "$@"; do
    case "$arg" in
        --inspect) mode=inspect ;;
        --duel) mode=duel ;;
        --wave=10) mode=swarm ;;
        --tod=day|--tod=dusk|--tod=night) tod=${arg#*=} ;;
        *) echo "Usage: $0 [--inspect | --duel | --wave=10] [--tod=day|dusk|night]" >&2; exit 2 ;;
    esac
done
if [ "$mode" = swarm ]; then
    # Run the ordinary game using only the checked-in art.
    export HOME="$PWD/$dest/swarm-home"
    mkdir -p "$HOME"
    exec "$GODOT" -- --deploy --level=jungle --difficulty=nightmare --wave=10 --wave-stats --models=kit --preset=medium "--tod=$tod"
fi
if [ ! -s "$dest/Shearjaw.scn" ]; then
    bash "$src/reel.sh" model
fi
if [ ! -s "$dest/sfx/clack.wav" ] || [ ! -s "$dest/audition/Ambush.wav" ]; then
    bash "$src/reel.sh" audio
fi
export HOME="$PWD/$dest/${mode}-home"
mkdir -p "$HOME"
if [ "$mode" = duel ]; then
    exec "$GODOT" --script "$src/field.gd" -- --duel --level=jungle --materials=hd --preset=ultra "--tod=$tod"
fi
exec "$GODOT" --script "$src/inspect.gd"
