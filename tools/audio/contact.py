# /// script
# requires-python = ">=3.12,<3.13"
# dependencies = ["numpy==2.5.5", "scipy==1.18.1", "soundfile==0.14.0"]
# ///
"""Boots and bullets on each surface. Render with uv run --script tools/audio/contact.py.

Every clip has its own seed, so adding a surface or a variant leaves the rest
of assets/audio/contact/ untouched. Pass family names to render just those.
Clips are matched on K-weighted energy, not peak: the footsteps to the biome
pairs they replace, the impacts to each other.
"""

import sys
import zlib
from pathlib import Path

import numpy as np
import scipy.signal as sig
import soundfile as sf

OUT = Path("assets/audio/contact")
R = 44100
TAU = 2 * np.pi


class Take:
    """One clip under construction: a clock, a seeded stream and a few sources."""

    def __init__(self, key, seconds):
        self.rng = np.random.default_rng([zlib.crc32(key.encode()), 33])
        self.t = np.arange(round(R * seconds)) / R
        self.x = np.zeros_like(self.t)

    def u(self, lo, hi):
        return self.rng.uniform(lo, hi)

    def gate(self, at, decay, attack=0.0007):
        d = np.maximum(self.t - at, 0)
        return -np.expm1(-d / attack) * np.exp(-d / decay)

    def swell(self, at, rise, fall):
        """Rises and falls smoothly: air and water moved, not struck."""
        d = self.t - at
        return np.where(d < 0, np.exp(-((d / rise) ** 2)), np.exp(-((d / fall) ** 2)))

    def noise(self, lo, hi):
        x = self.rng.normal(size=len(self.t))
        x = sig.sosfilt(sig.butter(2, [lo, hi], "bandpass", fs=R, output="sos"), x)
        return x / x.std()

    def air(self, lo, hi, at, decay, gain, attack=0.0007):
        self.x += gain * self.noise(lo, hi) * self.gate(at, decay, attack)

    def thump(self, f0, f1, at, decay, gain, attack=0.0025):
        d = np.maximum(self.t - at, 0)
        phase = TAU * (f1 * d + (f0 - f1) * 0.018 * -np.expm1(-d / 0.018))
        self.x += gain * np.sin(phase) * self.gate(at, decay, attack)

    def grains(self, count, at, spread, band, decay, gain, power=1.0):
        """Separate grits and clods. Most land early, the odd one is loud."""
        for _ in range(count):
            when = at + spread * self.rng.random() ** (1 + power)
            lo = self.u(band[0], 0.5 * (band[0] + band[1]))
            hi = min(lo * self.u(1.7, 3.2), band[1])
            loud = gain * self.rng.lognormal(-0.35, 0.6) * (1 - 0.6 * (when - at) / spread)
            n = min(len(self.t), int(R * (when + decay[1] * 7)))
            i = int(R * when)
            if n - i < 32:
                continue
            d = np.arange(n - i) / R
            x = self.rng.normal(size=n - i)
            x = sig.sosfilt(sig.butter(1, [lo, hi], "bandpass", fs=R, output="sos"), x)
            env = -np.expm1(-d / 0.0004) * np.exp(-d / self.u(*decay))
            self.x[i:n] += loud * x / (x.std() + 1e-9) * env

    def modes(self, at, f0, partials, gain, press=0.0):
        """A struck body. Each partial is (ratio, decay in s, level). `press`
        is how long the blow stays in contact: a rubber sole damps the top."""
        for ratio, decay, level in partials:
            f = f0 * ratio * self.u(0.965, 1.035)
            soft = 1 / (1 + (f * press * 2.2) ** 2)
            d = np.maximum(self.t - at, 0)
            wave = np.sin(TAU * f * d + self.u(-0.5, 0.5))
            self.x += gain * level * self.u(0.62, 1.3) * soft * wave * self.gate(at, decay, 0.0005 + press * 0.3)

    def bubbles(self, count, at, spread, band, gain, power=0.6):
        """Air pinched off under water rings upward as it closes."""
        for _ in range(count):
            when = at + spread * self.rng.random() ** (1 + power)
            f = band[0] * (band[1] / band[0]) ** self.rng.random()
            decay = np.clip(9.0 / f, 0.006, 0.045) * self.u(0.7, 1.4)
            d = np.maximum(self.t - when, 0)
            rise = self.u(0.15, 0.7) * f
            phase = TAU * (f * d + rise * d * d / (decay * 5))
            loud = gain * self.u(0.35, 1.0) * (f / band[0]) ** -0.35
            self.x += loud * np.sin(phase) * self.gate(when, decay, 0.0016)


