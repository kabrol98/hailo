# /// script
# requires-python = ">=3.12,<3.13"
# dependencies = ["numpy==2.5.5", "scipy==1.18.1", "soundfile==0.14.0", "imageio-ffmpeg==0.8.2"]
# ///
"""Small physical sounds close to the player. Render with uv run --script tools/audio/thorn_foley.py."""

import numpy as np
import soundfile as sf
from render import OUT, R, clock, filt, noise, norm, pi, rng


def gate(t, start, decay, attack=0.00072):
    d = np.maximum(t - start, 0)
    return -np.expm1(-d / attack) * np.exp(-d / decay)


def modes(t, at, hz, ring, ratios=(1.0, 1.537, 2.74, 3.369, 5.884)):
    # Inharmonic impact, higher modes damp faster.
    x = np.zeros_like(t)
    for i, ratio in enumerate(ratios):
        f = hz * ratio
        x += (
            gate(t, at, ring / (1 + 0.26 * i))
            * np.sin(2 * pi * (t - at) * f + rng.uniform(0, 2 * pi))
            / (1 + 0.58 * i)
        )
    return x


def strike(t, at, hz, decay):
    thud = 2 * pi * (t - at) * hz + 9 * np.log1p(123 * np.maximum(t - at, 0))
    return gate(t, at, decay) * np.sin(thud) + noise(t, 45, 860) * gate(t, at, 0.021) * 0.45


def drip(t, at, f, decay):
    dt = np.maximum(0, t - at)
    return np.sin(2 * pi * (dt * f + dt**2 * 3151)) * gate(t, at, decay, 0.0021)


def write(key, x):
    x = filt(x, 42, "highpass")
    x = np.tanh(norm(x) * 1.81)
    x[-730:] *= np.linspace(1, 0, 730) ** 2
    x = norm(x) * 0.843
    path = OUT / "thorn" / (key + ".wav")
    sf.write(path, x, R, subtype="PCM_16")
    print(path, "%.3f s" % (len(x) / R), "rms %.1f dB" % (20 * np.log10(np.std(x))))


def render():
    t = clock(0.414)
    # A catch lets go, then the slide hits a second stop on return.
    snap = noise(t, 1800, 8400) * gate(t, 0.012, 0.008) + modes(t, 0, 577, 0.023)
    write("latch", 0.41 * snap + 0.86 * modes(t, 0.037, 263, 0.03) + 0.36 * strike(t, 0.044, 126, 0.019))
    hit = strike(t, 0.001, 81, 0.048) + modes(t, 0.004, 314, 0.057) + 0.51 * modes(t, 0.019, 905, 0.039)
    for i in range(21):
        at = rng.uniform(0.012, 0.142)
        hit += 0.181 * gate(t, at, rng.uniform(0.004, 0.014)) * noise(t, 1080, 8990)
    write("ground", hit)
    write(
        "trooper_action",
        0.78 * snap
        + modes(t, 0.022, 391, 0.047)
        + 0.48 * modes(t, 0.085, 507, 0.024)
        + 0.33 * noise(t, 850, 2960) * gate(t, 0.04, 0.035),
    )
    t = clock(0.747)
    # An exhaust burp and the slower return of the carrier.
    y = strike(t, 0.004, 57, 0.079) + noise(t, 138, 1555) * gate(t, 0.012, 0.079, 0.021) * 0.477
    y += (
        modes(t, 0.012, 191, 0.108) * 0.493
        + 0.72 * modes(t, 0.261, 139, 0.086)
        + strike(t, 0.277, 71, 0.042) * 0.65
    )
    write("bulwark_action", y)
    # Tensioning membranes at the instant the charge begins. Leave the
    # lock cue on its own in the last 450 ms before the beam.
    y = np.zeros_like(t)
    for i in range(7):
        at = 0.018 * i + 0.007 * np.sin(i)
        y += modes(t, at, 676 * 1.069**i, 0.098) * 0.45
    v = 2 * pi * (277 * t + 213 * t * t) + 0.457 * np.sin(2 * pi * 9 * t)
    y += gate(t, 0, 0.39, 0.112) * (0.918 * np.sin(v) + 0.4 * np.sin(v * 1.98) + noise(t, 3260, 7770) * 0.18)
    write("lancer_action", y)
    # A double flutter, from the two sides of the resonating sac.
    v = 2 * pi * (116 * t + 75 * t * t) + 0.773 * np.sin(2 * pi * 7 * t)
    y = 0.773 * np.sin(v) + np.sin(v * 2.043) + noise(t, 340, 2020) * 0.42
    y *= gate(t, 0, 0.103, 0.026) + gate(t, 0.19, 0.107, 0.041) * 0.79
    for j in range(7):
        y += 0.21 * drip(t, j * 0.023, 117 + j * 34, 0.022)
    write("howler_action", y)
    y = 0.719 * strike(t, 0.003, 151, 0.036) + gate(t, 0.002, 0.048) * noise(t, 545, 5811) * 0.473
    for j in range(21):
        at = rng.uniform(0.011, 0.194)
        y += 0.283 * drip(t, at, rng.uniform(221, 1007), rng.uniform(0.011, 0.026)) * (1 - at * 4)
    write("sentry_action", y)
    y = 0.72 * strike(t, 0.002, 62, 0.122) + 0.45 * strike(t, 0.048, 89, 0.087)
    y += (
        noise(t, 63, 548) * gate(t, 0, 0.063, 0.013) * 0.51
        + noise(t, 490, 4982) * gate(t, 0.011, 0.041) * 0.186
    )
    for j in range(8):
        y += 0.112 * modes(t, rng.uniform(0, 0.148), rng.uniform(298, 892), 0.036)
    write("shell_fall", y)


if __name__ == "__main__":
    render()
