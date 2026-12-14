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

## Testing: use `tools/test.sh`

```bash
tools/test.sh                         # quick, ~25 s: scripts, weapontest, padtest, gamerules, per-level navtest, leveltest + bot run from wave 3
tools/test.sh full                    # exactly what CI runs (~25 s locally)
tools/test.sh --level=desert --only=navtest|bot   # subsets; --list shows jobs
```

Run it before every push. It checks every level in `Levels.ORDER`, so a new
level is tested once it's registered. Logs: `build/test-logs/<job>.log`.
CI (`.github/workflows/ci.yml`) runs `tools/test.sh full` with and without the
asset packs; branch protection on `main` requires **CI passed**, so don't
admin-merge around a red or missing check.

### Godot gotchas that cost past threads the most time

- **Godot exits 0 on script errors, and a GDScript parse error in a script it
  loads at startup makes it hang forever** (the scene never starts, so nothing
  calls `quit`). For any one-off run:
  - use `tools/ci/godot_run.sh --name=x --timeout=120 --expect='DONE' -- <godot args>`
    (timeout, log file, fails on `ERROR`/`FAIL` lines), or at minimum
    `gtimeout 120 $GODOT ... > log 2>&1` then grep the file;
  - never pipe a bare Godot run into `grep`/`tail`: the pipe hides the exit
    code and a hang looks like "no output";
  - `timeout` on this machine's PATH is a non-GNU shim that waits out the full
    limit when its output is piped. Use `gtimeout` (coreutils).
- **`var x := <Variant expression>` is a parse error** ("Cannot infer the
  type"), e.g. `:=` from a Dictionary/Array element or an untyped call. Type it
  explicitly (`var x: float = d["k"]`). `tools/ci/check_scripts.sh` catches it.
- **Isolate user data.** Manual runs share `~/Library/Application Support/Godot/app_userdata/Verdant Hold`
  (settings, best scores, saved run) with the user and with other agents. Run
  with `HOME=<scratch dir>` (tools/test.sh does this per job). Two Godot
  processes sharing one user dir have hung.
- **Bot runs: add `--fixed-fps 60`** (engine arg, before `--`). Game time is
  then decoupled from wall time: `--seconds=120` takes ~6 s headless instead
  of 2 minutes. `fps=` in AUTOTEST lines is meaningless then.
- **Tests run headless.** Windowed runs take real mouse input and padtest /
  weapontest flake. Rendering (stills, `--card`, `--views`) needs a real
  window: keep it short, it stalls when occluded, and windowed mode is capped
  at the display refresh, so frame-time measurement needs fullscreen.
  Metal GPU timestamps read 0, so use frame times, not the GPU profiler.
- **Navigation maps sync asynchronously.** Wait until
  `NavigationServer3D.map_get_iteration_id(map) > 0` before querying, or the
  engine logs an ERROR (which fails godot_run.sh).
- Known harmless log lines: `Parameter "m" is null` (allow-listed),
  `WARNING: N ObjectDB instances were leaked at exit`.
- Don't assert tight wall-clock budgets in tests. CI runners are ~2-3x slower
  than this Mac and run four Godot jobs at once (a 1.5 s build budget flaked
  at 1.57 s). Assert counts (draws, nodes, hashes) instead, or use a generous budget.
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
  existing levels. Re-run `tools/test.sh` on all levels and compare stills.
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