# ------------------------------------------------------------------ boots

def earth(c):
    # A short gritty heel on packed loam, the toe rolling over, then leaves.
    c.thump(c.u(92, 108), c.u(56, 64), 0.001, 0.03, 0.95)
    c.air(95, 430, 0.001, 0.026, 0.42)
    c.grains(30, 0.002, 0.075, (900, 5200), (0.0014, 0.005), 0.42, 1.0)
    toe = c.u(0.078, 0.104)
    c.air(110, 560, toe, 0.021, 0.17, 0.004)
    c.grains(12, toe, 0.05, (1100, 5600), (0.0012, 0.004), 0.22)
    c.grains(int(c.u(9, 15)), toe + 0.02, 0.17, (2600, 9000), (0.0015, 0.0055), 0.2, 0.2)
    c.x += 0.045 * c.noise(2900, 7800) * c.swell(toe + 0.045, 0.03, 0.06)


PLATE = [(1.0, 0.044, 0.8), (1.46, 0.05, 0.6), (1.93, 0.047, 0.85), (2.52, 0.043, 0.62), (3.18, 0.04, 0.72), (4.05, 0.034, 0.55),
         (5.3, 0.028, 0.55), (7.1, 0.021, 0.42), (9.4, 0.015, 0.34), (12.6, 0.01, 0.25)]


def deck(c):
    # Rubber on a steel plate over a shallow void. The tap comes first.
    f0 = c.u(150, 163)
    c.air(1300, 4600, 0.0, 0.0032, 0.9, 0.0003)
    c.air(320, 1500, 0.0004, 0.012, 0.5, 0.0006)
    c.modes(0.0007, f0, PLATE, 0.62, 0.0004)
    c.air(85, 250, 0.001, 0.034, 0.27, 0.002)
    toe = c.u(0.086, 0.11)
    c.air(1500, 5200, toe, 0.002, 0.22, 0.0003)
    c.air(320, 1400, toe, 0.01, 0.15, 0.0008)
    c.modes(toe, f0 * c.u(1.04, 1.12), PLATE, 0.25, 0.0004)
    c.grains(7, 0.012, 0.09, (2200, 6500), (0.001, 0.003), 0.14)


SHEET = [(1.0, 0.07, 0.5), (1.38, 0.085, 0.55), (1.97, 0.092, 0.8), (2.71, 0.095, 0.7), (3.44, 0.086, 0.85), (4.6, 0.074, 0.62),
         (6.05, 0.06, 0.55), (8.3, 0.043, 0.42), (11.2, 0.03, 0.3)]


def metal(c):
    # The open ramp: a thinner sheet that rings on and buzzes at its bolts.
    f0 = c.u(205, 226)
    c.air(1600, 6200, 0.0, 0.0024, 0.6, 0.0003)
    c.modes(0.0006, f0, SHEET, 0.7, 0.0003)
    c.air(110, 330, 0.001, 0.028, 0.24, 0.0015)
    toe = c.u(0.084, 0.106)
    c.modes(toe, f0 * c.u(1.05, 1.16), SHEET, 0.27, 0.0003)
    c.grains(9, 0.012, 0.11, (2400, 7200), (0.001, 0.003), 0.13)


