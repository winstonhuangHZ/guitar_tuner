import Foundation
import GuitarTunerKit

let runner = CheckRunner()

runNoteMathChecks(runner)
runScaleChecks(runner)
runBendSessionChecks(runner)
runTuningPresetChecks(runner)
runTuningSearchChecks(runner)
runSignalMetricsChecks(runner)
runPitchDetectorChecks(runner)
runPitchStabilizerChecks(runner)
runRingBufferChecks(runner)
runRingConcurrencyChecks(runner)
runTunerEvaluatorChecks(runner)
runHarmonicFoldChecks(runner)
runAnalysisProfileChecks(runner)
runSpectrumChecks(runner)
runAdaptiveGateChecks(runner)
runChordChecks(runner)
runChordShapeCheckChecks(runner)
runReverseChordChecks(runner)
runChordVoicingSearchChecks(runner)
runSettingsChecks(runner)
runCapoChecks(runner)
runMetronomeChecks(runner)
runToneSynthesizerChecks(runner)
let canceledGuitarRender = Task {
    while !Task.isCancelled { await Task.yield() }
    return ToneSynthesizer.learningAudio(.chordReference(ChordLibrary.voicing(id: "E")!, capo: 0),
                                         sampleRate: 48_000, referencePitch: 440, volume: 0.7)
}
canceledGuitarRender.cancel()
let canceledGuitarSamples = await canceledGuitarRender.value
runner.expect(canceledGuitarSamples.isEmpty, "cancelled playback work returns no audio")
runProgressionChecks(runner)
runHistoryChecks(runner)
runLearningChecks(runner)
runChordTimeAttackChecks(runner)
runGameActivityChecks(runner)
runPracticeReviewChecks(runner)

exit(runner.report() ? 0 : 1)
