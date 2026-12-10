# Guitar-TECHS reliability audit — working findings

**Status: offline dataset evaluation complete; live hardware and UI profiling remain outside its coverage.** See [PROTOCOL.md](PROTOCOL.md) for scope, attribution, exact definitions, commands and limitations. This is an audit of the software at repository baseline `b6c6344`, plus the oversized-buffer and bass-weight bounds fixes made during this audit. It is not a certification or a representative population study.

## Integrity and existing checks

All nine Guitar-TECHS ZIP archives were verified against the Zenodo record's published MD5 and passed ZIP CRC. The 10,690 pre-existing Swift checks and the existing audio callback code-generation check passed. After the fixes and new concurrent ring check, 10,700 checks also passed under Thread Sanitizer with no reported races during that test run. These checks do not exercise an actual microphone or the full UI and do not prove absence of races in untested execution paths.

**Confirmed memory-safety defect, fixed during this audit.** With a ring capacity of 1,024 floats and a 4,096-float input block, the pre-fix `AudioSampleRingBuffer.append` copied 3,072 floats past the first segment into an array of capacity 1,024. AddressSanitizer reported a heap-buffer-overflow with a 12,288-byte out-of-bounds write. The normal app uses a much larger ring and requests 2,048-sample input blocks, so this is not evidence that ordinary capture triggers the defect. The public API nevertheless accepted the oversized buffer. The implementation now retains the newest capacity-sized suffix without allocating, and regression checks cover an oversized write from a nonzero write index and a subsequent write. The same ASan probe passed after the fix; the subsequent full suite passed 10,700 checks, including a 12,000-write / 12,000-read concurrent ordering stress check. Probe source: `Scripts/benchmarks/ring-overflow-probe.swift`. Reproduce on macOS with `swiftc -sanitize=address Sources/GuitarTunerKit/Audio/AudioSampleRingBuffer.swift Scripts/benchmarks/ring-overflow-probe.swift -o /tmp/guitar-ring-probe && ASAN_OPTIONS=detect_leaks=0 /tmp/guitar-ring-probe`.

**Confirmed bounds defect, fixed during this audit.** Calling the public `ChromaProfile.bassWeight` with an empty `noteStrengths` array or a limit below `firstMIDINote` constructed an invalid closed range and terminated the process. A deliberately isolated pre-fix check produced `Fatal error: Range requires lowerBound <= upperBound`. The current chord detector does not call this method, so this is not evidence of an ordinary chord-page crash. The revised iteration safely returns zero for empty or out-of-range inputs and avoids index addition overflow. Four focused checks were added; the subsequent full suite passes 10,700 checks.

## Single notes: early-window sensitivity

The table uses 0.2–1.2 seconds after annotated onset, retaining eligible frames with exactly one labeled note. “Correct” means a raw frequency within 50 cents of the MIDI note's equal-tempered pitch; it is a semitone-identification measure, **not** evidence of 1–5 cent tuner accuracy. Frames with no detected raw frequency count in the denominator. “Precision among detections” excludes missing raw readings and is not an independent-trial confidence interval. Direct input uses pickup mode; the other three sources use microphone mode. Detailed counts, both input modes, both profiles and the full MIDI-note interiors are in [single-notes.csv](single-notes.csv).

| Player | Source | Eligible frames | Raw correct / eligible | Raw correct / detected |
|---|---|---:|---:|---:|
| P1 | Direct input | 2,733 | 85.0% | 99.5% |
| P1 | Amplifier microphone | 2,733 | 93.2% | 99.0% |
| P1 | Head-mounted microphone | 2,733 | 52.4% | 95.5% |
| P1 | Front microphone | 2,733 | 67.9% | 96.0% |
| P2 | Direct input | 2,684 | 87.0% | 100.0% |
| P2 | Amplifier microphone | 2,684 | 95.4% | 100.0% |
| P2 | Head-mounted microphone | 2,684 | 86.4% | 99.1% |
| P2 | Front microphone | 2,684 | 79.9% | 96.7% |