def stone(c):
    # Dry and hard. No ring, a scrape of grit under the sole.
    c.air(1900, 6400, 0.0, 0.0021, 0.72, 0.0002)
    c.air(280, 980, 0.0006, 0.0105, 0.62, 0.0005)
    c.thump(118, 78, 0.001, 0.019, 0.6)
    c.grains(17, 0.004, 0.09, (1500, 7200), (0.0008, 0.0028), 0.27)
    c.x += 0.1 * c.noise(1300, 5200) * c.swell(c.u(0.062, 0.08), 0.022, 0.032)
    toe = c.u(0.08, 0.1)
    c.air(1700, 5600, toe, 0.002, 0.27, 0.0003)
    c.air(300, 900, toe, 0.008, 0.19, 0.0006)


BOARD = [(1.0, 0.04, 1.0), (1.71, 0.031, 0.82), (2.6, 0.023, 0.6), (4.1, 0.014, 0.42), (6.3, 0.009, 0.26)]


def wood(c):
    # A plank on posts: a knock, a little give, a second plank answering.
    f0 = c.u(166, 184)
    c.air(900, 3600, 0.0, 0.0035, 0.42, 0.0004)
    c.modes(0.0006, f0, BOARD, 0.85, 0.0013)
    c.thump(96, 70, 0.001, 0.03, 0.4)
    toe = c.u(0.084, 0.108)
    c.modes(toe, f0 * c.u(1.12, 1.25), BOARD, 0.33, 0.0013)
    c.grains(8, 0.01, 0.12, (1300, 4800), (0.001, 0.0035), 0.12)


def snow(c):
    # Wind-packed snow: crystals breaking under a slow press, twice, no tap.
    c.thump(c.u(84, 98), 54, 0.004, 0.034, 0.6, 0.007)
    c.x += 0.3 * c.noise(240, 1100) * c.swell(0.022, 0.014, 0.03)
    c.grains(74, 0.004, 0.078, (620, 3300), (0.0011, 0.0038), 0.4, 0.25)
    toe = c.u(0.115, 0.14)
    c.x += 0.17 * c.noise(300, 1300) * c.swell(toe + 0.014, 0.016, 0.026)
    c.grains(52, toe, 0.074, (760, 3900), (0.001, 0.0034), 0.29, 0.25)
    c.grains(9, toe + 0.06, 0.1, (1900, 6200), (0.001, 0.003), 0.1, 0.2)


GLASS = [(1.0, 0.03, 0.8), (1.37, 0.024, 0.65), (2.08, 0.019, 0.75), (2.9, 0.014, 0.6), (4.3, 0.009, 0.45)]


def ice(c):
    # A hard clack on a thick sheet with water under it. The low note falls.
    c.air(2300, 8200, 0.0, 0.0024, 0.85, 0.0002)
    c.modes(0.0004, c.u(880, 1010), GLASS, 0.52, 0.00005)
    c.thump(c.u(250, 285), c.u(104, 118), 0.001, 0.042, 0.55, 0.0015)
    c.grains(12, 0.008, 0.08, (3400, 9200), (0.0006, 0.002), 0.24)
    toe = c.u(0.084, 0.106)
    c.air(2500, 8000, toe, 0.0019, 0.36, 0.0002)
    c.modes(toe, c.u(960, 1120), GLASS, 0.22, 0.00005)
    c.x += 0.05 * c.noise(3000, 8600) * c.swell(toe + 0.03, 0.016, 0.032)


