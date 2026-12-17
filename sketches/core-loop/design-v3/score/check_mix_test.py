"""check_mix.py's loop seam on synthetic loops: clean cyclic loops pass, with and without loud ticks.
Planted faults fail: a pop or a phase break at the wrap, a pop two samples before it, a cliff over the last two
samples, a 60 Hz jump 1.25 times the loop's own 99.9th-percentile step under loud ticks, and a pop two samples after
the wrap of a dense loop whose predictor rings past the pop. A packed theme is
judged on the region its manifest loops, not the file's ends, with or without an exit key (needs ffmpeg, no
GPU)."""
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


def cyclic_loop(rate, seconds=2.0, kicks_per_loop=4):
    """A loop that repeats exactly: a chord whose partials make whole cycles in the loop, each from its own
    phase as a played chord's are, and a 55 Hz kick on the first beat (and on every beat after it when
    kicks_per_loop > 1). Returns (pad, kick) stereo."""
    n = int(rate * seconds)
    t = np.arange(n) / rate
    pad = 0.2 * sum(np.sin(2 * np.pi * hz * t + phase) for hz, phase in ((220, 0.0), (275, 2.1), (330, 4.2)))
    kick = np.zeros(n)
    hit = int(0.12 * rate)
    shape = 0.8 * np.sin(2 * np.pi * 55 * np.arange(hit) / rate) * np.exp(-np.arange(hit) / (0.03 * rate))
    for b in range(kicks_per_loop):
        start = b * n // kicks_per_loop
        kick[start:start + hit] += shape
    stereo = lambda y: np.stack([y, 0.9 * y], axis=1)  # noqa: E731
    return stereo(pad), stereo(kick)


def ticks(rate, seconds=2.0, per_loop=32, level=0.4):
    """Loud hi-hat ticks: per_loop short 7 kHz rings of random height in the loop, none across the wrap (stereo)."""
    n = int(rate * seconds)
    y = np.zeros(n)
    ring = int(0.01 * rate)
    t = np.arange(ring) / rate
    heights = np.random.RandomState(5).uniform(0.3, 1.0, per_loop)
    for b in range(per_loop):
        start = b * n // per_loop + 100
        y[start:start + ring] += level * heights[b] * np.cos(2 * np.pi * 7000 * t) * np.exp(-t * 900)
    return np.stack([y, y], axis=1)


def dense(rate, seconds=2.0, top=4000, level=0.1):
    """A loop that repeats exactly: noise with nothing above top Hz, as dense as a full mix (stereo)."""
    n = int(rate * seconds)
    spectrum = np.fft.rfft(np.random.RandomState(8).randn(n, 2), axis=0)
    spectrum[np.fft.rfftfreq(n, 1 / rate) > top] = 0
    y = np.fft.irfft(spectrum, n, axis=0)
    return level * y / y.std()


def hum_jump(n, jump):
    """n samples at 48 kHz of a 60 Hz hum, the same in both channels, half a cycle out at the wrap: it jumps by
    `jump` there."""
    cycles = round(60 * n / 48000) + 0.5
    return np.stack([jump / 2 * np.cos(2 * np.pi * cycles * np.arange(n) / n)] * 2, axis=1)


def seam_run(*argv):
    """check_mix.py --loops on argv: (exit code, JSON rows, printed table)."""
    with tempfile.TemporaryDirectory(prefix='check-mix-') as folder:
        out = Path(folder) / 'rows.json'
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            code = check_mix.main(['--loops', *map(str, argv), '--json', str(out)])
        rows = [json.loads(line) for line in out.read_text().splitlines()] if out.exists() else []
        return code, rows, said.getvalue()


def file_seam_ok(x):
    """The seam verdict of a loop written as a file, after checking that a failed seam fails the run (a file is
    also judged for loudness and width, which these synthetic loops miss, so a passing seam can still exit 1)."""
    with tempfile.TemporaryDirectory(prefix='check-mix-') as folder:
        path = Path(folder) / 'take.wav'
        sf.write(path, x, 48000, subtype='FLOAT')
        code, rows, _ = seam_run(path)
        ok = rows[0]['seam_ok']
        assert ok or code == 1, f'exit {code} with a failed seam'
        return ok


def packed_theme(folder):
    """A theme packed the way package_music.py packs one, in folder/synthetic_theme: three Ogg stems at 44.1 kHz,
    4096 samples of pre-roll (a quiet count-in that does not match the loop's end), then a cyclic loop, and a
    stinger that never loops. Returns manifest(loop_offset_error=0, with_exit=True), which writes the theme's
    manifest.json, its main clip looping from loop_offset (that many samples late) to sample_count, and returns
    its path."""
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

    def manifest(loop_offset_error=0, with_exit=True):
        clip = dict(entry=pre, exit=pre + n, loop=True, loop_offset=pre + loop_offset_error, sample_count=pre + n,
                    files=files)
        if not with_exit:
            del clip['exit']
        sting_clip = dict(loop=False, sample_count=rate, files=dict(other='sting.other.ogg'))
        body = dict(format=1, theme='synthetic_theme', rate=rate, level_db=0.0, clips=dict(main=clip, sting=sting_clip))
        (theme / 'manifest.json').write_text(json.dumps(body))
        return theme / 'manifest.json'
    return manifest


