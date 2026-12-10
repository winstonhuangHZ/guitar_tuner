#!/usr/bin/env python3
"""Produce compact, inspectable tables from local benchmark results."""
from pathlib import Path
import csv
import glob
import json
from collections import defaultdict

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT/'data/Guitar-TECHS'
OUT = ROOT/'reports/guitar-techs'
OUT.mkdir(parents=True, exist_ok=True)

def ratio(a,b): return round(a / b, 6) if b else ''

rows=[]
for path in sorted((DATA/'results/single_notes').glob('*.json')):
    early=path.name.endswith('.early.json')
    stem=path.name.removesuffix('.early.json' if early else '.json')
    fields=stem.split('_')
    if len(fields)!=4: continue
    player, source, mode, preset=fields
    obj=json.loads(path.read_text()); x=obj['frame_totals']; n=x['frames']
    rows.append({'player':player,'source':source,'mode':mode,'preset':preset,'window':'onset_0.2_to_1.2' if early else 'whole_note_interior',
        'eligible_events':obj['eligible_events'],'events_with_frames':obj['events_with_frames'],'events_majority_raw_correct':obj['event_majority_raw_correct'],
        'frames':n,'raw_detected':x['raw_detected'],'raw_correct':x['raw_correct'],'raw_correct_rate':ratio(x['raw_correct'],n),
        'raw_precision':ratio(x['raw_correct'],x['raw_detected']),'stable_correct':x['stable_correct'],'chromatic_correct':x['chromatic_correct'],
        'selected_target_correct':x['selected_target_correct'],'held_frames':x['held'],'octave_errors':x['octaves'],
        'chord_frames':x['chord_frames'],'chord_candidates':x['chord_detected'],'chord_confident_candidates':x['chord_confident']})
