#!/usr/bin/env python3
"""Syllable sheets for everybody who babbles.

    python3 voices.py <core-loop>/assets/audio/voices [speaker ...]

One sheet per speaker (<speaker>.ogg) and one index for all (voices.json). A sheet holds every
syllable the speaker can say: five vowels behind four kinds of onset, on each of the speaker's
notes, three ways to end a sentence, and the sounds made without words. The game lays them
after each other to the shape of the caption (src/presentation/voice_bank.gd).

Speech is made here from a throat and a mouth: a glottal pulse with its own unsteadiness, breath,
and four resonances that move from the consonant to the vowel. What a speaker is made of comes on
top, because material tells two voices apart sooner than pitch does. No recording and no speech
model goes in.
"""
import json
import os
import sys
import numpy as np
from scipy import signal
from dsp import RATE, band, decay, finish, glide, lay, modes, noise, save, secs, soft, t_of

BLOCK = 64
VOWELS = {
    "a": (790, 1230, 2600, 3500), "e": (510, 1850, 2550, 3600), "i": (310, 2250, 3000, 3700),
    "o": (480, 890, 2450, 3400), "u": (340, 780, 2300, 3300),
}
WIDTHS = (80, 100, 150, 220)
ONSETS = ("stop", "breath", "hum", "open")
PLACES = [(400, 900, 2300, 3300, 900, 2600), (400, 1750, 2700, 3500, 3600, 7500), (350, 2000, 2300, 3300, 1500, 3400)]


def slow(n, hz, rng):
    """Unsteadiness: noise that wanders at about hz, one unit loud."""
    points = max(4, int(n / RATE * hz) + 4)
    x = np.interp(np.linspace(0, points - 1, n), np.arange(points), rng.standard_normal(points))
    return x


def throat(midi, rng, v):
    """The glottal pulse train of a pitch curve given in semitones, one value a sample."""
    n = len(midi)
    f = 440.0 * 2 ** ((midi + v["jitter"] * slow(n, 55, rng) + 0.12 * slow(n, 6, rng) - 69) / 12)
    f2 = np.repeat(f, 2)
    phase = np.cumsum(f2) / (2 * RATE)
    cycle = np.floor(phase).astype(int)
    u = phase - cycle
    opening, closing = 0.62 * v["open"], 0.30 * v["open"]
    flow = np.where(u < opening, 0.5 - 0.5 * np.cos(np.pi * u / opening),
                    np.where(u < opening + closing, np.cos(0.5 * np.pi * (u - opening) / closing), 0.0))
    size = 1 + v["shimmer"] * rng.standard_normal(cycle[-1] + 2)
    size[1::2] *= 1 - v["hoarse"]
    flow = flow * size[cycle]
    pulse = np.diff(flow, prepend=0.0)
    pulse = signal.decimate(pulse, 2, ftype="fir")[:n]
    # Breath rides on the open part of each cycle.
    air = band(rng.standard_normal(n), 900, 9000) * (0.35 + 0.65 * flow[::2][:n])
    return pulse / (np.max(np.abs(pulse)) + 1e-9), air / (np.max(np.abs(air)) + 1e-9)


def mouth(x, tracks, widths):
    """Four resonances in a row, their places given a block at a time."""
    for k in range(tracks.shape[1]):
        state = np.zeros(2)
        out = np.empty_like(x)
        for b in range(tracks.shape[0]):
            i = b * BLOCK
            hz, bw = min(tracks[b, k], RATE * 0.45), widths[k]
            r = np.exp(-np.pi * bw / RATE)
            a1, a2 = -2 * r * np.cos(2 * np.pi * hz / RATE), r * r
            out[i:i + BLOCK], state = signal.lfilter([1 + a1 + a2], [1, a1, a2], x[i:i + BLOCK], zi=state)
        x = out
    return x


