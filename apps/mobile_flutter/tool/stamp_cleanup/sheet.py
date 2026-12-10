"""sheet.py out.png cols cell [n|o|b] idx... : contact sheet (o=old,n=new,b=both) with sample date in red"""
import sys; from common import *
def cell(b,new,cw,ch,date=True):
    im=Image.new('RGB',(cw,ch),'white')
    try: a=rgba(b,new); m=meta(b,new)
    except FileNotFoundError: return im
    al=a[...,3]; h,w=al.shape; s=min((cw-8)/w,(ch-8)/h); z=max(1,1)
    W,H=max(1,int(w*s)),max(1,int(h*s)); g=255-np.asarray(Image.fromarray(al).resize((W,H),Image.LANCZOS if s<1 else Image.BICUBIC)).astype(int)
    rgb=np.stack([g]*3,-1)
    if date:
        d=datemask((w,h),m['date'],'28 MAR 2026' if date==2 else DATES[0]); d=np.asarray(Image.fromarray(d).resize((W,H),Image.BICUBIC)).astype(int)
        rgb[...,1]-=d*rgb[...,1]//255; rgb[...,2]-=d*rgb[...,2]//255; rgb[...,0]=np.maximum(rgb[...,0],d*230//255)
    im.paste(Image.fromarray(rgb.clip(0,255).astype(np.uint8)),((cw-W)//2,(ch-H)//2)); return im
def sheet(out,cols,cw,mode,ids,ch=None):
    ch=ch or int(cw*.8); f=ImageFont.truetype(AB,15); items=[(i,n) for i in ids for n in ({'o':[0],'n':[1],'b':[0,1]}[mode])]
    rows=-(-len(items)//cols); S=Image.new('RGB',(cols*cw,rows*(ch+20)),'white'); dr=ImageDraw.Draw(S)
    for k,(i,n) in enumerate(items):
        x,y=(k%cols)*cw,(k//cols)*(ch+20); b=TODO[i]
        S.paste(cell(b,n,cw,ch,1),(x,y+20)); dr.rectangle((x,y,x+cw-1,y+ch+19),outline='#999'); dr.text((x+3,y+1),f'{i} {b[:34]}'+(' NEW' if n else ''),font=f,fill='blue')
    S.save(out)
if __name__=='__main__':
    ids=[]
    for a in sys.argv[5:]:
        if '-' in a: p,q=a.split('-'); ids+=range(int(p),min(int(q),len(TODO)))
        else: ids.append(int(a))
    sheet(sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),sys.argv[4],ids)
