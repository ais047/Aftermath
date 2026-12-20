"""Concept pictures and raw meshes from a running ComfyUI (local models only).

    python tools/models/generate.py WORK concepts|backs|cut|meshes [name ...]

Run the steps in that order, look at the pictures in between, then bake with
build.py. Qwen-Image draws the concept, Qwen-Image-Edit turns characters
around, rembg removes the background and Hunyuan3D 2 makes the mesh (about 10 s
a picture, 30 s a mesh). COMFY sets the server; on WSL curl.exe is used so a
server bound to the Windows side can be reached. Needs numpy scipy pillow and
rembg[cpu] for the cut step."""
import json,os,shutil,subprocess,sys,time,urllib.parse
from pathlib import Path
from prompts import BACK,BACKS,CHARACTER,PROP,SEEDS,SOLID,chars,props

URL=os.environ.get('COMFY','http://127.0.0.1:8188'); CURL=shutil.which('curl.exe') or 'curl'

def curl(*a,**kw): return subprocess.run([CURL,'-s','-f','-m','120',*a],capture_output=True,check=True,**kw).stdout

def graph(prompt,seed):
    return {
 '1':{'class_type':'UNETLoader','inputs':{'unet_name':'qwen_image_fp8_e4m3fn.safetensors','weight_dtype':'default'}},
 '2':{'class_type':'LoraLoaderModelOnly','inputs':{'model':['1',0],'lora_name':'Qwen-Image-Lightning-4steps-V1.0.safetensors','strength_model':1.0}},
 '3':{'class_type':'ModelSamplingAuraFlow','inputs':{'model':['2',0],'shift':3.0}},
 '4':{'class_type':'CLIPLoader','inputs':{'clip_name':'qwen_2.5_vl_7b_fp8_scaled.safetensors','type':'qwen_image'}},
 '5':{'class_type':'VAELoader','inputs':{'vae_name':'qwen_image_vae.safetensors'}},
 '6':{'class_type':'CLIPTextEncode','inputs':{'clip':['4',0],'text':prompt}},
 '7':{'class_type':'CLIPTextEncode','inputs':{'clip':['4',0],'text':''}},
 '8':{'class_type':'EmptySD3LatentImage','inputs':{'width':1024,'height':1024,'batch_size':1}},
 '9':{'class_type':'KSampler','inputs':{'model':['3',0],'positive':['6',0],'negative':['7',0],'latent_image':['8',0],'seed':seed,'steps':4,'cfg':1.0,'sampler_name':'euler','scheduler':'simple','denoise':1.0}},
 '10':{'class_type':'VAEDecode','inputs':{'samples':['9',0],'vae':['5',0]}},
 '11':{'class_type':'SaveImage','inputs':{'images':['10',0],'filename_prefix':'aftermath/out'}},
 '20':{'class_type':'ImageOnlyCheckpointLoader','inputs':{'ckpt_name':'hunyuan3d-dit-v2.safetensors'}},
 '21':{'class_type':'CLIPVisionEncode','inputs':{'clip_vision':['20',1],'image':['10',0],'crop':'none'}},
 '22':{'class_type':'Hunyuan3Dv2Conditioning','inputs':{'clip_vision_output':['21',0]}},
 '23':{'class_type':'EmptyLatentHunyuan3Dv2','inputs':{'resolution':3072,'batch_size':1}},
 '24':{'class_type':'ModelSamplingAuraFlow','inputs':{'model':['20',0],'shift':1.0}},
 '25':{'class_type':'KSampler','inputs':{'model':['24',0],'positive':['22',0],'negative':['22',1],'latent_image':['23',0],'seed':seed,'steps':30,'cfg':5.0,'sampler_name':'euler','scheduler':'normal','denoise':1.0}},
 '26':{'class_type':'VAEDecodeHunyuan3D','inputs':{'samples':['25',0],'vae':['20',2],'num_chunks':8000,'octree_resolution':384}},
 '27':{'class_type':'VoxelToMesh','inputs':{'voxel':['26',0],'algorithm':'surface net','threshold':0.6}},
 '28':{'class_type':'SaveGLB','inputs':{'mesh':['27',0],'filename_prefix':'aftermath/out'}}}

def concept(name):
    text=CHARACTER.format(chars[name]) if name in chars else PROP.format(props[name])
    return {k:v for k,v in graph(text,SEEDS.get(name,7)).items() if int(k)<20}

