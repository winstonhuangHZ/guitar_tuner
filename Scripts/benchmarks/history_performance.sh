#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
binary="$(mktemp -t guitar-history-benchmark)"
trap 'rm -f "$binary"' EXIT
swiftc -O Sources/GuitarTunerKit/Analysis/NoteMath.swift Sources/GuitarTunerKit/Audio/TunerLog.swift Sources/GuitarTunerKit/Practice/TuningHistory.swift Sources/GuitarTunerKit/Practice/AsyncTuningHistory.swift Scripts/benchmarks/history_performance.swift -o "$binary"
"$binary"
