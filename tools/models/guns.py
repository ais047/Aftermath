"""The guns, built from plain shapes: too small and exact for image-to-3D.

    python tools/models/guns.py

Writes assets/models/weapons/<item id>.glb. The names in the game are parodies
or generic, never real ones. Measurements are centimetres, forward and up from
the point the shooting hand closes on. Each GLB also has a Suppressor part on its muzzle. UnitModel puts the support hand 34 cm
ahead on long guns, so a handguard must be there. Slightly oversized to read
from the mission camera. Needs numpy scipy pillow."""
import numpy as np
from build import OUT,write_glb

COLOURS=dict(black=(38,40,44),steel=(62,66,72),grey=(96,101,108),edge=(78,82,89),bore=(12,12,14),white=(235,235,228),wood=(134,86,52),lens=(70,130,150),red=(190,50,45),shell=(176,52,44))

def uv(colour): return np.array([(list(COLOURS).index(colour)+.5)/len(COLOURS),.5])

def slab(points,width,colour,x=0,chamfer=0.0):
    """A convex outline (forward, up) given thickness; chamfer narrows its rim."""
    p=np.array(points,float); area=np.sum(p[:,0]*np.roll(p[:,1],-1)-np.roll(p[:,0],-1)*p[:,1]); p=p if area>0 else p[::-1]
    mid=p.mean(0); rings=[]
    for at,inset in((-width/2,chamfer),(-width/2+chamfer,0),(width/2-chamfer,0),(width/2,chamfer)) if chamfer else((-width/2,0),(width/2,0)):
        away=p-mid; q=mid+away*np.maximum(1-inset/np.maximum(np.abs(away),1e-6),.1)
        rings.append(np.c_[np.full(len(q),x+at),q[:,1],-q[:,0]])
    tris=[]; n=len(p)
    for k in range(1,n-1): tris+=[[rings[0][0],rings[0][k+1],rings[0][k]],[rings[-1][0],rings[-1][k],rings[-1][k+1]]]
    for a,b in zip(rings,rings[1:]):
        for i in range(n): j=(i+1)%n; tris+=[[a[i],a[j],b[j]],[a[i],b[j],b[i]]]
    t=np.array(tris)/100; c=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]); ln=np.linalg.norm(c,axis=1); t,c=t[ln>1e-12],c[ln>1e-12]
    c/=np.linalg.norm(c,axis=1)[:,None]; out=t.mean(1)-t.reshape(-1,3).mean(0); flip=(c*out).sum(1)<0; t[flip]=t[flip][:,::-1]; c[flip]*=-1
    return np.concatenate([t,np.repeat(c[:,None],3,1),np.broadcast_to(uv(colour),(len(t),3,2))],2)

def box(f0,f1,u0,u1,w,colour,x=0,chamfer=0.0): return slab([(f0,u0),(f1,u0),(f1,u1),(f0,u1)],w,colour,x,chamfer)

def tube(f0,f1,u,r,colour,x=0,sides=8):
    """A barrel: an octagon along the gun."""
    a=(np.arange(sides)+.5)*2*np.pi/sides; ring=np.c_[x+r*np.cos(a),u+r*np.sin(a)]; t=[]
    P=lambda i,f:np.array([ring[i%sides][0],ring[i%sides][1],-f]); C=lambda f:np.array([x,u,-f])
    for i in range(sides): t+=[[P(i,f0),P(i+1,f0),P(i+1,f1)],[P(i,f0),P(i+1,f1),P(i,f1)],[C(f1),P(i,f1),P(i+1,f1)],[C(f0),P(i+1,f0),P(i,f0)]]
    t=np.array(t)/100; c=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]); c/=np.linalg.norm(c,axis=1)[:,None]
    flip=(c*(t.mean(1)-t.reshape(-1,3).mean(0))).sum(1)<0; t[flip]=t[flip][:,::-1]; c[flip]*=-1
    return np.concatenate([t,np.repeat(c[:,None],3,1),np.broadcast_to(uv(colour),(len(t),3,2))],2)

def guard(f0,f1,top,low,colour='black'):
    """Trigger guard and trigger."""
    return [box(f0,f1,low,low+.8,1.3,colour),box(f1-.8,f1,low,top,1.3,colour),slab([((f0+f1)/2-.3,top),((f0+f1)/2+.5,top),((f0+f1)/2+.9,low+1.3),((f0+f1)/2+.3,low+1.3)],.8,'steel')]

