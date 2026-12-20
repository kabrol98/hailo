#!/usr/bin/env bash
# Run the project's test suites the same way CI does, in parallel, and print
# one summary. Every Godot run goes through tools/ci/godot_run.sh, so a run
# fails on a FAIL line, an error in the log, a timeout or a missing DONE line.
#
# Usage:
#   tools/test.sh [quick|full] [--level=<id>[,<id>]] [--only=<regex>] [-j N] [--list]
#
#   quick (default)  script check, weapontest, padtest, audiotest, thorntest, shearjawtest, rostertest, apexarttest, fieldguide, practice, gamerules, stucktest, and per level:
#                    navtest, leveltest (when tests/leveltest.gd exists) and a
#                    bot run from wave 3 (bulwarks and lancers); per campaign
#                    zone: zonetest, awaretest, elitetest, objtest, savetest, progtest, fieldtest, flytest, apextest,
#                    eventtest and bot runs at its hive, through its holdout and from the
#                    start (campaign-bot). About 40 s on an M-series Mac.
#   full             quick + per level: a nightmare late-wave run and an easy
#                    night run, and longer bot runs; per zone the whole loop
#                    by day, from the first dusk and through a night of events.
#   --level=a,b      only these levels (default: every id in Levels.ORDER)
#   --only=REGEX     only jobs whose name matches (e.g. --only=navtest)
#   -j N             parallel Godot processes (default 4)
#   --shard=I/N      only every Nth job, starting at the Ith (CI splits the
#                    full suite over N runners this way; the script check
#                    runs in shard 1)
#   --list           print the jobs and exit
#
# Env: GODOT (binary; default: `godot` on PATH, else /Applications/Godot.app),
#      LOG_DIR (default build/test-logs).
#
# Bot runs use `--fixed-fps 60`: each frame advances exactly 1/60 s of game
# time and headless frames aren't paced, so 120 game-seconds take ~6 s.
# Each Godot process gets its own throwaway HOME, so tests never touch your
# saved settings / best scores and parallel runs don't share a user dir.
#
# Bash 3.2 compatible (macOS /bin/bash).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
ROOT=$PWD

if [ -z "${GODOT:-}" ]; then
	if command -v godot >/dev/null 2>&1; then GODOT=$(command -v godot)
	elif [ -x /Applications/Godot.app/Contents/MacOS/Godot ]; then GODOT=/Applications/Godot.app/Contents/MacOS/Godot
	else echo "test.sh: no Godot found; set GODOT=/path/to/godot" >&2; exit 2
	fi
fi
export GODOT
LOG_DIR="${LOG_DIR:-build/test-logs}"
export LOG_DIR

# --- one job (called back through xargs) -----------------------------------
if [ "${1:-}" = "--job" ]; then
	# $2 = line number in the job spec file $3:
	#   name <TAB> timeout <TAB> expect regex <TAB> godot args (space separated)
	IFS=$'\t' read -r name limit expect args <<EOF
$(sed -n "${2}p" "$3")
EOF
	home="$ROOT/build/test-home/$name"
	mkdir -p "$home"
	# shellcheck disable=SC2086  # godot args are a space-separated list on purpose
	HOME="$home" tools/ci/godot_run.sh --name="$name" --timeout="$limit" --expect="$expect" -- $args \
		> "$LOG_DIR/$name.out" 2>&1
	code=$?
	# bot runs: an enemy that stopped getting anywhere (STUCK) or a wave nobody
	# died in for 90 s (STALL) fails the job (scripts/stuck_watch.gd); both
	# usually mean geometry an enemy wedges on or a navmesh island
	stuck=$(sed -n 's/^AUTOTEST DONE:.* stuck=\([0-9]*\).*/\1/p' "$LOG_DIR/$name.log" 2>/dev/null | tail -1)
	stalls=$(sed -n 's/^AUTOTEST DONE:.* stalls=\([0-9]*\).*/\1/p' "$LOG_DIR/$name.log" 2>/dev/null | tail -1)
	last=$(tail -1 "$LOG_DIR/$name.out")
	if [ "${stuck:-0}" != 0 ] || [ "${stalls:-0}" != 0 ]; then
		code=1
		last="FAIL $name: ${stuck:-0} stuck enemies, ${stalls:-0} stalled waves (see STUCK / STALL lines)"
		[ -n "${GITHUB_ACTIONS:-}" ] && echo "::error title=$name::${stuck:-0} stuck enemies, ${stalls:-0} stalled waves" >> "$LOG_DIR/$name.out"
		{ echo "$last"; grep -E '^(STUCK|STALL)' "$LOG_DIR/$name.log" | head -8; } >> "$LOG_DIR/$name.out"
	fi
	echo "$code" > "$LOG_DIR/$name.rc"
	echo "  $([ $code -eq 0 ] && echo '✓' || echo '✗') $last"
	exit 0
