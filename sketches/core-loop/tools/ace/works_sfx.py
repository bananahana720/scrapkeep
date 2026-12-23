"""The old works' own sounds: a steel channel under a fast ball, and what breaks in the powerhouse.

    python -I works_sfx.py <out dir>

  works_channel_hum.wav   4.0 s seamless loop: bent plate humming in D, laps ticking by. The player pitches it by speed
  works_channel_rush.wav  4.0 s seamless loop: water thrown up by a ball in a steel trough
  works_door_burst.wav    2.4 s: a braced steel door torn out, plates ringing, then falling
  works_grate_burst.wav   2.0 s: a grate knocked down into a hall, lighter bars, a long dark tail
  works_glass_burst.wav   1.6 s: a skylight, panes and thin bars

Metal is a struck plate: many partials that are no multiples of each other, the high ones dying first. 44.1 kHz, mono,
16-bit, peaks at -1 dBFS like the other world sounds.
"""

import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
D1, D2 = 36.71, 73.42
rng = np.random.default_rng(61)


def t_of(seconds):
    return np.arange(int(round(seconds * SR))) / SR


def band(n, lo, hi, tilt=0.0):
    """Noise between two frequencies that loops without a seam. `tilt` falls per octave, in powers of the frequency."""
    f = np.fft.rfftfreq(n, 1 / SR)
    spec = np.fft.rfft(rng.standard_normal(n))
    keep = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 6) / (1 + (f / hi) ** 6)
    x = np.fft.irfft(spec * keep * np.maximum(f, 20.0) ** -tilt, n)
    return x / np.sqrt(np.mean(x**2))


def plate(seconds, base, count, ring, bright=1.0):
    """A struck plate. `ring` is how long its lowest partials last."""
    t = t_of(seconds)
    out = np.zeros_like(t)
    for k in range(count):
        f = base * (1 + 0.93 * k) ** 1.17 * rng.uniform(0.96, 1.05)
        if f > 9000:
            break
        life = ring * (base / f) ** 0.55
        size = rng.uniform(0.4, 1.0) * (base / f) ** (0.5 / bright)
        split = rng.uniform(0.3, 2.2)
        out += size * np.exp(-t / life) * (np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) + 0.6 * np.sin(2 * np.pi * (f + split) * t))
    out *= np.minimum(1, t / 0.0015)
    return out / np.abs(out).max()


def lay(out, x, at, gain):
    a = int(at * SR)
    n = min(len(x), len(out) - a)
    if n > 0:
        out[a : a + n] += x[:n] * gain


def room(x, seconds, gain, hi=2600):
    """The hall answers: noise that dies away, laid under the sound."""
    n = len(x)
    tail = band(int(seconds * SR), 90, hi, 0.5) * np.exp(-t_of(seconds) / (seconds * 0.24))
    size = 1 << int(np.ceil(np.log2(n + len(tail))))
    wet = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(tail, size), size)[:n]
    return x + wet / (np.abs(wet).max() + 1e-9) * gain * np.abs(x).max()


def channel_hum():
    seconds = 4.0
    t = t_of(seconds)
    out = np.zeros_like(t)
    # Whole turns in the loop, so it closes without a click.
    for f, size in ((D1, 0.55), (D2, 1.0), (D2 * 1.5, 0.34), (D2 * 2, 0.46), (D2 * 3.02, 0.20), (D2 * 4.76, 0.13), (D2 * 7.1, 0.07)):
        turns = round(f * seconds)
        beat = 1 + 0.35 * np.sin(2 * np.pi * rng.integers(1, 6) * t / seconds + rng.uniform(0, 6))
        out += size * beat * np.sin(2 * np.pi * turns * t / seconds + rng.uniform(0, 6))
    out *= 1 + 0.18 * band(len(t), 5, 30)
    out += 0.42 * band(len(t), 110, 900, 0.9)
    lap = plate(0.3, 210, 14, 0.09)
    laps = 26
    for k in range(laps):
        place = int((k + rng.uniform(-0.04, 0.04)) / laps * len(t)) % len(t)
        out[np.arange(place, place + len(lap)) % len(t)] += lap * rng.uniform(0.25, 0.5) * (1.4 if k % 2 == 0 else 0.8)
    return out


