# Verdant Hold environment studies

## Jungle Outpost

The hero tree is the low-forked floodplain fig at the bend in the western
trail. The outpost lamp and the entrance stay visible to its right and left.
The three branch plans in [grove.gd](../../../scripts/environment/grove.gd)
share a buttressed foot. The near and far versions reuse the same branch and
spray positions. The far version bends the sprays in two sections and uses
fewer sides on the limbs. Only the outer forest thins out whole sprays.

The same figs grow at the procedural and kit sites. The level consumes
its original random draws for both. Further detail uses its own seeds.
The roots sample the terrain triangle under each flexible vertex. Their
footprints, the existing boulders and the threshold darken a separate contact
mask. Its green channel records compression down both sides of a track.
Only the renderer sees this image. The height field, two navigation maps,
cover, path and wetness grids are unchanged.

For a controlled still add one of these flags to `tools/shots.sh jungle`.

| Flag | Ground and water | Plants and loose stones | Architecture and lamps |
| --- | --- | --- | --- |
| `--jungle-pass=ground` | New | Original | Original |
| `--jungle-pass=plants` | Original | New | Original |
| `--jungle-pass=both` | New | New | Original |
| Default | New | New | New |

Use the same camera, preset, material and vegetation settings on both sides.
Vegetation cells divide the dense wave forest into 40 m sections. They do
not enable campaign visibility limits on a wave map. The procedural option
uses the same source-built meshes without the optional asset packs.

## Desert Relay

The pass frames the orange station between a broken ironstone cap and
sun-bleached snags. Bands dip at the same angle across cliff, cap and
fallen blocks. Surface relief follows the dune elevation. The channel
keeps the existing green mask and its cracked mud. Dark gravel collects
at the toe of the slopes. The wreck leaves an irregular ash stain on
the slope, evaluated with the same grit map as the windblown sand.

[Snags](../../../scripts/environment/snags.gd) generates bark sweeps,
folded yuccas and rounded cactus arms. The arm coordinates and radius
come from the same values as their capsule shapes. [Relay 02](../../../scripts/environment/relay_kit.gd)
adds grit trays, a framed awning and the dish assembly. The hauler and
downed transport use their existing transforms, including the roll of
the buried fuselage.

Compare the pass and spire with and without a forced storm. Dust veils
the sky and scatters light across shadowed parts of the canyon. Weather
timers, sight reduction and the Lancer lock distance stay the same.
Use a clean destination for each invocation of the stills tool.

```sh
tools/shots.sh desert --zone=desert --zone-clock --only=pass,spire,relay,wreck --out=build/desert-clear
tools/shots.sh desert --zone=desert --zone-clock --only=pass,spire --sandstorm --out=build/desert-storm
```

## Rebuild the tiles

Run this in an imported worktree with Godot 4.7.2 and an isolated HOME.
The first command writes the tracked runtime tiles. Append `-- silt` to
regenerate just that tile. Master heights go into ignored `build/environment`.
The source sets a per-tile seed, so single and complete bakes agree.

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
export HOME="$(mktemp -d)"
tools/ci/godot_run.sh --name=tiles --timeout=300 --expect='TILES DONE' -- \
    --headless --script tools/environment/bake.gd
tools/ci/godot_run.sh --name=import --timeout=900 -- --headless --import
```

Bark, silt, blade, sand and strata are linear images. RG holds relief, B carries value
with cavity and curvature, and A marks lichen, litter, leaf damage, lee exposure or iron oxide.
Spray is a cutout in sRGB. Use mipmaps for all tiles. Retain the channel
packing in the import sidecars.

## Reproduce a walk

[record.sh](record.sh) takes an imported project directory, a destination,
a take, a time of day and optional game flags. Invoke this copy of the driver
against both checkouts. It uses the macOS editor's embedded Metal renderer,
Movie Maker at 60 ticks per second, the player's movement and weapons, the
game mix and a clean profile for each take. A take can occupy several GB
during encoding. It needs ffmpeg, ffprobe and GNU gtimeout. The script
retains the log and the encoded clip, and checks that the clip decodes.

```sh
bash docs/art/environment/record.sh . build/candidate trail day
bash docs/art/environment/record.sh . build/candidate bank day
bash docs/art/environment/record.sh . build/candidate stalker dusk
bash docs/art/environment/record.sh . build/candidate lancer dusk
bash docs/art/environment/record.sh . build/candidate overlook dusk
bash docs/art/environment/record.sh . build/recovery lancer dusk --recover
bash docs/art/environment/record.sh . build/candidate pass day
bash docs/art/environment/record.sh . build/candidate spire dusk
```

The trail and bank are two continuous takes. The former passes the fig,
turns back and runs to the bunker. The latter follows the water and climbs
out to face the outpost. The overlook take walks both ways in the campaign.
`crossing` covers its creek. `pass` and `spire` use the Desert campaign.
Campaign clocks are held at 0.20, 0.55 and 0.75 for day, dusk and night.

The two encounters disable the wave director and stage one live opponent.
The invulnerable player follows the target and returns fire. The optional
`--recover` ending approaches the drop, waits for the pickup prompt and
checks that the player actually equips the weapon. Compare the
ROUTE, ACTION, DROP and END TICK lines before aligning the clips. These
shots check the view and sound of a real attack. They cannot establish
frame rate. Use the fullscreen harness in the project README for timings.

## Separate gameplay from decoration

The usual scene fingerprint includes decorative meshes. To compare the
gameplay layout, run this command from the new checkout once per imported
project. Change the log name each time and compare the LAYOUT records.
Use `--zone=jungle` in place of `--level=jungle` for the campaign. Repeat with
`--materials=procedural --veg=procedural`.

```sh
project="$PWD"
HOME="$(mktemp -d)" tools/ci/godot_run.sh --name=layout-new --timeout=120 \
    --expect='^LAYOUT ' -- --headless --path "$project" --fixed-fps 60 \
    --script "$PWD/docs/art/environment/layout.gd" -- --autotest --godmode \
    --level=jungle --preset=high --materials=hd --veg=kit
```

Compare the same Godot build and platform. The hashes cover the level RNG
state, collision shapes and transforms, navigation vertices and polygons,
heights, both paint masks, occupancy, cover cells, tree sites and spawns.
Run the project's level, navigation, campaign and bot tests as well.