fi

suite=quick
levels=""
only=""
shard=""
jobs=4
list=0
while [ $# -gt 0 ]; do
	case "$1" in
		quick|full) suite=$1 ;;
		--level=*) levels=$(echo "${1#*=}" | tr ',' ' ') ;;
		--only=*) only=${1#*=} ;;
		--shard=*) shard=${1#*=} ;;
		-j) shift; jobs=$1 ;;
		-j*) jobs=${1#-j} ;;
		--list) list=1 ;;
		-h|--help) sed -n '2,27p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
		*) echo "test.sh: unknown argument $1 (see --help)" >&2; exit 2 ;;
	esac
	shift
done
if [ -z "$levels" ]; then
	levels=$(sed -n 's/^const ORDER := \[\(.*\)\]/\1/p' scripts/levels.gd | tr -d '"' | tr ',' ' ')
fi
[ -n "$levels" ] || { echo "test.sh: couldn't read Levels.ORDER from scripts/levels.gd" >&2; exit 2; }

# --- job list: name <TAB> timeout <TAB> expect <TAB> godot args -------------
spec=$(mktemp "${TMPDIR:-/tmp}/hailo-tests.XXXXXX")
trap 'rm -f "$spec"' EXIT
add() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$spec"; }

BOT='--headless --fixed-fps 60 --audio-driver Dummy --'
add weapontest 300 'WEAPONTEST DONE: 0 failure' '--headless -- --weapontest'
add padtest 300 'PADTEST DONE: 0 failure' '--headless -- --padtest'
add audiotest 120 'AUDIOTEST DONE: 0 failure' '--headless --audio-driver Dummy -- --test=audiotest --zone=jungle --at=landing'
add thorntest 120 'THORNTEST DONE: 0 failure' '--headless --audio-driver Dummy -- --test=thorntest'
add shearjawtest 120 'SHEARJAWTEST DONE: 0 failure' "$BOT --test=shearjawtest --level=jungle --difficulty=nightmare --deploy --wave=10"
add shearjawtest-procedural 120 'SHEARJAWTEST DONE: 0 failure' "$BOT --test=shearjawtest --models=procedural"
add rostertest 120 'ROSTERTEST DONE: 0 failure' "$BOT --test=rostertest"
add rostertest-procedural 120 'ROSTERTEST DONE: 0 failure' "$BOT --test=rostertest --models=procedural"
add apexarttest 120 'APEXARTTEST DONE: 0 failure' "$BOT --test=apexarttest"
add apexarttest-procedural 120 'APEXARTTEST DONE: 0 failure' "$BOT --test=apexarttest --models=procedural"
add fieldguide 120 'FIELD GUIDE OK' '--headless --audio-driver Dummy --script docs/art/thorn/inspect.gd -- --test'
add practice 120 'PRACTICE OK' '--headless --audio-driver Dummy --fixed-fps 60 --script docs/art/thorn/practice.gd -- --test --level=jungle --models=kit --deploy'
add gamerules 300 'GAMERULES DONE: 0 failure' '--headless --audio-driver Dummy -- --test=gamerules'
add stucktest 180 'STUCKTEST DONE: 0 failure' '--headless --fixed-fps 60 --audio-driver Dummy -- --test=stucktest --level=city'
for l in $levels; do
	if [ "$l" = ship ] || [ "$l" = desert ]; then
		add "stucktest-$l" 180 'STUCKTEST DONE: 0 failure' "$BOT --test=stucktest --level=$l"
	fi
	add "navtest-$l" 180 'NAVTEST DONE: 0 failure' "--headless -- --navtest --level=$l"
	if [ -f tests/leveltest.gd ]; then
		add "leveltest-$l" 180 'LEVELTEST DONE: 0 failure' "--headless -- --test=leveltest --level=$l"
	fi
	if [ "$suite" = full ]; then
		add "bot-$l" 300 'AUTOTEST DONE: .*kills=[1-9]' "$BOT --autotest --godmode --level=$l --seconds=300"
		add "bot-nightmare-$l" 300 'AUTOTEST DONE' "$BOT --autotest --difficulty=nightmare --wave=6 --level=$l --seconds=120"
		add "bot-easy-night-$l" 300 'AUTOTEST DONE' "$BOT --autotest --godmode --difficulty=easy --tod=night --level=$l --seconds=90"
	else
		# from wave 3, so the quick run meets bulwarks (wave 3+) and lancers
		# (wave 4+), the enemies most likely to wedge or misbehave; waves 1-2
		# are covered by the full suite's run from wave 1
		add "bot-$l" 300 'AUTOTEST DONE: .*kills=[1-9]' "$BOT --autotest --godmode --wave=3 --level=$l --seconds=120"
	fi
