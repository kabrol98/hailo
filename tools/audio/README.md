# Verdant Hold audio sources

The game loads the rendered files in `assets/audio`. Python and FFmpeg are
only needed to change those files. The original score uses the TimGM6mb
SoundFont packaged with pretty_midi, rendered through TinySoundFont. The
effects and ambience use oscillators, filters and seeded noise.

## Rebuild

Run from the repository root in a worktree. Only run the render commands
for the banks you want to overwrite. The offline renderer does not need a
MIDI input, PortAudio or an output device.

```sh
uv venv --python 3.12 build/audio-env
. build/audio-env/bin/activate
uv pip install numpy==2.5.5 scipy==1.18.1 soundfile==0.14.0 pyloudnorm==0.2.0 imageio-ffmpeg==0.8.2
uv pip install --no-deps tinysoundfont==0.3.7 pretty_midi==0.2.11.post0
python tools/audio/effects.py
python tools/audio/contact.py
python tools/audio/bosses.py
python tools/audio/creatures.py
python tools/audio/ambience.py
for track in snowfall first_light summit vanguard; do
    python tools/audio/score.py "$track"
done
```

Reimport changed audio in Godot and run `tools/test.sh --only='audiotest|thorntest|contacttest'`.
Keep the Ogg import files with looping enabled. Different Vorbis serial
numbers can change file hashes even when the decoded samples are identical.

## Editing

- Each wave arrangement uses 36 bars of 4/4 at 90 BPM. Keep chord changes and
  total length aligned between parts. The last six seconds of reverb wrap
  into the opening. `score.py` uses zero-based General MIDI programs and
  pitch numbers. Each melody entry gives onset in beats, pitch and duration.
- `ambience.py` overlaps the first and last seconds to make a 32-second loop.
  A new biome can use the jungle fallback or add a bed, matching step pair
  and a wet level in `Soundscape.ROOMS`.
- `effects.py` outputs mono WAVs. Use `Sfx.play_at` for world cues and
  `Sfx.play_ui` for local feedback. Register new cues in `Sfx.ALL`.
  Pitch randomness in the existing gameplay calls is preserved in headless
  simulations. Additional cosmetic variation should use a separate sequence.

- `creatures.py` cuts every Thorn's voice, footfall and death from real
  animals, one per species, and `bosses.py` the bosses'. Nothing that is alive is
  synthesized: the oscillators these replaced scored as "Boing" and worse with
  an AudioSet tagger. Score a new cue with one before you keep it. Clips are
  mono, looping off. Steps come from foot contacts, the Colossus signals
  each foot, and crowded waves limit concurrent voices by cue.

## Campaign score

Each zone uses one 48-bar timeline. Edit the key, scale, meter, tempo, lead,
accompaniment, accents, chord sequence and melody in `campaign_score.py`.
Rebuild all four arrangements of a zone together so their bar lines match.
Run with the same environment as the wave music and enable looping on import.

```sh
for zone in jungle desert frost meridian hulk; do
    for state in explore search combat apex; do
        python tools/audio/campaign_score.py "$zone" "$state"
    done
done
```

## Campaign voices

Every line is acted by `direct.py`: Qwen3-TTS VoiceDesign, run locally, gets a
description of the person (`PEOPLE`) and a direction for the line (`DIRECTIONS`
for the cutscenes, `PLACES` for everything else). It renders five takes and keeps
the one with the right words in the voice closest to that person's first line.

The words are in `scripts/campaign/recordings.gd`, `tutorial.gd`, `hazards.gd`,
`finale.gd`, `callouts.gd` and `scripts/cutscene/`. A new line needs a direction
and a take, and audiotest fails until it has one. A changed line is a new line:
delete the take of the old one.

```sh
uv pip install mlx-audio==0.6.12
python tools/audio/direct.py /path/to/VoiceDesign /path/to/Base --new
```

`--only OKAFOR` acts one person's lines again and `--takes 8` tries harder. The
[weights](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-VoiceDesign-8bit)
go outside the project; Base is only used to compare voices.

The takes live in `cast/dry/`. `python tools/audio/dialogue.py` puts them on the
air again: a headset for Command and anyone on the radio, a failing link for
pilots, a wider one for recordings, and nothing for people standing next to the
player (`BESIDE`). Consecutive lines by one speaker in one array share a single
opening and closing click, so run it after regrouping lines.

`brood_wakes.py` writes the score and the sound of the Brood Mother's waking to
the beats of her performance (`docs/art/thorn/README.md`). Everything she and
the ground do is cut from recordings in `field/`, slowed to her size; nothing is
synthesized. `field_cuts.py` made those cuts from the files below, all CC0 or public domain.
`bosses.py` cuts her four cues in the fight the same way.

