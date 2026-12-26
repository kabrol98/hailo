---
name: verify-change
description: Pick and run the right checks for a change to Verdant Hold (hailo), whether gameplay, weapons, enemies/AI, levels, visuals/shaders, UI/controller, perf or tooling, then land it. Use before saying a hailo change works, before opening or merging a PR, or after rebasing onto a moved main.
---

# Verify a change

Start with a playable build and passing tests. Only visual changes need
pictures. Inspect a few stills or one short `tools/film.py` clip. Keep each
review folder under 50 MB. Prepare a full evidence package only when Karan
asks (see CLAUDE.md, Review evidence).

Everything here runs headless in seconds unless noted. All Godot runs go
through `tools/test.sh`, `tools/godot.py` or `tools/probe.sh`, which add a
timeout, a log file and real pass/fail. Don't hand-roll `godot ... | grep` loops.

## Always

```bash
tools/ci/check_scripts.sh   # 3 s, after every edit: a parse error hangs Godot
tools/test.sh changed       # while working: the jobs that run what you changed
tools/test.sh full          # before pushing: what CI runs. Jobs that already passed on these files are skipped
```

A failure prints the command that brings it back: runs are seeded and
repeatable, so rerunning in the hope of green proves nothing. When a job your
change shouldn't touch goes red, compare failure rates:
`tools/test.sh --only='^job$' --repeat=20`, then the same with `--ref=origin/main`.

## By kind of change

| Change | Also run / look at |
|---|---|
| Weapons, ammo, caches, pickups | `tools/test.sh --only='weapontest|gamerules'`; add a check to `tests/weapontest.gd` for the case you changed (e.g. partial magazines, not only full ones) |
| Enemy AI, waves, difficulty | `tools/test.sh --only=gamerules` (wave composition and the Difficulty table: when you change a rule on purpose, update `SPEC` in `tests/gamerules.gd` and the README table together), then bot runs at the waves that matter: `tools/godot.py --name=w8 -- --headless --fixed-fps 60 --audio-driver Dummy -- --autotest --godmode --wave=8 --difficulty=nightmare --seconds=300 --level=<id> --seed=1`, then compare `kills=` / `stuck=` / `stalls=` with main (both must be 0). `STUCK` / `STALL` lines name the spot |
| Level geometry / new props | `tools/test.sh --level=<id>` (leveltest names the box in the way), if visible, `tools/shots.sh <id> --only=fps` |
| Shared level code (arena.gd, atmosphere.gd, shaders.gd) | `tools/test.sh full` (every level), if visible, sample one affected view or `tools/film.py --level=<id> --ref=origin/main` |
| Visuals, shaders, lighting, fog | `tools/shots.sh <id> --only=fps --tod=day,dusk,night`; read the sheet and the L/S/C numbers (see README "Visual QA tools"). The CI `render` job only catches shader compile errors |
| UI, menus, controller | `tools/test.sh --only=padtest`; for the look, a windowed run with `--shots=<dir>` |
| A refactor or speed-up of game code | `tools/simspeed.py`: `play same` is proof the game didn't change, `work` what it saves; `tools/profile_godot.py` for where the time goes |
| Performance, hitches, frame time | the perf-investigation skill: `tools/bench.sh views --ref=origin/main` vs `--freeze`, then `tools/bench_compare.py`; fullscreen, never windowed or headless. Build-code refactors: `tools/bench.sh fp` before and after |
| Scripts in tools/ or CI | `uvx --from shellcheck-py shellcheck tools/*.sh tools/ci/*.sh`, `uvx --from actionlint-py actionlint`, `uvx ruff check --isolated --select E9,F tools`, `python3 tools/ci/test_runner.py` |

## A new kind of bug → a new check

If you fixed a bug a test could have caught, add the check in the same PR:
- a scenario: `tests/<name>.gd`, run with `--test=<name>`. Print
  `PASS`/`FAIL name (detail)` and `<NAME> DONE: N failure(s)`, and quit with the
  failure count (see `tests/navtest.gd`);
- add it to `suite_jobs()` in `tools/test.py` so CI runs it (`tools/ci/test_runner.py`
  fails on a test script no job runs).

## Landing

1. `git fetch && git rebase origin/main`, then `tools/test.sh full`. Main
   moves fast and other level and perf branches touch the same files.
2. `git status --short`: commit new `.gd.uid` / `.import` files (CI fails on
   untracked ones after import).
3. Push and open or update the PR. Wait for **CI passed**. Don't admin-merge around a red or missing check.
4. Squash-merge.
