#!/usr/bin/env python3
"""Score the first 1.2 s of chord-note interiors in the natural input mode."""
from pathlib import Path
import argparse
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'data/Guitar-TECHS'
p = argparse.ArgumentParser()
p.add_argument('archive', type=Path)
p.add_argument('--sources', nargs='+', choices=['directinput', 'micamp', 'ego', 'exo'])
p.add_argument('--min-velocity', type=int, default=20)
p.add_argument('--results-dir', type=Path, help='alternate replay directory to read')
a = p.parse_args()
with zipfile.ZipFile(a.archive) as archive:
    midi = {}
    for member in archive.namelist():
        if member.lower().endswith('.mid') and '__MACOSX' not in member:
            midi.setdefault(Path(member).stem.split('_', 1)[-1].lower(), []).append(member)
    results = a.results_dir or DATA / 'results' / a.archive.stem
    frames = sorted(results.glob('*_standard.csv'))
    frames = [path for path in frames if (not a.sources or path.stem.split('_', 1)[0] in a.sources)
              and path.stem.rsplit('_', 2)[1] == ('pickup' if path.stem.startswith('directinput_') else 'microphone')]
    for index, path in enumerate(frames, 1):
        key = path.stem.rsplit('_', 2)[0].split('_', 1)[-1].lower()
        matches = midi.get(key, [])
        if len(matches) != 1:
            raise ValueError(f'{path}: {len(matches)} matching MIDI')
        suffix = '.early.chords.json' if a.min_velocity == 20 else f'.early.v{a.min_velocity}.chords.json'
        subprocess.run(['python3', str(ROOT / 'Scripts/benchmarks/score_chords.py'),
                        str(a.archive), matches[0], str(path), str(path.with_suffix(suffix)),
                        '--max-after-start', '1.2', '--min-velocity', str(a.min_velocity)], check=True, stdout=subprocess.DEVNULL)
        if index % 20 == 0 or index == len(frames):
            print(f'scored early {index}/{len(frames)}', flush=True)
