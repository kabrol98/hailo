#!/usr/bin/env bash
# Export the Apple Silicon macOS app and check the result:
# the bundle, the game data, an ad-hoc code signature and a thin arm64 binary.
#
# Usage: tools/ci/export_macos.sh <universal macos.zip template> <output zip>
# Needs GODOT (or godot on PATH) and python3. Run from the repo root.
set -euo pipefail

GODOT="${GODOT:-godot}"
template="$1"
out="$2"

# Godot ships universal (Intel + Apple Silicon) templates; cut out the arm64
# slice so the app is Apple Silicon-only and half the size.
mkdir -p build/templates && touch build/.gdignore
python3 tools/make_arm64_template.py "$template" build/templates/macos_arm64.zip

mkdir -p "$(dirname "$out")"
rm -f "$out"
tools/ci/godot_run.sh --name=export --timeout=1800 -- --headless --export-release "macOS" "$out"

err() { echo "::error::$1"; exit 1; }
test -s "$out" || err "Export produced no file"
listing=$(unzip -l "$out")
grep -q "Verdant Hold.app/Contents/MacOS/" <<<"$listing" || err "App bundle missing from zip"
grep -q "Contents/_CodeSignature/CodeResources" <<<"$listing" || err "App is not code-signed"
grep -q "Contents/Resources/Verdant Hold.pck" <<<"$listing" || err "Game data (.pck) missing"

# Exercise the exported models and animations even on a Linux builder. Run
# outside the checkout so a loose source file can't mask a missing resource.
check=$(mktemp -d "$PWD/build/check-export.XXXXXXXX")
trap 'rm -rf "$check"' EXIT
unzip -p "$out" "Verdant Hold.app/Contents/Resources/Verdant Hold.pck" >"$check/game.pck"
HOME="$check" tools/ci/godot_run.sh --name=export-guide --timeout=180 --expect="FIELD GUIDE OK" -- \
    --headless --audio-driver Dummy --quit-after 180 --path "$check" --main-pack "$check/game.pck" -- --thorn-guide --test

# The executable must be a thin arm64 Mach-O carrying a code signature.
bin="$check/Verdant Hold"
unzip -p "$out" "Verdant Hold.app/Contents/MacOS/Verdant Hold" > "$bin"
python3 - "$bin" <<'PY'
import struct, sys
d = open(sys.argv[1], "rb").read()
magic, cpu, _, _, ncmds = struct.unpack("<IiiII", d[:20])
assert magic == 0xFEEDFACF and cpu == 0x0100000C, "executable is not thin arm64"
off, cmds = 32, []
for _ in range(ncmds):
    c, sz = struct.unpack("<II", d[off:off + 8]); cmds.append(c); off += sz
assert 0x1D in cmds, "executable has no code signature"
print("arm64 Mach-O, signed (ad-hoc)")
PY

ls -la "$out"
sum=$(command -v sha256sum || echo "shasum -a 256")
(cd "$(dirname "$out")" && $sum "$(basename "$out")" > "$(basename "$out").sha256" && cat "$(basename "$out").sha256")
