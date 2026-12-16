"""Shared General MIDI sample bank for offline scores."""

from pathlib import Path
import functools
import tinysoundfont as ts
import numpy as np
from render import R, norm

s = ts.Synth(samplerate=R)
bank = s.sfload(str(next(Path(ts.__file__).parent.parent.glob("pretty_midi/*.sf2"))))


@functools.lru_cache(None)
def sample(ins, key, d):
    s.sounds_off()
    s.program_select(0, bank, 0 if ins >= 0 else 128, max(ins, 0), ins < 0)
    s.noteon(0, key, 100)

    def render(n):
        return (
            np.frombuffer(s.generate_simple(round(n * R)), np.float32)
            .reshape(-1, 2)
            .mean(1)
        )

    x = render(d)
    s.noteoff(0, key)
    x = np.r_[x, render(0.45)]
    x[-2205:] *= np.linspace(1, 0, 2205)
    return norm(x)
