"""Bake raw ComfyUI output into game-ready GLBs under assets/models.

    python tools/models/build.py WORK [name ...]

WORK holds cut/ and cutback/ (concepts without background) and raw/ (meshes).
Props and vehicles are scaled to a unit box (floor at y 0, facing -Z) that
kit.py and Car stretch to size. Characters become one skinned mesh each, in
UnitModel's proportions, on bones named after its joints. Needs numpy scipy pillow trimesh xatlas
fast-simplification."""
import io,json,struct,sys
from concurrent.futures import ProcessPoolExecutor,as_completed
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd
import bake
from prompts import BALD,DETAIL,FACES,SKEWED,VEHICLES,chars,props

ROOT=Path(__file__).resolve().parents[2]; OUT=ROOT/'assets/models'

# Not 0: Godot's importer overwrites the colour of see-through pixels.
MARK=51

def corner_normals(V,f,crease=42):
    """Per-corner normals, smooth across shallow edges only."""
    key=np.unique(np.round(V,5),axis=0,return_inverse=True)[1].reshape(-1)[f]
    c=np.cross(V[f[:,1]]-V[f[:,0]],V[f[:,2]]-V[f[:,0]]); a=np.linalg.norm(c,axis=1)+1e-12; n=c/a[:,None]
    around=[[] for _ in range(key.max()+1)]
    for i,t in enumerate(key):
        for k in t: around[k].append(i)
    out=np.zeros((len(f),3,3)); lim=np.cos(np.radians(crease))
    for i,t in enumerate(key):
        for j,k in enumerate(t):
            o=np.array(around[k]); o=o[n[o]@n[i]>lim]; s=c[o].sum(0) if len(o) else n[i]; out[i,j]=s/(np.linalg.norm(s)+1e-12)
    return out

def soup(V,f,uv): return np.concatenate([V[f],corner_normals(V,f),uv[f]],2)      # (n, 3, pos3 normal3 uv2)

def clip(s,axis,at,side):
    """Part of the soup with side * (pos[axis] - at) >= 0."""
    d=side*(s[:,:,axis]-at); keep=[s[(d>=0).all(1)]]; extra=[]
    for i in np.where((d>=0).any(1)&~(d>=0).all(1))[0]:
        poly=[]
        for j in range(3):
            a,b,da,db=s[i,j],s[i,(j+1)%3],d[i,j],d[i,(j+1)%3]
            if da>=0: poly.append(a)
            if (da>=0)!=(db>=0): poly.append(a+(b-a)*da/(da-db))
        extra+=[[poly[0],poly[k],poly[k+1]] for k in range(1,len(poly)-1)]
    if extra: keep.append(np.array(extra))
    return np.concatenate(keep)

def transform(s,M,offset=0):
    """Positions by M, normals by its inverse transpose."""
    s=s.copy(); s[:,:,:3]=(s[:,:,:3]-offset)@M.T; n=s[:,:,3:6]@np.linalg.inv(M); s[:,:,3:6]=n/(np.linalg.norm(n,axis=2,keepdims=True)+1e-9); return s