def syllable(v, rng, vowel, onset, midi, length, end=""):
    lead = {"stop": 0.018, "breath": 0.055, "hum": 0.05, "open": 0.008}[onset] * v.get("lead", 1.0)
    n = secs(lead + length)
    t = np.arange(n) / RATE
    x = np.clip((t - lead) / length, 0, 1)
    bend = v["bend"] * (x - 1) if v["bend"] > 0 else v["bend"] * x
    if end == "up":
        bend = bend + 5.0 * np.clip((x - 0.25) / 0.6, 0, 1) ** 1.4
    elif end == "down":
        bend = bend - 5.0 * np.clip((x - 0.2) / 0.8, 0, 1) ** 1.2
    # The voice finds its note from a little below, like anybody's.
    bend = bend - 1.6 * np.exp(-np.clip(t - lead, 0, None) / 0.018)
    pulse, air = throat(midi + bend, rng, v)

    place = PLACES[rng.integers(3)]
    target = np.array(VOWELS[vowel], float)
    target[1] += rng.uniform(-60, 60)
    start = np.array(place[:4], float)
    if onset == "hum":
        start = np.array([250, 1050, 2200, 3200], float)
    elif onset == "open":
        start = target * 0.94
    blocks = int(np.ceil(n / BLOCK))
    at = np.arange(blocks) * BLOCK / RATE
    move = np.clip((at - lead * 0.8) / v.get("move", 0.045), 0, 1)[:, None]
    move = move * move * (3 - 2 * move)
    drift = np.clip((at - lead) / length, 0, 1)[:, None] * np.array([[-0.10, -0.03, 0, 0]])
    tracks = (start + (target - start) * move) * (1 + drift) * v["size"]

    voiced = np.clip((t - lead * (0.0 if onset == "hum" else 1.0)) / 0.012, 0, 1)
    if onset == "hum":
        voiced *= 0.42 + 0.58 * np.clip((t - lead * 0.8) / 0.03, 0, 1)
    source = pulse * voiced * (1 - v["breath"]) + air * v["breath"] * 0.5 * np.clip(voiced + 0.3, 0, 1)
    if v.get("tilt"):
        source = band(source, hi=v["tilt"], order=1)
    out = mouth(source, tracks, [w * v["width"] * v["size"] for w in WIDTHS])
    out /= np.max(np.abs(out)) + 1e-9
    if v.get("hiss"):
        # Air past the teeth does not go through the mouth's resonances. It rides on every pulse of the throat.
        air_past = band(air, 3200, 8800)
        out += air_past / (np.max(np.abs(air_past)) + 1e-9) * v["hiss"] * voiced * (0.55 + 0.45 * np.clip(pulse / (np.max(np.abs(pulse)) + 1e-9), 0, 1))

    fall = 0.30 if not end else 0.45
    env = np.minimum(1, (1 - x) / fall) ** 1.3
    if end == "cut":
        env = np.where(x < 0.72, 1.0, np.clip(1 - (x - 0.72) / 0.03, 0, 1))
    out *= env

    if onset == "stop":
        burst = band(noise(0.022, rng), place[4] * v["size"], place[5] * v["size"]) * decay(0.022, 0.016, 0.0006)
        lay(out, burst / np.max(np.abs(burst)), 0.001, 0.42 * v["teeth"])
    elif onset == "breath":
        sharp = rng.random() < v.get("sharp", 0.5)
        lo, hi = (4300, 9500) if sharp else (1300, 5200)
        hiss = band(noise(lead + 0.04, rng), lo * min(v["size"], 1.25), hi * min(v["size"], 1.25))
        shape = np.sin(np.pi * np.clip(np.arange(len(hiss)) / len(hiss), 0, 1)) ** 0.7
        lay(out, hiss / np.max(np.abs(hiss)) * shape, 0, 0.5 * v["teeth"])
    return out


# --- What they are made of -------------------------------------------------------------------

def radio(x, rng, static=0.012):
    """A small speaker in a tin case: narrow, driven, with a floor of static while the key is held."""
    x = band(x, 330, 3300, order=3)
    x = soft(x / (np.max(np.abs(x)) + 1e-9), 2.2)
    x = x + static * band(rng.standard_normal(len(x)), 500, 3500)
    return band(x, 280, 4200)


def key_click(rng, down):
    out = np.zeros(secs(0.07))
    lay(out, modes(0.05, [(1150, 0.018, 1), (2350, 0.014, 0.9), (3900, 0.009, 0.5)], rng, 0.0003), 0, 1.0)
    hush = band(noise(0.06, rng), 900, 4000) * decay(0.06, 0.05 if down else 0.03, 0.001)
    lay(out, hush / np.max(np.abs(hush)), 0.003, 0.5)
    return out


