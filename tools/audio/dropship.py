"""The dropship's engines, heard from the ground: a loop with no seam."""

from pathlib import Path

import numpy as np
import soundfile as sf

SR, SECONDS = 44100, 4
n = SR * SECONDS
t = np.arange(n) / SR
rng = np.random.default_rng(41)


def band(low, high):
    """Noise shaped in the frequency domain, so its end meets its start."""
    f = np.fft.rfftfreq(n, 1 / SR)
    gate = 1 / (1 + (low / np.maximum(f, 1)) ** 6) / (1 + (f / high) ** 4)
    x = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * gate, n)
    return x / x.std()


# Whole numbers of cycles in the loop. Two engines, a hair apart.
tone = sum(
    a * np.sin(2 * np.pi * f * t + p)
    for f, a, p in [
        (46, 0.9, 0),
        (46.5, 0.8, 1),
        (92, 0.5, 2),
        (138.25, 0.3, 0.4),
        (611, 0.05, 1),
        (613.5, 0.05, 0),
    ]
)
beat = 1 + 0.22 * np.sin(2 * np.pi * 11.5 * t)
x = beat * (0.5 * tone + 0.42 * band(40, 420)) + 0.14 * band(900, 4200)
x = np.tanh(0.7 * x)
sf.write(
    Path("assets/audio/effects/dropship.wav"), 0.6 * x / abs(x).max(), SR, "PCM_16"
)