def write_glb(path,parts,tex,rough=.85,bones=None):
    """tex alpha MARK marks what the game may recolour (skin, car paint). With
    `bones` (name -> 4x4 rest), each corner also carries a weight per bone."""
    buf=b''; views=[]; acc=[]; meshes=[]; nodes=[]
    def put(data,**kw):
        nonlocal buf
        buf+=b'\0'*(-len(buf)%4); views.append(dict(buffer=0,byteOffset=len(buf),byteLength=len(data),**kw)); buf+=data; return len(views)-1
    for name,s in parts.items():
        flat=s.reshape(-1,s.shape[2]).astype('<f4'); u,ix=np.unique(flat.round(5),axis=0,return_inverse=True); at={}
        for key,a,b in(('POSITION',0,3),('NORMAL',3,6),('TEXCOORD_0',6,8)):
            e=dict(bufferView=put(u[:,a:b].tobytes(),target=34962),componentType=5126,count=len(u),type='VEC%d'%(b-a))
            if a==0: e.update(min=u[:,:3].min(0).tolist(),max=u[:,:3].max(0).tolist())
            acc.append(e); at[key]=len(acc)-1
        if bones:
            w=u[:,8:]; top=np.argsort(-w,axis=1)[:,:4]; w=np.take_along_axis(w,top,1); w/=w.sum(1,keepdims=True); top=np.where(w>0,top,0)
            acc.append(dict(bufferView=put(top.astype('u1').tobytes(),target=34962),componentType=5121,count=len(u),type='VEC4')); at['JOINTS_0']=len(acc)-1
            acc.append(dict(bufferView=put(w.astype('<f4').tobytes(),target=34962),componentType=5126,count=len(u),type='VEC4')); at['WEIGHTS_0']=len(acc)-1
        acc.append(dict(bufferView=put(ix.reshape(-1).astype('<u2').tobytes(),target=34963),componentType=5123,count=len(flat),type='SCALAR'))
        meshes.append(dict(name=name,primitives=[dict(attributes=at,indices=len(acc)-1,material=0)])); nodes.append(dict(name=name,mesh=len(meshes)-1))
    skins={}; top=list(range(len(nodes)))
    if bones:
        rest=np.array(list(bones.values())); first=len(nodes)
        for n in nodes: n['skin']=0
        nodes+=[dict(name=k,matrix=m.T.reshape(-1).tolist()) for k,m in bones.items()]
        nodes.append(dict(name='Skeleton',children=list(range(first,first+len(bones))))); top.append(len(nodes)-1)
        acc.append(dict(bufferView=put(np.linalg.inv(rest).transpose(0,2,1).astype('<f4').tobytes()),componentType=5126,count=len(bones),type='MAT4'))
        skins=dict(skins=[dict(joints=list(range(first,first+len(bones))),skeleton=len(nodes)-1,inverseBindMatrices=len(acc)-1)])
    b=io.BytesIO(); Image.fromarray(tex).save(b,'PNG',optimize=True); img=put(b.getvalue())
    buf+=b'\0'*(-len(buf)%4)
    g=dict(**skins,asset=dict(version='2.0',generator='Aftermath tools/models'),scene=0,scenes=[dict(nodes=top)],nodes=nodes,meshes=meshes,accessors=acc,bufferViews=views,buffers=[dict(byteLength=len(buf))],
        images=[dict(bufferView=img,mimeType='image/png',name='albedo')],samplers=[dict(magFilter=9729,minFilter=9987)],textures=[dict(source=0,sampler=0)],
        materials=[dict(name='baked',doubleSided=True,pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),metallicFactor=0,roughnessFactor=rough))])
    j=json.dumps(g,separators=(',',':')).encode(); j+=b' '*(-len(j)%4)
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(j)+len(buf))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(buf),b'BIN\0')+buf)

def texel_positions(V,f,uv,size):
    face,bar=bake.raster(f,uv,size); ok=face>=0; p=np.full((size,size,3),np.nan); p[ok]=(V[f[face[ok]]]*bar[ok][:,:,None]).sum(1)
    return p

def straighten(V):
    """Turns a mesh that came out at an angle square to its bounding box."""
    def turned(a): c,s=np.cos(a),np.sin(a); return V@np.array([[c,0,-s],[0,1,0],[s,0,c]])
    return min((turned(a) for a in np.radians(np.arange(-40,40.5,.5))),key=lambda q:np.ptp(q[:,0])*np.ptp(q[:,2]))

def prop(work,name):
    V,f,uv,tex,info=bake.bake(f'{work}/raw/{name}.glb',[(f'{work}/cut/{name}.png','auto')],faces=DETAIL.get(name,900))
    V=V*np.array([-1,1,-1.])
    if name in SKEWED: V=straighten(V)
    lo,hi=V.min(0),V.max(0); size=hi-lo
    s=transform(soup(V,f,uv),np.diag(1/size),np.array([(lo[0]+hi[0])/2,lo[1],(lo[2]+hi[2])/2]))
    parts={'Body':s}; alpha=np.full(tex.shape[:2],255,'u1')
    if name in VEHICLES:
        t=tex.astype(float)
        if name=='sedan': alpha[(t.max(2)>105)&(np.ptp(t,axis=2)<45)]=MARK             # the paint
        if name in('sedan','cruiser'):
            # The driver's door (left, -X) swings on its own.
            box=[(0,-.25,-1),(1,.2,1),(1,.92,-1),(2,-.13,1),(2,.085,-1)]; door=s; rest=[]
            for axis,at,side in box: rest.append(clip(door,axis,at,-side)); door=clip(door,axis,at,side)
            parts={'Body':np.concatenate(rest),'Door':door}
    write_glb(OUT/('vehicles' if name in VEHICLES else 'props')/(name+'.glb'),parts,np.dstack([tex,alpha]))
    info['size']=[round(float(x/size.max()),3) for x in size]; return info

