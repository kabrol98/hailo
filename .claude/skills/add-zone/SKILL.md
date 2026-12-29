---
name: add-zone
description: Build a campaign zone for Verdant Hold (hailo) end to end, from the zone script and registry entry through terrain pockets, squads, objectives, outposts, tests, bot runs and stills. Use when asked to add, build or rework a campaign zone (Desert, Frost, Meridian, the Hulk) or to add objectives, squads or set pieces to one.
---

# Add a campaign zone

Start with a playable build and passing tests. Only visual changes need
pictures. Inspect a few stills or one short `tools/film.py` clip. Keep each
review folder under 50 MB. Prepare a full evidence package only when Karan
asks (see CLAUDE.md, Review evidence).

The jungle zone (`scripts/campaign/zones/jungle.gd`) is the worked example.
The design doc's "World structure", "Objective types" and "Enemies" sections
set the counts and numbers. A zone is a level script at zone scale with data
functions the campaign controller reads. Read `.claude/skills/add-level`
first: its terrain, door and overhang rules all apply here too.

## 0. Setup

```bash
tools/setup_worktree.sh
```

Read these first:
- `scripts/campaign/zones/jungle.gd`
- `scripts/campaign/zones.gd` (the registry and `ROUTES`)
- `scripts/campaign/campaign.gd` (how the data functions are read)
- `scripts/campaign/squad.gd` (the squad spec)
- `scripts/arena.gd`: `half`, `grid_half`, `chunk_size`, `nav_y`,
  `grass_scale`, `flat_zones`, `_occupy()`, `height_at()`

## 1. Registry entry

Add the zone to `ZONES` in `scripts/campaign/zones.gd`:
- `name`
- `tier`
- `level`: the wave level whose atmosphere and texts it borrows
- `script`
- `views`: QA cameras, including an `aerial`

`tools/test.sh` finds zones from this file, so the zone gets zonetest,
awaretest, objtest, savetest, progtest and the bot jobs automatically.
The route that opens it is already in `ROUTES`.

## 2. Zone script

Extend the matching level script (`extends "res://scripts/levels/desert.gd"`)
so its set-piece builders are inherited.

In `_init()` set:

```gdscript
half = 200.0; grid_half = 240; chunk_size = 64.0
nav_y = Vector2(lowest - 2, highest + 4); grass_scale = 0.5
player_spawn = <home outpost>
```

`_layout()` follows the jungle's order: define zones, terrain, bounds, the
set pieces at their zone positions, landing pad, uplink masts, objective-site
`_occupy` calls, then scatter (trees, rocks, grass) last, so scatter avoids
everything placed before it.

Layout rules from the design doc:
- Four or five pockets split by natural walls (ridges, cliffs, ice, city
  blocks), with two or three passes between pockets.
- The main installation (capstone holdout) near the centre.
- The landing zone on the edge nearest the previous zone.
- Objectives 60 to 120 m apart.
- An impassable outer ring (the level's border terrain), never invisible walls.

Put every objective and site position in a named constant at the top of the
script. Flatten each one with `flat_zones` and keep scatter off it with
`_occupy`.

## 3. Data functions

All ids are local ("ruins"). campaign.gd prefixes the zone and kind
(`desert.hive.ruins`), and the save keys on those ids, so never rename a
shipped id.

- `squads()`: `{id, home, leash, members: [{type, post, yaw, route?, elite?}]}`.
  A guard's idle scan starts from its squad's id and its place in `members`,
  so renaming a squad or reordering members changes who looks where (and the
  indices saves use). Scenery doesn't.
  - Use `_m()` and `_patrol()` like the jungle does.
  - Garrison sizes by tier follow "Hives (clear the base)".
- `hives()`: `{id, title, center, radius, heart, pods, squads, alarms?, outpost: {name, at}}`.
- `holdouts()`: `{id, title, center, radius, groups, breaches, capstone?, outpost}`.
  Each group is `[light_count, closing_enemy]`. Use an empty string for no
  closer, otherwise `"lancer"` or `"bulwark"`. Open with at most six lights.
  Run the **rebalance** skill for a damage-enabled playthrough.
  - The zone's main installation is the one with `capstone: true` and 5 waves.
    Capturing it opens routes and pays the capstone reward.
- `uplinks()`: `{id, title, center, revealed, reveals, approaches}`.
  - Two per zone. Between them they reveal most of the zone.
- `sites()`: `{id, kind (nest/pod/cache/intel), title, center, squads?, text?, reveals?}`.
  - Intel `text` lines are `"SPEAKER: line"`. Aim for 5 or 6 logs per zone
    that carry the story forward.
- `apex()`: the zone's boss arena (see scripts/campaign/apex.gd and bosses/).
  - A flat, open floor. Bosses don't use the navmesh.
  - The boss script talks to apex.gd through optional hooks:
    `retreat_text`, `objective_text()`, and for the bot
    `bot_spot()` (where to fight from; per weak point, not one fixed spot,
    or the bot loops behind a tower), `bot_cache()`, `bot_target()`.
  - No banners that explain the fight. Show a phase change on the boss, and
    give the start and each phase one radio line in scripts/campaign/callouts.gd
    (`<boss script>.<phase>`), rendered by tools/audio/dialogue.py.
  - `"unlock"` is the signature item id in progression.gd ITEMS; zonetest
    checks it exists.
- `sabotages()` (campaign/sabotage.gd): `{id, title, center, targets: [3 x Vector3],
  weakens: "hive.<id>" | "apex.<id>", squads, approaches, waves?, look?}`.
  Blowing one cuts a hive's reinforcements or skips a boss phase.
- `escorts()` (campaign/escort.gd): `{id, title, road: [Vector3], vehicle, hp,
  speed, ambushes: [{at, from, types}]}`. The road must be drivable end to end
  (zonetest walks it).
- Hazards, each optional, all run by campaign/hazards.gd:
  `spore_fog()` (jungle), `sandstorm()` (desert), `heat_sources()` +
  `blizzards()` (frost cold, cold.gd), `membrane_gates()` + `acid_pools()`
  (the Hulk, membranes.gd). A new hazard goes in its own script under
  hazards.gd, set up when the zone has its hook, and multiplies enemy sight
  through `hazards.weather_sight()` rather than touching the director.
- `world_events()`: optional First Night outpost and location for events.gd.
  Territorial raids run separately from holdout waves.
- `outposts()`: held from the start, normally just the landing zone.
  - Give it `"pad": true` so dropship flights leave from it.
  - The start needn't be one. Frost starts on foot and has its only pad at the
    capstone, usable once taken.
- Height: terrain is a height field, so storeys, bridges and cave roofs are
  geometry with colliders on top. Register every floor something stands on with
  `_deck(top, size)`, and give specs that storey's height as their y (0 is the
  ground). Frost (`zones/frost.gd`, `scripts/environment/ice_station.gd`) does
  all of it. Give objectives a `leg` to make the tracker follow a route.
