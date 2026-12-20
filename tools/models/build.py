"""Bake raw ComfyUI output into game-ready GLBs under assets/models.

    python tools/models/build.py WORK [name ...]

WORK holds cut/ and cutback/ (concepts without background) and raw/ (meshes).
Props are scaled to a unit box (floor at y 0, facing -Z) that
kit.py stretches to size. Characters become one skinned mesh each, in
UnitModel's proportions, on bones named after its joints. Needs numpy scipy pillow trimesh xatlas
fast-simplification."""
import hashlib,io,json,pickle,struct,sys
from concurrent.futures import ProcessPoolExecutor,as_completed
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd
import bake,hands,paint
from prompts import BALD,DETAIL,FACES,PALE,SKEWED,chars,props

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
    write_glb(OUT/'props'/(name+'.glb'),{'Body':s},np.dstack([tex,np.full(tex.shape[:2],255,'u1')]))
    info['size']=[round(float(x/size.max()),3) for x in size]; return info

# UnitModel.BAKED_SKIN, in 0..255.
SKIN=(224,166,140)
# UnitModel's joints, in metres from the floor.
HIP,SHOULDER,NECK,LEG,THIGH=.92,1.42,1.58,.1,.44
# Shoulder to elbow, and elbow to wrist.
UPPER,FORE=.29,.25
# The bodies rest with their arms this far below a T-pose: nearly hanging, where they
# are most of the time, so that's where the shoulders look right (FigureRig.ARMS_OUT).
DROOP=np.radians(72)
# The generated bodies are exaggerated. Each build is toned down by these, as shares
# of the mesh's own size. `side` is the shoulder joint (UnitModel.SHOULDER_MAN, _WOMAN),
# `cap` how far (m) the shoulder muscle stands out from it.
MAN=dict(side=.16,cap=.066,waist=1.0,hips=1.0,thigh=1.0,calf=1.0,front=1.0,back=.97,seat=1.0,upper=.76,fore=.88,hand=1.0,cut=.078,head=.9)
WOMAN=dict(side=.142,cap=.053,waist=1.06,hips=.92,thigh=.86,calf=.95,front=.93,back=.98,seat=.9,upper=1.0,fore=1.0,hand=.88,cut=.07,head=.87)
ANKLE=.1
# Ankle to where the toes bend (up, and to the front).
TOE=(-.085,-.075)
# The ones ending in Mid sit on a joint and turn half as far as the limb past it (FigureRig
# works them out), so a bend is spread over the joint instead of creasing. ForeTwist
# takes part of the hand's roll, like the two bones in a forearm.
LIMBS=['Thigh','Shin','Foot','Toe','HipMid','KneeMid','Clavicle','ShoulderMid','UpperArm','ElbowMid','Forearm','ForeTwist','Hand',*hands.JOINTS]
BONES=['Hips','Spine','Torso','NeckMid','Head']+[b+s for s in 'LR' for b in LIMBS]

def rest_bones(side_x,size=1):
    """Where UnitModel's joints are while the figure rests, arms half lowered."""
    def at(x,y,turn=0,z=0): c,s=np.cos(turn),np.sin(turn); return np.array([[c,-s,0,x],[s,c,0,y],[0,0,1,z],[0,0,0,1.]])
    out=dict(Hips=at(0,HIP),Spine=at(0,HIP),Torso=at(0,HIP),Head=at(0,NECK),NeckMid=at(0,NECK))
    for side,tag in((-1,'L'),(1,'R')):
        out['Thigh'+tag]=at(side*LEG,HIP); out['Shin'+tag]=at(side*LEG,HIP-THIGH); out['Foot'+tag]=at(side*LEG,ANKLE)
        turn=side*(np.pi/2-DROOP)
        out['Toe'+tag]=at(side*LEG,ANKLE+TOE[0],0,TOE[1]); out['Clavicle'+tag]=at(side*.02,SHOULDER)
        along=lambda d:(side*(side_x+d*np.cos(DROOP)),SHOULDER-d*np.sin(DROOP),turn)
        out['UpperArm'+tag]=at(*along(0)); out['Forearm'+tag]=out['ForeTwist'+tag]=at(*along(UPPER)); out['Hand'+tag]=at(*along(UPPER+FORE))
        for bone,(l,p,q) in hands.JOINTS.items(): out[bone+tag]=out['Hand'+tag]@np.array([[1,0,0,-side*p*size],[0,1,0,-l*size],[0,0,1,-q*size],[0,0,0,1]])
        for mid,joint in(('HipMid','Thigh'),('KneeMid','Shin'),('ShoulderMid','UpperArm'),('ElbowMid','Forearm')): out[mid+tag]=out[joint+tag]
    return {k:out[k] for k in BONES}