done
# campaign zones (scripts/campaign/zones.gd): navmesh reach and edge check,
# awareness / squads / holdout / hive, objectives, the save, and bot runs into
# the hive, through the holdout and from the start (every zone has "landing",
# "hive approach" and "holdout" points and a hive with id "ruins")
zones=$(sed -n 's/^	"\([a-z_]*\)": {$/\1/p' scripts/campaign/zones.gd)
for z in $zones; do
	add "zonetest-$z" 300 'ZONETEST DONE: 0 failure' "--headless -- --test=zonetest --zone=$z"
	if [ "$z" = jungle ]; then
		# campaign systems, tested on the jungle's own data (ids, spots):
		# awareness, elites, objectives, the save, progression, the Brood
		# Mother fight and world events. A zone's own systems (its boss,
		# objective kinds, hazards) get their own tests in the zone's block.
		add "awaretest-$z" 300 'AWARETEST DONE: 0 failure' "$BOT --test=awaretest --zone=$z --at=landing"
		add "elitetest-$z" 300 'ELITETEST DONE: 0 failure' "$BOT --test=elitetest --zone=$z --at=landing"
		add "objtest-$z" 300 'OBJTEST DONE: 0 failure' "$BOT --test=objtest --zone=$z --at=landing"
		add "savetest-$z" 300 'SAVETEST DONE: 0 failure' "$BOT --test=savetest --zone=$z"
		add "progtest-$z" 300 'PROGTEST DONE: 0 failure' "$BOT --test=progtest --zone=$z --at=landing"
		add "fieldtest-$z" 300 'FIELDTEST DONE: 0 failure' "$BOT --test=fieldtest --zone=$z --at=landing"
		# dropship flights: jungle -> desert -> jungle through real reloads
		add "flytest-$z" 300 'FLYTEST DONE: 0 failure' "$BOT --test=flytest --zone=$z"
		# the boss fight: start, leash and death resets, weak points,
		# phases, payout and save; the signature weapon's sticky spores
		add "apextest-$z" 300 'APEXTEST DONE: 0 failure' "$BOT --test=apextest --zone=$z --at=landing"
		# world events, blight and hazards, from just before the first dusk
		add "eventtest-$z" 300 'EVENTTEST DONE: 0 failure' "$BOT --test=eventtest --zone=$z --at=landing --clock=0.495"
	fi
	# zone-specific jobs go here, one block per zone
	# (hold_secs / hold_limit: game seconds and wall-clock limit for
	# bot-holdout, loop_secs / loop_limit the same for the loop jobs; a
	# 5-wave capstone and a bigger zone need more)
	hold_secs=360; hold_limit=300; loop_secs=2400; loop_limit=600
	if [ "$z" = desert ]; then
		# sandstorms, sabotage and the Lancer Spire
		add "desertsystems-$z" 300 'DESERTSYSTEMS DONE: 0 failure' "$BOT --test=desertsystems --zone=$z --at=landing"
		# (CI ran out at 640 with the last stragglers of wave 5 walking in)
		hold_secs=900; hold_limit=450
	fi
	if [ "$z" = frost ]; then
		# Frost's own systems: the escort objective, the cold and blizzards,
		# and Rime (plates, weak points, shockwaves, mortars, leash, payout)
		add "frosttest-$z" 300 'FROSTTEST DONE: 0 failure' "$BOT --test=frosttest --zone=$z --at=landing"
		# a tier-3 capstone is five waves from wave 7 (~150 Thorn): the bot
		# needs 10-15 game-minutes for it
		hold_secs=1000; hold_limit=600
		# and its 22 objectives (two escorts, three hives, Rime) 40-55 of them
		loop_secs=4800; loop_limit=1500
	fi
	if [ "$z" = hulk ]; then
		# the finale: locked until the main objectives are done, the heart
		# gates, the Thorn Colossus's phases, the 7-wave last stand, the
		# ending; and the hazards: membrane gates and acid pools
		add "colossustest-$z" 300 'COLOSSUSTEST DONE: 0 failure' "$BOT --test=colossustest --zone=$z --at=landing"
		add "gatetest-$z" 300 'GATETEST DONE: 0 failure' "$BOT --test=gatetest --zone=$z --at=landing"
		# the Hulk ends with its finale, a long fight: an hour of game time
		loop_secs=3600; loop_limit=900
	fi
	if [ "$z" = meridian ]; then
		# the Spine up the Halvorsen tower; weak floors and fires
		add "spinetest-$z" 300 'SPINETEST DONE: 0 failure' "$BOT --test=spinetest --zone=$z --at=landing"
		add "meridiantest-$z" 300 'MERIDIANTEST DONE: 0 failure' "$BOT --test=meridiantest --zone=$z --at=landing"
	fi
	add "bot-hive-$z" 300 'AUTOTEST DONE: .*kills=[1-9]' "$BOT --autotest --godmode --zone=$z --at=hive_approach --track=hive.ruins --seconds=240"
	# the campaign from the start: the bot follows the tracked objective
	add "campaign-bot-$z" 300 'AUTOTEST DONE: .*objectives=[1-9]' "$BOT --autotest --godmode --zone=$z --seconds=300"
	if [ "$suite" = full ]; then
		case "$z" in
			jungle|desert|frost|meridian|hulk)
				start_at=apex
				if [ "$z" = hulk ]; then start_at=landing; fi
				add "practice-$z" 180 "HUNT OK $z" "--headless --audio-driver Dummy --fixed-fps 60 --script docs/art/thorn/practice.gd -- --test --models=kit --deploy --zone=$z --at=$start_at"
				;;
		esac
		long_secs=$(( loop_secs > 3600 ? loop_secs : 3600 ))
		# the whole zone: every objective done within 40 game-minutes (the
		# run ends when they are; ~90 s here)
		add "campaign-loop-$z" $loop_limit 'AUTOTEST DONE: .*zone_done=true' "$BOT --autotest --godmode --zone=$z --seconds=$loop_secs"
		# the same from just before the first dusk (the First Night at home),
		# and from nightfall with every random event certain (a counterattack,
		# a night hunt, pod drops) and the First Night already played
		add "campaign-night-$z" $loop_limit 'AUTOTEST DONE: .*zone_done=true' "$BOT --autotest --godmode --zone=$z --clock=0.499 --seconds=$long_secs"
		add "campaign-events-$z" $loop_limit 'AUTOTEST DONE: .*zone_done=true' "$BOT --autotest --godmode --zone=$z --clock=0.599 --event-odds=1 --no-first-night --seconds=$long_secs"
	fi
	add "bot-holdout-$z" $hold_limit 'HOLDOUT .* COMPLETE' "$BOT --autotest --godmode --zone=$z --at=holdout --holdout --seconds=$hold_secs"