def packed_run(manifest, loop_offset_error=0, with_exit=True):
    """(exit code, [(clip, seam_ok)]) of check_mix.py --loops on the packed theme's manifest."""
    code, rows, _ = seam_run(manifest(loop_offset_error, with_exit))
    return code, [(r['file'], r['seam_ok']) for r in rows]


def run_folder_run(manifest):
    """check_mix.py --loops on the folder holding the packed theme beside an ACE-Step run folder, whose
    manifest.json is a list of takes, not a theme: (exit code, [(clip, seam_ok)], printed table)."""
    folder = manifest().parent.parent
    (folder / 'ace_run').mkdir()
    (folder / 'ace_run' / 'manifest.json').write_text(json.dumps([dict(take='take_1.wav', seed=7)]))
    code, rows, said = seam_run(folder)
    return code, [(r['file'], r['seam_ok']) for r in rows], said


def list_only_run():
    """check_mix.py --loops on a folder whose only manifest.json is an ACE-Step run's list of takes."""
    with tempfile.TemporaryDirectory(prefix='check-mix-list-') as folder:
        (Path(folder) / 'ace_run').mkdir()
        (Path(folder) / 'ace_run' / 'manifest.json').write_text(json.dumps([dict(take='take_1.wav', seed=7)]))
        return seam_run(folder)


def run():
    pad, kick = cyclic_loop(48000)
    sparse_pad, sparse_kick = cyclic_loop(48000, kicks_per_loop=1)
    pop = pad.copy()
    pop[-40:] += 0.9
    beat = 0.3 * pad + kick
    late_pop = beat.copy()
    late_pop[-2] += 0.1
    cliff = beat.copy()  # a swell to +0.5 over the last 2048 samples that drops back in the last two
    cliff[-2050:-2] += np.linspace(0, 0.5, 2048)[:, None]
    cliff[-2:] += np.array([[0.25], [0.0]])
    ticked = 0.3 * pad + kick + ticks(48000)
    early_pop = dense(48000)
    early_pop[2] += 0.1
    folder = tempfile.TemporaryDirectory(prefix='check-mix-pack-')
    manifest = packed_theme(Path(folder.name))
    cases = [
        ('a clean cyclic chord loop passes', lambda: file_seam_ok(pad)),
        ('a clean cyclic loop with a kick on every beat passes', lambda: file_seam_ok(0.3 * pad + kick)),
        ('a clean cyclic loop with one kick, on the first beat, passes', lambda: file_seam_ok(0.3 * sparse_pad + sparse_kick)),
        ('planted: a +0.9 step over the chord loop\'s last 40 samples fails', lambda: not file_seam_ok(pop)),
        ('planted: a phase break (the chord loop\'s first 123 samples cut) fails', lambda: not file_seam_ok(pad[123:])),
        ('planted: a 0.1 pop two samples before the wrap fails, though the wrap step itself is clean',
         lambda: not file_seam_ok(late_pop)),
        ('planted: a cliff of 0.5 over the loop\'s last two samples fails', lambda: not file_seam_ok(cliff)),
        ('a clean cyclic loop under loud 7 kHz ticks passes', lambda: file_seam_ok(ticked)),
        ('a clean cyclic loop of noise under 4 kHz passes', lambda: file_seam_ok(dense(48000))),
        ('planted: a 0.1 pop two samples after the wrap of that loop fails, though the predictor rings past it',
         lambda: not file_seam_ok(early_pop)),
        ('planted: a 60 Hz jump of 0.26 at the wrap, 1.25 times the 99.9th-percentile step (0.21) the ticks set, fails',
         lambda: not file_seam_ok(ticked + hum_jump(len(ticked), 0.26))),
        ('a packed theme is judged on its loop region, so a clean loop behind a count-in passes and exits 0',
         lambda: packed_run(manifest) == (0, [('synthetic_theme/main', True)])),
        ('planted: a loop offset 300 samples late fails and exits 1',
         lambda: packed_run(manifest, 300) == (1, [('synthetic_theme/main', False)])),
        ('a packed clip with no exit key is judged up to its sample_count, as the game does',
         lambda: packed_run(manifest, with_exit=False) == (0, [('synthetic_theme/main', True)])),
        ('an ACE-Step run folder\'s list manifest is skipped with a notice, and the theme beside it is still judged',
         lambda: (lambda code, rows, said: code == 0 and rows == [('synthetic_theme/main', True)]
                  and 'skipped' in said and 'ace_run/manifest.json' in said)(*run_folder_run(manifest))),
        ('a folder holding only a list manifest has nothing to judge and exits 2, never 0',
         lambda: (lambda code, rows, said: code == 2 and rows == [] and 'nothing to check' in said)(*list_only_run())),
    ]
    bad = 0
    for label, case in cases:
        try:
            ok = bool(case())
        except Exception as e:  # a crash is a failed case, reported with the rest
            ok, label = False, f'{label} ({type(e).__name__}: {str(e)[:120]})'
        print('[%s] %s' % (label, 'PASS' if ok else 'FAIL'))
        bad += 0 if ok else 1
    folder.cleanup()
    print('check_mix_test: %s (%d checks)' % ('PASS' if bad == 0 else 'FAIL', len(cases)))
    return bad


if __name__ == '__main__':
    sys.exit(1 if run() else 0)
