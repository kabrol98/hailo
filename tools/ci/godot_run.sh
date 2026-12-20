#!/usr/bin/env bash
# Run Godot, keep its log, and fail on anything that looks broken.
#
# Godot exits 0 even when a script throws, a shader fails to compile or a
# resource is missing, so the exit code alone proves little. This wrapper also
# fails when the log has an error line (SCRIPT ERROR, SHADER ERROR, ERROR: ...)
# that isn't in the allow-list below, when the run times out, or when an
# expected line never shows up.
#
# Usage:
#   tools/ci/godot_run.sh [--name=N] [--timeout=SECS] [--expect=REGEX]... -- <godot args>
#
# Env:
#   GODOT     Godot binary (default: godot)
#   LOG_DIR   where to write <name>.log (default: build/ci-logs)
#
# Example:
#   tools/ci/godot_run.sh --name=weapontest -- --headless -- --weapontest
set -uo pipefail

GODOT="${GODOT:-godot}"
LOG_DIR="${LOG_DIR:-build/ci-logs}"
name="godot"
limit=600
expects=()

while [ $# -gt 0 ]; do
	case "$1" in
		--name=*) name="${1#*=}" ;;
		--timeout=*) limit="${1#*=}" ;;
		--expect=*) expects+=("${1#*=}") ;;
		--) shift; break ;;
		*) echo "godot_run.sh: unknown option $1 (put Godot's args after --)" >&2; exit 2 ;;
	esac
	shift
done

# Known engine noise that isn't a bug in this project. Keep it short and specific.
ALLOWED='Parameter "m" is null'
# Lines that mean something went wrong. Navmesh edge errors are a WARNING, but
# every level syncs without them since the bulwark map takes its merge cell
# scale from the project settings (arena._bake_nav()), so one now means a
# broken navigation map setup.
BAD='^(SCRIPT |SHADER |USER )?ERROR:|Program crashed|Parse Error|^WARNING: Navigation (region|map) synchronization had [0-9]+ edge error'

mkdir -p "$LOG_DIR"
[ -d build ] && touch build/.gdignore
log="$LOG_DIR/$name.log"
gha() { [ -n "${GITHUB_ACTIONS:-}" ]; }

gha && echo "::group::$name: $GODOT $*"
echo "\$ $GODOT $*"
start=$(date +%s)
# GNU timeout only (gtimeout on a Mac with coreutils); without it, no limit.
timeout_bin=""
for t in timeout gtimeout; do
	if grep -q GNU <<< "$("$t" --version 2>/dev/null)"; then timeout_bin=$t; break; fi
done
if [ -n "$timeout_bin" ]; then
	"$timeout_bin" --kill-after=15 "$limit" "$GODOT" "$@" 2>&1 | tee "$log"
	code=${PIPESTATUS[0]}
else
	"$GODOT" "$@" 2>&1 | tee "$log"
	code=${PIPESTATUS[0]}
fi
gha && echo "::endgroup::"

fail=0
err() {
	fail=1
	if gha; then echo "::error title=$name::$1"; else echo "FAIL [$name] $1" >&2; fi
}

if [ "$code" -eq 124 ] || [ "$code" -eq 137 ]; then
	err "timed out after ${limit}s"
elif [ "$code" -ne 0 ]; then
	err "Godot exited with code $code"
fi

# Error lines, minus the allow-list. Show each distinct one once, with a count.
bad_lines=$(grep -E "$BAD" "$log" | grep -vF "$ALLOWED" || true)
if [ -n "$bad_lines" ]; then
	while IFS= read -r line; do
		err "$line"
	done < <(printf '%s\n' "$bad_lines" | sort | uniq -c | sort -rn | head -20 | sed 's/^ *//')
fi

# Test suites print one FAIL line per failed check.
while IFS= read -r line; do
	err "$line"
done < <(grep -E '^FAIL ' "$log" || true)

for re in ${expects[@]+"${expects[@]}"}; do
	grep -qE "$re" "$log" || err "expected output matching /$re/ never appeared"
done

passes=$(grep -cE '^PASS ' "$log" || true)
summary="$name: $([ $fail -eq 0 ] && echo ok || echo FAILED) in $(( $(date +%s) - start ))s"
[ "$passes" -gt 0 ] && summary="$summary, $passes checks passed"
echo "$summary"
if gha && [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
	echo "- $([ $fail -eq 0 ] && echo ✅ || echo ❌) $summary" >> "$GITHUB_STEP_SUMMARY"
fi
exit $fail
