#!/usr/bin/env python3
"""Recompute complete, early-window and ±100ms single-note scoring from existing replays."""
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[2]; DATA=ROOT/'data/Guitar-TECHS'
files=sorted((DATA/'results/single_notes').glob('*.csv'))
alignment=DATA/'results/alignment_sensitivity';alignment.mkdir(parents=True,exist_ok=True)
for i,path in enumerate(files,1):
    parts=path.stem.split('_')
    if len(parts)!=4: raise ValueError(f'Unexpected name {path.name}')
    player,source,mode,preset=parts
    archive=DATA/f'{player}_singlenotes.zip'; midi=f'{player}_singlenotes/midi/midi_allsinglenotes.mid'
    def run(output,*options):
        subprocess.run(['python3',str(ROOT/'Scripts/benchmarks/score_pitch.py'),str(archive),midi,str(path),str(output),*options],stdout=subprocess.DEVNULL,check=True)
    run(path.with_suffix('.json'))
    run(path.with_suffix('.early.json'),'--max-after-start','1.2')
    expected_mode='pickup' if source=='directinput' else 'microphone'
    if mode==expected_mode and preset=='standard':
        for shift in (-.1,0.,.1):
            run(alignment/f'{path.stem}_{shift:+.1f}.json','--max-after-start','1.2','--midi-offset-seconds',str(shift))
    if i%8==0 or i==len(files): print(f'scored {i}/{len(files)}',flush=True)
if len(files)!=32: raise SystemExit(f'Expected 32 single-note replays; found {len(files)}')
