"""Mix and master check: a pass/fail row per track, so every cue sits at one loudness, in its own
frequency and stereo slot, and loops without a click.

    python check_mix.py [--cues] [--loops] <file|folder> ...   table to stdout, JSON lines to --json <path>

With --cues, a file whose name starts with a cue id from themes.py (title-a, roam-dig, ...) is
also checked for key against that cue (check_score.py's scale fit). With --loops, a packed theme's
manifest.json (or a folder holding manifests) is judged for its loop seams only: each looping
clip's stems summed, over the region the game loops, loop_offset to exit.

Targets (one table, SCORE.md "Mix and master"):
  loudness      integrated -16 LUFS +/- 0.5 (ffmpeg's EBU R128 meter)
  true peak     at or below -1 dBTP (the same meter, 4x oversampled)
  low end mono  L/R correlation below 150 Hz at least 0.9, so kick, bass and 808 sit centre
  width         side/mid energy 0.08 to 0.6: a real stereo stage, never collapsing in mono
  balance       each band's share of energy inside the window of the cue's role (BANDS)
  lead space    2 to 5 kHz energy at least LEAD_MIN of the 250 Hz to 2 kHz energy, so the sax reads
  loop seam     with --loops: the step from the loop's last sample to its first at most SEAM_SLACK times
                the loop's own 99.9th-percentile sample step (audio-gate.mjs seamStep). A file is
                looped whole; a manifest clip from loop_offset to exit
  clipping      no run of 3+ samples at full scale
Standard library, NumPy and ffmpeg only.
"""

import json
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))

SR = 48000
TARGET_LUFS, LUFS_TOL, MAX_TP = -16.0, 0.5, -1.0
LEAD_MIN = 0.06
# A clean loop's wrap is one of its own steps, and on a downbeat where every partial or a kick starts
# it is among the largest; a pop or a phase break measures 20 to 40 times the loop's own steps.
SEAM_PERCENTILE, SEAM_SLACK = 0.999, 1.5
# (name, low Hz, high Hz, min share, max share) of total energy. Set around the 36 library takes
# of 2026-10-17 (sub median 0.08, low 0.57, low-mid 0.24, presence 0.04, air 0.016), wide on
# purpose: they catch a track whose sub swamps everything or whose lead register is empty, not taste.
BANDS = [
    ("sub", 20, 60, 0.0, 0.35),
    ("low", 60, 250, 0.25, 0.75),
    ("low-mid", 250, 2000, 0.10, 0.60),
    ("presence", 2000, 5000, 0.015, 0.20),
    ("air", 5000, 16000, 0.003, 0.08),
]
AUDIO = {".wav", ".mp3", ".flac", ".ogg"}


def load(path, rate=SR):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "2", "-ar", str(rate),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(float).reshape(-1, 2)


