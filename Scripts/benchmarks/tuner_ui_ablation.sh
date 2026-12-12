#!/bin/bash
# Main-run-loop timer delays, not display frame times. Run on a logged-in macOS desktop.
set -euo pipefail
cd "$(dirname "$0")/../.."
swift build -c release --product GuitarTunerMac
bin_dir="$(swift build -c release --show-bin-path)"
tmp_dir="$(mktemp -d -t guitar-ui-ablation)"
trap 'rm -rf "$tmp_dir"' EXIT
swiftc -O -I "$bin_dir/Modules" Scripts/benchmarks/tuner_ui_ablation.swift "$bin_dir"/GuitarTunerKit.build/*.swift.o "$bin_dir"/GuitarTunerUI.build/*.swift.o -o "$tmp_dir/ablation"
"$tmp_dir/ablation"
