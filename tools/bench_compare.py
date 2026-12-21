#!/usr/bin/env python3
"""Compare tools/bench.sh results as markdown tables. Stdlib only.

    tools/bench_compare.py BASE.json OTHER.json [MORE.json ...] [--stat=median|min] [--metrics=a,b]

The first file is the baseline. Each other file's cell shows its value and the
change against the baseline. A change no larger than the run-to-run noise
(the wider min..max spread over either side's repeats) is marked "~": treat
it as no difference. With a single run on both sides there is no noise
estimate, and the cell says "n=1".

Views mode gets one table per metric (rows = views); bot / restart mode one
table of scalar metrics; fp mode compares the scene fingerprints. Raw
single-run JSON (bench.gd --bench-out) works too.
"""

import json
import os
import sys

DEFAULT_VIEW_METRICS = ["frame_med", "frame_p95", "cpu_med", "draws", "prims"]
DEFAULT_SCALARS = [
    "frame_p50", "frame_p99", "frame_p999", "worst1pct_mean", "frame_max", "max_incl_start", "hitches",
    "cpu_p50", "phys_p99", "pipeline_draw_compiles",
    "peak_enemies", "peak_stalkers", "cap_seconds", "cap_frames", "cap_frame_mean",
    "cap_frame_p50", "cap_frame_p99", "cap_frames_over_33ms",
    "cap_stalkers", "cap_draws", "cap_prims",
    "main_ready_ms", "restart_reload_ms", "restart_to_first_frame_ms", "restart_first_frame_delta_ms",
]


def load(path):
    with open(path) as f:
        d = json.load(f)
    if "agg" not in d:   # a raw run from bench.gd
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "bench"))
        from aggregate import aggregate
        d = {"meta": d.get("meta", {}), "agg": aggregate([d]), "runs": [d]}
    d["_name"] = d["meta"].get("label") or os.path.basename(path)[:-5]
    return d


def fmt(v):
    if v is None:
        return "-"
    if abs(v) >= 1000 or float(v).is_integer():
        return "%d" % round(v)
    return "%.2f" % v


def cell(base, other, stat):
    if other is None:
        return "-"
    v = other[stat]
    if base is None:
        return fmt(v)
    b = base[stat]
    delta = v - b
    if delta == 0:
        return fmt(v) + " (=)"
    pct = (delta / b * 100.0) if b else 0.0
    noise = max(base["max"] - base["min"], other["max"] - other["min"])
    txt = "%s (%+.1f%%)" % (fmt(v), pct) if b else "%s (%+g)" % (fmt(v), delta)
    if base["n"] < 2 and other["n"] < 2:
        return txt + " n=1" if delta else txt
    if abs(delta) <= noise:
        return "~ " + txt
    return txt


def table(header, rows):
    out = ["| " + " | ".join(header) + " |", "|" + "|".join(["---"] * len(header)) + "|"]
    out += ["| " + " | ".join(r) + " |" for r in rows]
    return "\n".join(out)


def nonzero(docs, getter):
    return any((getter(d) or {}).get("max", 0) for d in docs)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    if len(args) < 2:
        sys.exit(__doc__)
    stat = opts.get("stat", "median")
    docs = [load(p) for p in args]
    base = docs[0]
    names = [d["_name"] for d in docs]

    print("## Runs\n")
    rows = []
    for d in docs:
        m = d["meta"]
        rows.append([d["_name"], str(m.get("sha", "")), str(m.get("mode", "")), str(m.get("level", "")),
                     str(m.get("preset", "")), str(m.get("tod", "")), str(m.get("screen", "")),
                     str(m.get("res", "")), str(m.get("set", "") or "") + " " + str(m.get("exp", "") or ""),
                     str(m.get("repeat", len(d.get("runs", [])))) + (" (contended %s)" % m["contended_runs"] if m.get("contended_runs") else "")])
    print(table(["label", "sha", "mode", "level", "preset", "tod", "screen", "res", "set / exp", "runs"], rows))
    print("\nValues are the %s over runs; \"~\" = within run-to-run noise.\n" % stat)

    if any("views" in d["agg"] for d in docs):
        metrics = opts["metrics"].split(",") if "metrics" in opts else list(DEFAULT_VIEW_METRICS)
        if "metrics" not in opts and nonzero(docs, lambda d: d["agg"].get("views", {}).get("fps", {}).get("gpu_med")):
            metrics.insert(3, "gpu_med")   # Metal reports 0; only show it when a driver measured it
        views = []
        for d in docs:
            for v in d["agg"].get("views", {}):
                if v not in views:
                    views.append(v)
        for m in metrics:
            unit = " (ms)" if m.endswith(("_med", "_p95", "_max")) else ""
            print("### %s%s\n" % (m, unit))
            rows = []
            for v in views:
                b = base["agg"].get("views", {}).get(v, {}).get(m)
                rows.append([v, fmt(b[stat]) if b else "-"] +
                            [cell(b, d["agg"].get("views", {}).get(v, {}).get(m), stat) for d in docs[1:]])
            print(table(["view"] + names, rows) + "\n")

    if any("scalars" in d["agg"] for d in docs):
        metrics = opts["metrics"].split(",") if "metrics" in opts else DEFAULT_SCALARS
        rows = []
        for m in metrics:
            got = [d["agg"].get("scalars", {}).get(m) for d in docs]
            if not any(got):
                continue
            b = got[0]
            rows.append([m, fmt(b[stat]) if b else "-"] + [cell(b, g, stat) for g in got[1:]])
        if rows:
            print("### frame stats (ms unless counted)\n")
            print(table(["metric"] + names, rows) + "\n")

    if any("fp" in d["agg"] for d in docs):
        print("### scene fingerprint\n")
        keys = ["set_hash", "ordered_hash", "heights_hash", "spawn_hash", "nodes", "multimesh_instances", "multimesh_tris", "consistent"]
        rows = []
        for k in keys:
            vals = [str(d["agg"].get("fp", {}).get(k, "-")) for d in docs]
            mark = "" if len(set(vals)) == 1 else " **differs**"
            rows.append([k + mark] + vals)
        print(table(["field"] + names, rows) + "\n")
        same = len({d["agg"].get("fp", {}).get("set_hash") for d in docs}) == 1
        print("Scene %s.\n" % ("identical (set_hash matches)" if same else "DIFFERS (set_hash mismatch)"))


if __name__ == "__main__":
    main()
