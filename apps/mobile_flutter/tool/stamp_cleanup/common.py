import json,os,collections,re
import numpy as np, cv2
from PIL import Image,ImageDraw,ImageFont
A=os.path.expanduser('~/git/roavvy-m263/apps/mobile_flutter/assets/')
O=os.path.expanduser('~/roavvy-stamp-cleanup/')
M=json.load(open(A+'mobile_meta/stamp_manifest.json'))
USE=collections.OrderedDict()
for k in sorted(M): USE.setdefault(M[k],[]).append(k)
BASES=list(USE)
TODO=[b for b in BASES if not b.endswith('-v2')]   # index = number used on contact sheets
AB='/System/Library/Fonts/Supplemental/Arial Bold.ttf'
def meta(b,new=False): return json.load(open((O+'art/' if new else A+'mobile_meta/')+b+'.json'))
def rgba(b,new=False):
    p=(O+'art/' if new else A+'mobile_png/')+meta(b,new)['png_asset']
    return np.asarray(Image.open(p).convert('RGBA'))
def datemask(size,d,txt,ss=2):
    """alpha of a date drawn like the app: centred at x,y"""
    w,h=size; im=Image.new('L',(int(w*ss),int(h*ss)),0); dr=ImageDraw.Draw(im)
    f=ImageFont.truetype(AB,max(4,d['font_size']*ss)); ls=d.get('letter_spacing',0)*ss
    tw=sum(f.getlength(c)+ls for c in txt)-ls; x=d['x']*ss-tw/2
    if d.get('rotation'):pass
    for c in txt: dr.text((x,d['y']*ss),c,font=f,fill=255,anchor='lm'); x+=f.getlength(c)+ls
    if d.get('rotation'): im=im.rotate(-d['rotation'],center=(d['x']*ss,d['y']*ss))
    return np.asarray(im.resize((w,h),Image.LANCZOS))
DATES=['23 SEP 26','28 MAR 2026']
def collide(al,d):
    o=[]
    for t in DATES:
        m=datemask((al.shape[1],al.shape[0]),d,t); ys,xs=np.where(m>128)
        tot=(m>128).sum() or 1; o.append(round(float(((al>100)&(m>128)).sum()/tot),4))
    return o
def inkmap(b,raw=None):
    """ink density from colour as well as alpha: light detail printed inside solid areas is opaque in alpha but white in RGB"""
    a=(rgba(b) if raw is None else raw).astype(np.float32); al=a[...,3:]/255; C=a[...,:3]*al+255*(1-al); d=(255-C).max(2); w=d.shape[1]; k=int(max(9,w*.05))|1
    solid=np.where(a[...,3]>200,d,0); ref=cv2.GaussianBlur(cv2.dilate(cv2.GaussianBlur(solid,(0,0),max(.6,w/500)),np.ones((k,k))),(0,0),k/3); ref=np.maximum(ref,np.percentile(d[a[...,3]>200],75)*.6)
    return np.clip(d/np.maximum(ref*.86,1),0,1)*255
