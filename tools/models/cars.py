"""The cars, built from flat panels after ComfyUI's low-poly concepts.

    python tools/models/cars.py [name ...]

Writes assets/models/vehicles/*.glb. Image-to-3D gives lumpy panels with ragged
paint; here every colour is cut into the mesh, so its edges are straight.

A car is its outline from the side (forward, up), as wide at each point as
`wide` (by height) less `nip` (by distance along). `paint` then cuts windows and
seams into the panels, and `hull` adds the parts that stick out. Metres, floor
at 0; the driver's side is -X. Written in a unit box facing -Z that Car and
kit.py stretch to size. Needs numpy scipy pillow trimesh (through build.py)."""
import json,sys
from pathlib import Path
import numpy as np
from scipy.spatial import ConvexHull
from build import MARK,OUT,write_glb

PAINT=(189,194,199)      # Car.BAKED_PAINT
COLOURS=dict(paint=PAINT,light=tuple(int(c*1.06) for c in PAINT),seam=tuple(int(c*.62) for c in PAINT),
    white=(226,229,232),white_seam=(160,165,171),black=(38,41,46),black_seam=(20,22,25),blue=(84,122,162),blue_light=(93,132,172),blue_seam=(52,80,112),
    glass=(34,43,53),trim=(50,53,59),under=(20,21,24),tyre=(33,34,38),rim=(164,169,176),hub=(208,212,217),
    lamp=(250,240,212),amber=(238,146,54),red=(196,44,42),plate=(222,225,228),seat=(74,70,68),bed=(62,68,76))
TINTED=('paint','light','seam')

def tri(points,colour,out):
    """Triangles (n, 3, x y forward) -> panels, wound so that they face `out`."""
    t=np.asarray(points,float).reshape(-1,3,3); n=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]); t=t[np.linalg.norm(n,axis=1)>1e-9].copy(); n=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0])
    flip=(n*np.broadcast_to(out,n.shape)).sum(1)<0; t[flip]=t[flip][:,::-1]
    return np.concatenate([t,np.full((len(t),3,1),list(COLOURS).index(colour))],2)      # (n, 3, x y forward colour)

def normals(s): n=np.cross(s[:,1,:3]-s[:,0,:3],s[:,2,:3]-s[:,0,:3]); return n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-12)

def split(s,line):
    """Cuts panels along a straight line or plane: the parts where line(points) >= 0, and the rest."""
    d=line(s); d[np.abs(d)<1e-7]=0; sides=[]
    for e in(d,-d):
        whole=(e>=0).all(1)&((e>0).any(1)|(e is d)); parts=[s[whole]]; extra=[]
        for i in np.where((e>0).any(1)&(e<0).any(1))[0]:
            poly=[]
            for j in range(3):
                a,b,da,db=s[i,j],s[i,(j+1)%3],e[i,j],e[i,(j+1)%3]
                if da>=0: poly.append(a)
                if da*db<0: poly.append(a+(b-a)*da/(da-db))
            extra+=[[poly[0],poly[k],poly[k+1]] for k in range(1,len(poly)-1)]
        if extra: parts.append(np.array(extra))
        sides.append(np.concatenate(parts))
    return sides

def inside(s,poly,axes):
    """The part of the panels within a convex polygon seen along one axis, and the rest."""
    p=np.array(poly,float); mid=p.mean(0); rest=[]; whole=s
    s=np.concatenate([s,np.broadcast_to(np.arange(len(s))[:,None,None],(len(s),3,1))],2)      # which panel each piece came from
    for a,b in zip(p,np.roll(p,-1,0)):
        n=np.array([a[1]-b[1],b[0]-a[0]]); n*=np.sign(n@(mid-a)); s,out=split(s,lambda q:(q[:,:,axes]-a)@n); rest.append(out)
    s=s[np.linalg.norm(np.cross(s[:,1,:3]-s[:,0,:3],s[:,2,:3]-s[:,0,:3]),axis=1)>1e-9]; cut=np.unique(s[:,0,4].round().astype(int)); rest=np.concatenate(rest)
    return s[:,:,:4],np.concatenate([np.delete(whole,cut,0),rest[np.isin(rest[:,0,4].round().astype(int),cut)][:,:,:4]])      # the rest stay in one piece

SIDE,FRONT,TOP=[2,1],[0,1],[0,2]

