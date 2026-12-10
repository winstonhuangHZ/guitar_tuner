#!/usr/bin/env python3
"""Download pinned Zenodo archives into the ignored local data directory and verify MD5."""
import concurrent.futures
import hashlib
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "data" / "Guitar-TECHS"
FILES = json.loads((Path(__file__).with_name("guitar-techs-zenodo-metadata.json")).read_text())["files"]
DATA.mkdir(parents=True, exist_ok=True)

def digest(path):
    h = hashlib.md5()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(4 * 1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()

def fetch(item):
    path = DATA / item["key"]
    expected = item["checksum"].removeprefix("md5:")
    if path.exists() and path.stat().st_size == item["size"] and digest(path) == expected:
        return f"verified {path.name}"
    part = path.with_suffix(path.suffix + ".part")
    cmd = ["curl", "--fail", "--location", "--retry", "5", "--retry-delay", "3", "--continue-at", "-", "--silent", "--show-error", "--output", str(part), item["links"]["self"]]
    subprocess.run(cmd, check=True)
    if part.stat().st_size != item["size"] or digest(part) != expected:
        raise ValueError(f"Checksum or size mismatch: {part}")
    part.replace(path)
    return f"downloaded and verified {path.name}"

if __name__ == "__main__":
    failures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        futures = {pool.submit(fetch, item): item["key"] for item in sorted(FILES, key=lambda x: x["size"])}
        for future in concurrent.futures.as_completed(futures):
            try:
                print(future.result(), flush=True)
            except Exception as error:
                failures.append(futures[future])
                print(f"FAILED {futures[future]}: {error}", file=sys.stderr, flush=True)
    if failures:
        sys.exit(1)
