#!/usr/bin/env python3
"""Combine bench.gd run results into one file: tools/bench.sh calls this.

    aggregate.py OUT.json RUN1.json [RUN2.json ...]

OUT has the raw runs plus an "agg" block. For each numeric metric (per view in
views mode, top-level in bot / restart mode) it keeps the median, min and max
over the runs and n; bench_compare.py reads the min..max spread as the
run-to-run noise. A run marked contended (RUNn.contended next to its JSON:
another Godot render was on the GPU) is kept but flagged.
"""

import json
import os
import statistics
import sys

VIEW_METRICS = ["frame_med", "frame_p95", "frame_max", "cpu_med", "gpu_med", "draws", "prims", "pipeline_draw_compiles"]
SCALARS = [
    "frame_mean", "frame_p50", "frame_p99", "frame_p999", "frame_max", "worst1pct_mean", "max_incl_start",
    "hitches", "cpu_p50", "gpu_p50", "phys_p99", "pipeline_draw_compiles", "frames",
    "main_ready_ms", "engine_to_ready_ms",
    "peak_enemies", "peak_stalkers", "cap_seconds", "cap_frames", "cap_frame_mean",
    "cap_frame_p50", "cap_frame_p99", "cap_frames_over_33ms",
    "cap_stalkers", "cap_draws", "cap_prims",
    "restart_reload_ms", "restart_main_ready_ms", "restart_to_first_frame_ms", "restart_first_frame_delta_ms",
]


def summarize(values):
    vals = [float(v) for v in values if isinstance(v, (int, float))]
    if not vals:
        return None
    return {"median": statistics.median(vals), "min": min(vals), "max": max(vals), "n": len(vals)}


def aggregate(runs):
    agg = {}
    views = {}
    for r in runs:
        for name in r.get("views", {}):
            if name not in views:
                views[name] = None
    if views:
        agg["views"] = {}
        for name in views:
            per = {}
            for m in VIEW_METRICS:
                s = summarize([r["views"][name].get(m) for r in runs if name in r.get("views", {})])
                if s:
                    per[m] = s
            agg["views"][name] = per
    scal = {}
    for m in SCALARS:
        s = summarize([r.get(m) for r in runs])
        if s:
            scal[m] = s
    if scal:
        agg["scalars"] = scal
    fps = [r["fp"] for r in runs if "fp" in r]
    if fps:
        keys = ["set_hash", "ordered_hash", "heights_hash", "spawn_hash", "nodes", "multimesh_instances", "multimesh_tris"]
        agg["fp"] = {k: fps[0].get(k) for k in keys}
        agg["fp"]["consistent"] = all(all(f.get(k) == fps[0].get(k) for k in keys) for f in fps)
    return agg


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    out, paths = sys.argv[1], sys.argv[2:]
    runs = []
    contended = []
    for i, p in enumerate(paths):
        with open(p) as f:
            runs.append(json.load(f))
        if os.path.exists(p[: -len(".json")] + ".contended"):
            contended.append(i)
    meta = dict(runs[0].get("meta", {}))
    meta.pop("time", None)
    meta["repeat"] = len(runs)
    meta["contended_runs"] = contended
    doc = {"meta": meta, "agg": aggregate(runs), "runs": runs}
    with open(out, "w") as f:
        json.dump(doc, f, indent=1, sort_keys=True)
    if "views" in doc["agg"]:
        for name, per in doc["agg"]["views"].items():
            fm = per.get("frame_med")
            if fm:
                print("  %-10s frame_med %7.2f ms (min %.2f max %.2f, n=%d)  draws %d" % (
                    name, fm["median"], fm["min"], fm["max"], fm["n"], per.get("draws", {}).get("median", 0)))
    for k in ["frame_p50", "frame_p99", "worst1pct_mean", "frame_max", "hitches", "restart_reload_ms", "restart_to_first_frame_ms"]:
        s = doc["agg"].get("scalars", {}).get(k)
        if s:
            print("  %-26s %9.2f (min %.2f max %.2f, n=%d)" % (k, s["median"], s["min"], s["max"], s["n"]))
    if "fp" in doc["agg"]:
        fp = doc["agg"]["fp"]
        print("  fp set_hash %s nodes %s tris %s consistent=%s" % (fp["set_hash"], fp["nodes"], fp["multimesh_tris"], fp["consistent"]))
    if contended:
        print("  WARNING: runs %s overlapped another Godot render" % [i + 1 for i in contended])


if __name__ == "__main__":
    main()
