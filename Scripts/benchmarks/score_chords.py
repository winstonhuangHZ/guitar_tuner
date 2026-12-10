#!/usr/bin/env python3
"""Compare chord candidates with overlapping MIDI pitch classes, modulo inversion.

Only simultaneous, sustained MIDI intervals are evaluated. Matching a pitch-class set
is less strict than identifying a root, inversion, or played voicing. MIDI labels may
be incomplete; onset/offset margins avoid the documented <=100 ms channel skew.
"""
import heapq
from collections import Counter
from pathlib import Path
import argparse
import csv
import json
import zipfile
from score_pitch import extract_notes

QUALITIES = {
    'major':[0,4,7], 'minor':[0,3,7], 'diminished':[0,3,6], 'augmented':[0,4,8],
    'sus2':[0,2,7], 'sus4':[0,5,7], 'power':[0,7], 'six':[0,4,7,9],
    'minorSix':[0,3,7,9], 'dominantSeventh':[0,4,7,10], 'majorSeventh':[0,4,7,11],
    'minorSeventh':[0,3,7,10], 'halfDiminished':[0,3,6,10], 'addNine':[0,4,7,14],
    'minorMajorSeventh':[0,3,7,11], 'ninth':[0,4,7,10,14]
}
p=argparse.ArgumentParser(); p.add_argument('zip'); p.add_argument('midi'); p.add_argument('frames'); p.add_argument('output')
p.add_argument('--max-after-start', type=float, default=None)
p.add_argument('--min-velocity', type=int, default=20)
a=p.parse_args()
with zipfile.ZipFile(a.zip) as z: all_events, meta = extract_notes(z.read(a.midi))
events=[x for x in all_events if x['end']-x['start'] >= 0.3 and x['velocity'] >= a.min_velocity]
cursor=0; active_indices=set(); expiry=[]
counts=Counter(); by_expected={}; examples=[]
with open(a.frames,newline='') as f:
    for row in csv.DictReader(f):
        if row.get('chord_analyzed') != '1': continue
        t=float(row['time'])
        while cursor < len(events) and events[cursor]['start'] + 0.2 <= t:
            end=events[cursor]['end']-0.2
            if a.max_after_start is not None:
                end=min(end,events[cursor]['start']+a.max_after_start)
            if end >= t:
                active_indices.add(cursor); heapq.heappush(expiry,(end,cursor))
            cursor+=1
        while expiry and expiry[0][0] < t:
            _, expired=heapq.heappop(expiry); active_indices.discard(expired)
        active=[events[i] for i in active_indices]
        expected=frozenset(e['midi']%12 for e in active)
        if len(expected)<3:
            counts['excluded_not_three_notes']+=1; continue
        counts['eligible_frames']+=1
        key=';'.join(map(str,sorted(expected)))
        summary=by_expected.setdefault(key,Counter()); summary['frames']+=1
        if not row['chord_root']:
            counts['no_candidate']+=1; summary['no_candidate']+=1; continue
        root=int(row['chord_root']); quality=row['chord_quality']
        if quality not in QUALITIES: raise ValueError(f'Unknown chord quality {quality}')
        predicted=frozenset((root+x)%12 for x in QUALITIES[quality])
        correct=predicted==expected
        counts['candidate']+=1; counts['exact_pitch_class_set']+=int(correct)
        summary['candidate']+=1; summary['exact_pitch_class_set']+=int(correct)
        # Compare the documented score cutoff without changing live detection.
        # Older benchmark files lack this column, so do not infer their score.
        score = row.get('chord_candidate_score', '')
        if score:
            counts['score_available'] += 1
            if float(score) >= 0.6:
                counts['at_least_0_6'] += 1
                counts['at_least_0_6_exact'] += int(correct)
        if float(row['chord_confidence'])>=0.5:
            counts['confident']+=1; counts['confident_exact']+=int(correct)
        if not correct and len(examples)<30:
            examples.append({'time':t,'expected':sorted(expected),'root':root,'quality':quality,'predicted':sorted(predicted),'confidence':float(row['chord_confidence'])})
out={'max_after_start':a.max_after_start,'min_velocity':a.min_velocity,'midi_metadata':meta,'events_total':len(all_events),'eligible_events':len(events),'counts':dict(counts),'by_pitch_set':{k:dict(v) for k,v in by_expected.items()},'failure_examples':examples}
Path(a.output).write_text(json.dumps(out,indent=2)+'\n')
print(json.dumps(out['counts']))
