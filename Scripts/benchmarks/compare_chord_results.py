#!/usr/bin/env python3
"""Compare two Guitar-TECHS early-chord result directories."""
import argparse
import csv
from collections import Counter, defaultdict
import json
from pathlib import Path
import sys

SOURCES = ("directinput", "micamp", "ego", "exo")
FIELDS = ("eligible_frames", "candidate", "exact_pitch_class_set", "confident", "confident_exact")

parser = argparse.ArgumentParser()
parser.add_argument("before", type=Path)
parser.add_argument("after", type=Path)
parser.add_argument("--output", type=Path)
args = parser.parse_args()


def natural_mode(source):
    return "pickup" if source == "directinput" else "microphone"


def load(root):
    totals = defaultdict(Counter)
    for source in SOURCES:
        paths = list(root.glob(f"{source}_*_{natural_mode(source)}_standard.early.chords.json"))
        if not paths:
            raise ValueError(f"{root}: no natural-mode chord results for {source}")
        for path in paths:
            data = json.loads(path.read_text())
            totals[source].update(data["counts"])
            kind = "dim" if "_dim_" in path.name else "aug" if "_aug_" in path.name else "other"
            totals[kind].update(data["counts"])
    return totals


before = load(args.before)
after = load(args.after)
rows = []
for group in (*SOURCES, "dim", "aug", "other"):
    row = {"group": group}
    for field in FIELDS:
        row[f"{field}_before"] = before[group][field]
        row[f"{field}_after"] = after[group][field]
    rows.append(row)

if args.output:
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", newline="") as output:
        writer = csv.DictWriter(output, fieldnames=rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
else:
    writer = csv.DictWriter(sys.stdout, fieldnames=rows[0].keys(), lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