def water(x, rng, deep):
    """A mouthful of water: the voice is let out in bubbles, and each bubble rings as it goes."""
    n = len(x)
    rate = 19 + 6 * slow(n, 7, rng)
    wave = np.sin(2 * np.pi * np.cumsum(rate) / RATE + rng.uniform(0, 6.28))
    gate = 0.30 + 0.70 * np.clip(wave * 1.6 + 0.3, 0, 1)
    out = band(x, hi=2300, order=2) * gate
    level = signal.lfilter([0.004], [1, -0.996], np.abs(x))
    for i in np.flatnonzero((wave[1:] > 0) & (wave[:-1] <= 0)):
        f = rng.uniform(420, 900) / deep
        ring = np.sin(glide(0.045, f, f * rng.uniform(1.5, 2.1), 0.02)) * decay(0.045, 0.05, 0.002)
        lay(out, ring, i / RATE, 1.5 * level[min(i + 400, n - 1)] / (np.max(level) + 1e-9) * rng.uniform(0.25, 0.7))
    return out


def through(x, rows):
    """The voice drives a body: rows of (hz, width, gain), side by side."""
    out = np.zeros(len(x))
    for hz, width, gain in rows:
        rr = np.exp(-np.pi * width / RATE)
        out += gain * signal.lfilter([1 - rr], [1, -2 * rr * np.cos(2 * np.pi * hz / RATE), rr * rr], x)
    return out / (np.max(np.abs(out)) + 1e-9)


def wood(x, rng, size):
    """Spoken into a hollow log, and every syllable knocks against it."""
    body = [(390 * size, 18, 1.0), (980 * size, 26, 1.0), (1720 * size, 40, 0.8), (2650 * size, 70, 0.6)]
    out = 0.12 * x / np.max(np.abs(x)) + 0.8 * through(x, body)
    knock = modes(0.09, [(hz * rng.uniform(0.97, 1.03), 0.06 * 390 * size / hz + 0.02, g) for hz, _, g in body], rng, 0.0006)
    lay(out, knock / np.max(np.abs(knock)), 0.0, 1.5)
    lay(out, band(noise(0.012, rng), 1800, 6000) * decay(0.012, 0.012, 0.0003), 0.0, 0.25)
    return out


def brass(x, rng, belly):
    """A horn with a bellows behind it: the harder it is blown the brighter it gets, and the air wheezes."""
    level = signal.lfilter([0.003], [1, -0.997], np.abs(x))
    level /= np.max(level) + 1e-9
    blown = soft(x / np.max(np.abs(x)) * (0.6 + 5.0 * level), 1.0)
    out = through(blown, [(240 * belly, 120, 0.9), (620 * belly, 160, 1.0), (1150 * belly, 260, 0.8), (2100 * belly, 500, 0.45)])
    wheeze = band(rng.standard_normal(len(x)), 350, 1400) * (1 - 0.7 * level) * level ** 0.4
    return out + 0.10 * wheeze / (np.max(np.abs(wheeze)) + 1e-9)


def rolled(x, rate=25.0):
    """A rolled r all the way through the first half."""
    t = np.arange(len(x)) / len(x)
    flap = 0.5 + 0.5 * np.cos(2 * np.pi * rate * np.arange(len(x)) / RATE)
    return x * (1 - (1 - t) ** 0.5 * 0.85 * flap)


def tannoy(x, rng):
    """A horn loudspeaker in a steel shed. Somebody switches it on too late and off too early."""
    x = soft(band(x, 520, 2600, order=3) / (np.max(np.abs(x)) + 1e-9) * 3.0, 1.6)
    out = np.concatenate([x, np.zeros(secs(0.05))])
    for at, g in [(0.023, 0.34), (0.041, 0.25), (0.067, 0.15)]:
        lay(out, band(x, 700, 2200), at, g)
    out += 0.10 * soft(modes(len(out) / RATE, [(1270, 0.25, 1), (2130, 0.2, 0.7), (3450, 0.12, 0.5)], rng), 1.0)[:len(out)]
    n = secs(0.0015)
    out[:n] *= np.linspace(0, 1, n)
    out[-n:] *= np.linspace(1, 0, n)
    return out


