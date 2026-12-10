#!/usr/bin/env python3
"""Exercise the full offline DSP and bend state machine on known pitch trajectories.

Synthetic mono signals, 48 kHz; initial note steady for 0.9 s. Results are not
claims about real guitar bends. The simulated user locks at the first stable opportunity
at or after 0.55 s; a live user may lock at a different time.
"""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import csv, hashlib, itertools, math, subprocess, tempfile
import numpy as np
from scipy.io import wavfile

ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'data/Guitar-TECHS/bend_synthetic.csv'
cases=list(itertools.product(('microphone','pickup'),(45,55,64,76),(100,200,300),(0,10,30),('hold','pass','overshoot')))

def run(case):
    mode,midi,target,snr,kind=case; sr=48000; duration=3.8
    t=np.arange(int(sr*duration))/sr
    peak=target+(40 if kind=='overshoot' else 0)
    # pass has no plateau; other variants hold 0.8 seconds before release.
    if kind=='pass':
        cents=np.interp(t,[0,.9,1.8,2.7,3.8],[0,0,peak,0,0])
    else:
        cents=np.interp(t,[0,.9,1.8,2.6,3.5,3.8],[0,0,peak,peak,0,0])
    frequency=440*2**((midi-69)/12)*2**(cents/1200)
    phase=2*np.pi*np.cumsum(frequency)/sr
    clean=np.sin(phase)+.4*np.sin(phase*2+.3)
    clean*=.12/np.sqrt(np.mean(clean**2))
    seed=int.from_bytes(hashlib.sha256(repr(case).encode()).digest()[:8],'little')
    noise=np.random.default_rng(seed).standard_normal(t.size)
    noise*=np.sqrt(np.mean(clean**2))/10**(snr/20)/np.sqrt(np.mean(noise**2))
    with tempfile.TemporaryDirectory(prefix='bend-stress-') as tmp:
        wav=Path(tmp)/'signal.wav'; out=Path(tmp)/'out.csv'; wavfile.write(wav,sr,(clean+noise).astype(np.float32))
        cmd=[str(ROOT/'.build/release/GuitarTunerBenchmark'),str(wav),str(out),mode,'standard','4.5','bend',str(target)]
        result=subprocess.run(cmd,capture_output=True,text=True)
        if result.returncode: return (*case,0,0,0,'','',result.stderr[-300:])
        rows=list(csv.DictReader(out.open()))
        locked=any(r['bend_phase'] in ('bending','holding','releasing','completed') for r in rows)
        held=any(r['bend_reached']=='1' for r in rows)
        complete=any(r['bend_phase']=='completed' for r in rows)
        stable=[r for r in rows if 2.1 <= float(r['time']) <= 2.5 and r['bend_cents']]
        errors=[float(r['bend_cents'])-peak for r in stable] if kind!='pass' else []
        med=float(np.median(np.abs(errors))) if errors else ''
        final=rows[-1]
        return (*case,int(locked),int(held),int(complete),med,final['bend_peak'],'')

with OUT.open('w',newline='') as f, ThreadPoolExecutor(max_workers=3) as pool:
    w=csv.writer(f);w.writerow(['mode','midi','target_cents','snr_db','trajectory','locked','reached','completed','plateau_median_abs_error','reported_peak','error'])
    futures=[pool.submit(run,c) for c in cases]
    for i,future in enumerate(as_completed(futures),1):
        w.writerow(future.result());f.flush()
        if i%24==0: print(f'{i}/{len(cases)}',flush=True)
print('saved',OUT)
