#!/usr/bin/env python3
"""Score frame and per-event pitch identity using an archive's synchronized MIDI.

MIDI notes are labels, not cent-accurate frequency measurements. The principal metric
counts a correct nearest semitone (within 50 cents of MIDI equal temperament). Exclude
short/low-velocity MIDI events and 200ms at each event edge; report exclusions. This is
not ground-truth bend trajectory, input-device capture, or performance under latency.
"""
import argparse
import heapq
from collections import defaultdict
import csv
import io
import json
import math
import sys
from pathlib import Path
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'data/Guitar-TECHS/_deps'))
import mido


def extract_notes(data):
    midi = mido.MidiFile(file=io.BytesIO(data))
    tempo_events = [(0, 500000)]
    for track in midi.tracks:
        tick = 0
        for msg in track:
            tick += msg.time
            if msg.type == 'set_tempo': tempo_events.append((tick, msg.tempo))
    tempo_events.sort()
    def to_seconds(tick):
        previous = 0; seconds = 0.0; tempo = 500000
        for at, new in tempo_events:
            if at > tick: break
            seconds += mido.tick2second(at - previous, midi.ticks_per_beat, tempo)
            previous, tempo = at, new
        return seconds + mido.tick2second(tick - previous, midi.ticks_per_beat, tempo)
    events = []
    unpaired = 0
    for track_index, track in enumerate(midi.tracks):
        tick = 0; active = defaultdict(list)
        for msg in track:
            tick += msg.time
            if msg.type == 'note_on' and msg.velocity > 0:
                active[(msg.channel, msg.note)].append((tick, msg.velocity))
            elif msg.type in ('note_off', 'note_on'):
                queue = active[(msg.channel, msg.note)]
                if queue:
                    begin, velocity = queue.pop(0)
                    events.append({'track':track_index, 'midi':msg.note, 'start':to_seconds(begin), 'end':to_seconds(tick), 'velocity':velocity})
                else: unpaired += 1
        unpaired += sum(map(len, active.values()))
    return sorted(events, key=lambda e: e['start']), {'ticks_per_beat':midi.ticks_per_beat,'midi_length':midi.length,'tracks':len(midi.tracks),'unpaired':unpaired}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('zip'); parser.add_argument('midi_member'); parser.add_argument('frames'); parser.add_argument('output')
    parser.add_argument('--max-after-start', type=float, default=None, help='Optional sensitivity analysis restricted to the first N seconds after MIDI onset')
    parser.add_argument('--midi-offset-seconds', type=float, default=0, help='Shift MIDI annotations relative to audio by this many seconds')
    parser.add_argument('--only-track', type=int, default=None)
    parser.add_argument('--only-midi', type=int, default=None)
    args = parser.parse_args()
    with zipfile.ZipFile(args.zip) as z: all_events, meta = extract_notes(z.read(args.midi_member))
    candidates = [e for e in all_events if e['end'] - e['start'] >= 0.3 and e['velocity'] >= 20]
    event_stats = {i: {'frames':0, 'raw_detected':0,'raw_correct':0,'stable_correct':0,'chromatic_correct':0,'selected_target_correct':0,'display_within_50c':0,'harmonic_folds':0,'held':0,'octaves':0,'chord_frames':0,'chord_detected':0,'chord_confident':0,'chord_under_threshold':0} for i in range(len(candidates))}
    cursor = 0; active = set(); expiry = []
    out_of_range = 0; overlap = 0; last_time = None
    with open(args.frames, newline='') as f:
        for row in csv.DictReader(f):
            audio_time = float(row['time'])
            if last_time is not None and audio_time <= last_time: raise ValueError('Replay timestamps must be strictly increasing')
            last_time = audio_time
            t = audio_time - args.midi_offset_seconds
            while cursor < len(candidates) and candidates[cursor]['start'] + 0.2 <= t:
                event = candidates[cursor]
                end = event['end'] - 0.2
                if args.max_after_start is not None: end = min(end, event['start'] + args.max_after_start)
                if end >= t:
                    active.add(cursor); heapq.heappush(expiry, (end, cursor))
                cursor += 1
            while expiry and expiry[0][0] < t:
                _, expired = heapq.heappop(expiry); active.discard(expired)
            hits = list(active)
            if len(hits) != 1:
                overlap += int(len(hits) > 1)
                out_of_range += int(not hits)
                continue
            i = hits[0]; event = candidates[i]
            if args.only_track is not None and event['track'] != args.only_track: continue
            if args.only_midi is not None and event['midi'] != args.only_midi: continue
            stat = event_stats[i]; stat['frames'] += 1
            hz = 440 * 2 ** ((event['midi'] - 69) / 12)
            def is_correct(field):
                return bool(row[field]) and abs(1200 * math.log2(float(row[field]) / hz)) <= 50
            stat['raw_detected'] += int(bool(row['raw_hz']))
            stat['raw_correct'] += int(is_correct('raw_hz'))
            stat['stable_correct'] += int(is_correct('stable_hz'))
            stat['chromatic_correct'] += int(row['chromatic_midi'] == str(event['midi']))
            stat['selected_target_correct'] += int(row['target_midi'] == str(event['midi']))
            stat['display_within_50c'] += int(bool(row['target_cents']) and abs(float(row['target_cents'])) <= 50)
            stat['harmonic_folds'] += int(bool(row.get('harmonic_divisor')))
            stat['held'] += int(row['held'] == '1')
            if row.get('chord_analyzed') == '1':
                stat['chord_frames'] += 1
                stat['chord_detected'] += int(bool(row['chord_root']))
                stat['chord_under_threshold'] += int(bool(row.get('chord_candidate_score')) and float(row['chord_candidate_score']) < 0.6)
                stat['chord_confident'] += int(bool(row['chord_root']) and float(row['chord_confidence']) >= 0.5)
            if row['raw_hz']:
                error = 1200 * math.log2(float(row['raw_hz']) / hz)
                stat['octaves'] += int(abs(abs(error) - 1200) <= 50)
    totals = {key:sum(s[key] for s in event_stats.values()) for key in next(iter(event_stats.values()), {})}
    events = [{**event, **event_stats[i]} for i, event in enumerate(candidates)]
    valid = [e for e in events if e['frames']]
    result = {'only_track':args.only_track, 'only_midi':args.only_midi, 'max_after_start':args.max_after_start, 'midi_offset_seconds':args.midi_offset_seconds, 'last_audio_frame_seconds':last_time, 'midi_metadata':meta, 'events_total':len(all_events), 'excluded_short_or_low_velocity':len(all_events)-len(candidates), 'eligible_events':len(candidates), 'events_with_frames':len(valid), 'event_majority_raw_correct':sum(e['raw_correct'] > e['frames']/2 for e in valid), 'excluded_frames_no_single_note':out_of_range, 'excluded_frames_overlap':overlap, 'frame_totals':totals, 'events':events}
    Path(args.output).write_text(json.dumps(result, indent=2) + '\n')
    summary = {k:v for k,v in result.items() if k != 'events'}
    print(json.dumps(summary, indent=2))

if __name__ == '__main__': main()
