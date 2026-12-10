#!/bin/bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
data_dir="$repo_dir/data/Guitar-TECHS"
output_dir="$data_dir/listening-samples"
raw_dir="$output_dir/raw"
playback_dir="$output_dir/playback"
unzip_bin="${UNZIP:-unzip}"
ffmpeg_bin="${FFMPEG:-ffmpeg}"
ffprobe_bin="${FFPROBE:-ffprobe}"

for command in "$unzip_bin" "$ffmpeg_bin" "$ffprobe_bin"; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "Missing required command: $command" >&2
        exit 1
    fi
done

mkdir -p "$raw_dir" "$playback_dir"
find "$raw_dir" "$playback_dir" -maxdepth 1 -type f -name '*.m4a' -delete

extract_clip() {
    local archive="$1"
    local member="$2"
    local output="$3"
    local seconds="$4"

    if [[ ! -f "$data_dir/$archive" ]]; then
        echo "Missing archive: $data_dir/$archive" >&2
        echo "Run Scripts/benchmarks/fetch-guitar-techs.py first." >&2
        exit 1
    fi

    local raw_output="$raw_dir/$(basename "$output")"
    local playback_output="$playback_dir/$(basename "$output")"

    echo "Exporting $(basename "$output")"
    # ffmpeg intentionally stops after the requested duration. The upstream unzip
    # process then receives SIGPIPE, which is expected and must not fail the pipeline.
    set +o pipefail
    "$unzip_bin" -p "$data_dir/$archive" "$member" |
        "$ffmpeg_bin" \
            -hide_banner \
            -loglevel error \
            -nostdin \
            -y \
            -i pipe:0 \
            -map 0:a:0 \
            -t "$seconds" \
            -c:a aac \
            -b:a 192k \
            -movflags +faststart \
            "$raw_output"
    local result=$?
    set -o pipefail
    if [[ $result -ne 0 ]]; then
        echo "Failed to export $member from $archive" >&2
        exit "$result"
    fi

    # Raw clips preserve the original level differences. The playback copy is loudness
    # normalised so quiet capture paths are comfortable to audition on ordinary speakers.
    "$ffmpeg_bin" \
        -hide_banner \
        -loglevel error \
        -nostdin \
        -y \
        -i "$raw_output" \
        -af "loudnorm=I=-18:LRA=11:TP=-1.5" \
        -c:a aac \
        -b:a 192k \
        -movflags +faststart \
        "$playback_output"
}

# P1 single-note sequence: the same performance through four capture paths.
extract_clip P1_singlenotes.zip \
    P1_singlenotes/audio/directinput/directinput_allsinglenotes.wav \
    "$output_dir/01-P1-singlenotes-directinput.m4a" 20
extract_clip P1_singlenotes.zip \
    P1_singlenotes/audio/micamp/micamp_allsinglenotes.wav \
    "$output_dir/02-P1-singlenotes-amplifier-mic.m4a" 20
extract_clip P1_singlenotes.zip \
    P1_singlenotes/video/ego/ego_allsinglenotes.mp3 \
    "$output_dir/03-P1-singlenotes-head-mounted-mic.m4a" 20
extract_clip P1_singlenotes.zip \
    P1_singlenotes/video/exo/exo_allsinglenotes.mp3 \
    "$output_dir/04-P1-singlenotes-front-mic.m4a" 20

# P2 provides a useful contrast in both direct input and microphone capture.
extract_clip P2_singlenotes.zip \
    P2_singlenotes/audio/directinput/directinput_allsinglenotes.wav \
    "$output_dir/05-P2-singlenotes-directinput.m4a" 20
extract_clip P2_singlenotes.zip \
    P2_singlenotes/video/ego/ego_allsinglenotes.mp3 \
    "$output_dir/06-P2-singlenotes-head-mounted-mic.m4a" 20
extract_clip P2_singlenotes.zip \
    P2_singlenotes/video/exo/exo_allsinglenotes.mp3 \
    "$output_dir/07-P2-singlenotes-front-mic.m4a" 20

# P1 chord examples: a supported baseline, then unsupported detector qualities.
extract_clip P1_chords.zip \
    P1_chords/audio/directinput/directinput_Set1_maj.wav \
    "$output_dir/08-P1-chords-major-directinput.m4a" 15
extract_clip P1_chords.zip \
    P1_chords/audio/directinput/directinput_Set1_m7b5.wav \
    "$output_dir/09-P1-chords-half-diminished-directinput.m4a" 15
extract_clip P1_chords.zip \
    P1_chords/audio/directinput/directinput_Set2_dim.wav \
    "$output_dir/10-P1-chords-diminished-directinput.m4a" 15
extract_clip P1_chords.zip \
    P1_chords/audio/directinput/directinput_Set2_aug.wav \
    "$output_dir/11-P1-chords-augmented-directinput.m4a" 15

# The same P1 diminished recording through the other capture paths.
extract_clip P1_chords.zip \
    P1_chords/audio/micamp/micamp_Set2_dim.wav \
    "$output_dir/12-P1-chords-diminished-amplifier-mic.m4a" 15
extract_clip P1_chords.zip \
    P1_chords/video/ego/ego_Set2_dim.mp3 \
    "$output_dir/13-P1-chords-diminished-head-mounted-mic.m4a" 15
extract_clip P1_chords.zip \
    P1_chords/video/exo/exo_Set2_dim.mp3 \
    "$output_dir/14-P1-chords-diminished-front-mic.m4a" 15

# P2 demonstrates the lower candidate coverage visible in the report.
extract_clip P2_chords.zip \
    P2_chords/audio/directinput/directinput_Set2_dim.wav \
    "$output_dir/15-P2-chords-diminished-directinput.m4a" 15
extract_clip P2_chords.zip \
    P2_chords/audio/directinput/directinput_Set2_aug.wav \
    "$output_dir/16-P2-chords-augmented-directinput.m4a" 15

# P3 is a music excerpt rather than a controlled single-note/chord exercise.
extract_clip P3_music.zip \
    P3_music/audio/directinput/directinput_01.wav \
    "$output_dir/17-P3-music-excerpt-01-directinput.m4a" 20
extract_clip P3_music.zip \
    P3_music/video/ego/ego_01.mp3 \
    "$output_dir/18-P3-music-excerpt-01-head-mounted-mic.m4a" 20
extract_clip P3_music.zip \
    P3_music/video/exo/exo_01.mp3 \
    "$output_dir/19-P3-music-excerpt-01-front-mic.m4a" 20

echo
echo "Raw samples:       $raw_dir"
echo "Playback samples:  $playback_dir"
for file in "$playback_dir"/*.m4a; do
    duration="$("$ffprobe_bin" -v error -show_entries format=duration -of default=nw=1:nk=1 "$file")"
    printf '%-58s %.1f s\n' "$(basename "$file")" "$duration"
done
