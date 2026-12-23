"""The VK-9's own reload cues, after tools/audio/effects.py: noise for the
rasp of metal and cloth, bent and driven tones for the weight.

    uv run --with numpy --with scipy --with soundfile python docs/art/vk9/sound.py

Writes assets/audio/effects/vk9_{seat,bolt,grip}.wav (mono, 44.1 kHz). The
magazine leaving the gun and touching the well already have clicks in the
"reload" clip; these are the contacts it has none for.
"""

import os

import numpy as np
import scipy.signal as sig
import soundfile as sf

R = 44100
OUT = os.path.join(os.path.dirname(__file__), "../../../assets/audio/effects")
rng = np.random.default_rng(909)


def filt(x, f, kind):
    return sig.sosfilt(sig.butter(2, f, kind, fs=R, output="sos"), x)


def make(name, seconds, peak, layers):
    t = np.arange(round(R * seconds)) / R
    x = t * 0

    def tone(f, d, bend=0.0, at=0.0, drive=1.0):
        u = np.maximum(t - at, 0)
        return np.tanh(drive * np.sin(2 * np.pi * (u * f + bend * 0.02 * (1 - np.exp(-u / 0.02))))) * np.exp(-u / d) * (t >= at)

    def air(lo, hi, d, at=0.0, rise=2500):
        n = filt(rng.normal(size=len(t)), [lo, hi], "bandpass")
        u = np.maximum(t - at, 0)
        return n / n.std() * np.exp(-u / d) * np.minimum(u * rise, 1)

    x = layers(tone, air)
    x = filt(x, 45, "highpass")
    x[:30] *= np.linspace(0, 1, 30)
    x[-900:] *= np.linspace(1, 0, 900)
    x *= peak / abs(x).max()
    sf.write(os.path.join(OUT, name + ".wav"), x, R, subtype="PCM_16")
    print(name, "%.2f s" % seconds, "peak %.1f dBFS" % (20 * np.log10(peak)), "rms %.1f dBFS" % (10 * np.log10((x**2).mean())))


# The magazine driven home: the palm's thump through a full magazine, the
# latch over its tooth, the rounds settling.
make("vk9_seat", 0.30, 0.56, lambda tone, air:
    0.95 * tone(96, 0.050, 150, drive=2.2)
    + 0.40 * tone(236, 0.026, 90)
    + 0.30 * air(180, 1500, 0.020)
    + 0.34 * air(1800, 7200, 0.007)
    + 0.30 * tone(1890, 0.011, 300, 0.009)
    + 0.20 * air(2400, 8800, 0.006, 0.009)
    + 0.05 * air(1200, 4200, 0.020, 0.032))

# The handle off its catch, then 34 ms later the carrier into the barrel.
make("vk9_bolt", 0.34, 0.60, lambda tone, air:
    0.30 * air(2100, 9000, 0.005)
    + 0.26 * tone(2430, 0.008, 420)
    + 0.10 * air(700, 3600, 0.016, 0.006, 90)
    + 0.90 * tone(128, 0.040, 190, 0.034, 2.4)
    + 0.46 * air(600, 5200, 0.012, 0.034)
    + 0.30 * tone(1130, 0.022, 260, 0.034)
    + 0.12 * tone(3270, 0.045, 0, 0.034)
    + 0.05 * tone(4610, 0.060, 0, 0.036))

# The support hand back on the handguard: glove leather, no metal.
make("vk9_grip", 0.20, 0.17, lambda tone, air:
    0.80 * tone(105, 0.030, 60)
    + 0.60 * air(160, 900, 0.022)
    + 0.10 * air(900, 3000, 0.028, 0.004, 300))