These denominators contain correlated frames from the same recording, and players differ in equipment/room. In P1, the entire annotated note interior has a much lower raw-detection rate than the early window (e.g. 43.5% direct input), often after notes have decayed. The stabilizer intentionally holds its last reading for up to 1.5 s, so a correct held display must not be mistaken for fresh detected audio. MIDI note-off time is not acoustic audibility ground truth; analyze signal level or listen before calling every later missing frame a failure.

In the inspected P1 single-note MIDI, there are 142 note-on/off events; the 0.3 s / velocity-20 filter retains 138, but one retained event has no frame after the two 0.2 s edge exclusions. P2 has 137 parsed events, 134 retained with this rule; verify any discrepancy against the authors' nominal 138-note description rather than treating the nominal count as a file-level guarantee.

## Locked open-string checks

The benchmark also replayed the eight single-note recordings with each of the six standard strings explicitly locked (48 replay configurations), scoring only that string's annotated open note during the 0.2–1.2 s onset window. This is a narrow check, not a test of all fretted notes or all real tuning conditions. The P1 MIDI provides six eligible open-string events; in P2 the low E event fails the velocity-20 filter and the D-string open note is absent from the MIDI, leaving four eligible events per source. The detailed results are in [locked-strings.csv](locked-strings.csv).

For P1's head-mounted recording, 53 of 121 eligible frames had a correct fresh raw pitch; 59 frames were held and 11 used harmonic folding. The display's target deviation was within 50 cents on all 121 frames, but this includes held readings and folded harmonics, so it must not be interpreted as 121 independent fresh measurements. In the other P1 sources, 105–115 of 121 frames had correct raw pitch. These small single-event samples and the MIDI timing uncertainty limit generalization.

## Scale recordings

Both players' 12 major-scale recordings have been replayed across four audio sources and both input modes (192 audio/profile replays). Using the same 0.2 s MIDI-edge exclusions, the appropriate input mode and standard-guitar profile produced these frame-level nearest-semitone results:

| Player | Source | Eligible single-note frames | Raw correct / eligible |
|---|---|---:|---:|
| P1 | Direct input | 3,361 | 97.6% |
| P1 | Amplifier microphone | 3,361 | 99.1% |
| P1 | Head-mounted microphone | 3,361 | 63.6% |
| P1 | Front microphone | 3,361 | 81.8% |
| P2 | Direct input | 6,915 | 89.4% |
| P2 | Amplifier microphone | 6,915 | 94.5% |
| P2 | Head-mounted microphone | 6,915 | 85.0% |
| P2 | Front microphone | 6,915 | 90.6% |

The strict edge margins discard many short notes, and the number of scoreable frames differs substantially between players. This is a conditional subset rather than accuracy over every played scale note. It does not estimate onset response or a player's chance of success. Per-key and alternate-mode counts are in [archive-summary.csv](archive-summary.csv). The model can emit held readings; this table counts only raw detections as correct.

## Noise rejection sensitivity

Same recordings and same 0.2–1.2 s window; the only intended variation is the adaptive gate multiplier. For P1 head-mounted audio, raw-correct/eligible falls from 79.3% at multiplier 2.0 to 52.4% at 4.5, while precision among detected frames changes from 95.3% to 95.5%. For P1 front-mic audio the same change moves raw-correct/eligible from 87.4% to 67.9%, while precision among detections rises from 93.3% to 96.0%. See [gate-sensitivity.csv](gate-sensitivity.csv) for all four recordings and five settings. This demonstrates a coverage/precision trade-off on these recordings, not an optimal default across rooms. It supports exposing and explaining the existing adjustment and motivates separate background-noise / false-alarm testing before changing the default.

## Annotation timing sensitivity

The dataset provider notes that channels can differ by up to 100 ms. Re-scoring identical early-window frames after shifting MIDI by −0.1, 0, and +0.1 s gives P1 egocentric raw-correct/eligible rates of 60.5%, 52.4%, and 44.7%, respectively; P2 egocentric gives 88.4%, 86.4%, and 84.2%. These changes combine label alignment with the altered position of the 0.2–1.2 s evaluation window relative to a decaying note. They do not estimate the actual unknown alignment or justify choosing whichever shift gives the best score. See [alignment-sensitivity.csv](alignment-sensitivity.csv).

