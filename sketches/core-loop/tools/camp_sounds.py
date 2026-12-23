"""Camp's sounds, worked out from noise and struck bars: `camp_sounds.py`. Needs numpy and scipy.

The fire and the generator are loops whose end runs into their start; the wrench is one short job,
and the stove a door on a dry hinge and the lid of a pot. The cup chatters on a plank, the clock is a
lever, a die and a bell, and the tin is one lunch tin set down on boards.
"""

import wave
from pathlib import Path

import numpy as np
from scipy import signal

OUT = Path(__file__).resolve().parent.parent / "assets/audio/world"
RATE = 44100


def band(noise, low, high):
    """Filtered round the loop, so there is no seam."""
    f = np.fft.rfftfreq(len(noise), 1 / RATE)
    keep = 1 / (1 + (low / np.maximum(f, 1e-3)) ** 4) / (1 + (f / high) ** 4)
    return np.fft.irfft(np.fft.rfft(noise) * keep, len(noise))


def slow(rng, n, hz):
    """A wandering level round 0, mostly within 1, that meets itself at the end."""
    walk = band(rng.standard_normal(n), 0.02, hz)
    return walk / walk.std() * 0.5


def add_round(into, at, sound):
    np.add.at(into, (at + np.arange(len(sound))) % len(into), sound)


def fire(seconds=11.0):
    rng, n = np.random.default_rng(5), int(seconds * RATE)
    breath = band(rng.standard_normal(n), 45, 260)
    out = 0.5 * breath / breath.std() * 0.16 * (1 + 0.55 * slow(rng, n, 1.6))
    hiss = band(rng.standard_normal(n), 1800, 7500)
    out += hiss / hiss.std() * 0.012 * (1 + 0.8 * slow(rng, n, 3.0)).clip(0)
    # Snaps come in small runs; the loud ones are few.
    for _ in range(58):
        start = rng.integers(n)
        for _ in range(rng.integers(1, 6)):
            start += int(rng.exponential(0.05) * RATE)
            long = int(rng.uniform(0.004, 0.022) * RATE)
            t = np.arange(long * 5) / RATE
            snap = rng.standard_normal(long * 5) * np.exp(-t * RATE / long)
            b, a = signal.butter(2, [rng.uniform(500, 1500), rng.uniform(3000, 9000)], "band", fs=RATE)
            snap = signal.lfilter(b, a, snap)
            add_round(out, start, snap * 0.10 * rng.lognormal(0, 0.75) / max(np.abs(snap).max(), 1e-6))
    return out


def generator(seconds=8.0):
    """A small two-stroke that is not quite well: thirteen beats a second, every ninth one late and soft."""
    rng, n = np.random.default_rng(9), int(seconds * RATE)
    out = np.zeros(n)
    beats = int(13 * seconds)
    for k in range(beats):
        at = int((k + 0.018 * rng.standard_normal() + (0.22 if k % 9 == 8 else 0)) / beats * n)
        t = np.arange(int(0.16 * RATE)) / RATE
        push = np.sin(2 * np.pi * (74 * t - 95 * t * t)) * np.exp(-t / 0.028) + 0.35 * np.sin(2 * np.pi * 171 * t) * np.exp(-t / 0.016)
        add_round(out, at, push * (0.55 if k % 9 == 8 else 1.0) * rng.uniform(0.85, 1.1) * 0.34)
    rattle = band(rng.standard_normal(n), 900, 3200)
    phase = np.arange(n) / n * beats % 1
    out += rattle / rattle.std() * 0.022 * np.exp(-phase * 7)
    hum = np.arange(n) / RATE
    return out + 0.045 * np.sin(2 * np.pi * 100 * hum) + 0.02 * np.sin(2 * np.pi * 200 * hum + 0.6)


def wrench():
    """Four turns of a ratchet, a tap, and a last one that says it holds."""
    rng, n = np.random.default_rng(3), int(2.6 * RATE)
    out = np.zeros(n)

    def ring(at, hits, long, loud):
        t = np.arange(int(long * 6 * RATE)) / RATE
        bar = sum(w * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / (long * d)) for f, w, d in hits)
        knock = rng.standard_normal(len(t)) * np.exp(-t / 0.0025) * 0.5
        a = int(at * RATE)
        end = min(n, a + len(t))
        out[a:end] += (bar + knock)[: end - a] * loud

    for turn, at in enumerate([0.02, 0.48, 0.92]):
        for click in range(7):
            ring(at + click * 0.034 + 0.002 * rng.standard_normal(), [(2900, 0.5, 1), (4700, 0.35, 0.7)], 0.006, 0.12)
    bar = [(1180, 0.6, 1), (2760, 0.45, 0.7), (4630, 0.25, 0.45), (6900, 0.12, 0.3)]
    ring(1.52, bar, 0.10, 0.22)
    ring(1.86, bar, 0.13, 0.34)
    return out * np.minimum(1, (n - np.arange(n)) / (0.1 * RATE))


