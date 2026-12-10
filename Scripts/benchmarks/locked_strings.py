#!/usr/bin/env python3
"""Evaluate explicitly locked open strings using each string's own MIDI track.

Only the six open-note events are eligible. Audio may contain decays and MIDI timing
is approximate. The recorded guitar's tuning is not a cent-accurate reference.
"""
from pathlib import Path
import shutil, subprocess, tempfile, zipfile
ROOT=Path(__file__).resolve().parents[2];DATA=ROOT/'data/Guitar-TECHS'
out=DATA/'results/locked_strings';out.mkdir(parents=True,exist_ok=True)
strings=[(0,6,40),(1,5,45),(2,4,50),(3,3,55),(4,2,59),(5,1,64)]
for player in ('P1','P2'):
 archive=DATA/f'{player}_singlenotes.zip'
 with zipfile.ZipFile(archive) as z:
  mid=f'{player}_singlenotes/midi/midi_allsinglenotes.mid'
  for source in ('directinput','micamp','ego','exo'):
   mode='pickup' if source=='directinput' else 'microphone'
   extension='.wav' if source in ('directinput','micamp') else '.mp3'
   name=next(n for n in z.namelist() if Path(n).name==f'{source}_allsinglenotes{extension}')
   with tempfile.TemporaryDirectory(prefix='guitar-lock-',dir=DATA) as tmp:
    audio=Path(tmp)/Path(name).name
    with z.open(name) as r,audio.open('wb') as w:shutil.copyfileobj(r,w)
    for index,track,midi in strings:
     stem=f'{player}_{source}_{mode}_string{index}'
     frames=out/(stem+'.csv');score=out/(stem+'.json')
     subprocess.run([str(ROOT/'.build/release/GuitarTunerBenchmark'),str(audio),str(frames),mode,'standard','4.5',f'lock:{index}'],check=True)
     subprocess.run(['python3',str(ROOT/'Scripts/benchmarks/score_pitch.py'),str(archive),mid,str(frames),str(score),'--only-track',str(track),'--only-midi',str(midi),'--max-after-start','1.2'],stdout=subprocess.DEVNULL,check=True)
     print('complete',stem,flush=True)
