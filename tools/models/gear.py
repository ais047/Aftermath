"""Armor that goes on over the people: plate carrier, soft vest, ballistic helmet.

    python tools/models/gear.py [look ...]

Writes assets/models/characters/gear/<look>_<item id>.glb for every look in people.PEOPLE
that can wear body armor (fitted to that look's build and clothes), and
characters/gear/<helmet id>.glb and <helmet id>_f.glb. Each is a skinned mesh on the same
bones as the bodies, so UnitModel puts it on the figure's own skeleton and it bends
with the spine and turns with the head. Flat colours, no texture painting.

The vests are built where people.py builds the trunk, before `Body.write` shortens the
part above the collarbones (and shortened the same way here). The helmet is built
where the head ends up. Needs numpy scipy pillow."""
import sys
import numpy as np
from build import BONES,OUT,rest_bones,step,write_glb
from people import COLOURS,HELMET,PEOPLE,TINTED,Body,trunk,W0
from shapes import cell,palette,rgb

COLOURS.update(coyote=rgb('8f7b58'),coyote_dark=rgb('5e4f37'),webbing=rgb('6f6046'),vest=rgb('2a2c31'),vest_dark=rgb('17181b'))

# How far each kind of top stands off the body (people.person's `loose`).
LOOSE={'shirt':(.005,.003),'uniform':(.008,.008),'sweater':(.011,.011),'hoodie':(.016,.016),'jacket':(.014,.014),'pullover':(.008,.008)}
SHORTEN=(1.43,.62)      # Body.write: above this height, the trunk is shortened by this much

class Fit:
    """Where the outside of a look's top is: its trunk outline, `big`, and how loose the top is."""
    def __init__(self,b,big,loose): self.b=b; self.big=big; self.loose=loose; self.cache={}
    def ring(self,y,gap):
        key=(round(y,4),gap)
        if key not in self.cache:
            room=self.loose*(1-.6*step(y,1.4,1.48))
            self.cache[key]=trunk(self.b,[y],self.big,room+gap,sides=240)[0]
        return self.cache[key]
    def z(self,y,x,front,gap):
        """Depth of the top in front (negative z) or behind at (x, y)."""
        r=self.ring(y,gap); half=r[(r[:,2]<0) if front else (r[:,2]>0)]; half=half[np.argsort(half[:,0])]
        return float(np.interp(x,half[:,0],half[:,2]))
    def width(self,y,gap): return float(np.abs(self.ring(y,gap)[:,0]).max())
    def deepest(self,low,high,half,front,gap):
        """How far out the top comes over a patch, for a flat plate in front of it."""
        return max(abs(self.z(y,x,front,gap)) for y in np.linspace(low,high,9) for x in np.linspace(-half,half,9))

def slab(b,outer,inner,colour,kind='trunk',crease=40):
    """A closed slab between two grids of points (rows, columns, 3) of the same shape."""
    R,C=outer.shape[:2]; V=np.concatenate([outer.reshape(-1,3),inner.reshape(-1,3)]); o=lambda r,c:r*C+c; i=lambda r,c:R*C+r*C+c; F=[]
    for r in range(R-1):
        for c in range(C-1): F+=[(o(r,c),o(r+1,c),o(r+1,c+1)),(o(r,c),o(r+1,c+1),o(r,c+1)),(i(r,c),i(r+1,c+1),i(r+1,c)),(i(r,c),i(r,c+1),i(r+1,c+1))]
    rim=[(0,c) for c in range(C)]+[(r,C-1) for r in range(1,R)]+[(R-1,c) for c in range(C-2,-1,-1)]+[(r,0) for r in range(R-2,0,-1)]
    for (r,c),(q,d) in zip(rim,rim[1:]+rim[:1]): F+=[(o(r,c),i(q,d),o(q,d)),(o(r,c),i(r,c),i(q,d))]
    F=np.array(F); faces=4*(R-1)*(C-1)
    # The rim is wound by guess: a closed surface has every edge once each way,
    # so if the rim shares an edge in the same direction as the faces, turn it.
    edges={(f[k],f[(k+1)%3]) for f in F[:faces] for k in range(3)}
    if any((f[k],f[(k+1)%3]) in edges for f in F[faces:] for k in range(3)): F[faces:]=F[faces:,::-1]
    return b.add(V,F,colour,b.weights(V,kind),crease)

def offset(points,thick,away):
    """Points of a line pushed out by `thick` along its normal, on the side `away` points to."""
    d=np.gradient(points,axis=0); n=np.cross(d,away); n=np.cross(n,d); n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-9); return points+n*thick

def resample(line,count):
    """`count` points evenly along a polyline."""
    s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(line,axis=0),axis=1))]; t=np.linspace(0,s[-1],count); return np.stack([np.interp(t,s,line[:,k]) for k in range(3)],1)