def ratcheted(x, rng):
    """The syllable comes out tooth by tooth."""
    out, at, n = np.zeros(len(x)), 0.0, len(x) / RATE
    while at < n:
        lay(out, modes(0.02, [(1450, 0.012, 1), (2600, 0.010, 0.8), (4300, 0.007, 0.6)], rng, 0.0002) * 0.5, at, rng.uniform(0.6, 1))
        i, width = int(at * RATE), secs(0.016)
        out[i:i + width] += x[i:i + width] * decay(0.016, 0.03, 0.001)[:len(x[i:i + width])]
        at += 0.031 * rng.uniform(0.92, 1.08)
    return out


def hinge(x, rng):
    """A door that does not want to: it sticks and slips, and the voice is only how often."""
    n = len(x)
    rate = 34 + 60 * np.linspace(0, 1, n) ** 1.5 + 9 * slow(n, 14, rng)
    phase = np.cumsum(np.clip(rate, 12, 140)) / RATE
    out = np.zeros(n)
    for i in np.flatnonzero(np.diff(np.floor(phase)) > 0):
        lay(out, modes(0.05, [(390, 0.05, 1), (820, 0.04, 0.9), (1430, 0.03, 0.8), (2380, 0.02, 0.5)], rng, 0.0008), i / RATE, rng.uniform(0.5, 1))
    return out / np.max(np.abs(out)) * np.interp(np.arange(n), [0, n * 0.1, n * 0.8, n], [0, 1, 1, 0]) + 0.35 * x / np.max(np.abs(x))


def cork(x, rng):
    """Pop. Nothing. Ah."""
    out = np.zeros(secs(0.14) + len(x))
    pop = np.sin(glide(0.05, 380, 1150, 0.012)) * decay(0.05, 0.05, 0.0006)
    lay(out, pop, 0.0, 1.0)
    lay(out, x / np.max(np.abs(x)), 0.14, 0.7)
    return out


def coil(x, rng):
    """A spring let go: high parts first, then the note of the coil, shaking."""
    s = max(0.2, len(x) / RATE)
    t = np.arange(secs(s)) / RATE
    ping = sum(g * np.sin(glide(s, f * 1.5, f, 0.012) + 0.6 * np.sin(2 * np.pi * 31 * t)) * decay(s, d, 0.0008) for f, d, g in [(690, 0.3, 1.0), (1130, 0.24, 0.8), (1790, 0.16, 0.6), (2900, 0.1, 0.4)])
    lay(ping, x / np.max(np.abs(x)), 0.0, 0.35)
    return ping


def magnet(x, rng):
    """The hum of a coil that holds on to every syllable."""
    t = np.arange(len(x)) / RATE
    hum = sum(np.sin(2 * np.pi * 100 * k * t + k) / k ** 0.7 for k in (2, 3, 5, 6, 8, 11))
    env = signal.lfilter([0.0012], [1, -0.9988], np.abs(x))
    return x / np.max(np.abs(x)) * 0.7 + hum / np.max(np.abs(hum)) * env / np.max(env) * 0.8


MADE = {"wood": lambda x, rng, v: wood(x, rng, v["body"]), "brass": lambda x, rng, v: brass(x, rng, v["body"]), "ratchet": lambda x, rng, v: ratcheted(x, rng),
        "hinge": lambda x, rng, v: hinge(x, rng), "cork": lambda x, rng, v: cork(x, rng), "coil": lambda x, rng, v: coil(x, rng), "magnet": lambda x, rng, v: magnet(x, rng)}


