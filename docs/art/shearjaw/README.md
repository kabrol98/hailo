# Shearjaw

Shearjaw is the showcase enemy for the Stalker in *Verdant Hold*. Overlapping jade blades on each shoulder frame the Spitter. A bright bore signals a shot. When the animal is about to jump, the muzzle goes dark, the hips sink and the hands draw back. At arm’s length the silhouette opens into six eyes, two tusks and a sweeping claw.

Shearjaw is the default Stalker from wave 1 and in campaign squads and reinforcements. The game loads [the packed scene](../../../assets/shearjaw/Shearjaw.scn) with **Settings → World → Enemy & weapon models → Animated**. It works without the optional asset packs. Choose **Procedural** for the simpler body. The separate viewer and training fight keep their settings and saves under `build/shearjaw/`.

See the [braking stance study](study/design.md) for the anatomy, motion targets and differences between the blockout and playable rig. The [engine note](study/engine.md) records the crowd comparison.

## Try it

From the repository root on a Mac with Godot 4.7.2, run either command.

```sh
bash docs/art/shearjaw/play.sh
bash docs/art/shearjaw/play.sh --duel
bash docs/art/shearjaw/play.sh --wave=10
```

**Swarm.** `--wave=10` puts you straight into Jungle Outpost on Nightmare with normal damage, the actual mixed roster and a separate player profile. This uses the checked-in asset and needs no art build. Take a fallen Stalker's Spitter with E. Its charge cell brightens as you hold fire and dims when it overheats.