def plate_bag(b,fit,front,half,low,top,thick,colour,bow=.3,gap=.006):
    """A flat plate pocket on the chest (front) or back, tilted to lie on it top and bottom
    and clear of it between. `top(x)` is its upper edge. Returns its inner face as z(x, y)
    and its outer face the same way."""
    sign=-1 if front else 1; ys=np.linspace(low,max(top(0),top(half)),9)
    deep=np.array([max(abs(fit.z(y,x,front,gap)) for x in np.linspace(-half,half,9)) for y in ys])
    lean=(deep[-1]-deep[0])/(ys[-1]-ys[0]); base=float((deep-lean*ys).max())+gap
    inner_z=lambda x,y:sign*(base+lean*y-bow*x*x); outer_z=lambda x,y:inner_z(x,y)+sign*thick
    xs=np.linspace(-half,half,11); rows=[[(x,low+(top(x)-low)*f) for x in xs] for f in np.linspace(0,1,7)]
    inner=np.array([[(x,y,inner_z(x,y)) for x,y in row] for row in rows])
    # Rounded edges: the outer face a little smaller than the inner one.
    outer=np.array([[(x*.96,low+(y-low)*.98+.003,outer_z(x*.96,low+(y-low)*.98+.003)) for x,y in row] for row in rows])
    slab(b,outer,inner,colour); return inner_z,outer_z

def band(b,fit,s,low,high,start,end,thick,colour,gap=.008):
    """A strap round the side (s 1 right, -1 left) from `start` to `end` (x, z), hugging the top."""
    rows=[]
    for y in np.linspace(low,high,4):
        r=fit.ring(y,gap); q=r[s*r[:,0]>max(abs(start[0]),abs(end[0]))*.86]; q=q[np.argsort(q[:,2])]
        line=np.array([(start[0],y,start[1])]+[tuple(p) for p in q if start[1]+.01<p[2]<end[1]-.01]+[(end[0],y,end[1])]); rows.append(resample(line,16))
    inner=np.array(rows); outer=np.array([offset(row,thick,np.array([s,0,0])) for row in inner])
    slab(b,outer,inner,colour)

def strap(b,fit,x,width,front_start,back_end,thick,colour,gap=.007):
    """A shoulder strap at x, from (y, z) on the front over the shoulder to (y, z) on the back."""
    cols=[]
    for cx in(x-width/2,x+width/2):
        ys=np.arange(front_start[0],1.6,.006); there=[y for y in ys if fit.width(y,gap)>abs(cx)+.012]; top=there[-1]
        up=[(cx,y,fit.z(y,cx,True,gap)) for y in there if y>=front_start[0]+.02]; down=[(cx,y,fit.z(y,cx,False,gap)) for y in there[::-1] if y>=back_end[0]+.02]
        line=np.array([(cx,front_start[0],front_start[1])]+up+[(cx,top+.004,(up[-1][2]+down[0][2])/2)]+down+[(cx,back_end[0],back_end[1])]); cols.append(resample(line,24))
    inner=np.stack(cols,1); outer=np.stack([offset(inner[:,k],thick,np.array([0,1,0])) for k in range(2)],1)
    # Pushed out from the body: up on the shoulder, forwards in front, back behind.
    mid=inner.mean((0,1)); away=np.where(((outer-inner)*(inner-[0,mid[1]-.3,0])).sum(2,keepdims=True)<0,-1,1); outer=inner+(outer-inner)*away
    slab(b,outer,inner,colour)

def pouch(b,x,width,low,high,face,out,colour,flap):
    """A pouch on a plate's outer face (`face(x, y)` its depth), coming `out` (signed) from it."""
    b.solid([(x+p,y,face(x+p,y)+q) for p in(-width/2,width/2) for y in(low,high) for q in(0,out)],colour,'trunk')
    b.solid([(x+p*1.04,y,face(x+p,y)+q) for p in(-width/2,width/2) for y in(high-.032,high+.004) for q in(0,out*1.08)],flap,'trunk')

def plate_carrier(b,fit):
    w=b.woman; half=.105 if w else .128; low=1.12 if w else 1.10; back_half=half+.006
    cut=lambda x:1.40-.07*step(abs(x),.06,half)      # shooter's cut at the top corners
    back_top=lambda x:1.415-.03*step(abs(x),.07,back_half)
    front_in,face=plate_bag(b,fit,True,half,low,cut,.03,'coyote')
    back_in,_=plate_bag(b,fit,False,back_half,low+.02,back_top,.026,'coyote')
    mid=(low+1.27)/2
    for s in(1,-1):
        band(b,fit,s,low-.02,1.27,(s*(half-.012),front_in(half,mid)+.012),(s*(back_half-.012),back_in(back_half,mid)-.012),.012,'webbing')
        x=s*(.088 if w else .1); strap(b,fit,x,.042 if w else .046,(cut(x)-.02,front_in(x,cut(x))+.006),(back_top(x)-.02,back_in(x,back_top(x))-.006),.011,'coyote_dark')
    xs=(-.064,0,.064) if w else(-.078,0,.078)
    for x in xs: pouch(b,x,.054 if w else .062,low+.012,low+.11,face,-.034,'coyote','coyote_dark')
    # A small admin pouch above them, and the drag handle at the top of the back.
    pouch(b,0,.09 if w else .11,low+.125,low+.175,face,-.016,'coyote_dark','coyote_dark')
    b.solid([(x,y,back_in(0,y)+.026+q) for x in(-.03,.03) for y in(1.40,1.428) for q in(0,.014)],'webbing','trunk')

