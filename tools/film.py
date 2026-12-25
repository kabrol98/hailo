#!/usr/bin/env python3
"""Film a silent first-person walk or fight. A comparison puts the ref on the left."""
import argparse
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import godot
import test as suites

ROOT = Path(godot.ROOT)


def check(path, frames):
    count = subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=nb_frames",
        "-of", "csv=p=0", path], text=True).strip()
    if count != str(frames):
        sys.exit(f"film: expected {frames} frames in {path}, found {count}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    where = parser.add_mutually_exclusive_group(required=True)
    where.add_argument("--level")
    where.add_argument("--zone")
    parser.add_argument("--at", help="zone point of interest, e.g. pass_0")
    parser.add_argument("--ref", help="compare against this git ref")
    parser.add_argument("--fight", action="store_true", help="give the bot two live attackers")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--preview", action="store_true", help="960x540 at 15 fps (default)")
    mode.add_argument("--final", action="store_true", help="1600x900 at 60 fps")
    parser.add_argument("--seconds", type=int, default=8)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--tod", choices=("day", "dusk", "night"), default="day")
    parser.add_argument("--preset", choices=("low", "medium", "high", "ultra"), default="high")
    parser.add_argument("--out", type=Path)
    opts = parser.parse_args()
    if opts.at and not opts.zone:
        parser.error("--at requires --zone")
    if not 1 <= opts.seconds <= 120:
        parser.error("choose 1 to 120 seconds")
    for cmd in ("ffmpeg", "ffprobe"):
        if not shutil.which(cmd):
            parser.error(f"{cmd} required (brew install ffmpeg)")
    size, fps = ("1600x900", 60) if opts.final else ("960x540", 15)
    target = f"--zone={opts.zone}" if opts.zone else f"--level={opts.level}"
    out = (opts.out or ROOT / "build/film" / (target[2:].replace("=", "-") + ".mp4")).absolute()
    if out.suffix != ".mp4":
        parser.error("--out must end in .mp4")
    out.parent.mkdir(parents=True, exist_ok=True)
    (ROOT / "build").mkdir(exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
        scratch = Path(tmp)
        projects = [("after", ROOT)]
        if opts.ref:
            ref = subprocess.check_output(["git", "-C", ROOT, "rev-parse", "--verify",
                                           "--end-of-options", opts.ref + "^{commit}"], text=True).strip()
            before = scratch / "ref"
            suites.snapshot(str(before), (ROOT / "assets/third_party").exists(), ref)
            shutil.copyfile(ROOT / "tools/film.gd", before / "tools/film.gd")
            suites.import_project(str(before), out.parent, ref)
            projects.insert(0, ("before", before))
        for side, project in projects:
            path = scratch / (side + ".mp4")
            args = ["--resolution", size, "--audio-driver", "Dummy", "--fixed-fps", str(fps),
                    "--script", "res://tools/film.gd", "--", "--autotest", "--godmode", target,
                    f"--seed={opts.seed}", f"--tod={opts.tod}", f"--preset={opts.preset}",
                    "--materials=hd", "--models=kit", "--seconds=180"]
            if sys.platform == "darwin":
                args[:0] = ["--embedded", "--debug", "--rendering-driver", "metal"]
            if opts.zone:
                args += ["--clock=" + dict(day="0.20", dusk="0.55", night="0.75")[opts.tod], "--clock-scale=0"]
            if opts.at:
                args.append(f"--at={opts.at}")
            if opts.fight:
                args.append("--fight")
            result = godot.run(out.stem + "-" + side, args, timeout=1800, expects=["^FILM DONE "],
                               cwd=str(project), log_dir=out.parent, repeatable=True,
                               env=dict(FILM_FFMPEG=shutil.which("ffmpeg"), FILM_SIZE=size, FILM_SECONDS=str(opts.seconds),
                                        FILM_FPS=str(fps), FILM_OUTPUT=str(path)))
            print(result.summary, result.log, flush=True)
            if not result.ok:
                sys.exit("\n".join(result.errors))
            check(path, fps * opts.seconds)
        if opts.ref:
            path = scratch / "both.mp4"
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", scratch / "before.mp4",
                            "-i", scratch / "after.mp4", "-filter_complex", "hstack", "-c:v", "libx264",
                            "-threads", "4", "-preset", "veryfast", "-crf", "17" if opts.final else "23",
                            "-movflags", "+faststart", path], check=True)
            check(path, fps * opts.seconds)
        shutil.move(path, out)
    print(out)


if __name__ == "__main__":
    main()
