#!/usr/bin/env python3
"""Replay six real Guitar-TECHS P1 DI plucks through the microphone EQ and live tracker.

Requires ffmpeg and the release GuitarTunerBenchmark. Pass the extracted
directinput_allsinglenotes.wav. Synthetic quiet room noise pads the real recordings.
"""
import argparse
import csv
import io
import math
import os
from pathlib import Path
import random
import struct
import subprocess
import tempfile
import wave


# Local starts (seconds), nominal MIDI pitch, and a section length before the next pluck.
STRINGS = [("E2", 0, 40, 0.75), ("A2", 19.90, 45, 1.4),
           ("D3", 39.95, 50, 1.55), ("G3", 131.90, 55, 2.7),
           ("B3", 147.90, 59, 1.65), ("E4", 239.90, 64, 1.95)]
RATE = 48000
LEAD = 1.5


def run(binary, corpus, directory, target, gain_db):
    name, start, midi, length = target
    pcm = subprocess.check_output([
        "ffmpeg", "-nostdin", "-loglevel", "error", "-ss", str(start), "-t", str(length),
        "-i", str(corpus), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "pipe:1",
    ])
    rng = random.Random(midi)
    room = lambda: rng.uniform(-0.000031, 0.000031)
    gain = 10 ** (gain_db / 20)
    data = [room() for _ in range(round(RATE * LEAD))]
    data.extend(sample[0] * gain + room() for sample in struct.iter_unpack("<f", pcm))
    data.extend(room() for _ in range(RATE))
    wav = directory / f"{name}.wav"
    with wave.open(str(wav), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(struct.pack(f"<{len(data)}h", *(
            round(max(-1, min(0.999, x)) * 32768) for x in data
        )))
    results = []
    expected_hz = 440 * 2 ** ((midi - 69) / 12)
    for baseline in (True, False):
        out = directory / f"{name}.csv"
        environment = dict(os.environ, GUITAR_TUNER_BENCHMARK_BASELINE="1" if baseline else "0")
        subprocess.run([str(binary), str(wav), str(out), "microphone", "standard"],
                       env=environment, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        rows = list(csv.DictReader(io.StringIO(out.read_text())))
        live = [r for r in rows if r["stable_hz"] and r["held"] == "0"]
        correct = [
            r for r in live if LEAD <= float(r["time"]) <= LEAD + length + 0.1
            and abs(1200 * math.log2(float(r["stable_hz"]) / expected_hz)) <= 45
        ]
        false_silence = [r for r in live if float(r["time"]) < LEAD
                         or float(r["time"]) > LEAD + length + 0.12]
        results.append((len(correct), len(false_silence)))
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("recording", type=Path)
    parser.add_argument("--binary", type=Path, default=Path(".build/release/GuitarTunerBenchmark"))
    parser.add_argument("--gain-db", type=float, default=-40)
    args = parser.parse_args()
    success = True
    with tempfile.TemporaryDirectory(prefix="quiet-guitar-") as tmp:
        print("string,baseline_live,calibrated_live,baseline_silence_false,calibrated_silence_false")
        for target in STRINGS:
            old, new = run(args.binary.resolve(), args.recording, Path(tmp), target, args.gain_db)
            print(f"{target[0]},{old[0]},{new[0]},{old[1]},{new[1]}", flush=True)
            success &= new[0] >= max(old[0], 4) and new[1] == 0
    return int(not success)


if __name__ == "__main__":
    raise SystemExit(main())
