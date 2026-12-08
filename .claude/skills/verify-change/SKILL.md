---
name: verify-change
description: Pick and run the right checks for a change to Verdant Hold (hailo), whether gameplay, weapons, enemies/AI, levels, visuals/shaders, UI/controller, perf or tooling, then land it. Use before saying a hailo change works, before opening or merging a PR, or after rebasing onto a moved main.
---

# Verify a change

Everything here runs headless in seconds unless noted. All Godot runs go
through `tools/test.sh` or `tools/ci/godot_run.sh`, which add a timeout, a
log file and real pass/fail. Don't hand-roll `godot ... | grep` loops.

## Always

```bash
tools/test.sh            # ~20-30 s: script parse check, weapontest, padtest, gamerules, and per level navtest + leveltest + bot run
```

Before pushing, run `tools/test.sh full` (what CI runs, ~30 s locally).

## By kind of change

| Change | Also run / look at |
|---|---|
| Weapons, ammo, caches, pickups | `tools/test.sh --only='weapontest|gamerules'`; add a check to `tests/weapontest.gd` for the case you changed (e.g. partial magazines, not only full ones) |
| Enemy AI, waves, difficulty | `tools/test.sh --only=gamerules` (wave composition and the Difficulty table: when you change a rule on purpose, update `SPEC` in `tests/gamerules.gd` and the README table together), then bot runs at the waves that matter: `$GODOT --headless --fixed-fps 60 -- --autotest --godmode --wave=8 --difficulty=nightmare --seconds=300 --level=<id>`, then compare `kills=` / `stuck=` / `stalls=` with main (both must be 0). `STUCK` / `STALL` lines name the spot |
| Level geometry / new props | `tools/test.sh --level=<id>` (leveltest names the box in the way), then `tools/shots.sh <id>` |
| Shared level code (arena.gd, atmosphere.gd, shaders.gd) | `tools/test.sh full` (every level), plus `tools/shots.sh <id>` for **each** level, compared with main's sheets |
| Visuals, shaders, lighting, fog | `tools/shots.sh <id> --tod=day,dusk,night`; read the sheet and the L/S/C numbers (see README "Visual QA tools"). The CI `render` job only catches shader compile errors |
| UI, menus, controller | `tools/test.sh --only=padtest`; for the look, a windowed run with `--shots=<dir>` |
| Performance, hitches, frame time | the perf-investigation skill: `tools/bench.sh views --ref=origin/main` vs `--freeze`, then `tools/bench_compare.py`; fullscreen, never windowed or headless. Build-code refactors: `tools/bench.sh fp` before and after |
| Scripts in tools/ or CI | `uvx --from shellcheck-py shellcheck tools/*.sh tools/ci/*.sh`, `uvx --from actionlint-py actionlint`, `uvx ruff check --isolated --select E9,F tools` |

## A new kind of bug → a new check

If you fixed a bug a test could have caught, add the check in the same PR:
- a scenario: `tests/<name>.gd`, run with `--test=<name>`. Print
  `PASS`/`FAIL name (detail)` and `<NAME> DONE: N failure(s)`, and quit with the
  failure count (see `tests/navtest.gd`);
- add it to `tools/test.sh` so CI runs it.

## Landing

1. `git fetch && git rebase origin/main`, then `tools/test.sh full`. Main
   moves fast and other level and perf branches touch the same files.
2. `git status --short`: commit new `.gd.uid` / `.import` files (CI fails on
   untracked ones after import).
3. Push and open or update the PR. Wait for **CI passed**: test takes ~2 min,
   render ~10 min. Don't admin-merge around a red or missing check.
4. Squash-merge.