if rows:
    with (OUT/'single-notes.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys());w.writeheader();w.writerows(rows)

synthetic=DATA/'synthetic_stress.csv'
if synthetic.exists():
    groups=defaultdict(lambda:defaultdict(int))
    with synthetic.open(newline='') as f:
        for row in csv.DictReader(f):
            key=(row['mode'],row['snr_db'],row['sample_rate'])
            g=groups[key];g['cases']+=1;g['errors']+=int(bool(row['error']))
            for field in ('frames','detected','within_50c','octave_errors'):g[field]+=int(row[field])
    with (OUT/'synthetic-summary.csv').open('w',newline='') as f:
        fields=['mode','snr_db','sample_rate','cases','errors','frames','detected','within_50c','octave_errors','correct_rate','detected_precision']
        w=csv.DictWriter(f,fieldnames=fields);w.writeheader()
        for (mode,snr,rate),g in sorted(groups.items()):
            w.writerow({'mode':mode,'snr_db':snr,'sample_rate':rate,**g,'correct_rate':ratio(g['within_50c'],g['frames']),'detected_precision':ratio(g['within_50c'],g['detected'])})

rows=[]
for path in sorted((DATA/'results/gate_sensitivity').glob('*.early.json')):
    player,source,gate=path.name.removesuffix('.early.json').split('_')
    obj=json.loads(path.read_text());x=obj['frame_totals']
    rows.append({'player':player,'source':source,'gate':gate.removeprefix('gate'),'frames':x['frames'],'raw_detected':x['raw_detected'],'raw_correct':x['raw_correct'],'raw_correct_rate':ratio(x['raw_correct'],x['frames']),'raw_precision':ratio(x['raw_correct'],x['raw_detected'])})
if rows:
    with (OUT/'gate-sensitivity.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys());w.writeheader();w.writerows(rows)
print('Summaries written to', OUT)

# Music excerpt results: frame totals are descriptive, not independent samples.
rows=[]
for path in sorted((DATA/'results/P3_music').glob('*.csv')):
    core=path.stem
    parts=core.rsplit('_',2)
    if len(parts)!=3: continue
    prefix,mode,preset=parts
    source, excerpt=prefix.split('_',1)
    score=path.with_suffix('.json'); poly=path.with_suffix('.chords.json')
    if not score.exists() or not poly.exists(): continue
    pitch=json.loads(score.read_text()); chord=json.loads(poly.read_text()); x=pitch['frame_totals']; c=chord['counts']
    rows.append({'source':source,'excerpt':excerpt,'mode':mode,'preset':preset,'eligible_notes':pitch['eligible_events'],'notes_with_frames':pitch['events_with_frames'],'single_note_frames':x['frames'],'raw_detected':x['raw_detected'],'raw_correct':x['raw_correct'],'held':x['held'],'polyphonic_frames':c.get('eligible_frames',0),'chord_candidate':c.get('candidate',0),'chord_exact_set':c.get('exact_pitch_class_set',0),'chord_confident':c.get('confident',0),'chord_confident_exact':c.get('confident_exact',0)})
if rows:
    with (OUT/'music-excerpts.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys()); w.writeheader(); w.writerows(rows)

# Archive-specific recording summaries. Do not interpret MIDI note labels as
# cent-accurate ground truth for bends or natural/pinch harmonics.
rows=[]
for directory in sorted((DATA/'results').glob('P[12]_*')):
    if directory.name.endswith('_singlenotes'): continue
    for path in sorted(directory.glob('*.csv')):
        parts=path.stem.rsplit('_',2)
        if len(parts)!=3: continue
        prefix,mode,preset=parts
        if '_' not in prefix: continue
        source,content=prefix.split('_',1)
        score=path.with_suffix('.json'); poly=path.with_suffix('.chords.json')
        if not score.exists() or not poly.exists(): continue
        pitch=json.loads(score.read_text()); chord=json.loads(poly.read_text()); x=pitch['frame_totals']; c=chord['counts']
        rows.append({'archive':directory.name,'source':source,'content':content,'mode':mode,'preset':preset,
            'events_total':pitch['events_total'],'eligible_events':pitch['eligible_events'],'events_with_frames':pitch['events_with_frames'],
            'single_note_frames':x.get('frames',0),'raw_detected':x.get('raw_detected',0),'raw_correct':x.get('raw_correct',0),'held':x.get('held',0),
            'chord_frames':c.get('eligible_frames',0),'chord_candidate':c.get('candidate',0),'chord_exact_set':c.get('exact_pitch_class_set',0),
            'chord_confident':c.get('confident',0),'chord_confident_exact':c.get('confident_exact',0)})
if rows:
    with (OUT/'archive-summary.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys()); w.writeheader(); w.writerows(rows)

noise=DATA/'noise_synthetic.csv'
if noise.exists():
    groups=defaultdict(lambda:defaultdict(int))
    with noise.open(newline='') as f:
        for row in csv.DictReader(f):
            g=groups[(row['mode'],row['noise'],row['input_rms_dbfs'],row.get('gate','4.5'))]
            g['cases']+=1; g['errors']+=int(bool(row['error']))
            for field in ('frames','raw_pitch_frames','held_frames','chord_candidates','confident_chords'): g[field]+=int(row[field])
    with (OUT/'noise-summary.csv').open('w',newline='') as f:
        fields=['mode','noise','input_rms_dbfs','gate','cases','errors','frames','raw_pitch_frames','held_frames','chord_candidates','confident_chords']
        w=csv.DictWriter(f,fieldnames=fields);w.writeheader()
        for (mode,kind,db,gate),g in sorted(groups.items()): w.writerow({'mode':mode,'noise':kind,'input_rms_dbfs':db,'gate':gate,**g})

bend=DATA/'bend_synthetic.csv'
if bend.exists():
    groups=defaultdict(lambda:defaultdict(int))
    with bend.open(newline='') as f:
        for row in csv.DictReader(f):
            g=groups[(row['mode'],row['trajectory'],row['snr_db'])]
            g['cases']+=1;g['errors']+=int(bool(row['error']))
            for field in ('locked','reached','completed'): g[field]+=int(row[field])
    with (OUT/'bend-summary.csv').open('w',newline='') as f:
        fields=['mode','trajectory','snr_db','cases','errors','locked','reached','completed']
        w=csv.DictWriter(f,fieldnames=fields);w.writeheader()
        for (mode,trajectory,snr),g in sorted(groups.items()): w.writerow({'mode':mode,'trajectory':trajectory,'snr_db':snr,**g})

rows=[]
for path in sorted((DATA/'results/alignment_sensitivity').glob('*.json')):
    parts=path.stem.rsplit('_',1)
    if len(parts)!=2: continue
    stem,offset=parts; fields=stem.split('_')
    if len(fields)!=4: continue
    player,source,mode,preset=fields
    x=json.loads(path.read_text())['frame_totals']
    rows.append({'player':player,'source':source,'mode':mode,'preset':preset,'midi_shift_seconds':offset,'frames':x['frames'],'raw_detected':x['raw_detected'],'raw_correct':x['raw_correct'],'raw_correct_rate':ratio(x['raw_correct'],x['frames'])})
if rows:
    with (OUT/'alignment-sensitivity.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys());w.writeheader();w.writerows(rows)
