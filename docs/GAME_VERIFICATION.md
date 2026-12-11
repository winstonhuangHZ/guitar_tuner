# Game and practice verification

The interaction spec governs the three games. The game design document governs the remaining exercises. Linux checks cover scoring, question generation and data models. Source parsing does not exercise SwiftUI or native audio.

| Activity | Check before accepting |
| --- | --- |
| Hub and Time Attack | Open Games from the Mac sidebar and iOS Practice. Check Quick Play, actual pack counts, each duration, 1–4 and touch, immediate advancement, Pause, Quit and Play again. The fixed Am → D → E check must show score 20 and streak 2. |
| Fretboard Hunt | In Standard E at capo 0 and frets 0–5, find all four A positions in any order. Repeat a hit, miss, use a hint, and try Name a Position. Change fret bounds, strings, pitch classes, octave and markers. Check the timed expiry and an empty filter. |
| Pitch Challenge | Replay a pair and confirm equal duration and level with a short gap. Try fixed and adaptive modes, skip, pause, exit during replay and check the results. Verify another listening activity cannot be interrupted by replay. |
| Chord Quiz, Chord Memory, Build the Chord | Mix naming and shape questions. In Memory, try Ready and a hint and distinguish assisted from independent results. Review alternate voicings. Build the exact pitch-class set and inspect missing or extra notes. |
| Play the Chord, Chord Switching | Play one selected chord, then a selected cycle. Verify capo sounding names, reference playback isolation, fresh evidence after muting, and no confidence penalty for silence. Tempo timing requires calibrated onset and device latency. |
| Interval, Chord Quality, Scale, Relative Pitch, Progression | Play and replay each activity. Check interval directions, chord root context, complete scale playback, tonic context and template-specific chord lengths. |
| Rhythm Listening, Pitch Matching | Hear grouped beats and tap back a pattern with a rest. Check playable pitch ranges, tolerance, silence and audio ownership. Keep microphone rhythm scoring gated on calibration. |
| Review and history | Compare Balanced, Explore and Smart Review. A retry needs three intervening questions where the queue permits. Confirm all three games and learning results appear in Practice Journal. Open a v1 journal, export CSV and JSON, reset only review progress, then clear all saved data. |

## Native run

On macOS 14 or newer with Swift 6, run `swift run GuitarTunerChecks` and `swift run GuitarTunerMac` from the repository. Use the Games sidebar and Practice Journal for the checks above. On iOS, generate and run the project from `Platforms/iOS/project.yml` as described in the README, then open **Practice → Games** on an iPhone. Check touch, VoiceOver, light and dark appearance, and audio replay and interruption on the actual device.

## UI polish screenshot pass

On macOS, capture the workspace at default width and after narrowing it until the tuner or metronome stacks. Capture the menu-bar tuner, Mini Tuner, and Tuning Library with a searched preset previewed and the applied preset still visible. In Games, capture the first playable screen of Time Attack, Hunt and Pitch Challenge. Open Settings and confirm the appearance selection applies to the workspace and both compact tuners.

On iPhone, capture the tuner, tuning-library search, Games hub and Hunt grid at a narrow width and a large Dynamic Type size. Check that the bottom workspace controls scroll, the Hunt board pans, and **Use tuning** stays reachable. Repeat representative screens in dark appearance.

Use keyboard focus on Mac and VoiceOver on iPhone to select a short choice, change a toggle, start a round, and exit it. Verify selection is announced and the correct answer is not revealed by the chord diagram or pitch prompt. Enable Reduce Motion and verify the tuner needle and metronome remain readable without interpolation or scaling. Use the interaction checks above for scoring and audio.

## Hands-free Bend Trainer smoke test

On macOS, open **Bend Trainer** in the sidebar. On iPhone, open **Practice → Bend Trainer**. Allow microphone access, choose **Whole step**, and mute until the trainer asks for an unbent note.

1. Fret and pluck a note. Keep it steady until the lock icon and “Starting note locked” appear. Bend a whole step, hold near the target for at least half a second, and return to the starting pitch while the note still rings.
2. Check that the attempt completes once and that target hold, peak-derived overshoot, and the chart remain visible. Mute, then pluck the same fret again. Check that it locks without touching the screen or keyboard.
3. Start another bend and mute before returning, even if the target was held. Confirm it re-arms without a completed result. While learning a baseline, try an intentionally unstable pluck and then mute and retry.
4. On Mac, play a reference tone from the compact tuner while Bend Trainer is open. Verify that the tone cannot become the baseline. Confirm a new pluck can lock after the output finishes and the input goes quiet.
