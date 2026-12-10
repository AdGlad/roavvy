from common import *
def inks(b,kmax=3):
    """ink colours of a stamp: list of (rgb, share)"""
    a=rgba(b); m=inkmap(b); sel=(a[...,3]>200)&(m>170); p=a[sel][:,:3]
    if len(p)<50: p=a[a[...,3]>200][:,:3]
    med=np.median(p,0)
    q=cv2.cvtColor((p.astype(np.float32)/255).reshape(-1,1,3),cv2.COLOR_RGB2LAB).reshape(-1,3); q=q[:: max(1,len(q)//40000)]; q2=q*np.float32([.45,1,1])
    for k in range(kmax,1,-1):
        cv2.setRNGSeed(1); _,l,c=cv2.kmeans(q2,k,None,(3,60,.1),4,cv2.KMEANS_PP_CENTERS); l=l.ravel(); sh=[(l==i).mean() for i in range(k)]
        dm=min(np.linalg.norm(c[i]-c[j]) for i in range(k) for j in range(i))
        if min(sh)>.025 and dm>26:
            r=[]; pp=p[::max(1,len(p)//40000)]
            for i in range(k): r.append(([int(v) for v in np.median(pp[l==i],0)],round(float(sh[i]),3)))
            return r
    return [([int(v) for v in med],1.0)]
if __name__=='__main__':
    R={b:inks(b) for b in TODO}; M=[b for b in TODO if len(R[b])>1]; print(len(M))
    S=Image.new('RGB',(8*245,-(-len(M)//8)*200),'white'); d=ImageDraw.Draw(S)
    for k,b in enumerate(M):
        im=Image.fromarray(rgba(b)); bg=Image.new('RGB',im.size,'white'); bg.paste(im,mask=im.getchannel('A')); bg.thumbnail((240,165)); x,y=(k%8)*245,(k//8)*200; S.paste(bg,(x,y+30)); d.text((x,y),f'{TODO.index(b)} {b[:30]}',fill='black')
        for j,(c,s) in enumerate(R[b]): d.rectangle((x+j*60,y+13,x+j*60+20,y+27),fill=tuple(c)); d.text((x+j*60+22,y+14),str(s),fill='black')
    S.save(O+'work/inks.png'); json.dump(R,open(O+'work/inks.json','w'))