## Single-note chord false candidates

For P1 front-mic recording in microphone/standard mode, the analyzer produced a chord candidate on 2,054 / 3,983 evaluated single-note frames (51.6%), but only 7 of the 3,983 frames had a candidate with confidence at least 0.5. This is a **candidate rate**, not a measured rate of confident false alarms: musical tails, room sounds, timing and incomplete annotations may contribute. A focused rerun recorded each candidate's internal template score: 2,028 of P1's 2,054 candidates and 3,068 of P2's 3,114 candidates on their front-mic single-note frames scored below the configured 0.6 minimum. `ChordDetector.detect` nevertheless returns candidates when its best score is below `minimumScore`, despite the property's documented contract that nothing should be reported; the chord UI then displays `best` even with 0% confidence. This is a confirmed contract/UI-behavior issue, independent of whether every MIDI frame is acoustically monophonic. The dedicated chord recordings below quantify part of the resulting trade-off.

## Controlled synthetic stress

The stationary-tone matrix contains 256 deterministic parameter combinations, with 0 process failures. At input SNR −5 dB, correct raw pitch identity across its evaluated frames was 94.6% in microphone mode and 77.6% in pickup mode; at 0 dB it was 100% and 88.2%, respectively. These are aggregates over eight pitches, two sample rates and two harmonic ratios, not real-guitar accuracy estimates; see [synthetic-summary.csv](synthetic-summary.csv). The filter, source spectrum and noise are controlled assumptions. Different randomly drawn noise realizations, real room conditions and signal levels could change the result.

A separate 216-case synthetic bend matrix covered four starting pitches, three intervals, three noise levels, two input modes and three idealized trajectories. All 72 target-hold cases reached the threshold; none of the 72 pass-through or 72 40-cent-overshoot cases did, and all reached the completed state in this particular matrix. These results validate only these exact generated signals and the simulated auto-lock policy, not real bending accuracy. MIDI for the inspected P1 bend recording contains no continuous pitch-wheel events, so it cannot serve as cent-accurate bend ground truth.

## Noise-only negative controls

In 360 generated two-second noise-only cases (two input modes, silence/white noise/100 Hz hum/hum plus white noise, three input RMS levels, three seeds and five gate multipliers), no process failed. The following counts use the default 4.5 multiplier, i.e. 72 cases. Digital silence and white noise produced no raw pitch detections over the evaluated frames in this set. A stationary 100 Hz hum at −45 or −30 dBFS before filtering produced a raw pitch on 93/93 evaluated frames per mode and level; at −60 dBFS it produced none. The 100 Hz signal is genuinely periodic, so an audio-only pitch tracker has no generic guarantee of distinguishing it from an instrument; this result motivates testing hum rejection and user feedback, not an unvalidated notch filter that could remove guitar fundamentals. Strong white noise at −30 dBFS produced a chord candidate in each of the 45 evaluated chord frames per mode; none passed the detector's 0.5 confidence threshold. See [noise-summary.csv](noise-summary.csv). Real mains hum, speech, room reverberation and longer noise adaptation need separate recorded tests.

## Offline processing time

On this Intel Core i7-9750H macOS 15.7.9 machine, while other download/test jobs were active, two front-mic single-note replays were instrumented with `DispatchTime`. The production pitch analysis plus stabilization/evaluation had p99 0.244 ms (P1) and 0.271 ms (P2); the separately measured chroma/chord step had p99 0.402 ms and 0.422 ms. No measured component exceeded 50 ms in these runs; see [processing-time.csv](processing-time.csv). These are offline component timings from roughly 11,000 pitch frames and 5,500 chord frames per recording. They exclude file decoding, EQ rendering, audio capture, queue delays, output formatting, UI layout and drawing. They cannot explain or rule out the reported real-time dynamic-bar UI stutter.

## Current limitations and next work