def beside(kind, rng):
    """What Moss has in hand while the key is down."""
    out = np.zeros(secs(0.7))
    if kind == 0:    # a spoon round a cup
        for i in range(4):
            lay(out, modes(0.25, [(2650, 0.16, 1), (4180, 0.12, 0.8), (6900, 0.06, 0.5)], rng, 0.0004), 0.05 + 0.13 * i + rng.uniform(0, 0.03), rng.uniform(0.4, 1))
    elif kind == 1:  # a lid set down
        for at, g in [(0.05, 1.0), (0.13, 0.5), (0.18, 0.3), (0.21, 0.2)]:
            lay(out, modes(0.3, [(780, 0.10, 0.9), (1710, 0.13, 1), (2890, 0.10, 0.7), (4700, 0.05, 0.4)], rng, 0.0006), at, g)
    else:            # a drawer pushed shut
        rub = band(noise(0.3, rng), 260, 1500) * np.hanning(secs(0.3)) * (1 + 0.6 * slow(secs(0.3), 40, rng))
        lay(out, rub / np.max(np.abs(rub)), 0.0, 0.5)
        lay(out, modes(0.2, [(190, 0.09, 1), (410, 0.07, 0.8), (930, 0.04, 0.5)], rng, 0.002), 0.29, 1.0)
    return out / np.max(np.abs(out))


def bark(v, rng, midi):
    """The front of a fox: a cough with a note in it that jumps up and drops."""
    n = secs(0.085)
    x = np.arange(n) / n
    pulse, air = throat(midi + 7 * np.sin(np.pi * np.clip(x * 1.25, 0, 1)) - 2, rng, dict(v, hoarse=0.5, jitter=0.6))
    blocks = int(np.ceil(n / BLOCK))
    out = mouth(pulse * 0.8 + air * 0.25, np.tile(np.array([900, 1500, 2900, 3900]) * v["size"], (blocks, 1)), [140, 170, 220, 300])
    return out / np.max(np.abs(out)) * np.minimum(1, x / 0.03) * (1 - x) ** 0.8


def puff(rng, s, lo, hi, rise, peak=0.3):
    x = np.linspace(0, 1, secs(s))
    shape = np.where(x < peak, (x / peak) ** rise, ((1 - x) / (1 - peak)) ** 1.5)
    out = band(noise(s, rng), lo, hi) * shape
    return out / np.max(np.abs(out))


def small_laugh(v, rng, midi):
    """Held back behind closed teeth, but it is the same throat that talks."""
    out = np.zeros(secs(0.62))
    for i, at in enumerate([0.0, 0.14, 0.27, 0.39]):
        x = syllable(dict(v, breath=0.45, teeth=0.35, sharp=0.0), rng, "e" if i < 2 else "u", "breath", midi + 4 - 1.5 * i, 0.075, "cut")
        lay(out, x * np.minimum(1, np.arange(len(x)) / secs(0.02)), at, [1.0, 0.8, 0.6, 0.4][i])
    return out


def hup(v, rng, midi):
    """Lands, and lets the rest of the air out."""
    out = syllable(dict(v, breath=0.35, teeth=0.5, sharp=0.0), rng, "a", "breath", midi - 1, 0.24)
    n = len(out)
    out *= np.interp(np.arange(n) / n, [0, 0.45, 1], [1, 0.8, 0]) ** 1.5
    return out


