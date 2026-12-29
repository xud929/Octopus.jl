import numpy as np
from numpy.polynomial.legendre import leggauss
def panels(n,e,q,mu):
 t,w=leggauss(n)
 t=(t+1)*.5
 a=1+e*t
 b=1-e*t
 p=np.exp(-q*t*(mu/a+(1-mu)/b))*w*.5/np.sqrt(a*b)
 x,y=p/a,p/b
 return np.array([x.sum(-1),y.sum(-1),(x*t/b).sum(-1),(x*(2*q*mu*t/a-1)).sum(-1),(y*(2*q*(1-mu)*t/b-1)).sum(-1)])
q=np.linspace(0,18,73)[None,:,None]
mu=np.linspace(0,1,33)[:,None,None]
for e in (.1,.2,.25,1/3,.45,.5,.55,.6):
 ref=panels(64,e,q,mu)
 for n in (10,11,12,13,14,15,16):
    err=abs(panels(n,e,q,mu)/ref[1]).copy()
    err=abs(panels(n,e,q,mu)-ref)/ref[0]
    print(e,n,*(f'{err[:,:,:i*4+1].max():.1e}' for i in [1,2,3,4,5,6,8,10,12,14,16,18]))
