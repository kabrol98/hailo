# Environment measurements · 22 December 2026

I compared `6b7360acec00ad786a0dd49e3502a4432826b024` with `0bad029d4ed22a040d918dc80d73bf914e26c7f6` on the
M4 Pro Mac mini with 48 GB of memory. The table entries run from the original
to the measured revision. Each number is the median of three fullscreen
launches. These are measurements of these two commits on this machine.
Use [the environment studies](README.md) for the art sources and camera routes.

Both versions used Godot 4.7.2, Metal Forward+, the High preset, HD surfaces,
kit vegetation and animated enemies. The tests used the stock shadow preset.
The display ran at 60 Hz. The benchmark disabled V-Sync and measured uncapped
rendering throughput. The GPU lock reported no contention.

## West trail

The fixed day cameras used 1600 × 900 with the 3D scale at 90%.

| View | Median ms | p95 ms | Draws |
| --- | ---: | ---: | ---: |
| Jungle · trail | 35.85 → 8.51 | 44.02 → 9.09 | 1417 → 1176 |
| Jungle · bunker | 29.53 → 8.50 | 37.32 → 8.86 | 1373 → 967 |
| Jungle · creek | 29.91 → 8.21 | 30.59 → 9.63 | 407 → 499 |
| Jungle campaign · overlook | 10.59 → 8.53 | 11.34 → 9.04 | 1026 → 997 |
| Desert campaign · pass | 8.29 → 8.42 | 9.88 → 10.53 | 444 → 696 |
| Frost campaign · lake | 8.31 → 8.27 | 10.41 → 10.16 | 377 → 346 |
| Meridian campaign · arcade | 8.31 → 8.31 | 10.36 → 10.57 | 613 → 592 |
| Hulk campaign · hatchery | 8.45 → 8.33 | 10.35 → 9.87 | 286 → 285 |

A second set of three launches on the original measured 35.56 ms at the
trail. On the measured revision, `--jungle-pass=control` gave 35.96 ms,
`ground` gave 35.70 ms, `plants` gave 8.52 ms and `both` gave 8.46 ms.
The vegetation pass includes tree grouping, the new meshes and their
shadow geometry. These measurements cannot assign the gain to any one
of those changes. The bunker fittings and local lamps are present in
the default scene.

## Moving fights

The bot played Nightmare wave 10 for 50 seconds with seed 210. The columns
below cover the time with 18 active enemies, including those out of view.
FPS is the median of 1000 divided by each launch's mean frame time during
those intervals. At 1600 × 900, the Jungle fight moved from 26.02 to 8.33 ms,
or 38.4 to 120.1 FPS. The p99 fell from 36.22 to 11.95 ms.

Several 1600 × 900 fights approached 120 FPS on both versions. I repeated
them with a 3840 × 2160 display request. Godot reported a 3840 × 2036
viewport and a 61.8% 3D scale under High’s internal pixel limit.

| Larger viewport | Seconds at 18 | Mean ms | p99 ms | FPS |
| --- | ---: | ---: | ---: | ---: |
| Jungle | 16.4 → 16.6 | 30.68 → 11.65 | 40.12 → 16.23 | 32.6 → 85.8 |
| Desert | 16.1 → 16.1 | 9.96 → 9.42 | 14.30 → 13.72 | 100.4 → 106.2 |
| Arctic | 14.1 → 14.2 | 10.57 → 9.88 | 15.97 → 15.04 | 94.6 → 101.2 |
| City | 10.7 → 10.7 | 11.48 → 10.77 | 16.02 → 15.31 | 87.1 → 92.8 |
| Thorn Hulk | 8.8 → 8.8 | 8.34 → 8.90 | 12.46 → 13.16 | 119.9 → 112.4 |

## Costs and decisions

- At 1600 × 900 the largest median increase was 0.67 ms at City `orbit1`.
  The first art revision had added 1.68 ms there. Splitting the shadow
  casters into 32 m groups kept the decorated streets and reduced that cost.
  Desert `fps` had the largest p95 increase at 1.15 ms. Meridian's median
  setup time increased by 273 ms.
- At 3840 × 2036 the largest median increase was 1.48 ms at ship `orbit2`.
  Returning just the floor and glow shader to the earlier version on the
  new geometry recovered 1.49 ms there and 0.35 ms in the moving fight.
  The overlapping plates make the walkable floor easier to read at night.
  I kept them. Sharing a plate texture sample with the glow calculation
  saved only 0.02 ms in the fight, within the variation across repeats.
- The thin sedge tips and the drain highlight can still shimmer as the
  player turns. Sunset glare on the Frost lake and the repeating upper
  windows in Meridian remain visible. Check those views in motion.

## Repeat

Use an isolated, imported worktree with the optional packs. Run the
benchmarks one at a time with the fullscreen window visible. These commands
use the measured commits. Use fresh labels for new trials. For a campaign
camera, replace `--only=trail,bunker,creek,fps` with
`--zone=jungle --only=home,overlook,creek,landing`. For the 1600 × 900
fight, omit the size override.

```bash
for ref in 6b7360acec00ad786a0dd49e3502a4432826b024 0bad029d4ed22a040d918dc80d73bf914e26c7f6; do
    tools/bench.sh views --ref="$ref" --preset=high --level=jungle --repeat=3 \
        --label="trail-$ref" -- --only=trail,bunker,creek,fps
    tools/bench.sh bot --ref="$ref" --preset=high --level=jungle --repeat=3 \
        --label="fight-$ref" -- --wave=10 --difficulty=nightmare --bench-seed=210 \
        --bench-secs=50 --bench-size=3840x2160
done
python3 tools/bench_compare.py build/bench/trail-6b7360acec00ad786a0dd49e3502a4432826b024.json \
    build/bench/trail-0bad029d4ed22a040d918dc80d73bf914e26c7f6.json
```
