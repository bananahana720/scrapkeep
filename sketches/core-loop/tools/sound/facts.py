"""Things that happen in the world and used to borrow the sound of something else. usage: facts.py <folder>

pool_low_swell: water pushes up. One soft swell.
pigs_loose: iron rolls off, more of it by the moment. It only runs into machines.
hoist_miss: the blow did not count. A dull tap on iron that nothing answers.
hoist_struck: the blow counted. The skip rings low and its chain runs up.
hoist_through: the load breaks through the deck. Planks go one after another, then it lands.
isle_down: a mountain's tip comes down. One landing, then stones roll out.
offshift_sit: a machine stops working. Its motor runs down and it sits."""
import os
import sys
import numpy as np
from dsp import band, decay, finish, glide, lay, modes, noise, save, secs, soft, t_of


def burst(rng, s, low, high, t60, attack=0.0006):
    x = band(noise(s, rng), low, high) * decay(s, t60, attack)
    return x / np.max(np.abs(x))


def hump(s, top):
    """Rises to `top` (a share of the whole) and falls again."""
    x = np.arange(secs(s)) / secs(s)
    return np.where(x < top, np.sin(0.5 * np.pi * x / top) ** 2, np.cos(0.5 * np.pi * (x - top) / (1 - top)) ** 2)


def pool_low_swell(rng):
    s = 0.8
    wash = band(noise(s, rng), 220, 800)
    tone = np.sin(glide(s, 110, 210, 0.2)) + 0.4 * np.sin(glide(s, 221, 423, 0.2))
    return soft((0.7 * tone + wash / np.max(np.abs(wash))) * hump(s, 0.28), 1.3)


def pigs_loose(rng):
    s = 1.0
    out = np.zeros(secs(s))
    lay(out, modes(0.3, [(173, 0.25, 1), (268, 0.2, 0.7), (455, 0.14, 0.5)], rng, 0.001), 0, 0.8)
    # Each pig is not quite round: it knocks once a turn, and they do not turn together.
    for k in range(5):
        at, turn, height = 0.05 + 0.05 * k, rng.uniform(0.10, 0.135), rng.uniform(0.85, 1.2)
        while at < s - 0.12:
            lay(out, modes(0.09, [(196 * height, 0.07, 1), (331 * height, 0.06, 0.8), (587 * height, 0.045, 0.5), (930 * height, 0.03, 0.2)], rng, 0.001), at, 0.16 + 0.42 * at)
            at += turn
            turn *= 0.955
    roll = band(noise(s, rng), 160, 520)
    out += 0.3 * roll / np.max(np.abs(roll)) * (0.25 + 0.75 * t_of(s) / s)
    n = secs(0.09)
    out[-n:] *= np.linspace(1, 0, n)
    return soft(out / np.max(np.abs(out)), 1.5)


def hoist_miss(rng):
    out = np.zeros(secs(0.2))
    lay(out, modes(0.16, [(187, 0.09, 1.0), (301, 0.07, 0.8), (522, 0.045, 0.4)], rng, 0.0022), 0, 1.0)
    lay(out, burst(rng, 0.03, 200, 1100, 0.025), 0, 0.35)
    return out


def hoist_struck(rng):
    out = np.zeros(secs(0.8))
    lay(out, np.sin(glide(0.2, 120, 74, 0.03) + 0.5) * decay(0.2, 0.2, 0.001), 0, 0.9)
    lay(out, modes(0.6, [(221, 0.5, 1.0), (347, 0.4, 0.8), (596, 0.3, 0.6), (913, 0.2, 0.35), (1390, 0.12, 0.2)], rng, 0.0008, 0.03), 0, 0.8)
    lay(out, burst(rng, 0.03, 500, 2600, 0.02), 0, 0.5)
    at, gap = 0.11, 0.062
    for k in range(9):
        lay(out, modes(0.05, [(560 + 42 * k, 0.035, 1), (935 + 70 * k, 0.025, 0.5)], rng, 0.0008), at, 0.34 * 0.93 ** k)
        at += gap
        gap *= 0.95
    return soft(out / np.max(np.abs(out)), 1.5)


def hoist_through(rng):
    out = np.zeros(secs(1.1))
    for at, size, gain in ((0.0, 1.0, 1.0), (0.07, 0.86, 0.75), (0.125, 1.15, 0.8), (0.2, 0.8, 0.5)):
        lay(out, burst(rng, 0.035, 700, 2600, 0.03), at, 0.55 * gain)
        lay(out, modes(0.14, [(238 / size, 0.10, 1), (417 / size, 0.07, 0.8), (760 / size, 0.045, 0.5)], rng, 0.0008), at, 0.6 * gain)
    lay(out, np.sin(glide(0.7, 96, 48, 0.05) + 0.5) * decay(0.7, 0.55, 0.002), 0.27, 1.1)
    lay(out, burst(rng, 0.4, 100, 480, 0.35, 0.002), 0.27, 0.7)
    return soft(out / np.max(np.abs(out)), 1.7)


def isle_down(rng):
    out = np.zeros(secs(1.6))
    lay(out, np.sin(glide(1.2, 74, 33, 0.09) + 0.5) * decay(1.2, 1.1, 0.003), 0, 1.0)
    lay(out, burst(rng, 1.0, 80, 420, 0.8, 0.003), 0, 0.9)
    lay(out, burst(rng, 0.1, 300, 1500, 0.08), 0, 0.4)
    at, gap = 0.3, 0.05
    for k in range(13):
        size = rng.uniform(0.7, 1.5)
        lay(out, modes(0.08, [(310 / size, 0.05, 1), (571 / size, 0.035, 0.6), (1130 / size, 0.02, 0.3)], rng, 0.0008), at, 0.26 * 0.87 ** k * rng.uniform(0.6, 1.2))
        at += gap * rng.uniform(0.6, 1.4)
        gap *= 1.09
    return soft(out / np.max(np.abs(out)), 1.8)


def offshift_sit(rng):
    s = 0.62
    t = t_of(s) / s
    f = 330 * (1 - t) ** 1.3 + 95
    hum = np.sin(2 * np.pi * np.cumsum(f) / 44100) + 0.4 * np.sin(4 * np.pi * np.cumsum(f) / 44100)
    out = np.zeros(secs(0.85))
    lay(out, hum * (1 - t) ** 0.8 * np.minimum(1, t / 0.03), 0, 0.7)
    air = band(noise(0.4, rng), 500, 1800) * hump(0.4, 0.2)
    lay(out, air / np.max(np.abs(air)), 0.05, 0.16)
    lay(out, modes(0.16, [(148, 0.12, 1), (233, 0.09, 0.6), (391, 0.05, 0.3)], rng, 0.002), 0.57, 0.55)
    return out


SOUNDS = [pool_low_swell, pigs_loose, hoist_miss, hoist_struck, hoist_through, isle_down, offshift_sit]


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for seed, make in enumerate(SOUNDS):
        save(f"{folder}/{make.__name__}.wav", finish(make(np.random.default_rng([61, seed + 2])), 0.9, 6, 0.03))


if __name__ == "__main__":
    main()
