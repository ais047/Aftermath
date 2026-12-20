"""Raw Hunyuan mesh + concept picture(s) -> low-poly mesh with a baked texture.

The concept's camera is unknown, so it is fitted by matching silhouettes. The
picture is projected through it; what it can't see is filled from the mirrored
side (furniture and cars are symmetric), then from the nearest seen surface."""
import numpy as np,trimesh,xatlas,fast_simplification as fs
from PIL import Image
from scipy import ndimage as nd
from scipy.optimize import minimize
from scipy.spatial import cKDTree

def load(path):
    m=trimesh.load(path,force='mesh',process=True)
    parts=m.split(only_watertight=False)
    if len(parts)>1:
        big=max(len(p.faces) for p in parts); m=trimesh.util.concatenate([p for p in parts if len(p.faces)>big*.01])
    v=np.array(m.vertices); v-=(v.min(0)+v.max(0))/2; v/=np.ptp(v,axis=0).max()
    return trimesh.Trimesh(v,m.faces,process=False)

def decimate(m,n):
    v,f=np.asarray(m.vertices,'f4'),np.asarray(m.faces)
    for agg in(3,6,9):      # gentle first; harder only if it stalls above the target
        v,f=fs.simplify(v,f,target_count=n,agg=agg)
        if len(f)<n*1.15: break
    return trimesh.Trimesh(v,f,process=True)

def smooth(m,rounds=12):
    """Irons out the mesh generator's ripples; edges survive (Taubin)."""
    q=trimesh.Trimesh(m.vertices.copy(),m.faces,process=False); trimesh.smoothing.filter_taubin(q,lamb=.5,nu=.53,iterations=rounds); return q

def oklab(rgb):
    c=np.asarray(rgb)/255; c=np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
    l=np.cbrt(c@np.array([[.4122,.2119,.0883],[.5363,.6807,.2817],[.0514,.1074,.6300]])); return l@np.array([[.2105,1.9780,.0259],[.7936,-2.4286,.7828],[-.0041,.4506,-.8087]])

def flatten(p,n,col,merge,light):
    """Paints in a few solid colours. Colours are grouped by hue, with lightness
    counting little (`light`; more on people, or hair joins skin), so the concept's painted shading goes and its materials
    stay. Neighbours then vote out the specks."""
    from scipy.cluster.vq import kmeans2
    o=oklab(col); f=np.c_[o[:,0]*light,1.3*o[:,1:]/(o[:,:1]+.12)]; pick=np.random.default_rng(0).choice(len(f),min(len(f),30000),replace=False)
    c,_=kmeans2(f[pick],28,seed=0,minit='++'); lab=cKDTree(c).query(f)[1]
    count=np.bincount(lab,minlength=len(c)).astype(float); to=np.arange(len(c))
    while True:         # join the closest pair until all are clearly different
        live=np.where(count>0)[0]
        if len(live)<2: break
        d=np.linalg.norm(c[live][:,None]-c[live][None],axis=2)+np.eye(len(live))*9; i,j=np.unravel_index(d.argmin(),d.shape)
        if d[i,j]>merge: break
        a,b=live[i],live[j]; c[a]=(c[a]*count[a]+c[b]*count[b])/(count[a]+count[b]); count[a]+=count[b]; count[b]=0; to[to==b]=a
    lab=np.unique(to[lab],return_inverse=True)[1].reshape(-1); k=lab.max()+1; q=np.c_[p,n*.04]
    _,near=cKDTree(q).query(q,k=32,distance_upper_bound=.014,workers=2); near=np.where(near==len(p),np.arange(len(p))[:,None],near)
    for _ in range(3):
        votes=np.zeros((len(p),k),'f4')
        for j in range(near.shape[1]): votes[np.arange(len(p)),lab[near[:,j]]]+=1
        lab=votes.argmax(1)
    paint=np.array([np.percentile(col[lab==i],60,axis=0) if (lab==i).any() else np.zeros(3) for i in range(k)])
    votes=votes**3; flat=votes@paint/votes.sum(1,keepdims=True)         # soft borders
    return flat*(1-KEEP)+col[near[:,:12]].mean(1)*KEEP,len(np.unique(lab))

# How much of the picture's own shading stays.
KEEP=.2