- All nine archives passed the published MD5 and ZIP CRC checks. All matched chord recordings were replayed and scored; see the dedicated chord results below.
- P3 music has been replayed in four capture perspectives and two modes (96 runs); overlapping-note output is an exploratory stress test, not a dedicated chord-recognition benchmark. See [music-excerpts.csv](music-excerpts.csv).
- Offline replay excludes live capture permissions, sample dropouts/ring lock contention, Bluetooth and aggregate devices, output feedback, UI animation, device lifecycle, screen accessibility, and iOS; do not infer those are reliable from offline results. This machine has Command Line Tools rather than a full Xcode installation.
- No per-frame physical ground truth exists here for exact cents during bends, vibrato, pitch drift or the actual acoustic end of a note. Higher-resolution labeled calibration recordings, repeated performances, real noise/background segments and live device tests are needed.
- The multichannel audio callback grows `downmixScratch` on the audio thread if an input block exceeds 4,096 frames, despite the no-allocation comment. The app requests 2,048 frames, but hardware may deliver different sizes; this edge path needs a bounded, allocation-free design and a device test. The offline replay does not establish that it occurs in normal capture.
- Swift 6 compilation emitted warnings around CoreAudio `CFString?` output pointers in `AudioInputDevice.swift`; this is a code-review target, not a demonstrated runtime failure.

## Live UI update scope

The chord-practice page formerly read the 10 Hz chroma/detection and 20 Hz tuner reading in the parent view; this could invalidate the whole page and recompute chord fingering when the bars changed. The live chord card and the reading observer now subscribe independently. The macOS tuner similarly confines live readings to its gauge/string panel, instead of making its settings form part of the same parent dependency. The metronome’s 30 Hz animation timeline is also paused while it is stopped. `swift build`, the release macOS app bundle build, and the 10,700-check suite pass after these changes. These are source-level reductions in update scope, not a measured frame-rate improvement: the available developer directory is Command Line Tools, and `xctrace` requires full Xcode. A live microphone, display frame pacing, GPU rendering, and Instruments SwiftUI body-update counts still need verification on the target machine.

## Dedicated chord recordings

Both chord archives contain 28 MIDI files and 112 matched audio files each (four source channels), with no duplicate output names or unmatched recordings. All 224 audio files were replayed under both input modes and both tuning profiles (896 replays); all 896 full-window chord score files and 224 appropriate-input-mode early-window score files were present and parsed successfully. [archive-summary.csv](archive-summary.csv) contains the complete per-file configurations; [chord-early.csv](chord-early.csv) and [chord-overview.csv](chord-overview.csv) provide the 0.2–1.2 s sensitivity view. These counts are correlated frames, not independent playing attempts.

In the early window, a best candidate whose pitch-class set exactly equaled the retained MIDI set appeared in 3,485/9,559 (36.5%) eligible P1 direct-input frames and 1,251/9,540 (13.1%) eligible P2 direct-input frames, using pickup mode. For microphone sources the corresponding P1 rates were 43.1% amplifier, 28.1% head-mounted and 28.0% front; P2 rates were 24.6%, 15.9% and 18.7%. These include frames with no candidate in the denominator. Retained MIDI classes can be incomplete because of per-note onset/offset margins and velocity filtering; a match does not prove the root, inversion or perceived chord name. This is evidence for further investigation of chord matching, not an event-level success rate or a general estimate across guitars.

P2 direct input rescored with minimum MIDI velocity 1 rather than 20 produced 1,361 exact matches among 9,745 early-window frames rather than 1,251/9,540; lower-velocity events can also include spurious annotations. The comparison changes both labels and denominator and is not a claim that either threshold is ground truth.

The documented 0.6 candidate-score cutoff presents a real trade-off. In P1 front-microphone early frames it would reduce candidates from 8,458 to 6,944, but would also reduce exact-set matches from 2,673 to 2,362. Single-note and noise controls show why blindly displaying a zero-confidence candidate can mislead; the chord data show why silently rejecting every low-scoring candidate also loses matches. We retained detector behavior rather than selecting an unvalidated threshold from the test data.
