#!/usr/bin/env bash
# Parse and type-check GDScript files, including ones the test runs never load
# and new ones git doesn't track yet. ~3 s for the whole project.
#
# Usage: tools/ci/check_scripts.sh [file.gd]...   (default: every one)
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1

if [ $# -gt 0 ]; then
	files=("$@")
else
	files=()
	while IFS= read -r f; do
		[ -f "$f" ] && files+=("$f")
	done < <(git ls-files --cached --others --exclude-standard '*.gd')
fi
exec python3 tools/godot.py --name=scripts --timeout=300 --quiet --expect='SCRIPTS CHECKED: ' -- \
	--headless --script res://tools/ci/check_scripts.gd -- "${files[@]}"