def stove():
    """A hinge that has not seen oil, and in the middle of it a lid put back on a pot."""
    rng, n = np.random.default_rng(11), int(1.9 * RATE)
    out, t = np.zeros(n), np.arange(n) / RATE
    # The hinge sticks and slips: a row of tiny knocks, quick while the door is quick, ringing in the iron.
    at, knocks = 0.03, np.zeros(n)
    while at < 1.35:
        knocks[int(at * RATE)] = rng.uniform(0.5, 1.0) * np.exp(-at / 0.55)
        at += (0.0042 + 0.012 * at) * rng.uniform(0.85, 1.15)
    for f, wide, loud in [(640, 55, 0.7), (1370, 90, 0.5), (2240, 160, 0.22)]:
        b, a = signal.iirpeak(f, f / wide, fs=RATE)
        out += loud * signal.lfilter(b, a, knocks) * 7
    # The lid: touches once, rocks, and lies.
    for start, loud in [(0.20, 1.0), (0.315, 0.42), (0.385, 0.24), (0.43, 0.13)]:
        u = np.maximum(t - start, 0) * (t >= start)
        for f, share, long in [(1890, 0.55, 0.16), (3120, 0.5, 0.20), (4870, 0.32, 0.12), (7350, 0.14, 0.06)]:
            out += (t >= start) * loud * share * 0.5 * np.sin(2 * np.pi * f * (1 + 0.002 * loud) * u) * np.exp(-u / long)
        out += (t >= start) * loud * 0.35 * rng.standard_normal(n) * np.exp(-u / 0.002)
    return out * np.minimum(1, (n - np.arange(n)) / (0.2 * RATE))


def struck(out, at, modes, loud, click=0.3, click_s=0.0018, rng=None):
    """One blow at `at` seconds on something that rings in `modes`: pitch, share, seconds."""
    a = int(at * RATE)
    t = np.arange(len(out) - a) / RATE
    for f, share, long in modes:
        out[a:] += loud * share * np.sin(2 * np.pi * f * t) * np.exp(-t / long)
    out[a:] += loud * click * rng.standard_normal(len(t)) * np.exp(-t / click_s)


def cup():
    """Enamel on wood: a row of touches that comes quicker and softer until it lies."""
    rng, n = np.random.default_rng(21), int(0.75 * RATE)
    out, at, gap, loud = np.zeros(n), 0.004, 0.052, 1.0
    while loud > 0.03:
        bend = rng.uniform(0.985, 1.015)
        modes = [(2310 * bend, 0.40, 0.050), (3870 * bend, 0.34, 0.036), (5620 * bend, 0.18, 0.022), (420, 0.35, 0.012)]
        struck(out, at, modes, loud * rng.uniform(0.8, 1.1), rng=rng)
        at += gap * rng.uniform(0.85, 1.15)
        gap *= 0.90
        loud *= 0.80
    return out * np.minimum(1, (n - np.arange(n)) / (0.1 * RATE))


def clock():
    """The lever runs down its rack, the die goes through the card into iron, the spring lifts it, and the bell hums."""
    rng, n = np.random.default_rng(22), int(1.7 * RATE)
    out = np.zeros(n)
    for k in range(5):
        struck(out, 0.012 + k * 0.021, [(1650, 0.3, 0.006), (3100, 0.3, 0.004)], 0.16 + 0.03 * k, rng=rng)
    struck(out, 0.13, [(96, 1.0, 0.075), (205, 0.6, 0.05), (640, 0.35, 0.03), (1480, 0.22, 0.02)], 1.0, 0.55, 0.004, rng)
    struck(out, 0.133, [(2093, 0.22, 0.42), (4980, 0.10, 0.22), (2101, 0.12, 0.42), (8120, 0.03, 0.10)], 0.34, 0.0, rng=rng)
    for k in range(3):
        struck(out, 0.29 + k * 0.055, [(880, 0.3, 0.014), (1900, 0.25, 0.010)], 0.17 - 0.04 * k, rng=rng)
    struck(out, 0.47, [(310, 0.6, 0.025), (930, 0.3, 0.015)], 0.24, rng=rng)
    return out * np.minimum(1, (n - np.arange(n)) / (0.3 * RATE))


def tin():
    """A full tin on boards: a dull weight, the lid's short ring, and the wire handle falling over."""
    rng, n = np.random.default_rng(23), int(0.8 * RATE)
    out = np.zeros(n)
    struck(out, 0.003, [(128, 1.0, 0.060), (262, 0.55, 0.045), (730, 0.30, 0.040), (1190, 0.25, 0.060), (2470, 0.12, 0.045)], 1.0, 0.45, 0.003, rng)
    struck(out, 0.082, [(740, 0.4, 0.03), (1210, 0.3, 0.04)], 0.22, rng=rng)
    for at, loud in [(0.17, 0.20), (0.225, 0.11), (0.262, 0.06)]:
        struck(out, at, [(3320, 0.4, 0.05), (5140, 0.3, 0.03)], loud, rng=rng)
    return out * np.minimum(1, (n - np.arange(n)) / (0.15 * RATE))


def write(name, sound, peak):
    sound = np.tanh(sound / np.abs(sound).max() * 1.2) / np.tanh(1.2) * peak
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((sound * 32767).astype("<i2").tobytes())
    loud = 20 * np.log10(np.sqrt(np.mean(sound**2)))
    print(f"  {name}.wav {len(sound) / RATE:.1f} s, {loud:.1f} dBFS, seam {abs(sound[0] - sound[-1]):.3f}")


if __name__ == "__main__":
    # Loops lie at -26 dBFS and strokes peak at -6, like every sound of the air; the rows in world_fx_specs.gd set how loud.
    write("camp_fire", fire(), 0.33)
    write("camp_generator", generator(), 0.16)
    write("camp_wrench", wrench(), 0.49)
    write("camp_stove", stove(), 0.49)
    write("camp_cup", cup(), 0.49)
    write("camp_clock", clock(), 0.49)
    write("camp_tin", tin(), 0.49)
