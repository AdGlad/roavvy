from lib2 import *
from common import TODO
P={}
def D(i,*ops,note='',flag='',kind='',spell='',baked='',**k):
    """note: what changed; flag: question for the owner; kind='redrawn' when lettering/artwork was redrawn; spell/baked: for the report"""
    o=[]
    for x in ops: o+=x if isinstance(x,list) else [x]
    P[TODO[i]]=dict(ops=o,note=note,flag=flag,kind=kind,spell=spell,baked=baked,**k)
import glob,importlib,os
for f in sorted(glob.glob(os.path.join(os.path.dirname(os.path.abspath(__file__)),'p_*.py'))): exec(compile(open(f).read(),f,'exec'))
