# Shearjaw · Stalker concept 01

A jungle ambush animal fitted with a Spitter. At range the two chipped shoulder blades frame a brass muzzle. Up close, the player sees the hands open and the dark space between the tusks widen. Keep the back low enough that the gun can fire over the brow.

![Three-quarter study, jaw and gripping hand](anatomy.png)

## Sculpt priorities

- Start with a folded thigh, narrow rib cage and hanging forearms. Leave daylight between the wrists and knees. Fit the existing 1.25 m tall, 0.4 m radius Stalker capsule with eyes near the 0.85 m head target in its running stance.
- Give each side one forward-looking eye and two smaller amber eyes under a shared brow. Blink the small pair first. Keep the eyes recessed enough for the lids to close.
- Seat the long tusks in the upper skull. The short lower hook passes inside them into a gap in the upper teeth. Check clearance through the entire jaw arc. Stretch a pleated cheek membrane behind the bite.
- Build three fingers with separate knuckles. The inside digit opposes the other two. The heel of the palm takes the landing so the curved nails can stay clear.
- Grow the jade plates from the shoulder blades. Keep the brass mount separate on the spine. Check that recoil clears both plates at full stride.

![Compression, flight and asymmetric landing](pounce.png)

## First movement test

Shoot a front view from player height and a side view with a plain grey model. In the approach, keep the muzzle steady while the hips drive the stride. Fold the wrists and drop the chest as the hind legs load. Open the jaw on the screech. Reach with the fingers last. On contact, plant one palm, bend the elbow and let the hips overtake the shoulder before the next step.

The current game launches immediately at 3–7 m and requests a 0.5 s leap clip. Try the compression during the approach. A guaranteed warning beat would require a gameplay decision. Match contact to the floor event. The separate close swipe deals damage immediately inside 1.8 m, so start it at contact and spend the 0.35 s clip following through.

Check the silhouette at 20 m, 6 m and arm’s length in jungle light. Can a player tell a shot from a leap with the sound off? Resolve that before detailing the skin.

Both images are generated concept studies. Use the anatomy sheet for proportions and the pounce sheet for gesture. The lower hook and toe shapes vary between drawings.

## Painted movement study 02

Rebuild from the repository root with Blender 5.3 and FFmpeg on PATH and Godot 4.7.2 installed. Set GODOT to override the default Mac executable.

```sh
bash docs/art/shearjaw/reel.sh
```

The script writes to `build/shearjaw/`. Open `Shearjaw.blend` to edit the 30-bone rig or inspect `Shearjaw.glb` in a model viewer. The exported clip contains world travel. Play `pounce.mp4` for a side tracking shot on the left and a stationary camera at 1.62 m that pitches to follow the head on the right. The two-second pass repeats at one-third speed. The portrait is a separate rest-pose render.

At 24 fps the animal loads through frame 12, launches at 14, reaches at 21, lands at 29 and absorbs the impact through 33. The root travels 4 m in 0.625 s with a vertical launch speed of 5 m/s and gravity of 16 m/s². The compression and recovery are staged around this arc. The game decides when to leap and applies velocity immediately. Strip the forward and vertical root travel before driving this rig with the game controller.

The floor audit evaluates deformed vertices at each whole frame with 1 mm tolerance below zero. It does not check self-intersection, subframes or sloped terrain. The painted study has static eyelids and a fixed gun. Its separate sculpt pieces and dense skin need consolidation and retopology before use in a wave. No live enemy, collider or gameplay changes.

The second pass adds a brow, cheek, upper gum, distinct upper-arm and hind-leg muscle groups, and folded shoulder plates with chipped edges. The skin, keratin and horn carry vertex colors. Cycles adds fine bump detail that does not travel with the GLB. The portrait and reel use Cycles.

Use `build/shearjaw/Shearjaw.scn` for Godot preview. The packaging script enables vertex colors as albedo, saves the standalone model and reloads it to check the colors, jaw and both hands. The clip includes travel and needs an AnimationPlayer to play it. This scene contains no camera or gameplay logic. The Blender audit also rejects any unrigged mesh except the floor and verifies movement on all twelve finger joints.