# jitter is in semitones, breath and hoarse are shares, size is how small the mouth is.
SPEAKERS = {
    "moss": {
        "notes": [57, 60, 62], "pace": 4.0, "db": 0.0, "radio": True, "beside": 3,
        "voices": [{"size": 1.10, "jitter": 0.22, "shimmer": 0.10, "hoarse": 0.16, "breath": 0.20, "open": 0.72, "width": 1.15, "bend": -0.7, "teeth": 0.55, "tilt": 3200}],
    },
    "sable": {
        "notes": [62, 65, 69], "pace": 6.0, "db": 0.0, "jumps": True, "swallow": True, "front": True,
        "voices": [{"size": 1.2, "jitter": 0.3, "shimmer": 0.16, "hoarse": 0.22, "breath": 0.4, "open": 0.8, "width": 1.3, "bend": 1.5, "teeth": 1.1, "sharp": 0.7, "lead": 0.8, "move": 0.032, "hiss": 0.2}],
    },
    "pump_crew": {
        "notes": [60, 64, 67], "pace": 6.0, "db": 0.0, "radio": True, "last_lower": True, "made": "water", "static": 0.005,
        "voices": [
            {"size": 1.20, "jitter": 0.2, "shimmer": 0.1, "hoarse": 0.0, "breath": 0.12, "open": 0.8, "width": 1.0, "bend": 0.8, "teeth": 0.35, "sharp": 0.0, "shift": 0},
            {"size": 1.42, "jitter": 0.2, "shimmer": 0.1, "hoarse": 0.0, "breath": 0.12, "open": 0.8, "width": 1.0, "bend": 1.2, "teeth": 0.35, "sharp": 0.0, "shift": 5},
            {"size": 0.98, "jitter": 0.3, "shimmer": 0.14, "hoarse": 0.12, "breath": 0.12, "open": 0.8, "width": 1.0, "bend": -1.2, "teeth": 0.35, "sharp": 0.0, "shift": -7},
        ],
    },
    "flume_crew": {
        "notes": [62, 65, 69], "pace": 5.0, "db": 0.0, "radio": True, "made": "wood",
        "voices": [
            {"size": 1.12, "jitter": 0.15, "shimmer": 0.08, "hoarse": 0.05, "breath": 0.08, "open": 0.85, "width": 1.2, "bend": 0.6, "teeth": 0.3, "body": 1.0, "shift": 0},
            {"size": 1.0, "jitter": 0.18, "shimmer": 0.1, "hoarse": 0.12, "breath": 0.08, "open": 0.8, "width": 1.2, "bend": -0.8, "teeth": 0.3, "body": 0.78, "shift": -5},
        ],
    },
    "brindle": {
        "notes": [50, 53, 57], "pace": 3.0, "db": 0.0, "made": "brass", "rolls": True,
        "voices": [{"size": 0.84, "jitter": 0.07, "shimmer": 0.05, "hoarse": 0.0, "breath": 0.03, "open": 0.62, "width": 1.0, "bend": 1.4, "teeth": 0.12, "move": 0.07, "body": 0.9}],
    },
    "fleet_chaser": {
        "notes": [69, 72, 74], "pace": 7.0, "db": 0.0, "tannoy": True, "most": 4,
        "voices": [{"size": 1.35, "jitter": 0.5, "shimmer": 0.12, "hoarse": 0.55, "breath": 0.45, "open": 0.7, "width": 1.3, "bend": 1.5, "teeth": 0.8}],
    },
    "fleet_lobber": {
        "notes": [57, 60, 62], "pace": 3.0, "db": 0.0, "tannoy": True, "most": 2, "made": "cork",
        "voices": [{"size": 0.95, "jitter": 0.2, "shimmer": 0.12, "hoarse": 0.1, "breath": 0.15, "open": 0.9, "width": 1.3, "bend": -2.0, "teeth": 0.2}],
    },
    "fleet_hooker": {
        "notes": [60, 62, 65], "pace": 4.5, "db": 0.0, "tannoy": True, "most": 3, "made": "ratchet",
        "voices": [{"size": 1.05, "jitter": 0.2, "shimmer": 0.12, "hoarse": 0.2, "breath": 0.05, "open": 0.7, "width": 1.3, "bend": 1.0, "teeth": 0.3}],
    },
    "fleet_plated_brute": {
        "notes": [43, 45, 48], "pace": 2.5, "db": 0.0, "tannoy": True, "most": 3, "made": "hinge",
        "voices": [{"size": 0.8, "jitter": 0.6, "shimmer": 0.12, "hoarse": 0.3, "breath": 0.05, "open": 0.6, "width": 1.3, "bend": 2.0, "teeth": 0.2}],
    },
    "fleet_mag_trapper": {
        "notes": [55, 57, 60], "pace": 2.2, "db": 0.0, "tannoy": True, "most": 3, "made": "magnet",
        "voices": [{"size": 1.0, "jitter": 0.05, "shimmer": 0.12, "hoarse": 0.0, "breath": 0.02, "open": 0.9, "width": 1.3, "bend": -0.5, "teeth": 0.15}],
    },
    "fleet_ramp_flipper": {
        "notes": [65, 69, 72], "pace": 3.0, "db": 0.0, "tannoy": True, "most": 2, "made": "coil",
        "voices": [{"size": 1.2, "jitter": 0.1, "shimmer": 0.12, "hoarse": 0.0, "breath": 0.05, "open": 0.8, "width": 1.3, "bend": 3.0, "teeth": 0.4}],
    },
}


