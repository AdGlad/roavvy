"""Tunisia, redrawn from a real Tunis-Carthage exit stamp (no photo used). Run after clean.py."""
import sys,os,io,json
from common import *
sys.path.insert(0,os.path.expanduser('~/git/roavvy-m263/apps/mobile_flutter/tool/passport_stamp_art')); sys.modules.pop('lib',None)
import importlib.util
sp=importlib.util.spec_from_file_location('sl',os.path.expanduser('~/git/roavvy-m263/apps/mobile_flutter/tool/passport_stamp_art/lib.py')); L=importlib.util.module_from_spec(sp); sp.loader.exec_module(L)
from playwright.sync_api import sync_playwright
NK='Baghdad, Geeza Pro'
hexa=lambda x,y:f'<polygon points="{x-52},{y} {x-26},{y-46} {x+26},{y-46} {x+52},{y} {x+26},{y+46} {x-26},{y+46}" fill="none" stroke="#000" stroke-width="6"/>'
with sync_playwright() as p:
    br=p.chromium.launch(channel='chrome')
    for side in('entry','exit'):
        e=side=='entry'; n='45' if e else '79'; w,h=900,540
        b=L.R(8,8,884,524,0 if e else 44,8)+L.T(n,84,104,64)+L.T('دخول' if e else 'خروج',430,100,86,700,NK)+hexa(800,84)+L.star(800,84,28)
        b+=L.R(124,150,616,220,0,6)+L.G(L.PLANE_TOP,66,262,.82,90 if e else -90)+L.T(n,818,262,64,rot=-90)+hexa(84,452)+L.star(84,452,28)+L.T('تونس قرطاج',470,478,92,700,NK)
        pg=br.new_page(viewport=dict(width=w,height=h),device_scale_factor=2); pg.set_content(f'<body style="margin:0;background:#fff"><svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}">{b}</svg></body>'); pg.wait_for_timeout(100)
        g=255-np.asarray(Image.open(io.BytesIO(pg.screenshot())).convert('L').resize((w,h),Image.LANCZOS)); pg.close()
        base=f'tunisia-tn-{side}'; from inks import inks
        o=np.zeros((h,w,4),np.uint8); o[...,3]=g; o[...,:3]=sorted(inks(base),key=lambda t:-t[1])[0][0]; Image.fromarray(o).save(O+f'art/{base}.png',optimize=True)
        N=meta(base); N['date'].update(x=432.0,y=260.0,rotation=0.0,font_size=92.0,font_weight=700,letter_spacing=.9936,anchor='middle'); N['image']=dict(width=w,height=h); json.dump(N,open(O+f'art/{base}.json','w'),indent=2,ensure_ascii=False)
    br.close()
