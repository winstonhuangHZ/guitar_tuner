#!/usr/bin/env python3
"""Resume a partial Zenodo archive using verified parallel HTTP byte ranges.

Chunks and a manifest are kept locally on interruption. A completed archive is
renamed only after size and the record's MD5 both match. Intended for large files.
"""
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib, json, math, shutil, subprocess, sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]; DATA=ROOT/'data/Guitar-TECHS'
items={f['key']:f for f in json.loads((ROOT/'Scripts/benchmarks/guitar-techs-zenodo-metadata.json').read_text())['files']}
names=sys.argv[1:]
if not names or any(n not in items for n in names): raise SystemExit('Provide one or more exact archive names from the metadata')
work=DATA/'_range_chunks'; work.mkdir(parents=True,exist_ok=True)
def md5(path):
    h=hashlib.md5()
    with path.open('rb') as f:
        for block in iter(lambda:f.read(4194304),b''):h.update(block)
    return h.hexdigest()
plans=[]
for name in names:
    item=items[name]; path=DATA/name; part=DATA/(name+'.part'); manifest=work/(name+'.json')
    if path.exists() and path.stat().st_size==item['size'] and md5(path)==item['checksum'][4:]:
        print('already verified',name,flush=True); continue
    if manifest.exists():
        plan=json.loads(manifest.read_text())
        if plan['size']!=item['size'] or not part.exists() or part.stat().st_size<plan['base']:
            raise ValueError(f'Partial file no longer matches chunk plan: {name}')
    else:
        base=part.stat().st_size if part.exists() else 0
        part.touch(exist_ok=True)
        if base>item['size']: raise ValueError('Partial file exceeds expected size')
        chunk_size=math.ceil((item['size']-base)/4)
        chunks=[]
        for start in range(base,item['size'],max(chunk_size,1)):
            end=min(item['size']-1,start+chunk_size-1)
            chunks.append({'start':start,'end':end,'name':f'{name}.{start}-{end}.chunk'})
        plan={'base':base,'size':item['size'],'chunks':chunks}
        manifest.write_text(json.dumps(plan,indent=2)+'\n')
    plans.append((item,part,manifest,plan))
def download(item,chunk):
    target=work/chunk['name']; required=chunk['end']-chunk['start']+1
    if target.exists() and target.stat().st_size==required:return 'verified size '+target.name
    temp=target.with_suffix('.tmp')
    subprocess.run(['curl','--fail','--location','--retry','5','--retry-delay','3','--silent','--show-error','--range',f"{chunk['start']}-{chunk['end']}",'--output',str(temp),item['links']['self']],check=True)
    if temp.stat().st_size!=required: raise ValueError(f'Wrong range size: {target}')
    temp.replace(target);return 'downloaded '+target.name
with ThreadPoolExecutor(max_workers=8) as pool:
    futures=[pool.submit(download,item,chunk) for item,part,manifest,plan in plans for chunk in plan['chunks']]
    for future in as_completed(futures): print(future.result(),flush=True)
for item,part,manifest,plan in plans:
    with part.open('r+b') as dst:
        dst.truncate(plan['base']);dst.seek(plan['base'])
        for chunk in plan['chunks']:
            with (work/chunk['name']).open('rb') as src:shutil.copyfileobj(src,dst,4*1024*1024)
    if part.stat().st_size!=item['size'] or md5(part)!=item['checksum'][4:]:raise ValueError('Final checksum mismatch: '+item['key'])
    part.replace(DATA/item['key'])
    for chunk in plan['chunks']:(work/chunk['name']).unlink()
    manifest.unlink()
    print('downloaded and verified',item['key'],flush=True)
