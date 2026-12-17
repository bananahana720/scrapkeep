"""Does every clip of a packed theme sit on the tempo grid its manifest states, from the frame the game counts bar 1
from, and does every loop come round on it?

    python -I pack_grid.py [--clip <id>] ... <pack folder> ...     (a folder holding manifest.json and its Oggs)

The manifest first, since the game reads its grid from it: a clip's beat (whole frames) must be its bpm (the bpm
beat reads to two places, or beat rounded from bpm), its bar beats_per_bar beats, entry to exit its bars whole bars,
a loop's exit its file's end (sample_count, where the game wraps it) and its loop_offset the start of its loop_to_bar,
a clip that does not loop's exit inside its file, and its downbeat inside its first bar. A whole song (a pack the manifest marks whole: the radio's takes) is rarely
whole bars at its true tempo, so there bars is the nearest whole count from entry to exit. downbeat is the file frame
of bar 1, as AceSequencer.downbeat() reads it: entry when the clip names none. pulse_bpm, when a clip names it, is
the tempo its music's beat plays at when the label counts half or twice that (a half-time label over music at twice
its bpm), and must be half or twice bpm.

Then the audio, when the pack's Oggs are here. Each clip's stems summed from bar 1 to exit are judged by grid_check.py
at bpm, and a loop's loop_offset to exit played three times on the game's grid. The game starts its grid over at each
wrap (AceSequencer._advance_voices), so a loop that is not whole bars reads the same grid on every pass: each pass is
judged up to its last whole bar, and the part bar after it is judged with the clip. grid_check.py reads the pulse's
slope, not where it sits, so bar 1 is placed here: the pulse grid_check.py judged must sit within MAX_DRIFT_MS of the
grid from bar 1, and so must the beat (the music's beat at pulse_bpm, when the clip names it) when its pulse is at least
BEAT_SHARE of the judged one. A label at half or twice the music's tempo passes grid_check.py (it reads them as feels);
one relabelled without being re-cut fails the manifest check, and a half-time label whose backbeat outweighs its
downbeat reads its beat half a beat off bar 1 unless the clip names pulse_bpm. A clip with only some of its stems
fails, and so does one whose stems do not each hold sample_count frames (the game wraps a loop at its file's end, not
at the manifest's); a pack with none of its Oggs here (they are gitignored) has its audio skipped.

Blind spots: a beat whose pulse is too weak (a drum and bass two-step, whose off-beat snares cancel its beat) places
nothing, so a half-beat offset there is not seen; a jump of a whole judged pulse mid-clip (a beat dropped at a
splice) is not seen; a label at twice the music's tempo with every frame field rescaled to match passes, since the
audio cannot tell a tempo from its double.
Exit 0 when nothing fails, 1 when anything FAILs (UNSURE and TOO SHORT TO JUDGE are reported and do not fail), 2 when
a --clip names no clip of the packs given.
"""
import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
import grid_check

BEAT_SHARE = 0.5
FEELS = (0.5, 2.0)


def downbeat(clip):
    """The file frame of bar 1: the clip's downbeat, else its entry (AceSequencer.downbeat)."""
    return int(clip.get('downbeat', clip['entry']))


def pulse_ratio(clip):
    """The music's beats per labelled beat: pulse_bpm over bpm, 1 when the clip names no pulse_bpm."""
    return float(clip.get('pulse_bpm', clip['bpm'])) / float(clip['bpm'])


