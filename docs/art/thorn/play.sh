#!/usr/bin/env bash
# Run from the worktree, or alongside the exported application on macOS.
set -euo pipefail
cd "$(dirname "$0")"
if [ -x "Verdant Hold.app/Contents/MacOS/Verdant Hold" ]; then
    engine="$PWD/Verdant Hold.app/Contents/MacOS/Verdant Hold"
    profiles="$PWD/Profiles"
else
    cd ../../..
    engine="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
    profiles="$PWD/build/thorn/profiles"
fi

action="${1:-guide}"
if [ "$#" -gt 0 ]; then shift; fi
if [ "$action" = hunt ]; then
    printf '\n%s\n' 'VERDANT HOLD   /   APEX PRACTICE'
    printf '%s\n' '1   Brood Mother   ·   Jungle' '2   Rime           ·   Frost' \
        '3   Lancer Spire   ·   Desert' '4   The Spine      ·   Meridian' '5   Thorn Colossus ·   The Hulk'
    printf '\nChoose 1–5 and press Return. Enter Q to quit. '
    IFS= read -r choice
    case "$choice" in
        1) action=jungle ;;
        2) action=frost ;;
        3) action=desert ;;
        4) action=meridian ;;
        5) action=hulk ;;
        *) exit 0 ;;
    esac
fi
case "$action" in
    guide|range|jungle|frost|desert|meridian|hulk|wave|high) ;;
    *) echo "Usage: $0 [guide|range|hunt|jungle|frost|desert|meridian|hulk|wave|high]" >&2; exit 2 ;;
esac

# Keep every practice profile apart from the player's own saves and scores.
export HOME="$profiles/$action"
mkdir -p "$HOME"
if [ "$action" = guide ]; then
    exec "$engine" -- --thorn-guide "$@"
fi

# Seed each profile once so changes in Settings stick. Keep the High
# comparison consistent across chips with different recommended presets.
data="$HOME/Library/Application Support/Godot/app_userdata/Verdant Hold"
if [ "$action" = high ] && [ ! -e "$data/settings.cfg" ]; then
    mkdir -p "$data"
    printf '[settings]\n\npreset="high"\n' >"$data/settings.cfg"
elif [ ! -e "$data/settings.cfg" ]; then
    mkdir -p "$data"
    cat >"$data/settings.cfg" <<'GODOT'
[settings]

preset="custom"
shadows=1
fine_detail=false
ssao=true
ssil=false
ssr=false
sdfgi=false
volumetric_fog=true
vol_fog_quality=0
glow=true
grass_density=1.0
wind=true
decals=true
pixel_limit=2985984
render_scale=0.9
upscaler=1
aa=5
GODOT
fi
case "$action" in
    wave|high)
        exec "$engine" -- --deploy --wave=10 --wave-stats --level=jungle --difficulty=nightmare --models=kit "$@" ;;
    range)
        exec "$engine" -- --thorn-practice --deploy --level=jungle --models=kit "$@" ;;
    *)
        at=apex
        if [ "$action" = hulk ]; then at=landing; fi
        exec "$engine" -- --thorn-practice --deploy --models=kit "--zone=$action" "--at=$at" "$@" ;;
esac