def splash(c):
    # Ankle deep: the slap of the sole, a thrown sheet, then drops falling.
    c.air(520, 4200, 0.0, 0.011, 1.35, 0.0007)
    c.air(380, 1900, 0.002, 0.03, 0.6, 0.002)
    c.thump(150, 84, 0.001, 0.024, 0.42)
    c.x += 0.34 * c.noise(2600, 9200) * c.swell(0.03, 0.02, 0.062)
    c.x += 0.24 * c.noise(700, 3400) * c.swell(0.085, 0.04, 0.05)
    c.bubbles(26, 0.018, 0.2, (520, 2500), 0.3)
    c.bubbles(7, 0.16, 0.22, (1300, 3600), 0.15, 0.1)
    c.grains(16, 0.06, 0.26, (2600, 8200), (0.0012, 0.0045), 0.14, 0.2)


def wade(c):
    # Knee deep: water shoved aside by the shin and closing in behind it.
    push = c.u(0.03, 0.042)
    c.x += 0.85 * c.noise(130, 760) * c.swell(push, 0.024, 0.062)
    c.x += 0.4 * c.noise(650, 2700) * c.swell(push + 0.012, 0.026, 0.07)
    c.x += 0.1 * c.noise(2600, 7200) * c.swell(push + 0.03, 0.026, 0.085)
    c.x += 0.34 * c.noise(210, 1150) * c.swell(c.u(0.19, 0.23), 0.055, 0.075)
    c.bubbles(24, 0.03, 0.27, (240, 1150), 0.42)
    c.bubbles(9, 0.2, 0.25, (800, 2400), 0.16, 0.1)
    c.grains(8, 0.16, 0.26, (2400, 7000), (0.0012, 0.004), 0.08, 0.2)


# ---------------------------------------------------------------- bullets

def hit_dirt(c):
    # A thud with no ring. Clods patter down after it.
    c.thump(c.u(165, 190), c.u(72, 84), 0.0, 0.021, 0.95, 0.0008)
    c.air(260, 1500, 0.0, 0.0125, 0.68, 0.0004)
    c.air(1800, 5200, 0.0, 0.0036, 0.3, 0.0002)
    c.grains(17, 0.03, 0.22, (900, 4600), (0.0015, 0.0055), 0.15, 0.2)


STEEL = [(1.0, 0.036, 0.75), (2.32, 0.052, 0.9), (3.68, 0.068, 1.0), (5.21, 0.058, 0.72), (7.44, 0.038, 0.46), (9.8, 0.024, 0.28)]


def hit_metal(c):
    # A bright tick, a clank and a short ring, over before the next round.
    c.air(2600, 11000, 0.0, 0.0017, 0.9, 0.0001)
    c.modes(0.0002, c.u(560, 760), STEEL, 0.62)
    c.air(240, 760, 0.0002, 0.0085, 0.42, 0.0004)
    c.grains(7, 0.006, 0.07, (3800, 9800), (0.0007, 0.0024), 0.13)


def hit_stone(c):
    # Crack, a dry body and chips skittering off.
    c.air(1900, 8800, 0.0, 0.0034, 0.95, 0.0001)
    c.air(420, 1700, 0.0002, 0.0095, 0.62, 0.0003)
    c.thump(210, 130, 0.0, 0.0115, 0.42, 0.0006)
    c.grains(15, 0.012, 0.2, (2300, 8200), (0.0006, 0.0026), 0.25, 0.3)


def hit_wood(c):
    # A dead thock into green timber, bark coming away.
    c.modes(0.0002, c.u(330, 395), BOARD, 0.95, 0.0002)
    c.air(900, 4300, 0.0, 0.0038, 0.56, 0.0002)
    c.thump(170, 105, 0.0, 0.016, 0.42, 0.0006)
    c.grains(12, 0.008, 0.13, (1500, 6200), (0.0009, 0.0034), 0.2, 0.3)