class Vehicle:
    def __init__(self,outline,wide,nip,colour='paint',under='under',arches=(),arch=.42,wheel=.34,bed=None):
        """`arches` are the axles; `bed` (from, to, floor) is an open cargo bed."""
        self.wide,self.nip=np.array(wide,float),np.array(sorted(nip),float); self.extra=[]; self.parts={}; self.door=None
        low=outline[0][1]; ring=[tuple(p) for p in outline]; self.well=set()
        for f in sorted(arches):
            a=np.radians([180,150,112,68,30,0]); pts=[(f+arch*np.cos(q),max(low,wheel+arch*np.sin(q)) if 0<i<5 else low) for i,q in enumerate(a)]
            ring+=pts; self.well.update(pts)
        ring=self.creased(ring); P=np.array(ring); sides=self.fill(P)
        for crease,axis in((self.wide[1:-1,0],1),(self.nip[1:-1,0],2)):
            for c in crease: sides=np.concatenate(split(sides,lambda q:q[:,:,axis]-c))
        skin=[]
        for side in(-1,1):
            t=sides.copy(); t[:,:,0]=side*self.half(t[:,:,2],t[:,:,1]); skin.append(tri(t,colour,(side,0,0)))
        area=np.sum(P[:,0]*np.roll(P[:,1],-1)-np.roll(P[:,0],-1)*P[:,1])
        for a,b in zip(P,np.roll(P,-1,0)):
            w=self.half(*a),self.half(*b); out=np.array([0,-(b-a)[0],(b-a)[1]])*np.sign(area)
            def band(x0,x1,c): skin.append(tri([[(x0*w[0],a[1],a[0]),(x1*w[0],a[1],a[0]),(x1*w[1],b[1],b[0])],[(x0*w[0],a[1],a[0]),(x1*w[1],b[1],b[0]),(x0*w[1],b[1],b[0])]],c,out))
            mid=(a+b)/2; hidden=mid[1]<=low+1e-6 or self.in_well(mid,arches,arch,wheel)
            if bed and bed[0]>mid[0]>bed[1] and out[1]>abs(out[2]) and not hidden: band(-1,-.92,colour); band(.92,1,colour)
            else: band(-1,1,under if hidden else colour)
        self.skin=np.concatenate(skin)
        if bed: self.add_bed(*bed)
    def in_well(self,p,arches,arch,wheel): return any(np.hypot(p[0]-f,p[1]-wheel)<arch+.01 and p[1]<wheel+arch+.01 for f in arches)
    def half(self,f,y): return np.interp(y,self.wide[:,0],self.wide[:,1])-np.interp(f,self.nip[:,0],self.nip[:,1])
    def creased(self,ring):
        """The outline with a point wherever the width changes slope."""
        out=[]
        for a,b in zip(ring,ring[1:]+ring[:1]):
            a,b=np.array(a),np.array(b); t=[0]
            for axis,cs in((1,self.wide[1:-1,0]),(0,self.nip[1:-1,0])): t+=[(c-a[axis])/(b[axis]-a[axis]) for c in cs if min(a[axis],b[axis])+1e-6<c<max(a[axis],b[axis])-1e-6]
            out+=[a+(b-a)*q for q in sorted(t)]
        return out
    @staticmethod
    def fill(P):
        """Ear clipping."""
        cross=lambda a,b,c:(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
        P=P if np.sum(P[:,0]*np.roll(P[:,1],-1)-np.roll(P[:,0],-1)*P[:,1])>0 else P[::-1]; left=list(range(len(P))); out=[]
        while len(left)>2:
            for k in range(len(left)):
                i,j,l=left[k-1],left[k],left[(k+1)%len(left)]; a,b,c=P[i],P[j],P[l]; turn=cross(a,b,c)
                if turn<-1e-12 or turn>1e-12 and any(min(cross(a,b,P[q]),cross(b,c,P[q]),cross(c,a,P[q]))>=-1e-12 for q in left if q not in(i,j,l)): continue
                if turn>1e-12: out.append([(0,p[1],p[0]) for p in(a,b,c)])
                left.pop(k); break
            else: raise ValueError('outline crosses itself')
        return np.array(out)
    def add_bed(self,front,back,floor):
        top=max(self.skin[(self.skin[:,:,2]<front-.1).all(1)][:,:,1].max(),floor); w=self.half(0,top)*.92; front-=.02; back+=.07
        q=lambda a,b,c,d,o,col:self.extra.append(tri([[a,b,c],[a,c,d]],col,o))
        q((-w,floor,front),(w,floor,front),(w,floor,back),(-w,floor,back),(0,1,0),'bed')
        for s in(-1,1): q((s*w,floor,front),(s*w,top,front),(s*w,top,back),(s*w,floor,back),(-s,0,0),'bed')
        for f,o in((front,-1),(back,1)): q((-w,floor,f),(w,floor,f),(w,top,f),(-w,top,f),(0,0,o),'bed')
        q((-w,top,back),(w,top,back),(w,top,back-.07),(-w,top,back-.07),(0,1,0),'trim')
        for x in np.linspace(-w,w,7)[1:-1]: self.box((x-.015,x+.015),(floor,floor+.02),(back,front),'trim')
    def paint(self,poly,colour,look=SIDE,where=None):
        """Colours a convex polygon (forward, up), or (across, up) / (across, forward) from the front or above.
        `where` picks panels by their normal (x, y, forward); `colour` may map old colours to new ones."""
        n=normals(self.skin); ok=np.abs(n[:,0])>.6 if where is None else where(n); hit,rest=inside(self.skin[ok],poly,look)
        names=list(COLOURS)
        if isinstance(colour,dict):
            was=hit[:,0,3].astype(int); hit[:,:,3]=np.array([names.index(colour.get(names[c],names[c])) for c in was])[:,None] if len(hit) else 0
        else: hit[:,:,3]=names.index(colour)
        self.skin=np.concatenate([self.skin[~ok],hit,rest]); return self
    def line(self,a,b,colours,width=.016):
        """A seam in the side panels."""
        a,b=np.array(a),np.array(b); d=(b-a)/np.linalg.norm(b-a)*width/2; n=np.array([-d[1],d[0]]); return self.paint([a+n,b+n,b-n,a-n],colours)
    def hull(self,points,colour,both=False,to=None):
        """A convex solid round the points (across, up, forward). `both` mirrors it."""
        for side in(1,-1) if both else(1,):
            p=np.array(points,float)*[side,1,1]; h=ConvexHull(p); s=tri(p[h.simplices],colour,h.equations[:,:3])
            (self.parts.setdefault(to,[]) if to else self.extra).append(s)
        return self
    def box(self,x,y,f,colour,both=False,nip=0,to=None):
        """`nip` draws in the top."""
        return self.hull([(a+(nip if a==x[0] else -nip)*(b==y[1]),b,c+(nip if c==f[0] else -nip)*(b==y[1])) for a in x for b in y for c in f],colour,both,to)
    def bumper(self,end,y,depth,out,colour,corner=.14,wrap=.3):
        """Round the front (end 1) or back (-1), from `depth` in to `out`."""
        w=self.half(end*(abs(depth)),np.mean(y))+.025; e=end; pts=[]
        for h,inset in((y[0],.02),(y[0]+.03,0),(y[1]-.03,0),(y[1],.02)):
            for s in(-1,1): pts+=[(s*(w-inset),h,e*(depth-wrap)),(s*(w-inset),h,e*(out-corner-inset)),(s*(w-corner*1.3-inset),h,e*(out-inset))]
        return self.hull(pts,colour)
    def wheels(self,arches,r,track,width=.22,steel=False):
        a=(np.arange(14)+.5)*2*np.pi/14; ring=lambda q,x,f:np.c_[np.full(14,x),r+q*np.sin(a),f+q*np.cos(a)]
        for f in arches:
            self.hull(np.r_[ring(r*.94,track-width,f),ring(r,track-width+.03,f),ring(r,track-.035,f),ring(r*.93,track,f)],'tyre',True)
            self.hull(np.r_[ring(r*.62,track-.02,f),ring(r*.58,track+.012,f)],'trim' if steel else 'rim',True)
            self.hull(np.r_[ring(r*.42,track,f),ring(r*.4,track+.014,f)],'under' if not steel else 'rim',True)
            self.hull(np.r_[ring(r*.24,track,f),ring(r*.17,track+.035,f)],'hub',True)
        return self
    def flares(self,arches,arch,wheel,colour,wide=.07,out=.03,low=.27):
        """A lip round each wheel arch."""
        a=np.radians([174,150,112,68,30,6])
        for f in arches:
            p=lambda r,q,x:(x,max(low,wheel+r*np.sin(q)),f+r*np.cos(q))
            for q0,q1 in zip(a,a[1:]):
                pts=[]
                for q in(q0,q1):
                    for r in(arch-.01,arch+wide):
                        _,y,g=p(r,q,0); w=self.half(g,y); pts+=[(w-.05,y,g),(w+(out if r<arch else out*.55),y,g)]
                self.hull(pts,colour,True)
        return self
    def cut_door(self,poly,thick=.07):
        """Takes the driver's door out of the skin, with an inner face and a rim."""
        n=normals(self.skin); left=n[:,0]<-.6; door,rest=inside(self.skin[left],poly,SIDE); self.skin=np.concatenate([self.skin[~left],rest])
        inner=door[:,::-1].copy(); inner[:,:,0]+=thick; glass=list(COLOURS).index('glass'); inner[:,:,3]=np.where(inner[:,:,3]==glass,glass,list(COLOURS).index('trim'))
        ring=self.creased([tuple(p) for p in poly]); rim=[]; mid=np.mean(ring,0)
        for a,b in zip(ring,ring[1:]+ring[:1]):
            A,B=[(-self.half(*p),p[1],p[0]) for p in(a,b)]; A2,B2=[(p[0]+thick,*p[1:]) for p in(A,B)]; o=(a+b)/2-mid; rim.append(tri([[A,B,B2],[A,B2,A2]],'trim',(0,o[1],o[0])))
        self.parts.setdefault('Door',[]).extend([door,inner,*rim]); return self
    def write(self,name,size):
        """`size` is the box (across, up, along) that becomes a unit box."""
        size=np.array(size); parts={'Body':np.concatenate([self.skin,*self.extra]),**{k:np.concatenate(v) for k,v in self.parts.items()}}; out={}
        for k,s in parts.items():
            p=s[:,:,:3]*[1,1,-1]; n=normals(s)*[1,1,-1]*size; n/=np.linalg.norm(n,axis=1,keepdims=True); p=(p/size)[:,::-1]
            uv=np.stack([(s[:,:,3]+.5)/len(COLOURS),np.full(s.shape[:2],.5)],2); out[k]=np.concatenate([p,np.repeat(n[:,None],3,1),uv],2)
        palette=np.zeros((8,8*len(COLOURS),4),'u1')
        for i,(c,rgb) in enumerate(COLOURS.items()): palette[:,8*i:8*i+8]=(*rgb,MARK if c in TINTED else 255)
        write_glb(OUT/'vehicles'/(name+'.glb'),out,palette,.5); return sum(map(len,out.values()))

UP=lambda n:n[:,1]>.35
WINDSCREEN=lambda n:(n[:,2]>.35)&(n[:,1]>.2)
REAR=lambda n:(n[:,2]<-.35)&(n[:,1]>.2)

def car(police):
    """The four-door, as a family car or a patrol car."""
    axles=(1.36,-1.34); c=Vehicle([(2.06,.27),(2.14,.50),(2.10,.72),(1.98,.79),(.80,.95),(.14,1.40),(-.02,1.45),(-.74,1.45),(-.88,1.41),(-1.40,.99),(-1.98,.95),(-2.10,.87),(-2.14,.52),(-2.06,.29),(-2.0,.27)],
        wide=[(.27,.83),(.52,.925),(.76,.925),(.95,.865),(1.41,.655),(1.45,.60)],nip=[(-2.2,.10),(-1.75,.03),(-1.4,0),(1.4,0),(1.75,.03),(2.2,.13)],arches=axles,colour='black' if police else 'paint')
    skin,seam=('black',dict(black='black_seam',white='white_seam')) if police else('light',dict(paint='seam'))
    if police:      # white doors and roof
        white=dict(black='white')
        c.paint([(.74,.27),(.74,.95),(-1.0,.95),(-1.0,.80),(-.90,.27)],white); c.paint([(.86,.9499),(0,1.46),(-.8,1.46),(-1.5,.9499)],white)
        c.paint([(-1,.9501),(1,.9501),(1,1.5),(-1,1.5)],white,FRONT,lambda n:(np.abs(n[:,0])<.6))
        c.paint([(-1,-1.43),(1,-1.43),(1,-3),(-1,-3)],dict(white='black'),TOP,UP)
    c.paint([(-.76,.995),(.76,.995),(.60,1.375),(-.60,1.375)],'glass',FRONT,WINDSCREEN); c.paint([(-.75,1.035),(.75,1.035),(.60,1.375),(-.60,1.375)],'glass',FRONT,REAR)
    c.paint([(.60,.985),(.07,1.365),(-.29,1.365),(-.29,.985)],'glass'); c.paint([(-.41,.985),(-.41,1.365),(-.80,1.365),(-.97,1.228),(-.97,.985)],'glass'); c.paint([(-1.01,.985),(-1.01,1.196),(-1.275,.985)],'glass')
    for a,b in(((.72,.34),(.72,.945)),((-.35,.34),(-.35,1.40)),((-.93,.72),(-1.12,.96)),((.72,.50),(-.90,.50))): c.line(a,b,seam)
    if not police: c.paint([(-.66,1.72),(.66,1.72),(.74,.86),(-.74,.86)],dict(paint='light'),TOP,UP)
    # Front: lamps wrapping the corner, grille, bumper.
    c.bumper(1,(.28,.53),1.98,2.2,'black' if police else 'paint'); c.bumper(-1,(.30,.55),1.98,2.2,'black' if police else 'paint')
    c.hull([(.47,.57,2.10),(.47,.71,2.06),(.80,.57,2.15),(.80,.71,2.11),(.47,.57,2.15),(.47,.71,2.11),(.86,.57,1.95),(.84,.71,1.95)],'lamp',True)
    c.hull([(.845,.575,2.11),(.835,.705,2.08),(.80,.575,1.9),(.80,.705,1.9),(.885,.575,1.92),(.88,.705,1.90)],'amber',True)
    c.box((-.40,.40),(.56,.72),(2.0,2.155),'trim' if police else 'rim'); c.box((-.37,.37),(.585,.70),(2.0,2.162),'under')
    for y in(.615,.655): c.box((-.37,.37),(y,y+.012),(2.0,2.168),'trim')
    c.box((-.17,.17),(.36,.46),(2.1,2.21),'plate'); c.box((-.17,.17),(.62,.72),(-2.15,-2.0),'plate')
    c.hull([(.45,.64,-2.0),(.45,.83,-2.0),(.45,.64,-2.15),(.45,.83,-2.13),(.86,.64,-2.13),(.845,.83,-2.11),(.905,.64,-1.93),(.885,.83,-1.93)],'red',True)
    c.hull([(.45,.60,-2.0),(.45,.635,-2.0),(.45,.60,-2.155),(.45,.635,-2.15),(.86,.60,-2.14),(.86,.635,-2.135),(.905,.60,-1.93),(.905,.635,-1.93)],'amber',True)
    c.flares(axles,.42,.34,skin); c.wheels(axles,.34,.90,steel=police)
    c.hull([(x,y,f) for x in(-.85,.85) for y in(.27,.34) for f in(.86,-.86)],'trim')
    mirror=[(.84,1.00,.50),(.84,1.05,.60),(1.0,.965,.58),(1.0,1.12,.56),(1.0,.965,.50),(1.0,1.12,.50),(.90,1.12,.50),(.90,.97,.58)]; dark='trim' if police else 'paint'
    c.hull(mirror,dark); c.hull([(-x,y,f) for x,y,f in mirror],dark,to='Door')
    for f in(-.20,-.90):
        for s in(1,-1): c.box(tuple(sorted((s*.89,s*.935))),(.83,.865),(f-.07,f+.07),'trim',to='Door' if s<0 and f>-.5 else None)
    c.cut_door([(.71,.35),(.71,.945),(.10,1.395),(-.345,1.395),(-.345,.35)])
    # What the open door shows.
    c.box((-.78,.78),(.28,.36),(-1.0,.95),'under'); c.box((-.78,.78),(.36,.92),(.66,.9),'under'); c.box((-.78,.78),(.36,.90),(-1.0,-.80),'seat')
    for x in(-.42,.42): c.box((x-.25,x+.25),(.36,.58),(-.32,.28),'seat',nip=.02); c.hull([(x+a,y,f) for a in(-.24,.24) for y,f in((.5,-.2),(.5,-.36),(1.14,-.40),(1.14,-.5))],'seat')
    if police:
        for x in(-.30,.30): c.hull([(x+a,y,f) for a in(-.035,.035) for y,f in((.30,2.16),(.30,2.23),(.62,2.18),(.62,2.26),(.76,2.10),(.78,2.17))],'trim')
        c.box((-.36,.36),(.70,.77),(2.11,2.19),'trim'); c.box((-.36,.36),(.48,.54),(2.18,2.24),'trim')
        c.box((-.60,.60),(1.47,1.505),(-.50,-.22),'rim'); c.box((-.5,.5),(1.44,1.48),(-.42,-.30),'under')
        c.box((-.15,.15),(1.505,1.60),(-.48,-.24),'plate',nip=.015)
        for s,part in((1,'LightRed'),(-1,'LightBlue')): c.hull([(s*x,y,f) for x,y,a,b in((.15,1.505,-.49,-.23),(.59,1.505,-.49,-.23),(.15,1.605,-.46,-.26),(.54,1.605,-.46,-.26)) for f in(a,b)],'red',to=part)
    return c

def pickup():
    axles=(1.52,-1.42); c=Vehicle([(2.28,.40),(2.32,.60),(2.28,.94),(2.14,1.02),(.96,1.12),(.44,1.70),(.30,1.75),(-.34,1.75),(-.46,1.70),(-.54,1.16),(-.56,1.16),(-2.34,1.16),(-2.36,.60),(-2.32,.42),(-2.3,.40)],
        wide=[(.40,.86),(.62,.94),(1.0,.94),(1.16,.89),(1.70,.71),(1.75,.66)],nip=[(-2.4,.03),(-2.1,0),(1.7,0),(2.0,.03),(2.4,.10)],arches=axles,arch=.47,wheel=.39,colour='blue',bed=(-.55,-2.3,.88))
    seam=dict(blue='blue_seam',blue_light='blue_seam')
    c.paint([(-.78,1.17),(.78,1.17),(.65,1.655),(-.65,1.655)],'glass',FRONT,WINDSCREEN); c.paint([(-.72,1.25),(.72,1.25),(.63,1.64),(-.63,1.64)],'glass',FRONT,lambda n:(n[:,2]<-.6))
    c.paint([(.78,1.17),(.37,1.645),(-.34,1.645),(-.38,1.17)],'glass')
    for a,b in(((.90,.50),(.90,1.13)),((-.45,.50),(-.45,1.15)),((-.545,.46),(-.545,1.16)),((.90,.68),(-.45,.68))): c.line(a,b,seam)
    c.paint([(-.68,2.05),(.68,2.05),(.74,1.05),(-.74,1.05)],dict(blue='blue_light'),TOP,UP)
    c.bumper(1,(.42,.62),2.2,2.40,'trim'); c.bumper(-1,(.44,.62),2.2,2.40,'trim',wrap=.12)
    c.box((-.82,.82),(.66,.93),(2.0,2.325),'trim'); c.box((-.46,.46),(.69,.90),(2.0,2.335),'under')
    for y in(.74,.80,.86): c.box((-.46,.46),(y,y+.02),(2.0,2.345),'trim')
    c.box((.50,.74),(.69,.90),(2.0,2.345),'lamp',True); c.hull([(.75,y,f) for y in(.69,.90) for f in(2.0,2.335)]+[(.89,y,f) for y in(.69,.90) for f in(2.0,2.24)],'amber',True)
    c.box((-.17,.17),(.46,.57),(2.3,2.41),'plate'); c.box((-.17,.17),(.47,.58),(-2.41,-2.3),'plate')
    c.box((.80,.955),(.74,1.06),(-2.385,-2.22),'red',True); c.box((-.16,.16),(1.02,1.07),(-2.38,-2.3),'trim')
    c.flares(axles,.47,.39,'blue_light',.09,.05,.41); c.wheels(axles,.39,.95,.26)
    c.hull([(x,y,f) for x in(-.87,.87) for y in(.37,.46) for f in(.98,-.90)],'trim')
    c.hull([(.86,1.18,.62),(.86,1.25,.72),(1.05,1.14,.72),(1.05,1.34,.70),(1.05,1.14,.62),(1.05,1.34,.62),(.94,1.34,.62),(.94,1.14,.72)],'trim',True)
    c.box((.90,.965),(1.02,1.06),(-.36,-.20),'trim',True); return c

def van():
    axles=(1.50,-1.46); c=Vehicle([(2.30,.36),(2.35,.58),(2.31,.90),(2.18,1.02),(1.62,1.22),(1.02,2.02),(.84,2.13),(-2.22,2.13),(-2.32,2.06),(-2.36,.60),(-2.32,.38),(-2.3,.36)],
        wide=[(.36,.88),(.60,.955),(1.15,.955),(2.0,.86),(2.13,.75)],nip=[(-2.4,.04),(-2.2,0),(1.3,0),(1.75,.03),(2.4,.14)],arches=axles,arch=.45,wheel=.36,colour='white')
    seam=dict(white='white_seam')
    c.paint([(-.79,1.27),(.79,1.27),(.74,1.95),(-.74,1.95)],'glass',FRONT,WINDSCREEN); c.paint([(1.42,1.24),(1.00,1.82),(.46,1.82),(.46,1.24)],'glass')
    for x in(-1,1): c.paint([(x*.10,1.35),(x*.70,1.35),(x*.66,1.86),(x*.10,1.86)],'glass',FRONT,lambda n:n[:,2]<-.6)
    for a,b in(((.36,.50),(.36,1.94)),((1.50,.84),(1.50,1.20)),((-.82,.50),(-.82,1.94)),((-2.12,.98),(-2.12,1.94)),((.36,1.94),(-2.12,1.94))): c.line(a,b,seam)
    c.line((-.82,1.13),(-2.12,1.13),'trim',.035); c.paint([(1.04,.46),(1.04,.66),(-1.0,.66),(-1.0,.46)],'trim'); c.paint([(-1.92,.46),(-1.92,.66),(-2.4,.66),(-2.4,.46)],'trim')
    c.paint([(-.008,.6),(.008,.6),(.008,2.05),(-.008,2.05)],seam,FRONT,lambda n:n[:,2]<-.6)
    c.bumper(1,(.36,.64),2.2,2.40,'trim'); c.bumper(-1,(.38,.60),2.2,2.40,'trim')
    c.box((-.42,.42),(.69,.90),(2.0,2.335),'under')
    for y in(.74,.80,.86): c.box((-.42,.42),(y,y+.02),(2.0,2.345),'trim')
    c.hull([(x,y,f) for x in(.45,.80) for y,f in((.67,2.1),(.93,2.1),(.67,2.35),(.93,2.315))],'trim',True)
    c.hull([(.48,.70,2.36),(.48,.90,2.33),(.765,.70,2.36),(.765,.90,2.33),(.48,.70,2.1),(.48,.90,2.1),(.80,.70,2.1),(.80,.90,2.1)],'lamp',True)
    c.hull([(.80,.70,2.34),(.80,.90,2.31),(.76,.70,2.05),(.76,.90,2.05),(.925,.70,2.10),(.92,.90,2.10)],'amber',True)
    c.box((-.17,.17),(.44,.55),(2.3,2.41),'plate'); c.box((.1,.4),(.72,.83),(-2.375,-2.3),'plate')
    c.box((.80,.945),(.78,1.30),(-2.375,-2.22),'red',True); c.box((.80,.945),(.68,.775),(-2.375,-2.22),'amber',True)
    c.wheels(axles,.36,.95,.24); c.flares(axles,.45,.36,'trim',.06,.025,.38)
    c.hull([(.92,1.28,1.14),(.92,1.36,1.24),(1.09,1.24,1.24),(1.09,1.56,1.22),(1.09,1.24,1.14),(1.09,1.56,1.14),(.98,1.56,1.14),(.98,1.24,1.24)],'trim',True)
    for f in(.50,-.72): c.box((.93,.985),(1.06,1.10),(f-.08,f+.08),'trim',True)
    return c

# What to build, and the box it fills.
CARS=dict(sedan=(lambda:car(False),(2.128,1.5,4.4)),cruiser=(lambda:car(True),(2.128,1.5,4.4)),pickup_truck=(pickup,(2.2,1.8,4.8)),van=(van,(2.2,2.2,4.8)))

if __name__=='__main__':
    book=Path(__file__).with_name('sizes.json'); sizes=json.loads(book.read_text())
    for name in sys.argv[1:] or CARS:
        make,size=CARS[name]; print(name,make().write(name,size),'triangles'); sizes[name]=[round(s/max(size),3) for s in size]
    book.write_text(json.dumps(dict(sorted(sizes.items())),indent=1)+'\n')
