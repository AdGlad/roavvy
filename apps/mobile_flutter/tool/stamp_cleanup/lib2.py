"""patch helpers; coordinates are levelled source px"""
import math
from lib import *
HN="'Helvetica Neue'"; AN="'Arial Narrow'"; DC="'DIN Condensed'"; DA="'DIN Alternate'"; AV="'Avenir Next'"; AVC="'Avenir Next Condensed'"; TM="'Times New Roman'"; AR="'Geeza Pro'"; HNC="'Helvetica Neue'"; SF="Charter"; ROCK="Rockwell"; FUT="Futura"; GS="'Gill Sans'"; PT="'PT Sans'"
def sw(b,t,**k): return('sw',b,t,k)
def tx(b,t,**k): return('tx',b,t,k)
def lift(*b): return('lift',b)
def mv(b,dx,dy,s=1): return('mv',b,dx,dy,s)
def er(*b): return('er',b[0] if len(b)==1 else b)
def pre(*b): return('pre',b[0] if len(b)==1 else b)
def sv(*s): return('svg',''.join(s))
def paste(src,sb,db): return('paste',src,sb,db)
def sector(cx,cy,r0,r1,a0,a1):
    """band between ellipses r0=(rx,ry) and r1, parametric degrees a0..a1 (0=right, 90=down, 270=up)"""
    r0=r0 if isinstance(r0,tuple) else(r0,r0); r1=r1 if isinstance(r1,tuple) else(r1,r1); n=90; A=[math.radians(a0+(a1-a0)*i/n) for i in range(n+1)]
    pts=[(cx+r1[0]*math.cos(t),cy+r1[1]*math.sin(t)) for t in A]+[(cx+r0[0]*math.cos(t),cy+r0[1]*math.sin(t)) for t in A[::-1]]
    return '<polygon points="'+' '.join(f'{x:.2f},{y:.2f}' for x,y in pts)+'"/>'
def _len(rx,ry,a0,a1):
    n=200;A=[math.radians(a0+(a1-a0)*i/n) for i in range(n+1)];return sum(math.hypot(rx*(math.cos(q)-math.cos(p)),ry*(math.sin(q)-math.sin(p))) for p,q in zip(A,A[1:]))
def top(s,cx,cy,r,a0,a1,size,fit=True,**k):
    """text over the top, baseline on ellipse r, from angle a0 to a1 (e.g. 200..340)"""
    r=r if isinstance(r,tuple) else(r,r); L=_len(*r,a0,a1); e=(a1-a0)*.04
    return P(arc(cx,cy,r[0],r[1],a0-e,a1+e),s,size,fit=round(L,1) if fit else None,**k)
def bot(s,cx,cy,r,a0,a1,size,fit=True,**k):
    """text along the bottom reading left to right, baseline on ellipse r, from a0 (left, >90) to a1"""
    r=r if isinstance(r,tuple) else(r,r); L=_len(*r,a0,a1); e=(a0-a1)*.04
    return P(arc(cx,cy,r[0],r[1],a0+e,a1-e,0),s,size,fit=round(L,1) if fit else None,**k)
def euring(cx,cy,r,t,size=None,n=12,sr=None,w=500):
    sr=sr or r*.19
    return ''.join(star(cx+r*math.sin(2*math.pi*i/n),cy-r*math.cos(2*math.pi*i/n),sr) for i in range(n))+T(t,cx,cy+(size or r*.95)*.36,size or r*.95,w,"'Helvetica Neue', Arial")
def plane(x0,y0,x1,y1,sw=2,box=True,flip=1):
    w=x1-x0;h=y1-y0;s=min(w*.8/200,h*.72/80); return (R(x0,y0,w,h,0,sw) if box else '')+G(PLANE_SIDE,(x0+x1)/2,(y0+y1)/2+1*s,s,sx=flip).replace('stroke-width="5"',f'stroke-width="{max(5,min(1.5/s,8)):.1f}"')
def car(x0,y0,x1,y1,sw=2):
    w=x1-x0;h=y1-y0;s=min(w*.84/200,h*.74/70); b=S_('<path d="M-96 18V2C-94-6-84-9-62-11L-36-32H30L58-10C82-8 94-4 96 4V18H76M40 18H-38M-74 18H-96"/><path d="M-50-11L-31-26H-4V-11ZM4-26H27L45-11H4Z"/><circle cx="-56" cy="18" r="15"/><circle cx="58" cy="18" r="15"/>',max(5,1.4/s)); return (R(x0,y0,w,h,0,sw) if sw else '')+G(b,(x0+x1)/2,(y0+y1)/2,s)
def ship(x0,y0,x1,y1,sw=2):
    w=x1-x0;h=y1-y0;s=min(w*.84/200,h*.74/70); b=S_('<path d="M-96 0H96L78 32H-78Z"/><path d="M-66 0V-16H58V0M-44-16V-30H34V-16M-12-30V-42H10V-30"/>',max(5,1.4/s)); return (R(x0,y0,w,h,0,sw) if sw else '')+G(b,(x0+x1)/2,(y0+y1)/2+4*s,s)
