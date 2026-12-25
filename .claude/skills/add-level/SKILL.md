---
name: add-level
description: Build a new map/level for Verdant Hold (hailo) end to end, from the level script and registry entry through textures, tests, visual QA, card render and PR. Use when asked to add, build or design a level/map/mission, or to rework an existing level's layout or look.
---

# Add a level

Start with a playable build and passing tests. Only visual changes need
pictures. Inspect a few stills or one short `tools/film.py` clip. Keep each
review folder under 50 MB. Prepare a full evidence package only when Karan
asks (see CLAUDE.md, Review evidence).

Every level so far (desert, arctic, ship, city) followed the same 11 steps
and hit the same problems. Follow this order. README "To add a level" is the
reference for the framework itself.

## 0. Setup (once per worktree)

```bash
tools/setup_worktree.sh        # assets cloned from the main checkout + import, ~8 s
```

Read: `scripts/arena.gd` (base class: `_layout()`, `_terrain()`, `_box()`,
`_armory()`, `_ammo_cache()`, `_tower()`, `_occupy()/_is_free()`, and the
"buildings" section), `scripts/levels/desert.gd` (a compact example),
`scripts/levels.gd`, and the README "Levels" section.

## 1. Registry entry first

Add the entry to `LEVELS` and the id to the end of `ORDER` in
`scripts/levels.gd`. Copy every key the jungle entry has, **including
`intro`** (the wave 1 banner line naming where the armory and caches are).
`--test=leveltest` fails on missing keys. Optional keys: `"views"` (QA
cameras), `atmosphere` overrides (any `TOD` key from `scripts/atmosphere.gd`,
plus `aurora`, `pollen_color`, `firefly_color`).

## 2. Textures (if new ones are needed)

```bash
python3 tools/add_polyhaven.py <id>... --use="what it's for" --dry-run   # check first
python3 tools/add_polyhaven.py <id>... --use="what it's for"
python3 tools/fetch_assets.py polyhaven_textures && $GODOT --headless --import
```

Never hand-edit or reformat `assets/manifest.json`; the tool appends in place.

## 3. Write `scripts/levels/<id>.gd`

Build the outpost with the kit in `arena.gd` rather than hand-placed boxes:
one dictionary describes the building, then

```gdscript
var z := -3.0
var b := {"z": z, "hx": 8.0, "hz": 5.5, "mat": mats.concrete}
var top := _shell(b)                  # walls, doorways, headers, roof slab; returns the roof top
_parapet(b, top, 3.4, 6.6)            # roof wall, open over the ramp (x 3.5..6.5 plus 0.1 m)
_roof_ramp(b, 5.0, top, mats.metal)   # up the back wall, footprint occupied
_armory(z - 5.5 + 0.25)               # inner face of the back wall: z - hz + t / 2
_ammo_cache("human", Vector3(6.4, 0.12, z + 3.2), PI / 2)
_awning(b, mats.canvas, Color(1.0, 0.8, 0.55), 1.0)
```

Also there: `_comms_desk()`, `_crate_stacks()`, `_lamp_posts()`,
`_container()`, `_radio_mast()`, `_dish()`, `_rod()`. The `_shell()` defaults
(`DOOR_W` 4 m doors, headers `DOOR_CLEAR` 3.1 m up) meet the bulwark rule
below; narrow a door only where the bulwark has another way round, and say so
in a comment. Add to the kit when a new structure would repeat; don't copy
and tweak another level's.

Rules that past levels broke:

- **Room for the bulwark (2.7 m tall, 1.7 m wide).** It paths on its own
  navmesh, baked for a 1 m x 2.75 m agent (`arena._bake_nav()`), so a door
  or gap on the only way to a spawn, the player spawn or a cache must be
  about 4 m wide with its header at least 3.1 m up (`_shell()`'s defaults).
  3 m wide, or a header
  at 2.9 m, leaves no path on that navmesh, and navtest fails "spawn N
  reaches the human cache" on the `nav r 1.00 x 2.75 m` map. Narrower side
  doors are fine; the other enemies use them. Low doors and ramp undersides
  wedged bulwarks on jungle, desert, arctic and ship before it had its own
  navmesh.
- Don't put the ammo caches in a room that is only reachable through low
  or narrow doors.
- Register every prop with `_occupy()` and check `_is_free()` before placing
  scatter: props overlapping ramps, doorways and each other were the most
  common code-review finding.
- Use explicit types: `var x: float = d["k"]`, not `var x := d["k"]`. The
  `:=` form is a parse error, and a parse error makes Godot hang rather than exit.
- Keep shared-code edits (arena.gd, atmosphere.gd, shaders.gd) additive and
  opt-in per level, so jungle and desert don't change.

## 4. Test, then iterate

```bash
tools/test.sh --level=<id>                 # navtest, leveltest, bot run for this level (~10 s)
grep -E 'FAIL|STUCK|STALL' build/test-logs/*<id>*.log
```

leveltest names the exact spot and the box in the way (`too low at (x, y, z)
… under box …`). Fix the geometry; don't add the level to `KNOWN` in
`tests/leveltest.gd`. `STUCK <type> at …` lines in the bot log are where
enemies stop getting anywhere (they fail the bot run, as do `STALL` lines).

## 5. Look at it

```bash
tools/shots.sh <id> --only=fps              # day/dusk/night → build/shots/<id>/sheet.jpg
```

Open the sheet with the Read tool. Check the numbers under each tile.
Typical day: L 0.40–0.50, S 0.25–0.45. **Dusk has come out over-saturated and
over-fogged on every new level** (S 0.8+, C under 0.1). If so, lower that time of day's
`fog_density` / `vfog_density` or desaturate `fog` / `vfog_albedo` in the
entry's `atmosphere`. Night should still read (L ≥ 0.06). To try camera
positions, use `--view=name:x,y,z,tx,ty,tz`; once you like them, add them to the
entry's `"views"`.

## 6. Card

```bash
tools/godot.py --name=card -- --path . -- --card=<id>              # writes assets/levels/<id>.jpg (needs a window)
$GODOT --headless --import                  # creates the .jpg.import: commit both
```

Try framings with `--card-shot=x,y,z,tx,ty,tz --card-tod=… --card-out=/tmp/try.jpg`.

## 7. README

Update the "There are N levels" sentence, add a `### The map: <Name>`
section after the last map, and the Poly Haven count if you added textures.
These lines conflict when levels are built in parallel. Append only, and
expect to resolve them on rebase.

## 8. Before the PR

```bash
git fetch && git rebase origin/main
tools/test.sh full                          # all levels: shared edits can break the others
git status --short                          # commit new .gd.uid / .import files
```

Then open the PR and wait for **CI passed**. Don't admin-merge.
