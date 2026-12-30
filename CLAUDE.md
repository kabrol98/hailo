# Verdant Hold (hailo): notes for agents

Godot 4.7.2 wave-defense FPS. Everything is built in GDScript at runtime (no
hand-edited scenes); `scripts/main.gd` is the entry. Read `README.md` for the
game, the level framework ("To add a level") and every CLI flag ("Automated
test mode").

Project skills (`.claude/skills/`): **add-level** (building a map end to end),
**verify-change** (which checks to run for which change, and landing),
**perf-investigation** (benchmarking with `tools/bench.sh`), **add-zone**
(building a campaign zone) and **rebalance** (damage-enabled campaign runs,
encounter tuning and regression checks across zones).

## First thing in a fresh worktree

```bash
tools/setup_worktree.sh     # ~8 s: clones assets from the main checkout (APFS cp -c), imports
```

- Godot is **not on PATH**: `/Applications/Godot.app/Contents/MacOS/Godot`
  (the tools default to it; override with `GODOT=`).
- Never symlink `assets/third_party` to the main checkout. An import in the
  worktree then rewrites `.import` files under `/Users/kabrol/hailo`, where the
  user may have the editor open. Don't run imports in the main checkout either.
- After a pull/rebase that adds images or scripts, re-import
  (`$GODOT --headless --import`, ~4 s warm).

## Review evidence

Get the build playable and the tests green first. Report the run command,
results and any gaps. For visual changes only, inspect a few representative
stills or one short clip. Pick the camera and lighting that expose the change.
Keep each review folder under **50 MB** (`du -sh`), in `build/`. Link the
useful sheet or MP4 directly. Skip galleries, raw frames, edited reels,
duplicate exports and handoff packages unless Karan explicitly requests a
full package. This default also applies to older art handoffs.

- `tools/shots.sh jungle --only=fps` gives day, dusk and night in one sheet.
- `tools/film.py --zone=jungle --fight --ref=origin/main` puts the ref on the
  left and your working tree on the right. Omit `--fight` for a walk. Use
  `--final` only when preview quality hides the change or delivery requires it.
- Pictures through `tools/godot.py` share three slots. Timing through
  `tools/bench.sh` waits for pictures and runs alone. Don't take a second
  lock around these tools. For a standalone renderer use
  `python3 tools/gpu.py picture <command> ...`. Use distinct `--out` paths for concurrent jobs.

## Worktree cleanup

Worktrees and their `build/` folders have filled this Mac's disk, which breaks
test runs partway through.

**When.** Check at the start of a thread, before a bench or render batch, and
after your PR merges:

```bash
df -h /System/Volumes/Data    # under 50 GB free: tell Karan before large work
git worktree list             # includes frozen trees under build/bench/trees
```

**Your own worktree: clean up before you finish.** Delete what a tool can make
again: `build/bench/trees` (`git worktree remove` each registered tree),
`build/bench/home`, `build/test-runs/*/tree`, exported apps and raw frames.
Don't touch these while a test or bench is running. Keep anything still under
review.

**Save source art first.** `build/` is ignored, so git never warns about it.
Copy `.blend`, `.glb`, `.ply`, maps, generated audio and scripts that exist only
there to the art archive (`~/Documents/Verdant-Hold-Art`, repo `hailo-art`) and
compare checksums. A matching file name isn't proof: the archive can hold an
older version.

**Other worktrees: report, don't delete.** Give Karan a list with sizes, and
remove only what Karan approves. A worktree is a candidate when all of these hold:

1. No running thread or process uses it.
2. `git -C <worktree> status --short` is empty, and so is the status of any
   worktree nested in its `build/`.
3. Its work landed. PRs are squash-merged, so `git branch --merged` and "ahead
   of main" are wrong here. Compare `git -C <worktree> rev-parse HEAD` with
   `gh pr list --state merged --head <branch> --json number,headRefOid`. No
   match means unproven: diff it against the PR.
4. You looked through `build/` and saved what exists only there.

To remove one, run `git worktree remove <path>`, then `git worktree prune`.
It succeeds even when `build/` holds unsaved art or a nested worktree with edits.
If it refuses, find out why instead of adding `--force`. Keep the local branch
unless Karan says otherwise: some hold the only copy of unlanded work.

`du` counts APFS clones in full, so compare `df` before and after. Never delete
through `assets/third_party/` with a trailing slash or wildcard: in some older
worktrees it is a symlink to the main checkout's packs.

## Testing: use `tools/test.sh`

```bash
tools/test.sh                      # quick: every test script, a short bot run per level and zone
tools/test.sh changed              # the cheapest jobs that run every function you changed (tests/coverage.json)
tools/test.sh full                 # what CI runs: plus every zone played to the end twice
tools/test.sh --level=desert       # or --zone=hulk, --only='navtest|bot'; --list shows jobs and their CPU seconds
tools/test.sh --only='^bot-hive-frost$' --repeat=20    # flaky? on which seeds?
tools/test.sh --ref=origin/main --only='^bot-hive-frost$'   # or was main already broken?
```

- Run `full` before every push. A job that already passed on exactly these
  files isn't run again (from any worktree), so running it twice, or `quick`
  and then `full`, costs nothing. `--force` reruns.
- **Headless runs share the machine's Godot slots** (`tools/slots.py` shows who
  holds them). Every worktree's `tools/test.sh`, `tools/godot.py`,
  `tools/probe.sh` and `tools/simspeed.py` queue for them, so start what you
  need and let it wait: don't pick a `-j`, watch the load or hold a run back
  for another thread. "Waiting for a Godot slot" is not a hang. A bare `$GODOT`
  run skips the queue and slows everyone's down. One slot is out of reach of
  suites, so a probe or a single test starts at once.