done
if [ -n "$only" ]; then
	grep -E "^[^	]*($only)" "$spec" > "$spec.f"; mv "$spec.f" "$spec"
fi
if [ -n "$shard" ]; then
	si=${shard%/*}; sn=${shard#*/}
	case "$si$sn" in *[!0-9]*|"") echo "test.sh: --shard wants I/N, e.g. 1/3" >&2; exit 2 ;; esac
	# round robin: a zone's loop, night and events runs (the long ones) land
	# in different shards
	awk -v i="$si" -v n="$sn" '(NR - 1) % n == i - 1' "$spec" > "$spec.s"; mv "$spec.s" "$spec"
fi
n=$(wc -l < "$spec" | tr -d ' ')

if [ $list -eq 1 ]; then
	cut -f1,4 "$spec" | sed 's/	/   godot /'
	echo "+ scripts (tools/ci/check_scripts.sh)"
	exit 0
fi

mkdir -p "$LOG_DIR" build && touch build/.gdignore
rm -f "$LOG_DIR"/*.rc "$LOG_DIR"/*.out
# fresh user dirs every run, so no saved run / settings carry over between runs
rm -rf build/test-home
start=$(date +%s)
echo "Godot: $GODOT"
echo "Levels: $levels   suite: $suite   jobs: $n (+ script check)   parallel: $jobs"
[ -d assets/third_party ] || echo "note: no assets/third_party — testing the procedural fallback (run tools/setup_worktree.sh for the asset packs)"

# After a pull/rebase that adds textures to the manifest, fetch them (cached,
# SHA-checked; a no-op when nothing is missing). Skipped without the packs,
# so the procedural fallback stays testable.
if [ -d assets/third_party ] && ! python3 tools/fetch_assets.py > "$LOG_DIR/fetch_assets.out" 2>&1; then
	echo "✗ tools/fetch_assets.py failed:"; tail -5 "$LOG_DIR/fetch_assets.out"
	exit 1
fi

# Import first (fast when nothing changed); a broken import fails everything after it.
if ! HOME="$ROOT/build/test-home/import" tools/ci/godot_run.sh --name=import --timeout=900 -- --headless --import > "$LOG_DIR/import.out" 2>&1; then
	echo "✗ import failed:"; grep -E '^FAIL|ERROR' "$LOG_DIR/import.out" | head -20
	exit 1
fi

# Script check runs alongside the Godot jobs.
fail=0
ran_scripts=0
if { [ -z "$only" ] || grep -qE "$only" <<< scripts; } && { [ -z "$shard" ] || [ "${shard%/*}" = 1 ]; }; then
	mkdir -p "$ROOT/build/test-home/scripts"
	( HOME="$ROOT/build/test-home/scripts" tools/ci/check_scripts.sh > "$LOG_DIR/scripts.out" 2>&1; echo $? > "$LOG_DIR/scripts.rc" ) &
	scripts_pid=$!
	ran_scripts=1
fi

seq 1 "$n" | xargs -P "$jobs" -I{} "$0" --job {} "$spec"

if [ -n "${scripts_pid:-}" ]; then
	wait "$scripts_pid"
	tail -1 "$LOG_DIR/scripts.out" | sed "s/^/  $([ "$(cat "$LOG_DIR/scripts.rc")" = 0 ] && echo '✓' || echo '✗') scripts: /"
fi

failed=""
for rc in "$LOG_DIR"/*.rc; do
	[ "$(cat "$rc")" = 0 ] && continue
	fail=1
	failed="$failed $(basename "$rc" .rc)"
done
for name in $failed; do
	echo
	[ -n "${GITHUB_ACTIONS:-}" ] && echo "::group::$name (failed)"
	echo "── $name ── log: $LOG_DIR/$name.log"
	if [ -n "${GITHUB_ACTIONS:-}" ]; then
		cat "$LOG_DIR/$name.out"   # carries the ::error annotations
		echo "::endgroup::"
	else
		grep -E '^FAIL|✗|ERROR|STUCK|STALL|timed out|expected output' "$LOG_DIR/$name.out" | head -25
	fi
done
echo
echo "$([ $fail -eq 0 ] && echo "ALL PASSED" || echo "FAILED:$failed") — $((n + ran_scripts)) jobs in $(( $(date +%s) - start ))s (logs: $LOG_DIR)"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
	echo "- $([ $fail -eq 0 ] && echo ✅ || echo ❌) tools/test.sh $suite: $((n + ran_scripts)) jobs$([ $fail -eq 0 ] || echo ", failed:$failed")" >> "$GITHUB_STEP_SUMMARY"
fi
exit $fail
