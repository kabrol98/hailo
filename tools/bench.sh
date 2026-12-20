#!/usr/bin/env bash
# Benchmark the game with tools/bench/bench.gd and write build/bench/<label>.json.
#
# Usage:
#   tools/bench.sh <views|bot|restart|fp> [options] [-- extra game / bench args]
#
# Options:
#   --label=L        output name: build/bench/L.json (default: mode-level-preset-tod-sN-<sha>)
#   --level=ID       level id from scripts/levels.gd (default jungle)
#   --preset=P       low|medium|high|ultra (default ultra)
#   --tod=T          day|dusk|night (default day)
#   --screen=N       display to run fullscreen on (default 0; on the dev Mac 0 = 4K, 1 = 3440x1440)
#   --repeat=N       runs to aggregate (default 3; fp: 1)
#   --ref=REF        bench a frozen `git worktree add --detach` checkout of REF in
#                    build/bench/trees/<sha> (made once, then reused)
#   --freeze         bench a frozen copy of the working tree, uncommitted edits
#                    included, in build/bench/trees/wt (so you can keep editing)
#   --cold           fresh user dir (empty shader cache) for every run
#   --windowed       don't go fullscreen (debugging only: windowed frame times
#                    are capped at the display refresh)
#   --timeout=S      per-run limit in seconds (default 300)
#   --lock-wait=S    how long to wait for the GPU lock / other Godot renders (default 900)
#
# Everything after `--` goes to the game: game flags (--set=k:v,...,
# --exp=a,b, --only=v1,v2, --wave=N, --materials=procedural) and bench flags
# (--bench-frames=N, --bench-secs=S, --bench-warm=S, ...). See the header of
# tools/bench/bench.gd for the full list.
#
# Each windowed run holds a cross-process GPU lock (an atomic mkdir of
# /tmp/hailo-gpu.lock; a lock whose owner PID is gone is taken over) and then
# waits for any other Godot game window to exit, since another render on the
# GPU skews frame times. Runs use an isolated HOME under build/bench/home, so
# the user's settings and other agents' runs never leak in. The first run in a
# new user dir is preceded by an untimed warm-up run (shader / pipeline cache).
#
# Examples:
#   tools/bench.sh views --level=desert --repeat=3 -- --bench-frames=100
#   tools/bench.sh views --ref=origin/main --label=base
#   tools/bench.sh views --freeze --label=try -- --exp=softmed
#   tools/bench_compare.py build/bench/base.json build/bench/try.json
#   tools/bench.sh fp --level=desert --ref=origin/main --label=fp-base
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
[ -x "$GODOT" ] || GODOT="$(command -v godot || true)"
[ -n "$GODOT" ] || { echo "bench.sh: Godot not found (set GODOT=)" >&2; exit 2; }
LOCK="${BENCH_GPU_LOCK:-/tmp/hailo-gpu.lock}"

die() { echo "bench.sh: $*" >&2; exit 1; }

mode="${1:-}"
case "$mode" in
	views|bot|restart|fp) shift ;;
	-h|--help|"") sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
	*) die "unknown mode '$mode' (views|bot|restart|fp)" ;;
esac

label="" level="jungle" preset="ultra" tod="day" screen=0 repeat="" ref="" freeze=0
cold=0 windowed=0 limit=300 lock_wait=900
extra=()
while [ $# -gt 0 ]; do
	case "$1" in
		--label=*) label="${1#*=}" ;;
		--level=*) level="${1#*=}" ;;
		--preset=*) preset="${1#*=}" ;;
		--tod=*) tod="${1#*=}" ;;
		--screen=*) screen="${1#*=}" ;;
		--repeat=*) repeat="${1#*=}" ;;
		--ref=*) ref="${1#*=}" ;;
		--freeze) freeze=1 ;;
		--cold) cold=1 ;;
		--windowed) windowed=1 ;;
		--timeout=*) limit="${1#*=}" ;;
		--lock-wait=*) lock_wait="${1#*=}" ;;
		--) shift; extra=("$@"); break ;;
		*) die "unknown option $1 (game args go after --)" ;;
	esac
	shift