def clips(name):
    """Every clip of a speaker: (key, samples). Keys: say/<voice>/<note>/<onset>/<vowel>, end/<voice>/<how>/<vowel>, and by name."""
    who = SPEAKERS[name]
    rng = np.random.default_rng(sum(ord(c) * 31 ** i for i, c in enumerate(name)) % 2 ** 32)
    length = 1.0 / who["pace"]
    made = []

    def finished(x, v):
        if who.get("made") == "water":
            x = water(x, rng, {0: 1.0, 5: 0.8, -7: 1.35}[v.get("shift", 0)])
        elif who.get("made"):
            x = MADE[who["made"]](x, rng, v)
        if who.get("radio"):
            x = radio(x, rng, who.get("static", 0.012))
        if who.get("tannoy"):
            x = tannoy(x, rng)
        return x

    for k, v in enumerate(who["voices"]):
        for i, midi in enumerate(who["notes"]):
            for onset in ONSETS:
                for vowel in VOWELS:
                    made.append((f"say/{k}/{i}/{onset}/{vowel}", finished(syllable(v, rng, vowel, onset, midi + v.get("shift", 0), length * 0.94), v)))
        for how in ("up", "down", "cut"):
            for vowel in VOWELS:
                long = length * (0.9 if how == "cut" else 1.75)
                made.append((f"end/{k}/{how}/{vowel}", finished(syllable(v, rng, vowel, "stop" if how == "cut" else "hum", who["notes"][1] + v.get("shift", 0), long, how) if not who.get("rolls") else rolled(syllable(v, rng, vowel, "hum", who["notes"][1], long, how)), v)))
    if who.get("radio"):
        made.append(("key_down", key_click(rng, True) * 0.5))
        made.append(("key_up", key_click(rng, False) * 0.4))
    for i in range(who.get("beside", 0)):
        made.append((f"beside/{i}", radio(beside(i, rng), rng) * 0.22))
    if name == "sable":
        v = who["voices"][0]
        for i in range(3):
            made.append((f"front/{i}", bark(v, rng, who["notes"][1] + [0, 2, -2][i])))
        for i in range(3):
            made.append((f"laugh/{i}", small_laugh(v, rng, who["notes"][0] + i)))
            made.append((f"hup/{i}", hup(v, rng, who["notes"][1] + i)))
    return who, made


LEVEL_RMS = 0.16


def level(key, x):
    """Syllables are matched by loudness, not by peak, so no vowel sticks out of a line."""
    x = finish(x, 1.0, 24, 0.012, -60.0)
    loud = np.sqrt(np.mean(np.sort(x ** 2)[len(x) // 3:]))
    want = LEVEL_RMS * (1.0 if key.startswith(("say", "end")) else 0.9)
    if key.startswith(("beside", "key")):
        want *= 0.22 if key.startswith("beside") else 0.5
    return np.clip(soft(x * want / loud, 0.6), -0.95, 0.95)


GAP = 512


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    index_path = f"{folder}/voices.json"
    index = json.load(open(index_path)) if os.path.exists(index_path) else {}
    for name in sys.argv[2:] or SPEAKERS:
        who, made = clips(name)
        parts, rows, at = [], {}, 0
        for key, x in made:
            x = level(key, x)
            rows[key] = [at, len(x)]
            parts += [x, np.zeros(GAP)]
            at += len(x) + GAP
        save(f"{folder}/{name}.ogg", np.concatenate(parts))
        index[name] = {"pace": who["pace"], "notes": len(who["notes"]), "voices": len(who["voices"]), "length": at, "db": who["db"],
                       **{k: True for k in ("radio", "jumps", "swallow", "front", "last_lower") if who.get(k)}, "beside": who.get("beside", 0), "most": who.get("most", 0), "clips": rows}
        print(name, "%d clips, %.1f s, %d kB" % (len(rows), at / RATE, os.path.getsize(f"{folder}/{name}.ogg") // 1024))
    json.dump(index, open(index_path, "w"), separators=(",", ":"), sort_keys=True)


if __name__ == "__main__":
    main()
