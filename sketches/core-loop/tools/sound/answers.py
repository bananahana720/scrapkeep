"""What a blow gets for an answer, and the ball at full speed. usage: answers.py <folder>

Dull says: it does not give. A bright crack says: it gives way.
glance: armour that shrugs the blow off. Blunt, low, short.
refusal: iron bars that stay shut, knocked twice, the second time lower. Not blunt like the glance: a cage is hollow.
bite: the blow breaks the armour. A short crack, and chips drop off.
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


def refusal(rng):
    out = np.zeros(secs(0.42))
    for when, pitch, gain in ((0.0, 1.0, 1.0), (0.13, 0.8, 0.85)):
        bars = [(f * pitch, d, g) for f, d, g in ((370, 0.2, 1), (590, 0.17, 0.9), (985, 0.13, 0.7), (1430, 0.1, 0.5), (2210, 0.06, 0.3))]
        lay(out, modes(0.24, bars, rng, 0.0008), when, 0.8 * gain)
        lay(out, crowd(rng, 0.09, 420 * pitch, 1900 * pitch, 26, 0.07, 0.0006), when, 0.9 * gain)
        lay(out, burst(rng, 0.02, 900, 3200, 0.014, 0.0004), when, 0.6 * gain)
    return band(soft(out / np.max(np.abs(out)), 1.8), LOW_HZ, 4200)


def bite(rng):
    """No glide: a falling note up there is heard as a warning."""
    out = np.zeros(secs(0.2))
    lay(out, burst(rng, 0.02, 1200, 6500, 0.016, 0.0002), 0, 1.0)
    lay(out, crowd(rng, 0.07, 330, 900, 18, 0.05, 0.0006), 0, 0.8)
    lay(out, crowd(rng, 0.07, 2600, 5200, 22, 0.05, 0.0003), 0.001, 0.9)
    # What breaks off drops as chips, each smaller than the last.
    for when, gain in ((0.052, 0.5), (0.088, 0.3), (0.112, 0.18), (0.13, 0.1)):
        lay(out, crowd(rng, 0.04, 900, 3200, 14, 0.03, 0.0004), when, gain)
        lay(out, burst(rng, 0.01, 1500, 5000, 0.007, 0.0003), when, gain * 0.6)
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
    for i, (name, make, peak) in enumerate((("glance", glance, 0.9), ("bite", bite, 0.9), ("overdrive_on", overdrive_on, 0.8), ("overdrive_off", overdrive_off, 0.8), ("refusal", refusal, 0.9))):
        save(f"{folder}/{name}.wav", finish(make(np.random.default_rng([47, i])), peak, 6, 0.02))


if __name__ == "__main__":
    main()
