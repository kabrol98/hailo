#!/usr/bin/env bash
# Parse and type-check every GDScript file in the project, including ones the
# test runs never load. Godot's --check-only exits 0 even on a parse error, so
# the output is checked instead.
#
# Usage: tools/ci/check_scripts.sh   (GODOT=/path/to/godot to override)
set -uo pipefail

GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/../.." || exit 1

fail=0
n=0
while IFS= read -r f; do
	n=$((n + 1))
	out=$("$GODOT" --headless --check-only --script "res://$f" 2>&1)
	if printf '%s\n' "$out" | grep -qE '^(SCRIPT |USER )?ERROR:|Parse Error'; then
		fail=1
		echo "✗ $f"
		printf '%s\n' "$out" | grep -E 'ERROR|at: ' | sed 's/^/    /'
		if [ -n "${GITHUB_ACTIONS:-}" ]; then
			msg=$(printf '%s\n' "$out" | grep -m1 -E 'ERROR' | sed 's/^[A-Z ]*ERROR: //')
			line=$(printf '%s\n' "$out" | grep -m1 -oE "res://$f:[0-9]+" | sed 's/.*://')
			echo "::error file=$f,line=${line:-1}::$msg"
		fi
	else
		echo "✓ $f"
	fi
done < <(git ls-files '*.gd')

echo "$n scripts checked"
exit $fail