- It tests a frozen copy: keep editing while it runs. Runs don't share logs:
  `build/test-logs/<job>.log` is the latest, `build/test-runs/` the last ten.
- **Game runs are repeatable.** They are seeded (`--seed=1` unless told) and
  run on one worker thread with synchronous navigation maps, so a failure comes
  back every time with the command the summary prints. Don't rerun to see if
  it goes away. A change to the game deals every run new cards: if an
  unrelated job goes red, `--ref=origin/main --repeat=20` against `--repeat=20`
  on yours says whether you made it worse.
- That only holds while nothing in the game reads the clock
  (`Time.get_ticks_msec()`), an instance id, or an unseeded
  `RandomNumberGenerator` (`rng.seed = randi()`, not `rng.randomize()`). The
  `replay` job fails when something does.
- CI (`.github/workflows/ci.yml`) runs `full` in balanced shards, `quick`
  without the asset packs, and renders every level; branch protection on `main`
  requires **CI passed**, so don't admin-merge around a red or missing check.
  A seed plays out differently on CI's x86 than on this Mac: to look into a
  CI-only failure, read its log artifact first.
- `.github/workflows/soak.yml` plays random seeds on the engine's own threads
  every night (`tools/test.sh soak`). That is where races still show up.

### Temporary: is the new CI stable? (since #34, 2026-12-23)

The seeded suites, the sharded CI and the nightly soak are new. Until they have
proved themselves, whoever lands a PR also runs this:

```bash
gh run list --workflow=ci.yml --limit=20 --json databaseId,event,headBranch,conclusion,attempt,createdAt
for r in $(gh run list --workflow=soak.yml --limit=10 --json databaseId -q '.[].databaseId'); do
  gh run view $r --json createdAt,jobs -q '.createdAt + " " + ([.jobs[] | select(.name | startswith("soak (")) | .conclusion] | join(" "))'
done
```

- **A soak run counts only if its six `soak (…)` jobs ran.** On a night when
  main hasn't changed they are skipped and the run still shows green.
