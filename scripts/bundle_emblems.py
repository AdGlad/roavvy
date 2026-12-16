#!/usr/bin/env python3
"""Bundle each country's default Flag Emblem art into the app (M315).

    python3 -I scripts/bundle_emblems.py

Reads the flag_emblem pack's per-country symbol (overrides' clip.code) and
copies that emblem into apps/mobile_flutter/assets/emblems/<slug>.svg, from
the line art (mask + <slug>.detail.svg) or the aligned emblem set. Only the
defaults ship in the app; every other emblem stays in the Lab until the app
has an emblem picker.
"""
import json, os, shutil, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACK = f'{ROOT}/packages/design_studio/assets/signature/flag_emblem.pack.json'
OUT = f'{ROOT}/apps/mobile_flutter/assets/emblems'
LINE = f'{ROOT}/tools/symbol_lineart/assets/svg'
SET = f'{ROOT}/tools/emblems/assets'

pack = json.load(open(PACK))
if os.path.isdir(OUT):
    shutil.rmtree(OUT)
os.makedirs(OUT)
missing = []
for cc, o in sorted(pack['overrides'].items()):
    slug = o['params'].get('clip.code')
    if not slug:
        continue
    CC = cc.upper()
    line = f'{LINE}/{CC}/{slug}.svg'
    if os.path.exists(line):
        shutil.copyfile(line, f'{OUT}/{slug}.svg')
        d = f'{LINE}/{CC}/{slug}.detail.svg'
        if os.path.exists(d):
            shutil.copyfile(d, f'{OUT}/{slug}.detail.svg')
        continue
    src = f'{SET}/{CC}/{slug}.svg'
    if os.path.exists(src):
        shutil.copyfile(src, f'{OUT}/{slug}.svg')
    else:
        missing.append(f'{cc}:{slug}')
n = len(os.listdir(OUT))
size = sum(os.path.getsize(f'{OUT}/{f}') for f in os.listdir(OUT))
print(f'{n} files, {size/1e6:.1f} MB; missing: {missing or "none"}')
sys.exit(1 if missing else 0)