# camera params: az, el, log distance, scale, tx, ty, width stretch -> image coordinates in 0..1
def project(p,c):
    az,el,ld,s,tx,ty,r=c; ca,sa,ce,se=np.cos(az),np.sin(az),np.cos(el),np.sin(el)
    x=p[:,0]*ca-p[:,2]*sa; z=p[:,0]*sa+p[:,2]*ca
    y=p[:,1]*ce-z*se; z=p[:,1]*se+z*ce
    d=np.exp(ld); w=d/(d-z)
    return np.stack([.5+tx+s*r*x*w,.5+ty-s*y*w],1),z*1.0
def cam_pos(c):
    az,el,d=c[0],c[1],np.exp(c[2]); return d*np.array([np.sin(az)*np.cos(el),np.sin(el),np.cos(az)*np.cos(el)])

def silhouette(p,c,n):
    uv,_=project(p,c); q=(uv*n).astype(int); ok=((q>=0)&(q<n)).all(1); im=np.zeros((n,n),bool); im[q[ok,1],q[ok,0]]=True
    return nd.binary_closing(im,iterations=2)

def fit(m,mask,front_only=False):
    rng=np.random.default_rng(0); pts=np.asarray(trimesh.sample.sample_surface(m,14000,seed=0)[0]); n=96
    small=np.array(Image.fromarray((mask*255).astype('u1')).resize((n,n),Image.BOX))>127
    ys,xs=np.where(small); box=np.array([xs.min(),xs.max(),ys.min(),ys.max()])/n
    def start(az,el,ld):
        c=[az,el,ld,1.,0.,0.,1.]; uv,_=project(pts,c); lo,hi=uv.min(0),uv.max(0)
        s=np.mean([(box[1]-box[0])/(hi[0]-lo[0]),(box[3]-box[2])/(hi[1]-lo[1])]); mid=(lo+hi)/2-.5
        return [az,el,ld,s,(box[0]+box[1])/2-.5-s*mid[0],(box[2]+box[3])/2-.5-s*mid[1],1.]
    dims=7 if front_only else 6
    def loss(c):
        if not(-.15<c[1]<1.35 and .55<c[2]<3.5): return 2.
        if not front_only: c=np.r_[c[:6],1.]
        a=silhouette(pts,c,n); return 1-(a&small).sum()/max((a|small).sum(),1)
    if front_only: cand=[start(a,e,1.8) for a in(-.06,0,.06) for e in(0,.08)]
    else: cand=[start(a,e,1.3) for a in np.arange(-1.5,1.51,.1) for e in np.arange(.2,1.01,.1)]
    cand.sort(key=loss); best=None
    for c in cand[:6]:
        full=lambda q:np.r_[q,1.] if len(q)==6 else q; sx=np.array([c]+[np.array(c)+np.eye(7)[i]*[.08,.08,.25,.04,.02,.02,.08][i] for i in range(dims)])[:,:dims]
        r=minimize(lambda q:loss(full(q)),c[:dims],method='Nelder-Mead',options=dict(initial_simplex=sx,maxiter=260,xatol=1e-4,fatol=1e-5))
        if best is None or r.fun<best.fun: best=r
    return (best.x if dims==7 else np.r_[best.x,1.]),1-best.fun

def cached_fit(png,m,mask,kind):
    """The fit is the slow part and doesn't depend on the settings below."""
    import json,os
    note=png+'.fit.json'
    if os.path.exists(note) and os.path.getmtime(note)>os.path.getmtime(png): c,iou=json.load(open(note)); return np.array(c),iou
    c,iou=fit(m,mask,kind!='auto'); json.dump([list(c),float(iou)],open(note,'w')); return c,iou

def depth_map(m,c,n=512):
    pts=np.asarray(trimesh.sample.sample_surface(m,900000,seed=1)[0]); uv,z=project(pts,c); q=(uv*n).astype(int)
    ok=((q>=0)&(q<n)).all(1); d=np.full((n,n),-9.); np.maximum.at(d,(q[ok,1],q[ok,0]),z[ok]); return nd.grey_closing(d,3)

