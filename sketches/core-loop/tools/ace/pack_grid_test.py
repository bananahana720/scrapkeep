"""pack_grid.py on synthetic looping packs cut from one take (a kick on every beat and a snare on every other, at 177.52
BPM). Cut to whole bars of its real tempo it passes; each planted fault fails, one pack per fault: the take labelled
172; labelled half and twice its tempo, and a loop one beat short, as a relabel or a trim that left bars at 16; beat
and bar at 172 under a 177.52 label; the audio half a beat late against bar 1; a stem missing; and a loop whose exit
is not its file's end, where the game wraps it. A loop a third of a beat short fails its manifest, but not as it
comes round: the game starts its grid over at each wrap. A whole song (a pack marked whole) a third of a beat short
of 16 bars passes, since its bars is the nearest whole count, and fails when its bars is not. Bar 1 is found where
the game finds it: a take whose first beat comes after entry passes when the clip names that frame as its downbeat
and fails when it does not. A half-time label (88.76 over the 177.52 take) fails unless the clip names the music's
pulse_bpm. Stems that hold more or fewer frames than sample_count fail, and so does one stem shorter than the others
and a one-shot whose exit is past its file's end. A pack without its audio has its manifest checked and its audio
skipped; a clip whose stems are gone from a pack that has its other audio fails, under --clip too. A --clip no pack
holds is refused."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
RATE = 22050
REAL = 177.52
PRE = 512


def take(bars, late=0.0):
    """A kick on every beat and a snare on every other at REAL BPM, its first beat `late` beats after PRE."""
    beat = 60 / REAL
    y = np.zeros(PRE + int((bars * 4 + 2) * beat * RATE))
    hit = int(0.08 * RATE)
    t = np.arange(hit) / RATE
    noise = np.random.RandomState(3)
    for k in range(bars * 4 + 1):
        seg = y[PRE + int(round((k + late) * beat * RATE)):][:hit]
        seg += (0.8 * np.sin(2 * np.pi * 60 * t) * np.exp(-t * 40))[:len(seg)]
        if k % 2:
            seg += (0.3 * noise.randn(hit) * np.exp(-t * 60))[:len(seg)]
    return y


def pack(root, name, bpm, bars=16, real_bars=None, write=True, beat=None, drop=None, whole=False, file_bars=None,
         short=None, **clip_fields):
    """A one-clip looping pack labelled bpm (beat and bar from it unless beat is given) whose manifest says `bars`
    bars and whose audio runs real_bars bars of the take (bars of the label when None) from entry; whole marks it a
    whole song. Its files hold file_bars bars of the take (up to exit when None), the `short` stem 100 frames fewer."""
    folder = root / name
    folder.mkdir()
    beat = beat or int(round(60 / bpm * RATE))
    bar = 4 * beat
    exit = PRE + (bars * bar if real_bars is None else int(round(real_bars * 4 * 60 / REAL * RATE)))
    files = {s: f'calm.{s}.wav' for s in ('drums', 'bass', 'other')}
    late = clip_fields.pop('late', 0.0)
    if write:
        y = take(bars * 2 + 4, late)[:exit if file_bars is None else PRE + int(round(file_bars * 4 * 60 / REAL * RATE))]
        for s, f in files.items():
            if s != drop:
                held = y[:-100] if s == short else y
                sf.write(folder / f, np.stack([held, held], axis=1) * (1.0 if s == 'drums' else 0.0), RATE)
    clip = dict(bpm=bpm, beat=beat, bar=bar, beats_per_bar=4, bars=bars, entry=PRE, exit=exit, loop=True,
                loop_offset=PRE, loop_to_bar=1, sample_count=exit, files=files)
    clip.update(clip_fields)
    m = dict(theme=name, rate=RATE, clips=dict(calm=clip))
    if whole:
        m['whole'] = True
    (folder / 'manifest.json').write_text(json.dumps(m))
    return folder


def run(*args):
    return subprocess.run([sys.executable, '-I', str(HERE / 'pack_grid.py'), *map(str, args)], capture_output=True,
                          text=True)


def row(out, what):
    """The verdict on one row of pack_grid.py's output ('manifest', 'audio', 'clip', 'loop x3' or 'bar 1')."""
    for line in out.splitlines():
        if line[29:38].strip() == what:
            return line.split(': ', 1)[1].split()[0]
    return None