def manifest_faults(c, rate, whole=False):
    """What disagrees among a clip's grid fields and its loop's length, in plain words; empty when nothing does.
    whole: the pack is a whole song, whose bars is the nearest whole count (Godot's roundi) from entry to exit."""
    bpm, beat, bar, bars = float(c['bpm']), int(c['beat']), int(c['bar']), int(c['bars'])
    entry, exit = int(c['entry']), int(c['exit'])
    per = int(c.get('beats_per_bar', 4))
    out = []
    if not (abs(rate * 60 / beat - bpm) <= 0.005 or abs(beat - rate * 60 / bpm) <= 0.5):
        out.append(f'beat {beat} frames is {rate * 60 / beat:.2f} BPM, not {bpm:g}')
    if bar != per * beat:
        out.append(f'bar {bar} frames is not {per} beats of {beat}')
    span = (exit - entry) / bar
    if whole and bars != math.floor(span + 0.5):
        out.append(f'entry to exit holds {span:.3f} bars of {bar} frames, nearest {math.floor(span + 0.5)}, not {bars}')
    if not whole and exit - entry != bars * bar:
        out.append(f'entry to exit holds {span:.3f} bars of {bar} frames, not {bars}')
    if c['loop']:
        if exit != int(c['sample_count']):
            out.append(f'exit {exit} is not the file\'s end {c["sample_count"]}, where the game wraps the loop')
        start = entry + (int(c.get('loop_to_bar') or 1) - 1) * bar
        if int(c['loop_offset']) != start:
            out.append(f'loop_offset {c["loop_offset"]} is not the start of bar {c.get("loop_to_bar") or 1} ({start})')
    elif exit > int(c['sample_count']):
        out.append(f'exit {exit} is past the file\'s end {c["sample_count"]}')
    if not entry <= downbeat(c) < entry + bar:
        out.append(f'downbeat {downbeat(c)} is not in the first bar from entry {entry}')
    if 'pulse_bpm' in c and not any(abs(pulse_ratio(c) - r) < 1e-3 for r in FEELS):
        out.append(f'pulse_bpm {c["pulse_bpm"]} is neither half nor twice bpm {bpm:g}')
    return out