def nudge(m,c,mask,n=128):
    """How far the picture is from the mesh once the camera fits, as a smooth field
    (n, n, 2) over the picture: the mesh comes out with slightly different
    proportions, so the outlines are matched point by point."""
    size=512; pts=np.asarray(trimesh.sample.sample_surface(m,600000,seed=2)[0]); uv,_=project(pts,c); q=(uv*size).astype(int); q=q[((q>=0)&(q<size)).all(1)]
    a=np.zeros((size,size),bool); a[q[:,1],q[:,0]]=True; a=nd.binary_closing(a,iterations=2); b=np.array(Image.fromarray((mask*255).astype('u1')).resize((size,size),Image.BOX))>127
    def outline(k):
        s=nd.gaussian_filter(k.astype(float),2.5); gy,gx=np.gradient(s); ys,xs=np.where(k&~nd.binary_erosion(k))
        g=-np.stack([gx[ys,xs],gy[ys,xs]],1); return (np.stack([xs,ys],1)+.5)/size,g/(np.linalg.norm(g,axis=1,keepdims=True)+1e-9)
    (A,na),(B,nb)=outline(a),outline(b); tree=cKDTree(np.c_[B,nb*.04]); grid=(np.stack(np.meshgrid(np.arange(n),np.arange(n)),-1).reshape(-1,2)+.5)/n
    at,field=np.zeros_like(A),np.zeros_like(grid)
    def spread(to,r,w,s):
        k=np.exp(-((to[:,None]-A[None])**2).sum(2)/(2*s*s))*w; return (k@r)/(k.sum(1,keepdims=True)+.5)
    for s in(.15,.1,.07,.05,.035,.035,.025,.025):
        _,k=tree.query(np.c_[A+at,na*.04]); r=B[k]-A-at; w=((np.linalg.norm(r,axis=1)<.045)&((na*nb[k]).sum(1)>.6)).astype(float)
        at+=spread(A,r,w,s); field+=spread(grid,r,w,s)
    return field.reshape(n,n,2)

def sample(im,uv):
    h,w=im.shape[:2]; return np.stack([nd.map_coordinates(im[:,:,k],[uv[:,1]*h-.5,uv[:,0]*w-.5],order=1,mode='nearest') for k in range(im.shape[2])],1)

def features(uv,p,face):
    """How far down the picture a feature is from where the mesh has it: full in
    the middle of the face, nothing at the ears and behind."""
    ease=lambda x,a,b:(lambda q:q*q*(3-2*q))(np.clip((x-a)/(b-a),0,1))
    return np.interp(uv[:,1],face[0],face[1]-face[0],left=0,right=0)*(1-ease(np.abs(uv[:,0]-face[2]),.042,.062))*ease(p[:,2],-.03,.03)

def view_colors(p,n,c,dm,img,graze=.12,shift=None,face=None):
    """Colour and confidence for points p with normals n seen by camera c."""
    uv,z=project(p,c); d=cam_pos(c)-p; d/=np.linalg.norm(d,axis=1)[:,None]; facing=(d*n).sum(1)
    q=np.clip((uv*dm.shape[0]).astype(int),0,dm.shape[0]-1); vis=z>dm[q[:,1],q[:,0]]-.022
    if shift is not None: uv=uv+sample(shift,uv)
    if face: uv[:,1]+=features(uv,p,face)
    s=sample(img,uv); return s[:,:3],np.where(vis&(facing>graze)&(s[:,3]>.97),facing,0)

def picture(path):
    im=np.array(Image.open(path).convert('RGBA')).astype(float); a=im[:,:,3]/255
    inner=nd.binary_erosion(a>.9,iterations=4)      # keep edge pixels from bleeding in
    return np.dstack([im[:,:,:3],inner.astype(float)]),a>.5

def unwrap(m,size,zoom=None):
    """`zoom` moves the vertices first, to give some of them more texture."""
    v=np.asarray(m.vertices); v=zoom(v) if zoom else v
    at=xatlas.Atlas(); at.add_mesh(np.asarray(v,'f4'),np.asarray(m.faces,'u4'))
    o=xatlas.PackOptions(); o.resolution=size; o.padding=2; o.bruteForce=False; at.generate(pack_options=o)
    vm,f,uv=at[0]; return vm,f,uv

