# Verdant Hold environment studies

See [the M4 Pro measurements](MEASUREMENTS.md) for the matched frame times,
trade-offs and commands to reproduce the comparison.

## Jungle Outpost

The hero tree is the low-forked floodplain fig at the bend in the western
trail. The outpost lamp and the entrance stay visible to its right and left.
The three branch plans in [grove.gd](../../../scripts/environment/grove.gd)
share a buttressed foot. The near and far versions reuse the same branch and
spray positions. The far version bends the sprays in two sections and uses
fewer sides on the limbs. Only the outer forest thins out whole sprays.
Beyond the perimeter, short shoots at the foot of each fig break up the
backlit silhouette. Five woody stems support each thicket at the trail
entrance. Both layouts halve the size of the screen near enemy spawns.

The same figs grow at the procedural and kit sites. The level consumes
its original random draws for both. Further detail uses its own seeds.
The roots sample the terrain triangle under each flexible vertex. Trunks
continue below their downhill edge, with the same bark scale underground
and above. Broad patches of litter under the outer trees are painted at
one pixel per metre before the finer four-pixel-per-metre pass. The roots'
footprints, the existing boulders and the threshold darken a separate contact
mask. Its green channel records compression down both sides of a track.
Only the renderer sees this image. The height field, two navigation maps,
cover, path and wetness grids are unchanged.

For a controlled still add one of these flags to `tools/shots.sh jungle`.

| Flag | Ground and water | Plants and loose stones | Architecture and lamps |
| --- | --- | --- | --- |
| `--jungle-pass=control` | Original | Original | Original |
| `--jungle-pass=ground` | New | Original | Original |
| `--jungle-pass=plants` | Original | New | Original |
| `--jungle-pass=both` | New | New | Original |
| Default | New | New | New |

Use the same camera, preset, material and vegetation settings on both sides.
The control keeps the current renderer and the same pollen and fireflies.
The motes fade as they approach the camera and reach zero opacity at
0.85 m. For the complete before-and-after comparison use the earlier
commit on the left and the default build on the right.

Vegetation cells divide the dense wave forest into 40 m sections. They do
not enable campaign visibility limits on a wave map. The procedural option
uses the same source-built meshes without the optional asset packs.
The fig and elm meshes omit the clear outer eighth on each side of the
leaf spray. If the painted silhouette changes, check alpha at both edges
of every mip level against the crown shader's 0.42 cutoff.

At the water, look for folded reeds with copper seed heads and patches
of short growth among the gravel. The stem and head respond to wind
together. The camera in the wave `creek` still is above the bank. For
a water-level check, add
`--view=stems:-24.23,0.63,45.1,-23.4,0.66,43.25,62`.

Inside, walk down the lane to the second issue bay. The same boot soles
leave pigment and a wider wet edge. Their orientation is local to the
door. The survey print on the western table uses the current level's
height and path grids. Its contour interval is 20 cm on the wave map
and 1 m in the larger campaign valley. Check it with
`--view=chart:-1.94,1.758,0.626,-2.96,1.109,0.442,67`.
Other stations use [phosphor instruments](../../../scripts/environment/signal.gdshader).
The direction finder, band levels and oscilloscope traces are decorative.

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

## Frost Array

Use `--zone=frost --zone-clock --only=road,lake`. On the access road the
cleats follow the two tread centres, 1.15 m either side of the escort
route. On the lake the same brine and snow fields blend the bank into
the level ice. [Pressure ridges](../../../scripts/environment/pressure_ice.gd)
and the vertical pieces along the glacier share a fractured profile.
The Seed's transparent casing is independent of those pieces.

Check a flag against the snow at dusk, the road in a whiteout, and the
tanks behind the fuel shed. Force a storm with `--blizzard`. Snow should
stay outside the station and remain visible through the open doors.
The stills tool carries a frozen, seeded volume of snow between cameras
and restores the weather after each clock change. For comparisons with
an older revision use the same `tests/views.gd` on both sides.

The standing and overturned wrecks share the parked snowcat kit.
Their scorch masks follow the snow under each vehicle.
The moving convoy keeps its original drive and damage model.

## Meridian

Use `--zone=meridian --zone-clock --only=precinct,arcade,square,growth`.
Follow the lane from Precinct 14 past the broken bus, then approach the
arcade from outside the fire. [Streetworks](../../../scripts/environment/streetworks.gd)
fits each grate to an existing curb and keeps it off weak floor panels. Burning windows leave a soot plume above their
lintels.
Street fires use the active hazard centres and radii.

On the wave map, trees and other shadow casters are grouped into 32 m
cells. This lets a lamp draw only the nearby blocks. Painted road markings
stay in their original groups. The campaign retains its 64 m cells.

The east crater is at (40, 1) on the wave map and (128, 1) in the
campaign, in XZ metres. [Impact](../../../scripts/environment/impact.gd)
shares the Hulk's indexed sections. Both harpoons roll back into the
armoured seed. The fractured brickwork has its own seed, so it cannot
advance street or pickup placement. Check the side of the pod from
ground level and watch for gaps under the broad end of the main blade.

## Thorn Hulk

Use `--zone=hulk --zone-clock --only=base,hatchery,corridor,heart`.
The deck's long seams follow its forward axis. The membrane's feed lines
meet a single gland. At Hatchery Pass the arched ribs stay overhead when
the seal retracts. The heart, its clamps and the pylons retain their own
damage, retraction and destruction states.

