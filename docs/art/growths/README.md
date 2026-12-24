# Thorn growths

Original work, made for Verdant Hold by the scripts in this folder. No third-party meshes, scans or textures.
Each file in `assets/growths/` is one mesh with its levels of detail, two compressed maps and the shared shader
`scripts/environment/growth.gdshader`. `scripts/environment/growth.gd` plants them.

| Growth | Where | Size of the model |
| --- | --- | --- |
| `pod`, `heart`, `alarm`, `seed` | `scripts/campaign/hive_part.gd` | Sphere collider of radius 1 round (0, 1, 0) |
| `hatchery`, `conduit` | `scripts/campaign/sabotage.gd` | Metres, on a cylinder 0.9 in radius and 3 high |
| `nest`, `egg_whole`, `egg_slack`, `egg_hatched` | The Brood Mother's arena in `zones/jungle.gd` | The nest is in metres, the eggs in egg radii |
| `cache`, `cell` | `scripts/ammo_cache.gd` | `cache` in metres. One `cell` per refill |
| `frozen`, `tendril` | `scripts/levels/arctic.gd`, on the Arctic map and in the Frost zone | `frozen` in capsule radii, `tendril` in metres |

| File | What it does |
| --- | --- |
| `field.py` | Distance fields, noise, tubes and blends |
| `sculpt.py` | The form of each growth, its reduction to a game mesh, its unwrap and its maps (Blender's Python, processor only) |
| `package.gd` | Compresses the maps, writes `assets/growths/<name>.res`, reopens it and checks it. Each kind's hide colours are in `SKIN` |
| `look.gd` | Stills of any growth on the jungle trail, from any side |
| `vessel.py` | The relief of the blight's veins, `assets/environment/vessel.png` |

## Rebuild

```bash
blender -b --factory-startup --python-exit-code 1 -P docs/art/growths/sculpt.py -- pod     # no name: all of them; --draft: quick
python3 tools/godot.py --name=pack --expect='GROWTHS OK' -- --headless --script docs/art/growths/package.gd -- pod
tools/test.sh --only=growthtest
```

A growth takes about a minute on eight threads, `heart` and `hatchery` three to six: their maps are 2048 pixels wide, most
others' 1024 or less. Made with Blender 5.3 and its own numpy. A change of colour needs only `package.gd`, which works on
what the last sculpt left in `build/growths/`. Git ignores that folder, so a fresh checkout needs one sculpt first.

The veins in the ground are drawn by `scripts/environment/vessels.gd` and need no Blender scene, only its numpy. Import
the picture again afterwards. The same input gives the same picture:

```bash
blender -b --factory-startup --python-exit-code 1 -P docs/art/growths/vessel.py
```

## The maps and vertex data

- `form`: the normal in object space (RGB) and how open the surface is to the sky (A).
- `mask`: tissue or hide (R), light from inside (G), worn edges (B), tone (A).
- `CUSTOM0`: how far the vertex moves at the height of a beat (XYZ) and how much soil lies on it (W).
- `CUSTOM1`: centre and radius of the larva seen through the sac. A radius of 0 means there is none.

Colour, beat, hit flash, the slope of the ground, its soil and the collapse at the end are instance uniforms, so all
copies of a growth share a material. The foot follows the terrain and the body stands upright. Only the `cache` lies on
the slope as a whole. `beacon` in `SKIN` is how much brighter slits and veins get with distance, where they are too fine
to carry the colour otherwise. The hide keeps the look it has up close.

A growth has no floor: its roots, skirt and soil run on below the ground, so nothing ends in the open on a slope.
`GROUND` in `growth.gd` says where the ground is on each model.

`growthtest` casts level rays at each growth from 16 sides, compares the visible mesh with its collider, and looks for
edges that end above the ground. Its `LIMITS` are a little over what each growth was measured at. Run it after any
change of form.