def game_pass(mix, c):
    """One pass of a loop on the game's grid: loop_offset to exit, up to its last whole bar when it is not whole bars.
    At each wrap the game moves its grid by the loop's part bar, so no pass's part bar shifts the next pass's grid."""
    start, end, bar = int(c['loop_offset']), int(c['exit']), int(c['bar'])
    return mix[start:start + ((end - start) // bar * bar or end - start)]


def placed(y, rate, bpm, level):
    """The music's pulse at `level` pulses per stated beat along its own fitted line, and how many ms after the grid
    from y's first frame (bar 1) it sits, folded into one period."""
    env, t = grid_check.onset_strength(y, rate)
    env = env - env.mean()
    beat = 60 / bpm
    centers = np.arange(grid_check.BAR / 2, len(y) / rate / beat - grid_check.BAR / 2 + 1e-9, 1.0) * beat
    f = level / beat
    slope, _, pulse = grid_check.fit(env, t, centers, f)
    z = (env * np.exp(-2j * np.pi * f * t * (1 - slope))).sum()
    return pulse, float(-np.angle(z) / (2 * np.pi * f) * 1000)


def bar_one(y, rate, c, judged):
    """Bar 1 against the music: (verdict, reason) for the pulse grid_check.py judged and the clip's beat."""
    bpm, ratio = float(c['bpm']), pulse_ratio(c)
    name = 'beat' if ratio == 1.0 else f'beat at pulse_bpm {float(c["pulse_bpm"]):g}'
    p_j, off_j = placed(y, rate, bpm, judged)
    said = [f'{grid_check.LEVELS[judged]} pulse {off_j:+.0f} ms']
    off = [(grid_check.LEVELS[judged] + ' pulse', off_j)]
    if ratio != judged:
        p_b, off_b = placed(y, rate, bpm, ratio)
        if p_b >= max(grid_check.MIN_PULSE, BEAT_SHARE * p_j):
            said.append(f'{name} {off_b:+.0f} ms')
            off.append((name, off_b))
        else:
            said.append(f'{name} too weak to place it (pulse {p_b:.0f} against {p_j:.0f})')
    wide = [f'the {what} sits {ms:+.0f} ms off bar 1' for what, ms in off if abs(ms) > grid_check.MAX_DRIFT_MS]
    if wide:
        return 'FAIL', '; '.join(wide) + f', over {grid_check.MAX_DRIFT_MS:.0f} ms'
    return 'PASS', 'from bar 1: ' + ', '.join(said)


def judge_pack(folder, only=None):
    m = json.loads((folder / 'manifest.json').read_text())
    rate = float(m.get('rate', 44100))
    rows = []
    files = {cid: [folder / f for f in c['files'].values()] for cid, c in m['clips'].items()}
    here = any(f.exists() for fs in files.values() for f in fs)
    for cid, c in m['clips'].items():
        if only and cid not in only:
            continue
        name, bpm = f'{m["theme"]}/{cid}', float(c['bpm'])
        faults = manifest_faults(c, rate, bool(m.get('whole')))
        rows.append(dict(clip=name, what='manifest', bpm=bpm, verdict='FAIL' if faults else 'PASS',
                         reason='; '.join(faults) or 'beat, bar, bars, loop and downbeat agree'))
        if not here:
            rows.append(dict(clip=name, what='audio', bpm=bpm, verdict='SKIP', reason='Oggs absent'))
            continue
        gone = [f.name for f in files[cid] if not f.exists()]
        if gone:
            rows.append(dict(clip=name, what='audio', bpm=bpm, verdict='FAIL',
                             reason=f'stems missing: {", ".join(gone)}'))
            continue
        stems = [sf.read(f, dtype='float64', always_2d=True) for f in files[cid]]
        rates = sorted({s[1] for s in stems})
        if rates != [int(rate)]:
            rows.append(dict(clip=name, what='audio', bpm=bpm, verdict='FAIL',
                             reason=f'stems at {rates} Hz, the manifest at {rate:g}'))
            continue
        frames = sorted({len(s[0]) for s in stems})
        if frames != [int(c['sample_count'])]:
            rows.append(dict(clip=name, what='audio', bpm=bpm, verdict='FAIL',
                             reason=f'stems hold {", ".join(map(str, frames))} frames, the manifest says '
                                    f'{c["sample_count"]}'))
            continue
        mix = sum(s[0] for s in stems).mean(axis=1)
        parts = [('clip', mix[downbeat(c):int(c['exit'])])]
        if c['loop']:
            parts.append(('loop x3', np.tile(game_pass(mix, c), 3)))
        for what, y in parts:
            r = grid_check.judge(y, rate, bpm)
            rows.append(dict(clip=name, what=what, bpm=bpm, verdict=r['verdict'], drift_ms=r.get('drift_ms'),
                             tempo=r.get('tempo'), reason=r['reason']))
            if what == 'clip' and r.get('pulse', 0) >= grid_check.MIN_PULSE:
                verdict, reason = bar_one(y, rate, c, r['level'])
                rows.append(dict(clip=name, what='bar 1', bpm=bpm, verdict=verdict, reason=reason))
    return rows


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--clip', action='append', help='judge only this clip id (repeatable)')
    ap.add_argument('packs', nargs='+', type=Path)
    args = ap.parse_args(argv)
    if args.clip:
        held = {cid for p in args.packs for cid in json.loads((p / 'manifest.json').read_text())['clips']}
        unknown = sorted(set(args.clip) - held)
        if unknown:
            print(f'--clip {", ".join(unknown)}: no such clip in {", ".join(map(str, args.packs))}', file=sys.stderr)
            return 2
    rows = [r for p in args.packs for r in judge_pack(p, args.clip)]
    for r in rows:
        read = f"reads {r['tempo']:.2f}, drift {r['drift_ms']:+.0f} ms" if r.get('tempo') is not None else ''
        print(f"{r['clip']:28} {r['what']:8} at {r['bpm']:7.2f}: {r['verdict']:18} {read}  {r['reason']}")
    return 1 if any(r['verdict'] == 'FAIL' for r in rows) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