# UnitModel.BAKED_SKIN, in 0..255.
SKIN=(224,166,140)
# UnitModel's joints, in metres from the floor.
HIP,SHOULDER,NECK,SIDE,LEG,THIGH,ARM=.92,1.42,1.58,.22,.1,.44,.28
BONES=['Hips','Torso','Head','ThighL','ShinL','UpperArmL','ForearmL','ThighR','ShinR','UpperArmR','ForearmR']

def rest_bones():
    """Where UnitModel's joints are while the figure stands in a T-pose."""
    def at(x,y,turn=0): c,s=round(np.cos(turn)),round(np.sin(turn)); return np.array([[c,-s,0,x],[s,c,0,y],[0,0,1,0],[0,0,0,1.]])
    out=dict(Hips=at(0,HIP),Torso=at(0,HIP),Head=at(0,NECK))
    for side,tag in((-1,'L'),(1,'R')):
        out['Thigh'+tag]=at(side*LEG,HIP); out['Shin'+tag]=at(side*LEG,HIP-THIGH)
        out['UpperArm'+tag]=at(side*SIDE,SHOULDER,side*np.pi/2); out['Forearm'+tag]=at(side*(SIDE+ARM),SHOULDER,side*np.pi/2)
    return {k:out[k] for k in BONES}

def step(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)

def relax(w,V,f,rounds):
    """Spreads the weights over the surface a little."""
    from scipy.sparse import coo_matrix,diags
    key=np.unique(np.round(V,5),axis=0,return_inverse=True)[1].reshape(-1); g=key[f]; n=key.max()+1
    e=np.concatenate([g[:,[0,1]],g[:,[1,2]],g[:,[2,0]]]); e=np.concatenate([e,e[:,::-1]]); A=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(n,n)).tocsr(); A.data[:]=1
    A=diags(1/np.maximum(np.asarray(A.sum(1)).ravel(),1))@A; u=np.zeros((n,w.shape[1])); u[key]=w
    for _ in range(rounds): u=.5*u+.5*(A@u)
    return u[key]