def channel_rush():
    n = int(4.0 * SR)
    slow = 1 + 0.25 * band(n, 0.5, 3)
    return band(n, 250, 5200, 0.45) * slow + 0.55 * band(n, 60, 300, 0.4)


def slam(seconds, low, life):
    t = t_of(seconds)
    fall = np.cumsum(low * (1 + 1.6 * np.exp(-t / 0.03))) / SR
    return np.sin(2 * np.pi * fall) * np.exp(-t / life) + 0.8 * band(len(t), 80, 6500, 0.4) / 3 * np.exp(-t / 0.035)


def door_burst():
    out = np.zeros(int(2.4 * SR))
    lay(out, slam(0.8, 48, 0.17), 0.0, 1.0)
    lay(out, plate(2.2, 92, 60, 0.75), 0.004, 0.75)
    lay(out, plate(1.6, 171, 46, 0.42, 1.4), 0.02, 0.5)
    tear = band(int(0.45 * SR), 700, 5200, 0.2) / 3
    tear *= (0.35 + 0.65 * (band(len(tear), 25, 90) > 0.2)) * np.exp(-t_of(0.45) / 0.16)
    lay(out, tear, 0.01, 0.55)
    for k in range(17):
        lay(out, plate(0.9, rng.uniform(190, 620), 26, rng.uniform(0.10, 0.34), 1.3), 0.22 + 1.5 * rng.random() ** 1.3, rng.uniform(0.08, 0.27))
    return room(out, 1.8, 0.30)


def grate_burst():
    out = np.zeros(int(2.0 * SR))
    lay(out, slam(0.6, 62, 0.11), 0.0, 0.8)
    lay(out, plate(1.8, 240, 60, 0.5, 1.6), 0.0, 0.7)
    for k in range(12):
        lay(out, plate(0.7, rng.uniform(420, 1300), 22, rng.uniform(0.12, 0.3), 1.6), 0.03 + 0.5 * rng.random(), rng.uniform(0.12, 0.3))
    lay(out, slam(0.5, 55, 0.12), 0.92, 0.45)
    lay(out, plate(1.0, 180, 40, 0.4, 1.3), 0.92, 0.5)
    return room(out, 1.9, 0.45, 1700)


def glass_burst():
    n = int(1.6 * SR)
    out = np.zeros(n)
    lay(out, slam(0.3, 90, 0.05), 0.0, 0.45)
    lay(out, band(int(0.5 * SR), 2500, 13000) / 3 * np.exp(-t_of(0.5) / 0.07), 0.0, 0.9)
    lay(out, plate(0.8, 330, 30, 0.2, 1.5), 0.0, 0.35)
    for k in range(70):
        at = 1.25 * rng.random() ** 1.7
        f = rng.uniform(2300, 9500)
        t = t_of(0.12)
        lay(out, np.sin(2 * np.pi * f * t) * np.exp(-t / rng.uniform(0.008, 0.035)), at, rng.uniform(0.05, 0.28) * (1 - at / 1.6))
    return room(out, 0.9, 0.12, 6000)


def write(path, x, loop):
    if not loop:
        ends = np.ones(len(x))
        ends[: int(0.001 * SR)] = np.linspace(0, 1, int(0.001 * SR))
        ends[-int(0.12 * SR) :] = np.linspace(1, 0, int(0.12 * SR)) ** 2
        x = np.tanh(x * ends * 1.3 / np.abs(x).max())
    x = x / np.abs(x).max() * 10 ** (-1 / 20)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def main(argv):
    out = Path(argv[0])
    out.mkdir(parents=True, exist_ok=True)
    for name, make, loop in (("channel_hum", channel_hum, True), ("channel_rush", channel_rush, True), ("door_burst", door_burst, False),
                             ("grate_burst", grate_burst, False), ("glass_burst", glass_burst, False)):
        x = make()
        write(out / f"works_{name}.wav", x, loop)
        print(f"works_{name}.wav {len(x) / SR:.2f} s, rms {20 * np.log10(np.sqrt(np.mean(x**2)) / np.abs(x).max()):.1f} dB under its peak")


if __name__ == "__main__":
    main(sys.argv[1:])
