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
python tools/audio/thorn.py
python tools/audio/ambience.py
for track in snowfall first_light summit vanguard; do
    python tools/audio/score.py "$track"
done
```

Reimport changed audio in Godot and run `tools/test.sh --only='audiotest|thorntest'`.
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

- `thorn.py` defines vocal resonances and movement contacts per species.
  Regular Thorn have move, idle, pain, alert and ready cues. Bosses keep
  their scripted attack calls and add move, idle and pain layers. The
  Colossus emits a contact signal for each foot. Run the renderer from the
  root and import the new WAVs before running the tests.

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

Speech is synthetic and baked offline with Kokoro. The game only needs the
mono Ogg files and their non-looping imports. Put `kokoro-v1.0.onnx` and
`voices-v1.0.bin` from [Kokoro ONNX v1.0](https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0)
in a directory outside the project. In the render environment run

```sh
uv pip install kokoro-onnx==0.6.1 onnxruntime==1.32.0
python tools/audio/dialogue.py /path/to/models --missing
```

The renderer reads the campaign scripts, including the opening's location
variants. Each filename is the MD5 of the complete UTF-8 line including
the speaker and a colon followed by a space. A changed line gets a new file.
Remove obsolete clips and their imports after script edits. Omit `--missing`
to recast an existing speaker or change processing. Reimport and run
`tools/test.sh --only='audiotest|colossustest'`.
