"""Offline rendering primitives. Paths are relative to the project root."""

from pathlib import Path
import subprocess
import tempfile
import imageio_ffmpeg
import numpy as np
import scipy.signal as sig
import soundfile as sf

OUT = Path("assets/audio")
R = 44100
rng = np.random.default_rng(351)
pi = np.pi


def clock(d):
    return np.arange(round(R * d)) / R


def filt(x, f, kind="lowpass"):
    return sig.sosfilt(sig.butter(2, f, kind, fs=R, output="sos"), x, axis=0)


def noise(t, lo, hi):
    x = filt(rng.normal(size=len(t)), [lo, hi], "bandpass")
    return x / x.std()


def norm(x):
    return x / (1e-8 + abs(x).max())


def put(a, at, x, v, p=0):
    i = round(at * R)
    n = min(len(x), len(a) - i)
    if n <= 0:
        return
    a[i : i + n] += x[:n, None] * v * np.sqrt([1 - p, 1 + p])


def room(a, decay, wet):
    t = clock(decay * 1.5)
    for k in range(2):
        ir = noise(t, 220, 6200) * np.exp(-6 * t / decay) * (t > 0.028)
        a[:, k] += wet * sig.fftconvolve(a[:, k], ir / np.linalg.norm(ir))[: len(a)]


def vorbis(folder, name, a, quality):
    dest = OUT / folder / (name + ".ogg")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temp:
        path = Path(temp) / "render.wav"
        sf.write(path, a, R, subtype="PCM_24" if folder == "music" else "PCM_16")
        subprocess.run(
            [
                imageio_ffmpeg.get_ffmpeg_exe(),
                "-loglevel",
                "error",
                "-y",
                "-i",
                str(path),
                "-c:a",
                "libvorbis",
                "-q:a",
                str(quality),
                str(dest),
            ],
            check=True,
        )