low_=lambda y,neck:1-step(y,neck-.035,neck-.005)
def step(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)

def relax(w,V,f,rounds):
    """Spreads the weights over the surface a little."""
    from scipy.sparse import coo_matrix,diags
    key=np.unique(np.round(V,5),axis=0,return_inverse=True)[1].reshape(-1); g=key[f]; n=key.max()+1
    e=np.concatenate([g[:,[0,1]],g[:,[1,2]],g[:,[2,0]]]); e=np.concatenate([e,e[:,::-1]]); A=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(n,n)).tocsr(); A.data[:]=1
    A=diags(1/np.maximum(np.asarray(A.sum(1)).ravel(),1))@A; u=np.zeros((n,w.shape[1])); u[key]=w
    for _ in range(rounds): u=.5*u+.5*(A@u)
    return u[key]

def cut(V,f,uv,edge):
    """Takes everything further out than `edge` to either side off the mesh."""
    V,uv=list(V),list(uv); keep=[]
    for t in f:
        out=[abs(V[i][0])>edge for i in t]
        if not any(out): keep.append(t); continue
        if all(out): continue
        ring=[]
        for k in range(3):
            i,j=t[k],t[(k+1)%3]
            if not out[k]: ring.append(i)
            if out[k]!=out[(k+1)%3]:
                s=(edge-abs(V[i][0]))/(abs(V[j][0])-abs(V[i][0])); V.append(V[i]+(V[j]-V[i])*s); uv.append(uv[i]+(uv[j]-uv[i])*s); ring.append(len(V)-1)
        keep+=[(ring[0],ring[k],ring[k+1]) for k in range(1,len(ring)-1)]
    f=np.array(keep); used,at=np.unique(f,return_inverse=True); return np.array(V)[used],at.reshape(-1,3),np.array(uv)[used]

def baked(work,name,*a,**kw):
    """bake.bake, kept in WORK/baked until a picture, the mesh or the baking code changes."""
    sources=[Path(work,'raw',name+'.glb'),Path(work,'cut',name+'.png'),Path(work,'cutback',name+'.png'),*(Path(__file__).with_name(n+'.py') for n in('bake','paint','prompts'))]
    key=hashlib.sha256(b''.join(p.read_bytes() for p in sources)).hexdigest(); kept=Path(work,'baked',name+'.pkl')
    if kept.exists():
        was,out=pickle.loads(kept.read_bytes())
        if was==key: return out
    out=bake.bake(*a,**kw); kept.parent.mkdir(exist_ok=True); kept.write_bytes(pickle.dumps((key,out))); return out

