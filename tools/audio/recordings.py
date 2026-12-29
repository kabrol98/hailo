"""Cut, slow and shape the field recordings in field/ (README.md lists them)."""

import functools
from pathlib import Path

import numpy as np
import scipy.signal as sig
import soundfile as sf

R = 44100
FIELD = Path(__file__).parent / "field"


def band(x, low, high, order=2):
    if low:
        x = sig.sosfilt(sig.butter(order, low, "high", fs=R, output="sos"), x)
    if high:
        x = sig.sosfilt(sig.butter(order, high, "low", fs=R, output="sos"), x)
    return x


def unit(x):
    return x / (np.abs(x).max() + 1e-9)


@functools.cache
def field(name):
    """One from field/, or with a folder in its name one of the game's own."""
    x, rate = sf.read(Path("assets/audio") / f"{name}.wav" if "/" in name else FIELD / f"{name}.ogg")
    x = x if x.ndim == 1 else x.mean(1)
    return sig.resample_poly(x, R, rate) if rate != R else x


def cut(name, a=0.0, b=None, rate=1.0, low=0, high=0, fade=0.03):
    """Seconds a to b of a recording at `rate` times its speed."""
    x = field(name)[round(a * R) : None if b is None else round(b * R)]
    n = round(len(x) / rate)
    if rate < 1:   # keep the slowed top end from sounding like a tape
        x = np.interp(np.arange(n) * rate, np.arange(len(x)), x)
    else:
        x = sig.resample(x, n)
    x = unit(band(x, low, high))
    k = min(round(fade * R), n // 3)
    x[:k] *= np.linspace(0, 1, k) ** 2
    x[-k:] *= np.linspace(1, 0, k)
    return x


def shaped(x, *keys):
    u = np.linspace(0, 1, len(x))
    return x * np.interp(u, [k[0] for k in keys], [k[1] for k in keys])
