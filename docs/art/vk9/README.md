# VK-9: the gun and hands

Original work, made for Verdant Hold by the scripts in this folder. No third-party meshes, scans or textures.
`assets/vk9/VK9.scn` holds the receiver, magazine, charging handle, two gloves with sleeves, 34 bones, the solved grasps and
the baked maps. `scripts/firstperson/vk9.gd` poses it. The rack, dropped weapons and the HUD icon use the same scene with the magazine seated and the skeleton removed.

| File | What it does |
| --- | --- |
| `anatomy.py` | Dimensions of the gun and hand, joint limits, simple solids, and the solver that closes each finger on them |
| `blockout.py` | First pass: capsule gloves and a box gun, to try the reload before any modelling |
| `sculpt.py` | Flexible dark techsuit undersuit hand and wrist bellows as distance fields, meshed at 0.55 mm |
| `armour.py` | Powered-armour gauntlets, finger plates, wrist collar, broad vambrace and elbow cowling (Blender) |
| `gun.py` | Receiver, magazine, handle, sights and markings (Blender) |
| `bake.py` | Joins undersuit and armour, unwraps, skins rigidly per plate and bakes color/ORM/normal/emit maps (Blender, Cycles on CPU) |
| `package.gd` | Compresses the maps and writes the scene, then reopens it and checks it |
| `unpack.gd`, `holds.py` | The same gloves on the Thorn's guns: grasps for `scripts/firstperson/held.gd`, written to `grasps.gd` |
| `look.gd`, `look.py`, `contact.py` | Record the real viewmodel headless, draw it without a graphics card, and measure how far the gloves sink into anything |
| `tools/audio/arsenal.py` | The magazine-seat, bolt and grip sounds, cut from recordings |

## Rebuild

```bash
cd docs/art/vk9
uv run --with numpy python anatomy.py
uv run --with numpy --with scipy --with scikit-image python sculpt.py
cd ../../..
blender -b --factory-startup --python-exit-code 1 -P docs/art/vk9/bake.py --      # --draft for 1K maps
$GODOT --headless --script docs/art/vk9/package.gd -- --install
uv run --with numpy --with scipy --with soundfile python tools/audio/arsenal.py vk9_seat vk9_bolt vk9_grip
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

## The Thorn's guns

`scripts/firstperson/held.gd` puts these gloves on all six. Every one is built round the same two places to hold it, in the gun's own space
(-Z forward, metres):

- a post for the right hand, its axis from (0, -0.045, 0) to (0, -0.135, 0.028), 34 x 48 mm in section, with a spur for the first finger
  at (0, -0.055, -0.045)
- a keel for the left (all but the Spitter): a rounded underside through (0, -0.058, -0.25), 55 mm wide and 90 mm long, with 90 mm clear below

The right hand's grasp is solved on that post. The left hand's is solved on each gun's own mesh, because the bodies over the keel differ. After
changing a gun's shape, solve again. This needs no full rebuild:

```bash
$GODOT --headless --script docs/art/vk9/unpack.gd
uv run --with numpy --with scipy python docs/art/vk9/holds.py      # --dry only measures
```

It prints how far each glove sinks into each gun, and how much the web of the right thumb stretches. 1 to 4 mm is right for the first; the
second should stay below the VK-9's. Above it the web folds to a point and shows its inside to the player. A gun that isn't in `grasps.gd` gets the grasp solved on the plain keel.

## Contacts

Magazine and grip contacts should read about 2 mm: the solver lets the glove's padding give that much.