def character(work,name):
    S=1.8; head=lambda v:v*np.where(v[:,1:2]>.27,1.7,1.0)      # faces get more texture
    V,f,uv,tex,info=bake.bake(f'{work}/raw/{name}.glb',[(f'{work}/cut/{name}.png','front'),(f'{work}/cutback/{name}.png','back')],faces=7000,size=1024,mirror=False,flat=False,zoom=head,graze=.3,marks=FACES.get(name))
    V=V*np.array([-1,1,-1.]); V[:,1]-=V[:,1].min(); V/=V[:,1].max(); x,y=V[:,0],V[:,1]
    x-=(x.min()+x.max())/2; span=np.abs(x).max(); arm_y=np.median(y[np.abs(x)>.6*span])
    body=np.abs(x)<.16; V[:,2]-=np.median(V[body&(y>.45)&(y<arm_y),2])
    # Landmarks, measured on an even sample of the surface.
    import trimesh
    P=np.asarray(trimesh.sample.sample_surface(trimesh.Trimesh(V,f,process=False),80000,seed=0)[0]); ax=np.abs(P[:,0])
    crotch=P[(ax<.012)&(P[:,1]>.2),1].min(); hip=crotch+.045
    width=lambda h:np.percentile(ax[(np.abs(P[:,1]-h)<.008)&(ax<.2)],97)
    neck=min(np.arange(arm_y+.03,arm_y+.11,.005),key=width); sx=min(max(width(arm_y-.11),.1),.13)
    hand=span-.03; mid=(sx+hand)/2; upper=P[(np.abs(ax-(sx+mid)/2)<.02)&(np.abs(P[:,1]-arm_y)<.1)]; thick=(np.percentile(upper[:,1],97)-np.percentile(upper[:,1],3))/2
    arm_z=np.median(P[(ax>sx+.04)&(P[:,1]>arm_y-.1),2])
    info['joints']=[round(float(v),3) for v in(crotch,hip,neck,arm_y,sx,span,thick)]
    # How much of each vertex belongs to which bone.
    z=V[:,2]; a=np.abs(x); right=step(x,-.012,.012)
    arm=step(a,sx-.02,sx+.035)*step(y,arm_y-1.7*thick-.02,arm_y-1.15*thick); arm=np.maximum(arm,step(a,sx+.07,sx+.1)*(y>arm_y-.2)); arm*=1-step(y,neck-.02,neck+.01)
    leg=1-step(y,hip-.055,hip+.015); knee=hip*(1-THIGH/HIP)
    fore=step(a,mid-.025,mid+.025); shin=1-step(y,knee-.028,knee+.028); up=step(y,hip+.0,hip+.07); top=step(y,neck-.012,neck+.014)
    w=np.zeros((len(V),len(BONES))); rest=(1-arm)*(1-leg)
    w[:,0]=rest*(1-up); w[:,1]=rest*up*(1-top); w[:,2]=rest*top
    for i,side in((3,1-right),(7,right)):
        w[:,i]=(1-arm)*leg*side*(1-shin); w[:,i+1]=(1-arm)*leg*side*shin
        w[:,i+2]=arm*(x*(1 if i==7 else -1)>0)*(1-fore); w[:,i+3]=arm*(x*(1 if i==7 else -1)>0)*fore
    w=relax(w,V,f,3); w[w<.02]=0; w/=w.sum(1,keepdims=True)
    # Into UnitModel's proportions. The mapping is continuous, so nothing tears.
    Y=np.interp(y,[0,knee,hip,arm_y,neck],[0,HIP-THIGH,HIP,SHOULDER,NECK]); big=S*.93; Y=np.where(y>neck,NECK+(y-neck)*big,Y)
    wide=np.clip(SIDE/sx,S*.95,S*1.08); X=x*(wide+(S-wide)*leg); X=X*(1-top)+x*big*top; Z=z*(S*(1-top)+big*top)
    stance=P[(P[:,1]>.09)&(P[:,1]<.14)]
    for side in(1,-1):
        foot=np.median(stance[stance[:,0]*side>0,0]); hipx=side*max(.048,abs(foot)*.62); line=foot+(hipx-foot)*np.clip((y-.1)/(hip-.1),0,1)
        X=np.where(x*side>0,X+leg*(side*LEG-line*S)*(right if side>0 else 1-right),X)
    along=np.interp(a,[0,sx,mid,hand,hand+1],[0,sx*wide,SIDE+ARM,SIDE+2*ARM,SIDE+2*ARM+S])
    X=X*(1-arm)+np.sign(x)*along*arm; Y=Y*(1-arm)+(SHOULDER+(y-arm_y)*S)*arm; Z=Z*(1-arm)+(z-arm_z)*S*arm
    Q=np.stack([X,Y,Z],1)
    # Skin: peach texels on the face, neck and arms. All get the same average, so UnitModel's tones come out true.
    pos=texel_positions(V,f,uv,tex.shape[0]); t=tex.astype(float); r,g,b=t[:,:,0],t[:,:,1],t[:,:,2]
    if name in BALD:      # the stubble at the temples would spread over the crown
        crown=pos[:,:,1]>.957; t[crown&(t[:,:,0]<190)]=np.median(t[crown&(t[:,:,0]>190)],0); tex=t
    face=(pos[:,:,1]>neck)|((pos[:,:,1]>neck-.05)&(np.abs(pos[:,:,0])<.055))
    where=face|(np.abs(pos[:,:,0])>sx+(hand-sx)*.25)
    skin=(r>95)&(r>g*np.where(face,1.1,1.32 if name=='officer' else 1.15))&(g>b*1.0)&(r<b*2.3)&np.nan_to_num(where,nan=0).astype(bool); skin=nd.binary_opening(skin,iterations=1)
    if skin.any():
        usual=np.percentile(t[skin],60,axis=0); info['skin']=usual.round().astype(int).tolist()
        k=t/usual; lum=k.mean(2,keepdims=True); k*=np.where(lum>1,1+.3*(lum-1),lum)/lum.clip(1e-3)      # calmer highlights
        tex=np.where(skin[:,:,None],k*np.array(SKIN),t).clip(0,255).astype('u1')
    soft=nd.gaussian_filter(nd.binary_dilation(skin,iterations=1).astype(float),1.0)
    alpha=(MARK+(1-soft)*(255-MARK)).astype('u1')
    s=np.concatenate([Q[f],corner_normals(Q,f,70),uv[f],w[f]],2)
    write_glb(OUT/'characters'/(name+'.glb'),{'Body':s},np.dstack([tex,alpha]),bones=rest_bones()); return info

def job(a): return a[1],(character if a[1] in chars else prop)(*a)

if __name__=='__main__':
    work=sys.argv[1]; names=sys.argv[2:] or [n for n in[*chars,*props] if Path(work,'raw',n+'.glb').exists()]
    book=Path(__file__).with_name('sizes.json'); sizes=json.loads(book.read_text()) if book.exists() else {}
    with ProcessPoolExecutor(4) as ex:
        for r in as_completed([ex.submit(job,(work,n)) for n in names]):
            n,info=r.result(); print(n,info,flush=True)
            if 'size' in info: sizes[n]=info['size']
    book.write_text(json.dumps(dict(sorted(sizes.items())),indent=1)+'\n')
