"""Plain solids in flat colours, for models written in code (furniture.py, people.py).

Metres, floor at y 0, facing -Z. Every edge is a real edge of the mesh and every colour
a cell of a small palette, so nothing has ragged paint."""
import numpy as np
from scipy.spatial import ConvexHull

def rgb(h): return tuple(int(h[i:i+2],16) for i in(0,2,4))

class Solid:
    def __init__(self,colours): self.names=list(colours); self.tris=[]; self.move=np.eye(4)
    def add(self,t,colour):
        t=np.asarray(t,float).reshape(-1,3,3)@self.move[:3,:3].T+self.move[:3,3]
        self.tris.append(np.concatenate([t,np.full((len(t),3,1),self.names.index(colour))],2)); return self
    def hull(self,points,colour):
        """A convex solid round the points."""
        p=np.asarray(points,float); h=ConvexHull(p); t=p[h.simplices]; n=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]); flip=(n*h.equations[:,:3]).sum(1)<0; t[flip]=t[flip][:,::-1]; return self.add(t,colour)
    def box(self,x,y,z,w,h,d,colour,c=.01,top=0):
        """Centred on x and z, standing on y. `c` bevels the edges, `top` draws the top in."""
        c=min(c,w*.45,h*.45,d*.45); p=[]
        for s in np.array(np.meshgrid((-1,1),(-1,1),(-1,1))).reshape(3,-1).T:
            for k in range(3) if c>0 else(0,):
                q=s*[w/2,h/2,d/2]; q-=s*c*(np.arange(3)!=k) if c>0 else 0
                q[[0,2]]-=s[[0,2]]*top*(s[1]>0); p.append(q)
        return self.hull(np.array(p)+[x,y+h/2,z],colour)
    def rod(self,x,y,z,r,h,colour,axis='y',sides=14,r2=None,c=0):
        """A cylinder or cone from (x, y, z) along an axis for h. `c` bevels its rims."""
        r2=r if r2 is None else r2; a=(np.arange(sides)+.5)*2*np.pi/sides; ring=lambda q,t:np.stack([q*np.cos(a),np.full(sides,t),q*np.sin(a)],1)
        p=np.concatenate([ring(r-c,0),ring(r2-c,h)]+([ring(r,c),ring(r2,h-c)] if c else [])); p={'y':p,'x':p[:,[1,2,0]],'z':p[:,[2,0,1]]}[axis]; return self.hull(p+[x,y,z],colour)
    def blob(self,x,y,z,rx,ry,rz,colour,seed=0,points=34,rough=.1):
        """A faceted ball, for leaves and sacks."""
        k=np.arange(points)+.5; f=np.arccos(1-2*k/points); t=np.pi*(1+5**.5)*k+seed; q=np.stack([np.cos(t)*np.sin(f),np.cos(f),np.sin(t)*np.sin(f)],1)
        q*=1-rough*np.random.default_rng(seed).random((points,1)); return self.hull(q*[rx,ry,rz]+[x,y,z],colour)
    def at(self,x=0,y=0,z=0,turn=0,tilt=0,roll=0):
        """Moves what's added next: turned about y, tipped about x, rolled about z (degrees)."""
        a,b,c=np.radians([turn,tilt,roll]); R=np.array([[np.cos(a),0,np.sin(a)],[0,1,0],[-np.sin(a),0,np.cos(a)]])@np.array([[1,0,0],[0,np.cos(b),-np.sin(b)],[0,np.sin(b),np.cos(b)]])@np.array([[np.cos(c),-np.sin(c),0],[np.sin(c),np.cos(c),0],[0,0,1]])
        self.move=np.eye(4); self.move[:3,:3]=R; self.move[:3,3]=(x,y,z); return self
    def soup(self):
        """(n, 3, position normal uv)."""
        s=np.concatenate(self.tris); n=np.cross(s[:,1,:3]-s[:,0,:3],s[:,2,:3]-s[:,0,:3]); keep=np.linalg.norm(n,axis=1)>1e-10; s,n=s[keep],n[keep]; n/=np.linalg.norm(n,axis=1,keepdims=True)
        return np.concatenate([s[:,:,:3],np.repeat(n[:,None],3,1),cell(s[:,:,3],len(self.names))],2)

def cell(index,count): return np.stack([(index+.5)/count,np.full(index.shape,.5)],-1)

def palette(colours,marked=(),mark=51):
    """The texture: 8 pixels per colour. `marked` ones can be recoloured by the game."""
    t=np.zeros((8,8*len(colours),4),'u1')
    for i,(name,c) in enumerate(colours.items()): t[:,8*i:8*i+8]=(*c,mark if name in marked else 255)
    return t
