"""Build the field tools and the contract stamp with stock Python.

Usage: python3 -I tools/ace/field_tool_sfx.py assets/audio/foley
Each mechanism sounds a short incomplete phrase from its site. Seating
the tool answers the phrase. Its moving parts return during play.
"""

from array import array
from math import exp, pi, sin, sqrt, tanh, tau
from pathlib import Path
from random import Random
import sys
import wave

HZ = 44100
D, A, E = 146.832, 220.0, 164.814
PEAK = 10 ** (-6.1 / 20)


class Take:
    def __init__(self, name, seconds):
        self.name = "field_" + name
        self.rng = Random(self.name)
        self.samples = [0.0] * round(seconds * HZ)

    def tone(self, at, hz, gain, decay, attack=0.002, drop=0.0, detune=0.0):
        start = round(at * HZ)
        end = min(len(self.samples), start + round(8 * decay * HZ))
        for i in range(start, end):
            t = (i - start) / HZ
            env = (1 - exp(-t / attack)) * exp(-t / decay)
            cycles = hz * t + drop * 0.025 * (1 - exp(-t / 0.025))
            cycles += detune * sin(tau * t * 6.3)
            self.samples[i] += gain * env * sin(tau * cycles)

    def noise(self, at, seconds, low, high, gain, attack=0.004, release=0.06, flutter=0.0):
        start = round(at * HZ)
        stop = min(len(self.samples), start + round(seconds * HZ))
        floor, ceiling = (1 - exp(-tau * f / HZ) for f in (low, high))
        a = b = c = 0.0
        for i in range(start, stop):
            t = (i - start) / HZ
            a += ceiling * (self.rng.uniform(-1, 1) - a)
            b += ceiling * (a - b)
            c += floor * (b - c)
            env = (1 - exp(-t / attack)) * exp(-t / release)
            if flutter:
                env *= 0.8 + 0.2 * sin(tau * (flutter * t + 0.12 * sin(tau * 4.1 * t)))
            env *= min(1.0, (stop - i - 1) / (HZ * 0.012))
            self.samples[i] += gain * env * (b - c)

    def lug(self, at, size, gain):
        self.tone(at, D * size, 0.45 * gain, 0.041, drop=70 * size)
        self.tone(at, 367 * size, 0.26 * gain, 0.024)
        self.tone(at, 823 * size, 0.11 * gain, 0.013, 0.0008)
        self.noise(at, 0.058, 280, 3400, 2.0 * gain, 0.0009, 0.008)

    def reed(self, at, hz, gain, life):
        for ratio, weight, ring in [(1, 0.59, 1), (1.004, 0.28, 0.71), (2.01, 0.18, 0.52), (3.04, 0.078, 0.34)]:
            self.tone(at, hz * ratio, gain * weight, life * ring, 0.007, detune=0.005)

    def write(self, folder):
        # The tools share a worn felt lining. Keep the top end clear for attack tells.
        out = []
        stages = [0.0] * 3
        alpha = 1 - exp(-tau * 3850 / HZ)
        for signal in self.samples:
            for j, previous in enumerate(stages):
                signal = previous + alpha * (signal - previous)
                stages[j] = signal
            out.append(tanh(signal * 1.65))
        # Seat the click above its tail without turning a single ratchet tooth into a spike.
        mean = sum(out) / len(out)
        for i, sample in enumerate(out):
            blend = min(1.0, i / (HZ * 0.001), (len(out) - i - 1) / (HZ * 0.025))
            out[i] = (sample - mean) * sin(blend * pi * 0.5) ** 2
        scale = PEAK / max(abs(v) for v in out)
        pcm = array("h", (round(32767 * scale * v) for v in out))
        if sys.byteorder != "little":
            pcm.byteswap()
        with wave.open(str(folder / (self.name + ".wav")), "wb") as stream:
            stream.setparams((1, 2, HZ, len(pcm), "NONE", "not compressed"))
            stream.writeframes(pcm)
        print(self.name, len(pcm), "frames, RMS", round(scale * sqrt(sum(v*v for v in out)/len(out)), 4))


def pump(take, at):
    take.lug(at, 0.9, 0.58)
    take.tone(at, D, 0.5, 0.077, drop=160)
    take.tone(at + 0.063, A * 2, 0.26, 0.052, drop=106)
    take.noise(at + 0.04, 0.19, 350, 2130, 0.95, 0.022, 0.052)
    take.reed(at + 0.111, D * 4, 0.26, 0.103)


def vent(take, at):
    take.lug(at, 0.64, 0.67)
    take.noise(at + 0.017, 0.411, 165, 2300, 2.35, 0.046, 0.115, 9.5)
    take.tone(at + 0.028, D * 0.5, 0.36, 0.095, 0.014, 43.0)
    take.reed(at + 0.089, A, 0.37, 0.123)


