#!/usr/bin/env python3
"""Rescore completed replay CSVs against their archive MIDI; leave original audio intact."""
import argparse
from pathlib import Path
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT/'data/Guitar-TECHS'
p=argparse.ArgumentParser(); p.add_argument('archive', type=Path)
p.add_argument('--sources', nargs='+', choices=['directinput','micamp','ego','exo'])
a=p.parse_args()
with zipfile.ZipFile(a.archive) as z:
    midi={}
    for name in z.namelist():
        if name.lower().endswith('.mid') and '__MACOSX' not in name:
            key=Path(name).stem.split('_',1)[-1].lower()
            midi.setdefault(key,[]).append(name)
    frames=sorted((DATA/'results'/a.archive.stem).glob('*.csv'))
    if a.sources:
        frames = [path for path in frames if path.stem.split('_', 1)[0] in a.sources]
    for n,path in enumerate(frames,1):
        core=path.stem.rsplit('_',2)[0]
        key=core.split('_',1)[-1].lower()
        options=midi.get(key,[])
        if len(options)!=1: raise ValueError(f'{path}: {len(options)} matching MIDI')
        for script,extension in [('score_pitch.py','.json'),('score_chords.py','.chords.json')]:
            subprocess.run(['python3',str(ROOT/'Scripts/benchmarks'/script),str(a.archive),options[0],str(path),str(path.with_suffix(extension))],check=True,stdout=subprocess.DEVNULL)
        if n%20==0 or n==len(frames): print(f'scored {n}/{len(frames)}',flush=True)