def spare(pos,want=44):
    """An empty square of the texture: its corner and size."""
    free=np.isnan(pos[:,:,0]); free[[0,-1]]=False; free[:,[0,-1]]=False
    d=nd.distance_transform_cdt(free,'chessboard'); y,x=np.unravel_index(d.argmax(),d.shape); r=min(int(d[y,x])-1,want//2); return y-r,x-r,2*r

def whole(V,f,least=60):
    """The faces without the crumbs: loose bits of fewer than `least` faces, and long slivers between two parts."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    e=V[f]; long=np.linalg.norm(e-np.roll(e,1,1),axis=2).max(1); f=f[(long<.09)|(np.linalg.norm(np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0]),axis=1)>.06*long**2)]
    _,same=np.unique(V.round(5),axis=0,return_inverse=True); g=same.ravel()[f]; n=g.max()+1
    _,part=connected_components(coo_matrix((np.ones(2*len(g)),(np.r_[g[:,0],g[:,1]],np.r_[g[:,1],g[:,2]])),shape=(n,n)),directed=False)
    part=part[g[:,0]]; return f[np.bincount(part)[part]>=least]

def character(work,name):
    S=1.8; B=WOMAN if name.endswith('_f') else MAN; SIDE=B['side']; head=lambda v:v*np.where(v[:,1:2]>.27,1.7,1.0)      # faces get more texture
    V,f,uv,tex,info=baked(work,name,f'{work}/raw/{name}.glb',[(f'{work}/cut/{name}.png','front'),(f'{work}/cutback/{name}.png','back')],faces=7000,size=1024,mirror=False,flat=False,zoom=head,graze=.3,marks=FACES.get(name),painter=paint.painter(work,name,chars[name]))
    V=V*np.array([-1,1,-1.]); V[:,1]-=V[:,1].min(); V/=V[:,1].max(); x,y=V[:,0],V[:,1]
    x-=(x.min()+x.max())/2; span=np.abs(x).max(); arm_y=np.median(y[np.abs(x)>.6*span]); wrist=span-B['cut']
    body=np.abs(x)<.16; V[:,2]-=np.median(V[body&(y>.45)&(y<arm_y),2])
    # Landmarks, measured on an even sample of the surface.
    import trimesh
    P=np.asarray(trimesh.sample.sample_surface(trimesh.Trimesh(V,f,process=False),80000,seed=0)[0]); ax=np.abs(P[:,0])
    crotch=P[(ax<.012)&(P[:,1]>.2),1].min(); hip=crotch+.045
    width=lambda h:np.percentile(ax[(np.abs(P[:,1]-h)<.008)&(ax<.2)],97)
    V,f,uv=cut(V,f,uv,wrist); f=whole(V,f); x,y=V[:,0],V[:,1]
    neck=min(np.arange(arm_y+.03,arm_y+.11,.005),key=width); sx=min(max(width(arm_y-.11),.1),.13)
    mid=sx+(wrist-sx)*UPPER/(UPPER+FORE); upper=P[(np.abs(ax-(sx+mid)/2)<.02)&(np.abs(P[:,1]-arm_y)<.1)]; thick=(np.percentile(upper[:,1],97)-np.percentile(upper[:,1],3))/2
    # The arms come out bowed: their middle line, to straighten them onto the bones.
    reach=np.arange(sx+.045,wrist+.004,.015); rings=[P[(np.abs(ax-d)<.012)&(np.abs(P[:,1]-arm_y)<.1)] for d in reach]
    line_y,line_z=(nd.gaussian_filter1d([(np.percentile(q[:,i],4)+np.percentile(q[:,i],96))/2 for q in rings],1.5,mode='nearest') for i in(1,2))
    info['joints']=[round(float(v),3) for v in(crotch,hip,neck,arm_y,sx,span,thick)]
    # The root of the thumb, left at the cut: shaved down to the wrist.
    slim=[]
    for s in(1,-1):
        rim=lambda d,q:np.hypot(q[:,1]-np.interp(d,reach,line_y),q[:,2]-np.interp(d,reach,line_z))
        slim.append(min(np.percentile(rim(d,P[(np.abs(P[:,0]*s-d)<.006)&(np.abs(P[:,1]-arm_y)<.1)]),90) for d in(wrist-.045,wrist-.03,wrist-.015,wrist)))
        near=(x*s>wrist-.05)&(y>arm_y-.15); mids=np.stack([np.interp(x*s,reach,line_y),np.interp(x*s,reach,line_z)],1); off=V[:,1:]-mids; far_=np.hypot(*off.T); most=slim[-1]*np.interp(x*s,[wrist-.05,wrist-.03],[1.7,1.15])
        V[near,1:]=(mids+off*np.minimum(1,most/(far_+1e-9))[:,None])[near]
    # How much of each vertex belongs to which bone.
    z=V[:,2]; a=np.abs(x); right=step(x,-.012,.012)
    arm=step(a,sx-.02,sx+.035)*step(y,arm_y-1.7*thick-.02,arm_y-1.15*thick); arm=np.maximum(arm,step(a,sx+.07,sx+.1)*(y>arm_y-.2)); arm*=1-step(y,neck-.02,neck+.01)
    leg=1-step(y,hip-.055,hip+.015); knee=hip*(1-THIGH/HIP); ankle=knee*ANKLE/(HIP-THIGH)
    # The sculpts stand with their legs apart: the middle of each, to find the joints in it.
    rise=np.arange(ankle,crotch-.02,.012); legs={}
    for s in(1,-1):
        rings=[P[(np.abs(P[:,1]-h)<.01)&(P[:,0]*s>.004)&(ax<.25)] for h in rise]; mids=np.array([[(np.percentile(q[:,i],4)+np.percentile(q[:,i],96))/2 for i in(0,2)] for q in rings])
        line=[np.polyval(np.polyfit(rise,mids[:,i],2),[ankle,knee,hip]) for i in(0,1)]
        legs[s]=[np.array([s*np.clip(line[0][2]*s,.045,.062),hip,np.clip(line[1][2],-.06,.06)]),np.array([line[0][1],knee,line[1][1]]),np.array([line[0][0],ankle,line[1][0]])]      # hip, knee, ankle
    up=step(y,hip-.01,hip+.07); chest_=step(y,hip+(arm_y-hip)*.22,hip+(arm_y-hip)*.62); top=step(y,neck-.012,neck+.014)
    neck1=step(y,neck-.035,neck-.002); neck2=step(y,neck-.006,neck+.022); collar=.85*step(a,.012,sx*.8)*step(y,arm_y-2.2*thick,arm_y-.2*thick)*low_(y,neck)
    # Each joint hands over twice: to its Mid bone, then to the limb.
    deep_=np.interp(a,[sx-.012,sx+.035],[.75,2.2])*thick; level=step(y,arm_y-deep_-.35*thick,arm_y-deep_+.35*thick);      # the ribs under the arm stay with the trunk
    far=step(a,sx+.07,sx+.1)*(y>arm_y-.2); low=1-step(y,neck-.02,neck+.01)
    jx=sx*.88; arm1=np.maximum(step(a,jx-.035,jx+.02)*level,far)*low; arm2=np.maximum(step(a,jx+.0,jx+.065)*level,far)*low
    # The fold of the hip runs up and out from the crotch.
    fold=y-.5*np.clip(a-.055,-.05,.07); leg1=1-step(fold,hip-.035,hip+.035); leg2=1-step(fold,hip-.09,hip-.02)
    fore1=step(a,mid-.045,mid+.004); fore2=step(a,mid-.004,mid+.045); shin1=1-step(y,knee-.004,knee+.05); shin2=1-step(y,knee-.05,knee+.004); foot=1-step(y,ankle-.012,ankle+.022)
    w=np.zeros((len(V),len(BONES))); rest=(1-arm1)*(1-leg1); B_=BONES.index
    trunk=rest*up*chest_*(1-neck1); collar=collar*trunk
    w[:,0]=rest*(1-up); w[:,1]=rest*up*(1-chest_); w[:,2]=trunk-collar; w[:,3]=rest*neck1*(1-neck2); w[:,4]=rest*neck1*neck2; roll=step(a,mid+.02,wrist-.012)
    for tag,side,mine in(('L',1-right,x<0),('R',right,x>=0)):
        down=(1-arm1)*side
        w[:,B_('HipMid'+tag)]=down*leg1*(1-leg2); w[:,B_('Thigh'+tag)]=down*leg2*(1-shin1); w[:,B_('KneeMid'+tag)]=down*leg2*shin1*(1-shin2)
        w[:,B_('Shin'+tag)]=down*leg2*shin1*shin2*(1-foot); w[:,B_('Foot'+tag)]=down*leg2*shin1*shin2*foot
        w[:,B_('ShoulderMid'+tag)]=mine*arm1*(1-arm2); w[:,B_('UpperArm'+tag)]=mine*arm2*(1-fore1)
        w[:,B_('ElbowMid'+tag)]=mine*arm2*fore1*(1-fore2); w[:,B_('Forearm'+tag)]=mine*arm2*fore1*fore2*(1-roll); w[:,B_('ForeTwist'+tag)]=mine*arm2*fore1*fore2*roll
        w[:,B_('Clavicle'+tag)]=mine*collar
    w=relax(w,V,f,2); w[w<.02]=0; w/=w.sum(1,keepdims=True)
    # Into FigureRig's proportions and rest pose. The trunk is stretched; each limb bone is
    # turned from how it lies in the sculpt to how it rests, and the weights blend the two.
    p=np.stack([x,y,z],1); Y=np.interp(y,[0,hip,arm_y,neck],[0,HIP,SHOULDER,NECK]); big=S*B['head']; Y=np.where(y>neck,NECK+(y-neck)*big,Y)
    waist=hip+(arm_y-hip)*.42; wide=np.interp(y,[hip,waist,arm_y-.07],[S*B['hips'],S*B['waist'],SIDE/jx]); X=x*(wide*(1-top)+big*top)
    front=np.interp(y,[hip,waist,arm_y-.07],[.95,.95,B['front']]); back=np.interp(y,[hip,waist,arm_y-.07],[B['seat'],B['back'],B['back']]); Z=z*(S*np.where(z<0,front,back)*(1-top)+big*top)
    Z=Z+S*np.clip((legs[1][0][2]+legs[-1][0][2])/4,-.015,.015)*(1-step(y,hip+.02,waist+.08))      # the pelvis over the legs
    Q=w[:,[BONES.index(b) for b in('Hips','Spine','Torso','NeckMid','Head','ClavicleL','ClavicleR')]].sum(1)[:,None]*np.stack([X,Y,Z],1)
    def arc(u,v,k=1.):      # the shortest turn from u to v, or a share of it
        u,v=u/np.linalg.norm(u),v/np.linalg.norm(v); n=np.cross(u,v); s=np.linalg.norm(n); q=np.arctan2(s,u@v)*k
        if s<1e-9: return np.eye(3)
        n/=s; K=np.array([[0,-n[2],n[1]],[n[2],0,-n[0]],[-n[1],n[0],0]]); return np.eye(3)+np.sin(q)*K+(1-np.cos(q))*K@K
    def lay(a0,b0,A,B_,thick_,k=1.,at=None):      # segment a0-b0 of the sculpt onto A-B_, `thick_` across; turned only by k, around `at`
        d=(b0-a0)/np.linalg.norm(b0-a0); R=arc(d,B_-A,k); pivot,to=(a0,A) if at is None else at; v=p-pivot; l=(v@d)[:,None]; stretch=np.linalg.norm(B_-A)/np.linalg.norm(b0-a0)
        return to+(l*d*stretch+(v-l*d)*thick_[:,None])@R.T
    limb=S*np.interp(y,[ankle,knee*.75,knee,hip],[1,B['calf'],(B['calf']+B['thigh'])/2,B['thigh']])
    thin=S*np.interp(a,[jx,mid,wrist],[B['upper'],(B['upper']+B['fore'])/2,B['fore']])
    for side,tag in((1,'R'),(-1,'L')):
        h,k,n=legs[side]; H,K,N=(np.array([side*LEG,v,0]) for v in(HIP,HIP-THIGH,ANKLE)); put=lambda bone,q: w[:,B_(bone+tag)][:,None]*q
        thigh,shin=lay(h,k,H,K,limb),lay(k,n,K,N,limb); foot=np.array([side*LEG,0,0])+(p-[n[0],0,n[2]])*[S,ANKLE/ankle,S]
        trunk_=np.stack([X,Y,Z],1); Q=Q+put('HipMid',(trunk_+thigh)/2)+put('Thigh',thigh)+put('KneeMid',(thigh+shin)/2)+put('Shin',shin)+put('Foot',foot)
        mids=lambda v:np.array([side*v,np.interp(v,reach,line_y),np.interp(v,reach,line_z)]); s0=mids(jx); s0[1]=arm_y+.004; e0,w0=mids(mid),mids(wrist)
        out=np.array([side*np.cos(DROOP),-np.sin(DROOP),0]); J=np.array([side*SIDE,SHOULDER,0]); E=J+out*UPPER; M=E+out*FORE
        upper_,fore_=lay(s0,e0,J,E,thin),lay(e0,w0,E,M,thin); half=lay(s0,e0,J,E,thin,.5); Q=Q+put('ShoulderMid',half)+put('UpperArm',upper_)+put('ElbowMid',(upper_+fore_)/2)+put('Forearm',fore_)+put('ForeTwist',fore_)
    # With the arm up the shoulder muscle bunches; hanging, it lies close and slopes from the neck.
    soft_=lambda v,most: np.where(v>.65*most,.65*most+.35*most*(1-np.exp(-(v-.65*most)/(.35*most))),v)
    for side in(1,-1):
        out=np.array([side*np.cos(DROOP),-np.sin(DROOP),0]); d=Q-[side*SIDE,SHOULDER,0]; l=d@out; axis=np.clip(l,0,None)[:,None]*out; q=d-axis; rr=np.linalg.norm(q,axis=1); outer=step(q@[side*.8,.6,0]/(rr+1e-9),-.2,.5)
        share=(arm1*(x*side>0)*outer*(1-step(l,.10,.2))); Q=Q-q*(share*(1-soft_(rr,B['cap']*1.12)/(rr+1e-9)))[:,None]
    c=B['cap']; roof=np.interp(np.abs(Q[:,0]),[.05,.075,.1,SIDE*.8,SIDE,SIDE+.45*c,SIDE+.75*c,SIDE+c,SIDE+1.3*c],[NECK+.05,NECK-.052,NECK-.084,SHOULDER+1.2*c,SHOULDER+c,SHOULDER+.88*c,SHOULDER+.64*c,SHOULDER+.1*c,SHOULDER-.6*c])
    over=Q[:,1]-roof; give=.012; Q[:,1]-=np.where(over>-give,np.clip(over+give,0,None)**2/(np.clip(over+give,0,None)+2*give),0)*(1-top)
    X,Y,Z=Q.T
    for tag in 'LR':
        i,toe=B_('Foot'+tag),B_('Toe'+tag); bend=step(-Z,-TOE[1]-.018,-TOE[1]+.018); w[:,toe]=w[:,i]*bend; w[:,i]*=1-bend
    # Skin: peach texels on the face, neck and arms. All get the same average, so UnitModel's tones come out true.
    pos=texel_positions(V,f,uv,tex.shape[0]); t=tex.astype(float); r,g,b=t[:,:,0],t[:,:,1],t[:,:,2]
    if name in BALD:      # the stubble at the temples would spread over the crown
        crown=pos[:,:,1]>.957; t[crown&(t[:,:,0]<190)]=np.median(t[crown&(t[:,:,0]>190)],0); tex=t
    face=(pos[:,:,1]>neck)|((pos[:,:,1]>neck-.05)&(np.abs(pos[:,:,0])<.055))
    where=face|(np.abs(pos[:,:,0])>sx+(span-.03-sx)*.25)
    skin=(r>95)&(g>r*.63)&(g-b<.5*(r-b))&(r>g*np.where(face,1.03 if name in PALE else 1.1,1.32 if name=='officer' else 1.15))&(g>b*1.0)&(r<b*2.3)&np.nan_to_num(where,nan=0).astype(bool); skin=nd.binary_opening(skin,iterations=1)
    # Bare forearms: skin from the cuff to the wrist, whatever the light did to it.
    for side in(-1,1):
        d=np.nan_to_num(pos[:,:,0]*side,nan=-1); bare=[e for e in np.arange(sx+(wrist-sx)*.3,wrist-.01,.01) if skin[(d>e)&(d<e+.01)].mean()>.5]
        if bare: skin|=d>bare[0]+.005
    _,(iy,ix)=nd.distance_transform_edt(np.isnan(pos[:,:,0]),return_indices=True); skin=skin[iy,ix]      # past the islands' edges too, or seams show
    if skin.any():
        usual=np.percentile(t[skin],60,axis=0); info['skin']=usual.round().astype(int).tolist()
        k=t/usual; lum=k.mean(2,keepdims=True); k*=np.where(lum>1,1+.3*(lum-1),lum)/lum.clip(1e-3)      # calmer highlights
        tex=np.where(skin[:,:,None],k*np.array(SKIN),t).clip(0,255).astype('u1')
    soft=nd.gaussian_filter(nd.binary_dilation(skin,iterations=1).astype(float),1.0)
    alpha=(MARK+(1-soft)*(255-MARK)).astype('u1')
    s=[np.concatenate([Q[f],corner_normals(Q,f,70),uv[f],w[f]],2)]
    # The hands, coloured from a patch of plain skin that darkens downwards.
    bones=rest_bones(SIDE,B['hand']); py,px,side_=spare(pos); info['patch']=side_; shade=np.linspace(1,.6,side_)[:,None,None]
    tex[py:py+side_,px:px+side_]=(np.array(SKIN)*shade).astype('u1'); alpha[py:py+side_,px:px+side_]=MARK
    for side,tag in((-1,'L'),(1,'R')):
        ring=P[(np.abs(ax-wrist)<.008)&(P[:,0]*side>0)&(np.abs(P[:,1]-arm_y)<.08)]; half=[(np.percentile(ring[:,i],97)-np.percentile(ring[:,i],3))/2 for i in(1,2)]; half=[min(v,slim[0 if side>0 else 1]*1.1)*S*B['fore'] for v in half]
        H,hf,hw,dark=hands.hand(B['hand'],half); H=H[:,[1,0,2]]*np.array([-side,-1,-1]); hf=hf if side>0 else hf[:,::-1]
        W=np.zeros((len(H),len(BONES)))
        for k,d in enumerate(hw):
            for b,v in d.items(): W[k,B_(b+tag)]=v
        M=bones['Hand'+tag]; H=H@M[:3,:3].T+M[:3,3]; n=tex.shape[0]; at=np.stack([np.full(len(H),(px+side_/2)/n),(py+side_*(.2+.6*dark))/n],1)
        q=H[hf]; inside=np.einsum('ij,ij->i',q[:,0]-H.mean(0),np.cross(q[:,1]-H.mean(0),q[:,2]-H.mean(0))).sum()
        if inside<0: hf=hf[:,::-1]
        s.append(np.concatenate([H[hf],corner_normals(H,hf,75),at[hf],W[hf]],2))
    s=np.concatenate(s); info['tris']=len(s)
    write_glb(OUT/'characters'/(name+'.glb'),{'Body':s},np.dstack([tex,alpha]),bones=bones); return info

def job(a): return a[1],(character if a[1] in chars else prop)(*a)

if __name__=='__main__':
    work=sys.argv[1]; names=sys.argv[2:] or [n for n in[*chars,*props] if Path(work,'raw',n+'.glb').exists()]
    book=Path(__file__).with_name('sizes.json'); sizes=json.loads(book.read_text()) if book.exists() else {}
    with ProcessPoolExecutor(4) as ex:
        for r in as_completed([ex.submit(job,(work,n)) for n in names]):
            n,info=r.result(); print(n,info,flush=True)
            if 'size' in info: sizes[n]=info['size']
    book.write_text(json.dumps(dict(sorted(sizes.items())),indent=1)+'\n')