def reel(take, at):
    for n, gap in enumerate((0, 0.049, 0.086, 0.113)):
        take.lug(at + gap, 1.52, 0.35 + n * 0.062)
    take.noise(at + 0.01, 0.16, 590, 2900, 1.58, 0.017, 0.065)
    take.reed(at + 0.112, E * 2, 0.42, 0.123)
    take.tone(at + 0.116, E * 4, 0.09, 0.126, 0.009, 12.0, 0.035)


def takes():
    wire = Take("splice", 0.44)
    wire.lug(0.002, 1.58, 0.52)
    wire.noise(0.009, 0.072, 720, 3900, 2.3, 0.001, 0.012)
    wire.tone(0.014, A * 2, 0.26, 0.045, 0.001, -136, 0.03)
    wire.lug(0.051, 0.79, 0.66)
    wire.noise(0.054, 0.12, 450, 2700, 1.77, 0.001, 0.019, 63.0)
    for ratio, weight in [(1, 0.37), (2.013, 0.16), (3.08, 0.067), (4.13, 0.037)]:
        wire.tone(0.056, D * 2 * ratio, weight, 0.115 / ratio, 0.001, 30 * ratio, 0.021)
    wire.reed(0.07, A * 2, 0.27, 0.083)
    yield wire

    for tool, motion, note in [("pump_relay", pump, A * 2), ("quarry_bellows", vent, D * 2), ("mooring_reel", reel, D * 4)]:
        find = Take(tool + "_find", 0.61)
        motion(find, 0.005)
        yield find
        fit = Take(tool + "_fit", 0.9)
        motion(fit, 0.005)
        fit.noise(0.195, 0.1, 180, 3100, 1.4, 0.025, 0.039)
        fit.lug(0.259, 0.73, 0.86)
        fit.lug(0.292, 1.51, 0.43)
        fit.tone(0.26, D * 0.5, 0.55, 0.111, drop=42)
        fit.reed(0.301, note, 0.48, 0.145)
        fit.reed(0.379, D, 0.41, 0.175)
        yield fit

    prime = Take("pump_relay_armed", 0.265)
    prime.lug(0.003, 1.54, 0.7)
    prime.tone(0.007, D * 2, 0.39, 0.053, drop=37)
    prime.reed(0.028, D * 4, 0.32, 0.046)
    yield prime

    close = Take("pump_relay_active", 0.51)
    close.lug(0.005, 0.96, 0.9)
    close.tone(0.006, D * 0.5, 0.64, 0.102, drop=130)
    for n, gap in enumerate((0.015, 0.053, 0.076, 0.151, 0.164)):
        close.noise(gap, 0.06, 670, 3810, 2.6 - n * 0.32, 0.0007, 0.013)
    close.reed(0.055, A * 2, 0.32, 0.092)
    close.reed(0.099, D * 2, 0.42, 0.091)
    yield close

    blow = Take("quarry_bellows_active", 0.92)
    vent(blow, 0.005)
    blow.lug(0.092, 0.81, 0.62)
    blow.noise(0.071, 0.79, 195, 3030, 2.52, 0.067, 0.233, 13.2)
    blow.noise(0.241, 0.64, 50, 1100, 2.95, 0.086, 0.155, 6.7)
    blow.reed(0.177, D, 0.46, 0.149)
    blow.reed(0.24, A * 2, 0.17, 0.108)
    yield blow

    cast = Take("mooring_reel_active", 0.62)
    reel(cast, 0.005)
    cast.noise(0.058, 0.44, 100, 1690, 2.68, 0.061, 0.094)
    cast.lug(0.144, 0.97, 0.89)
    cast.tone(0.145, D, 0.44, 0.087, drop=110)
    cast.reed(0.163, D * 4, 0.34, 0.105)
    cast.tone(0.169, D * 2, 0.21, 0.122, 0.004, 24.0, 0.067)
    yield cast

    for signed in [True, False]:
        stamp = Take("sign" if signed else "withdraw", 0.58)
        stamp.noise(0.002, 0.211, 900, 3260, 1.9, 0.028, 0.072, 23)
        stamp.lug(0.104, 0.57, 0.88)
        stamp.noise(0.097, 0.14, 105, 1550, 2.8, 0.002, 0.024)
        stamp.lug(0.173, 1.18, 0.52)
        if signed:
            stamp.reed(0.175, D * 2, 0.42, 0.113)
            stamp.reed(0.208, A * 2, 0.21, 0.091)
        else:
            stamp.noise(0.178, 0.28, 420, 2830, 2.5, 0.02, 0.085, 17)
            stamp.tone(0.188, D, 0.2, 0.051, drop=155)
        yield stamp


if __name__ == "__main__":
    target = Path(sys.argv[1])
    target.mkdir(parents=True, exist_ok=True)
    for take in takes():
        take.write(target)
