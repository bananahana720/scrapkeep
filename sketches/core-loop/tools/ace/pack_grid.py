"""Does every clip of a packed theme sit on the tempo grid its manifest states, and does every loop come round on it?

    python -I pack_grid.py [--clip <id>] ... <pack folder> ...     (a folder holding manifest.json and its Oggs)

Each clip's stems are summed and judged by grid_check.py at the clip's bpm: from entry to exit, and for a looping clip
its loop (loop_offset to exit) played three times, as the game repeats it, so a loop whose end is off the stated grid
fails as it comes round even when one pass sits on the grid. A wrap off by a whole judged pulse (a whole beat, say)
reads as on the grid: grid_check.py's blind spot. A pack folder without its Oggs (they are gitignored) is skipped.
Exit 0 when nothing fails, 1 when a clip FAILs; UNSURE and TOO SHORT TO JUDGE are reported and do not fail.
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
import grid_check


def judge_pack(folder, only=None):
    m = json.loads((folder / 'manifest.json').read_text())
    rows = []
    for cid, c in m['clips'].items():
        if only and cid not in only:
            continue
        files = [folder / f for f in c['files'].values()]
        if not all(f.exists() for f in files):
            rows.append(dict(clip=f'{m["theme"]}/{cid}', what='Oggs absent', verdict='SKIP'))
            continue
        stems = [sf.read(f, dtype='float64', always_2d=True) for f in files]
        rate = stems[0][1]
        mix = sum(s[0] for s in stems).mean(axis=1)
        parts = [('clip', mix[int(c['entry']):int(c['exit'])])]
        if c['loop']:
            parts.append(('loop x3', np.tile(mix[int(c['loop_offset']):int(c['exit'])], 3)))
        for what, y in parts:
            r = grid_check.judge(y, rate, float(c['bpm']))
            rows.append(dict(clip=f'{m["theme"]}/{cid}', what=what, bpm=float(c['bpm']), verdict=r['verdict'],
                             drift_ms=r.get('drift_ms'), tempo=r.get('tempo'), reason=r['reason']))
    return rows


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--clip', action='append', help='judge only this clip id (repeatable)')
    ap.add_argument('packs', nargs='+', type=Path)
    args = ap.parse_args(argv)
    rows = [r for p in args.packs for r in judge_pack(p, args.clip)]
    for r in rows:
        if r['verdict'] == 'SKIP':
            print(f"{r['clip']:28} SKIP: {r['what']}")
            continue
        read = f"reads {r['tempo']:.2f}, drift {r['drift_ms']:+.0f} ms" if r['tempo'] is not None else ''
        print(f"{r['clip']:28} {r['what']:8} at {r['bpm']:7.2f}: {r['verdict']:18} {read}  {r['reason']}")
    return 1 if any(r['verdict'] == 'FAIL' for r in rows) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
