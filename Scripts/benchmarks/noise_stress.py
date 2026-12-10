#!/usr/bin/env python3
"""False candidate rates for deterministic synthetic noise-only input.

These are not recorded rooms or speech. dBFS is input RMS before app filtering; signals
are 2 seconds long, so the adaptive floor has limited time to learn the background.
"""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import csv, hashlib, itertools, subprocess, tempfile
import numpy as np
from scipy.io import wavfile
ROOT=Path(__file__).resolve().parents[2]; OUT=ROOT/'data/Guitar-TECHS/noise_synthetic.csv'
cases=list(itertools.product(('microphone','pickup'),('silence','white','hum','hum_white'),(-60,-45,-30),range(3),(2.0,3.0,4.5,6.0,8.0)))
def run(case):
    mode,kind,db,trial,gate=case; rate=48000
    rng=np.random.default_rng(int.from_bytes(hashlib.sha256(repr(case[:-1]).encode()).digest()[:8],'little'))
    t=np.arange(rate*2)/rate
    white=rng.standard_normal(t.size)
    hum=np.sin(2*np.pi*100*t)+.3*np.sin(2*np.pi*200*t)
    wave={'silence':np.zeros_like(t),'white':white,'hum':hum,'hum_white':white+hum}[kind]
    rms=np.sqrt(np.mean(wave**2))
    if rms>0: wave=wave/rms*10**(db/20)
    with tempfile.TemporaryDirectory(prefix='guitar-noise-') as tmp:
        wav=Path(tmp)/'noise.wav'; output=Path(tmp)/'out.csv'; wavfile.write(wav,rate,wave.astype(np.float32))
        result=subprocess.run([str(ROOT/'.build/release/GuitarTunerBenchmark'),str(wav),str(output),mode,'standard',str(gate)],capture_output=True,text=True)
        if result.returncode: return (*case,0,0,0,0,0,result.stderr[-300:])
        with output.open() as f: rows=[r for r in csv.DictReader(f) if float(r['time'])>=.5]
        chord=[r for r in rows if r['chord_analyzed']=='1']
        return (*case,len(rows),sum(bool(r['raw_hz']) for r in rows),sum(r['held']=='1' for r in rows),sum(bool(r['chord_root']) for r in chord),sum(bool(r['chord_root']) and float(r['chord_confidence'])>=.5 for r in chord),'')
with OUT.open('w',newline='') as f, ThreadPoolExecutor(max_workers=3) as pool:
    w=csv.writer(f);w.writerow(['mode','noise','input_rms_dbfs','trial','gate','frames','raw_pitch_frames','held_frames','chord_candidates','confident_chords','error'])
    for i,future in enumerate(as_completed([pool.submit(run,c) for c in cases]),1):
        w.writerow(future.result());f.flush()
        if i%24==0: print(f'{i}/{len(cases)}',flush=True)
print('saved',OUT)
