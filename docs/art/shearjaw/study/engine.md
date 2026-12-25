# Shearjaw on the M4 Pro

**Recommendation — keep Godot for this encounter, pending Karan’s visual review.** The revised Stalker fits the measured crowd budget. At melee range the upper shears frame the open jaw, and the shoulder plates move independently of the head during the landing. I would still work on how the hands read against dark terrain and how orange the hide becomes in dusk light. Those are candidates for a material and lighting pass. The current evidence cannot establish an engine limit.

## What was measured

On 24 December 2026, Godot 4.7.2 Forward+ on Metal rendered Jungle Outpost by day, High preset, fullscreen on screen 0 at a reported 1600 × 900. The baseline was main at `a7a2c09`. The candidate was a frozen working tree with the rebuilt game scene. Both used Animated models. Each figure is the median of three warmed runs during the interval at the 18-Stalker cap.

| Metric | Main | Revised |
|---|---:|---:|
| Median frame, ms | 8.72 | 8.95 |
| 99th percentile frame, ms | 11.13 | 10.85 |
| Frames over 33 ms | 0 | 0 |
| Draw calls | 935 | 935 |
| Primitives | 6,968,509 | 6,977,655 |

Both frame-time changes fall within the repeat spread. The lineup animates skeletons with movement and attacks disabled. It isolates crowd rendering. It cannot establish sustained performance in mixed combat, at 4K or on Ultra. The separate Ultra encounter recording uses fixed simulation steps and is for judging motion only.

```sh
tools/bench.sh bot --ref=a7a2c09 --preset=high --label=hero-base --repeat=3 -- --wave=10 --difficulty=nightmare --bench-seed=210 --bench-secs=25 --bench-lineup
tools/bench.sh bot --freeze --preset=high --label=hero-new --repeat=3 -- --wave=10 --difficulty=nightmare --bench-seed=210 --bench-secs=25 --bench-lineup
tools/bench_compare.py build/bench/hero-base.json build/bench/hero-new.json --metrics=cap_frame_p50,cap_frame_p99,cap_prims,cap_draws,cap_stalkers,cap_frames_over_33ms
```

## Decision still needed

Judge the leap, landing and claw at player height, especially the brief stretch where the Spitter obscures the face. If the creature and atmosphere meet the target, stay on Godot. If the silhouette or timing misses, those choices travel with the asset. If the lighting or presentation falls short, compare the same encounter in Unreal 5.8 on this Mac before choosing a port. There is no matched Unreal result here.
