# The Thorn

## Field guide

Run this command from the repository root.

```sh
bash docs/art/thorn/play.sh guide
```

The guide opens on Cleftcrest. Add `--subject=rime` to start on a
different specimen. It uses the same packed meshes, textures, bones and
clips as the game. It opens before any level is built and leaves game saves,
preferences and the campaign clock alone. No Blender or optional packs
are required.

| Action | Control |
|---|---|
| Change specimen | Click a name or press `[` / `]` |
| Change motion | Click a take or use Up / Down |
| Pause and scrub | Space, then drag the amber line |
| Step one sample | Left / Right |
| Inspect an angle | Drag to orbit, right-drag to pan, wheel or pinch to zoom |
| Return to the starting angle | R |
| Follow the head or core | Detail |
| Turntable | T |
| Hear the species and action cues | M |
| Remove or restore an apex's independent parts | B |
| Inspect the surface | D cycles between lit, clay, base color, normals and roughness |
| Hide or restore the interface | H |
| Exit | Esc |

The studio fits each animal in the frame. The combat maps show its actual
size. The clips here play individually. The game layers aiming, foot
placement, reaction to damage and weapon operation over them. Boss
controllers drive the breakable parts and decide when a target takes damage.
Removing a plate in the guide changes only the display.

## Play a training round

The launcher keeps settings, scores and saves in separate profiles under
`build/thorn/profiles`. It starts each playable profile on High with Low
shadows, except `high` which keeps the High preset intact. Subsequent
changes in Settings stick.

```sh
bash docs/art/thorn/play.sh range
bash docs/art/thorn/play.sh range --subject=lancer
bash docs/art/thorn/play.sh hunt
bash docs/art/thorn/play.sh wave
bash docs/art/thorn/play.sh high
```

`range` cycles through all six regular enemies on the Jungle Outpost trail.
Each kill starts a short pickup window. The next round returns you to
your firing position. The Howler has one destructible alarm spore to run
to. A banner tells you if it reached the spore. Add `--subject=lancer` to
repeat one opponent.

`hunt` opens a choice of five live campaign bosses. To go straight to one,
use `jungle`, `frost`, `desert`, `meridian` or `hulk` in place of `hunt`.
Each hunt starts with a fresh practice save. The Hulk rehearsal starts
inside the sealed chamber at the Colossus's legs. The regular campaign
still requires the objectives and gates.

You are invulnerable in the range and the hunts. Range scores never count
toward your personal best. Hunts share a separate rehearsal slot that resets
at launch. Returning home restores the regular campaign slot. `wave` and
`high` start ordinary Nightmare wave 10 with damage on. Use the pause menu
to exit.

## Models and behavior

| Role ID | Specimen | What to look for |
|---|---|---|
| `trooper` | Cleftcrest | Paired crest, a moving shoulder brace and a Repeater that kicks while the feet keep strafing. |
| `bulwark` | Cragback | Broad forelimbs, layered brow plates, a shoulder mortar and a two-handed ground slam. |
| `lancer` | Needlewing | A suspended lance under the body, active fins, and a targeting beam that turns white at lock. |
| `howler` | Reedcall | A long running stride and a throat sac that swells with the alarm call. |
| `sentry` | Bellmaw | Rooted trunk, folding crown, forward spit and a rear weak point. |
| `brood_mother` | Brood Mother | Four independent sacs on a quadruped with separate rush and stomp poses. |
| `rime` | Rime | Four armored covers, four cores and a two-fist strike on the ice. |
| `lancer_spire` | Lancer Spire | A separate pylon and crystal. The encounter places three copies around the mesa. Armored petals part above the core. |
| `spine` | The Spine | Three vulnerable roots along the tower, floor-level tendrils and an opening crown. |
| `colossus` | Thorn Colossus | Four breakable knees. The feet, body and legs follow the encounter as it walks and collapses. |

The sixth regular enemy is `stalker`. Its [Shearjaw project](../shearjaw/README.md)
contains the original rig, training encounter and four additional studio takes.

## Rebuilding

Tested with Blender 5.3.1, Godot 4.7.2, Python 3 and a C++17 compiler with
zlib. Put `blender` on PATH and set `GODOT` if using a different executable.
Run from the repository root. Each Blender process builds one rig at a
time. Omit the role list to build all ten.

```sh
# Fast study with a smaller atlas. Stays in build/thorn/draft-trooper.
bash docs/art/thorn/forge.sh draft trooper

# Full builds with the five standard camera angles.
bash docs/art/thorn/forge.sh game bulwark sentry

# Full build without stills.
ANGLES= bash docs/art/thorn/forge.sh game rime

# Repack existing full GLBs for close inspection or gameplay.
bash docs/art/thorn/forge.sh studio rime
bash docs/art/thorn/forge.sh pack rime

# Repack, verify and copy selected scenes into assets/thorn.
bash docs/art/thorn/forge.sh install bulwark sentry rime
```

`sculpt` stops after Blender. `game` writes the packed Blender file, GLB,
4K maps, clip description, reference poses, optional renders and
`Game.scn` to `build/thorn/<role>`. Only `install` changes the versioned
models. The first frame of a looping action must agree with its final frame.
The packer reloads its output and compares every joint at every authored
sample against Blender. See `build/thorn/logs/package-<role>.log` for
triangle counts and the largest positional deviation.

