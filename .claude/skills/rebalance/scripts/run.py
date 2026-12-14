#!/usr/bin/env python3
"""Run damage-enabled Verdant Hold campaigns from the repository root."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

SCENARIOS = {
    "day": [],
    "night": ["--clock=0.499"],
    "raid": ["--clock=0.599", "--no-first-night", "--event-odds=1"],
    "holdout": ["--at=holdout", "--holdout"],
}


def summarize(log, scenario):
    target, defense, first, total = "approach", "", "", "?"
    result, deaths, resets, clears = {}, Counter(), Counter(), []
    raids = 0
    first_reset = None
    first_deaths = None
    wave = 0
    if not log.exists():
        return f"{log.stem}: missing log, check {log.with_suffix('.out')}", False
    for line in log.read_text(errors="replace").splitlines():
        if line.startswith("CAMPAIGN objectives="):
            total = line.split("/")[1].split()[0]
            target = line.split("tracked=")[1].split()[0]
        elif line.startswith("HOLDOUT "):
            name, event = line.split()[1:3]
            if scenario == "holdout" and first_deaths is not None:
                continue
            if event == "STARTED":
                defense = name
                first = first or name
                wave = 1
            elif event == "wave":
                wave = int(line.split()[3].split("/")[0]) + 1
            elif event == "RESET":
                if name == first and first_reset is None:
                    first_reset = wave
                resets[name] += 1
                defense = ""
            elif event == "COMPLETE":
                if name == first:
                    first_deaths = sum(deaths.values())
                clears.append(name)
                defense = ""
        elif line.startswith("CAMPAIGN player died") and not (scenario == "holdout" and first_deaths is not None):
            fields = dict(re.findall(r"(tracked|active)=(\S+)", line))
            active = fields.get("active", "-")
            context = active if active != "-" else "toward " + fields.get("tracked", target)
            deaths[defense or context] += 1
        elif line.startswith("RAID ") and " -> " in line:
            raids += 1
        elif line.startswith("AUTOTEST DONE:"):
            result = dict(re.findall(r"(\w+)=(\w+)", line))

    output = log.with_suffix(".out")
    engine_ok = output.exists() and f"{log.stem}: ok in " in output.read_text(errors="replace")
    clean = result.get("stuck") == result.get("stalls") == "0"
    reached = first in clears if scenario == "holdout" else result.get("zone_done") == "true"
    if scenario == "raid" and not raids:
        reached = False
    passed = engine_ok and clean and reached
    status = "clear" if passed else "incomplete"
    if not engine_ok:
        status = "unfinished or engine failure"
    opener = "first attempt clear" if first in clears else "unconfirmed"
    if first_reset is not None:
        opener = f"first reset on wave {first_reset}"
    scope = f"{result.get('objectives', '?')}/{total} objectives, deaths={result.get('deaths', '?')}"
    if scenario == "holdout":
        scope = f"{first or 'beacon not started'}, deaths through probe={sum(deaths.values())}"
    hotspots = ", ".join(f"{key} {n}" for key, n in deaths.most_common())
    return (f"{log.stem}: {status}, {scope}, stuck={result.get('stuck', '?')} "
            f"stalls={result.get('stalls', '?')}, defenses={len(clears)} "
            f"resets={sum(resets.values())} raids={raids}. First beacon: {opener}. Death contexts: {hotspots or 'none'}", passed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zones", nargs="*", help="Registered zone IDs (default: all)")
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--seconds", type=int, help="Simulated time limit per zone")
    parser.add_argument("--scenario", choices=SCENARIOS, default="day")
    parser.add_argument("--difficulty", choices=["easy", "normal", "hard", "nightmare"], default="normal")
    parser.add_argument("--report", type=Path, help="Summarize a run directory without launching Godot")
    args = parser.parse_args()
    if args.report:
        manifest = args.report / "run.json"
        if manifest.exists():
            saved = json.loads(manifest.read_text())
            scenario = saved["scenario"]
            logs = [args.report / f"{zone}.log" for zone in saved["zones"]]
        else:
            logs = sorted(args.report.glob("*.log"))
            scenario = next((s for s in SCENARIOS if f"-{s}-" in args.report.name), args.scenario)
        if not logs:
            parser.error("No logs in report directory")
        reports = [summarize(log, scenario) for log in logs]
        for message, _ in reports:
            print(message)
        return int(not all(ok for _, ok in reports))

    registry = Path("scripts/campaign/zones.gd").read_text().split("const ZONES := {")[1].split("\n}")[0]
    ids = re.findall(r'^\t"([a-z0-9_]+)": \{', registry, re.M)
    zones = args.zones or ids
    if not zones or set(zones) - set(ids) or len(zones) != len(set(zones)):
        parser.error(f"Select unique registered zones from {ids}")
    if args.jobs < 1 or (args.seconds is not None and args.seconds < 1):
        parser.error("jobs and seconds must be positive")
    out = Path("build/rebalance").resolve()
    out.mkdir(parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix=f"{args.difficulty}-{args.scenario}-", dir=out))
    limits = {zone: args.seconds or (360 if args.scenario == "holdout" else 4800 if zone == "frost" else 3600)
              for zone in zones}
    (folder / "run.json").write_text(json.dumps({"difficulty": args.difficulty, "scenario": args.scenario,
                                                "zones": zones, "seconds": limits}, indent=2) + "\n")
    print(folder, flush=True)
    godot = os.environ.get("GODOT") or shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot"

    def run(zone):
        seconds = limits[zone]
        command = ["tools/ci/godot_run.sh", f"--name={zone}", "--timeout=1800", "--expect=AUTOTEST DONE:",
                   "--", "--headless", "--fixed-fps", "60", "--audio-driver", "Dummy", "--", "--autotest",
                   f"--zone={zone}", f"--difficulty={args.difficulty}", f"--seconds={seconds}", *SCENARIOS[args.scenario]]
        with tempfile.TemporaryDirectory(dir=folder) as home, (folder / f"{zone}.out").open("w") as output:
            code = subprocess.call(command, env=dict(os.environ, HOME=home, GODOT=godot, LOG_DIR=str(folder)),
                                   stdout=output, stderr=subprocess.STDOUT)
        message, passed = summarize(folder / f"{zone}.log", args.scenario)
        print(message, flush=True)
        return code == 0 and passed

    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        outcomes = list(pool.map(run, zones))
    return int(not all(outcomes))


if __name__ == "__main__":
    raise SystemExit(main())
