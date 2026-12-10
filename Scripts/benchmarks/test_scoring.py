#!/usr/bin/env python3
"""Sanity checks for MIDI parsing, timing margins, polyphony and confidence scoring."""
import csv
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/'data/Guitar-TECHS/_deps'))
import mido

class ScoringChecks(unittest.TestCase):
    def test_tempo_edges_and_polyphony(self):
        with tempfile.TemporaryDirectory(prefix='guitar-scorer-test-') as tmp:
            tmp=Path(tmp); midi=mido.MidiFile(type=1,ticks_per_beat=480)
            tempo=mido.MidiTrack(); tempo.append(mido.MetaMessage('set_tempo',tempo=500000,time=0)); tempo.append(mido.MetaMessage('set_tempo',tempo=1000000,time=480)); midi.tracks.append(tempo)
            for note in (60,64,67):
                track=mido.MidiTrack(); track.append(mido.Message('note_on',note=note,velocity=100,time=0)); track.append(mido.Message('note_off',note=note,velocity=0,time=960)); midi.tracks.append(track)
            quiet=mido.MidiTrack(); quiet.append(mido.Message('note_on',note=61,velocity=10,time=0)); quiet.append(mido.Message('note_off',note=61,velocity=0,time=960)); midi.tracks.append(quiet)
            mid=tmp/'a.mid'; midi.save(mid)
            archive=tmp/'a.zip'
            with zipfile.ZipFile(archive,'w') as z: z.write(mid,'midi/a.mid')
            # 960 ticks = 0.5 s + 1.0 s = 1.5 s. With 0.2 s margins,
            # 0.2, 0.5, 1.3 are inside; 0.15 and 1.35 are outside.
            frames=tmp/'frames.csv'
            fields=['time','raw_hz','stable_hz','held','target_midi','target_cents','chromatic_midi','chord_analyzed','chord_root','chord_quality','chord_confidence','chord_candidate_score']
            with frames.open('w',newline='') as f:
                w=csv.DictWriter(f,fieldnames=fields);w.writeheader()
                for t in (0.15,0.2,0.5,1.3,1.35):
                    w.writerow(dict(time=t,raw_hz=261.625565,stable_hz=261.625565,held=0,target_midi=60,target_cents=1,chromatic_midi=60,chord_analyzed=1,chord_root=0,chord_quality='major',chord_confidence=0.8,chord_candidate_score=0.5 if t == 0.5 else 0.7))
            def score(script, *options):
                out=tmp/(script+'.json')
                subprocess.run([sys.executable,str(ROOT/'Scripts/benchmarks'/script),str(archive),'midi/a.mid',str(frames),str(out),*options],stdout=subprocess.DEVNULL,check=True)
                return json.loads(out.read_text())
            chord=score('score_chords.py')['counts']
            self.assertEqual(chord['eligible_frames'],3)
            self.assertEqual(chord['exact_pitch_class_set'],3)
            self.assertEqual(chord['confident_exact'],3)
            self.assertEqual(chord['score_available'],3)
            self.assertEqual(chord['at_least_0_6'],2)
            self.assertEqual(chord['at_least_0_6_exact'],2)
            early=score('score_chords.py', '--max-after-start', '1.0')['counts']
            self.assertEqual(early['eligible_frames'],2)
            low_velocity=score('score_chords.py', '--min-velocity', '1')['counts']
            self.assertEqual(low_velocity['eligible_frames'],3)
            self.assertEqual(low_velocity['exact_pitch_class_set'],0)
            pitch=score('score_pitch.py')
            self.assertEqual(pitch['frame_totals']['frames'],0)
            self.assertEqual(pitch['excluded_frames_overlap'],3)
            self.assertAlmostEqual(pitch['events'][0]['end'],1.5)

    def test_locked_string_filters_and_harmonic_fold(self):
        with tempfile.TemporaryDirectory(prefix='guitar-scorer-lock-') as tmp:
            tmp = Path(tmp); midi = mido.MidiFile(type=1, ticks_per_beat=480)
            track = mido.MidiTrack(); midi.tracks.append(track)
            for note in (60, 64):
                track.append(mido.Message('note_on', note=note, velocity=100, time=0))
                track.append(mido.Message('note_off', note=note, velocity=0, time=960))
            mid = tmp/'a.mid'; midi.save(mid); archive = tmp/'a.zip'
            with zipfile.ZipFile(archive, 'w') as z: z.write(mid, 'midi/a.mid')
            frames = tmp/'frames.csv'
            fields = ['time','raw_hz','stable_hz','held','target_midi','target_cents',
                      'chromatic_midi','harmonic_divisor','chord_analyzed']
            with frames.open('w', newline='') as f:
                writer = csv.DictWriter(f, fieldnames=fields); writer.writeheader()
                for time, midi_note, frequency in ((0.5, 60, 261.625565), (1.5, 64, 329.627557)):
                    writer.writerow(dict(time=time, raw_hz=frequency, stable_hz=frequency, held=0,
                                         target_midi=midi_note, target_cents=1, chromatic_midi=midi_note,
                                         harmonic_divisor=2 if midi_note == 60 else '', chord_analyzed=0))
            out = tmp/'result.json'
            subprocess.run([sys.executable, str(ROOT/'Scripts/benchmarks/score_pitch.py'),
                            str(archive), 'midi/a.mid', str(frames), str(out),
                            '--only-track', '0', '--only-midi', '60'],
                           stdout=subprocess.DEVNULL, check=True)
            result = json.loads(out.read_text())
            self.assertEqual(result['events_with_frames'], 1)
            self.assertEqual(result['frame_totals']['frames'], 1)
            self.assertEqual(result['frame_totals']['raw_correct'], 1)
            self.assertEqual(result['frame_totals']['harmonic_folds'], 1)

    def test_long_notes_survive_many_later_events(self):
        with tempfile.TemporaryDirectory(prefix='guitar-scorer-overlap-') as tmp:
            tmp = Path(tmp); midi = mido.MidiFile(type=1, ticks_per_beat=480)
            for note in (60, 64, 67):
                track = mido.MidiTrack()
                track.append(mido.Message('note_on', note=note, velocity=100, time=0))
                track.append(mido.Message('note_off', note=note, velocity=0, time=1920))
                midi.tracks.append(track)
            for index in range(32):
                track = mido.MidiTrack()
                track.append(mido.Message('note_on', note=40 + index, velocity=100, time=384))
                track.append(mido.Message('note_off', note=40 + index, velocity=0, time=300))
                midi.tracks.append(track)
            mid=tmp/'a.mid'; midi.save(mid); archive=tmp/'a.zip'
            with zipfile.ZipFile(archive,'w') as z: z.write(mid,'midi/a.mid')
            frames=tmp/'frames.csv'
            with frames.open('w',newline='') as f:
                fields=['time','chord_analyzed','chord_root','chord_quality','chord_confidence']
                w=csv.DictWriter(f,fieldnames=fields); w.writeheader()
                w.writerow(dict(time=1.0,chord_analyzed=1,chord_root=0,chord_quality='major',chord_confidence=0.8))
            out=tmp/'result.json'
            subprocess.run([sys.executable,str(ROOT/'Scripts/benchmarks/score_chords.py'),str(archive),'midi/a.mid',str(frames),str(out)],stdout=subprocess.DEVNULL,check=True)
            counts=json.loads(out.read_text())['counts']
            self.assertEqual(counts['eligible_frames'],1)
            self.assertEqual(counts['exact_pitch_class_set'],1)

if __name__ == '__main__': unittest.main()
