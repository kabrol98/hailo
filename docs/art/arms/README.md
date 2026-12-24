# The boss guns

The Brood Launcher and the Hive Lance. Original work, made for Verdant Hold by the scripts in this folder. No
third-party meshes, scans or textures. Each file in `assets/arms/` is one mesh with its levels of detail, three
compressed maps and the shader `scripts/thorn/arms.gdshader`. `scripts/thorn/arms.gd` puts it in the hand, on the
ground and in the HUD's icon.

| File | What it does |
| --- | --- |
| `tissue.py` | What the two have in common: plates, horn, sinew, forged metal, the grip and the rest for the other hand |
| `brood.py`, `lance.py` | The form of each gun, in decimetres, muzzle toward -Z |
| `build.py` | Sculpts, reduces, unwraps and bakes (Blender's Python, processor only). Uses `../growths/field.py` and `sculpt.py` |
| `package.gd` | Compresses the maps, writes `assets/arms/<name>.res`, reopens it and checks it. `LIGHT` has their two colours |

## Rebuild

```bash
blender -b --factory-startup --python-exit-code 1 -P docs/art/arms/build.py -- hive_lance     # no name: both; --draft: quick
python3 tools/godot.py --name=pack --expect='ARMS OK' -- --headless --script docs/art/arms/package.gd -- hive_lance
tools/test.sh --only=armstest
```

About five minutes for each on four threads, made with Blender 5.3 and its own numpy. A change of light needs only
`package.gd`, which works on what the last sculpt left in `build/arms/`. Git ignores that folder. A change of the
shader needs neither.

## Where hands and shots meet them

In metres, in the gun's own space. `armstest` holds both guns to it.

- The grip's axis runs from (0, -0.045, 0) to (0, -0.135, 0.028). It is an oval, 17 mm to each side and 24 mm fore and
  aft. The spur in front of it stands where a trigger would, at about (0, -0.055, -0.045).
- The other hand holds the rest under the fore body, at (0, -0.058, -0.25).
- The muzzles are where the plain guns have them: (0, 0.01, -0.45) and (0, 0, -0.84).
- Aiming, everything stays at least two degrees below the middle of the picture.

## The maps and vertex data

- `form` (2048): the normal in object space (RGB) and how open the surface is (A).
- `colour` (1024): colour (RGB) and light from inside (A). `finish` (1024): roughness, metal, clearness, wetness.
- `CUSTOM0`: of the body, how far a breath or the charge moves the vertex (XYZ), then on the launcher how much the
  swallowing moves it, on the lance how far along it is (W). Of an egg, the vertex from the egg's middle.
- `CUSTOM1`: W is 1 to 4 on the four eggs, 0 elsewhere.
- `hearts`: the larvae in the sac, or the lenses. `slots`: the places an egg takes on its way to the gullet.

`care()` in a gun's file says where triangles are worth most, and `texels()`, if it has one, where the maps are.
The lance spends them on the leaves that fill the view when aiming.

What shines in the clear parts has no geometry. The shader bends the line of sight at the surface and works out what it
passes: a curled larva, the slit in a lens, the filament in the rod. Two instance uniforms, `state` and `eggs`, carry
charge, time since the shot, what is left and which eggs are up, so one material serves every copy.