[Brood](../../../scripts/environment/brood.gd) builds each shell from
cross sections. Near and distant triangles reference the same positions,
UVs, normals and colour channels. Red codes cavity light, green the soft
tissue, blue the vein light and alpha the worn lip. Preserve the closing
rows at tips and the groove on a closed ring when changing the indices.

Acid follows the deck's actual triangles. Its shader clips at the same
horizontal radius and height ceiling used by damage checks. The visual
film has a slight lift above each vertex. Test at the sloped edge as well
as the centre using `tools/test.sh full --only=gatetest`.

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

The bake writes 16 PNGs. Twelve pack linear relief data. RG stores the slopes,
B carries the cavity and curvature shading and A has a material-specific
mask. Keep mipmaps enabled, preserve alpha as data and leave normal-map
conversion off. The remaining images carry two colour cutouts, lettering and traces
of the boot soles.

| Tiles | Detail |
| --- | --- |
| `bark`, `silt`, `blade` | Lichen, pressed leaf litter and leaf-edge damage |
| `sand`, `strata` | Lee exposure and iron bands |
| `snow`, `brine` | Scoured ice and subsurface fractures |
| `binder`, `spall` | Aggregate and cracks in pavement |
| `scutes`, `cuticle`, `froth` | Plate joints, chitin grain and bubbles |
| `spray`, `fir` | Broadleaf and conifer cutouts in sRGB |
| `tracks` | Pigment in red and damp contact in green, four metres across |
| `signs` | Sixteen shop names from the [stroke alphabet](../../../tools/environment/lettering.gd) |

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
bash docs/art/environment/record.sh . build/candidate resupply dusk
bash docs/art/environment/record.sh . build/candidate crossing night
bash docs/art/environment/record.sh . build/candidate stalker dusk
bash docs/art/environment/record.sh . build/candidate lancer dusk
bash docs/art/environment/record.sh . build/candidate overlook dusk
bash docs/art/environment/record.sh . build/recovery lancer dusk --recover
bash docs/art/environment/record.sh . build/candidate pass day
bash docs/art/environment/record.sh . build/candidate spire dusk
bash docs/art/environment/record.sh . build/candidate convoy day
bash docs/art/environment/record.sh . build/candidate lake dusk
bash docs/art/environment/record.sh . build/candidate precinct day
bash docs/art/environment/record.sh . build/candidate arcade dusk
bash docs/art/environment/record.sh . build/candidate square day
bash docs/art/environment/record.sh . build/candidate airlock day
bash docs/art/environment/record.sh . build/candidate seal day
bash docs/art/environment/record.sh . build/candidate clutch night
bash docs/art/environment/record.sh . build/candidate heart dusk
```

The trail and bank are two continuous takes. The former passes the fig,
turns back and runs to the bunker. The latter follows the water and climbs
out to face the outpost. The overlook take walks both ways in the campaign.
`crossing` covers its creek. `pass` and `spire` use the Desert campaign.
Campaign clocks are held at 0.20, 0.55 and 0.75 for day, dusk and night.

The two encounters disable the wave director and stage one live opponent.
The invulnerable player follows the target and returns fire. The optional
`--recover` ending approaches the drop, waits for the pickup prompt and
checks that the player actually equips the weapon.

The `seal` study keeps guards paused to isolate the gate. It still relies
on real ammunition, reloads, damage and the opening condition. The stuck
watcher can flag those paused guards. Use `membrane` to play the same
approach under fire. Use `hatchery` for a longer approach to the eggs.
Knockback can change the route in both of those live takes. The shorter
`clutch` ends four seconds into the live crossing, before the hit that
deflected the camera in the original longer study.

For a matched comparison check the CAMERA lines. Each contains the frame
count and a digest of the camera transform and FOV for every tick. Compare
the CLOCK, ROUTE, ACTION, DROP, PROMPT, EQUIPPED, ATTACKS and END TICK lines too. Discard a
mismatched pair or show each run independently. The frame rate in the
result is the capture rate. Use the fullscreen harness in the project
README for performance measurements.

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
Compare `next_draws` too. The wave director uses the global random stream
after level construction. A missing pigment or pulse choice can change
which enemies arrive first, even when every site and collider matches.
Run the project's level, navigation, campaign and bot tests as well.

There is one intentional difference in these hashes when comparing the
complete branch to the original game. In the Desert campaign the three
Spire plinths each had two isolated walkable triangles on top. A trooper
standing there could strafe for thirty seconds without getting back to
the mesa. The navigation bake omits those six triangles on each map.
The slab colliders and guard posts stay in place. Run `desertsystems`
to check the return path from each plinth on both maps.

## Check downhill tree bases

[roots.gd](roots.gd) reads the transforms the renderer received. Use the
Metal editor build for this check. The headless dummy renderer can return
identity transforms. Repeat with procedural vegetation and materials on
Jungle, Desert and Arctic and their campaign maps. The check excludes low
shrubs and the city, where some trees sit on concrete planters.

```sh
HOME="$(mktemp -d)" tools/ci/godot_run.sh --name=roots --timeout=120 \
    --expect='^ROOTS checked=[1-9][0-9]* exposed=0 ' -- \
    --embedded --debug --fixed-fps 60 --audio-driver Dummy --resolution 480x270 \
    --path . --script "$PWD/docs/art/environment/roots.gd" -- --autotest \
    --godmode --zone=jungle --preset=high --materials=hd --veg=kit
```

The last number is the highest point on a bottom rim relative to the
terrain in metres. A positive value marks a rim above the surface. Check
the printed position from the downhill side, then inspect the same tree
with its shadow beyond the camera's shadow distance. The crown and the
tips of individual roots still need a moving visual check.
