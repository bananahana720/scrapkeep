"""Mix and master check: a pass/fail row per track, so every cue sits at one loudness, in its own
frequency and stereo slot, and loops without a click.

    python check_mix.py [--cues] [--loops] <file|folder> ...   table to stdout, JSON lines to --json <path>

With --cues, a file whose name starts with a cue id from themes.py (title-a, roam-dig, ...) is
also checked for key against that cue (check_score.py's scale fit, which proves the scale and not
the tonic; its row says "key_proves": "scale"). With --loops, a packed theme's
manifest.json (or a folder holding manifests) is judged for its loop seams only: each looping
clip's stems summed, over the region the game loops, loop_offset to exit.

Targets (one table, SCORE.md "Mix and master"):
  loudness      integrated -16 LUFS +/- 0.5 (ffmpeg's EBU R128 meter)
  true peak     at or below -1 dBTP (the same meter, 4x oversampled)
  low end mono  L/R correlation below 150 Hz at least 0.9, so kick, bass and 808 sit centre
  width         side/mid energy 0.08 to 0.6: a real stereo stage, never collapsing in mono
  balance       each band's share of energy inside the window of the cue's role (BANDS)
  lead space    2 to 5 kHz energy at least LEAD_MIN of the 250 Hz to 2 kHz energy, so the sax reads
  loop seam     with --loops, two rules, both met. Step: the jump from the loop's last sample to its
                first at most the loop's own 99.9th-percentile sample step, as audio-gate.mjs seamStep
                judges it (same mix, same samples, same percentile). Click: the loop whitened by a
                linear predictor, so a pop or a sharp corner a sample or two from the wrap stands out
                from loud cymbals; its largest error at the wrap at most its largest anywhere else.
                A file is looped whole at its own rate; a manifest clip from loop_offset to
                sample_count (or exit), its stems summed as the game sums them.
                Limits, measured on four shipped loops from the quietest to the loudest: a pop at the
                wrap is caught from 0.1 to 0.4 by the loop's loudness (on the loudest a 0.3 pop passes),
                one at loop[2] from 0.2 to 0.5. A pop three or more samples after the wrap sits in the
                downbeat's own attack and is not seen up to 2.0. A transient up to CLICK_ORDER samples
                before the window rings into it and fails as a pop there would (0.15 to 0.4 at
                loop[-33]). Neither rule sees a drop of up to 0.9 spread over 6 samples (about 0.14 ms) or
                more on the two quieter loops, over 3 or more on the median one, or across the wrap at any
                spread on the loudest, nor a fade to zero and back across the wrap of 0.2 to 4 ms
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
SEAM_PERCENTILE = 0.999  # audio-gate.mjs SEAM_PERCENTILE
# The click rule's predictor: CLICK_ORDER past samples, with a white-noise floor of CLICK_FLOOR of the loop's
# power so a near-silent or pure-tone loop cannot be predicted so well that its own attacks look like clicks.
# The wrap's window runs CLICK_BEFORE samples before it to CLICK_AFTER - 1 after, so the first sample's own
# attack is judged but the downbeat's ringing is not. The rest of the loop starts CLICK_GAP samples after the
# window, past the predictor's strongest ringing, so a pop at the window's end cannot hide behind its own ring:
# 4 is the least gap that catches a pop at loop[2] on the four real loops tried (from the quietest to the
# loudest), and a sparse pad with one kick on the first beat still passes at 0.74 (a gap of 8 fails it, 1.32).
# On the 211 looping clips of 2026-12 the worst click ratio is 0.82 and on the pilot pack's 5 loops 0.31; a 0.2
# pop one sample either side of the wrap scores 1.2 to 1.8 on the clips tried.
CLICK_ORDER, CLICK_FLOOR, CLICK_BEFORE, CLICK_AFTER, CLICK_GAP = 32, 1e-3, 32, 3, 4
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


def load(path, rate=SR, dtype=float):
    """Stereo samples resampled to rate, or at the file's own rate when rate is None."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "2", *(["-ar", str(rate)] if rate else []),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(dtype).reshape(-1, 2)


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


def seam_step(loop):
    """audio-gate.mjs seamStep: the wrap step (worst channel) and the loop's own 99.9th-percentile sample step."""
    loop = loop.astype(np.float64)
    steps = np.sort(np.abs(np.diff(loop, axis=0)).ravel())
    limit = steps[min(len(steps) - 1, int(len(steps) * SEAM_PERCENTILE))] if len(steps) else 0.0
    return float(np.abs(loop[0] - loop[-1]).max()), float(limit)


