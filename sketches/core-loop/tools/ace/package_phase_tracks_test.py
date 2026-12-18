"""A whole-take repack must not undo a take's measured grid: pack refuses a manifest with a downbeat."""
import argparse
import json
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import package_phase_tracks as packer


def attempt(work, refit):
    args = argparse.Namespace(work=work, whole=True, drum_db=None, ceiling=-1.5, refit=refit, made_with=None)
    try:
        packer.pack(args)
    except SystemExit as stop:
        return str(stop)
    except Exception as error:  # the fixture has no stems: anything past the guard fails reading them
        return 'past the guard: ' + type(error).__name__
    return 'packed'


def run():
    failures = []
    with tempfile.TemporaryDirectory(prefix='phase-pack-') as folder:
        base = Path(folder)
        packer.OUT = base / 'music_ace'
        work = base / 'work'
        work.mkdir()
        (work / 'stretch.json').write_text(json.dumps({'take-fixture': dict(
            bpm_target=172, key='E', key_offset=0, source='fixture.wav', bpm_before=171.4, bpm_after=172.0)}))
        held = packer.OUT / 'take_fixture' / 'manifest.json'
        held.parent.mkdir(parents=True)
        fitted = {'clips': {'main': {'bpm': 173.79, 'beat': 15225, 'entry': 4096, 'downbeat': 20588}}}
        held.write_text(json.dumps(fitted, indent=1) + '\n')
        before = held.read_bytes()
        said = attempt(work, refit=False)
        if 'downbeat' not in said or held.read_bytes() != before:
            failures.append(f'a manifest with a measured downbeat was not refused: {said}')
        said = attempt(work, refit=True)
        if not said.startswith('past the guard'):
            failures.append(f'--refit did not let the repack through: {said}')
        del fitted['clips']['main']['downbeat']
        held.write_text(json.dumps(fitted, indent=1) + '\n')
        said = attempt(work, refit=False)
        if not said.startswith('past the guard'):
            failures.append(f'a manifest without a downbeat was refused: {said}')
    for line in failures:
        print('FAIL', line)
    print('package_phase_tracks_test:', 'FAIL' if failures else 'PASS')
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(run())
