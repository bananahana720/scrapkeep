"""check_mix.py's loop seam on synthetic loops: clean cyclic loops that open on a kick pass, a pop or a phase
break planted at the wrap fails, and a packed theme is judged on the region its manifest loops, not the
file's ends (needs ffmpeg, no GPU)."""
import contextlib
import io
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_mix  # noqa: E402


def cyclic_loop(rate, seconds=4.0, kicks_per_loop=8):
    """A loop that repeats exactly: a chord whose partials make whole cycles in the loop, and a 55 Hz kick
    on the first beat (and on every beat after it when kicks_per_loop > 1). Returns (pad, kick) stereo."""
    n = int(rate * seconds)
    t = np.arange(n) / rate
    pad = 0.2 * sum(np.sin(2 * np.pi * hz * t) for hz in (220, 275, 330))
    kick = np.zeros(n)
    hit = int(0.12 * rate)
    shape = 0.8 * np.sin(2 * np.pi * 55 * np.arange(hit) / rate) * np.exp(-np.arange(hit) / (0.03 * rate))
    for b in range(kicks_per_loop):
        start = b * n // kicks_per_loop
        kick[start:start + hit] += shape
    stereo = lambda y: np.stack([y, 0.9 * y], axis=1)  # noqa: E731
    return stereo(pad), stereo(kick)


def seam_rows(*argv):
    with tempfile.TemporaryDirectory(prefix='check-mix-') as folder:
        out = Path(folder) / 'rows.json'
        with contextlib.redirect_stdout(io.StringIO()):
            check_mix.main(['--loops', *map(str, argv), '--json', str(out)])
        return [json.loads(line) for line in out.read_text().splitlines()]


def file_seam_ok(x):
    with tempfile.TemporaryDirectory(prefix='check-mix-') as folder:
        path = Path(folder) / 'take.wav'
        sf.write(path, x, check_mix.SR, subtype='FLOAT')
        return seam_rows(path)[0]['seam_ok']


def packed_theme(folder, loop_offset_error=0):
    """A theme packed the way package_music.py packs one: three Ogg stems at 44.1 kHz, 4096 samples of
    pre-roll (a quiet count-in that does not match the loop's end), then a cyclic loop, and a manifest
    whose clip loops from loop_offset to exit. A stinger clip that never loops sits beside it."""
    rate, pre = 44100, 4096
    pad, kick = cyclic_loop(rate)
    n = len(pad)
    bass = np.stack([0.3 * np.sin(2 * np.pi * 55 * np.arange(n) / rate)] * 2, axis=1)
    count_in = np.stack([0.02 * np.sin(2 * np.pi * 880 * np.arange(pre) / rate)] * 2, axis=1)
    theme = folder / 'synthetic_theme'
    theme.mkdir()
    files = {}
    for stem, body in (('drums', kick), ('bass', bass), ('other', pad)):
        wav = folder / f'{stem}.wav'
        sf.write(wav, np.concatenate([count_in if stem == 'other' else 0 * count_in, 0.3 * body if stem == 'other' else body]), rate, subtype='FLOAT')
        files[stem] = f'main.{stem}.ogg'
        subprocess.run(['ffmpeg', '-v', 'error', '-i', str(wav), '-c:a', 'libvorbis', '-q:a', '6',
                        str(theme / files[stem])], check=True)
    sting = folder / 'sting.wav'
    sf.write(sting, 0.3 * np.random.RandomState(1).randn(rate, 2), rate, subtype='FLOAT')
    subprocess.run(['ffmpeg', '-v', 'error', '-i', str(sting), '-c:a', 'libvorbis', str(theme / 'sting.other.ogg')],
                   check=True)
    clip = dict(entry=pre, exit=pre + n, loop=True, loop_offset=pre + loop_offset_error, sample_count=pre + n,
                files=files)
    manifest = dict(format=1, theme='synthetic_theme', rate=rate, level_db=0.0,
                    clips=dict(main=clip, sting=dict(loop=False, sample_count=rate, files=dict(other='sting.other.ogg'))))
    (theme / 'manifest.json').write_text(json.dumps(manifest))
    return theme / 'manifest.json'


def packed_rows(loop_offset_error=0):
    with tempfile.TemporaryDirectory(prefix='check-mix-pack-') as folder:
        return seam_rows(packed_theme(Path(folder), loop_offset_error))


def run():
    pad, kick = cyclic_loop(check_mix.SR)
    sparse_pad, sparse_kick = cyclic_loop(check_mix.SR, kicks_per_loop=1)
    pop = pad.copy()
    pop[-40:] += 0.9
    cases = [
        ('a clean cyclic chord loop passes', lambda: file_seam_ok(pad)),
        ('a clean cyclic loop with a kick on every beat passes', lambda: file_seam_ok(0.3 * pad + kick)),
        ('a clean cyclic loop with one kick, on the first beat, passes', lambda: file_seam_ok(0.3 * sparse_pad + sparse_kick)),
        ('planted: a +0.9 step over the chord loop\'s last 40 samples fails', lambda: not file_seam_ok(pop)),
        ('planted: a phase break (the chord loop\'s first 123 samples cut) fails', lambda: not file_seam_ok(pad[123:])),
        ('a packed theme is judged on its loop region, so a clean loop behind a count-in passes',
         lambda: [(r['file'], r['seam_ok']) for r in packed_rows()] == [('synthetic_theme/main', True)]),
        ('planted: a loop offset 300 samples late fails',
         lambda: [(r['file'], r['seam_ok']) for r in packed_rows(300)] == [('synthetic_theme/main', False)]),
    ]
    bad = 0
    for label, case in cases:
        try:
            ok = bool(case())
        except Exception as e:  # a crash is a failed case, reported with the rest
            ok, label = False, f'{label} ({type(e).__name__}: {str(e)[:120]})'
        print('[%s] %s' % (label, 'PASS' if ok else 'FAIL'))
        bad += 0 if ok else 1
    print('check_mix_test: %s (%d checks)' % ('PASS' if bad == 0 else 'FAIL', len(cases)))
    return bad


if __name__ == '__main__':
    sys.exit(1 if run() else 0)