- Rock walls need no pits behind them: a player who drops into one is stuck
  for good. `_settle_terrain()` in frost.gd banks them up.
- Optional: an outpost can show held, damaged and lost from across a clearing.
  Add its id to `SITES` in `scripts/campaign/outposts/dressing.gd`; the header
  there explains the fields. eventtest checks the Crash Site's: footing on the
  roof, head room, no colliders, no random draws, nothing new in the save.
- `pois()`: named spots every enemy size must reach (zonetest), and `--at=` targets.
- `hollows()`: spots where the coarse navmesh floats over a dip, each with a
  post to walk to (zonetest walks a trooper out of each). Add one for every
  dip where a bot run reports STUCK enemies.

## 4. Check it, in this order

1. `tools/test.sh --only=scripts`. A parse error hangs Godot; see CLAUDE.md.
2. `tools/test.sh full --only='zonetest-<id>'`: every POI reachable on both
   navmeshes, bulwark clearance, hollows. Fix the geometry; never add KNOWN
   entries.
3. `tools/test.sh full --only='<id>'`: the bot hive, holdout and campaign
   jobs. The system tests (awaretest, elitetest, objtest, savetest, progtest,
   apextest, eventtest) run on the jungle only, against its ids and spots.
   Give a zone's own systems (its boss, a new objective kind, its hazard) a
   test of their own and add it to `own` in `suite_jobs()` in tools/test.py.
   A zone that needs longer bot runs goes in `hold` and `loop` there (game
   seconds). Then `tools/test.sh full --zone=<id> --record`, so CI's shards
   stay balanced.
4. Run the whole loop three times:
   `--autotest --godmode --zone=<id> --seconds=3600`. Every objective must
   complete, with `stuck=0 stalls=0` and no ERROR lines. A STUCK line names a
   spot: fix that spot (a hollow, a door, a prop).
5. Frame times: `tools/bench.sh` zone routes against the matching wave level
   (.claude/skills/perf-investigation).
   - Build time under 10 s; check the `Zone chunks:` line.
6. Check fog and visibility with `tools/shots.sh --zone=<id> --zone-clock --only=fps`
   (day, dusk and night). For motion use `tools/film.py --zone=<id>` instead.
7. Wave mode unchanged: `tools/bench.sh fp` on all five levels if you touched
   a level script or arena.gd.

## Balance

- Garrison sizes per tier: the design's "Hives" table (tier 1: 10 to 14). The
  first hive a player meets is the onboarding fight; keep it at the low end.
- Easy and Normal cap live pod reinforcements at two. Above tier one,
  hives stagger their reserves. Use `guard_watch` in metres to keep a
  neighboring route clear of a crowded perimeter.
- Use the **rebalance** skill to check a fresh start on Normal. Compare
  repeated deaths by location, active fight and tracked destination.
  Investigate incomplete routes and repeat noisy outcomes. The bot has
  limited tactics and enters without upgrades from previous zones.

## Known traps

- Copying a level's layout at zone scale leaves its 120 m border walls in the
  middle of the zone. Build the zone's own bounds.
- A ridge steeper than about 40° cuts the bulwark's navmesh. Passes need a
  gentle ramp, and the jungle's `_ridge_height` falls off over 14 m for that.
- Creek beds and dips float the coarse navmesh about 1 m over the ground, and
  enemies there circle their waypoint. `enemy.gd` corrects `path_height_offset`
  for it; register the dip in `hollows()` so zonetest guards it.
- Squads spawn only after the navigation maps have synced; the director waits
  for that. Tests must too (see tests/stucktest.gd).
- Holdout rings need flat ground: a `flat_zones` entry of radius + 2 m.