def main():
    failures = 0

    def check(label, ok, r):
        nonlocal failures
        print(f'[{label}] -> {"PASS" if ok else "FAIL"}')
        if not ok:
            failures += 1
            print(r.stdout + r.stderr)

    def fails_on(r, what):
        return r.returncode == 1 and row(r.stdout, what) == 'FAIL'

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        r = run(pack(root, 'whole', REAL))
        check('16 real bars at the real tempo pass: manifest, clip, loop and bar 1', r.returncode == 0 and all(
            row(r.stdout, w) == 'PASS' for w in ('manifest', 'clip', 'loop x3', 'bar 1')), r)
        r = run(pack(root, 'label', 172.0))
        check('the same take labelled 172 fails', fails_on(r, 'clip'), r)
        r = run(pack(root, 'half', REAL / 2, real_bars=16))
        check('labelled half its tempo with bars left at 16 fails', fails_on(r, 'manifest'), r)
        r = run(pack(root, 'double', REAL * 2, real_bars=16))
        check('labelled twice its tempo with bars left at 16 fails', fails_on(r, 'manifest'), r)
        r = run(pack(root, 'short', REAL, real_bars=16 - 1 / 4))
        check('a loop one beat short of its 16 bars fails', fails_on(r, 'manifest'), r)
        r = run(pack(root, 'grid172', REAL, beat=int(round(60 / 172 * RATE))))
        check('beat and bar at 172 under a 177.52 label fail', fails_on(r, 'manifest'), r)
        r = run(pack(root, 'late', REAL, late=0.5))
        check('the audio half a beat late against bar 1 fails', fails_on(r, 'bar 1'), r)
        r = run(pack(root, 'stem', REAL, drop='bass'))
        check('a pack with a stem missing fails', fails_on(r, 'audio'), r)
        r = run(pack(root, 'third', REAL, real_bars=16 - 1 / 12))
        check('a loop a third of a beat short fails its manifest, and passes as it comes round on the game\'s grid',
              fails_on(r, 'manifest') and row(r.stdout, 'clip') == 'PASS' and row(r.stdout, 'loop x3') == 'PASS', r)
        r = run(pack(root, 'song', REAL, real_bars=16 - 1 / 12, whole=True))
        check('a whole song a third of a beat short of its 16 bars passes', r.returncode == 0 and all(
            row(r.stdout, w) == 'PASS' for w in ('manifest', 'clip', 'loop x3', 'bar 1')), r)
        r = run(pack(root, 'song_bars', REAL, bars=15, real_bars=16 - 1 / 12, whole=True))
        check('a whole song whose bars is not its nearest whole count fails', fails_on(r, 'manifest'), r)
        r = run(pack(root, 'wrap_early', REAL, sample_count=PRE + 17 * 4 * int(round(60 / REAL * RATE))))
        check('a loop that wraps after its exit, at its file\'s end, fails', fails_on(r, 'manifest'), r)
        db = int(round(0.3 * 60 / REAL * RATE))
        r = run(pack(root, 'downbeat', REAL, late=0.3, downbeat=PRE + db))
        check('a first beat after entry passes when the clip names it as its downbeat', r.returncode == 0, r)
        r = run(pack(root, 'no_downbeat', REAL, late=0.3))
        check('the same take fails when the clip names no downbeat', fails_on(r, 'bar 1'), r)
        r = run(pack(root, 'halftime', REAL / 2, bars=8, pulse_bpm=REAL))
        check('a half-time label that names its pulse_bpm passes', r.returncode == 0, r)
        r = run(pack(root, 'halftime_unsaid', REAL / 2, bars=8))
        check('the same half-time label without pulse_bpm fails', fails_on(r, 'bar 1'), r)
        for label, name, bars in (('half a bar more', 'file_long', 16.5), ('a beat fewer', 'file_short', 15.75)):
            r = run(pack(root, name, REAL, file_bars=bars))
            check(f'files that hold {label} than sample_count fail', fails_on(r, 'audio') and 'Traceback' not in r.stderr, r)
        r = run(pack(root, 'stem_short', REAL, short='bass'))
        check('one stem shorter than the others fails', fails_on(r, 'audio') and 'Traceback' not in r.stderr, r)
        beat = int(round(60 / REAL * RATE))
        r = run(pack(root, 'shot_past', REAL, loop=False, sample_count=PRE + 15 * 4 * beat))
        check('a one-shot whose exit is past its file\'s end fails', fails_on(r, 'manifest'), r)
        two = pack(root, 'two', REAL)
        m = json.loads((two / 'manifest.json').read_text())
        m['clips']['travel'] = dict(m['clips']['calm'], files={s: f'travel.{s}.wav' for s in ('drums', 'bass', 'other')})
        (two / 'manifest.json').write_text(json.dumps(m))
        r = run('--clip', 'travel', two)
        check('--clip on a clip whose stems are gone from a pack that has its other audio fails', fails_on(r, 'audio'), r)
        r = run(pack(root, 'absent', REAL, write=False))
        check('a pack without its audio has its manifest checked and its audio skipped',
              r.returncode == 0 and row(r.stdout, 'manifest') == 'PASS' and row(r.stdout, 'audio') == 'SKIP', r)
        r = run('--clip', 'nope', root / 'whole')
        check('a --clip no pack holds is refused', r.returncode == 2 and 'nope' in r.stderr, r)
    print('pack_grid_test:', 'PASS' if failures == 0 else 'FAIL')
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