def hit_water(c):
    # The slap at the surface, the cavity closing, the column falling back.
    c.air(1100, 7600, 0.0, 0.0044, 0.82, 0.0001)
    c.thump(260, 118, 0.001, 0.03, 0.5, 0.001)
    c.bubbles(3, 0.026, 0.02, (310, 620), 0.62, 0.0)
    c.x += 0.42 * c.noise(1500, 7400) * c.swell(0.042, 0.026, 0.085)
    c.bubbles(20, 0.04, 0.22, (640, 2900), 0.26, 0.4)
    c.grains(18, 0.1, 0.27, (2500, 8600), (0.001, 0.004), 0.16, 0.1)


def hit_snow(c):
    # A muffled punch into powder, then the hiss of what it threw up.
    c.thump(c.u(150, 172), 70, 0.0, 0.024, 0.85, 0.001)
    c.air(240, 1300, 0.0, 0.014, 0.6, 0.0006)
    c.grains(26, 0.006, 0.07, (900, 4200), (0.0012, 0.004), 0.26)
    c.x += 0.1 * c.noise(2600, 8200) * c.swell(0.05, 0.03, 0.08)


def hit_ice(c):
    # A sharp crack with a glassy edge and splinters skating away.
    c.air(2600, 11000, 0.0, 0.0026, 1.0, 0.0001)
    c.modes(0.0002, c.u(1080, 1330), GLASS, 0.6)
    c.thump(320, 128, 0.0, 0.03, 0.42, 0.0006)
    c.grains(18, 0.01, 0.23, (3600, 10500), (0.0005, 0.002), 0.27, 0.25)


# Seconds, variants, K-weighted energy (dB, as measured by energy() below) and
# the renderer. The biome steps sit between -29.8 and -27.0.
FAMILIES = {
    "earth": (0.42, 6, -28.6, earth),
    "deck": (0.40, 5, -27.6, deck),
    "metal": (0.52, 4, -28.6, metal),
    "stone": (0.34, 4, -28.6, stone),
    "wood": (0.36, 4, -28.2, wood),
    "snow": (0.40, 6, -28.6, snow),
    "ice": (0.36, 5, -28.6, ice),
    "splash": (0.52, 5, -26.6, splash),
    "wade": (0.60, 5, -26.6, wade),
    "hit_dirt": (0.34, 5, -27.0, hit_dirt),
    "hit_metal": (0.36, 5, -28.0, hit_metal),
    "hit_stone": (0.32, 4, -28.5, hit_stone),
    "hit_wood": (0.30, 4, -27.5, hit_wood),
    "hit_snow": (0.32, 4, -27.5, hit_snow),
    "hit_ice": (0.36, 4, -28.5, hit_ice),
    "hit_water": (0.52, 5, -25.5, hit_water),
}


def energy(x):
    """K-weighted (BS.1770) sound exposure over one second, in dB."""
    x = sig.lfilter([1.5308412300, -2.6509799951, 1.1690790799], [1, -1.6636551132, 0.7125954280], x)
    x = sig.lfilter([1, -2, 1], [1, -1.9891696736, 0.9891990357], x)
    return 10 * np.log10(np.sum(x**2) / R + 1e-12)


def finish(x, target):
    x = sig.sosfilt(sig.butter(2, 42, "highpass", fs=R, output="sos"), x)
    x = np.tanh(1.5 * x / np.abs(x).max())
    x[:22] *= np.linspace(0, 1, 22)
    x[-2200:] *= np.linspace(1, 0, 2200) ** 2
    x *= 10 ** ((target - energy(x)) / 20)
    peak = np.abs(x).max()
    assert peak < 0.97, f"peak {peak:.2f}: lower the family's target"
    return x


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for family in sys.argv[1:] or FAMILIES:
        seconds, variants, target, draw = FAMILIES[family]
        for i in range(variants):
            key = f"{family}_{i}"
            c = Take(key, seconds)
            draw(c)
            x = finish(c.x, target)
            sf.write(OUT / (key + ".wav"), x, R, subtype="PCM_16")
            print(f"{key:14s} peak {20 * np.log10(np.abs(x).max()):6.1f} dBFS")


if __name__ == "__main__":
    main()