def raster(f,uv,size):
    """Texel -> face and barycentrics."""
    face=np.full((size,size),-1); bar=np.zeros((size,size,3)); P=uv*size
    for i,t in enumerate(f):
        a,b,c=P[t]; x0,y0=np.floor(np.minimum(np.minimum(a,b),c)-1).astype(int).clip(0); x1,y1=np.ceil(np.maximum(np.maximum(a,b),c)+1).astype(int).clip(0,size)
        D=(b[0]-a[0])*(c[1]-a[1])-(c[0]-a[0])*(b[1]-a[1])
        if abs(D)<1e-9 or x1<=x0 or y1<=y0: continue
        Y,X=np.mgrid[y0:y1,x0:x1]; X=X+.5;Y=Y+.5
        v=((X-a[0])*(c[1]-a[1])-(c[0]-a[0])*(Y-a[1]))/D; w=((b[0]-a[0])*(Y-a[1])-(X-a[0])*(b[1]-a[1]))/D; u=1-v-w
        ok=(np.minimum(np.minimum(u,v),w)>-1e-3)&(face[y0:y1,x0:x1]<0)
        face[y0:y1,x0:x1][ok]=i; bar[y0:y1,x0:x1][ok]=np.stack([u,v,w],-1)[ok]
    return face,bar

def spread(tex,face):
    """Runs the colours on past the edges of the texture's islands."""
    _,(iy,ix)=nd.distance_transform_edt(face<0,return_indices=True); return tex[iy,ix]

