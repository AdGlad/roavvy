import math,html
_n=[0]
STAMPS={}
def T(s,x,y,size,w=700,f='Arial, Helvetica',a='middle',ls=0,rot=0,fit=None,extra=''):
    r=f' transform="rotate({rot} {x} {y})"' if rot else ''
    L=f' textLength="{fit}" lengthAdjust="spacingAndGlyphs"' if fit else ''
    return f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{w}" font-family="{f}" text-anchor="{a}" letter-spacing="{ls}"{L}{r} {extra}>{html.escape(s)}</text>'
def P(d,s,size,w=700,f='Arial, Helvetica',ls=0,off='50%',a='middle',fit=None):
    _n[0]+=1;i=f'p{_n[0]}'
    L=f' textLength="{fit}" lengthAdjust="spacing"' if fit else ''
    return f'<path id="{i}" d="{d}" fill="none" stroke="none"/><text font-size="{size}" font-weight="{w}" font-family="{f}" letter-spacing="{ls}" text-anchor="{a}"{L}><textPath href="#{i}" startOffset="{off}">{html.escape(s)}</textPath></text>'
def arc(cx,cy,rx,ry,a0,a1,sweep=1):
    p=lambda t:(cx+rx*math.cos(math.radians(t)),cy+ry*math.sin(math.radians(t)))
    (x0,y0),(x1,y1)=p(a0),p(a1); big=1 if abs(a1-a0)>180 else 0
    return f'M{x0:.1f} {y0:.1f}A{rx} {ry} 0 {big} {sweep} {x1:.1f} {y1:.1f}'
def S_(body,w=7): return f'<g fill="none" stroke="#000" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round">{body}</g>'
def R(x,y,w,h,r=0,sw=7): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="none" stroke="#000" stroke-width="{sw}"/>'
def E(cx,cy,rx,ry=None,sw=7): return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry or rx}" fill="none" stroke="#000" stroke-width="{sw}"/>'
def L(x0,y0,x1,y1,sw=5,dash=''): return f'<line x1="{x0}" y1="{y0}" x2="{x1}" y2="{y1}" stroke="#000" stroke-width="{sw}" '+(f'stroke-dasharray="{dash}" stroke-linecap="round"' if dash else '')+'/>'
def G(b,x=0,y=0,s=1,rot=0,sx=1): return f'<g transform="translate({x} {y}) rotate({rot}) scale({s*sx} {s})">{b}</g>'
def star(cx,cy,r):
    return '<polygon points="'+' '.join(f'{cx+(r if i%2==0 else r*.4)*math.sin(math.pi*i/5):.1f},{cy-(r if i%2==0 else r*.4)*math.cos(math.pi*i/5):.1f}' for i in range(10))+'"/>'
# icons, centred on 0,0
PLANE_TOP='<path d="M60 0C60-5 50-8 40-8L14-8L-14-46L-26-46L-10-8L-38-8L-50-22L-60-22L-52 0L-60 22L-50 22L-38 8L-10 8L-26 46L-14 46L14 8L40 8C50 8 60 5 60 0Z"/>'
PLANE_SIDE=S_('<path d="M-100 4C-88-12-72-18-50-18L52-18L86-40L98-40L90 8C70 16 20 18-40 18C-76 18-92 14-100 4Z"/><path d="M-6-16L34-38L46-38L26-16"/><path d="M-20 8L36 36L50 36L22 8Z"/>',5)
def arrow(entry,w=7):
    return S_('<path d="M-30-12V-38H40V38H-30V12"/><path d="M-50 0H18M-6-22L18 0L-6 22"/>' if entry else '<path d="M-22-36H40V36H-22L-56 0Z"/><path d="M14 0H-38M-18-18L-38 0L-18 18"/>',w)
FLOWER=''.join(f'<g transform="rotate({i*72})">'+S_('<path d="M0 0C-26-14-30-46 2-62C28-46 24-20 0 0Z"/><path d="M0-6C-8-22-4-36 4-46"/>',3.5)+star(5,-46,4)+'</g>' for i in range(5))
PALM='<path d="M-4-6L4-6L6 34L-6 34Z"/>'+''.join(f'<path transform="rotate({a} 0 -10)" d="M0-10C6-26 18-36 34-36C24-28 14-20 0-10Z"/>' for a in (-75,-45,-15,20,55))+S_('<path d="M-46 22C-26 48 12 56 44 60"/><path d="M46 22C26 48-12 56-44 60"/><path d="M-40 50L-32 64M40 50L32 64"/>',6)
ANGKOR='<path d="M-78 40H78V30H66V14H56L50-8L42-24L34-8L28 14H20L14-18L0-48L-14-18L-20 14H-28L-34-8L-42-24L-50-8L-56 14H-66V30H-78Z"/><g fill="#fff"><rect x="-6" y="16" width="12" height="24"/><rect x="-47" y="20" width="8" height="20"/><rect x="39" y="20" width="8" height="20"/><rect x="-30" y="22" width="6" height="18"/><rect x="24" y="22" width="6" height="18"/><rect x="-10" y="-10" width="20" height="4"/></g>'
def add(name,w,h,body,date,note,ref): STAMPS[name]=dict(w=w,h=h,body=body,date=date,note=note,ref=ref)
