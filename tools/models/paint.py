"""Paints the parts of a character that the front and back pictures don't show.

Those two leave the sides and the tops of the shoulders to guesswork, and the
mission camera looks right at them. So the half-painted mesh is drawn from four
raised corners, and the head from close by; Qwen-Image-Edit repairs each drawing,
and the repaired picture goes back on from the same camera. Each view starts from
what the ones before it painted. Pictures are kept in WORK/paint: delete one to have it redone."""
import io
from pathlib import Path
import numpy as np
from PIL import Image
import generate

REPAIR=('Clean up the unfinished texture of this 3D character. {} The shoulders, sleeves, sides and collar have torn, smeared, blotchy patches of wrong colour: '
    'repaint them as clean continuous clothing, each garment in its own even colour with neat straight edges where it meets the next. Keep exactly the same pose, body shape, outline, size, position, '
    'camera angle, clothes, face and colours. Add nothing new: no badges, emblems, text, marks or wounds, and leave the skin clean and even. Soft even light, plain white background.')

HEAD=('Clean up the unfinished texture on this 3D head model, cut off at the neck. {} Show only this head and neck. It has torn, misplaced patches and scratches: '
    'repaint it with clean continuous hair, a neat hairline and smooth even skin. {} Keep exactly the same '
    'head shape, hair shape, hair colour, size, position, camera angle and clothes. Add nothing new. Soft even light, plain white background.')

# Higher repairs more, but from about 0.85 it moves and turns the head.
STRENGTH=.8

# Turn and height of each camera, and whether it shows only the head. The mission
# camera looks down at about this angle.
VIEWS=[(*np.radians(v[:2]),v[2]) for v in((45,35,False),(-45,35,False),(135,35,False),(-135,35,False),(0,22,True),(100,25,True),(-100,25,True),(180,50,True))]
# What a close view of the head shows, or the editor paints a face on the back of it.
SIDE='The head is seen from the side: there is only hair, one ear, the cheek, the jaw and the neck, and no eye on this side of the head.'
SHOWS={4:'Symmetrical, good-looking anime eyes, eyebrows, nose and mouth that fit the shape of the face.',5:SIDE,6:SIDE,
    7:'The head is seen from behind and above: there is only hair (or whatever covers it), the ears and the back of the neck, and no face.'}

def camera(V,az,el):
    """In bake.project's terms: nearly flat perspective, the figure filling the picture."""
    import bake
    c=np.array([az,el,3.4,1.,0,0,1.]); q,_=bake.project(V,c); lo,hi=q.min(0),q.max(0); s=.9/(hi-lo).max(); mid=(lo+hi)/2-.5
    return np.array([az,el,3.4,s,-s*mid[0],-s*mid[1],1.])

def draw(V,f,uv,tex,c,size=1024):
    """The textured mesh seen by camera `c`, on white."""
    import bake
    q,z=bake.project(V,c); P=q*size; depth=np.full((size,size),-9.); at=np.zeros((size,size,2))
    for t in f:
        a,b,d=P[t]; x0,y0=np.floor(np.minimum(np.minimum(a,b),d)).astype(int).clip(0); x1,y1=np.ceil(np.maximum(np.maximum(a,b),d)+1).astype(int).clip(0,size)
        D=(b[0]-a[0])*(d[1]-a[1])-(d[0]-a[0])*(b[1]-a[1])
        if abs(D)<1e-9 or x1<=x0 or y1<=y0: continue
        Y,X=np.mgrid[y0:y1,x0:x1]+.5; v=((X-a[0])*(d[1]-a[1])-(d[0]-a[0])*(Y-a[1]))/D; w=((b[0]-a[0])*(Y-a[1])-(X-a[0])*(b[1]-a[1]))/D; u=1-v-w
        k=u*z[t[0]]+v*z[t[1]]+w*z[t[2]]; ok=(np.minimum(np.minimum(u,v),w)>=-1e-4)&(k>depth[y0:y1,x0:x1])
        depth[y0:y1,x0:x1][ok]=k[ok]; at[y0:y1,x0:x1][ok]=(u[...,None]*uv[t[0]]+v[...,None]*uv[t[1]]+w[...,None]*uv[t[2]])[ok]
    hit=depth>-9; out=np.full((size,size,3),255.); out[hit]=bake.sample(tex,at[hit]); return out.clip(0,255).astype('u1'),hit

def same_outline(picture,hit):
    """How well a picture's figure covers the mesh's, 0 to 1. Bleached hair is nearly
    as white as the background, so inside the mesh only pure white counts as missing."""
    low=picture.min(2); return (hit&(low<250)).sum()/max((hit|(low<235)).sum(),1)

def painter(work,name,looks):
    """A function (drawing, its outline, view, head only) -> repaired picture as an
    array, or None if the editor kept moving the figure."""
    folder=Path(work)/'paint'; folder.mkdir(exist_ok=True)
    # Told about the body, the editor draws one under the head.
    face=', '.join(s for s in looks.split(', wearing')[0].split(', ') if not any(w in s for w in('build','shoulders','hips','legs','figure')))
    def paint(drawing,hit,k,head):
        tag=f'{name}_{k}'; out=folder/(tag+'.png')
        for seed in(5,6):
            if not out.exists():
                b=io.BytesIO(); Image.fromarray(drawing).save(b,'PNG'); Image.fromarray(drawing).save(folder/(tag+'_in.webp')); generate.upload(b.getvalue(),f'paint_{tag}.png')
                generate.run({tag:generate.edit(f'paint_{tag}.png',(HEAD.format('It is '+face+'.',SHOWS[k].replace('one ear','hair all over the ear') if 'bob' in face else SHOWS[k]) if head else REPAIR.format('It is '+looks+'.')),seed,STRENGTH)},folder)
            picture=np.array(Image.open(out).convert('RGB').resize(drawing.shape[1::-1],Image.LANCZOS)).astype(float); match=same_outline(picture,hit)
            if match>.92: return picture
            print(tag,'outline off:',round(float(match),3),flush=True); out.rename(folder/f'{tag}_off{seed}.png')
        return None
    return paint