def match(cc,p,both,want,head):
    """Brings a repaired picture's colours to those of the pictures before it, which
    are often lighter. The head's are only made lighter or darker as a whole, or hair
    and skin run into each other; on the body each point is corrected like others of about its colour that
    both show (`both`; `want` is their colour before)."""
    pick=np.where(both)[0]
    if len(pick)<500: return cc
    pick=np.random.default_rng(0).choice(pick,min(len(pick),12000),replace=False); gain=(want[pick]+12)/(cc[pick]+12)
    if head: return ((cc+12)*np.median(gain.mean(1)).clip(.85,1.2)-12).clip(0,255)
    shade=np.unique((cc//6).astype(int),axis=0,return_inverse=True); _,k=cKDTree(cc[pick]).query(shade[0]*6.+3,k=250,workers=2)
    cc=((cc+12)*np.median(gain[k],1).clip(.6,3)[shade[1].reshape(-1)]-12).clip(0,255)
    # What's left is the light falling differently: evened out over whole areas.
    light=(want[pick].sum(1)+40)/(cc[pick].sum(1)+40); _,k=cKDTree(p[pick]).query(p,k=120,workers=2); return (cc*np.median(light[k],1).clip(.75,1.33)[:,None]).clip(0,255)

def corners(V,f,uv,mid,face,at,p,n,col,wt,painter,size):
    """Adds the painter's views to the summed colours `col` and weights `wt`: the
    body from the raised corners, then the head from close by. Each point mostly
    takes the view that faces it best."""
    import paint
    sharp=8; seen=wt>1e-4; base=np.zeros_like(col); base[seen]=col[seen]/wt[seen][:,None]
    w=np.minimum(wt,1.)**sharp; total=base*w[:,None]; feat=np.c_[p,n*.12]; top=p[:,1].max(); first=trust=None
    head=np.clip((p[:,1]-(top-.175))/.02,0,1)
    w*=(1-.5*head)**sharp; total*=((1-.5*head)**sharp)[:,None]
    for k,(az,el,near_head) in enumerate(paint.VIEWS):
        now=np.zeros_like(col); has=w>(.3*(1-.5*head))**sharp; now[has]=total[has]/w[has][:,None]; _,near=cKDTree(feat[has]).query(feat[~has],k=8,workers=2); now[~has]=np.median(now[has][near],1)
        if first is None: first,trust=now.copy(),wt>.55
        tex=np.zeros((size,size,3)); tex[at]=now; up=(V[:,1]>top-.19)&(np.abs(V[:,0])<.12); c=paint.camera(V[up] if near_head else V,az,el); drawing,hit=paint.draw(V,f[up[f].all(1)] if near_head else f,uv,spread(tex,face),c)
        done=painter(drawing,hit,k,near_head)
        if done is None: continue
        inner=nd.binary_erosion(hit,iterations=3,border_value=1); dm=depth_map(mid,c); cc,new=view_colors(p,n,c,dm,np.dstack([done,inner.astype(float)]),.2)
        # Not right behind an edge: a chin would leave its colour on the shoulder.
        uv2,z=project(p,c); q=np.clip((uv2*len(dm)).astype(int),0,len(dm)-1); new=np.where(nd.maximum_filter(dm,7 if near_head else 5)[q[:,1],q[:,0]]-z>.03,0,new)
        cc=match(cc,p,trust&(new>.35)&((head>.5)==near_head),first,near_head); new=(new*(1.6*head if near_head else 1-head))**sharp; total+=cc*new[:,None]; w+=new
    # Seen only at a slant: better coloured like its surroundings.
    return total,np.where(w>(.25*(1-.2*head))**sharp,w,0)

def bake(raw,views,faces=900,size=512,mirror=True,merge=.075,light=.21,flat=True,zoom=None,graze=.12,marks=None,painter=None):
    """views: [(png, 'auto'|'front'|'back')]. `flat` paints in a few solid colours
    instead of keeping the picture; surfaces turned further than `graze` from
    a view aren't painted by it. `marks` (pairs of heights: on the mesh, in
    the front picture) lines up the features and moves the mesh to match. `painter`
    (paint.py) fills in what the pictures don't show. Returns vertices, faces, uv, texture, info."""
    hi=load(raw); low=decimate(smooth(decimate(hi,60000)),faces); mid=decimate(hi,40000) if len(hi.faces)>40000 else hi
    vm,f,uv=unwrap(low,size,zoom); V=np.asarray(low.vertices)[vm]
    face,bar=raster(f,uv,size); yy,xx=np.where(face>=0); fi=face[yy,xx]; b=bar[yy,xx]
    p=(V[f[fi]]*b[:,:,None]).sum(1)
    # normals and positions from the detailed mesh, for correct facing tests
    tree=cKDTree(mid.triangles_center); _,k=tree.query(p,workers=2); n=np.asarray(mid.face_normals)[k]
    col=np.zeros((len(p),3)); wt=np.zeros(len(p)); info=[]; marked=None
    for png,kind in views:
        img,mask=picture(png)
        if marks and kind=='front':      # heights in 1/1024 of the picture, the top of the head and the collar stay
            ys,xs=np.where(mask); top=ys.min()/1024; a=np.array(marks)/1024; end=a[-1].max()+.03
            marked=(np.r_[top,a[:,0],end],np.r_[top,a[:,1],end],np.median(xs[ys<ys.min()+120])/1024)
        if kind=='back':
            R=np.array([-1,1,-1.]); m2=trimesh.Trimesh(mid.vertices*R,mid.faces,process=False)
        else: R=np.ones(3); m2=mid
        c,iou=cached_fit(png,m2,mask,kind); info.append((kind,round(iou,3),*(round(float(np.degrees(x))) for x in c[:2])))
        dm=depth_map(m2,c); cc,w=view_colors(p*R,n*R,c,dm,img,graze,*(() if kind=='auto' else (shift:=nudge(m2,c,mask),marked if kind=='front' else None)))
        if marks and kind=='front': q,_=project(V,c); q=q+sample(shift,q); lift=-features(q,V,marked)/c[3]
        col+=cc*w[:,None]; wt+=w
        if mirror:
            M=np.array([-1,1,1.]); cc,w=view_colors(p*M,n*M,c,dm,img); w=.03*w**2*(wt<.02); col+=cc*w[:,None]; wt+=w
    if painter: col,wt=corners(V,f,uv,mid,face,(yy,xx),p,n,col,wt,painter,size)
    seen=wt>1e-4; col[seen]/=wt[seen][:,None]
    if not seen.all():
        feat=lambda i:np.c_[p[i],n[i]*.12]
        _,k=cKDTree(feat(seen)).query(feat(~seen),k=6 if flat else 24,workers=2); col[~seen]=np.median(col[seen][k],1)
    colours=None
    if flat: col,colours=flatten(p,n,col,merge,light)
    if marks: V=V+np.c_[lift*0,lift,lift*0]
    tex=np.zeros((size,size,3)); tex[yy,xx]=col
    tex=spread(tex,face)
    return V,f,uv,tex.clip(0,255).astype('u1'),dict(views=info,seen=round(float(seen.mean()),2),tris=len(f),colours=colours)
