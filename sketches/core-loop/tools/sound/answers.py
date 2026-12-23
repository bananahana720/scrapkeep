"""What a blow gets for an answer, and the ball at full speed. usage: answers.py <folder>

Dull says: it does not give. A bright crack says: it gives way.
glance: armour that shrugs the blow off. Blunt, low, short.
bite: the blow breaks the armour. A crack, and a piece of it flies off and drops.
overdrive_on, overdrive_off: the shell itself runs hot, then lets go. Rubbed metal, no notes."""
import os
import sys
import numpy as np
from scipy import signal
from dsp import RATE, band, decay, finish, lay, modes, noise, save, secs, soft, t_of


# Below this lie the sound of being hurt and the ball's own hard hit.
LOW_HZ = 210


def burst(rng, s, low, high, t60, attack=0.0006):
    return band(noise(s, rng), low, high) * decay(s, t60, attack)


def swept(rng, s, f0, f1, width=0.5):
    """Noise through a resonance that travels from f0 to f1."""
    n, x, out = secs(s), noise(s, rng), np.zeros(secs(s))
    low = mid = 0.0
    g = 2 * np.sin(np.pi * f0 * (f1 / f0) ** (np.arange(n) / n) / RATE)
    for i in range(n):
        low += g[i] * mid
        mid += g[i] * (x[i] - low - width * mid)
        out[i] = mid
    return out / np.max(np.abs(out))


def crowd(rng, s, low, high, count, t60, strike):
    """Thick or crumpled metal: tones too close together to be heard as one, gone together."""
    hz = np.exp(rng.uniform(np.log(low), np.log(high), count))
    return modes(s, [(f, t60 * rng.uniform(0.7, 1.2), rng.uniform(0.5, 1)) for f in hz], rng, strike) / np.sqrt(count)


def glance(rng):
    """Blunt weight against a plate that stays whole."""
    out = np.zeros(secs(0.2))
    lay(out, crowd(rng, 0.16, LOW_HZ, 1000, 40, 0.13, 0.0015), 0, 1.3)
    lay(out, burst(rng, 0.03, 350, 1800, 0.024, 0.0006), 0, 0.9)
    # It grinds against the plate and gets nowhere.
    at, k = 0.010, 0
    while at < 0.135:
        left = 1 - at / 0.19
        lay(out, burst(rng, 0.035, LOW_HZ * 1.2, 800 + 900 * left, 0.03, 0.0006), at, (1.9 if k % 2 == 0 else 1.1) * left * rng.uniform(0.8, 1.2))
        at += rng.uniform(0.012, 0.02)
        k += 1
    return band(soft(out / np.max(np.abs(out)), 2.2), hi=2200)


def bite(rng):
    s = 0.29
    t = t_of(s)
    out = np.zeros(secs(0.42))
    lay(out, burst(rng, 0.012, 1200, 6000, 0.008, 0.0002), 0, 1.0)
    lay(out, crowd(rng, 0.06, 330, 900, 18, 0.04, 0.0006), 0, 0.8)
    # What breaks off spins, so its note flutters while it falls.
    hz = 1150 + 1900 * (1 - t / s) ** 1.35
    turn = np.cumsum(46 - 60 * t) / RATE
    phase = 2 * np.pi * np.cumsum(hz * (1 + 0.012 * np.sin(2 * np.pi * turn))) / RATE
    note = np.sin(phase + 0.9 * np.sin(phase * 1.503)) + 0.45 * np.sin(phase * 1.503 + 1)
    shape = np.minimum(1, t / 0.006) * np.interp(t / s, [0, 0.12, 0.7, 1], [0.75, 1, 0.6, 0]) * (0.72 + 0.28 * np.cos(2 * np.pi * turn))
    lay(out, note * shape, 0.004, 0.62)
    lay(out, swept(rng, s, 3000, 1200, 0.18) * shape, 0.004, 0.5)
    for when, gain in ((0.285, 0.5), (0.335, 0.26), (0.365, 0.14)):
        lay(out, crowd(rng, 0.05, 750, 2600, 16, 0.045, 0.0004), when, gain * 1.1)
        lay(out, burst(rng, 0.012, 900, 3500, 0.008, 0.0003), when, gain * 0.5)
    return soft(out / np.max(np.abs(out)), 1.8)


def rubbed(rng, s, f0, f1, rate0, rate1, shape):
    """Sheet metal rubbed ever faster or slower: the grain carries the speed, the colour the pressure."""
    t = t_of(s)
    rate = rate0 * (rate1 / rate0) ** (t / s)
    turn = np.cumsum(rate) / RATE % 1.0
    grain = 0.35 + 0.65 * np.exp(-turn * 5.0) * np.minimum(1, turn * 30)
    x = swept(rng, s, f0, f1, 0.55) + 0.5 * swept(rng, s, f0 * 2.37, f1 * 2.37, 0.35)
    return signal.sosfilt(signal.butter(2, 5200, fs=RATE, output="sos"), x * grain) * np.interp(t / s, *zip(*shape))


def overdrive_on(rng):
    out = np.zeros(secs(0.6))
    lay(out, rubbed(rng, 0.46, 420, 1750, 24, 95, [(0, 0), (0.08, 0.3), (0.75, 1), (0.86, 0.9), (1, 0)]), 0, 1.0)
    # It takes hold: the shell is pulled tight.
    lay(out, burst(rng, 0.09, 180, 700, 0.08), 0.37, 0.9)
    lay(out, modes(0.16, [(412, 0.12, 1), (655, 0.10, 0.8), (1180, 0.07, 0.5)], rng, 0.0015), 0.37, 0.3)
    return soft(out / np.max(np.abs(out)), 1.5)


def overdrive_off(rng):
    # No blow at its start: it is let go, and runs out.
    s = 0.52
    out = rubbed(rng, s, 1500, 210, 88, 9, [(0, 0), (0.09, 1), (0.3, 0.7), (0.65, 0.3), (1, 0)])
    return soft(out / np.max(np.abs(out)), 1.2)


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for i, (name, make, peak) in enumerate((("glance", glance, 0.9), ("bite", bite, 0.9), ("overdrive_on", overdrive_on, 0.8), ("overdrive_off", overdrive_off, 0.8))):
        save(f"{folder}/{name}.wav", finish(make(np.random.default_rng([47, i])), peak, 6, 0.02))


if __name__ == "__main__":
    main()