- **A red soak is a finding, not noise.** Its log has the seed; replay it with
  `tools/test.sh soak --seed=N --only='^job$'` (add `--no-packs` for a "no packs"
  job, `--repeat=20` if it doesn't come back at once). Fix the game or the test
  in a PR of its own. Don't loosen a check or drop a job to get to green.
- **A CI job that fails, then passes on a rerun of the same commit, is a flake.**
  Find what isn't seeded before you merge past it.
- More seeds without waiting for the night: `gh workflow run soak.yml -f repeat=3`.

**Delete this whole section**, in the PR you are working on, once all of these
hold (say so in its description, with the run links):
1. the last 5 soak runs that count are green, each with a different seed;
2. the last 10 finished CI runs since #34, from at least 3 PRs, include no flake;
3. a merge to `main` has skipped its tests because the PR had passed them (`test`
   skipped, **CI passed** green).

### Tools that save writing a script

| To | Use |
|---|---|
| ask the running game something (a height, a path, does this enemy get there) | `tools/probe.sh --zone=hulk 'print(ground(0, 0))'`: any GDScript, with the helpers in `tests/probe.gd`. Don't write a `zz_probe.gd` |
| check that scripts parse and type-check | `tools/ci/check_scripts.sh [files]`, 3 s for all of them, untracked ones too |
| run Godot once, any way | `tools/godot.py --name=x --expect='DONE' -- <godot args>` |
| prove a refactor or speed-up didn't change the game, and what it saves | `tools/simspeed.py -- --autotest --godmode --zone=hulk --seconds=300` (CPU instructions and the `sim=` fingerprint, against main) |
| see which functions the frame time goes to | `tools/profile_godot.py -- <game args>` |
| find code no test runs | `tools/test.sh full --only=. --coverage` (rewrites `tests/coverage.json`, `--record` `tests/timings.json`: commit those on a branch of their own, stale ones do no harm and fresh ones conflict) |
| look at a level or zone | `tools/shots.sh jungle` or `--zone=hulk`: no window, works on a busy desktop |

### Godot gotchas that cost past threads the most time

- **Godot exits 0 on script errors, and a GDScript parse error in a script it
  loads at startup makes it hang forever** (the scene never starts, so nothing
  calls `quit`). For any one-off run:
  - use `tools/godot.py --name=x --timeout=120 --expect='DONE' -- <godot args>`
    (`tools/ci/godot_run.sh` is the same thing): log file, a throwaway user
    dir, fails on `ERROR`/`FAIL`/`STUCK`, and stops at once on a parse error;
  - never pipe a bare Godot run into `grep`/`tail`: the pipe hides the exit
    code and a hang looks like "no output";
  - zsh passes `$ARGS` as **one** argument, and Godot then sits on the menu.
    Use an array or `${=ARGS}`;
  - `timeout` on this machine's PATH is a non-GNU shim that waits out the full
    limit when its output is piped. Use `gtimeout` (coreutils).
- **`var x := <Variant expression>` is a parse error** ("Cannot infer the
  type"), e.g. `:=` from a Dictionary/Array element or an untyped call. Type it
  explicitly (`var x: float = d["k"]`). `tools/ci/check_scripts.sh` catches it.
- **Isolate user data.** A bare `$GODOT` run shares `~/Library/Application Support/Godot/app_userdata/Verdant Hold`
  (settings, best scores, saved run) with the user and with other agents. The
  tools above don't. Two Godot processes sharing one user dir have hung.
- **Bot runs: add `--fixed-fps 60`** (engine arg, before `--`). Game time is
  then decoupled from wall time: `--seconds=120` takes ~6 s headless instead
  of 2 minutes. `fps=` in AUTOTEST lines is meaningless then.
- **Tests run headless.** Windowed runs take real mouse input and padtest /
  weapontest flake. For pictures, `--embedded --debug` in place of `--headless`
  renders without a window (macOS; what `tools/shots.sh` uses). A window stalls
  when covered and is capped at the display refresh, so frame-time measurement
  needs fullscreen (`tools/bench.sh`).
  Metal GPU timestamps read 0, so use frame times, not the GPU profiler.
- **Navigation maps sync asynchronously.** Wait until
  `NavigationServer3D.map_get_iteration_id(map) > 0` before querying, or the
  engine logs an ERROR (which fails the run). With `--fixed-fps` on the engine's
  own threads (soak) frames outrun that thread: a wait counted in frames needs
  an `OS.delay_msec(5)` in it. A scripted take that must replay exactly
  and isn't run through `tools/godot.py` also needs a real pause after that
  (20 ticks of `OS.delay_msec(25)`): without it about 1 in 15 loaded runs of
  the jungle patrol took another route.
- Known harmless log lines: `Parameter "m" is null` (allow-listed),
  `WARNING: N ObjectDB instances were leaked at exit`.
- **Creating or restarting a `CPUParticles3D` / `GPUParticles3D` takes one
  `randi()` from the global random stream.** `Sfx.play_at` and `play_ui`
  take one `randf_range()`, which moves the stream as far as three
  `randi()`. An effect added that way shifts every spawn after it. Use a
  pooled MultiMesh (`scripts/contact/spray.gd`) or a private
  `RandomNumberGenerator`. If you replace one, make the same call it made.
- Don't assert wall-clock budgets in tests. CI runners are ~2-3x slower than
  this Mac and run four Godot jobs at once (a 1.5 s build budget flaked at
  1.57 s, its 5 s successor at 5.18 s). Assert counts (draws, nodes, hashes).
- Don't seed behaviour from `get_instance_id()`: any new node, sound or
  texture shifts it. Derive it from a stable id (`Enemy.scan_phase_for()`).
- Commit the `.gd.uid` Godot writes next to every new script and the
  `.import` next to every new image (CI fails when an import creates
  untracked files).
- `tools/fetch_assets.py` downloads on any argument it doesn't know, `--help`
  included.
- No PIL on this Mac. Use Godot's `Image` API (a `--script` tool) for image work.

## Level work

- Biggest enemy (bulwark) is 2.7 m tall and 1.7 m wide. It used to path on
  the small navmesh and wedge in doorways (jungle, desert, arctic, ship), so
  `arena._bake_nav()` bakes two navmeshes on separate navigation maps: 0.5 m x
  2.0 m for the other enemies, 1.0 m x 2.75 m for the bulwark
  (`enemy.nav_map_for()` picks one by size). A door on the only way to a spawn,
  the player spawn or a cache must be about 4 m wide with its header 3.1 m up.
  At 3.0 m wide or 2.9 m up, voxel rounding leaves no path and navtest fails
  on the bulwark's map. `--test=leveltest` walks every spawn→target path on
  each map with the real colliders of the biggest enemies that use it.
  Unfixed problems go in `KNOWN` at the top of `tests/leveltest.gd`
  (they print KNOWN, not FAIL). Don't add new entries to dodge a failure; fix
  the geometry, and delete entries when you fix them.
- Meshes with no collider (`_deco_mesh`, `_box(..., false)`, batches) over
  the navmesh must hang above the tallest enemy using it (bulwark 2.7 m, the
  rest 2.0 m), or enemies walk through them with their heads showing.
  leveltest's overhang check fails on any that covers ~1 m² of reachable
  navmesh. Raise them (an awning or porch to `DOOR_CLEAR`), or give them a
  collider only where cutting the navmesh under them is what you want.
- Build outposts with the kit in `arena.gd` ("buildings"): `_shell()`,
  `_parapet()`, `_roof_ramp()`, `_awning()`, `_comms_desk()`, plus
  `_crate_stacks()`, `_lamp_posts()`, `_container()`, `_radio_mast()`.
  `_shell()`'s defaults meet the door rule above (`DOOR_W`, `DOOR_CLEAR`).
  Changing a kit helper changes every level that uses it: prove it with
  `tools/bench.sh fp` (same `set_hash`) on every level, or make the change
  opt-in.
- `Navigation region synchronization had N edge error(s)` is a WARNING, but
  `godot_run.sh` fails on it. The bulwark map used to log it on arctic and
  desert. The bake was fine. The map was set up wrong: `NavigationServer3D`
  setters are queued until the next sync, so copying settings from the world
  map at build time reads Godot's defaults. A new map whose settings all equal
  those defaults keeps an unscaled 0.25 m merge cell, so sliver triangles
  collapse. Give a new navigation map its settings from `ProjectSettings`, as
  `_bake_nav()` does. Godot clamps `navigation/3d/merge_rasterizer_cell_scale`
  to at least 0.01, so don't set it lower.
- `tools/test.sh` runs leveltest, navtest and a bot run on every level. A bot
  run fails on `stuck=N` or `stalls=M` above 0: `STUCK <type> at (x, y, z)
  (still|jitter|wedged|fell: …)` lines mark enemies that stopped getting
  anywhere, `STALL wave N: …` a wave where for 90 s nobody died and no
  enemy engaged the player, or whose last 1-2 enemies lived 120 s against an
  armed player (README "Automated test mode"). Fix the spot the
  line names; don't loosen `scripts/stuck_watch.gd` to pass
  (`--test=stucktest` holds it to scripted cases). Long kill-less gaps on
  nightmare are the bot losing (empty carbine, sidearm vs shields), not stuck
  enemies, and don't count.
- Godot's navmesh A* isn't shortest-path: it scores polygons by entry points,
  so from one spot it can return a 63 m detour and from a step further the
  57 m way. Repathing every 0.3 s, an enemy then turns back and forth on the
  spot (a STUCK line; the city yard's barrier corner did it to
  bulwarks). `enemy._commit_ahead()` catches it: no net progress for 3 s
  toward a goal over 7 m away, and it follows its current path 6 m on
  without repathing. Moving props or capping `edge_max_length` didn't help.
- Parallel level branches always conflict in the same places: the README
  "There are N levels" line and map sections, `Levels.ORDER`/`LEVELS` in
  `scripts/levels.gd`, `assets/manifest.json` (Poly Haven textures) and
  `scripts/atmosphere.gd` hooks. Append; don't reorder or reformat.
- Shared-code edits (arena.gd, atmosphere.gd, shaders.gd) can change the
  existing levels. Run tests on all levels. Sample an affected view if visuals changed.
- Dusk fog/colour has come out too heavy or saturated on every new level so
  far; check dusk and night stills, not just day.

## Performance work

Use `tools/bench.sh` (README "Benchmarking", skill
`.claude/skills/perf-investigation`); don't write a new harness. Bench a
frozen tree (`--ref=<ref>` or `--freeze`), never the tree you're editing;
compare with `tools/bench_compare.py`, and prove build refactors don't change
the scene with `tools/bench.sh fp`. Frame times only: Metal GPU timestamps
read 0.

## Shell / harness notes

- Foreground `sleep` is blocked. Wait on background commands with the
  harness's background-wait tool, not polling loops.
- macOS `/bin/bash` is 3.2: no associative arrays, `wait -n` or `mapfile` in
  repo scripts (CI runs bash 5, so it won't catch these).
