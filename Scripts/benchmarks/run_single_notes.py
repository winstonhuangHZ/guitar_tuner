#!/usr/bin/env python3
"""Benchmark all four recordings from each verified single-notes archive.

Extract one signal at a time; evaluate both instrument modes and both tuning profiles.
Requires the release benchmark and mido==1.3.3 in data/Guitar-TECHS/_deps.
"""
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'data/Guitar-TECHS'
BINARY = ROOT / '.build/release/GuitarTunerBenchmark'
RESULTS = DATA / 'results' / 'single_notes'
RESULTS.mkdir(parents=True, exist_ok=True)
for player in ('P1', 'P2'):
    archive = DATA / (player + '_singlenotes.zip')
    if not archive.is_file(): raise SystemExit(f'Missing verified archive: {archive}')
    with zipfile.ZipFile(archive) as z:
        mids = [name for name in z.namelist() if name.endswith('.mid') and '__MACOSX' not in name]
        signals = [name for name in z.namelist() if name.lower().endswith(('.wav', '.mp3')) and '__MACOSX' not in name]
        if len(mids) != 1 or len(signals) != 4: raise RuntimeError(f'Unexpected members: {mids} {signals}')
        for member in sorted(signals):
            source = Path(member).stem.split('_')[0]
            with tempfile.TemporaryDirectory(prefix='guitar-techs-', dir=DATA) as scratch:
                audio = Path(scratch) / Path(member).name
                with z.open(member) as src, audio.open('wb') as dst: shutil.copyfileobj(src, dst)
                for mode in ('microphone', 'pickup'):
                    for preset in ('standard', 'chromatic'):
                        stem = f'{player}_{source}_{mode}_{preset}'
                        frames = RESULTS / (stem + '.csv')
                        scored = RESULTS / (stem + '.json')
                        if frames.exists() and scored.exists():
                            print('already complete', stem, flush=True); continue
                        subprocess.run([str(BINARY), str(audio), str(frames), mode, preset], check=True)
                        subprocess.run(['python3', str(ROOT/'Scripts/benchmarks/score_pitch.py'), str(archive), mids[0], str(frames), str(scored)], check=True, stdout=subprocess.DEVNULL)
                        print('complete', stem, flush=True)