done
[ -n "$ref" ] && [ "$freeze" = 1 ] && die "--ref and --freeze are exclusive"
if [ -z "$repeat" ]; then
	if [ "$mode" = fp ]; then repeat=1; else repeat=3; fi
fi

timeout_bin=""
for t in gtimeout timeout; do
	if grep -q GNU <<< "$("$t" --version 2>/dev/null)"; then timeout_bin=$t; break; fi
done
[ -n "$timeout_bin" ] || die "needs GNU timeout (brew install coreutils for gtimeout)"

mkdir -p "$ROOT/build/bench/trees" "$ROOT/build/bench/home"
touch "$ROOT/build/.gdignore"   # keep Godot from importing build/ (and the trees in it)

# --------------------------------------------------------------- project to bench

godot_quiet() {   # godot_quiet <home> <log> <args...>: bounded run, output to the log
	local home=$1 log=$2
	shift 2
	HOME="$home" "$timeout_bin" --kill-after=10 600 "$GODOT" "$@" > "$log" 2>&1
}

# Assets are not in git: clone them (APFS copy-on-write) from this checkout, or
# from the main checkout when this one has none.
clone_assets() {
	local dst=$1 src="$ROOT" d
	if [ ! -d "$src/assets/third_party" ]; then
		src="$(git -C "$ROOT" worktree list --porcelain | sed -n '1s/^worktree //p')"
	fi
	for d in third_party .cache; do
		if [ -d "$src/assets/$d" ] && [ ! -d "$dst/assets/$d" ]; then
			cp -c -R "$src/assets/$d" "$dst/assets/" 2>/dev/null || cp -R "$src/assets/$d" "$dst/assets/"
		fi
	done
}

import_tree() {   # import_tree <dir> <key>
	local dir=$1 key=$2
	echo "bench.sh: importing $dir"
	godot_quiet "$ROOT/build/bench/home/import-$key" "$ROOT/build/bench/trees/import-$key.log" --headless --path "$dir" --import \
		|| die "import of $dir failed, see build/bench/trees/import-$key.log"
}

proj="$ROOT"
if [ -n "$ref" ]; then
	sha="$(git -C "$ROOT" rev-parse --verify --quiet "$ref^{commit}")" || die "unknown ref $ref"
	proj="$ROOT/build/bench/trees/$sha"
	if [ ! -f "$proj/project.godot" ]; then
		git -C "$ROOT" worktree prune
		echo "bench.sh: creating frozen checkout of $ref ($sha)"
		git -C "$ROOT" worktree add --detach "$proj" "$sha" >/dev/null || die "git worktree add failed"
	fi
	clone_assets "$proj"
	# the same harness for both sides of a comparison (older refs may not have it)
	mkdir -p "$proj/tools/bench"
	for f in bench.gd bench.gd.uid bench.tscn; do
		cmp -s "$ROOT/tools/bench/$f" "$proj/tools/bench/$f" || cp "$ROOT/tools/bench/$f" "$proj/tools/bench/$f"
	done
	[ -f "$proj/.bench-imported" ] || { import_tree "$proj" "$sha" && touch "$proj/.bench-imported"; }
	tree_key="$sha"
	sha_label="$(git -C "$ROOT" rev-parse --short=10 "$sha")"
elif [ "$freeze" = 1 ]; then
	proj="$ROOT/build/bench/trees/wt"
	mkdir -p "$proj"
	echo "bench.sh: freezing the working tree into $proj"
	rsync -a --delete --exclude=/.git --exclude=/.godot --exclude=/build --exclude=/dist \
		--exclude=/assets/third_party --exclude=/assets/.cache --exclude=/.bench-imported "$ROOT/" "$proj/"
	clone_assets "$proj"
	import_tree "$proj" wt   # cheap when nothing changed; picks up new images / scripts
	tree_key="wt"
	sha_label="$(git -C "$ROOT" rev-parse --short=10 HEAD)"
	[ -n "$(git -C "$ROOT" status --porcelain)" ] && sha_label="$sha_label-dirty"
