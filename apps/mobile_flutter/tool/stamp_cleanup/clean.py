"""Vector-style clean-up of one stamp.
level (perspective) -> upsample+threshold -> despeckle -> erase patches -> trace contours,
straighten long edges, regularise ellipses -> add redrawn SVG lettering -> centre/crop -> place date.
Patch coordinates are 'levelled source pixels' (see grid.py)."""
import sys,html as html_
from common import *
RGB={TODO[i] for i in json.load(open(O+'work/rgbcand.json')) if i not in(354,362)}
MONO={'bangladesh-bd-exit','faroe-islands-fo-entry'}  # second ink was only the baked date
SS=3           # hi-res supersample relative to final
def sides(ink):
    """straight-line fit of each outer side; None if not straight"""
    h,w=ink.shape; ys,xs=np.where(ink); x0,x1,y0,y1=xs.min(),xs.max(),ys.min(),ys.max(); out={}
    def fit(u,v):
        u=np.array(u,float);v=np.array(v,float)
        if len(u)<20:return None
        best=None;rng=np.random.RandomState(1)
        for _ in range(200):
            i,j=rng.choice(len(u),2,False)
            if abs(u[i]-u[j])<.25*np.ptp(u):continue
            m=(v[j]-v[i])/(u[j]-u[i]);c=v[i]-m*u[i];n=(abs(v-m*u-c)<.9).sum()
            if best is None or n>best[0]:best=(n,m,c)
        if best is None or best[0]<.8*len(u) or abs(best[1])>.12:return None
        k=abs(v-best[1]*u-best[2])<1.0; return np.polyfit(u[k],v[k],1)
    a,b=int(x0+.22*(x1-x0)),int(x0+.78*(x1-x0)); c,d=int(y0+.25*(y1-y0)),int(y0+.75*(y1-y0))
    C=[x for x in range(a,b) if ink[:,x].any()]; Rr=[y for y in range(c,d) if ink[y].any()]
    out['t']=fit(C,[ink[:,x].argmax() for x in C]); out['b']=fit(C,[h-1-ink[::-1,x].argmax() for x in C])
    out['l']=fit(Rr,[ink[y].argmax() for y in Rr]); out['r']=fit(Rr,[w-1-ink[y,::-1].argmax() for y in Rr]); return out,(x0,y0,x1,y1)
def levelH(al,mode=None):
    """homography source->levelled (same pixel scale); mode: None auto, 'no', number=rotate degrees, or 4 points tl,tr,br,bl"""
    h,w=al.shape; I=np.eye(3)
    if mode=='no': return I,0
    if isinstance(mode,(int,float)): M=np.vstack([cv2.getRotationMatrix2D((w/2,h/2),mode,1),[0,0,1]]); return M,mode
    if mode is None:
        s,(x0,y0,x1,y1)=sides(al>110)
        if s['t'] is None or s['b'] is None: return I,0
        if s['t'][0]*0==0 and (abs(np.polyval(s['t'],(x0+x1)/2)-y0)>.06*(y1-y0)+3): return I,0
        l=s['l'] if s['l'] is not None else [0,x0]; r=s['r'] if s['r'] is not None else [0,x1]
        def X(hl,vl): # y=m x+c ; x=n y+d
            m,c=hl;n,d=vl; y=(m*d+c)/(1-m*n); return [n*y+d,y]
        q=np.float32([X(s['t'],l),X(s['t'],r),X(s['b'],r),X(s['b'],l)])
        sk=max(abs(np.degrees(np.arctan(s[k][0]))) for k in s if s[k] is not None)
        if sk<.08: return I,0
    else: q=np.float32(mode); sk=9
    X0,X1=(q[0,0]+q[3,0])/2,(q[1,0]+q[2,0])/2; Y0,Y1=(q[0,1]+q[1,1])/2,(q[2,1]+q[3,1])/2
    return cv2.getPerspectiveTransform(q,np.float32([[X0,Y0],[X1,Y0],[X1,Y1],[X0,Y1]])),round(float(sk),2)
