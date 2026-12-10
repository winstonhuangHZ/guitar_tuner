# Guitar-TECHS reliability audit — protocol

Status: **offline dataset evaluation complete**. All nine archives passed the published MD5 and ZIP CRC checks. This does not cover live hardware, UI frame pacing or iOS.

## Data provenance and use

Guitar-TECHS v1, Zenodo record [14963133](https://zenodo.org/records/14963133); Pedroza et al., ICASSP 2025, DOI [10.1109/ICASSP49660.2025.10887996](https://doi.org/10.1109/ICASSP49660.2025.10887996), [dataset website](https://guitar-techs.github.io/). Data license: Creative Commons Attribution 4.0. Record metadata and its nine published MD5 digests are pinned in `Scripts/benchmarks/guitar-techs-zenodo-metadata.json`. Archives are placed under `data/Guitar-TECHS/`, excluded from Git because the files are hundreds of MB or more; the downloader verifies size and MD5 before moving a file to its final name. The archive's ZIP CRC is an additional integrity check, not independent proof of provenance.

The dataset authors report up to 100 ms timing misalignment between recorded signals. It has three players but only two recorded the isolated notes, chord, scales and technique material. Different instruments, rooms and recording devices are **confounded by player**; paired channels are not independent performances. It is electric-guitar data, not a representative sample of all instruments, noisy rooms or live capture devices. Actual per-file formats and MIDI metadata must be inspected; do not assume the article's stated 32-bit float / 9600-tick specifications apply to every file. For example, the inspected P1 direct single-note WAV is 48 kHz 24-bit PCM and its MIDI has 960 ticks per quarter.

## Replay path and limitations

`GuitarTunerBenchmark` uses offline `AVAudioEngine` with the app's high-/low-pass `AVAudioUnitEQ` profile, the production pitch detector, adaptive noise estimator, stabilizer, target evaluator, `ChromaAnalyzer` and `ChordDetector`. Its 50 ms analysis cadence is deterministic; it averages all channels like `AudioSampleRingBuffer`. It processes direct input, amplifier microphone, egocentric and exocentric tracks and explicitly records the chosen input and tuning profile. The ring buffer is replayed without contention and the UI, capture hardware, OS microphone DSP, thread scheduling, latency, haptics and feedback audio are not exercised. For chromatic-preset runs, profile/filter selection differs from standard guitar; the output includes both evaluators on the same filtered audio. Early P1/P2 single-note and P3 output was generated before the oversized-write fix, but uses sub-2048-sample writes to a >=65536-sample ring, so that fixed branch is not taken. Subsequent output is generated after the fix.

1. Match MIDI and audio by archive member name. MIDI tracks are parsed with explicit tempo events, preserving individual tracks. Note events under 0.3 seconds or velocity below 20 are excluded; report their count and unmatched events. This is a heuristic and can remove genuine soft notes; results are conditional on the retained labels.
2. For monophonic scoring, admit frames 0.2 s after MIDI onset and 0.2 s before offset, when exactly one retained event is active. Also report a predeclared sensitivity view covering 0.2–1.2 s after onset. Do not call frames after the actual sound has decayed false negatives without separate energy or listening validation. MIDI pitch labels are quantized and are not cent-accurate acoustic truth: `within_50c` is nearest-semitone identity, not tuning precision. Count no-result, raw, held, stabilized and chromatic outputs separately.
3. Compare detected chord **pitch-class sets**, not root-name strings, on frames with at least three concurrent retained MIDI tones, with the same 0.2 s edge margin. Inversions and enharmonic spellings do not change the set. Exclude segments not meeting these constraints, and report missing candidates and low-confidence candidates separately. Overlapping notes in a solo are a stress case, not necessarily an intended chord; MIDI note acquisition and residual audio may differ.
4. MIDI in the inspected bend archive contains note events but no continuous pitch-wheel labels. Its MIDI cannot establish continuous bend cents or dwell time. Evaluate such recordings descriptively; use known synthetic trajectories for absolute bend-state checks and do not label agreement between two pitch trackers as ground truth.
5. Frame counts are not independent trials. Report per-performance/source counts and event summaries; avoid misleading confidence intervals based on treating frames or the four channels as independently sampled players. No causal claim about player, hardware or room is supported.

## Reproduction

```sh
python3 Scripts/benchmarks/fetch-guitar-techs.py  # or fetch_ranges.py for large archives
python3 Scripts/benchmarks/verify_archives.py
python3 -m pip install --target data/Guitar-TECHS/_deps 'mido==1.3.3'
swift build -c release --product GuitarTunerBenchmark
python3 Scripts/benchmarks/run_single_notes.py
python3 Scripts/benchmarks/rescore_single_notes.py
python3 Scripts/benchmarks/run_archive.py data/Guitar-TECHS/P3_music.zip
python3 Scripts/benchmarks/rescore_archive.py data/Guitar-TECHS/P3_music.zip
for player in P1 P2; do
  for category in scales techniques; do
    python3 Scripts/benchmarks/run_archive.py "data/Guitar-TECHS/${player}_${category}.zip"
    python3 Scripts/benchmarks/rescore_archive.py "data/Guitar-TECHS/${player}_${category}.zip"
  done
  python3 Scripts/benchmarks/run_archive.py "data/Guitar-TECHS/${player}_chords.zip" --presets standard chromatic
  python3 Scripts/benchmarks/rescore_archive.py "data/Guitar-TECHS/${player}_chords.zip"
  python3 Scripts/benchmarks/rescore_chords_early.py "data/Guitar-TECHS/${player}_chords.zip"
done
python3 Scripts/benchmarks/locked_strings.py
python3 Scripts/benchmarks/rescore_chords_early.py data/Guitar-TECHS/P2_chords.zip --sources directinput --min-velocity 1
python3 Scripts/benchmarks/gate_sensitivity.py
python3 Scripts/benchmarks/synthetic_stress.py
python3 Scripts/benchmarks/bend_stress.py
python3 Scripts/benchmarks/noise_stress.py
python3 Scripts/benchmarks/test_scoring.py
python3 Scripts/benchmarks/summarize.py
swift run GuitarTunerChecks
./Scripts/verify-audio-callbacks.sh
```

When comparing a modified detector without overwriting the baseline, pass a separate
result directory and aggregate both runs:

```sh
python3 Scripts/benchmarks/run_archive.py data/Guitar-TECHS/P1_chords.zip \
  --results-dir data/Guitar-TECHS/results/fixes-2026-12-10/P1_chords
python3 Scripts/benchmarks/rescore_chords_early.py data/Guitar-TECHS/P1_chords.zip \
  --results-dir data/Guitar-TECHS/results/fixes-2026-12-10/P1_chords
python3 Scripts/benchmarks/compare_chord_results.py \
  data/Guitar-TECHS/results/P1_chords \
  data/Guitar-TECHS/results/fixes-2026-12-10/P1_chords \
  --output reports/guitar-techs/fixes-2026-12-10-P1-chords.csv
```

The early chord sensitivity analysis restricts each retained MIDI note to 0.2–1.2 s after its onset; staggered note onsets can shorten the overlapping window. The additional P2 direct-input run lowers the velocity threshold from 20 to 1, which may include spurious MIDI notes, to show how this label-filtering choice changes the results.

The synthetic scripts additionally require NumPy and SciPy. `run_archive.py` accepts `--sources directinput`, `micamp`, `ego`, or `exo` to shard non-overlapping work and supports the other archive categories when filenames pair unambiguously; it logs and fails on unmatched items rather than silently excluding them. `score_pitch.py` supports `--max-after-start 1.2` for onset-window sensitivity and `--midi-offset-seconds` for alignment sensitivity. Raw replay tables and per-event records are in the ignored data directory; checked-in summaries are derived outputs. When reproducing after modifying a replay binary, remove or relocate prior generated results first: `run_archive.py` and `run_single_notes.py` currently skip already existing output pairs. Never delete original archives when refreshing results.

## Controlled stress tests

`synthetic_stress.py` fixes the random seed per case, varies input mode, sample rate (44.1/48 kHz), eight MIDI pitches, four input SNRs (−5/0/10/20 dB) and two second-harmonic strengths; 256 cases. These are stationary, synthetic, fixed-level tones with Gaussian noise, not guitar data. `noise_stress.py` uses silence, white noise and a fixed 100/200 Hz hum at controlled input levels and five gate settings (using the same seeded noise for gate comparisons); these are not recordings of real rooms. `bend_stress.py` uses a known-frequency continuous waveform, automatically locks a stable beginning, and varies mode, pitch, interval, noise and hold/pass/overshoot trajectory. Auto-lock timing in this test is not a substitute for a human's actual interaction. Both synthetic generators use NumPy and SciPy; no inferred true cents are asserted from recorded MIDI labels.