def edit(picture,text,seed=5,strength=1.0):
    """Qwen-Image-Edit on an uploaded picture. Below 1 it starts from the picture
    itself, so everything stays where it is."""
    o={k:v for k,v in graph('',seed).items() if int(k)<20}
    o['1']['inputs']['unet_name']='qwen_image_edit_fp8_e4m3fn.safetensors'
    o['2']['inputs']['lora_name']='Qwen-Image-Edit-Lightning-4steps-V1.0-bf16.safetensors'
    o['30']={'class_type':'LoadImage','inputs':{'image':f'aftermath/{picture}'}}
    for k,t in(('6',text),('7','')): o[k]={'class_type':'TextEncodeQwenImageEdit','inputs':{'clip':['4',0],'prompt':t,'vae':['5',0],'image':['30',0]}}
    o['8']={'class_type':'VAEEncode','inputs':{'pixels':['30',0],'vae':['5',0]}}
    o['9']['inputs']['denoise']=strength
    return o

def back(name): return edit(name+'.png',BACK+BACKS.get(name,''))

def mesh(name):
    o={k:v for k,v in graph('',7).items() if int(k)>=20}
    o['31']={'class_type':'LoadImage','inputs':{'image':f'aftermath/cut_{name}.png'}}; o['21']['inputs']['image']=['31',0]
    return o

def upload(data,name):
    curl('-F',f'image=@-;filename={name};type=image/png','--form-string','subfolder=aftermath','--form-string','overwrite=true',URL+'/upload/image',input=data)

def on_white(path):
    import io
    from PIL import Image
    a=Image.open(path); b=Image.new('RGBA',a.size,'white'); b.alpha_composite(a)
    if path.stem in SOLID: b=Image.composite(b.point(lambda v:v*.82),b,a.getchannel('A'))      # or it vanishes into the background
    o=io.BytesIO(); b.convert('RGB').save(o,'PNG'); return o.getvalue()

def run(graphs,out):
    out.mkdir(parents=True,exist_ok=True); ids={}
    for name,g in graphs.items():
        ids[json.loads(curl('-H','Content-Type: application/json','--data-binary','@-',URL+'/prompt',input=json.dumps({'prompt':g}).encode()))['prompt_id']]=name
    while ids:
        for i in list(ids):
            h=json.loads(curl(URL+'/history/'+i)).get(i)
            if not h: continue
            name=ids.pop(i); print(name,h['status']['status_str'],flush=True)
            for f in (f for o in h['outputs'].values() for fs in o.values() for f in fs if isinstance(f,dict) and 'filename' in f):
                q=urllib.parse.urlencode({k:f[k] for k in('filename','subfolder','type')}); (out/(name+Path(f['filename']).suffix)).write_bytes(curl(URL+'/view?'+q))
        if ids: time.sleep(2)

def cut(src,dst,session):
    import numpy as np
    from PIL import Image
    from scipy import ndimage as nd
    from rembg import remove
    im=Image.open(src).convert('RGB'); a=np.array(remove(im,session=session,only_mask=True))
    m=a>110
    if os.path.basename(src)[:-4] in SOLID: m=nd.binary_fill_holes(nd.binary_closing(m,iterations=6)); a=np.where(m,255,a)
    l,n=nd.label(m)
    if n>1:
        sz=nd.sum(m,l,range(1,n+1)); m=np.isin(l,[i+1 for i in range(n) if sz[i]>.03*sz.max()])
    a=np.where(m,a,0).astype('u1'); ys,xs=np.where(m)
    o=im.copy(); o.putalpha(Image.fromarray(a))
    c=((xs.min()+xs.max())//2,(ys.min()+ys.max())//2); r=int(max(np.ptp(xs),np.ptp(ys))/2/.88)
    sq=Image.new('RGBA',(2*r,2*r),(255,255,255,0)); sq.paste(o,(r-c[0],r-c[1])); sq=sq.resize((1024,1024),Image.LANCZOS); sq.save(dst)

if __name__=='__main__':
    work,step=Path(sys.argv[1]),sys.argv[2]; names=sys.argv[3:]
    if step=='concepts': run({n:concept(n) for n in names or[*chars,*props]},work/'img')
    elif step=='backs':
        names=names or list(chars)
        for n in names: upload((work/'img'/(n+'.png')).read_bytes(),n+'.png')
        run({n:back(n) for n in names},work/'back')
    elif step=='cut':
        from rembg import new_session
        session=new_session('isnet-general-use')
        for src,dst in(('img','cut'),('back','cutback')):
            (work/dst).mkdir(exist_ok=True)
            for f in sorted((work/src).glob('*.png')):
                if not names or f.stem in names: cut(str(f),str(work/dst/f.name),session)
    elif step=='meshes':
        names=names or[*chars,*props]
        for n in names: upload(on_white(work/'cut'/(n+'.png')),f'cut_{n}.png')
        run({n:mesh(n) for n in names},work/'raw')
    else: sys.exit(__doc__)
