import numpy as np
def lire(f):
    L=open(f).read().split('\n'); noms=[];par=[];off=[];ch=[];pile=[];i=0
    while 'MOTION' not in L[i]:
        w=L[i].split()
        if w:
            if w[0] in('ROOT','JOINT'): noms.append(w[1]); par.append(pile[-1] if pile else -1); cour=len(noms)-1; off.append(None); ch.append([])
            elif w[0]=='End': cour=-2
            elif w[0]=='{': pile.append(cour)
            elif w[0]=='}': pile.pop()
            elif w[0]=='OFFSET' and cour>=0: off[cour]=[float(x) for x in w[1:4]]
            elif w[0]=='CHANNELS': ch[cour]=w[2:]
        i+=1
    n=int(L[i+1].split()[1]); d=np.array([np.fromstring(x,sep=' ') for x in L[i+3:i+3+n]]); return noms,np.array(par),np.array(off),ch,d
def rot(ax,a):
    c,s=np.cos(a),np.sin(a); o=np.zeros(a.shape+(3,3)); i,j={'X':(1,2),'Y':(2,0),'Z':(0,1)}[ax]; k=3-i-j
    o[...,k,k]=1;o[...,i,i]=c;o[...,j,j]=c;o[...,i,j]=-s;o[...,j,i]=s; return o
def poses(f):
    noms,par,off,ch,d=lire(f); n=len(d); R=np.zeros((n,len(noms),3,3)); P=np.zeros((n,len(noms),3)); c=0; k=0
    for j in range(len(noms)):
        l=np.broadcast_to(np.eye(3),(n,3,3)); t=np.broadcast_to(off[j],(n,3)).copy()
        for q in ch[j]:
            v=d[:,c]; c+=1
            if q.endswith('position'): t[:,'XYZ'.index(q[0])]=v
            else: l=l@rot(q[0],np.radians(v))
        if par[j]<0: R[:,j]=l; P[:,j]=t
        else: R[:,j]=R[:,par[j]]@l; P[:,j]=P[:,par[j]]+np.einsum('nij,nj->ni',R[:,par[j]],t)
    return noms,par,off,R,P/100.0