def meter(path):
    """Integrated loudness and true peak from ffmpeg's EBU R128 meter, the reference
    implementation, rather than a home-made one."""
    log = subprocess.run(["ffmpeg", "-nostats", "-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    summary = log[log.rindex("Summary:"):]
    integrated = float(summary.split("I:")[1].split("LUFS")[0])
    peak = float(summary.split("Peak:")[1].split("dBFS")[0])
    return integrated, peak


def band_energy(mono, lo, hi):
    spec = np.abs(np.fft.rfft(mono)) ** 2
    f = np.fft.rfftfreq(len(mono), 1 / SR)
    return spec[(f >= lo) & (f < hi)].sum(), spec[(f >= 20) & (f < 16000)].sum()


def low_mono(x):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    keep = f < 150
    lo = [np.fft.irfft(np.fft.rfft(x[:, c]) * keep, len(x)) for c in (0, 1)]
    return float(np.corrcoef(lo[0], lo[1])[0, 1]) if lo[0].std() > 1e-6 else 1.0


def width(x):
    mid, side = (x[:, 0] + x[:, 1]) / 2, (x[:, 0] - x[:, 1]) / 2
    return float((side ** 2).sum() / ((mid ** 2).sum() + 1e-12))


def seam(x, loop_offset=0, end=None):
    """The wrap step (last sample of the loop to its first, worst channel) and the limit it must stay under."""
    loop = x[loop_offset:end]
    wrap = np.abs(loop[0] - loop[-1]).max()
    limit = SEAM_SLACK * np.quantile(np.abs(np.diff(loop, axis=0)), SEAM_PERCENTILE, method="lower")
    return round(float(wrap), 4), round(float(limit), 4)


def seam_row(name, x, loop_offset=0, end=None):
    wrap, limit = seam(x, loop_offset, end)
    return dict(file=name, seam_wrap=wrap, seam_limit=limit, seam_ok=wrap <= limit)


def check_manifest(path):
    """One seam row per looping clip of a packed theme: its stems summed at the theme's level, as the game
    plays them, from loop_offset to exit. A manifest.json that is not a theme (an ACE-Step run folder's list
    of takes) is skipped with a notice."""
    m = json.loads(Path(path).read_text())
    if not isinstance(m, dict):
        print(f"skipped {path}: a list of takes, not a packed theme")
        return []
    rows = []
    for cid, clip in m.get("clips", {}).items():
        if not clip.get("loop"):
            continue
        stems = [load(Path(path).parent / f, clip.get("rate", m["rate"])) for f in clip["files"].values()]
        mix = np.zeros((max(len(s) for s in stems), 2))
        for s in stems:
            mix[:len(s)] += s
        mix *= 10 ** (m.get("level_db", 0.0) / 20)
        row = seam_row(f"{m['theme']}/{cid}", mix, clip["loop_offset"], min(clip["exit"], len(mix)))
        rows.append(dict(row, **{"pass": row["seam_ok"], "fails": [] if row["seam_ok"] else ["seam"]}))
    return rows


def clipped(x):
    full = np.abs(x) >= 0.999
    runs = full[2:] & full[1:-1] & full[:-2]
    return int(runs.sum())


def cue_of(path):
    import themes
    stem = Path(path).stem
    return max((c for c in themes.CUES if stem.startswith(c)), key=len, default=None)


def check(path, with_cues=False, is_loop=False):
    x = load(path)
    mono = x.mean(axis=1)
    loud, tp = meter(path)
    shares = {}
    for name, lo, hi, _, _ in BANDS:
        e, total = band_energy(mono, lo, hi)
        shares[name] = e / (total + 1e-12)
    lead_space = shares["presence"] / (shares["low-mid"] + 1e-12)
    row = {
        "file": Path(path).name,
        "lufs": round(loud, 1), "lufs_ok": abs(loud - TARGET_LUFS) <= LUFS_TOL,
        "true_peak": round(tp, 1), "peak_ok": tp <= MAX_TP,
        "low_mono": round(low_mono(x), 2), "low_mono_ok": low_mono(x) >= 0.9,
        "width": round(width(x), 2), "width_ok": 0.08 <= width(x) <= 0.6,
        "bands": {k: round(v, 3) for k, v in shares.items()},
        "balance_ok": all(lo_s <= shares[n] <= hi_s for n, _, _, lo_s, hi_s in BANDS),
        "lead_space": round(lead_space, 2), "lead_ok": lead_space >= LEAD_MIN,
        "clip_runs": clipped(x), "clip_ok": clipped(x) == 0,
    }
    if is_loop:
        row.update(seam_row(row["file"], x))
    if with_cues and (cue := cue_of(path)):
        import check_score
        import themes
        full, _ = themes.render(cue, len(x) / SR + 30)
        offset, best, home = check_score.key_offset(check_score.salience(check_score.resample(x.mean(axis=1), SR)),
                                                    check_score.salience(check_score.resample(full, themes.SR)))
        row.update(cue=cue, key_offset=offset, key_ok=offset == 0 or best - home < check_score.KEY_TIE)
    row = {k: (bool(v) if isinstance(v, np.bool_) else v) for k, v in row.items()}
    row["pass"] = all(v for k, v in row.items() if k.endswith("_ok"))
    row["fails"] = [k[:-3] for k, v in row.items() if k.endswith("_ok") and not v]
    return row


def main(argv):
    with_cues = "--cues" in argv
    out = argv[argv.index("--json") + 1] if "--json" in argv else None
    loops = "--loops" in argv
    paths, manifests = [], []
    for a in argv:
        if a.startswith("--") or a == out:
            continue
        p = Path(a)
        if loops and p.name == "manifest.json":
            manifests.append(p)
        elif loops and p.is_dir() and any(p.rglob("manifest.json")):
            manifests += sorted(p.rglob("manifest.json"))
        else:
            paths += sorted(q for q in p.rglob("*") if q.suffix in AUDIO) if p.is_dir() else [p]
    if not paths and not manifests:
        print(__doc__)
        return 2
    rows = [check(p, with_cues, loops) for p in paths] + [r for m in manifests for r in check_manifest(m)]
    if not rows:
        print("nothing to check: no audio files and no looping clips")
        return 2
    print(f"{'file':44} {'LUFS':>6} {'TP':>5} {'lowM':>5} {'width':>5} {'lead':>5} {'seam':>15}  result")
    for r in rows:
        seam_cell = f"{r['seam_wrap']}/{r['seam_limit']}" if "seam_wrap" in r else "-"
        cells = " ".join(f"{r.get(k, '-'):{w}}" for k, w in (("lufs", 6), ("true_peak", 5), ("low_mono", 5),
                                                             ("width", 5), ("lead_space", 5)))
        print(f"{r['file'][:44]:44} {cells} {seam_cell:>15}  {'PASS' if r['pass'] else 'FAIL ' + ', '.join(r['fails'])}")
    if out:
        Path(out).write_text("".join(json.dumps(r) + "\n" for r in rows))
    return 0 if all(r["pass"] for r in rows) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
