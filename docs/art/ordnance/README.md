# The Thorn's guns

Original work, made for Verdant Hold by the scripts in this folder. No third-party meshes, scans or textures.
Each file in `assets/ordnance/` is one of the seven guns the wave enemies carry: on the Thorn that carries it, on the
ground, in the hand and in the weapon icon. It holds one mesh with two lower levels of detail, three compressed maps
and the shared shader `scripts/thorn/ordnance.gdshader`. `scripts/thorn/ordnance.gd` loads and drives them.

A living Thorn carries the same mesh. Its own model has a plainer gun of the same bore, length and colour, moulded in
one skin with the body but rigid on two bones of its own, `Cradle` and `Barrel`. `Ordnance.mount()` gives the creature a
skin that shrinks what hangs on those two to a point, and puts this gun on the cradle with its mouth where the old one
was. Nothing is swapped when it comes loose. A Thorn carries it larger than a hand could (a Spore Launcher twice as
large), so it comes down to the player's size as it falls (`scripts/shearjaw/ejection.gd`) and rolls onto a flank. The
`held` meta is that size, and `rests` the two ways it lies still, which `package.gd` works out from the mesh.

| File | What it does |
| --- | --- |
| `forms.py` | The form of each gun as distance fields, in the player's hand: -Z along the bore, +Y up, metres |
| `guns.py` | Surface, reduction, unwrap, baked maps and colours (Blender's Python, processor only) |
| `package.gd` | Compresses the maps, writes `assets/ordnance/<name>.res`, reopens it and checks it |

The Quillcaster, the Splinter Maw and the Gall Cannon came after the creatures, so none has one of them moulded on. Any
creature can carry any gun: `mount()` puts its grip where the standard gun's was, scaled as that one is and then by
`LARGER`, and moves the creature's muzzle to its mouth.

It borrows the noise, the surface and the unwrap from `docs/art/growths/`.

## What the hand needs

`tests/ordnancetest.gd` measures these on the finished files.

- **Grip.** A post from (0, -0.045, 0) to (0, -0.135, 0.028), an oval 34 mm wide and 48 mm deep, with a spur for the
  trigger finger in front. Nothing else within 30 mm of its axis but the body above.
- **Support.** The underside passes through (0, -0.058, -0.25) as a rounded saddle along the bore, with 90 mm clear
  below. The Spitter is held in one hand and has none.
- **Muzzle.** The bore ends where the shots start. The `reach` meta is the same as on the gun of the creature's model.
- **Sights.** Nothing stands above the line from the eye to the crosshair.

## Maps

| Map | Size | Holds |
| --- | --- | --- |
| `form` | 2048, BC7 | Normal in the gun's own space, openness |
| `skin` | 2048, BC1 | Colour |
| `matter` | 1024, BC7 | Roughness, metal, light, wet film. Light above 0.22 is a membrane with a glow behind it, below 0.2 a leak in the folds round one |

Vertices also carry how far they swell when the gun is charged, and how much of the recoil they follow.

## Rebuild

```bash
blender -b --factory-startup --python-exit-code 1 -P docs/art/ordnance/guns.py -- repeater     # no name: all seven
python3 tools/godot.py --name=pack --expect='ORDNANCE OK' -- --headless --script docs/art/ordnance/package.gd -- repeater
tools/test.sh --only=ordnancetest
```

A gun takes two to three minutes on four threads. `--draft` makes a coarse one in under one, and `--paint` changes only
the colours of what the last sculpt left in `build/ordnance/`, in seconds. Git ignores that folder, so a fresh checkout
needs one sculpt first. Made with Blender 5.3 and its own numpy.
