"""A pack names the tool that made its audio ("made_with", which the game credits) only when told.

The core-pack and phase-track packers run whole on a few seconds of synthetic stems:
  - a new pack never takes the mark of the pack whose manifest it copies as a template;
  - it carries the mark the caller passes;
  - a repack of a marked pack keeps the pack's own mark;
  - an empty mark from the caller clears the pack's mark, and it stays clear.
"""
import argparse
import json
import sys
import tempfile
from pathlib import Path
from types import SimpleNamespace

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
import package_core_packs as core
import package_phase_tracks as phase
from package_music import RATE, STEMS

ACE = 'ace-music-v1-flash'
SPLIT = ('drums', 'bass', 'other', 'vocals')


def noise(seconds, seed):
    return (np.random.default_rng(seed).standard_normal((int(RATE * seconds), 2)) * 0.05).astype('float32')


def stem_files(folder, seconds):
    folder.mkdir(parents=True, exist_ok=True)
    for i, s in enumerate(SPLIT):
        sf.write(folder / f'{s}.wav', noise(seconds, i), RATE)


def mark_of(manifest):
    return json.loads(manifest.read_text()).get('made_with')


def core_pack(base, made_with=None):
    work = base / 'work'
    stem_files(work / 'stems/htdemucs/fixture-current', 0.1)
    mix = base / 'fixture.wav'
    sf.write(mix, noise(0.1, 9), RATE)
    tr = SimpleNamespace(tempo=172.0, bar=61536, hi_name='fixture-spiced', cur_name='fixture-current', cue='fixture',
                         loop=False, read=172.0)
    rows = {'calm': dict(tr=tr, which='cur', first=0, bars=1, start=0, loop_bar=None, offset=0, snap_ms=0.0, gain=0.0,
                         pcm={s: noise(1.0, i) for i, s in enumerate(STEMS)})}
    kwargs = {} if made_with is None else {'made_with': made_with}
    core.write_pack(work, 'boss_brindle', 'boss', 'D', rows, None, {'fixture': mix}, **kwargs)
    return mark_of(core.OUT / 'boss_brindle' / 'manifest.json')


def phase_pack(base, made_with=None):
    work = base / 'work'
    if not (work / 'stretch.json').exists():
        work.mkdir(parents=True, exist_ok=True)
        (work / 'stretch.json').write_text(json.dumps({'take-fixture': dict(
            bpm_target=172, key='E', key_offset=0, source='fixture.wav', bpm_before=171.4, bpm_after=172.0)}))
        stem_files(work / 'stems/htdemucs/take_fixture', 13.0)
    args = argparse.Namespace(work=work, whole=True, drum_db=None, ceiling=-1.5, refit=False, made_with=made_with)
    phase.pack(args)
    return mark_of(phase.OUT / 'take_fixture' / 'manifest.json')


def run():
    failures = []

    def expect(what, got, want):
        if got != want:
            failures.append(f'{what}: made_with {got!r}, want {want!r}')

    def attempt(what, pack, want):
        try:
            expect(what, pack(), want)
        except Exception as error:
            failures.append(f'{what}: {type(error).__name__}: {error}')

    with tempfile.TemporaryDirectory(prefix='pack-mark-') as folder:
        base = Path(folder)
        core.OUT = base / 'music_ace'
        template = core.OUT / 'brindle' / 'manifest.json'
        template.parent.mkdir(parents=True)
        template.write_text(json.dumps({'format': 1, 'clips': {}, 'sources': {}, 'made_with': ACE}, indent=1) + '\n')
        attempt('a new core pack beside a marked template', lambda: core_pack(base), None)
        attempt('a new core pack the caller marks', lambda: core_pack(base, ACE), ACE)
        attempt('a repacked marked core pack', lambda: core_pack(base), ACE)
        attempt('a repacked core pack the caller marks otherwise', lambda: core_pack(base, 'another-tool'), 'another-tool')
        attempt('a repacked marked core pack the caller clears', lambda: core_pack(base, ''), None)
        attempt('a cleared core pack repacked untold', lambda: core_pack(base), None)

    with tempfile.TemporaryDirectory(prefix='pack-mark-') as folder:
        base = Path(folder)
        phase.OUT = base / 'music_ace'
        attempt('a new phase take', lambda: phase_pack(base), None)
        attempt('a new phase take the caller marks', lambda: phase_pack(base, ACE), ACE)
        attempt('a repacked marked phase take', lambda: phase_pack(base), ACE)
        attempt('a repacked marked phase take the caller clears', lambda: phase_pack(base, ''), None)

    for line in failures:
        print('FAIL', line)
    print('package_mark_test:', 'FAIL' if failures else 'PASS')
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(run())