GUNS=dict(
# Cluck 19: blocky slide on a slimmer polymer frame, raked grip, square guard.
pistol=lambda:[box(-5.4,14.2,3.4,6.9,2.9,'steel',chamfer=.45),box(14.2,14.35,4.5,5.9,1.4,'bore'),
    box(2.6,6.6,5.2,6.95,2.0,'grey',x=.5),*[box(f,f+.45,3.8,6.3,3.0,'black') for f in(-4.7,-3.7,-2.7,-1.7)],
    box(-4.2,13.4,1.5,3.4,2.5,'black',chamfer=.25),box(8.2,12.6,1.2,1.5,1.8,'steel'),slab([(-6.2,2.6),(-4.2,1.2),(-4.2,3.4),(-6.0,3.4)],2.3,'black'),
    slab([(-4.4,2.4),(1.7,2.4),(-1.6,-8.3),(-7.4,-7.6)],2.8,'black',chamfer=.4),slab([(-7.7,-7.5),(-1.3,-8.2),(-1.5,-9.1),(-7.9,-8.5)],3.0,'steel'),
    *guard(.9,7.6,1.6,-1.9),box(-5.0,-4.1,6.9,7.6,1.9,'black'),box(12.7,13.3,6.9,7.6,.6,'white')],
# Stubby 9 mm: round handguard, curved magazine, folded-down stock.
smg=lambda:[box(-9,13,2.2,7.2,4.2,'steel',chamfer=.6),box(13,28,2.0,6.6,4.8,'black',chamfer=.9),tube(28,36,4.6,1.2,'steel'),tube(36,36.2,4.6,.7,'bore'),tube(13,27,7.6,.9,'steel'),
    slab([(-4,2.2),(1.6,2.2),(-.6,-8),(-5.6,-7.4)],3.0,'black',chamfer=.4),*guard(1.2,8.2,2.2,-1.6),
    slab([(8.6,2.2),(12.8,2.2),(14.4,-7),(10.4,-7.6)],2.2,'steel'),slab([(10.4,-7.6),(14.4,-7),(17.6,-14.6),(13.8,-16)],2.2,'steel'),
    box(-26,-9,5.2,6.6,1.4,'steel',x=1.5),box(-26,-9,5.2,6.6,1.4,'steel',x=-1.5),box(-27.5,-25.5,-2.5,7.4,3.6,'black',chamfer=.4),
    box(-7,-5,7.2,9.2,1.8,'black'),box(25.5,26.8,6.6,9.4,1.6,'black')],
# Pump: long barrel over a tube magazine, wooden furniture, shells on the side.
shotgun=lambda:[box(-8,14,1.8,7.0,4.0,'steel',chamfer=.6),tube(14,58,5.7,1.5,'steel'),tube(58,58.2,5.7,1.0,'bore'),tube(14,50,2.6,1.4,'black'),box(49,51,1.4,6.6,2.0,'black'),
    box(24,40,.8,4.6,4.8,'wood',chamfer=.9),*[box(f,f+.6,.7,4.7,4.9,'bore') for f in(27,30.5,34,37.2)],
    slab([(-8,6.8),(-8,1.8),(-13,-1.2),(-15,4.8)],3.4,'wood',chamfer=.5),slab([(-13.5,5.4),(-11,-1),(-30,-6.5),(-30,4.6)],3.8,'wood',chamfer=.6),box(-31.6,-30,-6.7,4.8,4.0,'black'),
    slab([(-5,1.9),(.5,1.9),(-4.5,-3.2),(-11.5,-1.6)],3.2,'wood',chamfer=.4),*guard(.6,7.6,1.9,-1.7),*[box(f,f+1.6,2.6,6.4,1.4,'shell',x=-2.5) for f in(-5,-2.8,-.6,1.6,3.8)],box(56,57,7.2,8,.7,'white')],
# Carbine: flat-top receiver, railed handguard, straight-ish magazine, red dot.
carbine=lambda:[box(-9,14,3.4,7.4,3.8,'steel',chamfer=.5),box(-6,12,1.0,3.6,3.2,'black',chamfer=.3),box(14,42,2.8,7.4,4.6,'black',chamfer=.9),box(-8,42,7.4,8.1,2.0,'steel'),
    tube(42,56,5.2,1.0,'steel'),tube(56,61,5.2,1.5,'black'),tube(61,61.2,5.2,.8,'bore'),slab([(40,8.1),(42,8.1),(41.6,11.6),(40.6,11.6)],1.4,'black'),
    slab([(-5,1.4),(.4,1.4),(-2.6,-8.6),(-7.4,-7.8)],3.0,'black',chamfer=.4),*guard(.2,6.6,1.4,-2.0),
    slab([(7.2,1.4),(12.8,1.4),(14.4,-9.4),(9.2,-10.6)],2.5,'grey'),slab([(9.2,-10.6),(14.4,-9.4),(16.2,-15),(11.4,-16.6)],2.5,'grey'),
    tube(-24,-9,5.6,1.5,'steel'),slab([(-28,7.2),(-14,7.2),(-14,3.6),(-28,-4.4)],3.6,'black',chamfer=.5),box(-29.4,-28,-4.8,7.4,3.8,'bore'),
    box(1,8.4,8.1,9.0,2.6,'black'),box(1.6,7.8,9.0,13.2,3.8,'black',chamfer=.6),box(7.8,7.95,9.9,12.4,2.5,'lens'),box(1.45,1.6,9.9,12.4,2.5,'lens')],
)

# Suppressors: a can on the muzzle, (where the muzzle is: forward, up; length, radius) in cm.
# Written as a second part, "Suppressor", that UnitModel shows when one is fitted.
SUPPRESSORS=dict(pistol=(14.35,5.2,13,1.45),smg=(36.2,4.6,17,1.75),shotgun=(58.2,5.7,21,2.4),carbine=(61.2,5.2,17,1.9))

def suppressor(f,u,length,r):
    return [tube(f-.5,f+length,u,r,'black',sides=12),tube(f+length,f+length+.2,u,r*.45,'bore'),
        tube(f+1.2,f+1.8,u,r+.12,'grey',sides=12),tube(f+length-1.6,f+length-1.0,u,r+.12,'grey',sides=12)]

if __name__=='__main__':
    palette=np.zeros((4,4*len(COLOURS),4),'u1'); palette[:,:,3]=255
    for i,c in enumerate(COLOURS.values()): palette[:,4*i:4*i+4,:3]=c
    for name,make in GUNS.items():
        s=np.concatenate(make()); write_glb(OUT/'weapons'/(name+'.glb'),{'Gun':s,'Suppressor':np.concatenate(suppressor(*SUPPRESSORS[name]))},palette); lo,hi=s[:,:,:3].min((0,1)),s[:,:,:3].max((0,1)); print(name,len(s),'triangles',(hi-lo).round(2))