## Edit a performance

Each of the ten new creatures has a separate Blender control rig. If you
already have a `-controls.blend` file, start with step 2. For Shearjaw use
[its own controls](../shearjaw/README.md#pose-and-export-a-take).

1. After a full build, run `bash docs/art/thorn/forge.sh controls trooper`.
   Open `build/thorn/trooper/Cleftcrest-controls.blend` and save a copy.
   The generator verifies the rest of the performance before saving. Running
   it again replaces the generated control file.
2. The **Motion** armature holds the original actions. To change actions,
   select Motion in Object Mode, open the Action Editor and choose the base
   clip. In Blender's Text Editor, **Using the controls** lists the exact
   end frame and looping status for each clip. Keep the 60 fps time base.
3. Select **Controls** and return to Pose Mode. Use **G** on a hand or
   foot to adjust its contact. **R** rolls a heel around the ball of the
   foot. The floor outline moves the entire performance. Mint handles are
   on the creature's left, coral on its right. More controls for the shell,
   eyes and smaller joints live in Armature Data → Bone Collections.
4. Use **I** to key corrections. For a loop, start and end with matching
   poses. Keep the armature names and the **Thorn.json** text block. Save
   your copy and bake the active take.

```sh
bash docs/art/thorn/forge.sh bake "/path/to/Edited Cleftcrest.blend"
```

The command makes a new directory in `build/thorn/takes`. It prints the
exact `forge.sh view` command to inspect the edited clip in Godot. The new
GLB and `Game.scn` include the other recorded clips. The packer checks
the result against the solved controls at every sample. The edited file,
original build and installed game assets stay untouched.

## Art pipeline

- `tissue.py`, `limbs.py` and `ordnance.py` build the anatomy, plates,
  membrane surfaces and carried weapons. Each species module sets the
  silhouette, bone hierarchy and proportions in meters.
- `performance.py` and `apex_motion.py` produce the 60 Hz tracks. The
  contact solver moves a planted foot backwards at the intended ground
  speed. In combat the first step starts at mid-stance. When switching
  between Walk and Run, the controller matches how far the supporting
  foot has travelled and advances both clips by ground distance. A final
  correction keeps the foot on the terrain. `rostertest` drives all three
  walkers from rest in each direction and checks for sliding.
- `pigments.h` supplies the color, wear and surface response per species to
  the shared [atlas baker](../shearjaw/bake.cpp). The game uses mipmapped
  2048² BPTC maps for base color, tangent-space normals and packed AO,
  roughness and metalness.
- `package.gd` separates each boss target from the skin before generating
  the distance meshes. The three guns share the skin's textures and the
  barrel and cradle geometry. Keep the surface order of cuticle, eyes and
  signal intact when changing the mesh.
- [Runtime code](../../../scripts/thorn/) samples the controller's existing
  phases and tracks hits. [EnemyFactory](../../../scripts/enemy_factory.gd)
  handles waves, reinforcements, patrols and summons. The
  [audio notes](../../../tools/audio/README.md) cover the Foley renderer.

## The Brood Mother's waking

`brood_scene.py` performs her part of the cutscene on her own rig and writes
the beats that the camera, light, dust and sound are cut to. `brood_scene.gd`
packs it into `assets/cutscene/brood_wakes.res`. After a change to the beats,
render the score and sound again too:

```sh
blender -b --disable-autoexec ~/Documents/Verdant-Hold-Art/creatures/BroodMother/BroodMother.blend \
    --python-exit-code 1 -P docs/art/thorn/brood_scene.py -- build/brood
$GODOT --headless --script docs/art/thorn/brood_scene.gd
python tools/audio/brood_wakes.py build/brood/wakes.json
```

`MISS` lines name a planted foot her leg can't reach, and by how much.

## Checks

```sh
tools/test.sh full --only='fieldguide|practice|rostertest|apexarttest|shearjawtest|thorntest|weapontest'
tools/test.sh full
```

For a visual regression check, use a separate game profile for each run.
After the worktree import, these commands render the guide and poses on
actual maps. They need a visible window. The `--proof` destination should
be an absolute directory.

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
export LOG_DIR="$PWD/build/thorn/logs"
mkdir -p "$LOG_DIR" build/thorn/home-{guide,jungle,frost}
HOME="$PWD/build/thorn/home-guide" tools/ci/godot_run.sh --name=guide --timeout=180 --expect='FIELD GUIDE OK' -- \
    --windowed --resolution 1600x900 -- --thorn-guide --proof="$PWD/build/thorn/guide"
HOME="$PWD/build/thorn/home-jungle" tools/ci/godot_run.sh --name=field --timeout=180 --expect='FIELD DONE' -- \
    --windowed --resolution 1600x900 --fixed-fps 60 --script docs/art/thorn/field.gd -- --level=jungle --preset=high --tod=day
HOME="$PWD/build/thorn/home-frost" tools/ci/godot_run.sh --name=frost --timeout=180 --expect='APEX FIELD DONE' -- \
    --windowed --resolution 1600x900 --fixed-fps 60 --script docs/art/thorn/apex_field.gd -- --zone=frost --at=landing --preset=high
```

Use the [crowded wave benchmarks](../../../README.md#benchmarking)
for real-time measurements. The guide, fixed-step captures and headless
checks do not measure gameplay frame rate.