| In `field/` | From |
|---|---|
| `tiger_low`, `tiger_roars` | Wikimedia Commons, `439280 schots angry-tiger.wav` (CC0) |
| `gator_long`, `gator_short`, `gator_deep` | Wikimedia Commons, `Alligatorbellow1.ogg` and `27alligator2bellow.ogg` (public domain) |
| `bison`, `bison_far`, `elk_*`, `eagle`, `raven`, `fox` | National Park Service, Yellowstone sound library (public domain; they ask for the credit) |
| `beast` | OpenGameArt, "Big scary troll sounds" by darsycho (CC0) |
| `thunder` | OpenGameArt, "Rain, long thunder" by wuxiascrub (CC0) |
| `cave_in`, `quake` | OpenGameArt, "Cave in" by starninjas, "Earthquake and open sesame" by mieki256 (CC0) |
| `wood_*`, `metal_*`, `bfh1_*` | OpenGameArt, "100 CC0 metal and wood SFX" and "75 CC0 breaking, falling, hit SFX" by rubberduck |

`scenes.py` does the same for every other cutscene, with the instruments and
helpers in `scene_kit.py`. It reads each scene's beats, which the game prints as
it plays (`BEATS {...}` after `CUTSCENE <name>` in the log), so a scene that is
retimed is scored again from its own log:

```sh
python tools/audio/scenes.py beats.txt after hulk_falls --preview /tmp/scenes
```

Its recordings, all CC0:

| Sound | From |
|---|---|
| gunfire, near and far | OpenGameArt, "Gunshots" by kurt |
| explosions | OpenGameArt, "Chunky Explosion" by Joth, "Muffled Distant Explosion" by NenadSimic |
| engines, wind | OpenGameArt, "Rocket engine" by theMinesAreShakin, "Mild wind background noise" by Bashar3A |
| radio | OpenGameArt, "Radio noise" by Kresiek The Furry |
| crowd, heartbeat | OpenGameArt, "Crowd shouting" by StarNinjas, "Heartbeat" by bart |
| glass, timber, fire | OpenGameArt, "Ice shatters" by IgnasD, "Tree creaking" by AntumDeluge, "Fire crackling", "100 CC0 SFX #2" by rubberduck |
| field, morning | OpenGameArt, "Crickets" by Wolfgang_ |
| heart monitor | Wikimedia Commons, "Heart Monitor Beep" by samfk360 |

`arsenal.py` makes the guns the same way: the human ones from close recordings of real firearms, their reloads from
recordings of actions and magazines, the Thorn's from flesh, bone, beasts and fire. It also makes the general explosion. `arsenal_cuts.py` made its cuts.
`python tools/audio/arsenal.py [names]`, in the same environment. All of it is CC0.

| In `field/` | From |
|---|---|
| `gun_*` | OpenGameArt, "The Free Firearm Sound Library" by Ben Jaszczak and others (AK-47, AR-15, Carl Gustav M45, 1911, Mosin Nagant, 1917, Nova, Model 12) |
| `far_*` | the same library, from the microphones further off (1911, 1917, Arisaka, AR-15, AK-47, Model 12, M45, Tikka) |
| `mag_rifle`, `pump` | OpenGameArt, "Gun Reload Sounds" |
| `mag_pistol`, `shell_in`, `clicks` | OpenGameArt, "Handgun Reload Sound Effect", "Shotgun Reload Sound Effects", "Equipment clicks III" |
| `spark`, `sparks` | OpenGameArt, "Electricity Sound Effects" (a small Tesla coil) |
| `fire`, `ignition` | OpenGameArt, "Fire Crackling", "Flare Ignition" |
| `burst_*`, `bang_spit`, `firework_hiss` | OpenGameArt, "25 CC0 bang / firework SFX" by rubberduck |
| `blast` | OpenGameArt, "Chunky Explosion" by Joth |
| `blast_far` | OpenGameArt, "Muffled Distant Explosion" by NenadSimic |
| `burst` | OpenGameArt, "Rocket Engine" |
| `motor` | OpenGameArt, "100 CC0 SFX #2" by rubberduck (machine loop 4) |
| `gore*` | OpenGameArt, "2 Wooden Squish Splatter Sequences" by Independent.nu |
| `slap_*` | OpenGameArt, "40 wet towel club/pound/hit/attack sounds" |

`dropship.py` makes the engine loop, `assets/audio/effects/dropship.wav`.

The renderer reads the campaign scripts, including the opening's location
variants. Each filename is the MD5 of the complete UTF-8 line including
the speaker and a colon followed by a space. A changed line gets a new file.
Remove obsolete clips and their imports after script edits.

Use `--only` with one or more filename prefixes to retake individual lines.
The seed offset (`--seed 1`, for example) can vary the reading. Omitting both
`--missing` and `--only` replaces the whole cast. Batch composition can
affect delivery. Check new takes against the script before committing them.
Keep looping off on import. Run `tools/test.sh --only='audiotest|colossustest'`.
