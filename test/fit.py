import numpy as np
from scipy.optimize import minimize
X=[];H=[]
L=iter(open('fit.txt'))
for l in L:
    h,m=map(int,l.split()); a=np.full((40,8),0.);M=[list(map(float,next(L).split())) for _ in range(m)]
    a[:m]=M; a[m:]=1e3; X.append(a);H.append(h)
X=np.array(X);H=np.array(H);n=len(H);mask=X[:,:,7]<900;X[~mask]=0;print(X.shape)
def f(t):
    w=np.exp(t); s=-(X@w); s[~mask]=-1e9; mx=s.max(1,keepdims=True); p=np.exp(s-mx); Z=p.sum(1,keepdims=True); p/=Z
    loss=-(s[np.arange(n),H]-mx[:,0]-np.log(Z[:,0])).mean()+1e-3*(w**2).mean()
    g=(X[np.arange(n),H]-np.einsum('nk,nkf->nf',p,X)).mean(0)*w+2e-3*w*w/8
    return loss,g
r=minimize(f,np.log([2.2,2,.3,.3,.5,.5,1,.5]),jac=True,method='L-BFGS-B',bounds=[(-5,3.5)]*8)
w=np.exp(r.x);s=-(X@w);s[~mask]=-1e9;print(r.fun,(s.argmax(1)==H).mean(),[round(float(x),3) for x in w])
