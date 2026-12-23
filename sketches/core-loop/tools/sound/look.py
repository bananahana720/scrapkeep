#!/usr/bin/env python3
"""Pictures and numbers for people who have to judge a sound without hearing it.

    python3 look.py <out.png> <a.wav> [<b.wav> ...]     spectrograms, one under the other
    python3 look.py --lead <music.ogg> <music db> <sound.wav> <sound db> [<from s> <to s>]

--lead sets a sound against the music at the levels both have in the game and prints, for each
third of an octave, how far the sound's loudest 150 ms stand above the music's median and its
loudest tenth. Best band at or above 0 dB means it can be heard.
"""
import sys
import numpy as np
from scipy import signal
import soundfile

THIRDS = [50 * 2 ** (i / 3) for i in range(26)]


def read(path):
    x, rate = soundfile.read(path, always_2d=True)
    x = x.mean(axis=1)
    if rate != 44100:
        x = signal.resample_poly(x, 44100, rate)
    return x


def facts(x):
    top = np.max(np.abs(x))
    env = np.maximum.accumulate(np.abs(x))
    first = np.argmax(env > 0.1 * top)
    rise = np.argmax(env > 0.9 * top)
    spec = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    f = np.fft.rfftfreq(len(x), 1 / 44100)
    share = lambda lo, hi: 100 * spec[(f >= lo) & (f < hi)].sum() / spec.sum()
    return "%.2f s, silent start %.1f ms, attack %.1f ms, peak %.2f, rms %.1f dB, <120 %d%%, 120-300 %d%%, 300-3k %d%%, >3k %d%%" % (
        len(x) / 44100, 1000 * np.argmax(np.abs(x) > 0.001) / 44100, 1000 * (rise - first) / 44100, top,
        10 * np.log10(np.mean(x ** 2) + 1e-12), share(0, 120), share(120, 300), share(300, 3000), share(3000, 22050))


def bands(x, win=6615):
    hop = win // 3
    f = np.fft.rfftfreq(win, 1 / 44100)
    w = np.hanning(win)
    rows = np.array([np.abs(np.fft.rfft(x[i:i + win] * w)) ** 2 for i in range(0, max(1, len(x) - win), hop)])
    return np.array([rows[:, (f >= c / 1.1225) & (f < c * 1.1225)].sum(axis=1) for c in THIRDS]).T + 1e-9


def lead(music, music_db, sound, sound_db, span=None):
    m = read(music)
    if span:
        m = m[int(span[0] * 44100):int(span[1] * 44100)]
    s = np.concatenate([read(sound), np.zeros(6615)])
    mb, sb = bands(m * 10 ** (music_db / 20)), bands(s * 10 ** (sound_db / 20))
    best = 10 * np.log10(sb.max(axis=0))
    mid = 10 * np.log10(np.median(mb, axis=0))
    high = 10 * np.log10(np.percentile(mb, 90, axis=0))
    for i, c in enumerate(THIRDS):
        print("%6d Hz  over median %6.1f  over loudest tenth %6.1f" % (c, best[i] - mid[i], best[i] - high[i]))
    k = int(np.argmax(best - high))
    print("BEST %d Hz: %.1f over median, %.1f over loudest tenth" % (THIRDS[k], best[k] - mid[k], best[k] - high[k]))


def picture(out, paths, top_hz=9000, titles=None):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, axes = plt.subplots(len(paths), 1, figsize=(11, 2.1 * len(paths)), squeeze=False)
    for i, path in enumerate(paths):
        x = read(path)
        ax = axes[i][0]
        f, t, p = signal.spectrogram(x, 44100, nperseg=1024, noverlap=896, nfft=2048)
        ax.pcolormesh(t, f, 10 * np.log10(p + 1e-12), vmin=-95, vmax=-30, cmap="magma", shading="auto")
        ax.set_yscale("symlog", linthresh=500)
        ax.set_ylim(30, top_hz)
        ax.set_yticks([60, 120, 300, 1000, 3000, 8000])
        ax.set_yticklabels(["60", "120", "300", "1k", "3k", "8k"], fontsize=7)
        ax.set_title((titles[i] if titles else path.split("/")[-1]) + "   " + facts(x), fontsize=7, loc="left")
    fig.tight_layout()
    fig.savefig(out, dpi=95)


if __name__ == "__main__":
    if sys.argv[1] == "--lead":
        span = [float(v) for v in sys.argv[6:8]] if len(sys.argv) > 7 else None
        lead(sys.argv[2], float(sys.argv[3]), sys.argv[4], float(sys.argv[5]), span)
    else:
        for p in sys.argv[2:]:
            print(p.split("/")[-1], facts(read(p)))
        picture(sys.argv[1], sys.argv[2:])
