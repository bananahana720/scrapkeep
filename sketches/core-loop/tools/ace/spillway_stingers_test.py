"""spillway_stingers.py's designed sounds, judged on the files the game ships. One run into a scratch folder writes
every committed file byte for byte, so a rerun is deterministic and World 1's five story stings never move, and the
committed manifest rows match what that run measured. Each World 2 and World 3 sting is mono 44.1 kHz 16-bit, reads
-16 LUFS whole clip with a true peak at or under -1 dBTP, runs within 0.3 s of World 1's sting for the same beat (the
story's duck window, audio.gd STORY_HOLD_MS, is timed from the sting's start), and carries the most pitched energy on
a pitch class of its world's key: the key and mode of the world's stage music in design-v3/score/themes.py.
Planted: a noise draw from another seed, one flipped byte, a clip 2 dB quiet, a clip peaking at 0 dBTP, a clip 0.5 s
long, a clip moved off its key and a 48 kHz stereo file each fail their rule (no GPU)."""
import json
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import spillway_stingers as tool  # noqa: E402
from cut_stingers import CEILING_DBTP, PROJECT, RATE, TARGET_LUFS, finish, level, lufs, true_peak_db, write_wav  # noqa: E402

SHIPPED = PROJECT / "assets/audio/stingers"
LUFS_TOL = 0.1
PEAK_SLACK_DB = 0.01  # 16-bit rounding can lift a float peak set to -1.00 dBTP by a few thousandths of a dB
MAX_DRIFT = int(0.3 * RATE)


def same_bytes(made, shipped):
    return shipped.exists() and made.read_bytes() == shipped.read_bytes()


def format_ok(path):
    info = sf.info(path)
    return info.samplerate == RATE and info.channels == 1 and info.subtype == "PCM_16"


def loud_ok(x):
    return abs(lufs(x) - TARGET_LUFS) <= LUFS_TOL


def peak_ok(x):
    return true_peak_db(x) <= CEILING_DBTP + PEAK_SLACK_DB


def length_ok(x, reference):
    return abs(len(x) - len(reference)) <= MAX_DRIFT


def top_pitch_class(x):
    """The pitch class with the most spectral energy from 60 Hz to 5 kHz."""
    f, _, z = signal.stft(x, fs=RATE, nperseg=16384, noverlap=12288)
    power = (np.abs(z) ** 2).sum(axis=1)
    keep = (f >= 60) & (f <= 5000)
    classes = np.round(12 * np.log2(f[keep] / 440.0) + 69).astype(int) % 12
    energy = np.zeros(12)
    np.add.at(energy, classes, power[keep])
    return int(np.argmax(energy))


def key_ok(x, world):
    return top_pitch_class(x) in tool.key_classes(world)


def moved_off_key(x, world):
    """x pitched up by the fewest semitones that take its loudest pitch class out of the world's key."""
    top = top_pitch_class(x)
    step = next(s for s in range(1, 12) if (top + s) % 12 not in tool.key_classes(world))
    return signal.resample(x, int(round(len(x) / 2 ** (step / 12))))


def run():
    results = []

    def case(label, ok, detail=""):
        results.append(ok)
        print("[%s] %s%s" % (label, "PASS" if ok else "FAIL", " (%s)" % detail if detail and not ok else ""))

    manifest = json.loads((SHIPPED / "manifest.json").read_text())
    world1 = tool.WORLDS[1]
    others = [w for w in tool.WORLDS.values() if w is not world1]
    with tempfile.TemporaryDirectory() as scratch:
        out = Path(scratch)
        report = tool.design(out)
        made = sorted(out.rglob("*.wav"))
        for path in made:
            rel = path.relative_to(out)
            case("a rerun writes %s as committed" % rel, same_bytes(path, SHIPPED / rel))
        for zone, rows in report.items():
            for cue, row in rows.items():
                case("the manifest row for %s/%s is what the run measured" % (zone, cue),
                     manifest[zone]["cues"].get(cue) == row, "%s vs %s" % (manifest[zone]["cues"].get(cue), row))
        names = {str(p.relative_to(out)) for p in made}
        case("World 1's five stings are among the files written",
             all("%s/%s.wav" % (world1["zone"], s) in names for s in tool.STINGS), str(sorted(names)))
        for w in others:
            case("%s carries the four shared beats" % w["zone"], list(w["stings"]) == list(tool.STINGS[:4]), str(w["stings"]))
            for sting in w["stings"]:
                path = SHIPPED / w["zone"] / ("%s.wav" % sting)
                x, _ = sf.read(path)
                reference, _ = sf.read(SHIPPED / world1["zone"] / ("%s.wav" % sting))
                label = "%s/%s" % (w["zone"], sting)
                case("%s is mono 44.1 kHz 16-bit" % label, format_ok(path), str(sf.info(path)))
                case("%s reads %.0f LUFS" % (label, TARGET_LUFS), loud_ok(x), "%.2f" % lufs(x))
                case("%s peaks at or under %.0f dBTP" % (label, CEILING_DBTP), peak_ok(x), "%.3f" % true_peak_db(x))
                case("%s runs within 0.3 s of World 1's" % label, length_ok(x, reference), "%.3f s vs %.3f s" % (len(x) / RATE, len(reference) / RATE))
                case("%s is loudest on a pitch class of %s %s" % (label, w["tonic"], w["mode"]), key_ok(x, w),
                     "pitch class %d, key %s" % (top_pitch_class(x), sorted(tool.key_classes(w))))

        dig = tool.WORLDS[2]
        cage = SHIPPED / dig["zone"] / "sting_rivet_cage.wav"
        tool.rng = np.random.default_rng(1802)
        reseeded = out / "reseeded.wav"
        write_wav(reseeded, level(finish(tool.GESTURES["sting_rivet_cage"](dig), 0.1)))
        case("planted: a noise draw from another seed is not the committed file", not same_bytes(reseeded, cage))
        flipped = out / "flipped.wav"
        data = bytearray((SHIPPED / world1["zone"] / "sting_cold_open.wav").read_bytes())
        data[len(data) // 2] ^= 0x01
        flipped.write_bytes(bytes(data))
        case("planted: World 1's cold open with one flipped byte is not the committed file",
             not same_bytes(flipped, SHIPPED / world1["zone"] / "sting_cold_open.wav"))
        x, _ = sf.read(cage)
        case("planted: a clip 2 dB quiet misses the loudness", not loud_ok(x * 10 ** (-2 / 20)))
        case("planted: a clip peaking at 0 dBFS breaks the ceiling", not peak_ok(x / np.max(np.abs(x))))
        case("planted: a clip 0.5 s long runs past World 1's", not length_ok(np.concatenate([x, np.zeros(RATE // 2)]), x))
        case("planted: a clip moved off its key is loudest outside it", not key_ok(moved_off_key(x, dig), dig))
        wide = out / "wide.wav"
        sf.write(wide, np.stack([x, x], axis=1), 48000, subtype="PCM_16")
        case("planted: a 48 kHz stereo file fails the format", not format_ok(wide))
    bad = results.count(False)
    print("spillway_stingers_test: %s (%d checks)" % ("PASS" if bad == 0 else "FAIL", len(results)))
    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
