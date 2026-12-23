"""Building blocks for the sounds this folder renders. numpy and scipy only, 44.1 kHz mono."""
import numpy as np
from scipy import signal

RATE = 44100


def secs(s):
    return max(1, int(round(s * RATE)))


def t_of(s):
    return np.arange(secs(s)) / RATE


def noise(s, rng):
    return rng.standard_normal(secs(s))


def band(x, lo=None, hi=None, order=2):
    if lo and hi:
        sos = signal.butter(order, [lo, min(hi, RATE * 0.49)], "bandpass", fs=RATE, output="sos")
    elif lo:
        sos = signal.butter(order, lo, "highpass", fs=RATE, output="sos")
    else:
        sos = signal.butter(order, min(hi, RATE * 0.49), "lowpass", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def decay(s, t60, attack=0.002):
    """An exponential that has lost 60 dB after t60 seconds, with a raised-cosine attack."""
    t = t_of(s)
    env = np.exp(-6.908 * t / t60)
    n = min(len(t), secs(attack))
    env[:n] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(n) / n)
    return env


def glide(s, f0, f1, fall):
    """The phase of a tone that falls from f0 to f1, two thirds of the way in `fall` seconds."""
    f = f1 + (f0 - f1) * np.exp(-t_of(s) / fall)
    return 2 * np.pi * np.cumsum(f) / RATE


def lay(out, x, at, gain=1.0):
    i = int(round(at * RATE))
    if i >= len(out):
        return
    n = min(len(x), len(out) - i)
    out[i:i + n] += gain * x[:n]


def modes(s, rows, rng, strike=0.0008, bend=0.0):
    """Struck stuff: rows of (hz, t60, gain). `strike` is how long the blow presses, which rounds off the top."""
    out = np.zeros(secs(s))
    t = t_of(s)
    for hz, t60, gain in rows:
        if hz >= RATE * 0.45:
            continue
        f = hz * (1 + bend * np.exp(-t / 0.02))
        out += gain * np.exp(-6.908 * t / t60) * np.sin(2 * np.pi * np.cumsum(f) / RATE + rng.uniform(0, 2 * np.pi))
    n = secs(strike)
    out[:n] *= np.linspace(0, 1, n)
    return out


def bounces(first, ratio, count, rng, loose=0.12):
    """When a small thing lands after a hop: each gap `ratio` of the one before, none exactly."""
    at, gap, rows = 0.0, first, []
    for i in range(count):
        rows.append((at, ratio ** i))
        at += gap * rng.uniform(1 - loose, 1 + loose)
        gap *= ratio
    return rows


def soft(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def finish(x, peak=0.9, fade_in=16, fade_out=0.03, cut_db=-66.0):
    """No step at the start, no cut tail, no silence before or after, no DC."""
    x = x - np.mean(x)
    x = band(x, lo=24.0, order=1)
    top = np.max(np.abs(x))
    loud = np.flatnonzero(np.abs(x) > top * 10 ** (cut_db / 20))
    x = x[max(0, loud[0] - 4):min(len(x), loud[-1] + secs(fade_out))].copy()
    x[:fade_in] *= np.linspace(0, 1, fade_in)
    n = min(len(x), secs(fade_out))
    x[-n:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(n) / (n - 1))
    return x * peak / np.max(np.abs(x))


def save(path, x):
    import soundfile
    if path.endswith(".ogg"):
        # libsndfile's Vorbis writer overflows its stack on one long write.
        with soundfile.SoundFile(path, "w", RATE, 1, format="OGG", subtype="VORBIS") as f:
            for i in range(0, len(x), 4096):
                f.write(x[i:i + 4096].astype(np.float32))
    else:
        soundfile.write(path, x, RATE, subtype="PCM_16")
