#!/usr/bin/env python3
"""One aligned emblem set from every copy on the machine (owner, 2026-12-16).

    python3 -I scripts/build_emblem_set.py

The national-symbol silhouettes live in several places, some as SVG, some as
PNG, some broken (an empty SVG):
  * apps/mobile_flutter/assets/silhouettes/{*.svg, png/*.png}  (detailed, 161)
  * ~/symbols/{animals,plants}/{*.svg, png/*.png}               (older copy)
  * tools/silhouette_factory/assets/{svg,png}{,_landmarks,_plants}/<CC>/
This writes ONE set, every emblem as an SVG mask:
  tools/emblems/assets/<CC>/<slug>.svg
  tools/emblems/index.json   {CC: [{slug, kind, source}]}
Per emblem the first usable copy wins: app SVG, factory SVG (the July
retrace), ~/symbols SVG (older; used for emblems found nowhere else);
an SVG with no drawable path is skipped, and when no SVG is usable the PNG
is traced with potrace. Photos (the landmark pictures) are never used: only
the silhouette PNG folders are read.
"""
import collections
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOME = os.path.expanduser('~/symbols')
APP = f'{ROOT}/apps/mobile_flutter/assets/silhouettes'
FAC = f'{ROOT}/tools/silhouette_factory/assets'
OUT = f'{ROOT}/tools/emblems/assets'
INDEX = f'{ROOT}/tools/emblems/index.json'

KIND_DIRS = {'': 'animal', '_landmarks': 'landmark', '_plants': 'plant'}


def usable_svg(path):
    try:
        s = open(path, encoding='utf-8', errors='ignore').read()
    except OSError:
        return False
    return any(len(d) > 40 for d in re.findall(r'\sd="([^"]+)"', s))


def trace_png(png, out):
    im = Image.open(png).convert('RGBA')
    a = np.asarray(im)
    # Silhouette = opaque and dark (works for black-on-transparent and
    # black-on-white masks).
    lum = a[..., :3].mean(axis=2)
    ink = (a[..., 3] > 128) & (lum < 128)
    if ink.mean() < 0.01:
        return False
    with tempfile.TemporaryDirectory() as td:
        pbm = os.path.join(td, 'm.pbm')
        Image.fromarray((~ink).astype(np.uint8) * 255).convert('1').save(pbm)
        subprocess.run(['potrace', '-s', '-t', '10', '-o', out, pbm], check=True)
    return True


def main():
    cands = collections.defaultdict(list)   # (CC, slug) -> [(rank, tag, path)]
    kinds = {}
    for f in glob.glob(f'{APP}/*.svg'):
        s = os.path.basename(f)[:-4]
        cands[(s[:2].upper(), s)].append((0, 'app_svg', f))
    for f in glob.glob(f'{APP}/png/*.png'):
        s = os.path.basename(f)[:-4]
        cands[(s[:2].upper(), s)].append((10, 'app_png', f))
    for kind_dir, kind in (('animals', 'animal'), ('plants', 'plant')):
        for f in glob.glob(f'{HOME}/{kind_dir}/*.svg'):
            s = os.path.basename(f)[:-4].lower()
            cands[(s[:2].upper(), s)].append((2, 'home_svg', f))
            kinds.setdefault(s, kind)
        for f in glob.glob(f'{HOME}/{kind_dir}/png/*.png'):
            s = os.path.basename(f)[:-4].lower()
            cands[(s[:2].upper(), s)].append((11, 'home_png', f))
            kinds.setdefault(s, kind)
    for suf, kind in KIND_DIRS.items():
        for f in glob.glob(f'{FAC}/svg{suf}/*/*.svg'):
            s = os.path.basename(f)[:-4]
            cands[(f.split('/')[-2].upper(), s)].append((1, 'factory_svg', f))
            kinds[s] = kind
        for f in glob.glob(f'{FAC}/png{suf}/*/*.png'):
            s = os.path.basename(f)[:-4]
            cands[(f.split('/')[-2].upper(), s)].append((12, 'factory_png', f))
            kinds.setdefault(s, kind)

    broken, drop = set(), set()
    bf = f'{ROOT}/tools/emblems/render_empty.json'
    if os.path.exists(bf):
        bj = json.load(open(bf))
        broken = set(bj.get('slugs', []))
        drop = set(bj.get('drop', []))

    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    index = collections.defaultdict(list)
    stats = collections.Counter()
    for (cc, slug), opts in sorted(cands.items()):
        if slug in drop:
            stats['dropped (no working copy)'] += 1
            continue
        os.makedirs(f'{OUT}/{cc}', exist_ok=True)
        out = f'{OUT}/{cc}/{slug}.svg'
        chosen = None
        for rank, tag, path in sorted(opts):
            if tag.endswith('svg'):
                if slug in broken:
                    continue  # draws empty: use its PNG, or drop it
                if usable_svg(path):
                    shutil.copyfile(path, out)
                    chosen = tag
                    break
            elif trace_png(path, out):
                chosen = tag + '_traced'
                break
        if chosen is None:
            stats['unusable'] += 1
            continue
        stats[chosen] += 1
        index[cc].append({'slug': slug, 'kind': kinds.get(slug, 'animal'),
                          'source': chosen})
    order = {'animal': 0, 'landmark': 1, 'plant': 2}
    for cc in index:
        index[cc].sort(key=lambda e: (order.get(e['kind'], 9), e['slug']))
    json.dump(dict(sorted(index.items())), open(INDEX, 'w'), indent=1)
    print(f'{sum(len(v) for v in index.values())} emblems, {len(index)} countries:',
          dict(stats))
    return 0


if __name__ == '__main__':
    sys.exit(main())
