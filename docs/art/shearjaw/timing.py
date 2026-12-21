"""Shared pose charts and film cuts for picture and sound. Times are half-open."""

from typing import NamedTuple

FPS = 48
# Two joint solves per chart frame preserve stance when FK rotations are
# interpolated by a game running at an arbitrary refresh rate.
SUBSTEPS = 2
SAMPLE_RATE = FPS * SUBSTEPS
LENGTHS = {
    "Idle": 168,
    "Walk": 28,
    "Run": 18,
    "Gather": 18,
    "Shoot": 24,
    "Swipe": 24,
    "Hit": 16,
    "Leap": 30,
    "Land": 22,
    "Pounce": 96,
    "Death": 48,
    "Alert": 72,
    "Guard": 96,
    "Rake": 24,
    "Ambush": 130,
}
LOOPS = ("Idle", "Walk", "Run", "Gather", "Guard")

RATE = 24
REVOLUTION = 4 * LENGTHS["Idle"] * RATE // FPS
TAIL = 11


class Shot(NamedTuple):
    name: str
    clip: str
    frames: int
    first: float
    last: float

    def chart(self, t):
        """Map a normalized cut time to the animator's 48 Hz chart."""
        if self.name == "flight":
            # Run in and out fast, slowing to read the shape at full extension.
            t = 0.46 * t + 0.54 * (4 * (t - 0.5) ** 3 + 0.5)
        return self.first + (self.last - self.first) * t

    def at(self, frame):
        """Time in seconds of a named action beat, including the speed ramp."""
        a, b = 0.0, 1.0
        for _ in range(24):
            t = (a + b) / 2
            if self.chart(t) < frame:
                a = t
            else:
                b = t
        return (start(self) + self.frames * (a + b) / 2) / RATE


CUTS = (
    Shot("scent", "Idle", 54, 15, 93),
    Shot("cry", "Alert", 54, 0, 62),
    Shot("charge", "Shoot", 32, -6, 24),
    Shot("chase", "Ambush", 32, 0, 42),
    Shot("coil", "Pounce", 24, 8, 28),
    Shot("flight", "Pounce", 52, 28, 58),
    Shot("brace", "Pounce", 36, 58, 96),
    Shot("turn", "Guard", 28, 62, 96),
    Shot("slash", "Rake", 13, 0, 13),
)
TOTAL = sum(c.frames for c in CUTS)


def start(shot):
    return sum(c.frames for c in CUTS[: CUTS.index(shot)])
