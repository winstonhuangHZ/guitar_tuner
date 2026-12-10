#!/usr/bin/env python3
"""Compare gate settings on identical egocentric and exocentric recordings."""
from pathlib import Path
import shutil, subprocess, tempfile, zipfile

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT/'data/Guitar-TECHS'
out = DATA/'results/gate_sensitivity'; out.mkdir(parents=True, exist_ok=True)
for player in ('P1','P2'):
    archive=DATA/f'{player}_singlenotes.zip'
    with zipfile.ZipFile(archive) as z:
        mid=next(n for n in z.namelist() if n.endswith('.mid') and '__MACOSX' not in n)
        for source in ('ego','exo'):
            name=next(n for n in z.namelist() if Path(n).name==f'{source}_allsinglenotes.mp3')
            with tempfile.TemporaryDirectory(prefix='guitar-gate-',dir=DATA) as tmp:
                audio=Path(tmp)/Path(name).name
                with z.open(name) as r, audio.open('wb') as w: shutil.copyfileobj(r,w)
                for gate in (2.0,3.0,4.5,6.0,8.0):
                    stem=f'{player}_{source}_gate{gate:.1f}'
                    frames=out/(stem+'.csv'); score=out/(stem+'.early.json')
                    subprocess.run([str(ROOT/'.build/release/GuitarTunerBenchmark'),str(audio),str(frames),'microphone','standard',str(gate)],check=True)
                    subprocess.run(['python3',str(ROOT/'Scripts/benchmarks/score_pitch.py'),str(archive),mid,str(frames),str(score),'--max-after-start','1.2'],check=True,stdout=subprocess.DEVNULL)
                    print('complete',stem,flush=True)
