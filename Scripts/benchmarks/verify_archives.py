#!/usr/bin/env python3
"""Verify the pinned archive sizes, Zenodo MD5 digests and every ZIP entry CRC."""
import csv
import hashlib
import json
from pathlib import Path
import zipfile

root = Path(__file__).resolve().parents[2]
metadata = json.loads((root/'Scripts/benchmarks/guitar-techs-zenodo-metadata.json').read_text())
rows = []
for item in sorted(metadata['files'], key=lambda value: value['key']):
    path = root/'data/Guitar-TECHS'/item['key']
    digest = hashlib.md5()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(1024*1024), b''):
            digest.update(block)
    with zipfile.ZipFile(path) as archive:
        failed_member = archive.testzip()
        members = len(archive.infolist())
    actual = digest.hexdigest()
    expected = item['checksum'].removeprefix('md5:')
    result = {'archive':item['key'], 'bytes':path.stat().st_size, 'expected_bytes':item['size'],
              'expected_md5':expected, 'actual_md5':actual, 'zip_members':members,
              'crc_status':'OK' if failed_member is None else f'FAILED: {failed_member}'}
    rows.append(result)
    print(item['key'], 'OK' if actual == expected and result['bytes'] == item['size'] and failed_member is None else 'FAILED', flush=True)
    if actual != expected or result['bytes'] != item['size'] or failed_member is not None:
        raise SystemExit('Archive integrity failure; no final manifest was written')
out = root/'reports/guitar-techs/archive-integrity.csv'
with out.open('w', newline='') as target:
    writer = csv.DictWriter(target, fieldnames=rows[0].keys(), lineterminator='\n')
    writer.writeheader(); writer.writerows(rows)
