#!/usr/bin/env python3
"""Deterministic stress matrix through the actual offline Swift replay executable.

Needs numpy/scipy. Results are generated inside the ignored data directory. SNR is
measured against the clean waveform RMS before filtering. Pure synthetic tones are a
controlled stress test, not a substitute for real guitar recordings.
"""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import csv
import hashlib
import itertools
import math
import subprocess
import tempfile

import numpy as np
from scipy.io import wavfile

ROOT = Path(__file__).resolve().parents[2]
BINARY = ROOT / '.build/release/GuitarTunerBenchmark'
OUTPUT = ROOT / 'data/Guitar-TECHS/synthetic_stress.csv'
CASES = list(itertools.product(('microphone', 'pickup'), (44100, 48000),
    (40, 45, 50, 55, 59, 64, 76, 84), (-5, 0, 10, 20), (0.4, 2.5)))

def run_case(case):
    mode, rate, midi, snr, harmonic = case
    seed = int.from_bytes(hashlib.sha256(repr(case).encode()).digest()[:8], 'little')
    rng = np.random.default_rng(seed)
    seconds = 1.2
    t = np.arange(round(rate * seconds)) / rate
    hz = 440.0 * 2 ** ((midi - 69) / 12)
    clean = np.sin(2 * np.pi * hz * t) + harmonic * np.sin(4 * np.pi * hz * t + 0.31)
    clean *= 0.12 / np.sqrt(np.mean(clean ** 2))
    noise = rng.standard_normal(len(t))
    noise *= np.sqrt(np.mean(clean ** 2)) / (10 ** (snr / 20)) / np.sqrt(np.mean(noise ** 2))
    signal = (clean + noise).astype(np.float32)
    with tempfile.TemporaryDirectory(prefix='guitar-stress-') as tmp:
        wav = Path(tmp) / 'input.wav'; out = Path(tmp) / 'result.csv'
        wavfile.write(wav, rate, signal)
        completed = subprocess.run([str(BINARY), str(wav), str(out), mode], capture_output=True, text=True)
        if completed.returncode:
            return (*case, 0, 0, 0, 0, '', completed.stderr[-500:])
        with out.open() as f: rows = [row for row in csv.DictReader(f) if float(row['time']) >= 0.3]
        measured = [float(r['raw_hz']) for r in rows if r['raw_hz']]
        errors = [1200 * math.log2(value / hz) for value in measured]
        correct = sum(abs(value) <= 50 for value in errors)
        octaves = sum(abs(abs(value) - 1200) <= 50 for value in errors)
        median = float(np.median(np.abs(errors))) if errors else ''
        return (*case, len(rows), len(measured), correct, octaves, median, '')

OUTPUT.parent.mkdir(parents=True, exist_ok=True)
with ThreadPoolExecutor(max_workers=3) as pool, OUTPUT.open('w', newline='') as f:
    writer = csv.writer(f)
    writer.writerow(['mode','sample_rate','midi','snr_db','second_harmonic_ratio','frames','detected','within_50c','octave_errors','median_abs_error_cents','error'])
    futures = [pool.submit(run_case, case) for case in CASES]
    for i, future in enumerate(as_completed(futures), 1):
        writer.writerow(future.result()); f.flush()
        if i % 32 == 0: print(f'completed {i}/{len(CASES)}', flush=True)
print('Saved', OUTPUT)