def whitened(x):
    """One channel's cyclic error from a linear predictor fitted to the whole loop: e[n] = x[n] - sum a_k x[n-k],
    read as the game repeats it, so e[0] predicts the loop's first sample from its last CLICK_ORDER."""
    r = np.array([np.dot(x[:len(x) - k], x[k:]) for k in range(CLICK_ORDER + 1)])
    r[0] = r[0] * (1 + CLICK_FLOOR) + 1e-12
    a = np.linalg.solve(r[np.abs(np.subtract.outer(np.arange(CLICK_ORDER), np.arange(CLICK_ORDER)))], r[1:])
    return np.convolve(np.concatenate([x[-CLICK_ORDER:], x]), np.r_[1.0, -a], "valid")


def seam_click(loop):
    """The largest whitened error at the wrap and the largest anywhere else, in the channel where the wrap
    stands out most."""
    best = None
    for c in range(loop.shape[1]):
        e = np.abs(whitened(loop[:, c].astype(np.float64)))
        at = float(np.concatenate([e[-CLICK_BEFORE:], e[:CLICK_AFTER]]).max())
        rest = float(e[CLICK_AFTER + CLICK_GAP:len(e) - CLICK_BEFORE].max())
        if best is None or at * max(best[1], 1e-12) > best[0] * max(rest, 1e-12):
            best = (at, rest)
    return best


def seam_row(name, loop):
    """The seam verdict of a loop, read as the game repeats it from its first sample to its last."""
    wrap, limit = seam_step(loop)
    click, click_limit = seam_click(loop)
    return dict(file=name, seam_wrap=wrap, seam_limit=limit, seam_click=click, seam_click_limit=click_limit,
                seam_ok=wrap <= limit and click <= click_limit)


def check_manifest(path):
    """One seam row per looping clip of a packed theme: its stems summed at the theme's level, as the game
    plays them, from loop_offset to sample_count (or exit). A manifest.json that is not a theme (an ACE-Step
    run folder's list of takes) is skipped with a notice."""
    m = json.loads(Path(path).read_text())
    if not isinstance(m, dict):
        print(f"skipped {path}: a list of takes, not a packed theme")
        return []
    rows = []
    for cid, clip in m.get("clips", {}).items():
        if not clip.get("loop"):
            continue
        # summed and scaled in float32, as audio-gate.mjs measureTrack and gain do
        stems = [load(Path(path).parent / f, clip.get("rate", m["rate"]), np.float32) for f in clip["files"].values()]
        mix = np.zeros((max(len(s) for s in stems), 2), dtype=np.float32)
        for s in stems:
            mix[:len(s)] += s
        if m.get("level_db"):
            mix = (mix.astype(np.float64) * 10 ** (m["level_db"] / 20)).astype(np.float32)
        # audio-gate.mjs gameTracks: exit is sample_count ?? exit, the loop starts at loop_offset ?? 0
        end = next((clip[k] for k in ("sample_count", "exit") if clip.get(k) is not None), len(mix))
        row = seam_row(f"{m['theme']}/{cid}", mix[clip.get("loop_offset") or 0:min(end, len(mix))])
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
        row.update(seam_row(row["file"], load(path, rate=None, dtype=np.float32)))
    if with_cues and (cue := cue_of(path)):
        import check_score
        import themes
        full, _ = themes.render(cue, len(x) / SR + 30)
        offset, best, home = check_score.key_offset(check_score.salience(check_score.resample(x.mean(axis=1), SR)),
                                                    check_score.salience(check_score.resample(full, themes.SR)))
        row.update(cue=cue, key_offset=offset, key_ok=check_score.key_ok(offset, best, home),
                   key_proves="scale")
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
    print(f"{'file':44} {'LUFS':>6} {'TP':>5} {'lowM':>5} {'width':>5} {'lead':>5} {'seam step click':>15}  result")
    for r in rows:
        seam_cell = "-"
        if "seam_wrap" in r:  # each rule's measure over its limit: above 1 fails
            seam_cell = (f"{r['seam_wrap'] / max(r['seam_limit'], 1e-12):.2f} "
                         f"{r['seam_click'] / max(r['seam_click_limit'], 1e-12):.2f}")
        cells = " ".join(f"{r.get(k, '-'):{w}}" for k, w in (("lufs", 6), ("true_peak", 5), ("low_mono", 5),
                                                             ("width", 5), ("lead_space", 5)))
        print(f"{r['file'][:44]:44} {cells} {seam_cell:>15}  {'PASS' if r['pass'] else 'FAIL ' + ', '.join(r['fails'])}")
    if out:
        Path(out).write_text("".join(json.dumps(r) + "\n" for r in rows))
    return 0 if all(r["pass"] for r in rows) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
