"""The hands build.py puts on every character, with bones in the fingers. The generated
bodies come with stumpy fists, which are cut off at the wrist.

Built along the arm: l runs from the wrist to the fingertips, p to the palm's side and t
to the thumb's, in metres."""
import numpy as np

# Bone -> where it turns (l, p, t). The middle, ring and little finger share the Grip bones.
JOINTS=dict(Thumb1=(.026,.006,.026),Thumb2=(.054,.018,.050),Index1=(.090,0,.030),Index2=(.124,0,.030),Index3=(.146,0,.030),
    Grip1=(.090,0,-.008),Grip2=(.124,0,-.008),Grip3=(.146,0,-.008))
FINGERS=((.030,.163,.0098,'Index'),(.010,.171,.0100,'Grip'),(-.010,.165,.0096,'Grip'),(-.029,.150,.0086,'Grip'))      # t, tip, radius

def tube(rings,sides):
    """rings: (centre, across u, across v, weights, darkness), closed at both ends. Returns triangles (n,3), and a row per corner."""
    V=[]; W=[]; D=[]; a=np.arange(sides)*2*np.pi/sides+np.pi/sides
    for c,u,v,w,d in rings:
        V+=[np.array(c)+np.cos(q)*np.array(u)+np.sin(q)*np.array(v) for q in a]; W+=[w]*sides; D+=[d]*sides
    F=[]
    for r in range(len(rings)-1):
        for k in range(sides): i,j=r*sides+k,r*sides+(k+1)%sides; F+=[(i,j,j+sides),(i,j+sides,i+sides)]
    for r,flip in((0,1),(len(rings)-1,0)):
        V.append(np.array(rings[r][0])); W.append(rings[r][3]); D.append(rings[r][4]); m=len(V)-1
        for k in range(sides): i,j=r*sides+k,r*sides+(k+1)%sides; F.append((m,j,i) if flip else (m,i,j))
    V=np.array(V,float); F=np.array(F); q=V[F]
    if np.einsum('ij,ij->i',q[:,0],np.cross(q[:,1],q[:,2])).sum()<0: F=F[:,::-1]
    return V,F,W,D

def hand(size,wrist):
    """Positions (l,p,t), triangles, weights as dicts, and how dark (0-1) each vertex is. `wrist`
    is half the arm's thickness there (p, t)."""
    parts=[]; H={'Hand':1.}
    # Rounded box from inside the sleeve to the knuckles.
    p,t=wrist[0]/size,wrist[1]/size
    rows=[(-.035,p*.86,t*.86,0,{'ForeTwist':1.}),(-.012,p*.9,t*.9,0,{'ForeTwist':.7,'Hand':.3}),(.008,p*.84,t*.94,0,{'Hand':.8,'ForeTwist':.2}),(.030,.0165,.034,.001,H),(.055,.0165,.0405,.001,H),(.080,.0150,.0415,0,H),(.094,.0115,.0395,-.001,H),(.101,.0055,.034,-.002,H)]
    V=[];F=[];W=[];D=[]; a=np.arange(12)*np.pi/6+np.pi/12; n=12; box=lambda v,k: np.sign(v)*np.abs(v)**k
    for l,hp,ht,off,w in rows:
        for q in a: V.append((l,off+hp*box(np.sin(q),.8),ht*box(np.cos(q),.75))); W.append(w); D.append(.18 if np.sin(q)>.3 else 0)
    for r in range(len(rows)-1):
        for k in range(n): i,j=r*n+k,r*n+(k+1)%n; F+=[(i,j,j+n),(i,j+n,i+n)]
    V.append((.102,-.002,0)); W.append(H); D.append(.4)
    for k in range(n): F.append(((len(rows)-1)*n+k,(len(rows)-1)*n+(k+1)%n,len(V)-1))
    V=np.array(V); F=np.array(F); q=V[F]
    if np.einsum('ij,ij->i',q[:,0]-V.mean(0),np.cross(q[:,1]-V.mean(0),q[:,2]-V.mean(0))).sum()<0: F=F[:,::-1]
    parts.append((V,F,W,D))
    for t,tip,r,bone in FINGERS:
        a1,a2,a3=(bone+k for k in '123'); j1,j2,j3=(JOINTS[b][0] for b in(a1,a2,a3)); rows=[]
        for l,k,w,d in((j1-.014,.95,H,.5),(j1,1.08,{'Hand':.5,a1:.5},.45),(j1+.011,1.0,{a1:1.},.2),(j2-.007,.96,{a1:1.},.05),(j2,1.02,{a1:.5,a2:.5},.12),(j2+.006,.93,{a2:1.},.05),
                (j3-.005,.89,{a2:1.},.05),(j3,.92,{a2:.5,a3:.5},.12),(j3+.005,.85,{a3:1.},0),(tip-.008,.80,{a3:1.},0),(tip-.0025,.58,{a3:1.},0),(tip,.25,{a3:1.},0)):
            rows.append(((l,0,t),(0,r*k,0),(0,0,r*k),w,d))
        parts.append(tube(rows,8))
    a,b=np.array(JOINTS['Thumb1']),np.array(JOINTS['Thumb2']); d=(b-a)/np.linalg.norm(b-a); u=np.cross(d,(1,0,0)); u/=np.linalg.norm(u); v=np.cross(d,u); L=np.linalg.norm(b-a); rows=[]
    for s,r,w,k in((-.016,.011,H,.3),(0,.0150,{'Hand':.6,'Thumb1':.4},.15),(.014,.0142,{'Thumb1':1.},.05),(L-.007,.0118,{'Thumb1':1.},0),(L,.0120,{'Thumb1':.5,'Thumb2':.5},.1),(L+.007,.0112,{'Thumb2':1.},0),(L+.020,.0108,{'Thumb2':1.},0),(L+.030,.0075,{'Thumb2':1.},0),(L+.033,.003,{'Thumb2':1.},0)):
        rows.append((a+d*s,u*r,v*r,w,k))
    parts.append(tube(rows,8))
    V=[];F=[];W=[];D=[];n=0
    for v,f,w,k in parts: V.append(v); F.append(f+n); W+=w; D+=list(k); n+=len(v)
    return np.concatenate(V)*size,np.concatenate(F),W,np.array(D)
