# VK-9: the gun and hands

Original work, made for Verdant Hold by the scripts in this folder. No third-party meshes, scans or textures.
`assets/vk9/VK9.scn` holds the receiver, magazine, charging handle, two gloves with sleeves, 34 bones, the solved grasps and
the baked maps. `scripts/firstperson/vk9.gd` poses it. The rack, dropped weapons and the HUD icon use `Weapons.model("carbine")` instead.

| File | What it does |
| --- | --- |
| `anatomy.py` | Dimensions of the gun and hand, joint limits, simple solids, and the solver that closes each finger on them |
| `blockout.py` | First pass: capsule gloves and a box gun, to try the reload before any modelling |
| `sculpt.py` | Glove and sleeve as distance fields, meshed at 0.55 mm |
| `gun.py` | Receiver, magazine, handle, sights and markings (Blender) |
| `bake.py` | Reduces the glove, unwraps, skins and bakes the maps (Blender, Cycles on the processor) |
| `package.gd` | Compresses the maps and writes the scene, then reopens it and checks it |
| `look.gd`, `look.py`, `contact.py` | Record the real viewmodel headless, draw it without a graphics card, and measure how far the gloves sink into anything |
| `sound.py` | The magazine-seat, bolt and grip sounds |

## Rebuild

```bash
cd docs/art/vk9
uv run --with numpy python anatomy.py
uv run --with numpy --with scipy --with scikit-image python sculpt.py
cd ../../..
blender -b --factory-startup --python-exit-code 1 -P docs/art/vk9/bake.py --      # --draft for 1K maps
$GODOT --headless --script docs/art/vk9/package.gd -- --install
uv run --with numpy --with scipy --with soundfile python docs/art/vk9/sound.py
```

A rebuild gives the same meshes, bones, grasps and maps, but the packed `VK9.scn` can differ by a few bytes. Compare its contents,
not its hash.

A new pose or a change to a grasp needs only `anatomy.py` and `package.gd`. Both work on what the last full rebuild left in
`build/vk9/`, which git ignores, so a fresh checkout needs one full rebuild first. Then check the contacts:

```bash
$GODOT --headless --script docs/art/vk9/look.gd
cd docs/art/vk9
uv run --with numpy --with numba --with pillow python contact.py
uv run --with numpy --with numba --with pillow python look.py partial /tmp/partial.png --every=6
```

Magazine and grip contacts should read about 2 mm: the solver lets the glove's padding give that much.