def trace(mask,u,w):
    """u = hi-res px per source px"""
    cs,hi=cv2.findContours(mask,cv2.RETR_TREE,cv2.CHAIN_APPROX_NONE); out=np.zeros_like(mask)
    if hi is None:return out
    hi=hi[0]; dep=[0]*len(cs)
    for i in range(len(cs)):
        d,p=0,hi[i][3]
        while p>=0:d+=1;p=hi[p][3]
        dep[i]=d
    W=w*u; ells=[]
    def snap(p):
        P=p.astype(float); n=len(P); per=n; 
        if per<.5*W: return P
        # ellipse
        x0,y0=P.min(0);x1,y1=P.max(0)
        if x1-x0>.3*W and y1-y0>.2*W and n>50:
            S=P; ok=None
            for it in range(4):
                if len(S)<40: break
                (cx,cy),(a,b),an=cv2.fitEllipseDirect(np.ascontiguousarray(S.astype(np.float32)[::max(1,len(S)//3000)]))
                if not(a>0 and b>0): break
                t=np.radians(an);q=P-[cx,cy];X=q[:,0]*np.cos(t)+q[:,1]*np.sin(t);Y=-q[:,0]*np.sin(t)+q[:,1]*np.cos(t)
                r=np.hypot(X/(a/2),Y/(b/2)); R=np.hypot(X,Y); dev=abs(R-R/np.maximum(r,1e-6)); k=dev<(3 if it<2 else 1.7)*u
                S=P[k]; ok=(k,X,Y,r,(cx,cy),t)
            if ok is not None and ok[0].mean()>.62 and ((dev>1.1*u)&(dev<4.5*u)).mean()<.1:
                k,X,Y,r,c,t=ok; X2,Y2=X/r,Y/r; x=X2*np.cos(t)-Y2*np.sin(t)+c[0]; y=X2*np.sin(t)+Y2*np.cos(t)+c[1]
                wt=cv2.blur(k.astype(np.float32).reshape(-1,1),(1,int(4*u)|1),borderType=cv2.BORDER_REPLICATE).ravel()*k
                P[:,0]+=wt*(x-P[:,0]);P[:,1]+=wt*(y-P[:,1]); return P
        # straight edges
        sg=3.2*u; kz=int(sg*6)|1; ker=cv2.getGaussianKernel(kz,sg).ravel(); r=kz//2
        if n>2*kz:
            E_=np.vstack([P[-r:],P,P[:r]]); Z=np.stack([np.convolve(E_[:,j],ker,'valid') for j in(0,1)],1); dv=np.hypot(*(Z-P).T)
            wt=np.clip((.62*u-dv)/(.2*u),0,1); wt=np.minimum(wt,cv2.erode(wt.reshape(-1,1).astype(np.float32),np.ones((int(3*u)|1,1))).ravel()); wt=np.convolve(np.r_[wt[-5:],wt,wt[:5]],np.ones(11)/11,'valid'); P=P+wt[:,None]*(Z-P)
        ap=cv2.approxPolyDP(p.reshape(-1,1,2),1.15*u,True).reshape(-1,2)
        idx=sorted({int(np.where((p==a).all(1))[0][0]) for a in ap}); O=p.astype(float); HV=[]
        for a,b in zip(idx,idx[1:]+[idx[0]+n]):
            I=np.arange(a,b+1)%n; L=np.hypot(*(O[a]-O[b%n]))
            if L<.09*W or len(I)<12: continue
            g=O[I]; m=max(2,int(1.5*u)); core=g[m:-m]
            if len(core)<8: continue
            c=np.median(core,0); d=g[-1]-g[0]; ang=np.degrees(np.arctan2(d[1],d[0]))
            vx,vy,cx,cy=cv2.fitLine(core.astype(np.float32),cv2.DIST_HUBER,0,.01,.01).ravel(); A=np.degrees(np.arctan2(vy,vx))%180
            if min(A,180-A)<1.1: vx,vy=1,0
            elif abs(A-90)<1.1: vx,vy=0,1
            s=(g-[cx,cy])@np.array([vx,vy]); e=(core-[cx,cy])@np.array([-vy,vx]); t_=(core-[cx,cy])@np.array([vx,vy])
            if np.ptp(t_)<.05*W: continue
            q2=np.polyfit(t_/np.ptp(t_)*2,e,2)[0]
            if abs(q2)>.45*u: continue   # a curve, not a line
            hv=(vx,vy) in((1,0),(0,1))
            if not hv and L<.16*W: continue
            if hv: HV.append((I,vx==1,cy if vx==1 else cx,L,int(np.sign(d[0] if vx==1 else d[1])))); continue
            pr=np.array([cx,cy])+s[:,None]*[vx,vy]; dv=np.hypot(*(pr-g).T)
            k=dv<1.8*u; P[I[k]]=pr[k]
        # horizontal / vertical runs: runs of one edge that wobble are merged onto one line
        G=[]
        for I,ho,c,L,sg_ in sorted(HV,key=lambda t:-t[3]):
            for q in G:
                if q[0]==ho and q[1]==sg_ and abs(q[2]-c)<1.9*u: q[3].append((I,L,c)); break
            else: G.append([ho,sg_,c,[(I,L,c)]])
        for ho,sg_,c,M_ in G:
            ax=1 if ho else 0; c=sum(L*c_ for _,L,c_ in M_)/sum(L for _,L,_ in M_)
            if len(M_)>1:
                A_=np.concatenate([p[I][:,1-ax] for I,_,_ in M_]); k=(abs(p[:,ax]-c)<2*u)&(p[:,1-ax]>=A_.min())&(p[:,1-ax]<=A_.max()); dr=np.roll(p[:,1-ax],-int(3*u))-np.roll(p[:,1-ax],int(3*u)); k&=np.sign(dr)==sg_; P[k,ax]=c
            for I,_,_ in M_:
                k=abs(O[I][:,ax]-c)<2.1*u; P[I[k],ax]=c
        return P
    for i in sorted(range(len(cs)),key=lambda i:dep[i]):
        p=cs[i].reshape(-1,2); q=np.round(snap(p)*16).astype(np.int32).reshape(-1,1,2)
        if dep[i]%2==0: cv2.fillPoly(out,[q],255,cv2.LINE_8,4)
        else:
            cv2.fillPoly(out,[q],0,cv2.LINE_8,4); cv2.polylines(out,[q],True,255,1,cv2.LINE_8,4)
    return out
_br=None; CUR=''
def svgmask(body,w,h,s):
    """SVG body (black=ink) in levelled source coords -> uint8 ink coverage at scale s"""
    global _br
    from playwright.sync_api import sync_playwright
    import io
    if _br is None: p=sync_playwright().start(); _br=p.chromium.launch(channel='chrome').new_page(viewport=dict(width=3000,height=2400))
    W,H=int(round(w*s)),int(round(h*s)); vp=_br.viewport_size
    if W>vp['width'] or H>vp['height']: _br.set_viewport_size(dict(width=max(W,vp['width']),height=max(H,vp['height'])))
    _br.set_content(f'<body style="margin:0;background:#fff"><svg xmlns="http://www.w3.org/2000/svg" style="display:block" width="{W}" height="{H}" viewBox="0 0 {w} {h}">{body}</svg>')
    return 255-np.asarray(Image.open(io.BytesIO(_br.screenshot(clip=dict(x=0,y=0,width=W,height=H)))).convert('L'))
_tc={}
FS=150
def _word(t,k):
    """ink of a word rendered in Chrome at font size FS, baseline at a fixed row; cached on disk"""
    import hashlib
    key=json.dumps([t,sorted(k.items()),FS]); 
    if key in _tc:return _tc[key]
    fn=O+'work/tc/'+hashlib.md5(key.encode()).hexdigest()+'.png'
    if not os.path.exists(fn):
        fs=FS; W=int(fs*(len(t)*(.95+max(0,k.get('ls',0)))+2)); H=int(fs*2.6)
        svgb=f'<text x="{fs}" y="{fs*1.7}" font-size="{fs}" font-family="{k.get("f","Arial, Helvetica")}" font-weight="{k.get("w",700)}" font-style="{"italic" if k.get("it") else "normal"}" letter-spacing="{k.get("ls",0)*fs}" direction="ltr">{html_.escape(t)}</text>'
        Image.fromarray(svgmask(svgb,W,H,1)).save(fn+f'.{os.getpid()}.png'); os.replace(fn+f'.{os.getpid()}.png',fn)
    _tc[key]=np.asarray(Image.open(fn)); return _tc[key]
def textink(t,k):
    m=_word(t,k); ys,xs=np.where(m>100); c=_word('H',{a:b for a,b in k.items() if a!='ls'}); cy=np.where(c>100)[0]
    return m[ys.min():ys.max()+1,xs.min():xs.max()+1],cy.min()-ys.min(),cy.max()+1-ys.min()
def puttext(m,t,box,k,u):
    """box in px*u. default: ink fills box height; cap=1: capital height fills box, baseline at its bottom"""
    x0,y0,x1,y1=box; rot=k.get('rot',0); tsk=k['sk']*u if 'sk' in k else k.get('_sk',0); hh_=(x1-x0) if rot else (y1-y0); kk={a:k[a] for a in('f','w','it','ls','st') if a in k}; kk.setdefault('w',700 if tsk>.17*hh_ or not tsk else 400); g,ct,cb=textink(t,kk)
    if rot in(90,-90): bw,bh=y1-y0,x1-x0
    else: bw,bh=x1-x0,y1-y0
    sc=bh/(cb-ct) if k.get('cap') else bh/g.shape[0]
    w=g.shape[1]*sc; fit=k.get('fit',1)
    if bw/w<.86 and 'f' not in kk: kk['f']="'Arial Narrow'"; g,ct,cb=textink(t,kk); sc=bh/(cb-ct) if k.get('cap') else bh/g.shape[0]; w=g.shape[1]*sc
    lo,hi=k.get('str',(.72,1.28)); fx=1.0
    if fit: fx=min(max(bw/w,lo),hi)
    if w*fx>bw*k.get('over',1.0)+1: q=bw*k.get('over',1.0)/(w*fx); sc*=q; w*=q   # shrink evenly when still too wide
    W,H=max(1,int(round(w*fx))),max(1,int(round(g.shape[0]*sc))); g=cv2.resize(g,(W,H),interpolation=cv2.INTER_AREA if H<g.shape[0] else cv2.INTER_CUBIC)
    if k.get('cap'): oy=bh-cb*sc-(bh-(cb-ct)*sc)/2
    else: oy=(bh-H)/2
    ox={'l':0,'c':(bw-W)/2,'r':bw-W}[k.get('al','c')]
    tsk=min(tsk,.19*H*min(1,fx*1.02)); g,p_=weigh(g,tsk); oy-=p_; ox-=p_; H+=2*p_; W+=2*p_
    if rot==-90: g=np.rot90(g,1); X=x0+oy; Y=y1-ox-W        # reads upwards
    elif rot==90: g=np.rot90(g,-1); X=x1-oy-H; Y=y0+ox      # reads downwards
    else: X,Y=x0+ox,y0+oy
    X,Y=int(round(X)),int(round(Y)); h,w_=g.shape; a,b_=max(0,Y),max(0,X); sub=m[a:Y+h,b_:X+w_]; sub[:]=np.maximum(sub,g[a-Y:a-Y+sub.shape[0],b_-X:b_-X+sub.shape[1]])
def stroke(g):
    """typical stroke width of a mask (px)"""
    d=cv2.distanceTransform((cv2.copyMakeBorder(g,2,2,2,2,cv2.BORDER_CONSTANT)>127).astype(np.uint8),cv2.DIST_L2,5); r=(d>=cv2.dilate(d,np.ones((3,3)))-1e-3)&(d>1); return float(np.median(d[r])*2) if r.any() else 0
def weigh(g,t):
    """thicken/thin a glyph mask to stroke t (px)"""
    if not t: return g,0
    e=(t-stroke(g))/2; e=float(np.clip(e,-.25*t,.4*t))
    if abs(e)<.6: return g,0
    p=int(abs(e))+3; G=cv2.copyMakeBorder(g,p,p,p,p,cv2.BORDER_CONSTANT); b=(G>127).astype(np.uint8)
    d=cv2.distanceTransform(1-b,cv2.DIST_L2,5) if e>0 else cv2.distanceTransform(b,cv2.DIST_L2,5)
    return (np.clip((e-d+1.0) if e>0 else (d+e),0,1)*255).astype(np.uint8),p
def take(m,box,u,cut=True):
    """lift whole shapes whose middle lies in the box and that are not bigger than it"""
    X0,Y0,X1,Y1=[v*u for v in box]; n,lab,st,_=cv2.connectedComponentsWithStats((m>127).astype(np.uint8),connectivity=8); o=np.zeros_like(m)
    for i in range(1,n):
        x,y,bw,bh,_a=st[i]
        if X0<=x+bw/2<=X1 and Y0<=y+bh/2<=Y1 and bw<=1.1*(X1-X0) and bh<=1.1*(Y1-Y0): k=lab[y:y+bh,x:x+bw]==i; o[y:y+bh,x:x+bw][k]=255
    if cut: m[o>0]=0
    ys,xs=np.where(o>0)
    return o,((xs.min(),ys.min(),xs.max()+1,ys.max()+1) if len(xs) else None)
def swarc(m,o,u):
    """replace (or add) lettering that follows an ellipse. side t: over the top; b: along the bottom"""
    _,t,cx,cy,rx,ry,a0,a1,k=o; cx,cy,rx,ry=[v*u for v in(cx,cy,rx,ry)]; side=k.get('side','t'); band=k.get('band',14)*u; n,lab,st,ce=cv2.connectedComponentsWithStats((m>127).astype(np.uint8),connectivity=8); O=np.zeros_like(m); lo,hi=sorted((a0,a1))
    def ell(x,y):
        X,Y=x-cx,y-cy; r=np.hypot(X/rx,Y/ry); a=np.degrees(np.arctan2(Y/ry,X/rx)); g0=(lo+hi)/2-180; a=g0+(a-g0)%360; return a,(r-1)*np.hypot(X,Y)/np.maximum(r,1e-6)
    for i in range(1,n):
        x,y,bw,bh,_a=st[i]
        if max(bw,bh)>k.get('maxs',70)*u: continue
        A,T_=ell(np.array(x+bw/2),np.array(y+bh/2))
        if lo<=A<=hi and abs(T_)<band: q=lab[y:y+bh,x:x+bw]==i; O[y:y+bh,x:x+bw][q]=255
    sk=0
    if O.any():
        ys,xs=np.where(O>0); A,T_=ell(xs,ys); sk=stroke(O); m[O>0]=0; ex=(np.percentile(A,.1),np.percentile(A,99.9)); et=(np.percentile(T_,.35),np.percentile(T_,99.65))
    elif not k.get('add'): print('  ! arc: nothing lifted',CUR,t); 
    if not t: return
    if not O.any() or k.get('span'): ex=k.get('span') or (lo,hi); ex=tuple(sorted(ex))
    if not O.any() or 'h' in k: et=(k.get('b',0)*u,(k.get('b',0)+k['h'])*u) if side=='t' else ((k.get('b',0)-k['h'])*u,k.get('b',0)*u)
    sk=k['sk']*u if 'sk' in k else sk; h=et[1]-et[0]; base=et[0] if side=='t' else et[1]; mid=(et[0]+et[1])/2
    N=1500; th=np.radians(np.linspace(ex[0],ex[1],N) if side=='t' else np.linspace(ex[1],ex[0],N)); RX,RY=rx+mid,ry+mid; px,py=RX*np.cos(th),RY*np.sin(th); S=np.r_[0,np.cumsum(np.hypot(np.diff(px),np.diff(py)))]; L=S[-1]
    kk={a:k[a] for a in('f','w','it','ls','st') if a in k}; kk.setdefault('w',700 if sk>.14*h else 400)
    cap=k.get('cap',0); g,ct,cb=textink(t,kk); sc=h/((cb-ct) if cap else g.shape[0]); W=g.shape[1]*sc; lt,ht=k.get('str',(.7,1.25))
    if L/W<.86 and 'f' not in kk: kk['f']="'Arial Narrow'"; g,ct,cb=textink(t,kk); sc=h/((cb-ct) if cap else g.shape[0]); W=g.shape[1]*sc
    if W*ht<L and len(t)>3 and k.get('space',1): # open up letter spacing
        kk['ls']=kk.get('ls',0)+(L-W*1.06)/sc/(len(t)-1)/FS; g,ct,cb=textink(t,kk); sc=h/((cb-ct) if cap else g.shape[0]); W=g.shape[1]*sc
    fx=min(max(L/W,lt),ht)
    if W*fx>L*1.01: sc*=L/(W*fx)
    q=2 if sc<.5 else 1; g=cv2.resize(g,(max(2,int(g.shape[1]*sc*fx)),max(2,int(g.shape[0]*sc))),interpolation=cv2.INTER_AREA); bl=(cb if cap else g.shape[0]/sc)*sc
    w0=g.shape[1]; sk=min(sk,.19*(g.shape[0])*min(1,fx*1.02)); g,p=weigh(g,sk); g=cv2.copyMakeBorder(g,2,2,2,2,cv2.BORDER_CONSTANT); p+=2; G=cv2.resize(g,None,fx=3,fy=3,interpolation=cv2.INTER_CUBIC)
    cs,hh=cv2.findContours((G>127).astype(np.uint8),cv2.RETR_CCOMP,cv2.CHAIN_APPROX_NONE); off={'c':(L-w0)/2,'l':0,'r':L-w0}[k.get('al','c')]; sg=1 if side=='t' else -1
    hb=h if not cap else h
    cen=(h-(bl if cap else g.shape[0]-2*p))/2 if (bl<h*.97) else 0
    for lev in(0,1):
        for c,H_ in zip(cs,hh[0]):
            if (H_[3]<0)!=(lev==0): continue
            c=c.reshape(-1,2)/3-p; s_=c[:,0]+off; up=bl-c[:,1]+cen; T_=base+sg*up-mid; X=np.interp(s_,S,px);Y=np.interp(s_,S,py); tt=np.interp(s_,S,th)
            # extrapolate just past the ends
            nx,ny=np.cos(tt)/RX,np.sin(tt)/RY; n_=np.hypot(nx,ny); X=cx+X+nx/n_*T_; Y=cy+Y+ny/n_*T_
            cv2.fillPoly(m,[np.round(np.stack([X,Y],1)*16).astype(np.int32)],255 if lev==0 else 0,cv2.LINE_8,4)
def putmask(m,g,box):
    X,Y=int(round(box[0])),int(round(box[1])); W,H=int(round(box[2]-box[0])),int(round(box[3]-box[1])); g=cv2.resize(g,(W,H),interpolation=cv2.INTER_AREA if W<g.shape[1] else cv2.INTER_CUBIC)
    a,b_=max(0,Y),max(0,X); sub=m[a:Y+H,b_:X+W]; sub[:]=np.maximum(sub,g[a-Y:a-Y+sub.shape[0],b_-X:b_-X+sub.shape[1]])
def heal(m,m0,o,u):
    """rebuild a straight line or ring where it was cut, matching the original edges either side"""
    if o[0]=='ln':
        x0,y0,x1,y1=[v*u for v in o[1]]; hor=abs(x1-x0)>abs(y1-y0); M=m0 if hor else m0.T; OUT=m if hor else m.T
        if not hor: x0,y0,x1,y1=y0,x0,y1,x1
        tol=o[2]*u; xs=np.arange(max(0,int(x0)),min(M.shape[1],int(x1))); T_,B_,X_=[],[],[]; yc=lambda x:y0+(y1-y0)*(x-x0)/(x1-x0)
        for x in range(max(0,int(x0-25*u)),min(M.shape[1],int(x1+25*u)),2):
            c=yc(min(max(x,x0),x1)); a,b=max(0,int(c-tol)),int(c+tol)+1; col=M[max(0,a-int(5*u)):b+int(5*u),x]>127; off=max(0,a-int(5*u)); k=np.flatnonzero(np.diff(np.r_[0,col.astype(int),0])); 
            for s_,e_ in zip(k[::2],k[1::2]):
                if a<=off+(s_+e_)/2<=b and 0<e_-s_<9*u: T_.append(off+s_);B_.append(off+e_);X_.append(x);break
        if len(X_)<8: print('  ! heal: no line',CUR,o[1]); return
        T_,B_=np.array(T_,float),np.array(B_,float); th=np.median(B_-T_); g=abs((B_-T_)-th)<.25*th+1; t,b=np.median(T_[g]),np.median(B_[g])
        a0,a1=int(round(x0)),int(round(x1)); OUT[int(round(t)):int(round(b)),max(0,a0):a1]=255
    else:
        _,cx,cy,rx,ry,a0,a1,tol=o; cx,cy,rx,ry,tol=[v*u for v in(cx,cy,rx,ry,tol)]; A=np.linspace(a0-25,a1+25,900); ts=np.arange(-tol,tol,.5); I=[];Oo=[];G=[]
        for a in A:
            t=np.radians(a); n=np.array([np.cos(t)/rx,np.sin(t)/ry]); n/=np.hypot(*n); X=cx+rx*np.cos(t)+n[0]*ts; Y=cy+ry*np.sin(t)+n[1]*ts; v=m0[np.clip(Y.round().astype(int),0,m0.shape[0]-1),np.clip(X.round().astype(int),0,m0.shape[1]-1)]>127
            k=np.flatnonzero(np.diff(np.r_[0,v.astype(int),0])); r=[(s_,e_) for s_,e_ in zip(k[::2],k[1::2]) if s_>0 and e_<len(ts)]
            if len(r)==1: I.append(ts[r[0][0]]);Oo.append(ts[r[0][1]-1]);G.append(a)
        if len(G)<20: print('  ! heal: no ring',CUR,o[1:]); return
        I,Oo,G=map(np.array,(I,Oo,G)); th=np.median(Oo-I); k=abs(Oo-I-th)<.18*th+1; mid=(I+Oo)/2; k&=abs(mid-np.median(mid[k]))<2.2*u; I,Oo,G=I[k],Oo[k],G[k]; B=np.linspace(a0,a1,700); ii=np.interp(B,G,I);oo=np.interp(B,G,Oo); ii=cv2.blur(ii.reshape(-1,1),(1,31)).ravel();oo=cv2.blur(oo.reshape(-1,1),(1,31)).ravel(); t=np.radians(B); nx,ny=np.cos(t)/rx,np.sin(t)/ry; q=np.hypot(nx,ny); nx/=q;ny/=q
        po=np.r_[np.stack([cx+rx*np.cos(t)+nx*oo,cy+ry*np.sin(t)+ny*oo],1),np.stack([cx+rx*np.cos(t)+nx*ii,cy+ry*np.sin(t)+ny*ii],1)[::-1]]; cv2.fillPoly(m,[np.round(po*16).astype(np.int32)],255,cv2.LINE_8,4)
def ops(m,L,u):
    m0=m.copy()
    for o in L:
        if o[0]=='svg' and not o[1]: continue
        if o[0]=='arc': swarc(m,o,u); continue
        if o[0] in('ln','el'): heal(m,m0,o,u); continue
        if o[0]=='sw':
            _,box,t,k=o; _o,bb=take(m,box,u)
            if bb is None: print('  ! nothing lifted',CUR,box,t); bb=[v*u for v in box]
            g=k.get('grow',(0,0,0,0)); bb=(bb[0]-g[0]*u,bb[1]-g[1]*u,bb[2]+g[2]*u,bb[3]+g[3]*u)
            if t: puttext(m,t,bb,{**k,'_sk':stroke(_o) if _o.any() else 0},u)
        elif o[0]=='tx': puttext(m,o[2],[v*u for v in o[1]],o[3],u)
        elif o[0]=='lift':
            if take(m,o[1],u)[1] is None: print('  ! nothing lifted',CUR,o[1])
        elif o[0]=='mv':
            _,box,dx,dy,sc=o; g,bb=take(m,box,u)
            if bb is None: print('  ! nothing to move',CUR,box); continue
            g=g[bb[1]:bb[3],bb[0]:bb[2]]; cx,cy=(bb[0]+bb[2])/2+dx*u,(bb[1]+bb[3])/2+dy*u; sx,sy=sc if isinstance(sc,tuple) else (sc,sc); W,H=g.shape[1]*sx,g.shape[0]*sy; putmask(m,g,(cx-W/2,cy-H/2,cx+W/2,cy+H/2))
        elif o[0]=='paste': # shapes inside box of another stamp -> centred in box here
            _,src,sb,db=o; import patches; q=dict(patches.P.get(src,{})); gg=levelled(src,q if 'level' in q else {},u)[0]; gg=cv2.GaussianBlur(gg,(0,0),.34*u); mm=trace(((gg>114)*255).astype(np.uint8),u,gg.shape[1]/u); g,bb=take(mm,sb,u)
            g=g[bb[1]:bb[3],bb[0]:bb[2]]; x0,y0,x1,y1=[v*u for v in db]; sc=min((x1-x0)/g.shape[1],(y1-y0)/g.shape[0]); cx,cy=(x0+x1)/2,(y0+y1)/2; putmask(m,g,(cx-g.shape[1]*sc/2,cy-g.shape[0]*sc/2,cx+g.shape[1]*sc/2,cy+g.shape[0]*sc/2))
        elif o[0]=='er':
            e=o[1]
            if isinstance(e,str): pts=[[float(v) for v in t.split(',')] for t in re.search('points="([^"]*)"',e).group(1).split()]
            elif len(e)==4: pts=[(e[0],e[1]),(e[2],e[1]),(e[2],e[3]),(e[0],e[3])]
            else: pts=[(e[i],e[i+1]) for i in range(0,len(e),2)]
            cv2.fillPoly(m,[np.round(np.array(pts)*u*16).astype(np.int32)],0,cv2.LINE_8,4)
        elif o[0]=='svg':
            E=svgmask(o[1],m.shape[1]/u,m.shape[0]/u,u); h=min(E.shape[0],m.shape[0]);w=min(E.shape[1],m.shape[1]); m[:h,:w]=np.maximum(m[:h,:w],E[:h,:w])
    return m
def levelled(b,p,scale):
    sb=p.get('src',b); al=inkmap(sb) if p.get('rgb',sb in RGB) else rgba(sb)[...,3]
    if p.get('r90'): al=np.rot90(al,p['r90']).copy()
    h,w=al.shape; H,sk=levelH(al,p.get('level'))
    pad=p.get('pad',0)  # extra room (source px) around
    T=np.array([[scale,0,scale/2-.5+pad*scale],[0,scale,scale/2-.5+pad*scale],[0,0,1.]])@H
    W,HH=int(round((w+2*pad)*scale)),int(round((h+2*pad)*scale))
    g=cv2.warpPerspective(al.astype(np.float32),T,(W,HH),flags=cv2.INTER_CUBIC,borderValue=0)
    return g,H,sk,w+2*pad,h+2*pad,al
def placedate(al,d,opt,W):
    """choose x,y,size so both formats clear ink; returns d, problem"""
    h,w=al.shape; bad=(al>60).astype(np.uint8); f0=d[2]; f=ImageFont.truetype(AB,100); ls=.0108
    tw=max(sum(f.getlength(c)/100+ls for c in t) for t in DATES); c=.011*w
    BIG=cv2.copyMakeBorder(bad,0,0,0,0,cv2.BORDER_CONSTANT); I=cv2.integral(bad)
    cap=.72
    def free(fs,cl=c):
        bw,bh=int(tw*fs+2*cl),int(cap*fs+2*cl)
        if bw>=w or bh>=h:return None
        s=I[bh:,bw:]-I[:-bh,bw:]-I[bh:,:-bw]+I[:-bh,:-bw]; F=np.zeros((h,w),bool); F[bh//2:bh//2+s.shape[0],bw//2:bw//2+s.shape[1]]=s==0; return F
    x,y=d[0],d[1]
    if opt=='fixed': return d
    # inside a drawn box?
    n,lab,st,_=cv2.connectedComponentsWithStats(1-bad,connectivity=4); xi,yi=int(np.clip(x,0,w-1)),int(np.clip(y,0,h-1)); l=lab[yi,xi]; boxed=False
    if bad[yi,xi]==0:
        bx,by,bw,bh,ar=st[l]
        if ar>.86*bw*bh and bw<.86*w and bh<.6*h and bw>.3*w: boxed=True; x,y=bx+bw/2,by+bh/2; f0=min(max(f0,.085*w),.62*bh,(bw-2*c)/tw)
    f0=min(max(f0,.072*w),.125*w)
    for lim in (.04,.10,.2):
        fs=f0
        while fs>(.062 if lim<.2 else .04)*w:
            F=free(fs)
            if F is not None:
                yy,xx=np.where(F)
                if len(xx):
                    D=np.hypot((xx-x)*.8,yy-y); k=D.argmin()
                    if D[k]<lim*w:
                        X,Y=float(xx[k]),float(yy[k])
                        if D[k]>1: # moved: centre it in the free run vertically / horizontally where bounded nearby
                            col=F[:,int(X)]; a=b=int(Y)
                            while a>0 and col[a-1]:a-=1
                            while b<h-1 and col[b+1]:b+=1
                            if b-a<.25*h: Y=(a+b)/2
                            row=F[int(Y)]; a=b=int(X)
                            while a>0 and row[a-1]:a-=1
                            while b<w-1 and row[b+1]:b+=1
                            X=min(max(w/2 if a<=w/2<=b else (a+b)/2,X-.12*w),X+.12*w) if not boxed else (a+b)/2
                        return (X,Y,fs)
            fs*=.96
    return None
def clean(b,p):
    al0=rgba(p.get('src',b))[...,3]
    if p.get('r90'): al0=np.rot90(al0,p['r90'])
    w0=al0.shape[1]; ys,xs=np.where(al0>110); iw=xs.max()-xs.min()+1; ih=ys.max()-ys.min()+1
    inkW=p.get('inkw') or iw; inkH=p.get('inkh') or ih
    asp=inkW/inkH; target=900 if asp>1.25 else (820 if asp>.8 else 700)
    margin=.02; k=target*(1-2*margin)/inkW; u=k*SS
    g,H,sk,w,h,_=levelled(b,p,u); info=dict(level=sk)
    if p.get('redraw'): m=np.zeros((int(round(h*u)),int(round(w*u))),np.uint8)
    else:
        g=cv2.GaussianBlur(g,(0,0),p.get('blur',.34)*u); m=((g>p.get('thr',114))*255).astype(np.uint8)
        # specks
        n,lab,st,ce=cv2.connectedComponentsWithStats(m,connectivity=8); A=st[:,4]/u/u; rem=0; mm=p.get('speck',5)
        if n>1:
            big=np.where(A[1:]>p.get('tiny',1.2))[0]+1; small=[i for i in big if A[i]<mm]; tiny=np.where(A<=p.get('tiny',1.2))[0]
            for i in tiny:
                if i: m[lab==i]=0
            rem+=len([i for i in tiny if i])
            for i in small:
                x,y,bw,bh,_a=st[i]; r=int(6*u); Y0,Y1,X0,X1=max(0,y-r),y+bh+r,max(0,x-r),x+bw+r; win=lab[Y0:Y1,X0:X1]
                if not np.isin(np.unique(win),[0,i,*tiny]).all(): continue
                m[lab==i]=0; rem+=1
        info['specks']=rem
        # pin holes in solid ink
        n,lab,st,_=cv2.connectedComponentsWithStats(255-m,connectivity=4); fl=0
        for i in range(1,n):
            if st[i,4]/u/u<p.get('hole',1 if p.get('src',b) in RGB else 4):
                x,y,bw,bh,_a=st[i]; r=int(2.6*u); Y0,Y1,X0,X1=max(0,y-r),y+bh+r,max(0,x-r),x+bw+r
                w_=lab[Y0:Y1,X0:X1]; 
                if (w_[w_!=i]==0).mean()>.97: m[Y0:Y1,X0:X1][w_==i]=255; fl+=1
        info['holes']=fl
    L=p.get('ops',[]); pre=[o for o in L if o[0]=='pre']
    for o in pre: ops(m,[('er',o[1])],u)            # erased before tracing so frames straighten cleanly
    if not p.get('redraw'): m=trace(m,u,w)
    ops(m,[o for o in L if o[0]!='pre'],u)
    ys,xs=np.where(m>127); X0,X1,Y0,Y1=xs.min(),xs.max()+1,ys.min(),ys.max()+1
    mg=int(round(target*margin*SS)); WW=X1-X0+2*mg; HH=Y1-Y0+2*mg; s=SS*WW/(target*SS)  # to exact width
    c=np.zeros((HH,WW),np.uint8); c[mg:-mg,mg:-mg]=m[Y0:Y1,X0:X1]
    tw=target; th=int(round(HH*tw/WW)); a=np.asarray(Image.fromarray(c).resize((tw,th),Image.BOX if False else Image.LANCZOS)).copy(); a[a<6]=0; a[a>249]=255
    f=tw/WW
    # lost detail check
    info['scale']=round(k,2)
    M=meta(p.get('src',b)); D=M['date']; pad=p.get('pad',0)
    q=H@np.array([D['x']-.5,D['y']-.5,1]); dx,dy=q[0]/q[2]+.5+pad,q[1]/q[2]+.5+pad; dfs=D['font_size']
    opt=p.get('date')
    if opt: dx,dy=opt[0],opt[1]; dfs=opt[2] if len(opt)>2 else dfs
    tr=lambda x,y,s_:((x*u-X0+mg)*f,(y*u-Y0+mg)*f,s_*u*f)
    d=tr(dx,dy,dfs); r=placedate(a,d,'fixed' if opt and len(opt)>2 else None,tw); info['datefail']=r is None
    X,Y,F=r or d; F=round(F,2)
    out=np.zeros((th,tw,4),np.uint8); out[...,3]=a
    from inks import inks
    I=inks(p.get('src',b)); 
    if p.get('r90') or p.get('src',b) in MONO: I=sorted(I,key=lambda t:-t[1])[:1]
    if len(I)==1: out[...,:3]=I[0][0]
    else:
        raw=rgba(p.get('src',b)); lb=cv2.cvtColor(raw[...,:3].astype(np.float32)/255,cv2.COLOR_RGB2LAB)*np.float32([.45,1,1]); ce=cv2.cvtColor((np.float32([c for c,_ in I])/255).reshape(1,-1,3),cv2.COLOR_RGB2LAB).reshape(-1,3)*np.float32([.45,1,1])
        lab_=np.stack([np.linalg.norm(lb-c,axis=2) for c in ce],-1).argmin(-1).astype(np.uint8); sel=raw[...,3]>200; vote=np.stack([cv2.blur(((lab_==i)&sel).astype(np.float32),(5,5)) for i in range(len(I))],-1).argmax(-1).astype(np.uint8)
        _,nn=cv2.distanceTransformWithLabels((~sel).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL); lut=np.zeros(nn.max()+1,np.uint8); lut[nn[sel]]=vote[sel]; full=lut[nn]
        pad_=p.get('pad',0); T=np.array([[u*f,0,(pad_*u-X0+mg)*f],[0,u*f,(pad_*u-Y0+mg)*f],[0,0,1.]])@H; pl_=cv2.warpPerspective(full,T,(tw,th),flags=cv2.INTER_NEAREST,borderMode=cv2.BORDER_REPLICATE); pl_=cv2.medianBlur(pl_,7); out[...,:3]=np.uint8([c for c,_ in I])[pl_]
    info['inks']=[c for c,_ in I]
    Image.fromarray(out).save(O+f'art/{M0name(b)}',optimize=True)
    N=meta(b); N['date'].update(x=round(X,1),y=round(Y,1),rotation=0.0,font_size=F,font_weight=700,letter_spacing=round(F*.0108,4),anchor='middle'); N['image']=dict(width=tw,height=th)
    json.dump(N,open(O+f'art/{b}.json','w'),indent=2,ensure_ascii=False); info['col']=collide(a,N['date']); return info
def M0name(b): return meta(b)['png_asset']
def shape(e):
    if isinstance(e,str): return e
    if len(e)==4: return f'<rect x="{e[0]}" y="{e[1]}" width="{e[2]-e[0]}" height="{e[3]-e[1]}"/>'
    return '<polygon points="'+' '.join(f'{e[i]},{e[i+1]}' for i in range(0,len(e),2))+'"/>'
def _run(b):
    global CUR; CUR=TODO.index(b)
    import patches
    try: return b,clean(b,patches.P.get(b,{}))
    except Exception as e:
        import traceback; return b,dict(error=traceback.format_exc()[-160:])
if __name__=='__main__':
    from multiprocessing import Pool
    ids=[]
    for a in sys.argv[1:]:
        if '-' in a: x,y=a.split('-'); ids+=range(int(x),min(int(y),len(TODO)))
        else: ids.append(int(a))
    F=O+'work/clean.json'; R=json.load(open(F)) if os.path.exists(F) else {}
    with Pool(min(6,len(ids))) as pool:
        for b,r in pool.imap_unordered(_run,[TODO[i] for i in ids]):
            R[b]=r
            if r.get('error') or r.get('datefail') or max(r.get('col',[0]))>0: print(TODO.index(b),b,r)
    json.dump(R,open(F,'w'),indent=0)
