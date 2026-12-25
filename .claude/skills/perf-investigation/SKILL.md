---
name: perf-investigation
description: Measure and compare Verdant Hold performance with tools/bench.sh. Use for any perf, fps, frame-time, jank, hitch, stutter, spike, slow-load, shader-compile, GPU or "is it faster" work, and before and after refactors of level building or rendering code.
---

# Perf investigation

Start with a playable build and passing tests. Only visual changes need
pictures. Inspect a few stills or one short `tools/film.py` clip. Keep each
review folder under 50 MB. Prepare a full evidence package only when Karan
asks (see CLAUDE.md, Review evidence).

The harness is already built. Don't write a new one. `tools/bench.sh` runs
`tools/bench/bench.gd` (modes and flags are in its header) and
`tools/bench_compare.py` diffs the results. README "Benchmarking" has the
overview.

That is for frames on a GPU. For the CPU side (scripts, AI, physics, bot runs)
nothing needs a window: `tools/profile_godot.py` says which functions the time
goes to and `tools/simspeed.py` whether a change saves work and leaves the game
as it was. Both hold up on a busy machine.

## The loop

1. **Freeze a baseline.** `tools/bench.sh views --ref=origin/main --label=base`
   (also `bot`, `restart` as needed). `--ref` benches a detached worktree in
   `build/bench/trees/<sha>`, created once and then reused. The same harness
   is copied into it, so both sides are measured the same way.
2. **Measure the change on a frozen copy.** Use
   `tools/bench.sh views --freeze --label=try`. Editing the files a bench is
   loading changes the result, so never bench the live tree while you edit.
   Commit first and use `--ref=HEAD`, or use `--freeze`.
3. **Try ideas without code.** Settings overrides:
   `-- --set=shadows:2,sdfgi:false`. Render experiments: `-- --exp=softmed,gi_half`.
   To list the experiments, run
   `tools/godot.py --name=experiments -- --path . res://tools/bench/bench.tscn -- --bench-exps`.
   Label each variant and compare them all in one table:
   `tools/bench_compare.py build/bench/base.json build/bench/a.json build/bench/b.json`.
4. **Repeat, then believe.** Use `--repeat=3` or more (the default is 3).
   The compare uses the median over runs (`--stat=min` for the best case)
   and marks deltas within the repeat spread as `~`. Treat `~` as noise.
   Report a win only when it's outside the noise on the view or metric you
   targeted. Check that `draws` and `prims` moved the way you expected.
5. **Refactors that shouldn't change the scene.** Run
   `tools/bench.sh fp --level=<id>` before and after, on every level you
   touched. Equal `set_hash` means the same transforms and MultiMesh
   instances. `main_ready_ms` in the same run is the level build time.
6. **Check visible changes.** Sample one relevant camera with
   `tools/shots.sh <id> --only=fps` or compare motion with
   `tools/film.py --level=<id> --ref=origin/main`. Keep capture separate
   from frame timing.

Modes: `views` (paused world, fixed cameras: the level's `views` entry, or
its card shot plus orbit views, plus `fps`), `bot` (a real play-through:
p50 / p99 / 1% low / hitches / spikes / first appearance of each enemy type
/ pipeline compiles), `restart` (reload time and the first frame after it),
`fp` (fingerprint, headless).

## Measurement pitfalls (each one has cost a past thread hours)

- **Metal GPU timestamps read 0** on this Mac. `gpu_*` fields are
  meaningless here. Use frame times (`frame_med`, `frame_p95`) and
  `cpu_med`.
- **Windowed mode is capped at the display refresh.** bench.sh runs
  fullscreen (`--bench-fs`) with vsync off and `Engine.max_fps = 0`.
  `--windowed` is for debugging only.
- **Occluded windows stall.** Don't cover the bench window. Keep runs short.
- **Other Godot renders skew GPU timings.** bench.sh waits for the three
  shared picture slots to drain and takes an exclusive lease compatible with
  `/tmp/hailo-gpu.lock`. It then waits
  for other Godot game windows to exit, and marks a run `contended` when one
  overlapped it. `bench_compare` shows this in the runs table. Re-run
  contended results.
- **Screens.** On the user's Mac, `--screen=0` is the 4K display and
  `--screen=1` the 3440x1440 ultrawide. Compare results from the same
  screen only. `meta.res` records the resolution.
- **Shader cache.** The first run in a new user dir (`build/bench/home/<tree>`)
  is preceded by an untimed warm-up. `--cold` gives every run an empty cache,
  for measuring first-launch hitches.
- **`--fixed-fps` decouples game time from wall time.** Never pass it to a
  bench.
- **Settings.** `--preset` sets the preset, and `--set` overrides individual
  keys after load. The JSON records preset, tod, set, exp, sha, screen and
  resolution. Read them before trusting a comparison.
- **Godot hangs on parse errors.** bench.sh runs each run under `gtimeout`
  and fails on `SCRIPT ERROR`, `Parse Error` or `BENCH FATAL`. Per-run logs
  are in `build/bench/runs/<label>/`.