def soft_armor(b,fit):
    w=b.woman; half=.1 if w else .132; low=1.1 if w else 1.08; gap=.005; thick=.011
    def panel(front,top):
        sign=-1 if front else 1; xs=np.linspace(-half,half,13)
        inner=np.array([[(x,low+(top(x)-low)*f,fit.z(low+(top(x)-low)*f,x,front,gap)) for x in xs] for f in np.linspace(0,1,9)])
        outer=inner.copy(); outer[:,:,2]+=sign*thick; slab(b,outer,inner,'vest')
    panel(True,lambda x:1.34+.07*step(abs(x),.03,.085)); panel(False,lambda x:1.43-.02*step(abs(x),.09,half))
    for s in(1,-1):
        y=(low+.02+1.2)/2; band(b,fit,s,low+.02,1.2,(s*(half-.01),fit.z(y,s*(half-.01),True,gap)),(s*(half-.01),fit.z(y,s*(half-.01),False,gap)),.008,'vest_dark')
        x=s*(.07 if w else .08); strap(b,fit,x,.04,(1.40,fit.z(1.40,x,True,gap)),(1.40,fit.z(1.40,x,False,gap)),.009,'vest')

def helmet(b):
    """A high-cut shell over the skull, cut away over the ears, with side rails and a mount in front."""
    (c,(rx,ry,rz),(at,heights))=HELMET; c=np.array(c); n=48; a=np.arange(n)*2*np.pi/n
    rim=np.interp(np.abs((a+np.pi)%(2*np.pi)-np.pi),at,heights)
    def ring(y,grow=0.):
        """Points on the shell at a height for each point round it (y one per point)."""
        t=np.clip((y-c[1])/(ry+grow),-.98,.98); k=np.sqrt(1-t*t); return np.stack([np.sin(a)*(rx+grow)*k,y,c[2]-np.cos(a)*(rz+grow)*k],1)
    rings=[ring(rim+(c[1]+ry*.985-rim)*f**1.2) for f in np.linspace(0,1,13)]
    lip=ring(rim+.002,-.008)
    shell=b.loft([lip]+rings,['coyote_dark']+['coyote']*len(rings),'Head',caps=(False,True),crease=60)
    for s in(1,-1):      # rails along the sides
        y0,y1=1.668,1.692; k=lambda y:np.sqrt(1-((y-c[1])/ry)**2)
        b.solid([(s*(rx*k(y)+q),y,z) for y in(y0,y1) for z in(-.055,.035) for q in(-.004,.007)],'coyote_dark','Head')
    front=lambda y:c[2]-rz*np.sqrt(1-((y-c[1])/ry)**2)
    b.solid([(x,y,front(y)+q) for x in(-.019,.019) for y in(1.692,1.728) for q in(.004,-.009)],'coyote_dark','Head')
    return shell

def write(b,path):
    s=np.concatenate(b.parts); s[:,:,-1]=.88
    if b.trunk_gear: s[:,:,1]=np.where(s[:,:,1]>SHORTEN[0],SHORTEN[0]+(s[:,:,1]-SHORTEN[0])*SHORTEN[1],s[:,:,1])
    q=np.linalg.norm(np.cross(s[:,1,:3]-s[:,0,:3],s[:,2,:3]-s[:,0,:3]),axis=1); s=s[q>1e-11]; n=s[:,:,3:6]; n=n/np.linalg.norm(n,axis=2,keepdims=True)
    t=np.concatenate([s[:,:,:3],n,cell(s[:,:,6],len(COLOURS)),s[:,:,-4:],s[:,:,W0:-4]],2)
    write_glb(OUT/'characters'/'gear'/(path+'.glb'),{'Gear':t},palette(COLOURS,TINTED),.85,rest_bones(b.side,.88 if b.woman else 1.),tint=True); return len(t)

VESTS=dict(plate_carrier=plate_carrier,soft_armor=soft_armor)
HELMETS=dict(ballistic_helmet=helmet)

if __name__=='__main__':
    looks=sys.argv[1:] or list(PEOPLE)
    for look in looks:
        kw=PEOPLE[look]; w=look.endswith('_f'); loose=LOOSE[kw.get('wear','shirt')][1 if w else 0]+.004
        for item,make in VESTS.items():
            b=Body(w); b.trunk_gear=True; make(b,Fit(b,kw.get('big',1.),loose)); print(look,item,write(b,look+'_'+item),'triangles')
    if not sys.argv[1:]:
        for item,make in HELMETS.items():
            for w in(False,True): b=Body(w); b.trunk_gear=False; make(b); print(item,'woman' if w else 'man',write(b,item+('_f' if w else '')),'triangles')
