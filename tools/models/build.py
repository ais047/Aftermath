"""What the model scripts share: the GLB writer and the skeleton of the people.

furniture.py, people.py, cars.py and guns.py build the models with it. Needs numpy scipy pillow."""
import io,json,struct
from pathlib import Path
import numpy as np
from PIL import Image
import hands

ROOT=Path(__file__).resolve().parents[2]; OUT=ROOT/'assets/models'

# Not 0: Godot's importer overwrites the colour of see-through pixels.
MARK=51

def write_glb(path,parts,tex,rough=.85,bones=None,generator='Private Security tools/models',tint=False):
    """tex alpha MARK marks what the game may recolour (skin, car paint). With
    `bones` (name -> 4x4 rest), each corner also carries a weight per bone; with `tint`,
    four numbers before those: what its colour is multiplied by, and its roughness."""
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
        if tint: acc.append(dict(bufferView=put((np.c_[u[:,8:11]/2,u[:,11]].clip(0,1)*255).round().astype('u1').tobytes(),target=34962),componentType=5121,normalized=True,count=len(u),type='VEC4')); at['COLOR_0']=len(acc)-1
        if bones:
            w=u[:,12 if tint else 8:]; top=np.argsort(-w,axis=1)[:,:4]; w=np.take_along_axis(w,top,1); w/=w.sum(1,keepdims=True); top=np.where(w>0,top,0)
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
    g=dict(**skins,asset=dict(version='2.0',generator=generator),scene=0,scenes=[dict(nodes=top)],nodes=nodes,meshes=meshes,accessors=acc,bufferViews=views,buffers=[dict(byteLength=len(buf))],
        images=[dict(bufferView=img,mimeType='image/png',name='albedo')],samplers=[dict(magFilter=9729,minFilter=9987)],textures=[dict(source=0,sampler=0)],
        materials=[dict(name='baked',doubleSided=True,pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),metallicFactor=0,roughnessFactor=rough))])
    j=json.dumps(g,separators=(',',':')).encode(); j+=b' '*(-len(j)%4)
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(j)+len(buf))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(buf),b'BIN\0')+buf)

# UnitModel.BAKED_SKIN, in 0..255.
SKIN=(224,166,140)
# UnitModel's joints, in metres from the floor.
HIP,SHOULDER,NECK,LEG,THIGH=.92,1.42,1.58,.1,.44
# Shoulder to elbow, and elbow to wrist.
UPPER,FORE=.29,.25
# The bodies rest with their arms this far below a T-pose: nearly hanging, where they
# are most of the time, so that's where the shoulders look right (FigureRig.ARMS_OUT).
DROOP=np.radians(72)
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

def step(x,a,b):
    """0 below a, 1 above b, smooth between."""
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
