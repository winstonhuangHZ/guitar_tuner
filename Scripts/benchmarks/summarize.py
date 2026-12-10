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
        w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator='\n');w.writeheader();w.writerows(rows)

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
        w=csv.DictWriter(f,fieldnames=fields,lineterminator='\n');w.writeheader()
        for (mode,snr,rate),g in sorted(groups.items()):
            w.writerow({'mode':mode,'snr_db':snr,'sample_rate':rate,**g,'correct_rate':ratio(g['within_50c'],g['frames']),'detected_precision':ratio(g['within_50c'],g['detected'])})

rows=[]
for path in sorted((DATA/'results/gate_sensitivity').glob('*.early.json')):
    player,source,gate=path.name.removesuffix('.early.json').split('_')
    obj=json.loads(path.read_text());x=obj['frame_totals']
    rows.append({'player':player,'source':source,'gate':gate.removeprefix('gate'),'frames':x['frames'],'raw_detected':x['raw_detected'],'raw_correct':x['raw_correct'],'raw_correct_rate':ratio(x['raw_correct'],x['frames']),'raw_precision':ratio(x['raw_correct'],x['raw_detected'])})
if rows:
    with (OUT/'gate-sensitivity.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator='\n');w.writeheader();w.writerows(rows)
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
        w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator='\n'); w.writeheader(); w.writerows(rows)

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
            'chord_score_available':c.get('score_available',''),'chord_score_at_least_0_6':c.get('at_least_0_6',0) if 'score_available' in c else '',
            'chord_score_at_least_0_6_exact':c.get('at_least_0_6_exact',0) if 'score_available' in c else '',
            'chord_confident':c.get('confident',0),'chord_confident_exact':c.get('confident_exact',0)})
if rows:
    with (OUT/'archive-summary.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator='\n'); w.writeheader(); w.writerows(rows)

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
        w=csv.DictWriter(f,fieldnames=fields,lineterminator='\n');w.writeheader()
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
        w=csv.DictWriter(f,fieldnames=fields,lineterminator='\n');w.writeheader()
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
        w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator='\n');w.writeheader();w.writerows(rows)

# Locked-string tests each score a single open-note event on its labeled track.
rows=[]
for path in sorted((DATA/'results/locked_strings').glob('*.json')):
    player,source,mode,string=path.stem.split('_')
    result=json.loads(path.read_text()); x=result['frame_totals']
    rows.append({'player':player,'source':source,'mode':mode,'string':string,'midi':result['only_midi'],
        'events_with_frames':result['events_with_frames'],'frames':x['frames'],
        'raw_detected':x['raw_detected'],'raw_correct':x['raw_correct'],
        'selected_target_correct':x['selected_target_correct'],'display_within_50c':x['display_within_50c'],
        'held':x['held'],'harmonic_folds':x['harmonic_folds']})
if rows:
    with (OUT/'locked-strings.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator='\n');w.writeheader();w.writerows(rows)

# Timings apply only to the offline analyzer on this particular host and workload.
rows=[]
for path in sorted((DATA/'results/candidate_policy').glob('*.csv')):
    columns={'pitch_processing_ms':[], 'chord_processing_ms':[]}
    with path.open(newline='') as f:
        for row in csv.DictReader(f):
            for key in columns:
                if row.get(key): columns[key].append(float(row[key]))
    for key, values in columns.items():
        values.sort()
        if not values: continue
        def percentile(q):
            index=(len(values)-1)*q; lower=int(index); upper=min(lower+1,len(values)-1)
            return values[lower]+(values[upper]-values[lower])*(index-lower)
        rows.append({'recording':path.stem,'component':key,'frames':len(values),'median_ms':percentile(.5),
                     'p95_ms':percentile(.95),'p99_ms':percentile(.99),'max_ms':values[-1],
                     'frames_over_50ms':sum(x>50 for x in values)})
if rows:
    with (OUT/'processing-time.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator='\n');w.writeheader();w.writerows(rows)

# Chord attack window and velocity-threshold sensitivity; absence means not run.
rows=[]
for directory in sorted((DATA/'results').glob('P[12]_chords')):
    for path in sorted(directory.glob('*.early*.chords.json')):
        stem=path.name.split('.early', 1)[0]
        prefix,mode,preset=stem.rsplit('_',2)
        source,content=prefix.split('_',1)
        result=json.loads(path.read_text()); counts=result['counts']
        rows.append({'archive':directory.name,'source':source,'content':content,'mode':mode,'preset':preset,
                     'max_after_start':result.get('max_after_start',1.2),
                     'min_velocity':result.get('min_velocity',20),
                     'eligible_frames':counts.get('eligible_frames',0),'candidate':counts.get('candidate',0),
                     'exact_pitch_class_set':counts.get('exact_pitch_class_set',0),
                     'score_available':counts.get('score_available',0),'at_least_0_6':counts.get('at_least_0_6',0),
                     'at_least_0_6_exact':counts.get('at_least_0_6_exact',0),
                     'confident':counts.get('confident',0),'confident_exact':counts.get('confident_exact',0)})
if rows:
    with (OUT/'chord-early.csv').open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator='\n');w.writeheader();w.writerows(rows)

# Pool frames within each player/source; never treat the four sources as independent players.
groups=defaultdict(lambda:defaultdict(int))
for row in rows:
    if row['min_velocity'] != 20: continue
    g=groups[(row['archive'],row['source'],row['mode'],row['preset'])]
    g['recordings']+=1
    for key in ('eligible_frames','candidate','exact_pitch_class_set','score_available','at_least_0_6','at_least_0_6_exact','confident','confident_exact'):
        g[key]+=row[key]
if groups:
    with (OUT/'chord-overview.csv').open('w',newline='') as f:
        fields=['archive','source','mode','preset','recordings','eligible_frames','candidate','exact_pitch_class_set','score_available','at_least_0_6','at_least_0_6_exact','confident','confident_exact']
        w=csv.DictWriter(f,fieldnames=fields,lineterminator='\n');w.writeheader()
        for (archive,source,mode,preset),counts in sorted(groups.items()):
            w.writerow({'archive':archive,'source':source,'mode':mode,'preset':preset,**counts})