else
	tree_key="root"
	sha_label="$(git -C "$ROOT" rev-parse --short=10 HEAD)"
	[ -n "$(git -C "$ROOT" status --porcelain)" ] && sha_label="$sha_label-dirty"
	[ -d "$ROOT/.godot/imported" ] || import_tree "$ROOT" root
fi
[ -f "$proj/tools/bench/bench.tscn" ] || die "$proj has no tools/bench/bench.tscn"

[ -n "$label" ] || label="$mode-$level-$preset-$tod-s$screen-$sha_label"
case "$label" in */*|"") die "bad label '$label'" ;; esac
out="$ROOT/build/bench/$label.json"
rundir="$ROOT/build/bench/runs/$label"
rm -rf "$rundir"
mkdir -p "$rundir"

# --------------------------------------------------------------- GPU lock

have_lock=0
release_lock() {
	if [ "$have_lock" = 1 ] && [ "$(cat "$LOCK/pid" 2>/dev/null)" = "$$" ]; then
		rm -rf "$LOCK"
	fi
	have_lock=0
}
trap 'release_lock' EXIT
trap 'release_lock; exit 130' INT TERM

acquire_lock() {
	local start owner pid age
	start=$(date +%s)
	while ! mkdir "$LOCK" 2>/dev/null; do
		pid="$(cat "$LOCK/pid" 2>/dev/null || true)"
		if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
			echo "bench.sh: removing stale GPU lock (pid $pid is gone)"
			rm -rf "$LOCK"
			continue
		fi
		if [ -z "$pid" ]; then   # mid-creation, or a crashed owner before it wrote its pid
			age=$(( $(date +%s) - $(stat -f %m "$LOCK" 2>/dev/null || date +%s) ))
			if [ "$age" -gt 30 ]; then rm -rf "$LOCK"; continue; fi
		fi
		if [ $(( $(date +%s) - start )) -ge "$lock_wait" ]; then
			die "GPU lock $LOCK still held by pid $pid after ${lock_wait}s"
		fi
		if [ $(( ($(date +%s) - start) % 30 )) -eq 0 ]; then
			owner="$(cat "$LOCK/owner" 2>/dev/null || true)"
			echo "bench.sh: waiting for GPU lock (pid $pid: $owner)"
		fi
		sleep 2
	done
	echo "$$" > "$LOCK/pid"
	echo "bench.sh $mode $label ($ROOT)" > "$LOCK/owner"
	have_lock=1
}

# Godot processes drawing to a window, other than editors, imports and
# headless runs (tests, tools) that don't touch the GPU much.
other_renders() {
	ps -axo pid=,args= | awk '
		{ exe = $2; n = split(exe, p, "/"); b = p[n] }
		b != "Godot" && b != "godot" { next }
		/ --headless| --editor| -e( |$)| --import| --check-only| --doctool| --project-manager| -p( |$)/ { next }
		NF <= 2 { next }   # bare binary = project manager
		{ print }'
}

wait_idle() {   # sets $contended=1 when another render is still running at the deadline
	local start
	start=$(date +%s)
	contended=0
	while [ -n "$(other_renders)" ]; do
		if [ $(( $(date +%s) - start )) -ge "$lock_wait" ]; then
			echo "bench.sh: WARNING other Godot renders still running; timings may be skewed:" >&2
			other_renders | cut -c1-160 >&2
			contended=1
			return
		fi
		if [ $(( ($(date +%s) - start) % 30 )) -eq 0 ]; then
			echo "bench.sh: waiting for other Godot windows to exit:"
			other_renders | cut -c1-160
		fi
		sleep 2
	done
}

# --------------------------------------------------------------- runs

game_args=(--autotest --godmode --materials=hd "--preset=$preset" "--tod=$tod" "--level=$level"
	"--bench=$mode" "--bench-sha=$sha_label" "--bench-label=$label")
godot_args=(--path "$proj")
if [ "$mode" = fp ]; then
	godot_args+=(--headless)
else
	godot_args+=(--disable-vsync)
	game_args+=("--bench-screen=$screen")
	[ "$windowed" = 1 ] || game_args+=(--bench-fs)
fi
[ "$mode" = bot ] && game_args+=(--wave=4)

# Run one Godot process: run_one <name> <home> <out.json>. Sets $contended.
run_one() {
	local name=$1 home=$2 json=$3 log="$rundir/$1.log" code
	contended=0
	if [ "$mode" != fp ]; then
		acquire_lock
		wait_idle
	fi
	HOME="$home" "$timeout_bin" --kill-after=10 "$limit" "$GODOT" "${godot_args[@]}" res://tools/bench/bench.tscn -- \
		"${game_args[@]}" "--bench-out=$json" ${extra[@]+"${extra[@]}"} > "$log" 2>&1
	code=$?
	# a render that started while we ran (it didn't take the lock) is still up
	if [ "$mode" != fp ] && [ -n "$(other_renders)" ]; then
		echo "bench.sh: WARNING another Godot render overlapped $name; marked contended:" >&2
		other_renders | cut -c1-160 >&2
		contended=1
	fi
	release_lock
	if [ "$code" -eq 124 ] || [ "$code" -eq 137 ]; then
		echo "bench.sh: $name timed out after ${limit}s; log: $log" >&2
		return 1
	fi
	if [ "$code" -ne 0 ] || [ ! -s "$json" ] || grep -qE '^SCRIPT ERROR|Parse Error|BENCH FATAL' "$log"; then
		echo "bench.sh: $name failed (exit $code); log: $log" >&2
		grep -E 'ERROR|FATAL|at: ' "$log" | head -15 >&2
		return 1
	fi
	# engine errors that didn't stop the run: report, keep the result
	grep -E '^(SHADER |USER )?ERROR:' "$log" | grep -vF 'Parameter "m" is null' | sort | uniq -c | head -5 \
		| sed "s/^/bench.sh: $name logged: /" >&2
	return 0
}

if [ "$mode" = fp ] || [ "$cold" = 1 ]; then
	home_base=""
else
	home="$ROOT/build/bench/home/$tree_key"
	if [ ! -d "$home" ]; then
		mkdir -p "$home"
		echo "bench.sh: new user dir, untimed warm-up run first (fills the shader cache)"
		run_one warmup "$home" "$rundir/warmup.json" || exit 1
	fi
	home_base="$home"
fi

echo "bench.sh: $mode $label: level=$level preset=$preset tod=$tod screen=$screen repeat=$repeat sha=$sha_label${ref:+ ref=$ref}"
runs=()
for i in $(seq 1 "$repeat"); do
	if [ -n "$home_base" ]; then
		home="$home_base"
	else
		home="$ROOT/build/bench/home/tmp-$$-$i"
		rm -rf "$home"
		mkdir -p "$home"
	fi
	json="$rundir/run$i.json"
	run_one "run$i" "$home" "$json" || exit 1
	[ -z "$home_base" ] && rm -rf "$home"
	[ "$contended" = 1 ] && touch "$rundir/run$i.contended"
	grep -E '^BENCH (view|fp|restart)' "$rundir/run$i.log" | sed "s/^/  [$i] /" | cut -c1-160
	runs+=("$json")
done

python3 -I "$ROOT/tools/bench/aggregate.py" "$out" "${runs[@]}" || die "aggregate failed"
echo "bench.sh: wrote ${out#"$ROOT"/}"
