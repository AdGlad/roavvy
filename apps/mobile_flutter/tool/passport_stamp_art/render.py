#!/usr/bin/env python3
"""M263: draws the passport stamps in draw*.py (approved by the owner
2026-12-10) as transparent PNGs plus date metadata.

Each is redrawn from a reference photo listed in REFERENCES.md; no photo is
used in the artwork. Needs macOS fonts, Google Chrome, and
`pip install playwright pillow numpy`. Run from apps/mobile_flutter:
    python3 tool/passport_stamp_art/render.py            # all
    python3 tool/passport_stamp_art/render.py romania    # by name
"""
import importlib
import io
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from lib import STAMPS  # noqa: E402

for mod in ("draw1", "draw2", "draw3"):
    importlib.import_module(mod)

from playwright.sync_api import sync_playwright
from PIL import Image
import numpy as np
only=set(sys.argv[1:])
with sync_playwright() as p:
    br=p.chromium.launch(channel='chrome')
    for n,s in STAMPS.items():
        if only and not any(o in n for o in only): continue
        w,h=s['w'],s['h']; svg=f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{s["body"]}</svg>'
        pg=br.new_page(viewport=dict(width=w,height=h),device_scale_factor=2); pg.set_content(f'<body style="margin:0;background:#fff">{svg}</body>'); pg.wait_for_timeout(60)
        g=Image.open(io.BytesIO(pg.screenshot())).convert('L').resize((w,h),Image.LANCZOS); pg.close()
        a=255-np.asarray(g); im=np.zeros((h,w,4),np.uint8); im[...,3]=a
        Image.fromarray(im).save(f'assets/mobile_png/{n}-v2.png',optimize=True)
        x,y,f=s['date']; json.dump(dict(name=n+'-v2',png_asset=n+'-v2.png',placeholders=dict(date='{{DATE}}',color='{{COLOR}}',date_format='{{DATE_FORMAT}}'),date=dict(x=float(x),y=float(y),rotation=0.0,font_size=float(f),font_family="'Arial Narrow', 'Helvetica Neue', Arial, sans-serif",font_weight=700,letter_spacing=round(f*.0108,4),anchor='middle',date_format='dd MMM yyyy'),image=dict(width=w,height=h)),open(f'assets/mobile_meta/{n}-v2.json','w'),indent=2)
    br.close()
print(len(STAMPS))
