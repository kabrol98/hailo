#!/usr/bin/env bash
# Make a fresh checkout or git worktree ready to run and test in a few seconds:
#   1. third-party assets: cloned from the main checkout when it has them
#      (`cp -c` = APFS copy-on-write clone, instant and no extra disk), else
#      downloaded with tools/fetch_assets.py
#   2. `godot --headless --import` (~6 s cold on an M-series Mac)
#
# Never symlink assets/third_party to the main checkout: an import in the
# worktree then rewrites .import files under the main checkout, which may have
# the editor open on it.
#
# Usage: tools/setup_worktree.sh        (GODOT=/path/to/godot to override)
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

if [ -z "${GODOT:-}" ]; then
	if command -v godot >/dev/null 2>&1; then GODOT=$(command -v godot)
	else GODOT=/Applications/Godot.app/Contents/MacOS/Godot
	fi
fi

main=$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')

clone_dir() {  # clone_dir <relative dir>
	local d=$1
	if [ -d "$d" ] && [ -n "$(ls -A "$d" 2>/dev/null)" ]; then
		echo "[ok]   $d already present"
		return 0
	fi
	if [ -n "$main" ] && [ "$main" != "$PWD" ] && [ -d "$main/$d" ]; then
		mkdir -p "$(dirname "$d")"
		if cp -c -R "$main/$d" "$(dirname "$d")/" 2>/dev/null || cp -R "$main/$d" "$(dirname "$d")/"; then
			echo "[copy] $d from $main"
			return 0
		fi
	fi
	return 1
}

clone_dir assets/.cache || true
clone_dir assets/third_party || true
# fills in anything missing (packs added since the main checkout last fetched)
python3 tools/fetch_assets.py | grep -v 'already present' || true

if [ ! -x "$GODOT" ] && ! command -v "$GODOT" >/dev/null 2>&1; then
	echo "Godot not found ($GODOT); skipping the import. Set GODOT=... and rerun." >&2
	exit 0
fi
echo "Importing with $GODOT ..."
start=$(date +%s)
"$GODOT" --headless --import > build-import.log 2>&1
code=$?
if grep -E '^(SCRIPT |SHADER )?ERROR:' build-import.log | grep -vF 'Parameter "m" is null' | head -10 | grep .; then
	echo "Import logged errors (full log: build-import.log)" >&2
fi
echo "Import finished in $(( $(date +%s) - start ))s (exit $code)"
rm -f build-import.log

changed=$(git status --porcelain -- '*.uid' '*.import' 2>/dev/null)
if [ -n "$changed" ]; then
	echo "Note: the import created or changed these tracked-or-trackable files; commit the ones that belong to your change:"
	echo "$changed"
fi
