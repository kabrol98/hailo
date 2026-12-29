# The human guns

Original work, made for Verdant Hold by the scripts in this folder. No third-party meshes, scans or textures. Every
human gun but the VK-9 is here, and the Shrike's missile. Each file in `assets/arsenal/` is one gun: in the hand, on the
rack, on the ground and in the HUD's icon. `scripts/arsenal/arsenal.gd` loads them.

| Gun | What it is for | Known by |
| --- | --- | --- |
| P-7 Sidearm | Quick, exact, always there | Heavy slide, barrel showing |
| SK-6 Rattler | Fighting on the run, up close | Coil magazine lying on top, stubby |
| TR-3 Triad | Three rounds on one spot at middle range | Bullpup, magazine behind the grip |
| KR-4 Breacher | One room | Pump and tube under a short thick barrel |
| LR-9 Marksman | One far head at a time | Long barrel, scope, wooden stock |
| Arc Caster | Shields | White shell, open coils |
| GL-2 Shrike | One big target, steered by eye | Two tubes, red noses |
| Incinerator | Crowds within 8 m | Tank, hose, pilot light |
| RG-2 Railgun | A line of them | Two bare rails, coils |
| Mauler | Holding ground | Six barrels, belt box, held low |

| File | What it does |
| --- | --- |
| `kit.py` | Finishes, and solids with bevels: lofts, lathes, hoses, rails, sights, the shared grip |
| `guns.py` | The guns, and where each one's moving parts, muzzle and sight are |
| `build.py` | Unwraps and bakes colour, wear, occlusion and normals (Blender, processor only) |
| `package.gd` | Compresses the maps, writes `assets/arsenal/<name>.scn`, reopens it and checks it |
| `look.gd` | Stills through the game's own viewmodel: at the hip, aimed, through a reload, and from the side |
| `reel.gd` | The guns at work in a level, a fight against mixed squads, and each enemy with each of its guns |

## What the hand needs

Every gun has the VK-9's frame: bore at y 0.018, its pistol grip, and a fore end of the same section, so the grasps
solved for the VK-9 (`docs/art/vk9`) hold them all. `Body` stays put. `Action` is what the left hand works in a reload.
`Bolt`, `Spin` and `Shell` move too. `Glow` is lit from inside and `Dot` is an aiming point. `scripts/firstperson/human.gd`
has one row per gun: how it is fed, how it kicks. Meta `sight` is the point the eye lines up with.

## Rebuild

```bash
blender -b --factory-startup --python-exit-code 1 -P docs/art/arsenal/build.py -- triad      # no name: all
python3 tools/godot.py --name=pack --expect='ARSENAL OK' -- --headless --script docs/art/arsenal/package.gd -- triad
tools/test.sh --only='weapontest|arsenaltest'
```

`--draft` bakes at half size in about a minute. A final gun takes six. Git ignores `build/arsenal/`.