def inbox(x0,y0,x1,y1,sw=2.2):
    """entry: arrow going right into an open box"""
    w=x1-x0;h=y1-y0;c=(y0+y1)/2;a=h*.2
    return S_(f'<path d="M{x0+w*.12} {c-h*.24}V{y0}H{x1}V{y1}H{x0+w*.12}V{c+h*.24}"/><path d="M{x0} {c}H{x1-w*.2}M{x1-w*.2-a} {c-a}L{x1-w*.2} {c}L{x1-w*.2-a} {c+a}"/>',sw)
def outhouse(x0,y0,x1,y1,sw=2.2):
    """exit: house shape pointing left with an arrow in it"""
    w=x1-x0;h=y1-y0;c=(y0+y1)/2;a=h*.17
    return S_(f'<path d="M{x0+w*.34} {y0}H{x1}V{y1}H{x0+w*.34}L{x0} {c}Z"/><path d="M{x1-w*.18} {c}H{x0+w*.24}M{x0+w*.24+a} {c-a}L{x0+w*.24} {c}L{x0+w*.24+a} {c+a}"/>',sw)
def frame(x0,y0,x1,y1,sw,r=0,band=3):
    """replace an outer frame (centre-line rect) with a clean one"""
    b=sw/2+band
    return [er(x0-b-6,y0-b-6,x1+b+6,y0+b),er(x0-b-6,y1-b,x1+b+6,y1+b+6),er(x0-b-6,y0-b,x0+b,y1+b),er(x1-b,y0-b,x1+b+6,y1+b)]+[sv(R(x0,y0,x1-x0,y1-y0,r,sw))]

def at(t,cx,cy,r,a0,a1,**k):
    """lettering over the top of ellipse r: replaces what is there between angles a0..a1 (180 left, 270 top, 360 right)"""
    r=r if isinstance(r,tuple) else(r,r); return('arc',t,cx,cy,r[0],r[1],a0,a1,dict(k,side='t'))
def ab(t,cx,cy,r,a0,a1,**k):
    """lettering along the bottom, read left to right; angles e.g. 20..160"""
    r=r if isinstance(r,tuple) else(r,r); return('arc',t,cx,cy,r[0],r[1],a0,a1,dict(k,side='b'))
def arc3(t,p1,p2,p3,h,**k):
    """new lettering of cap height h whose baseline passes p1 -> p2 -> p3"""
    (x1,y1),(x2,y2),(x3,y3)=p1,p2,p3; d=2*(x1*(y2-y3)+x2*(y3-y1)+x3*(y1-y2))
    cx=((x1*x1+y1*y1)*(y2-y3)+(x2*x2+y2*y2)*(y3-y1)+(x3*x3+y3*y3)*(y1-y2))/d; cy=((x1*x1+y1*y1)*(x3-x2)+(x2*x2+y2*y2)*(x1-x3)+(x3*x3+y3*y3)*(x2-x1))/d
    r=math.hypot(x1-cx,y1-cy); a=[math.degrees(math.atan2(y-cy,x-cx)) for x,y in(p1,p3)]; cw=((a[1]-a[0]+180)%360-180)>0; d_=(a[1]-a[0]+180)%360-180
    a0=a[0]%360; a1=a0+d_
    if min(a0,a1)<0: a0+=360;a1+=360
    return('arc',t,cx,cy,r,r,a0,a1,dict(k,side='t' if cw else 'b',h=h,b=0,add=1,band=.01,cap=1))
def rt(t,cx,cy,size,rot,w=500,f="'Helvetica Neue', Arial",fit=None): return T(t,cx,cy+size*.36,size,w,f,fit=fit,extra=f'transform="rotate({rot} {cx} {cy})"')
def wavy(x0,y0,x1,y1,n,m,a,sw):
    """wavy postage-style frame with n waves across and m down"""
    import numpy as np
    P_=[]
    for k in range(4):
        A,B=[((x0,y0),(x1,y0)),((x1,y0),(x1,y1)),((x1,y1),(x0,y1)),((x0,y1),(x0,y0))][k]; c=n if k%2==0 else m; dx,dy=B[0]-A[0],B[1]-A[1]; L_=math.hypot(dx,dy)
        for i in range(c*12):
            t=i/(c*12); o=a*math.sin(2*math.pi*c*t); P_.append((A[0]+dx*t-dy/L_*o,A[1]+dy*t+dx/L_*o))
    return S_('<path d="M'+'L'.join(f'{x:.1f} {y:.1f}' for x,y in P_)+'Z"/>',sw)

def ln(x0,y0,x1,y1,tol=3): return('ln',(x0,y0,x1,y1),tol)
def el(cx,cy,r,a0,a1,tol=7):
    r=r if isinstance(r,tuple) else(r,r); return('el',cx,cy,r[0],r[1],a0,a1,tol)
def box(x0,y0,x1,y1,tol=3):
    """heal all four sides of a drawn box"""
    return [ln(x0,y0,x1,y0,tol),ln(x0,y1,x1,y1,tol),ln(x0,y0,x0,y1,tol),ln(x1,y0,x1,y1,tol)]
def pl(x0,y0,x1,y1,sw=2):
    """plane picture (the one from the Czech exit stamp) in a box"""
    w,h=x1-x0,y1-y0; mx,my=w*.1,h*.16
    return ([sv(R(x0,y0,w,h,0,sw))] if sw>.1 else [])+[paste('czech-republic-cz-exit',(203,22,310,56),(x0+mx,y0+my,x1-mx,y1-my))]