On macOS you can also open `View Shearjaw.command` or `Fight Shearjaw.command` in the checkout’s `build/shearjaw/` after building a kit. The launcher builds any missing model or sound bank. On a fresh worktree run `tools/setup_worktree.sh` first. See [Rebuild](#rebuild) for the authoring tools. Set `GODOT` to override the default `/Applications/Godot.app/Contents/MacOS/Godot`.

**Viewer.** Start with *Ambush* and turn on **Sound**. Watch from **Profile** at quarter speed to see the braking foot, the late reach and the first palm contact. Switch to **Head** for the eyelids, tongue, cheek membrane and nostrils. Sound starts muted so the short cycles can repeat quietly.

| Control | Action |
| --- | --- |
| Drag, right-drag, scroll or pinch | Orbit, pan, zoom |
| Up and down | Choose an animation |
| Space, timeline, Home | Pause or resume, scrub, return to the start |
| Left and right | Step by one exported pose, 1/96 second |
| T, R | Turntable, reset view |
| M, H, Esc | Toggle sound, hide controls, exit |
| D | Cycle lit surface, clay, base color, view-space normals and roughness |

**Training fight.** Use the normal FPS controls. The player has god mode, the Stalker uses the live movement, sight, damage and attack rules, and a kill starts another encounter after 3.1 seconds. Try shooting it in midair or picking up its dropped Spitter with E. Esc opens the pause menu. Add `--tod=dusk` or `--tod=night` to change the light.

**Standalone viewer.** Unzip either archive and open `View Shearjaw.command` on macOS. Other desktops can run `godot --path . --script docs/art/shearjaw/inspect.gd` inside the extracted folder. The full kit also supports posing and exporting a take. The live fight requires the game checkout.

## What to open

All generated files live in `build/shearjaw/` and stay out of Git.

| File | Contents |
| --- | --- |
| `Review.html` | Local player for the four films and 13 stills. Drag the 360° view to turn the model. In Pounce, select a beat to pause both cameras there. Left and Right step through all 192 poses in the slow replay. |
| `reel.mp4` | 14-second Cycles short with a synchronized stereo mix. The jungle set, lens effects and speed ramp are for the film. |
| `encounter.mp4` | Godot Movie Maker recording at 2560 × 1440 and 60 fps. Scripted movement, aim and trigger input drive a fight with the real carbine. The clip ends as the dropped gun becomes available. |
| `turntable.mp4` | A seamless studio rotation with four breathing cycles under stationary lights. |
| `pounce.mp4` | Side tracking camera and a stationary 1.62 m player camera. Two seconds at speed followed by eight seconds at quarter speed. |
| `portrait.png`, `stalk.png`, `face.png`, `flight.png`, `touchdown.png` | Full-resolution jungle renders from the rig. |
| `neutral.png`, `front.png`, `profile.png`, `back.png`, `mouth.png` | Studio reference angles. |
| `field/{day,dusk,night}/` | Matched poses in the actual jungle map, including a 20 m sightline, 6 m attack cues and a player-height close-up. |
| `Shearjaw-controls.blend` | Pose Mode with 38 animator controls. Adjust the performance over the recorded actions and bake a separate playable take. |
| `Shearjaw.blend` | Original mesh, 64-bone game skeleton, actions, lighting, cameras and packed textures. |
| `Shearjaw.glb` | Portable skinned mesh and animation with lossless textures, in metres. |
| `Shearjaw.scn` | Standalone Godot model with an AnimationPlayer, mipmaps, mesh LODs, a muzzle attachment and the released Spitter mesh in metadata. |
| `maps/`, `sfx/`, `audition/` | Individual 4K maps, mono game cues and stereo tracks for pose review. |
| `Shearjaw-kit.zip`, `Shearjaw-viewer.zip` | Complete art package and smaller viewer-only archive. |

## Pose and export a take

Open `Shearjaw-controls.blend` and **save a copy** before editing. The file opens on the right wrist in Pose Mode. The base performance lives on the **Motion** armature. **Controls** holds your changes. Both use Blender’s native constraints and need no plug-ins.

1. Use **G** to lift the white wrist ring. The elbow follows. Lower the hips and the feet stay planted until a limb reaches its full extension. The small arrows behind the hocks rotate them around the balls of the feet.
2. Use **R** to turn the skull, jaw, chest, shoulder plates or gun mount. The large floor ring moves the entire performance. Coral marks the creature’s right side, mint the left.
3. In **Bone Collections**, show **Face** for the eyes and tongue or **Fingers** for each gripping joint. Pull a **Blink** handle down 5 cm to close the three eyes on that side. The lids stop at full closure even during an existing blink.
4. Press **I** to key a correction. Use **Alt G** and **Alt R** to clear location and rotation. For a loop, match the first and final poses. The timeline runs at 96 fps.
5. To choose another base clip, enter Object Mode, select **Motion** in the Outliner and choose the action in the Animation workspace’s Action Editor. Set the playback end to the last frame of that action. Return to **Controls** in Pose Mode. Correction keys carry across clips, so start a separate take for each performance.

From the checkout or the extracted full kit, bake the active clip with the following command, substituting your saved file. This step needs Blender on PATH, Bash and Godot. Keep the original rig and object names, clip lengths, scale and frame rate.

```sh
bash docs/art/shearjaw/reel.sh bake "/path/to/My Shearjaw.blend"
```

The command creates a new `build/shearjaw/take-…/` folder containing a standalone viewer, a skinned GLB and a Godot scene. It keeps the other 14 clips and the original sound cues. Open `View Shearjaw.command` there to inspect the take. If you change the timing of a contact, check the sound and the camera. Their cues still follow the original beat chart.

## Animation and game integration

The Blender rig faces +X with Z up. The imported model faces +X with Y up. The Stalker adapter rotates it by π/2 around Y to face the controller’s −Z. The rig has 64 deforming bones. Each vertex has at most four influences. All 15 clips share the same bind pose.

The pose chart runs at 48 frames per second. Each interval gets two solves, so an action opens at Blender frame 1 and chart frame *f* appears at Blender frame *1 + 2f*. The five looping clips return to their first pose.

In Blender, **Layout** opens on the painted animal. Switch to **Animation** and enter Pose Mode to edit the rig. The Action Editor shows markers for each clip. In *Ambush*, for example, jump to *Brake*, *Launch*, *Apex* and *Plant* to check the transfer of weight. Nine color-coded bone collections let you isolate the fingers, eyes and lids, muscles, weapon or other parts of the rig.

| Clip | Chart intervals | Use |
| --- | ---: | --- |
| Idle | 168 | Loop with breathing, a glance and staggered blinks |
| Alert | 72 | Intake, plate flare, open call and release |
| Walk | 28 | 2.4 m/s loop |
| Run, Gather | 18 each | 6 m/s loops with matched foot contacts and two chest heights |
| Ambush | 130 | 8.82625 m of root travel, including the sprint, braking step and pounce |
| Pounce | 96 | 4 m of root travel with anticipation and recovery |
| Leap, Land | 30, 22 | In-place flight and impact for a physics-driven actor |
| Guard | 96 | Close-range watch loop |
| Rake, Swipe | 24 each | Upward close attack and longer lateral reach |
| Shoot | 24 | Charge, 65 mm of recoil and spring return |
| Hit, Death | 16, 48 | Flinch and asymmetric forearm-first collapse |

In *Pounce*, launch is at 28 and contact is at 58. The flight lasts 0.625 s, with an initial vertical velocity of 5 m/s and gravity of 16 m/s². The right palm bears weight through 66. *Ambush* matches the pounce from its own frame 42, joining at pounce frame 8.

The duel never adds authored root travel to the character controller. It times *Gather* from sight and cooldown, starts *Leap* on launch and enters *Land* on floor contact. *Rake* enters at the strike because melee damage is immediate. An upper-body animation layer fires the gun without stopping the gait. The charge light, projectile marker and recoil slide follow the same barrel.

[adaptive_pose.gd](../../../scripts/shearjaw/adaptive_pose.gd) works after animation blending. It keeps the support foot stationary through speed changes, solves the landing arm against the terrain, makes the eyes acquire the player before the head, and applies directional hit reactions.

[stalker.gd](../../../scripts/shearjaw/stalker.gd) inherits the Stalker controller and drives both the game and the training fight. On death, [ejection.gd](../../../scripts/shearjaw/ejection.gd) throws the Spitter clear of the shoulder. It keeps the cradle and barrel geometry, rolls the gun about its long axis and seats it on the slope after two short bounces. The regular pickup handles charge, gravity, interaction and expiry.

## Surface and scope

The hero mesh has 163,036 triangles across three material surfaces. The first surface includes the body, plates, mouth, claws and hardware. The other two isolate the eyes and luminous details from the gun’s charge cell. A shared 4096 × 4096 atlas carries sRGB base color, tangent-space normals and packed occlusion, roughness and metallic channels in RGB order. The desktop Godot scene uses BPTC and mipmaps, about 64 MiB for the three shared maps. The main surface ranges from 158,176 to 4,942 triangles with automatic LODs.

The game scene keeps all 64 bones, the 11 gameplay clips, the released gun and 11 mono sounds. Its three 2048 × 2048 maps use about 16 MiB with mipmaps. Actors share geometry, animations, maps and sounds. Each has independent pose, recoil, charge and damage state.

The near mesh starts at 83,948 triangles and 71,411 vertices. The distance mesh starts at 10,780 triangles and skins 14,566 vertices. Both use Godot’s automatic index LODs. A single untextured surface casts shadows from the same skeleton at up to 9,886 triangles. The game uses the baked stride beyond 20 m and keeps independent eye tracking within 10 m.

Run `tools/test.sh --only=shearjawtest` to exercise both model settings, full wave occupancy, weapon drops, campaign elites and splitter children. The [crowd benchmarks](../../../README.md#benchmarking) cover moving fights, a full mixed wave and an animated lineup.

## Rebuild

The authoring path was tested with Blender 5.3.1, Godot 4.7.2, Python 3, `uv`, a C++17 compiler with zlib, FFmpeg with libx264, FFprobe, zip and unzip. Put `blender` on PATH. Blender supplies its own NumPy. The audio script declares its Python dependencies for `uv`. Leave space for several gigabytes of raw renders. The film uses Cycles and can take hours.

```sh
bash docs/art/shearjaw/reel.sh model
bash docs/art/shearjaw/reel.sh audio
bash docs/art/shearjaw/reel.sh game
bash docs/art/shearjaw/reel.sh smoke
bash docs/art/shearjaw/reel.sh field
bash docs/art/shearjaw/reel.sh encounter
bash docs/art/shearjaw/reel.sh stills
bash docs/art/shearjaw/reel.sh studio
bash docs/art/shearjaw/reel.sh study
bash docs/art/shearjaw/reel.sh turntable
bash docs/art/shearjaw/reel.sh film
bash docs/art/shearjaw/reel.sh kit
bash docs/art/shearjaw/reel.sh kit --viewer
```

Run `bash docs/art/shearjaw/reel.sh all` to build through the full art kit. Run `game` separately after `model` and `audio` to update the checked-in scene. The other stages write only under `build/`. `audit` checks the saved Blender file. `controls` rebuilds the animator file and tests posing. `package` reimports the GLB, reloads the Godot scene and checks that switching from different actions produces the same pose. Keep constant channels on import so the gun, muscles and face reset between actions. Use `package --uncompressed` if the desktop GPU lacks BPTC.

`model` and `bake` also compare all 1,643 poses in the reloaded scene against Blender. They measure three points per bone, including one off the bone axis to catch twist. The tolerance is 0.2 mm. Use `package --compare` to repeat the comparison using the corresponding `poses.bin`. This file is only needed for testing.

The smoke tests exercise playback, attacks, equipping the dropped weapon, three interrupted fights and a sweep of 20 possible shot timings at each of 30, 60 and 120 simulated render fps. They do not measure performance.

Use `proof`, `poses` and `angles` for quick camera checks. After an interrupted render, append `--resume` to `film`, `study` or `turntable` only if the source, rig and render settings are unchanged. The matching `cut`, `cut-study` and `cut-turntable` stages re-encode existing frames. Movie Maker uses a temporary project copy to set the recording resolution. The main project configuration stays intact. Avoid running a GPU render during the game capture.

[sculpt.py](sculpt.py) rebuilds the asset from the anatomical volumes and exports the rig. [atlas.py](atlas.py) and [bake.cpp](bake.cpp) produce the texture maps. [motion.py](motion.py) solves the poses. [timing.py](timing.py) sets the shared action and edit timing for [film.py](film.py) and [sound.py](sound.py). Save hand edits to the generated Blender file under a different name before rebuilding.

The offline set uses the repository’s CC0 Poly Haven `mud_forest`, `mossy_rock` and `dark_rock_02` materials. The game capture uses the existing Verdant Hold asset packs. The voice and effects are synthesized, with the game’s jungle ambience under the film mix.

## Concept studies

The original generated studies set the proportions and gesture. The gripping digits, lower hook and toe shapes were resolved on the moving mesh.

![Shearjaw anatomy, jaw and gripping hand](anatomy.png)

![Compression, flight and asymmetric landing](pounce.png)
