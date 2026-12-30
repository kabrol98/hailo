# Verdant Hold

An original first-person wave-defense shooter built in Godot 4.7. You hold a jungle
outpost against escalating waves of **the Thorn**, biomechanical creatures that
come out of the jungle trails. The game builds levels and visual effects in
code and ships with an adaptive orchestral score and a synthesized sound bank.
All eleven Thorn ship with the game. Optional free CC0 packs provide
vegetation, human weapons, props, materials and backup robot models
(see [Third-party assets](#third-party-assets-not-committed)).

## Install (Apple Silicon Mac)

Prebuilt builds are attached to each [GitHub release](https://github.com/kabrol98/hailo/releases).
They need an M1 or newer Mac on macOS 11+. Install with:

```bash
curl -fsSL https://raw.githubusercontent.com/kabrol98/hailo/main/install.sh | bash
```

The script downloads the latest release and checks its SHA-256. It installs
`Verdant Hold.app` into `/Applications`, or `~/Applications` if that isn't
writable, and clears the quarantine flag so it opens without a Gatekeeper
prompt. Then launch it from Launchpad or Spotlight.

**While the repo is private** the raw URL above returns 404. Run the script
through the GitHub CLI instead (after `gh auth login`):

```bash
gh api repos/kabrol98/hailo/contents/install.sh -H "Accept: application/vnd.github.raw" | bash
```

The script then downloads the release with `gh` (or with `GITHUB_TOKEN` if
that's set).

Options, passed as environment variables or after `bash -s --`:

| | |
|---|---|
| `VERDANT_VERSION=v0.2.0` | install a specific release instead of the latest (downgrades work too) |
| `VERDANT_DIR=~/Games` | install somewhere else; an existing copy elsewhere is moved there |
| `--force` | reinstall even if that version is already installed |
| `--uninstall` | remove the app (add `--purge` to also delete settings and best scores) |

**Updating:** run the same command again.
- **Version check.** The script reads which version is installed. If it's
  already the target release, it says "Already up to date" without
  downloading anything.
- **Same location.** Otherwise it upgrades in place, wherever the app is
  installed, including a custom `VERDANT_DIR` from an earlier run.
- **Game running.** If the game is open, it offers to quit it first. Without
  a terminal to ask on, it warns that the new version is used next launch.
- **Safe swap.** The new version is staged in the same folder and swapped in
  with a rename. The old app is only deleted once the new one is in place. If
  anything fails, the old one stays untouched.
- **Settings and best scores are kept.**

e.g. `curl -fsSL …/install.sh | bash -s -- --uninstall`

The app is ad-hoc signed but **not notarized**, which needs a paid Apple
Developer account. Installing with the script or `curl` avoids the warning. If
you download the zip in a browser instead, macOS will say it "can't be
verified". Right-click the app and choose **Open**, or run
`xattr -dr com.apple.quarantine "/Applications/Verdant Hold.app"`.

## Run it from source on a Mac

1. Download **Godot 4.7 or newer** (the standard build, not .NET) from
   https://godotengine.org/download/macos/ and drag it into Applications.
   If macOS blocks it the first time, right-click the app and choose **Open**.
2. Launch Godot. In the Project Manager click **Import**, pick this folder's
   `project.godot`, then **Import & Edit**. The first import takes a few seconds.
3. *(Optional, recommended)* Download the asset packs. From this folder in
   Terminal, run `python3 tools/fetch_assets.py` (~220 MB total, under a
   minute), then reopen the project so Godot imports them. All eleven Thorn
   ship with the game. Missing pack models and vegetation use procedural versions.
4. Press **Play** (▶ at top right, or `Cmd+B`). The home screen opens. Pick **Settings** to adjust graphics or time of day, or **Deploy** to choose a level and difficulty and play.

To build the `.app` yourself, use **Project → Export → macOS** (a preset is
included). First run the template step from [Releasing](#releasing) once.

## Controls

Keyboard + mouse and controllers both work, and you can switch at any time.
Prompts and menus follow whichever you touched last. An Xbox controller pairs
with macOS over Bluetooth or plugs in by USB. PlayStation and most other
controllers Godot recognises use the same button positions.

| Action | Keyboard / mouse | Controller |
|---|---|---|
| Move | WASD / arrows | Left stick (analog: tilt gently to walk slowly) |
| Look | Mouse | Right stick |
| Fire | Left click | RT |
| Aim / zoom | Right click | LT |
| Jump | Space | A |
| Sprint | Shift (hold) | Click left stick (stays on until you stop moving forward) |
| Crouch | C / Ctrl | B |
| Reload | R | X (tap) |
| Pick up / swap weapon | E | X (hold) |
| Switch weapon | Q, mouse wheel, 1 / 2 | Y or LB |
| Throw frag grenade | G | RB |
| Melee | F / V | Click right stick |
| Flashlight (on automatically at night) | T | D-pad up |
| Pause menu | Esc | Menu |
| Mouse sensitivity down / up (saved) | `[` / `]` | Settings → Controller |

**Menus with a controller:** use the D-pad or left stick to move, A to
select, and B to go back. In Settings, LB / RB switch tabs and D-pad
left / right changes values. The mouse pointer hides while you're using the
controller.

**Controller settings** (Settings → Controller):
- **Look sensitivity.** Turning speeds up a little when you hold the stick at
  the edge, and is halved while aiming.
- **Invert Y.**
- **Stick dead zone.** Raise it if the view drifts on an older controller.
- **Aim assist.** On by default, controller only. The view slows slightly with
  an enemy under the crosshair, and aiming down sights eases onto a nearby
  target and follows it gently.
- **Vibration.** Firing, hits, shield break and nearby explosions. macOS
  doesn't pass rumble through for every controller; Xbox controllers over
  Bluetooth often get none.

Crouch and aim can each be set to **hold or toggle** under Settings → Gameplay
(applies to keyboard and controller). Unplugging the controller mid-game
pauses it.

Trackpad: two-finger click is aim. Tap-to-click works for firing if it's enabled in macOS settings.

## Audio

Settings → Display & Audio has separate master, music, dialogue, effects and ambience
sliders. Set a slider to zero to mute that layer. Headphones help locate
the Thorn by their calls, impacts and charging sounds.

In wave mode, **First Light** plays on the home screen and between waves,
**Snowfall** on death, **Summit** during fights and **Vanguard** during swarms
and the closing heavy of a paced defense.

Each campaign zone has its own score. Jungle opens with **Greenway**,
Desert with **Sun Dogs**, Frost with **Blue Hour**, Meridian with **Last Train**
and the Hulk with **Undertow**. Each has synchronized exploration, search,
combat and apex arrangements. Short lulls keep the combat music running.

Tutorial calls, field recordings, storm warnings and the finale have spoken
dialogue with captions. Listen for the headset click on live calls, static
on damaged flight recorders and clearer voices on personal logs.
The score dips under speech. Revisit a recovered
recording in **Pause → Campaign Log → Intel**. Closing the log stops replay,
and resuming the game continues any paused transmission. Muting dialogue
keeps captions visible.

Boots, bullets, energy bolts and beams respond to the surfaces they hit in
every level and campaign zone. Sand throws dust, steel sheds sparks, and
the creek ripples around your boots. The same sounds and debris accompany
turret and enemy fire. Unregistered surfaces keep the biome's footsteps
and the original impact effect.

The Timber effects bank includes four alternating shot samples, distinct boss
calls and paired footsteps per biome. The jungle, desert, arctic, city and ship
each have a stereo ambience loop and their own reverb settings. Campaign zones
use the soundscape of their base level. All audio is included in the project.
Each Thorn has a distinct breathing pattern, alert call, injury response and
attack cue. Listen for the Stalker's rapid claw taps, the Trooper's paired
steps, the Bulwark's heavy tread, the Lancer's hover pulses, the Howler's
scramble and the Sentry's turret motor. A rising sound precedes a burst or
spit. A second tone marks the Lancer's final aim lock. Breaking line of sight
can interrupt an attack. Calls behind the camera lose some high frequencies.
Movement, breathing and reactions have separate voice limits to keep attack
warnings audible in crowds. All use the Effects slider.

See [the audio tools](tools/audio/README.md) to edit and render the sources.

## Third-party assets (not committed)

Four free model packs by Quaternius and one texture set from Poly Haven, all
CC0 (public domain):

| Pack | Used for |
|---|---|
| Stylized Nature MegaKit | Trees, ferns, big-leaf plants, bushes, grass clumps, flowers, mushrooms, rocks, pebbles. They sway via the game's foliage shader. |
| Sci-Fi Essentials Kit | Ammo / grenade / health pickups, backup QuadShell and EyeDrone |
| Animated Mech Pack | Backup Trooper and Bulwark models |
| Poly Haven textures | Thirty-six photoscanned 2K PBR materials (albedo, normal, AO/roughness/metal). Jungle: grass, trail dirt, forest mud, mossy rock, bunker concrete, mossy temple stone, weathered planks, painted rusty metal, steel plate and rock face. Desert: sandy gravel, rocky trail, cracked dry mud, layered cliff rock, sandstone blocks and cracked boulder. Arctic: powder snow, trodden snow, wind-scoured snow, dark cliff rock, red box-profile cladding and worn corrugated iron. Alien ship: slate floor (chitin plates), damp rocky ground, muddy tracks (slime pools), corroded hull plate, rusty metal and a rusty tread-plate grate. City: asphalt, concrete sidewalk, herringbone paving, red brick, painted plaster, corrugated iron, rubble and rusty shop shutters. Used on the terrain, buildings, wrecks and rocks |

The four wave enemies carry weapons that detach when they die. All seven of
theirs are the same geometry on the creature, on
the ground, in the player's hands and in the weapon icons (`assets/ordnance/`,
made as described in `docs/art/ordnance/README.md`). As one falls it comes down
to the size the player holds it at (a Spore Launcher to half), then rolls onto a
flank. Each creature's own model also has a plainer gun, folded away. If a file
in `assets/ordnance/` is missing, that one is carried and dropped. The optional robot models remain available as a fallback if a creature
scene is missing.

The people in the cutscenes without armour (`assets/characters/people/`) are from
Microsoft's Rocketbox avatars, under the MIT licence beside them;
`tools/people/build.gd` prepares them.

Station decks and landing pads use a custom panel surface. Jungle grass
and city lawns have a layer of windblown blades near the camera. The grass
density and wind settings control this layer, including in procedural mode.
The two detail maps in `assets/surfaces/` ship with the game. To regenerate
them, run `godot --headless --script tools/bake_surfaces.gd` and reimport.
Keep mipmaps enabled and alpha border repair off. The deck's alpha channel
stores exposed metal.

The 16 original maps in `assets/environment/` ship in both art modes.
They cover the floodplain figs and trampled soil, desert wash, pressure
ice, broken pavement and the Hulk's shell plates. See the
[environment studies](docs/art/environment/README.md) for the source
generators, a player-height walk and the controls for comparing each layer.

The optional third-party packs are downloaded separately.

- `assets/manifest.json` (committed) pins each pack's URL, SHA-256, size,
  author and license.
- `tools/fetch_assets.py` (committed, standard-library Python) downloads the
  packs, verifies the checksum, and extracts them into
  `assets/third_party/` (git-ignored).
- If a pack is missing, the game uses procedural versions of its models
  and materials. The built-in Thorn still work. You can also switch to
  procedural visuals under **Settings → World** (*Vegetation style*,
  *Enemy & weapon models* and *Surface materials*).
- A pack can be one zip or, like the Poly Haven textures, a list of single
  files, each pinned by its own SHA-256. Loose textures get a Godot `.import`
  file written next to them (GPU compression, mipmaps, normal-map flag), so a
  headless CI import treats them as 3D textures.

Why not Git LFS? It would work, but every clone and CI run would count
against GitHub's LFS storage and bandwidth quotas. These packs are
already public, CC0 and permanently hosted, so a pinned manifest gives the
same reproducibility for free. LFS is the better fit later for assets we
create ourselves, or for anything without a stable public URL. To add a pack,
append an entry to the manifest. Get the checksum with `shasum -a 256 file.zip`.
To add Poly Haven textures, use `tools/add_polyhaven.py <asset_id>...` (see
[Visual QA tools](#visual-qa-tools)).

Assets we author ship in the checkout, including the [level cards](#levels),
audio, [Shearjaw](assets/shearjaw/Shearjaw.scn) and the other ten
[Thorn scenes](assets/thorn/). Both CI configurations use these scenes.
The large authoring files and review renders stay under `build/`. Revisit
LFS if the cost of carrying binary revisions outweighs the extra installation
and `lfs: true` checkout step in CI.

## Settings & graphics

On first launch the game recommends **High** on M1–M4 Pro, M1 Max and
base M4, **Ultra** on M2–M4 Max, Ultra chips and M5, and **Medium** elsewhere.
Change it from the home screen or the pause menu. Every option saves to
`user://settings.cfg`. A saved named preset follows its current definition.
Custom settings keep their individual values.

| Preset | Lighting and vegetation | 3D rendering |
|---|---|---|
| Low | Low shadows, no SSAO or volumetric fog, 35% grass | 67%, 1.4 MP target, FSR 1, FXAA |
| Medium | Medium shadows, SSAO, 70% grass | 80%, 2.1 MP target, FSR 1, SMAA |
| High | High shadows, SSAO, volumetric fog, 100% grass | 90%, 3 MP target, FSR 1, SMAA |
| Ultra | Fine detail, ultra shadows, SSAO, SSIL, reflections, SDFGI, high-res volumetric fog, 160% grass | Native resolution, TAA |

**Render scale** sets the desired 3D resolution. On larger displays the
**3D resolution limit** reduces the scale further, down to a floor of 50%.
For example, High renders at 1728×972 on a 1920×1080 display and 2304×1296
on a 3840×2160 display. The HUD and menus stay at display resolution.
Choose **Unlimited** to use the scale alone. **Fine detail** keeps more
mesh detail in the distance and uses full-resolution ambient occlusion when
SSAO is on. Screen-space reflections can be turned on independently.

You can also adjust shadow quality, indirect lighting, fog, glow, grass
density, wind, decals, upscaling, anti-aliasing, the frame cap, V-Sync and
fullscreen mode. Turn on *Show FPS counter* to compare.

**MetalFX** is Apple's own upscaler, and Godot 4.7 renders through Metal on
Macs. MetalFX Temporal also anti-aliases, like FSR 2. On a machine without
Metal the MetalFX choices fall back to the matching FSR. SMAA is the default
anti-aliasing on Medium and High because it smooths the alpha-cut edges of
leaves and grass, which MSAA leaves jagged.

All presets use the AgX tonemapper. It keeps the sun, muzzle flashes and the
Thorn's glow from clipping into flat colour.

**Time of day** (World tab): Day, Dusk or Night. At night the floodlights and
lamps come on, fireflies come out, the light in the Thorn's veins stands out,
and you carry a flashlight.

To add a new option, add a default to `DEFAULTS` and a row to `OPTIONS` in
`scripts/settings.gd`. The settings screen builds itself from that list.

## What's procedural

The checkout includes level cards, surface detail maps, audio and the
animated Stalker. Even without the optional packs, the game builds the
following at startup.

- **Sky shader:** gradient, sun/moon disk, drifting clouds and twinkling stars.
- **Terrain:** rolling heightmap with flat building pads, a creek bed, and
  worn dirt trails from each jungle entrance. It blends grass, dirt and mud
  textures with detail normals. With the Poly Haven pack it blends four
  photoscanned layers instead (grass, trail dirt, mud, and mossy rock on
  slopes), using each layer's AO as a height map so dirt shows between the
  grass rather than cross-fading.
- **Foliage:** canopies built from alpha-cut leaf cards (leaf textures painted
  procedurally) with soft spherical normals and backlit translucency. Palm
  fronds, ferns, reeds and grass sway in the wind.
- **Structures:** concrete, stone, wood and metal use one triplanar shader
  that adds moss creeping up from the ground and grime toward the base. With
  the Poly Haven pack the same shader maps photoscanned albedo, normal and
  AO/roughness/metal textures in world space, so there are no UV seams.
- **Effects:** an animated water shader, bullet-hole and scorch-mark decals,
  and muzzle flashes.
- **Thorn shots** (`scripts/thorn/shot.gd`) are traced in the shader inside a
  loose hull, one or two draw calls each: plasma bolts with torn tails, clear
  spore sacs lit from inside with a thread of slime, Rime's ice. The Arc
  Caster's bolt is a human one: straight, jagged and blue. All shots share their
  meshes and materials. Colour, seed and launch are instance uniforms, and the
  trails are worked out from the launch, so a shot in flight runs no script for
  its looks. Far off a sac never gets smaller than about 20 pixels (until it is
  2.4 times its own size). A bolt is only helped part of the way, so that one
  coming at you grows. The glow in the air round a shot follows the daylight.
  Acid pools and Rime's frost are skins over the terrain, and show through
  anything lying up to 0.3 m deep on it (`Shot.COVER`). The rim of a pool is
  where it stops burning. The rim of the frost is the shell's radius, and its
  blast still catches you up to half a metre outside it.
- **Blasts and bursts** (`scripts/blast/`) are five pools, animated in the
  shader, so any number of them is at most five draws. A Thorn sac bursts in its
  own colour: torn film, juice, a splash, and spots where its last drops fall. A
  grenade, a barrel or a volatile elite makes a fireball that breaks up into
  soot, with dust along the ground. The spots and the dust end where the blast
  does. A volatile elite's fuse is fire that swells in its body and licks out of
  it (`Effects.fuse()`). `Effects.burst()` reads from its colour and gravity
  whether it throws sparks, juice, shield arcs, ice, dirt or flames
  (`Blast.look_of()`); a caller that means another passes `look`. 14 or more
  pieces of dirt or ice thrown low are a heavy foot coming down, and raise dust
  to match. What bursts inside its caller's own body is drawn on the near side
  of it. No colour goes past `Blast.KEEP`, above which AgX turns it white. The
  cards take none of the engine's fog, which draws an outline round thin ones,
  and fade with the distance by its density instead.
- **Thorn skin shader** with textured chitin, a wet sheen, moonlit edges,
  pulsing elite markings and a flash around the point of impact.

## How it plays

- **Shields** recharge 4.5 s after you stop taking damage (6.3 s on
  Nightmare). **Health** does not regenerate. Red med-packs dropped by enemies
  restore it, and you get +30 between waves (+15 on Nightmare).
- **Two weapons at a time.** Switch with Y / LB / Q / mouse wheel. The HUD
  shows icons for the gun in hand (big) and the one on your back (small).
  You start with the VK-9 Carbine and P-7 Sidearm.
- **Picking up:** stand at a weapon and hold X (controller) or press E. It
  replaces the gun in your hand, which drops at your feet. Walking over a
  dropped copy of a gun you already carry takes its ammo automatically.
- **Dropped weapons disappear** after 5 waves without being touched. At most
  30 lie around at once; the oldest go first.
- Red **fuel barrels** explode when shot.

### Weapons

**Human weapons** come from the **armory rack** on the bunker's back wall.
Taken guns restock in the break before every stalker swarm (before waves 5,
10, 15...), so you can rearm for it.

| Weapon | Type | Notes |
|---|---|---|
| VK-9 Carbine | Automatic rifle, 32-round mag | All-rounder. 2.5× headshots once shields are down |
| P-7 Sidearm | Semi-auto pistol, 12-round mag | Accurate and quick to reload. Great for headshots |
| KR-4 Breacher | Pump shotgun, 6 shells, 9 pellets | Devastating up close, damage falls off past ~6 m |
| SK-6 Rattler | Submachine gun, 60-round coil on top | As straight on the run as standing still. Fades past 20 m |
| TR-3 Triad | Bullpup, 36-round mag, three rounds a pull | All three land on one spot. The rifle for heads at middle range |
| GL-2 Shrike | Twin launcher, 2 missiles | The missile flies to wherever you keep looking. Few reloads |
| LR-9 Marksman | Bolt rifle, 5-round mag, strong zoom | 75 damage per shot. For lancers and headshots |
| Arc Caster | Energy rifle, battery | Plasma bolts do 1.9× shield damage. Overheats |

Each **wave enemy** drops the weapon it carries when it dies, with a
partly charged battery (35–85%). They don't reload, and most overheat.
Plasma does extra damage to shields and less to flesh.

| Weapon | Dropped by | Notes |
|---|---|---|
| Thorn Spitter | Stalker (its standard gun) | Sidearm. Tap for quick bolts. Hold to charge a seed that curves onto targets and strips most shields in one hit |
| Thorn Repeater | Trooper (standard), Bulwark | Rapid plasma bolts. Overheats with sustained fire |
| Spore Launcher | Bulwark (standard) | Lobs explosive spores in an arc. Watch the blast radius |
| Thorn Lance | Lancer (standard) | Hold to charge, release for a long-range beam that does 90 damage |
| Quillcaster | Stalker, Trooper, Lancer | Barbs that turn toward what you aim near and stay in it. The seventh sets them all off |
| Splinter Maw | Stalker, Trooper | A fan of bone splinters that reaches 15 m. Its jaws bite twice as hard as a rifle butt |
| Gall Cannon | Bulwark, Lancer | Hold until it swells, then let go of a slow burning star with a wide blast |

The two boss guns show what they hold. The **Brood Launcher** has up to three
eggs lying ready on its back, and the next moves up after each shot. The
**Hive Lance** lights its lenses one after another as it charges. Both go
dark when they are empty.

The usual combo is to strip shields with plasma (Arc Caster or any Thorn
weapon), then switch and finish with a human gun.

### Ammo caches

The single infinite supply cache has been replaced by two limited ones:

Looking at a nearby cache shows its family and remaining refills in the HUD.

- **Human ammo cache** (crate by the bunker's east wall). It refills human
  magazines and reserves, the Arc Caster's battery and frags (to 3).
- **Alien ammo cache** (an open Thorn pod grown out of the crashed craft,
  south-east). It recharges alien weapon batteries. One charge stands in it
  for each refill left. Empty, it goes dark and folds up.

Walk into one to use it. Each has a few refills (Easy 4, Normal 3, Hard 2, Nightmare 1),
shown as dots above it. A refill is only spent once a weapon of that family
is at or below half its full load (or you're out of frags), so walking past
with a half-used magazine doesn't waste one. Both refill alongside the armory
restock, in the break before each swarm wave. Enemies
still drop ammo, frags and med-packs, and clearing a wave gives +20% reserve
ammo.

### Difficulty

Chosen on the mission screen when you deploy. It's also under Settings →
Gameplay → Difficulty, where changing it mid-run applies to enemies that
spawn afterwards.

| | Easy | Normal | Hard | Nightmare |
|---|---|---|---|---|
| Enemy damage | 60% | 100% | 140% | 175% |
| Enemy health + shields | 80% | 100% | 125% | 150% |
| Enemy accuracy / fire rate | lower / slower | — | higher / faster | highest / fastest |
| Wave size (stalkers + troopers) | 75% | 100% | 130% | 150% |
| Pace of extra bulwarks + lancers (see below) | 75% | 100% | 115% | 130% |
| Cache refills | 4 | 3 | 2 | 1 |
| Drop chance (ammo / frags / health) | higher | — | lower | lowest |
| Your shield recharge delay | 4.5 s | 4.5 s | 4.5 s | 6.3 s |
| Health for clearing a wave | +30 | +30 | +30 | +15 |

Every difficulty meets one bulwark on wave 3 and one lancer on wave 4. After
that, Normal adds a bulwark every 3 waves and a lancer every 2; the other
difficulties add them at the pace in the table, rounded down. Wave 6 brings
Easy 1 bulwark + 1 lancer, the others 2 + 2; by wave 20 it's Easy 5 + 7,
Normal 6 + 9, Hard 7 + 10 and Nightmare 8 + 11. The pace is gentler than the
wave size: each heavy is worth several stalkers or troopers and already gets
the health and damage scaling. Bulwarks and lancers make up about the same
share of an Easy wave as of a Normal one, and a slightly smaller share on
Hard and Nightmare.

Best wave and score are kept per level and difficulty. They're saved when you
die and also when you quit or leave a run from the pause menu. Changing
difficulty mid-run applies to enemies that spawn afterwards, and the run then
counts toward the easiest difficulty it was played on. To add a difficulty,
add a row to `LEVELS`, its name to `ORDER` and a line to `DESCRIPTIONS` in
`scripts/difficulty.gd`, and a choice to the Difficulty option in
`scripts/settings.gd`.

**Headshots** (ballistic weapons, once the shield is down) do 2.5× damage,
show a gold hit marker and are worth 50% more score as a kill.


### The Thorn

| Enemy | Shows up | Behaviour |
|---|---|---|
| Stalker · Shearjaw | Wave 1 | Fast and unshielded. Fires Spitter bolts on the approach, then leaps in and claws |
| Trooper · Cleftcrest | Wave 1 | Shielded, fires plasma bursts, strafes, falls back to recharge when its shield breaks |
| Bulwark · Cragback | Wave 3 | Huge shield and health, lobs explosive spores. Up close it roars and plants itself for half a second, then ground-slams: back off when it roars |
| Lancer · Needlewing | Wave 4 | Long-range sniper. A red targeting beam tracks you, then locks (turns white) just before firing, so move when it locks |

No kind carries only one weapon (`LOADOUT` in `weapons.gd`), and each fights
as its weapon asks. With a **Quillcaster** (green, a fan of spines) it keeps off
and looses a volley of homing barbs: break its line of sight before seven stand
in you. With a **Splinter Maw** (pale teeth round an amber throat) it rushes in
and coughs at a few metres. With a **Gall Cannon** (a glowing orange blister) it
plants itself and swells for over a second before a slow, heavy shot: sidestep
it. A **Bulwark with a Repeater** sprays long bursts instead of lobbing. The
glow and the sound before a shot belong to the weapon. In the first two waves
most have their standard gun.

Every fifth wave brings twice as many Stalkers. Listen for the warning at
the end of the previous wave. Waves are endless.

In the campaign, stop **Reedcall** (Howler) before it reaches an alarm
spore. Circle behind **Bellmaw** (Sentry) to hit its exposed growth. The
Brood Mother, Rime, Lancer Spire, Spine and Thorn Colossus have their own
articulated bodies and breakable targets.

**Settings → World → Enemy & weapon models** defaults to **Animated**.
Choose **Procedural** for simpler bodies and weapons, including the plain
VK-9 without hands and the plain boss guns. See the
[interactive field guide and rig notes](docs/art/thorn/README.md) to orbit
all eleven creatures, study an attack frame by frame or rebuild the art.
[Shearjaw's studio](docs/art/shearjaw/README.md) also includes an extended
training sequence and separate review clips.

Run `bash docs/art/thorn/play.sh guide` to inspect the roster, `range` to
practice against one enemy at a time or `hunt` to choose a live boss.
These shortcuts use separate profiles. They launch the same game with
`--thorn-guide` or `--thorn-practice` after the engine's `--` delimiter.
`wave` jumps into Jungle Outpost on Nightmare wave 10 with damage enabled.

### Campaign

Home screen > CAMPAIGN starts (or continues) an open-world campaign across
five zones built from the maps below at 400 m: the Jungle, the Desert, Frost,
Meridian and the Thorn Hulk. Each zone has hives to clear, holdouts to defend,
uplinks that reveal the map, intel logs, minor sites and an apex boss. The
Desert adds sabotage, Frost escorts and cold, the Hulk membrane gates and the
finale.

- **Tracker and map.** The compass marks what you know about; the tracker
  picks the nearest open objective, with the zone's big fights (its capstone
  holdout and its boss) after the rest. N / D-pad down picks another; M / View
  opens the map.
- **Outposts.** Cleared hives and held holdouts become outposts: ammo, a
  terminal (hold E / X) for the stash and upgrades, and fast travel. The main
  base's armory wall holds the weapons you've unlocked, and outlines of the rest. You
  respawn at the nearest one. Salvage you carry is banked at an outpost; die
  and you drop it in a case.
- **Moving on.** Beating a zone's boss gives its key. Dropships at a landing
  pad (the Desert's is at its relay) fly to any zone whose route is open: the Desert and Frost need the
  jungle key, Meridian the Desert and Frost capstones (their main holdouts),
  and the Hulk all four keys.
- **Cutscenes.** Seen through your own eyes, in the engine: a new campaign and
  the first landing in Meridian and the Hulk open with one, the Brood Mother's
  fight has one on either side, the Spine's fall ends in one, and the finale
  has three. The game waits while they play, and each plays once a campaign.
  Hold E / X to skip, or press Esc / Start.
- **Difficulty** is chosen when the campaign starts and can be changed at a
  terminal. The table above applies, plus salvage (1.25x on Easy), the chance
  of a night raid (15/25/35/45% times the fraction of hives left), whether an
  undefended outpost can fall, and how many enemies a hive's pods keep alive
  at full alert (2/2/5/6). A completion counts at the easiest difficulty you
  played on.
- **Hives.** On Easy and Normal, defeated guards, broken growths and damage
  to the heart survive death. Larger hives outside Jungle call in reserves
  one squad at a time. Pushing through the perimeter can still alert several
  groups by sight or sound. On Hard and Nightmare the garrison mobilizes
  together and the hive resets on death. Stop howlers before they reach an
  alarm spore to keep the hive off full alert.
- **What grows there.** A hive's magenta heart is lobed muscle, strapped down
  by its own rooted arteries. Its green spawner pods are eggs held shut by
  plates that strain apart on each beat. Cyan alarm spores are ribbed sacs
  that open in a trumpet. A yellow-green seed pod is a scorched husk, cracked
  open where it hit the ground. Destroyed, each of them slumps and sinks away.
- **Blighted ground.** Around a hive its roots break the soil: dark, wet vessels
  that part and join again, thickest near the heart, with the light of each
  heartbeat running out through them. In Meridian they pass under the kerbs and
  crack the paving. Downy spores drift in the air. Thorn shields recharge 25% faster there,
  until the hive is cleared and the roots fade. The Hulk's decks have flat veins
  of ichor instead.

### Levels

**Deploy** on the home screen opens the mission screen: pick a level card and
a difficulty, then **Deploy**. Your last choice is remembered. The home screen's
backdrop is the level you last played. Picking a different one rebuilds the
scene (a second or two) and drops you straight in.

There are five levels, the Jungle Outpost, the Desert Relay, Frost Array, the Thorn Hulk and Meridian Block (below). Each level is a
script in `scripts/levels/` that extends `scripts/arena.gd`. The base class
holds everything levels share: the terrain mesh and collision, the navigation
bake (two navmeshes on separate navigation maps: one for a 0.5 m x 2.0 m agent
that stalkers, troopers and lancers use, and one for a 1 m x 2.75 m agent
that the bulwark uses, so it never paths through a gap it can't fit; see
`_bake_nav()`), the material library, asset-pack batching, the outpost props
(armory rack, both ammo caches, watchtowers, sandbags, barrels, crates, lamp
posts, containers, radio masts, dishes) and the building kit every level's
outpost is made of (see "Buildings" in `arena.gd`): `_shell()` (walls,
doorways, headers and roof slab), `_parapet()` (roof wall with a gap where
the ramp arrives), `_roof_ramp()`, `_awning()` and `_comms_desk()`.

To add a level:

1. Write `scripts/levels/<id>.gd` extending `res://scripts/arena.gd`.
   Override `_raw_height()` for the ground shape and `_layout()` to build it.
   `_layout()` must fill `spawn_points`, set `player_spawn`, call
   `_terrain()`, and place `_armory()` and both `_ammo_cache()`s.
   Build the outpost from the building kit: describe it once as a
   dictionary (`{"z": .., "hx": .., "hz": .., "mat": ..}`) and pass it to
   `_shell()`, `_parapet()`, `_roof_ramp()` and `_awning()`. Their defaults
   give 4 m doors with headers 3.1 m up (`DOOR_W`, `DOOR_CLEAR`), which the
   bulwark fits through; the desert station is the shortest example.
   Optionally override:
   - `_make_materials()`, `_make_hd_materials()` or
     `_make_procedural_materials()` (call `super()` first), to swap entries
     in `mats`
   - `_terrain_material()`: pass `Shaders.terrain_material()` a dictionary
     like `JUNGLE_TERRAIN` in `scripts/shaders.gd`, with its own Poly Haven
     layers, colours and `wet_amount`
   - `_kit_cfg()`, to retint the vegetation pack
   To give steps and shots their own surfaces, fill in a
   `scripts/contact/surfaces.gd` while you build and keep it as `surfaces`
   (`paint()` for the shared materials, `water()`, and `plate()` for floors
   with no collider). `jungle.gd` does all three. The other levels use `Surfaces.survey()`
   to register terrain, materials and deck plates after construction.
   Set `cover_color` (what creeps up walls: moss, sand...) and `level_seed`
   in `_init()`. `scripts/levels/desert.gd` is a compact example.
2. Add an entry to `LEVELS` and its id to `ORDER` in `scripts/levels.gd`. The
   entry holds the name and text, the QA camera orbit, the card camera, and
   any atmosphere overrides: per time of day (or `"*"` for all), any key of
   `TOD` in `scripts/atmosphere.gd`, such as fog colour or the sun, plus
   `pollen_color` / `firefly_color` to recolour the drifting motes. If its
   ground turns the orange of a Stalker's hide at dusk, add the id to
   `WARM_DUSK` in `scripts/thorn/body.gd`: cool sky light then picks out
   their backs and fins.
3. Render its card: `tools/godot.py --name=card -- --path . -- --card=<id>`. This saves a 960×540
   JPEG to `assets/levels/<id>.jpg` and quits (it needs a real renderer, not
   `--headless`). To try framings without editing the entry, add
   `--card-shot=x,y,z,tx,ty,tz`, `--card-tod=day|dusk|night` and
   `--card-out=/tmp/try.jpg`. Until a card is rendered, the mission screen
   shows a gradient in the entry's `card_colors`. The home camera moves on a
   short arc around the card shot. Keep its foreground clear on both sides.
4. Run the game once in the editor (or `godot --headless --import`) so the
   JPEG gets its `.import` file, and commit both.
5. Check the enemies can get in: `godot --headless -- --navtest --level=<id>`
   checks that every spawn point has a path to the player spawn and both
   ammo caches on both navmeshes, and `godot --headless -- --test=leveltest --level=<id>` checks
   the registry entry, the level's layout and that the biggest enemies fit
   along those paths. The bulwark's navmesh needs doors on those routes to
   be about 4 m wide with headers 3.1 m up (2.7 m tall and 1.7 m wide
   itself, its navmesh keeps 1 m off every wall).
6. Run `tools/test.sh`. It picks up the new id from `ORDER` and runs the
   navmesh test, leveltest and a bot play-through on every level.
7. Look at it by day, dusk and night: `tools/shots.sh <id> --only=fps` (see
   [Visual QA tools](#visual-qa-tools)). Add a `"views"` list to the entry
   for hand-placed QA cameras; without one you get four orbit views.

### Loading screens

`assets/levels/<level>_wide.jpg` (1920 x 1080) fills the loading screen, for the
wave map and for the campaign zone in the same biome. The line under the
name is a level's `blurb` or a zone's `brief` (`scripts/campaign/zones.gd`).
Retake one with `tools/shots.sh --zone=frost --size=1920x1080 --preset=ultra
--tod=day --view=a:-84,9,118,-168,5,130,60`, then `sips -s format jpeg -s
formatOptions 82 <png> --out assets/levels/arctic_wide.jpg` and re-import.
`fieldtest` with `--field-shots=<dir>` captures all five as the game shows them.

### The map: Jungle Outpost

A concrete command bunker in the centre. A ramp on its north side leads to a
roof with a parapet. Around it are two wooden watchtowers with ramps, temple
ruins on a raised platform to the north-west, a crashed cargo craft to the
south-east, a creek to the south, and eight jungle trails where the Thorn come in.

In the campaign the same outpost stands on a rock island in a deep river gorge,
and the zone is the ring round it (`scripts/campaign/zones/jungle.gd`). North of
the water is the canopy side, high and dry: the west and east uplinks, the
temple and the relay on its cliff. South of it is the drowned side, low and wet:
the landing, the crashed ship over the gorge's edge, the creek and the Brood
Mother's clearing. Bridges, a fallen giant and a path behind the falls cross
between them, and ledges climb from the river bed to the island's top.

### The map: Desert Relay

A walled concrete relay station in a sandy basin, with a ramp up the back to a
roof holding a radio mast, a satellite dish and solar panels. The yard has
shipping containers (one stack two high), a stalled cargo truck, blast-wall
barriers, fuel tanks and two watchtowers. Sandstone temple ruins with a
colonnade and gateway lie to the north-east, and a dropship sits nose-down in a
dune to the south-west (the alien cache grows out of it). A dry riverbed runs
along the north. Rock pillars, dead trees and cacti break up the open dunes.
Canyon cliffs ring the map, and the Thorn come in through eight canyon mouths
marked by glowing Thorn spikes. The sky is a hard, pale desert blue with warm
dust haze, and there are no fireflies.

### The map: Frost Array

A polar radar station on a windswept ice shelf. The red-clad station has a
radome, a lattice mast and a dish on its roof (ramp up the back), and a living
module on steel stilts off its west side that you can fight under. Containers,
concrete barriers, a parked snowcat, a helipad and two watchtowers cover the
yard. An icebreaker sits frozen into a cracked, glossy lake to the south-west,
with a gangway up to its deck. To the east is a fuel depot with a Quonset
hangar, tanks and two snowcat wrecks, one still burning. To the north-east is a
radio mast field with guyed masts, equipment huts and a ground-station dish. To
the north-west a Thorn seed lies frozen into a crater of glacial ice, glowing
through the shards, and the alien cache grows beside it. Snow-laden pines line
the north and west. Ice cliffs with blue seracs ring the map, and the Thorn
come in through eight gaps marked by glowing spikes, along trails of red
route flags. Snow blows across the map, the dusk is pink, and at night an
aurora hangs over the station. There are no fireflies.

### The map: Thorn Hulk

The inside of a crashed Thorn mothership whose hull split open along its
spine. Five great ribs arch overhead (two of them snapped off), and the alien
sky shows between them: teal by day, a low red sun at dusk. The deck is dark
chitin plating veined with pulsing Thorn glow. A human forward base is dug
into the breach in the middle: a HESCO ring with four gates and sandbag
nests, and a prefab concrete command post holding the armory and the human
cache, with a steel ramp up to a roof deck with a comms mast. Inside the ring
are two steel floodlight towers, prefab cabins, fuel bladders and a generator.
Around it:
- **the reactor heart** (north-east): a sphere of Thorn light held up by six
  claws in a bowl of glowing fluid, with conduits running off across the deck
  and up to the ribs. The alien cache grows at its foot.
- **a collapsed bulkhead** (north-west): a deck section left standing 4.5 m
  up, reached by the fallen bulkhead plate and a debris ramp, with the torn
  bulkhead behind it.
- **the hatchery** (south-west): egg pods round pools of glowing fluid under
  arching spines.
- **the dropship that flew the base in** (south-east), nose-down and burning.

Fallen ribs, broken hull plates and chitin growths give cover in the open.
The hull walls rise steeply on every side, framed and torn ragged at the top.
The Thorn come in through eight ruptured corridors, each marked by a glowing
membrane ring and Thorn spikes. Spores drift in the air instead of fireflies,
and at night the base floodlights and the Thorn glow are most of the light.

### The map: Meridian Block

An evacuated city district on a three-by-three street grid. Police Precinct 14
holds the centre block: the armory and the human cache are on the ground floor,
a ramp up the west side climbs to the roof, and a second ramp reaches the roof
of a watch room with firing slots. Patrol cars, jersey barriers and sandbags
fill its yard. Around it are Meridian Square to the north (a dry fountain round
an obelisk, tree planters, a news kiosk and a shuttered metro entrance), a park
with a bandstand to the south, and a construction site to the west with a
two-storey concrete frame you can climb by scaffold ramps and a tower crane
over it. To the east a Thorn pod lies in a crater with a spine driven into a
tower block, and the alien cache grows at the crater's rim. The corner block
north-east of the precinct has collapsed into the junction, and a fallen slab
leads up onto what is left of its first floor. The streets hold abandoned cars,
a bus slewed across a junction, bomb craters, traffic lights and sodium
streetlights. Brick and plaster blocks ring the district, with shop fronts,
fire escapes and a few burning floors, and their windows light up at dusk and
night. The Thorn come in along the eight streets that leave the district, each
marked by a broken police line and glowing spines on the corner buildings. Day
is smoggy and overcast, dusk is orange through the smoke, and there are no
fireflies.

## Project layout

```
main.tscn            entry scene (just runs scripts/main.gd)
scripts/main.gd      world assembly, game states, applies settings
scripts/input_map.gd keyboard / mouse and controller bindings
scripts/save_data.gd the save file: best wave / score per level and difficulty
scripts/test_hooks.gd  automated test mode: --test runner, autotest lines, --shots / --showcase / --gallery / --card
scripts/settings.gd  options, presets, chip detection (drives the settings UI)
scripts/ui.gd        home / mission select / settings / controls / pause / death menus
scripts/atmosphere.gd  sky, sun/moon, post-processing, time of day, fireflies
scripts/shaders.gd   all shaders + procedural textures and foliage meshes
scripts/decals.gd    pooled bullet holes and scorch marks
scripts/nature_kit.gd  loads the optional vegetation pack, swaps in the wind shader
scripts/model_kit.gd   loads the optional robot / gun / pickup models
scripts/enemy_factory.gd  creates wave and campaign enemies with their configured models
scripts/thorn/       shared skins, gait and aiming, attacks, boss attachments and pose correction
scripts/thorn/shot.gd  the look of all they throw: bolts, spores, acid and its pools, Rime's ice, splashes, lit organs of their guns
scripts/thorn/ordnance.gd  the seven guns the Thorn carry: mesh, charge, heat, recoil, and their mount on the Thorn
scripts/thorn/quills.gd  barbs that stand in what they hit and burst together
assets/thorn/        five regular and five apex scenes with skins, animations and detachable parts
scripts/thorn/arms.gd  the sculpted Brood Launcher and Hive Lance: eggs, charge, muzzle, the light they keep on the ground
scripts/shearjaw/    Stalker animation, terrain contacts, muzzle effects and weapon release
assets/shearjaw/     self-contained Godot scene, including the Stalker's audio
assets/growths/      hive pods, hearts, alarm spores, nest eggs and other Thorn growths (how they were made: docs/art/growths/README.md)
assets/ordnance/     the Thorn's guns in the hand and on the ground (how they were made: docs/art/ordnance/README.md)
assets/arms/         the Brood Launcher and the Hive Lance (how they were made: docs/art/arms/README.md)
assets/vk9/          the first-person VK-9 and gloves (how they were made: docs/art/vk9/README.md)
scripts/showcase.gd  scripted camera paths for recording videos
assets/manifest.json third-party asset packs (fetched, not committed)
tools/fetch_assets.py  downloads + verifies the packs
tools/setup_worktree.sh  readies a fresh clone / worktree: assets (cloned from the main checkout) + import
tools/test.sh        runs every test suite in parallel, as CI does (tools/test.sh [quick|changed|full|soak])
tools/godot.py       one Godot run with real pass/fail rules, a log and a user dir of its own
tools/slots.py       the machine-wide limit on headless Godot runs; run it to see who holds the slots
tools/probe.sh       runs a few lines of GDScript in a built level (helpers: tests/probe.gd)
tools/simspeed.py    CPU work and sameness of play, this tree against another commit
tools/profile_godot.py  script profile of a headless run, summed over every frame
tools/ci/            CI helpers: check_scripts.sh, export_macos.sh, test_runner.py (tests of the runner)
tools/bench.sh       frame-time benchmarks (tools/bench/bench.gd harness, tools/bench_compare.py; see Benchmarking)
tools/add_polyhaven.py adds Poly Haven textures to the manifest
tools/film.py          streams a seeded walk or fight to MP4, optionally beside a git ref
tools/shots.sh         renders a level's QA stills + contact sheet
tools/contact_sheet.gd tiles images into a labelled sheet with brightness stats
tools/make_arm64_template.py  arm64-only macOS export template (for releases)
install.sh           curl | bash installer for the release builds
export_presets.cfg   macOS (arm64) export preset
.github/workflows/release.yml  builds + attaches the app on each release
scripts/arena.gd     shared level builder: terrain, navmesh bake, materials, outpost props, building kit
scripts/field_kit.gd  batched meshes for outposts, freight, the landing pad and convoy
scripts/horizon.gd   distant ridgelines, city skyline and broken hull spires
scripts/levels.gd    level registry (names, card images, menu camera, atmosphere overrides)
scripts/levels/jungle.gd  the Jungle Outpost level
scripts/levels/desert.gd  the Desert Relay level
scripts/levels/arctic.gd  the Frost Array level
scripts/campaign/zones/jungle.gd  the Jungle zone (tier 1): a river gorge round the outpost's rock, a high canopy side and a drowned one
scripts/environment/overhang.gd     the gorge's undercut walls, the cave behind the falls and roofs over cut passages
scripts/environment/crossings.gd    rope and plank bridges, the fallen giant, tree platforms and walkways, gnarled roots over a passage
scripts/environment/cascade.gd      waterfalls: stranded sheets, foam and spray at the foot
scripts/environment/temple.gd       the Ruins hive's temple: floors, stairs and broken walls laid in squared blocks
scripts/environment/kestrel_through.gd  the crashed ship over the gorge's edge, open to climb through
scripts/environment/ice_station.gd  Frost's station (three storeys, a shaft, a broken dome) and the gorge bridge
scripts/environment/icebreaker.gd   the Aurora, the ship over the icefall
scripts/environment/ice_vault.gd    ice roofs over a cut in the ground
scripts/environment/high_rise.gd    storeys on masonry.gd: plates with holes, stair flights, torn edges, lamps, each floor an arena deck
scripts/environment/city_fabric.gd  Meridian's blocks: what is left between its open polygons, cut open along the wound
scripts/environment/meridian_blocks.gd  Meridian's interiors: Galleria, garage, offices, fallen tower, bridges, the line, precinct, frame, galleries, metro
scripts/environment/overgrowth.gd   the Spine's roots over the wound
scripts/environment/evacuation.gd   the people waiting on Meridian's roof until the Spine is dead
scripts/environment/masonry.gd      builds a large structure as merged meshes with box colliders
scripts/environment/far_lights.gd   lit windows, glows and floodlights that show from far off at night
scripts/long_path.gd      navigation paths with no limit on the search (the engine's gives up on long ones)
scripts/levels/ship.gd    the Thorn Hulk level (alien ship)
scripts/levels/city.gd    Meridian Block layout and terrain
scripts/levels/city/      shared materials and batching, buildings, precinct, streets, public space, construction and wreckage shared with campaign Meridian
assets/levels/       level card images for the mission screen (rendered with --card)
scripts/player.gd    movement, input and aim assist, shields/health, damage, score, pickups
scripts/player_combat.gd  firing, ammo/heat, reload/switch, weapon pickups, grenades, melee
scripts/viewmodel.gd the weapon in hand: models, muzzle flash, bob/sway/kick
scripts/firstperson/ gloved hands: vk9.gd poses the VK-9's reload, swap and recoil from the weapon's state;
                     human.gd operates the ten other human guns.
                     held.gd holds and moves the nine Thorn guns, grasps.gd (generated) says how
scripts/arsenal/     the ten human guns made by docs/art/arsenal, and the Shrike's missile in flight
scripts/player_bot.gd  the --autotest bot
scripts/enemy.gd     the six regular Thorn types, setup and physics update
scripts/enemy/       shared body, awareness, movement, combat, damage, elites, howlers and sentries, and fallback visuals
scripts/waves.gd     wave composition and spawning
scripts/hud.gd       in-game HUD and radar
scripts/projectile.gd, grenade.gd, barrel.gd, pickup.gd
scripts/effects.gd   bursts, smoke, tracers, explosions (with area damage)
scripts/blast/       the look of blasts, bursts and smoke: blast.gd (the pools, and what each kind is made of), its shaders, and the strip every tracer and beam is drawn with
scripts/soundscape.gd adaptive score, ambience, footsteps and mix buses
scripts/contact/     surfaces under boots and behind bullets: surfaces.gd (what is where), contact.gd (which clip and effect), spray.gd (the pooled effects)
scripts/thorn_audio.gd per-enemy voices, gait, directional filtering and crowd limits
scripts/sfx.gd       Timber sound bank, local and positional playback
scripts/gamepad.gd   controller state: active device, rumble, prompts, stick shaping
scripts/weapons.gd   weapon registry: stats, fire modes, models, ammo state
scripts/weapon_pickup.gd  dropped / racked weapons, expiry and restock
scripts/weapon_icons.gd   renders HUD weapon silhouettes from the models
scripts/ammo_cache.gd     human + alien ammo caches with limited refills
scripts/difficulty.gd     Easy / Normal / Hard / Nightmare multipliers
tests/weapontest.gd  weapon-system test (godot --headless -- --weapontest)
tests/padtest.gd     simulated-controller test (godot --headless -- --padtest)
tests/gamerules.gd   game rules: waves, difficulty table, cache refills, best scores (godot --headless -- --test=gamerules)
tests/navtest.gd     navmesh reachability per level (godot --headless -- --navtest --level=<id>)
tests/contacttest.gd  surfaces per level: every boundary walked both ways, landings, world hits, pools, random draws (godot --headless -- --test=contacttest --level=<id>, or --zone=<id>)
tests/leveltest.gd   registry, layout and enemy clearance per level (godot --headless -- --test=leveltest [--level=<id>])
scripts/stuck_watch.gd  autotest: reports enemies that stop making progress and waves that stall (STUCK / STALL lines, stuck=N stalls=M)
tests/stucktest.gd   the stuck detector and live pursuits on city, ship and desert (godot --headless --fixed-fps 60 -- --test=stucktest --level=city)
scripts/campaign/zones.gd     campaign zone registry (in development; --zone=<id>)
scripts/campaign/zones/*.gd   zone builders (a level script at zone scale, plus its squads, objectives, outposts)
scripts/campaign/campaign.gd  campaign mode controller: objectives, outposts, fast travel, death, tracking, save
scripts/campaign/director.gd  a zone's squads (activation rings) and its enemy budget
scripts/campaign/squad.gd     a squad: home, leash, roster, shared alerts
scripts/campaign/objective.gd objective base: id, state (dormant/active/complete), reveal, reset, save
scripts/campaign/hive.gd, hive_part.gd  hive: garrison, heart, spawner pods, clear condition
scripts/environment/growth.gd  plants a Thorn growth: shared mesh and material, colour, beat, the ground's slope and soil, and its collapse
scripts/environment/vessels.gd  the blight's veins: a pocket's roots as one mesh on the drawn ground and paving, their material, their first draw (relief: docs/art/growths/vessel.py)
scripts/campaign/holdout.gd   holdout: beacon, barrier ring, waves through breaches
scripts/campaign/uplink.gd    uplink: hold the ring 60 s through light waves; reveals, fast travel
scripts/campaign/site.gd      minor sites: lancer nest, seed pod, supply cache, intel log
scripts/campaign/apex.gd      apex hunt: a boss in its arena; starts on entry, resets past 80 m or on death; key, unlock, cores
scripts/campaign/bosses/*.gd  one script per boss (brood_mother.gd: egg sacs, brood, charge and acid phases)
                              (spine.gd: Meridian's tower boss: roots per floor, lashes, lancers at the windows)
scripts/campaign/bosses/rime.gd  Frost's boss: armour plates over weak points, shockwave rings, mortars
scripts/campaign/escort.gd    escort: a vehicle down a road, waits for the player, ambushes, wreck and respawn
scripts/campaign/cold.gd      Frost's cold (slower shields away from heat at night) and blizzards
scripts/campaign/clock.gd     40-minute day/night clock (drives atmosphere.apply_clock)
scripts/campaign/save.gd      campaign save (user://campaign.cfg + .bak, versioned)
scripts/hud_layer.gd             shared HUD scaling and native-resolution type
scripts/campaign/campaign_hud.gd  compass, boss vitals, clock, prompts, radio lines, fades
scripts/campaign/bosses/feedback.gd  confirmed damage and part breaks
scripts/campaign/field_screen.gd  responsive layout for campaign screens
scripts/campaign/campaign_map.gd, relief.gdshader  terrain, trails, markers and navigation
scripts/campaign/terminal.gd      loadout, upgrade catalogue, waiting and flights
scripts/campaign/campaign_ui.gd   campaign menu, map screen, outpost terminal, campaign log (for ui.gd)
scripts/campaign/progression.gd   the catalogue (costs, zone gates, effects), stash, loadout, mods
scripts/campaign/gadgets.gd       gadgets (motion sensor, dash, shield dome, sentry turret, grapple-dash), Shatter Core, med-injector
scripts/campaign/dome.gd, turret.gd  the shield dome and sentry turret those gadgets deploy
scripts/campaign/fire.gd      burns and the incendiary grenade's burning area (Incinerator, incendiary)
scripts/campaign/raid.gd      raiding party, route, interception and occupation
scripts/campaign/events.gd    world events: First Night, counterattacks (outposts fall), pod drops, night hunts, patrols at dawn, threat/adaptation
scripts/campaign/outposts/    what a captured outpost looks like: dressing.gd (held, damaged, lost; add an id to SITES to dress another), kit.gd and growth.gd (its parts)
scripts/campaign/blight.gd    blight per pocket: shield bonus, where the veins run (vessels.gd draws them), spores, map overlay
scripts/campaign/hazards.gd   biome hazards: the jungle's spore fog (halves sight both ways); Frost's cold and blizzards; Meridian's (city_hazards.gd) (cold.gd)
scripts/campaign/sabotage.gd  sabotage: charge three Thorn structures, hold 45 s, weaken the hive or apex they feed
scripts/campaign/zones/desert.gd  the Desert zone (tier 2): one forked canyon, relay capstone, three hives, the Lancer Spire, sandstorms
scripts/campaign/spire_watch.gd  the Spire shooting down the canyon at whoever crosses open ground
scripts/nav.gd  places on a navmesh with cliffs and floors above floors: trimming unreachable scraps, landing spots, footholds
scripts/environment/carcass.gd the Hulk's body in the campaign: skin overhead, ribs, the flank with the wound, the plain outside
scripts/campaign/membranes.gd the Hulk's hazards: membrane gates (their pylons open them; navmesh links across) and acid pools
scripts/campaign/finale.gd    the Hulk's finale: locked until its main objectives are done; heart gates, the Thorn Colossus, the last stand, the ending
scripts/campaign/bosses/colossus.gd  the Thorn Colossus: walks a circle round the heart; knees, topple, shield pylons, regeneration
scripts/campaign/city_hazards.gd  Meridian's hazards: weak floors (collapse, navmesh rebake) and fires
scripts/cutscene/scene.gd  the cutscene player: cameras, lines, fades, skipping, and putting the game back; each other scene there extends it
scripts/cutscene/brood_wakes.gd  the Brood Mother's waking through the player's eyes, timed to the beats in her performance clip (docs/art/thorn/brood_scene.py)
scripts/cutscene/dust.gd  dust, thrown earth and ground mist for cutscenes
scripts/cutscene/marine.gd  a soldier acting in a cutscene (Lt. Abara): the clips on its clock, and the gunfire
scripts/cutscene/seed_crate.gd  the crate in the Brood Mother's nest
tests/zonetest.gd    zone navmesh reach + edge check (godot --headless -- --test=zonetest --zone=<id>)
tests/shottest.gd    Thorn shots: shared parts, draws and triangles, shader parameters, random draws, warm-up, colours, ground films, spore fuse, what a shell leaves (--test=shottest --level=jungle); with --zone=<id>, that nothing on the ground of the last fight hides the films
tests/blasttest.gd   blasts and bursts: drawn where they happen, the look of every caller's burst, colours, draws, random draws, pool (--test=blasttest --level=jungle)
tests/armstest.gd    the sculpted boss guns: grip, rest, muzzle and sight line, triangles, draws, random draws, eggs and charge, a shot that ends when the gun is put away, a dropped one after its charge is taken, the plain ones without the file (--test=armstest --level=jungle; --models=procedural)
tests/thorntest.gd   enemy voice bank, movement, damage, attack cues and spatial routing (--test=thorntest)
tests/audiotest.gd   audio assets, mixer controls and encounter transitions (--test=audiotest --zone=jungle --at=landing)
tests/awaretest.gd   enemy awareness, squads, idle scans that ignore scenery, holdout, hive (godot --headless --fixed-fps 60 -- --test=awaretest --zone=<id> --at=landing)
tests/objtest.gd     every objective type: start, complete, reset on death; outposts, fast travel, clock
tests/growthtest.gd  Thorn growths: a shot at one hits its collider, no loose ends above ground, footing on a slope, triangle budget, cache states, collapse, random draws (godot --headless --fixed-fps 60 -- --test=growthtest; --level=arctic and --zone=jungle check the draws of their own growths)
tests/ordnancetest.gd  the Thorn's guns, carried and dropped: grip, support and sight line, bore at the muzzle, how they come to lie, budgets, material states, random draws, and what replaces a missing file (godot --headless --fixed-fps 60 -- --test=ordnancetest)
tests/arsenaltest.gd  who carries what, every gun of every enemy fired at the player, the burst, the quills, the splinters, the missile and the heavy orb (godot --headless --fixed-fps 60 -- --test=arsenaltest --level=jungle --deploy)
tests/blighttest.gd  the blight's look: veins where they always ran, on the ground and the paving, kerbs and crossings, thickness, triangle budget, the Hulk's ichor unchanged, fading, spores, random draws (godot --headless --fixed-fps 60 -- --test=blighttest --zone=<id>)
tests/savetest.gd    campaign save round trip, the v1 fixture (tests/fixtures/), backup fallback
tests/progtest.gd    catalogue, buying, upgrades on and off, mods, gadgets, every Phase 3 item, rewards, salvage case, economy save
tests/apextest.gd    apex hunt: start, leash and death resets, weak points, brood, phases, payout, save; sticky spores
tests/charactertest.gd  the cutscenes' soldier (docs/art/okafor): bones, clips and lengths, triangles and materials, no foot slide, hands on the gun, loops that close (godot --headless --fixed-fps 60 -- --test=charactertest)
tests/scenetest.gd   every cutscene a zone plays, the opening also skipped: when it starts, its voices, that nothing moves meanwhile and all of it comes back (godot --headless --fixed-fps 60 -- --test=scenetest --zone=jungle --at=landing; SCENE_SHOTS=<dir> saves stills)
tests/elitetest.gd   elite modifiers, howlers and alarm spores, sentries, elite chance by tier (godot --headless --fixed-fps 60 -- --test=elitetest --zone=<id> --at=landing)
tests/frosttest.gd   Frost: escorts, cold and blizzards, Rime (godot --headless --fixed-fps 60 -- --test=frosttest --zone=frost --at=landing)
tests/spinetest.gd   the Spine: reveal, tower navmesh, roots and core, lashes, lancers, resets, phases, payout (--zone=meridian --at=landing)
tests/meridiantest.gd  Meridian's weak floors (bulwark, blast, rebake, pit) and fires (--zone=meridian --at=landing)
tests/eventtest.gd   world events, waiting, blight and spore fog, and their save (godot --headless --fixed-fps 60 -- --test=eventtest --zone=jungle --at=landing --clock=0.495)
tests/prompttest.gd   every recorder, crate, escort and sabotage in a zone: the waypoint points at it, the prompt stays up, holding E triggers it (godot --headless --fixed-fps 240 -- --test=prompttest --zone=frost --at=landing)
tests/desertsystems.gd  sandstorms, sabotage and the Lancer Spire (godot --headless --fixed-fps 60 -- --test=desertsystems --zone=desert --at=landing)
tests/colossustest.gd  the Hulk's finale: lock rule, heart gates, Colossus phases, resets, the 7-wave last stand, the ending, save (godot --headless --fixed-fps 60 -- --test=colossustest --zone=hulk --at=landing)
tests/gatetest.gd    the Hulk's membrane gates (movement, shots, navmesh, pylons, save) and acid pools (godot --headless --fixed-fps 60 -- --test=gatetest --zone=hulk --at=landing)
tests/views.gd       fixed-camera stills, every view x time of day (tools/godot.py --name=views -- -- --autotest --godmode --views --shots=<dir> --level=<id>)
```

Physics runs on Jolt, which is built into Godot 4.6+ and set in
`project.godot`.

Where the tuning lives: weapon stats in `weapons.gd` (`DEFS`, plus `START`,
`RACK` and `LOADOUT`; how an enemy fights with each gun is in `enemy/combat.gd`), player movement and shield tuning in `player.gd`,
enemy stats in `enemy.gd` (`setup()`), wave sizes in `waves.gd`
(`_composition()`), and the difficulty multipliers in `difficulty.gd`
(`LEVELS`).

## Continuous integration

`.github/workflows/ci.yml` runs on every pull request and every push to `main`.
Branch protection on `main` requires its **CI passed** check before a PR can
merge. The jobs:

| Job | What it checks |
|---|---|
| `lint` | workflows (actionlint), shell scripts (shellcheck), Python tools (ruff), the test runner's own tests (`tools/ci/test_runner.py`), the asset manifest |
| `test (1/4)` … | importing leaves no untracked `.uid` / `.import` files, then `tools/test.sh full` in shards of equal length: every script parses and type-checks, a test for every system, the navmesh and layout of every level and zone, bots playing every level (god mode, nightmare from wave 6 where the bot can die, easy at night) and every zone to its last objective, once through the First Night and once with every random event on |
| `no-packs` | `tools/test.sh quick` without the asset packs, as a fresh clone would run |
| `render (<level>)` | the real Vulkan renderer (software, via lavapipe and Xvfb) draws every view of each level by day and night. This catches shader compile errors that headless runs can't see |
| `export` | builds and checks the macOS app the same way a release does. The zip is kept as a workflow artifact for a week |

A push to `main` whose files are exactly those a pull request passed with isn't
tested a second time (`gate`). `.github/workflows/soak.yml` plays the full suite
every night with a new seed, on the engine's own threads, with and without the packs.

Godot exits 0 even when a script throws, so every Godot run goes through
`tools/godot.py`. A run fails on a non-zero exit, a crash, a timeout, a `FAIL`
check, an expected line that never shows up, a stuck enemy or stalled wave, any
`ERROR` / `SCRIPT ERROR` / `SHADER ERROR` in the log, or a navmesh edge-error
warning. A few known engine messages are allow-listed there. The logs are
uploaded as artifacts.

Run the same checks locally:

```bash
tools/setup_worktree.sh   # once per fresh clone / worktree: assets + import (~8 s)
tools/test.sh             # quick: every test script and a short bot run per level and zone
tools/test.sh changed     # the jobs that run something you changed since main
tools/test.sh full        # exactly what CI runs
tools/test.sh --level=desert --only=navtest   # a subset; --list shows the jobs
tools/test.sh --help      # repeat over seeds, test another commit, without the packs, coverage
```

Bot runs use Godot's `--fixed-fps 60`. Each frame advances exactly 1/60 s of
game time and headless frames aren't paced, so two minutes of play take a few
seconds. They are also repeatable: `--seed=N` seeds the game, and the runner
gives each process one worker thread and synchronous navigation maps (through a
`user://override.cfg` that only its throwaway user dir has), so the same files
and seed play the same game tick for tick. `sim=` on each `AUTOTEST` line is a
running fingerprint of it. Every Godot process gets a throwaway `HOME`, so tests
never touch your settings or best scores. Terrain and navmeshes are kept in
`~/.cache/verdant-hold`, named by a hash of what they are built from.
All headless runs on a machine share one set of slots (`tools/slots.py`, two
thirds of the cores, and one that suites leave free), whichever worktree they
start from. A run that finds none free waits its turn, and that wait doesn't
count towards its timeout.
Logs are in `build/test-logs/`.

## Releasing

`.github/workflows/release.yml` builds the Apple Silicon app whenever a GitHub
release is **published**:

1. Create a tag and release, e.g. `gh release create v0.2.0 --generate-notes`,
   or use **Releases → Draft a new release** on GitHub.
2. The workflow runs on Ubuntu. It stamps the tag into the app version, then
   sets up Godot 4.7.2, its macOS export template and the asset packs through
   the shared `.github/actions/setup-godot` action (cached after the first
   run). It reruns the weapon and controller suites, then exports with
   `tools/ci/export_macos.sh`.
3. It checks that the executable is a thin arm64 Mach-O with a code signature,
   then uploads to the release:
   - `VerdantHold-macos-arm64.zip`
   - its `.sha256`
   - `install.sh`

You can also run it by hand from **Actions → Release build → Run workflow**.
Leave the tag empty and you get a test build as a workflow artifact, with no
release needed.

Godot only ships *universal* (Intel + Apple Silicon) macOS templates.
`tools/make_arm64_template.py` cuts the arm64 slice out of the universal
binary with plain Python, so the shipped app is arm64-only. The executable is
about 73 MB instead of 153 MB. To export locally the same way:

```bash
mkdir -p build/templates && touch build/.gdignore
```
```bash
python3 tools/make_arm64_template.py ~/Library/Application\ Support/Godot/export_templates/4.7.2.stable/macos.zip build/templates/macos_arm64.zip
```
```bash
godot --headless --export-release macOS build/VerdantHold-macos-arm64.zip
```

(Install the export templates once via **Editor → Manage Export Templates**.)

## Benchmarking

`tools/bench.sh` measures frame times with `tools/bench/bench.gd`, a harness
that wraps `main.tscn`. Each run gets its own `HOME` (your settings and
saved run are not touched), a time limit, and a cross-process GPU lock
compatible with `/tmp/hailo-gpu.lock`. Up to three renders through
`tools/godot.py` can share the GPU. A waiting timing run blocks new pictures
until current renders drain and the bench finishes. It also waits for any other Godot game window to
close, because another render on the GPU skews the numbers. It repeats the
run N times and writes `build/bench/<label>.json`, with the raw runs and the
median / min / max of each metric.

```bash
tools/bench.sh views --level=desert --repeat=3       # fixed cameras, fullscreen on screen 0
tools/bench.sh bot -- --bench-secs=40                # the autotest bot plays; percentiles, 1% low, hitches, spikes
tools/bench.sh restart                               # scene reload time and the first frames after it
tools/bench.sh fp --level=jungle                     # scene fingerprint (headless)
tools/bench.sh views --ref=origin/main --label=base  # the same, on a frozen checkout of a ref
tools/bench.sh views --freeze --label=try -- --exp=softmed --set=shadows:2
tools/bench_compare.py build/bench/base.json build/bench/try.json
```

For crowded waves, run the same command with `--ref=<baseline>` and
`--freeze`, giving each a different label. Keep the preset, display and
seed the same. A seed fixes the opening roster. Later combat can diverge.

```bash
tools/bench.sh bot --freeze --preset=high --label=fight -- --wave=10 --difficulty=nightmare --bench-seed=210 --bench-secs=50
tools/bench.sh bot --freeze --preset=high --label=hold -- --wave=10 --difficulty=nightmare --bench-seed=210 --bench-secs=45 --bench-hold
tools/bench.sh bot --freeze --preset=high --label=lineup -- --wave=10 --difficulty=nightmare --bench-seed=210 --bench-secs=25 --bench-lineup
tools/bench.sh bot --freeze --preset=high --label=roster -- --wave=10 --difficulty=nightmare --bench-seed=210 --bench-secs=25 --bench-roster
```

The first run uses the combat bot. With `--bench-hold` the player holds
fire at spawn, letting the mixed wave fill all 18 slots. Both use live AI.
`--bench-lineup` is a separate rendering stress test on Jungle Outpost.
The wave director spawns 18 Stalkers together facing the camera. Movement
and attacks stop while skeletal animation continues. `--bench-roster` uses
the same camera and slots with five Stalkers, six Troopers, four Lancers
and three Bulwarks. `--bench-shots=<dir>` saves the last frame after timing.
Append `--set=shadows:1` to measure High with Low shadows.

`peak_enemies` and `peak_stalkers` are simultaneous counts. `cap_seconds`
and `cap_frames` measure time at the director’s limit. `cap_stalkers`,
`cap_draws` and `cap_prims` are medians during those intervals.
`cap_frame_mean`, `cap_frame_p50` and `cap_frame_p99` are in milliseconds.
`cap_frames_over_33ms` counts frames longer than one 30 Hz refresh.
The whole-run statistics include the spawn frames and the approach.

- **Modes.** `views` pauses the world and times each camera: the level's
  `views` list in `scripts/levels.gd` if it has one, else its card shot and
  three orbit views, plus `fps` (the player camera). `bot` records every
  frame of a bot run, including the first frame each enemy type appears.
  `restart` times `main.restart()`. `fp` hashes every arena transform and
  MultiMesh instance and counts triangles per batch. An unchanged `set_hash`
  shows that a refactor of the level build produced the same scene.
- **Options.** `--level`, `--preset` (default ultra), `--tod`, `--screen=N`,
  `--repeat=N`, `--label`, `--cold` (empty shader cache each run) and
  `--windowed`. Game and harness flags go after `--`: `--set=key:value,...`
  overrides settings, `--exp=a,b` applies render experiments
  (`godot --path . res://tools/bench/bench.tscn -- --bench-exps` lists them),
  and `--only=`, `--bench-frames=`, `--bench-secs=`, `--bench-warm=` and
  `--bench-shots=<dir>` are also accepted. The header of
  `tools/bench/bench.gd` lists them all.
- **Frozen checkouts.** `--ref=<ref>` benches a `git worktree add --detach`
  checkout in `build/bench/trees/<sha>`. It is created and imported on first
  use and reused after that, with the assets cloned in and the current
  harness copied over it. `--freeze` snapshots the working tree, uncommitted
  edits included, so you can keep editing while it runs.
- **Comparing.** `bench_compare.py` prints a markdown table per metric, with
  each file's change against the first. A change within the run-to-run
  spread of the repeats is marked `~`.
- **Pitfalls.** On Apple Silicon, Metal GPU timestamps read 0, so use frame
  times. Windowed runs are capped at the display refresh, so the script runs
  fullscreen with vsync off. A window that's covered up stalls.

## Automated test mode

A bot plays the game by itself (used for headless testing):

```bash
godot --headless -- --autotest --godmode --seconds=120
# the same 120 game-seconds in ~6 s of real time:
godot --headless --fixed-fps 60 -- --autotest --godmode --seconds=120
# repeatable, with a log and pass/fail:
tools/godot.py -- --headless --fixed-fps 60 --audio-driver Dummy -- --autotest --godmode --seconds=120 --seed=1
```

For a playable swarm with normal damage and player controls, run
`godot -- --deploy --level=jungle --wave=10 --difficulty=nightmare --wave-stats`.
`--deploy` skips the menu once. `--wave-stats` shows active enemies, Stalkers
and live FPS. The bot shows only the counts so fixed-step recordings cannot
be mistaken for real-time measurements. For a separate player profile, run
`bash docs/art/shearjaw/play.sh --wave=10`.

For a damage-enabled balance run, omit `--godmode`. For example, start from
wave 1 with the default loadout and repeat with seeds 1 through 10.

```bash
tools/godot.py --name=normal-jungle-1 --timeout=1800 --expect='AUTOTEST DONE:' -- --headless --fixed-fps 60 --audio-driver Dummy -- --autotest --level=jungle --difficulty=normal --seconds=2400 --seed=1
```

The bot waits 200 ms before firing on a new target, tries for a visible head
then the body, and reloads partial magazines during lulls. It uses the same
spread, recoil and ammunition as the player. In endless mode it circles the
arena, sprints away to recharge, looks for visible ammo and health drops,
and visits the human cache. It follows the last few contacts on radar after
losing sight of them. Campaign routes instead follow the tracked objective
and use the campaign's resupply logic.

Compare the wave reached and kills across the same seeds. A run ending
with `alive=true` at the time limit gives a lower bound on survival. For
campaigns compare deaths and defense resets too, since the bot respawns.

Extra flags: `--tod=day|dusk|night`, `--preset=low|medium|high|ultra`,
`--shots=<dir>` (saves screenshots; needs a real renderer, not `--headless`),
`--veg=kit|procedural`, `--models=kit|procedural`, `--wave=N` (start at wave
N), `--shot-times=a,b,c` (when to take screenshots), `--contact=off|sound|sight`
(surface sounds and effects off, or only one of them, for matched takes) and
`--debug` (prints straggler enemy state). `--seed=N` seeds the game (tests and bot runs print the
one they drew). Headless bot runs leave calm enemies' animations and most HUD
redraws out; `--seen` keeps them. `stuck=N` on the `AUTOTEST DONE:` line counts enemies
that stopped getting anywhere, each printed once as `STUCK <type> at (x, y, z)
(<why>: …)`, where `<why>` is one of:
- `still`: moved under 1 m in 10 s while not attacking or holding in range of
  a player it can see;
- `jitter`: stayed within 3 m for 20 s, not attacking (wobbling in place);
- `wedged`: stayed within 2 m for 30 s while heading for a goal over 2 m
  away, more than 4 m from the player, even while attacking (wedged in a
  doorway it can shoot through);
- `fell`: outside the arena walls or over 3 m under the terrain.

`stalls=M` counts waves where, for 90 s, nobody died and no enemy engaged the
player (in sight and in its range, or within 4 m): a wave that can't be
finished; or where the wave's last one or two enemies (nothing left to
spawn) outlived 120 s without a kill while the player had ammo, even if they
were shooting at it. `STALL wave N: …` lists every enemy left, its distance, state and
goal, and whether it can still path to the player. A long gap between kills can also
mean the bot is losing a fight. Check the guns, enemy engagement and path
details before drawing conclusions about navigation. Each line also gives
the enemy's distance from its navmesh (`offnav=`) and `path to player ok` or
`NONE` (a navmesh island). `tools/test.sh` fails a bot run with stuck=N or
stalls=M above 0. `--test=stucktest` checks the detector itself against
scripted enemies (still, wobbling, wedged, fallen, sniping from a perch, in
melee, walking). With `--level=city` it also walks a bulwark out of the
precinct yard corner where it used to dither. With `--level=ship` a trooper
and a Stalker chase the player underneath the east tower ramp from both
sides. With `--level=desert` they chase the player around each awning post.
They have to round the obstacle and regain a line of sight.
`--gallery` lines up one of each enemy in front of a
frozen player and steps through hip fire and aiming on both guns. Add
`--live` and the enemies attack, then the bot fights back.

### Short gameplay clips

Install ffmpeg (`brew install ffmpeg`), then run from an imported checkout.

```bash
tools/film.py --level=jungle --seconds=10 --ref=origin/main
tools/film.py --zone=hulk --fight --seed=7 --tod=dusk --final --out=build/hulk.mp4
```

The default is an eight-second scripted walk from spawn. Use `--fight` for
an invulnerable bot with two live attackers. In a zone, `--at=pass_0` or
another point of interest changes the starting position. Preview is 960×540 at 15 fps.
`--final` is 1600×900 at 60 fps. Both stream silent frames straight into
H.264. Find the MP4 and logs in `build/film/` or use `--out`. A comparison
runs the same driver twice in sequence, with the imported ref on the left
and the working tree on the right. Compare the same seed and mode. Game
edits can change the bot's decisions. Use `tools/bench.sh` for frame times.

### Fixed camera views

Visual comparison: `tools/godot.py --name=views -- -- --autotest --godmode --views --shots=<dir>`
renders fixed camera views to `view_<name>.png` and quits: first person
(`fps`), the level's card camera (`card`), then the level's `"views"` list in
`scripts/levels.gd` (the jungle has overview, bunker, trail, ruins, creek and
crash), or four `orbit_*` views for a level without one. Combine it with
`--level=<id>`, `--preset`, `--materials=hd|procedural` and
`--only=bunker,trail`. `--tod=day,dusk,night` renders every view at each time
of day in the same launch, as `view_<tod>_<name>.png`. It needs a real
renderer. On a machine without a GPU, Mesa's software Vulkan driver
(lavapipe) under `xvfb-run` works, at a few seconds per frame.

### Visual QA tools

For checking how a level looks without relaunching Godot per camera:

```bash
tools/shots.sh desert                          # fps, card + views, day/dusk/night
tools/shots.sh jungle --tod=dusk --only=fps,creek --preset=ultra
tools/shots.sh jungle --only=trail,bunker,creek --jungle-pass=ground --out=build/ground
tools/shots.sh desert --view=gate:0,3,30,0,2,0 --view=tower:12,9,-14,0,2,0,50 --out=/tmp/try
tools/shots.sh desert --views-file=views.json  # {"gate": [0,3,30, 0,2,0]} or [{"name", "pos", "target", "fov"}]
```

`tools/shots.sh <level>` renders every view × time of day in one launch
(about 20–60 s), tiles them into `build/shots/<level>/sheet.jpg` (one row per
time of day) and prints a table and the sheet's path. It uses `$GODOT` or the
standard Mac app path, runs Godot with `HOME=build/qa-home` so your settings
and scores aren't touched, stops it with `gtimeout` (Godot hangs on a script
parse error), and keeps `render.log` / `sheet.log` next to the stills. Other
`--flags` go to the game. The window is kept on top: macOS stops drawing a
covered window, and the run would stall.

In Jungle, `--jungle-pass=control` keeps the original ground, plants and
outpost in the current renderer. Use `ground`, `plants` or `both` to compare
the new layers before adding the outpost. Omit the flag for the full scene.
Use a different output directory for each pass.

`tools/contact_sheet.gd` works on any PNG / JPG / WebP files or folders:

```bash
godot --headless --path . --script tools/contact_sheet.gd -- [--cols=N] [--tile=480] [--title=T] out.png a.png b.webp shots/
```

Always pass `--path` (without a project Godot opens the project manager and
hangs). For each image it prints mean luminance (`lum`), brightness-weighted
mean saturation (`sat`) and contrast (luma standard deviation), and draws
them under the tile as `L / S / C`. Typical values on the current levels:
day stills are around L 0.40–0.50, S 0.25–0.45, C 0.08–0.17; jungle dusk
around S 0.63–0.77; night L 0.06–0.25. Dusk at S 0.8+ with C under 0.1 (the
desert's dusk) reads as an orange wall of haze: lower that time of day's
`fog_density` / `vfog_density` or desaturate its `fog` / `vfog_albedo`.

`tools/add_polyhaven.py <asset_id>... [--res=2k] [--maps=diff,nor_gl,arm]
[--use="what it's for"] [--dry-run]` looks textures up on the Poly Haven API,
downloads them into `assets/.cache/`, checks their MD5 and adds entries with
their SHA-256 to the `polyhaven_textures` pack in `assets/manifest.json`,
keeping the file's formatting. Re-running updates entries in place. Then run
`python3 tools/fetch_assets.py polyhaven_textures`.

Weapon test: `godot --headless -- --weapontest` checks:
- armory pick-up and swapping, plus ammo scavenging
- enemy weapon drops
- alien weapons: battery, charged shot, overheat
- ground-weapon expiry and the armory restock before swarm waves
- both caches: limited refills, filling magazines, not spending a refill on a
  small top-up, and the restock before each swarm wave
- the gloves on every Thorn gun: they stay on through fire and charge, let go of
  one that overheats, keep out of the sights, and leave shots and random draws alone
- the first-person VK-9: magazine, hands, bolt and sights through full, dry,
  cancelled and paused reloads, a near wall and a swap
- difficulty scaling

With `--models=procedural` it checks that the plain carbine takes over.

Add `--difficulty=easy|normal|hard|nightmare` and `--level=<id>` to any run.

Campaign (home screen > CAMPAIGN, or straight in with): `--zone=<id>`
loads a zone from `scripts/campaign/zones.gd` instead of a level, with the
campaign save if there is one, `--at=<point>` starts the player at one of its
points (`zone.pois()`; `_` for spaces, as in `--at=hive_approach`),
`--holdout` starts its first holdout straight away, `--track=<kind.id>`
tracks (and reveals) an objective (`--track=hive.ruins`), `--clock=<0..1>`
sets the time of day (0 day, 0.5 dusk, 0.6 night, 0.9 dawn),
`--clock-scale=<n>` speeds the clock up and `--campaign-save=<path>` uses
another save file. In a zone, M / View opens the map. Zoom with the wheel
or LB / RB and pan by dragging or using the right stick. Select an objective
on the map or in the list to track it. Selecting a travel marker focuses its
destination in the list so you can confirm before leaving. N / D-pad down
cycles the tracked objective during play. Objectives and kills pay
salvage (carried until you visit an outpost, dropped in a case where you die)
and Thorn cores; hold E / X at an outpost terminal for the loadout (stash
weapons, mods, gadget, grenade type), upgrades, waiting and flights.
Use LB / RB to switch tabs. Equip & refill applies the draft loadout. Z / D-pad right
uses the gadget, H / D-pad left a med-injector. The bot buys upgrades at each
outpost visit (`CAMPAIGN bot bought` lines).
Later-zone items work already (the terminal sells them once their zone is
reached): the Incinerator (8 m flame cone, 3 s burn, fuel tank), RG-2
Railgun (hold to charge, 140 damage through four enemies), Mauler (100-round
belt, 0.6 s spin-up, slow walk while it spins), Hive Lance (charged beam
that arcs to two more enemies), Plasma Rounds (1.4x shield, 0.85x health
damage), the shield dome (stops enemy fire and blasts for 6 s, not yours),
the sentry turret (30 s, 200 HP; enemies nearer it shoot it), the
grapple-dash (pulls you to a surface up to 25 m away), the incendiary
grenade (4 m of fire for 6 s) and the Shatter Core (your shield breaking
stuns enemies within 6 m for 1.5 s). None of them reach wave mode: its
racks, drops and loadout never hand them out. The campaign save is
`user://campaign.cfg`, so keep `HOME` isolated for manual runs too.
The bot (`--autotest`) follows the tracked objective along the navmesh,
respawns when it dies, and the `AUTOTEST DONE` line adds `objectives=`,
`deaths=` and `zone_done=` (the run ends early once every objective is done;
`tools/test.sh full` runs every zone whole from just before the first dusk, e.g.
`campaign-night-jungle`, and from nightfall with every event certain,
`campaign-events-jungle`; the nightly soak also by day, `campaign-loop-jungle`);
`CAMPAIGN objectives=` lines report progress.

The CI campaigns use `--godmode` for route coverage. The
[rebalance skill](.claude/skills/rebalance/SKILL.md) runs the bot with
damage enabled and an isolated user directory for each zone.

```bash
python3 .claude/skills/rebalance/scripts/run.py                  # every zone, Normal
python3 .claude/skills/rebalance/scripts/run.py --scenario holdout desert frost
python3 .claude/skills/rebalance/scripts/run.py --scenario night jungle
python3 .claude/skills/rebalance/scripts/run.py --scenario raid meridian
```

Check the printed folder in `build/rebalance/` for logs. Read the active
encounter and death location alongside the tracked destination. Runs start
fresh in each zone. The route, combat decisions and events can vary.

**Campaign defense and raids**

- Confirm at a beacon to seal the yard. You have eight seconds to take
  cover. Up to two wave attackers enter at once in the first wave and
  three thereafter. A closing heavy waits for the light enemies to fall.
  There are twelve seconds to regroup between waves.
- On Normal the northern Jungle Relay sends 5, 7 and 10 enemies. Desert
  Relay and Frost Array have five waves each. Meridian has two in Mercer
  Park and three at Precinct 14. The Hulk has three at Forward Base and
  seven at the Reactor Heart. Each defense has its own composition.
- In Jungle, First Night is optional until dawn. Choose **Defense → Volunteer** at
  the home terminal to intercept three scouts. There are no barriers.
  Skip, withdraw or die and the garrison takes over without losing the base.
- Later nights can bring a raid from a surviving hive. The map shows
  the attackers and their route. Intercept them, clear the source hive
  or defend at the outpost. The garrison can handle two survivors. More
  attackers have to stay inside the perimeter to capture it. Fighting
  alongside the garrison slows capture. A major objective pauses the raid.
- A lost defense damages a captured outpost. On Normal a second loss
  cuts travel and supplies until you clear the occupying squad. Winning
  a defense repairs the damage. Spend 150 banked salvage in **Defense**
  at a vulnerable outpost to cover one loss. Starting bases never fall,
  and once a zone's last hive is dead its outposts are safe.
- The Crash Site shows how it stands from across the clearing. Held, an
  aerial turns over the wreck and work lights cover the terminal and the
  cache. Damaged, the aerial is snapped and one light is dead. Lost, it is
  shuttered and dark under Thorn claws. Retake it and the gear goes back up.

Seed pods drop by day or night. Destroy them within five minutes for cores,
or they grow into small hives at dawn. Some nights a pack of elites hunts
around an outpost. Patrols respawn at dawn. Blight covers each pocket until its hive is cleared
(Thorn shields recharge 25% faster in it; veins, spores, a map overlay), and
spore fog in the creek bed halves sight for both sides. Dev flags:
`--threat=<n>` overrides the threat level, `--event-odds=<0..1>` sets the
chance of every random event roll, `--no-first-night` skips the First Night,
`--no-world-fx[=haze,fogvol,veins,spores]` leaves out the fog and blight
visuals (all, or the named ones) for perf A/B.
`EVENT` lines log them (`BLIGHT` lines the blight). `campaign.wait_until(phase)`
skips the clock to the next dawn, dusk or night at an outpost.
Meridian (`--zone=meridian`, tier 4, `scripts/campaign/zones/meridian.gd`) is
a city stacked on itself. You land on the roof the last flights leave from
(36 m up, the same roof the two cutscenes stage) and work down and in: bridges
to Mercer Park, a garden on a roof (27.5 m, a minor holdout), and to a garage's
top deck; the Galleria's five floors of shops round an atrium; an elevated line
at 11 m from the Galleria past the depot to an unfinished frame (the site
hive); streets that bend, none of them parallel; offices torn open over the
wound, reached from below or up a tower that fell across two streets; Precinct
14 (the capstone) in its yard; the arcaded galleries round Meridian Square;
and 9 m under the streets the metro hall, a flooded underpass and the wound,
where the Spine stands and the seed's crater is. Storeys are 5.5 m and are
arena decks (`_deck()`), so squads, pods, alarms and uplinks sit on them by
their y. The plan is data: `STREETS`, `PLACES`, `WOUND`, `DESCENTS` and
`HEIGHTS` are the open ground, `environment/city_fabric.gd` fills the rest with
blocks that follow it (cut open where they meet the wound), and
`environment/meridian_blocks.gd` builds the places you go into.
`lived_in()` puts the lamps out toward the Spine, and its roots
(`environment/overgrowth.gd`) hang over the wound. Its hazards: weak street
sections over the metro
cave in under a bulwark (after a creak) or a blast, hurting whoever is on
them, and the zone rebakes both navmeshes without the slab (the pit's ramp
leads out; collapses aren't saved); fires in the burning buildings burn
player and Thorn alike. Its apex, the Spine (hidden until the Crater Survey),
grows up the gutted Halvorsen tower: cut the root on each of three floors to
crack the core at the top while tendrils lash across your floor (a glowing
band first) and lancers climb in above you; it drops the Meridian key and
unlocks the grapple. An apex boss with `bot_resupply()` (the Spine: the cache
at the tower's foot) sends the bot there when it runs dry mid-fight, so the
fight doesn't reset. A zone entry's `"atmosphere"` overrides its level's
(Meridian thins the city smog for 400 m). The map uses the terrain height,
path and wetness grids. Meridian supplies the street masks and its blocks' outlines (`footprints`). The bake reads a building's collider as surfaces,
so the ground inside each block came out as a navmesh island; Meridian drops
islands under 2500 m² (`NAV_ISLAND`) and keeps its roofs joined up by ramps.
A holdout's breaches move round its ring until enemies can walk in from them
without leaving it, and event squads' posts stay on the navmesh (by the outer ring, half of a circle is buildings).
Pods release onto the navmesh at its height, not inside a wreck or under a
rise in the ground. In a zone the bot steps back from a heart or pod inside
7 m and shoots it, rather than strafing round it at arm's length and clubbing.
Zone enemies have awareness: they guard and patrol, notice you by sight (a
110° cone to 35 m, shorter at night unless your flashlight is on, slower
against a crouching player and slower again in undergrowth), by noise (shots,
blasts) and by damage, search when they lose you and walk back to their posts.
Visible enemies show a small detection arc, then a short combat chevron.
Stalkers slow briefly to fire on approach and break off a long chase even
with a clear view of the player. While the player is out of range, they
ignore blasts and squad alerts beyond their patrol boundary. Squads spawn
within 150 m of the player and despawn past 170 m. Survivors keep their
health. A holdout's beacon asks for a second
press before the barriers trap you. A zone build prints per-chunk costs
(`Zone chunks:`) and zonetest times one chunk's navmesh bake (`CHUNK nav`).
`AUTOTEST` runs in a zone add `CAMPAIGN` lines (squads active, enemy states)
and `HIVE` / `HOLDOUT` / `APEX` lines.
Apex hunt: the jungle's boss, the Brood Mother, sleeps in a clearing in the
south-west (`--at=apex_approach` starts outside it, `--at=apex` inside); the
Temple Recorder reveals it. Walking in starts the fight and disables fast travel.
Walking 80 m out or dying resets her. The boss panel replaces the compass
and shows body health, phase boundaries and the remaining health of each part.
A short readout below the reticle shows the actual damage or a blocked hit.
Her four egg sacs birth Stalker pairs. On Normal she has 1,600 HP and each
sac has 150 HP. On Easy and Normal each intact sac absorbs 20% of body damage.
Hard and Nightmare retain 90% reduction until all four burst. She charges
at 50% and spits acid pools at 25%. The kill pays the jungle key, 10 cores and the Brood
Launcher (an alien battery weapon whose spores stick to what they hit and
burst 1.5 s later), dropped on the spot. `tools/test.sh` runs `apextest-jungle` and
the later zones check their bosses in their own suites. The jungle
`fieldtest` covers map and terminal interactions. Add
`--field-shots=<absolute directory>` to a windowed `--test=fieldtest` run
to capture the screens and that zone’s boss. Wave enemies start in combat and always know where you are.
Zones also have elites, howlers and sentries (`scripts/enemy.gd`). An elite
is an ordinary enemy with one modifier (regenerating, warden, splitter,
cloaked, volatile or reflective), gold veins and a HUD name when centred, worth 3x score
and salvage. Squads roll them from the threat tier (none at tier 1, 3% at 2,
6% at 3, 10% at 4, 14% at 5), a squad member spec can force one
(`"elite": "warden"`), a hive from tier 3 always has one, and the choice is
kept on the roster, so it survives despawns and the save. A howler is
unarmed and fast: when it spots you it runs for its hive's nearest alarm
spore (the hive spec's `alarms`), and reaching one puts the hive on full
alert (`HIVE <id> ALARM raised by howler`). A hive with alarm spores goes on
full alert no other way, so killing its howlers first, or breaking the
spores, keeps it split into squads. A sentry (`"type": "sentry"` in a squad)
is a rooted growth that spits bolts across the 180° in front of it, has 300
HP and a weak point on its back that takes 3x damage. The `elitetest-<zone>`
job (`tools/test.sh`) runs the scripted cases.
The Desert (`--zone=desert`, tier 2, reached from the jungle with its key) is
one long canyon across a 400 m square, from your crashed dropship in the
south-west to the Lancer Spire's mesa in the north-east. It forks round a
table of rock (the Pumping Station on the south side, the pod crater on the
north, a slot canyon between), meets at the Desert Relay (the capstone, 5
waves), and forks again past the Sandstone Ruins or the Heron, a downed cargo
ship with a hold to walk into. Cliff paths run 10-13 m up along the walls,
with both uplinks on them; three natural arches cross from one to another, and
the Pumping Station climbs from the floor to the path in three decks.
There is no pad at the crash site: ships fly to and from the relay once you
hold it. `MAP_VERSION` in the zone script marks saves from the old ground, so
they load at an outpost. While the Spire lives it shoots down the canyon
(`scripts/campaign/spire_watch.gd`): its red light wanders the open ground,
swings to you if you cross it, then locks and fires 3.3 s later. Rock stops it, and so does
leaving the light once it holds still. Rock faces, wrecks and decks are built
by `scripts/environment/{canyon_walls,downed,pumpworks,thorn_claws}.gd`.
Sandstorms come at random by day (3-5 min, only when they can blow out
before dusk): the fog turns to sand, sight halves for both sides and lancers
can't lock on past 25 m (`HAZARD sandstorm` lines; `--sandstorm` starts one
at once, for stills). Sabotage sites (`scripts/campaign/sabotage.gd`, a
zone's `sabotages()`): hold E / X 2 s at each of three Thorn structures to
plant charges, then stay within 30 m for 45 s while waves come; walking 75 m
off or dying resets it, and fast travel is off meanwhile. Blowing it weakens
what it feeds: the Dropship Hive gets no reinforcements, the Lancer Spire
loses its last phase (`SABOTAGE` lines). The Lancer Spire, the desert's apex,
is a 15 m tower on a mesa in the north-east (`--at=apex_approach` is the
ramp's foot), revealed by the Sandstone Ruins log: three shield pylons, each
with a guard squad, keep it shielded; with them down its core opens for 10 s
at a time and only the open core takes damage. Its lance beams lock on like a
lancer's (break line of sight); at 60% it fires faster, at 30% twin beams.
The kill pays the desert key, 10 cores and the Hive Lance unlock.
`desertsystems-desert` (`tools/test.sh`) runs the scripted cases.

Frost (`--zone=frost`, tier 3, built on the arctic level) is one narrow valley
that folds back on itself twice and climbs 60 m, from the glacier's foot in the
south-east to the Frost Array, a station of three storeys and a roof, at its
head. You start on foot, in a whiteout that clears as you set out. The convoy
climbs the first stretch, under the icefall and the icebreaker at its lip, to
the fuel depot hive. The road turns back over the gorge bridge to the frozen
lake, where Rime waits by the ship, then up past the mast field hive to the
station and the seed hive behind it. Side ways: the gorge under the bridge, an
ice cave, the west gully's ice tunnel, and ledges up to the uplinks and lancer
nests. The capstone holdout is fought across the station's floors, round a
shaft open to the sky. The only landing pad is the station's, so until you
hold it there is no flight out. Terrain is still a height field; the floors,
the bridge, the ship's deck and the ice roofs are geometry on it, registered
with `arena._deck()` so posts, objectives and drops can stand on them
(`arena.floor_at()`: give a spec the storey's height as its y, or 0 for the
ground). It adds:
- Escorts (`scripts/campaign/escort.gd`, a zone's `escorts()`): hold E / X by
  the vehicle to start it; it drives its road at 4 m/s, stops while you're
  more than 30 m off or standing in front of it, and Thorn ambushes spring
  at set points along the way. Thorn in combat near it chip its 1,500 HP
  hull; wrecked, or if you die, a new one waits at the start of the road.
  The vehicle is on its own collision layer (16), which the player collides
  with and enemies don't, so it never wedges them. The spec (`road`,
  `vehicle`, `hp`, `speed`, `ambushes: [{at, from, types}]`) is data, so other
  zones can reuse it. `ESCORT` lines log it.
- Cold (`scripts/campaign/cold.gd`, under `hazards.gd`, when the zone has
  `heat_sources()`): at night or in a blizzard, away from heat (fire drums,
  burning wrecks, heaters, captured outposts), your shields recharge 30%
  slower; the HUD shows COLD or WARM by the compass. Blizzards (`blizzards()`:
  odds, roll interval, length) thicken the fog and snow and cut enemy sight
  to 55%; a zone can open in one (`opening`). `--blizzard` holds one for the whole run, `--no-blizzard` turns
  them off, `--blizzard-odds=<0..1>` sets the roll.
- Rime, the Siege Bulwark (`bosses/rime.gd`, `--at=apex_approach`): a 1.6x
  bulwark on the frozen lake, hidden until the Glaciologist's Recorder by
  the lake road. Four armour plates (shoulders and chest) keep its body at a
  tenth of the damage; each one shot off bares a weak point that takes double.
  Its slam sends a shockwave ring across the ice that you jump; at 50% each
  slam sends two, at 25% it adds mortar volleys (marked where they land). The
  kill pays the frost key, 12 cores and the shatter_core unlock.
`frosttest-frost` (`tools/test.sh`) runs the scripted cases for all three.

The Hulk (`--zone=hulk`, tier 5) is the last zone: the inside of the crashed
Thorn ship, a descent of 38 m along its spine. You land on the burning plain
beside it and go in by the wound in its flank, at 38 m: the wound hall with
the wrecked dropship, a ledge that looks down on the hatchery, and the shaft,
whose ledge winds down past a broken span to the middle landing. At 30 m are
the east uplink, the gantry and the gallery over the hold; at 22 m the
hatchery (the Hatchery Hive), the hold with the forward base in it, and the
fallen deck, from which a bridge crosses the cleft. At 10 m the Bulkhead and
Spine hives lie either side of that cleft, with the Heart Gate past the
bridge, and the throat goes down to the reactor chamber at 0 m.
`scripts/campaign/zones/hulk.gd` has the rooms (`CHAMBERS`), what joins them
(`ways`) and the ship's own height field for the roof (`_lid()`);
`scripts/environment/carcass.gd` draws the skin, the ribs, the flank and the
plain from it. A place on a slab over the floor goes in `upper_pois()`. Light doesn't follow the hour in
there (`indoors` in `zones.gd`). Each place has its own, with a reason for it:
daylight down the wound and the tears in the skin (`holes`), green off the
hatchery's pools, the company's blue-white lamps and flares along the way they
went, pale growth in the cleft, violet round the spine; red is kept for the
heart and the way down to it. `PLACES` colours the seams and veins, `AIRS` the
air and ambient light by where the camera is, `_lights()` the rest, `FLARES`
marks the mouth of each way on. A dead-end room off the vent pocket
(`SURVIVORS`) is kept flat, clear and shut to enemies for the cutscenes. Its hazards
(`scripts/campaign/membranes.gd`): acid pools burn the player (12 a second);
membrane gates block a pass or the corridor (movement, shots and the navmesh)
until the pylons feeding them fall, then open for good (saved; links carry
the navmesh across) and let out whatever waited behind them. The finale
(`scripts/campaign/finale.gd`) is locked, with the rule in the campaign log,
until the three hives, both uplinks and the forward base are done; then the
heart gate's pylons lose their shields, three gates lead down the corridor,
and in the chamber the Thorn Colossus walks a circle round the heart. Break
its four knees and it topples; destroy the three shield pylons and it starts
to regenerate; hold the overload switch and survive 7 waves at the heart
(every wave held burns it back) and the heart overloads, killing it, and the
campaign ends (`campaign.finish()`, the ending screen with the run's play
time, completion, difficulty, kills, deaths and a verdict). Leaving the
chamber or dying resets the fight; the gates stay open. `colossustest-hulk`
and `gatetest-hulk` (`tools/test.sh`) test both; `campaign-loop-hulk` plays
it through to the ending (within an hour of game time, not the other zones'
40 minutes).

`--test=<name>[,<name>...]` runs tests/<name>.gd (one after another); `--test=leveltest [--level=<id>]` checks each level's registry entry, layout, navmesh bakes and that the biggest enemies fit along every spawn path on the navmesh they use.

Navigation test: `godot --headless -- --navtest --level=<id>` bakes the level's
navmeshes (one per enemy size) and checks the Thorn can path from every spawn point to the player
spawn and both ammo caches on each. It exits non-zero on any failure.

Game-rules test: `godot --headless -- --test=gamerules` checks, against the
tables above:
- wave composition: which enemies show up from which wave, swarm waves with
  twice the stalkers, waves that keep growing, and the difficulty wave sizes
- the Difficulty table: enemy health, shields and damage, cache refills, your
  shield recharge delay and the health for clearing a wave
- the cache refill rule (at or below half, or out of frags) and the restock
  before each swarm wave
- best wave and score: kept per level and difficulty, saved on death, on
  closing the window and on leaving a run, and counted toward the easiest
  difficulty a run was played on

It takes a few seconds and reloads the scene a few times (leaving a run and
deploying another level both do).

Controller test: `godot --headless -- --padtest` feeds simulated Xbox
controller input into the real game. It checks menu navigation, look and
dead zone, analog movement, sprint, firing, weapon switching, aim assist (on
and off), pause and the Settings tab buttons. It prints PASS / FAIL per check
and exits non-zero on any failure.

To record a fly-through video with Godot's Movie Maker, run:

```bash
tools/godot.py --name=flythrough -- --write-movie out.avi --fixed-fps 24 -- --autotest --godmode --showcase=overview,trail,ruins,creek,crash,fps
```
