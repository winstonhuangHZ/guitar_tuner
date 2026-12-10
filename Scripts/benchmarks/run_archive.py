#!/usr/bin/env python3
"""Replay every audio member with a matching MIDI in one verified Guitar-TECHS ZIP."""
import argparse
from collections import Counter
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT/'data/Guitar-TECHS'
parser = argparse.ArgumentParser()
parser.add_argument('archive', type=Path)
parser.add_argument('--modes', nargs='+', choices=['microphone','pickup'], default=['microphone','pickup'])
parser.add_argument('--sources', nargs='+', choices=['directinput','micamp','ego','exo'])
parser.add_argument('--presets', nargs='+', choices=['standard','chromatic'], default=['standard'])
parser.add_argument('--results-dir', type=Path, help='alternate directory for this replay run')
args = parser.parse_args()
results = args.results_dir or DATA/'results'/args.archive.stem
results.mkdir(parents=True, exist_ok=True)

def suffix(name):
    stem = Path(name).stem
    return stem.split('_', 1)[1].lower() if '_' in stem else stem.lower()

with zipfile.ZipFile(args.archive) as z:
    names = [n for n in z.namelist() if '__MACOSX' not in n and not Path(n).name.startswith('.')]
    mids = [n for n in names if n.lower().endswith('.mid')]
    sounds = [n for n in names if n.lower().endswith(('.wav','.mp3'))]
    if args.sources:
        sounds = [n for n in sounds if Path(n).stem.split('_', 1)[0] in args.sources]
    by_key = {}
    for name in mids: by_key.setdefault(suffix(name), []).append(name)
    print(f'Archive {args.archive.name}: {len(mids)} MIDI, {len(sounds)} audio', flush=True)
    output_names = Counter(
        re.sub(r'[^A-Za-z0-9_-]+', '_', f"{Path(member).stem.split('_', 1)[0]}_{suffix(member)}")
        for member in sounds
    )
    collisions = [name for name, count in output_names.items() if count > 1]
    if collisions:
        raise ValueError(f'Audio members would overwrite one another: {collisions}')
    failures = []
    for idx, member in enumerate(sorted(sounds), 1):
        key = suffix(member)
        match = by_key.get(key, [])
        if len(match) != 1:
            failures.append((member, f'{len(match)} matching MIDI'))
            print('UNMATCHED', member, len(match), flush=True)
            continue
        source = Path(member).stem.split('_', 1)[0]
        stem_base = re.sub(r'[^A-Za-z0-9_-]+', '_', f'{source}_{key}')
        with tempfile.TemporaryDirectory(prefix='guitar-techs-', dir=DATA) as scratch:
            audio = Path(scratch)/Path(member).name
            with z.open(member) as src, audio.open('wb') as dst: shutil.copyfileobj(src, dst)
            for mode in args.modes:
                for preset in args.presets:
                    stem = f'{stem_base}_{mode}_{preset}'
                    frames = results/(stem+'.csv'); scored = results/(stem+'.json')
                    if frames.exists() and scored.exists(): continue
                    run = subprocess.run([str(ROOT/'.build/release/GuitarTunerBenchmark'),str(audio),str(frames),mode,preset])
                    if run.returncode:
                        failures.append((member, f'replay {mode}/{preset} exit {run.returncode}'))
                        continue
                    run = subprocess.run(['python3',str(ROOT/'Scripts/benchmarks/score_pitch.py'),str(args.archive),match[0],str(frames),str(scored)], stdout=subprocess.DEVNULL)
                    if run.returncode: failures.append((member, f'score {mode}/{preset} exit {run.returncode}'))
        print(f'[{idx}/{len(sounds)}] {member}', flush=True)
    print('Unmatched or failed:', failures, flush=True)
    if failures: raise SystemExit(1)
