"""What the cutscene scores share: two mixes of one length, an orchestra to
write for the first and field recordings to cut for the second."""

import json
from pathlib import Path

import numpy as np
import pyloudnorm as loud
import scipy.signal as sig
import soundfile as sf
from orchestra import sample
from recordings import R, band, cut, shaped

OUT = Path("assets/audio/scene")
SWELL = ((0, 0), (0.35, 1), (0.7, 0.6), (1, 0))


class Scene:
    def __init__(self, name, beats, tail=1.5, seed=7):
        self.name = name
        self.b = beats
        self.length = beats["end"] + tail
        self.n = round(self.length * R)
        self.rng = np.random.default_rng(seed)
        self.music = np.zeros((self.n, 2))
        self.sound = np.zeros((self.n, 2))

    # -------------------------------------------------------------- mixing
    def env(self, *keys):
        return np.interp(np.arange(self.n) / R, [k[0] for k in keys], [k[1] for k in keys])

    def put(self, mix, at, x, gain=1.0, pan=0.0):
        i = round(at * R)
        if i < 0:
            x, i = x[-i:], 0
        x = x[: max(0, self.n - i)]
        if not len(x):
            return
        if x.ndim == 1:
            a = (np.clip(pan, -1, 1) + 1) * np.pi / 4
            x = np.stack([x * np.cos(a), x * np.sin(a)], 1) * 1.2
        mix[i : i + len(x)] += gain * x

    def hit(self, at, name, gain=1.0, pan=0.0, a=0.0, b=None, rate=1.0, low=0, high=0, shape=None, fade=0.004):
        """A piece of a recording, in the sound mix."""
        x = cut(name, a, b, rate, low, high, fade)
        self.put(self.sound, at, shaped(x, *shape) if shape else x, gain, pan)

    def bed(self, name, keys, gain=1.0, a=0.0, b=None, rate=1.0, low=0, high=0, pan=0.0):
        """A recording going round for the whole scene, its level drawn by keys.
        It comes in a different place in each ear."""
        x = cut(name, a, b, rate, low, high, 0.001)
        k = min(round(0.8 * R), len(x) // 3)
        body = x[:-k].copy()
        w = np.linspace(0, 1, k)
        body[:k] = x[:k] * np.sqrt(w) + x[-k:] * np.sqrt(1 - w)
        t = np.arange(self.n)
        two = np.stack([body[t % len(body)], body[(t + len(body) // 2) % len(body)]], 1)
        two = two / (np.sqrt((two**2).mean()) + 1e-9) * 0.1
        side = np.array([1 - max(0, pan), 1 + min(0, pan)])
        self.sound += two * side * self.env(*keys)[:, None] * gain

    # ----------------------------------------------------------- orchestra
    def held(self, at, dur, notes, gain, ins=48, shape=((0, 0), (0.15, 1), (0.8, 1), (1, 0)), bend=0.0, wide=0.8):
        """Notes that stay. shape: the level over the length. bend: semitones it slides by the end."""
        n = round(dur * R)
        for i, key in enumerate(notes):
            x = sample(ins, key, 6.0)
            loop = x[round((0.0 if ins == 44 else 1.2) * R) : round(5.6 * R)]
            f = round(0.25 * R)
            y, w = np.zeros(n + len(loop) * 2), np.ones(len(loop))
            w[:f], w[-f:] = np.linspace(0, 1, f), np.linspace(1, 0, f)
            for k in range(0, n + len(loop) - 1, len(loop) - f):
                e = min(len(loop), len(y) - k)
                y[k : k + e] += (loop * w)[:e]
            speed = 2 ** (bend * (np.arange(n) / n) ** 1.6 / 12)
            y = np.interp(np.minimum(np.cumsum(speed), len(y) - 2), np.arange(len(y)), y)
            e = np.interp(np.arange(n) / n, [s[0] for s in shape], [s[1] for s in shape])
            self.put(self.music, at, y * e, gain, -wide + 2 * wide * i / max(1, len(notes) - 1) if len(notes) > 1 else 0)

    def note(self, at, key, dur, gain, ins=0, pan=0.0, attack=0.0, dull=0):
        """One struck or blown note, left to ring."""
        x = sample(ins, key, dur)
        x = x * np.minimum(1, np.arange(len(x)) / max(1, attack * R)) if attack else x
        self.put(self.music, at, band(x, 0, dull) if dull else x, gain, pan)

    def brass(self, at, notes, dur, gain, swell=0.25, ins=(57, 58, 61, 43)):
        n = round((dur + 1.2) * R)
        out = np.zeros((n, 2))
        for i, key in enumerate(notes):
            for v in ins:
                for cents in (-7, 6):
                    x = sample(v, key, dur)
                    x = sig.resample(x, round(len(x) * 2 ** (-cents / 1200)))[:n]
                    e = np.minimum(1, np.arange(len(x)) / (swell * R)) ** 1.5
                    a = (np.clip(0.5 * (i - 1) + 0.12 * cents / 7, -0.8, 0.8) + 1) * np.pi / 4
                    out[: len(x)] += np.stack([np.cos(a) * x * e, np.sin(a) * x * e], 1) * 0.24
        x = np.tanh(2.4 * out) * 0.6
        k = np.sin(np.pi * np.clip(np.arange(n) / R / dur, 0, 1)) ** 0.7
        low, high = (np.stack([band(x[:, c], 0, f) for c in (0, 1)], 1) for f in (900, 4300))
        self.put(self.music, at, low + (high - low) * k[:, None], gain)

    def drum(self, at, gain, kind="taiko", key=36, dull=2600):
        x = sample({"taiko": 116, "timpani": 47}[kind], key, 2.2)
        self.put(self.music, at, band(x, 28, dull), gain * self.rng.uniform(0.92, 1.0), self.rng.uniform(-0.25, 0.25))

    def drone(self, keys, root=36.7, gain=0.3):
        t = np.arange(self.n) / R
        x = sum(a * np.sin(2 * np.pi * root * m * t + 1.5 * np.sin(2 * np.pi * r * t)) for m, a, r in
                [(1, 0.9, 0.07), (1.5, 0.32, 0.11), (2, 0.24, 0.05)])
        self.put(self.music, 0, x * self.env(*keys), gain)

    # ----------------------------------------------------------- finishing
    def room(self, x, seconds, bright=4500, wet=0.3):
        n = int(seconds * R)
        out = []
        for _ in range(2):
            tail = band(self.rng.normal(size=n) * np.exp(-6.2 * np.arange(n) / n), 90, bright, 1)
            tail[: int(0.012 * R)] = 0
            out.append(tail / np.sqrt((tail**2).sum()))
        return x + wet * np.stack([sig.fftconvolve(x[:, c], out[c])[: len(x)] for c in range(2)], 1)

    def finish(self, music=-23.0, sound=-19.0, hall=(3.2, 0.5), place=(1.4, 0.18), preview=None, dull=None):
        """dull: how far under water the world is, by time."""
        done = []
        OUT.mkdir(parents=True, exist_ok=True)
        for name, mix, level, (tail, wet) in (("music", self.music, music, hall), ("sound", self.sound, sound, place)):
            if not np.abs(mix).max():
                continue
            x = self.room(mix, tail, 5200, wet)
            if dull:
                k = self.env(*dull)[:, None]
                x = x * (1 - k) + np.stack([band(x[:, c], 0, 420) for c in (0, 1)], 1) * k * 1.2
            x[-R:] *= np.linspace(1, 0, R)[:, None]
            x = x - x.mean(0)
            x *= 10 ** ((level - loud.Meter(R).integrated_loudness(x)) / 20)
            x = np.tanh(x) if np.abs(x).max() > 0.95 else x
            x *= min(1, 0.93 / np.abs(x).max())
            # a second at a time: libsndfile's Vorbis encoder runs out of stack on a long one
            with sf.SoundFile(OUT / f"{self.name}_{name}.ogg", "w", R, 2, "VORBIS", format="OGG") as f:
                for i in range(0, len(x), R):
                    f.write(x[i : i + R].astype(np.float32))
            print(f"{self.name} {name} {len(x) / R:.1f} s, peak {np.abs(x).max():.2f}, {loud.Meter(R).integrated_loudness(x):.1f} LUFS")
            done.append(x)
        if preview:
            sf.write(preview, np.clip(sum(done), -1, 1), R)


def beats(path):
    """The BEATS lines a scene prints when it plays, by scene."""
    out, name = {}, None
    for line in Path(path).read_text().splitlines():
        if line.startswith("CUTSCENE "):
            name = line.split()[1]
        elif line.startswith("BEATS "):
            out.setdefault(name, []).append(json.loads(line[6:]))
    return out
