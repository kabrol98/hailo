# Sergeant Okafor

The soldier in the cutscenes, and the body every later human reuses. Okafor himself
is only a voice on the radio: the player is alone in the scenes as in play, and the
game uses this body for Lt. Abara (`last_flights`, `hulk_falls`). All of it is
made by the scripts in this folder: no downloaded mesh, scan or motion capture.

```bash
docs/art/okafor/build.sh install          # everything, into assets/characters (90 s on the Mac mini)
docs/art/okafor/build.sh motion install   # only the clips (3 s): okafor.scn stays as it is
docs/art/okafor/build.sh draft            # 1K maps, into build/okafor only
docs/art/okafor/build.sh blend            # build/okafor/Okafor.blend from the last build
```

Needs `uv`, and Blender on the PATH for the second half of the decimation and the `.blend`.

## What comes out

| File | Holds |
|---|---|
| `assets/characters/okafor.scn` | `Skeleton3D` (53 bones) with `Body` (one skinned mesh, 2 materials, 69,273 triangles, mesh LODs down to under 1,000), the VK-9 by reference on the `Weapon` bone, and an `AnimationPlayer`. Colour and normal maps 4096, ORM 2048, glow 1024, all BPTC |
| `assets/characters/okafor_clips.res` | the clips. Separate, so a new take doesn't commit 46 MB of maps again |

He faces -Z with his feet at y = 0 and stands 1.95 m tall in metres.

## Clips

60 keys a second. *Ground speed* is along his -Z: move the scene at exactly that, or his feet slide.

| Clip | Length | Loops | Ground speed | |
|---|---|---|---|---|
| Idle | 4.00 s | yes | | low ready |
| Creep | 0.96 s | yes | 1.4 m/s | crouched, gun up |
| Hold | 3.00 s | | | starts at `Creep` 0.509 s (left heel just down); knee lands 0.62 s, fist up 0.80 s |
| Look | 3.00 s | | | starts where Hold ends; faces the player (50 degrees right) from 1.05 to 2.0 s |
| Fire | 1.14 s | yes | | 12 shots, one each 0.095 s from 0 (the carbine's own rate) |
| Backpedal | 0.76 s | yes | -1.8 m/s | 8 shots, same rate |
| Thrown | 2.20 s | | | starts at Fire's stance; claw lands 0.10 s, his back 0.84 s, still from 2.0 s. The Root bone travels to x = -5.0, z = 0.55; the gun ends beside him |
| Hurt | 3.60 s | yes | | three breaths. Put a wall's face at z = 0.70 behind him; the gun lies at his right |
| Help | 2.40 s | | | left foot plants 0.55 s, hand is down 0.98 s, closes 1.12 to 1.30 s, pulls from 1.44 s. The gun is in his left hand |
| Walk | 1.06 s | yes | 1.35 m/s | upright, gun low |
| Run | 0.68 s | yes | 4.2 m/s | gun held up across him |
| Examine | 9.00 s | | | starts at Idle 0; kneels at a crate whose near face is at z = -0.62 and whose lid is 0.80 m up, wipes the lid at 1.55 to 3.70 s, leaves his hand on it from 4.2 s |
| Radio | 4.00 s | yes | | two fingers to the side of the helmet |
| Wave | 1.50 s | yes | | sends a ship away with one long arm |
| Sit | 6.00 s | yes | | on a bench 0.45 m up, hips at z = 0.12, wall at z = 0.47; turns the gun over from 0 to 3.6 s |
| Reach | 3.20 s | | | from Sit 0; throws a switch over his head at 1.52 s (hand at -0.29, 1.49, -0.32) |

The same facts are metadata on the animation library (`AnimationPlayer.get_animation_library("")`):

- `ground_speed`: clip to metres a second.
- `planted`: per clip and foot, the `[start, end]` times it is on the ground (footstep sounds).
- `held`, `grip`: when each hand is on the gun, and where the wrist then is in the gun's space.
- `shot_interval`: seconds between shots in Fire and Backpedal. Flash, tracers and sound are the cutscene's job.

## How it is made

| Script | Does |
|---|---|
| `rig.py` | joints and their axes. Limb bones point +Y down the limb and +Z at the armoured side; the left is a mirror of the right |
| `sdf.py`, `kit.py` | signed distance shapes, and the helpers the plates are built from |
| `suit.py`, `armour.py` | the undersuit, gloves and every plate, each a function that returns distances. Rigid plates belong to one bone |
| `mesh.py`, `decimate.py`, `unwrap.py` | shapes to triangles, hidden faces culled, UVs, tangents, weights |
| `bake.py`, `paint.py` | every texel is projected back on the exact shape, so panel lines and bolts need no high-poly mesh; then paint, wear, mud and markings |
| `body.py` | poses to bones: hips, feet, gun and hands are placed and the joints solved, so planted feet and gripping hands can't drift |
| `motion.py` | the clips, as functions of time |
| `skin.py` | the skinned mesh in numpy: sets a falling body on the floor |
| `package.gd` | writes the Godot scene, and checks it |

Hand joints and the grasps on the VK-9 come from `docs/art/vk9/anatomy.py`.

## Another marine

- **Colours and markings:** the `LIVERY` table at the top of `paint.py` (paint, webbing, name, number, chevrons).
- **Gear:** parts carry a `gear=` tag in `armour.py`. Leave one out, or add a function with `@part`.
- **Motion:** any body with this skeleton plays `okafor_clips.res`. Add a clip with `@clip` in `motion.py`.

## Looking at it

```bash
py=build/okafor/venv/bin/python; scn=--scene=res://assets/characters/okafor.scn
$py docs/art/okafor/look.py model out.png $scn --tod=day,dusk          # 1.5, 3 and 8 m in the jungle
$py docs/art/okafor/look.py strip out.png $scn --clip=Hold --view=front
$py docs/art/okafor/look.py film out.mp4 $scn                          # every clip
$py docs/art/okafor/check.py                                           # foot slide and jumps, as numbers
tools/test.sh --only='^charactertest$'
```
