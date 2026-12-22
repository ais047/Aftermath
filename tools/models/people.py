"""The people, built in code on FigureRig's skeleton: smooth shapes in flat colours with
clean edges, like the cars and the furniture.

    python tools/models/people.py [name ...]

Writes assets/models/characters/*.glb. A body is a set of closed tubes, each on the bones
it goes with. Their outlines are short tables (TRUNK, LEGS, ARMS) measured off the concept
pictures, and `forms` adds what a table can't: chest, shoulder blades, seat. Thighs and upper
arms end in a ball in their socket, so no pose can crease them. The head is one surface
(`head_point`) with brow, nose, lips and eye sockets modelled in; eyes, brows and shirt
fronts are cut into the mesh (`paint`, `slice`). Hair is many pointed locks (`strand`) over
a cap; `puff` rounds the shading of face and hair. `airbrush` adds the soft shading: a tint per corner
for blush, stubble, folds and shadow, and how matt each thing is. PEOPLE says who wears what. The joints are build.py's, which must match FigureRig."""
import sys
import numpy as np
from scipy.interpolate import CubicSpline,PchipInterpolator
from scipy.spatial import cKDTree
import hands
from build import BONES,DROOP,FORE,HIP,LEG,OUT,SHOULDER,SKIN,THIGH,UPPER,ANKLE,rest_bones,step,write_glb
from shapes import cell,palette,rgb

KNEE=HIP-THIGH
dark=lambda c,k=.78:tuple(int(v*k) for v in c)
COLOURS=dict(skin=SKIN,skin_dark=dark(SKIN,.8),skin_shade=dark(SKIN,.93),lips=(212,116,108),lips_light=(228,142,130),lip_line=(132,58,56),stubble=dark(SKIN,.9),
    white=(244,244,244),white_shade=(190,192,206),ink=(26,21,26),lash=(112,64,58),
    eye_brown=(52,28,22),eye_brown_light=(138,80,48),eye_blue=(30,62,112),eye_blue_light=(92,168,222),eye_green=(28,76,58),eye_green_light=(100,184,132),eye_grey=(48,62,82),eye_grey_light=(136,164,190),
    **{k:rgb(v) for k,v in dict(navy='2b4f8c',navy_dark='1a2c52',charcoal='33363f',charcoal_dark='1c1e25',stone='a89b80',stone_dark='6f6450',slate='7d8794',slate_dark='4a525e',belt='17161a',buckle='c9c2ae',boot='232327',boot_dark='0f0f12',sole='2e2e33',
    khaki='b3a26f',khaki_dark='6d6140',black='26272d',black_dark='131418',olive='51693a',olive_dark='35491f',jeans='3c5a86',jeans_dark='263d63',stitch='c08a4a',brown_boot='7a4a2c',brown_dark='452817',
    red='a02a33',red_dark='5c141b',lace='ece8dd',sneaker='e4e4e1',sneaker_dark='9a9ca3',grey='757a82',grey_dark='42464d',tan='b88d52',tan_dark='7a5a2d',leather='24242a',leather_dark='4a4b55',tee='e2e1dc',
    hair_black='25222d',hair_black_dark='111016',hair_brown='5c3a27',hair_brown_dark='352015',hair_blond='cda663',hair_blond_dark='94713c',
    hair_auburn='9c462c',hair_auburn_dark='6a2a19',hair_pale='d9d0bd',hair_pale_dark='a1967f',badge='e0b44a').items()})
TINTED=('skin','skin_dark','skin_shade','lips','lips_light','lip_line','stubble')
W0=7      # columns: position, normal, colour, a weight per bone, then a soft tint (r g b) and how matt it is

def ring(cx,cz,y,w,front,back,sides,square=1.):
    """Points round a trunk or limb, starting at its right side."""
    a=np.arange(sides)*2*np.pi/sides; c,s=np.cos(a),np.sin(a); f=lambda v:np.sign(v)*np.abs(v)**square
    return np.stack([cx+w*f(c),np.full(sides,y),cz+np.where(s>0,back,front)*f(s)],1)

def curve(table,at):
    """A table's columns (by its first) at the heights `at`, as a smooth curve without overshoot."""
    t=np.array(sorted(table),float); return PchipInterpolator(t[:,0],t[:,1:])(np.clip(at,t[0,0],t[-1,0]))

class Body:
    def __init__(self,woman): self.woman=woman; self.side=.142 if woman else .16; self.parts=[]; self.soft=[]; self.beard=False
    def weights(self,V,kind,s=1):
        """Which bones the points of a part go with."""
        w=np.zeros((len(V),len(BONES))); b=lambda n:BONES.index(n); x,y=V[:,0],V[:,1]; tag='R' if s>0 else 'L'
        if kind=='trunk':
            up,chest=step(y,.93,1.05),step(y,1.03,1.22); neck=step(y,1.545,1.578); head=step(y,1.572,1.605); collar=.8*step(np.abs(x),.05,.13)*step(y,1.32,1.42)*(1-neck)
            w[:,b('Hips')]=1-up; w[:,b('Spine')]=up*(1-chest); w[:,b('Torso')]=up*chest*(1-neck)*(1-collar); w[:,b('NeckMid')]=neck*(1-head); w[:,b('Head')]=neck*head
            for t,on in(('L',x<0),('R',x>=0)): w[:,b('Clavicle'+t)]=up*chest*collar*on
        elif kind=='leg':
            a=1-step(y,KNEE-.01,KNEE+.04); c=1-step(y,KNEE-.04,KNEE+.01); f=1-step(y,ANKLE-.02,ANKLE+.035)
            w[:,b('Thigh'+tag)]=1-a; w[:,b('KneeMid'+tag)]=a*(1-c); w[:,b('Shin'+tag)]=a*c*(1-f); w[:,b('Foot'+tag)]=a*c*f
        elif kind=='foot':
            t=step(-V[:,2],.057,.093); w[:,b('Toe'+tag)]=t; w[:,b('Foot'+tag)]=1-t
        elif kind=='arm':
            d=(V-[s*self.side,SHOULDER,0])@self.along(s); a=step(d,UPPER-.045,UPPER+.01); c=step(d,UPPER-.01,UPPER+.045); t=step(d,UPPER+.04,UPPER+FORE-.02)
            w[:,b('UpperArm'+tag)]=1-a; w[:,b('ElbowMid'+tag)]=a*(1-c); w[:,b('Forearm'+tag)]=a*c*(1-t); w[:,b('ForeTwist'+tag)]=a*c*t
        else: w[:,b(kind)]=1
        return w
    def along(self,s): return np.array([s*np.cos(DROOP),-np.sin(DROOP),0])
    def add(self,V,F,colour,w,crease=50,soft=None,tint=None):
        """A part; `colour` is one name or one per face. Faces are wound outwards."""
        V=np.asarray(V,float); F=np.asarray(F); q=V[F]; c=V.mean(0)
        if np.einsum('ij,ij->i',q[:,0]-c,np.cross(q[:,1]-c,q[:,2]-c)).sum()<0: F=F[:,::-1]; q=V[F]
        n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]); size=np.linalg.norm(n,axis=1); ok=size>1e-10; F,n,size=F[ok],n[ok],size[ok]; u=n/size[:,None]
        key=np.unique(np.round(V,5),axis=0,return_inverse=True)[1].reshape(-1)[F]; around={}
        for i,t in enumerate(key):
            for k in t: around.setdefault(k,[]).append(i)
        N=np.zeros((len(F),3,3)); lim=np.cos(np.radians(crease))
        for i,t in enumerate(key):
            for j,k in enumerate(t): o=np.array(around[k]); o=o[u[o]@u[i]>lim]; m=n[o].sum(0); N[i,j]=m/np.linalg.norm(m)
        names=list(COLOURS); C=np.array([names.index(c) for c in([colour]*len(ok) if isinstance(colour,str) else colour)])[ok]
        self.parts.append(np.concatenate([V[F],N,np.broadcast_to(C[:,None,None],(len(F),3,1)),w[F],(np.ones((len(V),4)) if tint is None else tint)[F]],2)); self.soft.append(soft); return len(self.parts)-1
    def blend(self):
        """Shades limbs and trunk alike where they meet, so the joints show no seam."""
        of=lambda kind:[k for k,v in enumerate(self.soft) if v==kind]
        for limb in('leg','arm'):
            A,B=of(limb),of('hips' if limb=='leg' else 'chest'); new=[]
            for here,there in((A,B),(B,A)):
                far=np.concatenate([self.parts[k].reshape(-1,self.parts[k].shape[2])[:,:6] for k in there]); tree=cKDTree(far[:,:3])
                for k in here:
                    s=self.parts[k]; P=s[:,:,:3].reshape(-1,3); N=s[:,:,3:6].reshape(-1,3); d,i=tree.query(P,12); w=1/(d+.002)**2; o=(far[i,3:6]*w[:,:,None]).sum(1); o/=np.maximum(np.linalg.norm(o,axis=1,keepdims=True),1e-9)
                    q=.5*np.exp(-(d[:,0]/.028)**2)*step((o*N).sum(1),-.3,.3); m=N*(1-q[:,None])+o*q[:,None]; new.append((k,(m/np.linalg.norm(m,axis=1,keepdims=True)).reshape(len(s),3,3)))
            for k,n in new: self.parts[k]=self.parts[k].copy(); self.parts[k][:,:,3:6]=n
    def loft(self,rings,colour,kind,s=1,crease=50,caps=(True,True),soft=None,tint=None):
        """A tube through the rings. `colour` may be a list, one for each gap between rings (each one name, or one for each side)."""
        n=len(rings[0]); V=np.concatenate(rings); F=[]; C=[]; of=lambda r,k:colour if isinstance(colour,str) else colour[r] if isinstance(colour[r],str) else colour[r][k]
        for r in range(len(rings)-1):
            for k in range(n): i,j=r*n+k,r*n+(k+1)%n; F+=[(i,j,j+n),(i,j+n,i+n)]; C+=[of(r,k)]*2
        for r,on in((0,caps[0]),(len(rings)-1,caps[1])):
            if on:
                V=np.r_[V,[rings[r].mean(0)]]
                if tint is not None: tint=np.r_[tint,[tint[r*n]]]
                for k in range(n): i,j=r*n+k,r*n+(k+1)%n; F.append((len(V)-1,j,i) if r==0 else(len(V)-1,i,j)); C.append(of(min(r,len(rings)-2),k))
        return self.add(V,F,C,self.weights(V,kind,s),crease,soft,tint)
    def solid(self,points,colour,kind,s=1,crease=25):
        from scipy.spatial import ConvexHull
        p=np.array(points,float); h=ConvexHull(p); F=h.simplices.copy(); n=np.cross(p[F[:,1]]-p[F[:,0]],p[F[:,2]]-p[F[:,0]]); flip=(n*h.equations[:,:3]).sum(1)<0; F[flip]=F[flip][:,::-1]; return self.add(p,F,colour,self.weights(p,kind,s),crease)
    def paint(self,part,poly,colour,look=-1,both=False,only=None):
        """Cuts a convex polygon (x, y) into a part seen from the front (look -1) or back (1)."""
        names=list(COLOURS)
        for m in(1,-1) if both else(1,):
            P=np.array(poly,float)*[m,1]; s=self.parts[part]; n=np.cross(s[:,1,:3]-s[:,0,:3],s[:,2,:3]-s[:,0,:3]); here=(n[:,2]*look>0)&(s[:,:,:2].max(1)>P.min(0)).all(1)&(s[:,:,:2].min(1)<P.max(0)).all(1)
            if only: here&=np.isin(s[:,0,6].round().astype(int),[names.index(c) for c in only])
            inside,rest=s[here],[s[~here]]; mid=P.mean(0)
            for a,b in zip(P,np.roll(P,-1,0)):
                e=np.array([a[1]-b[1],b[0]-a[0]]); L=np.linalg.norm(e)
                if L<1e-7: continue
                e=e/L*np.sign(e@(mid-a)); d=(inside[:,:,:2]-a)@e; d[np.abs(d)<1e-7]=0; inside,out=cut(inside,d); rest.append(out)
            inside=inside.copy(); inside[:,:,6]=names.index(colour); self.parts[part]=np.concatenate([*rest,inside])
        return self
    def paint_side(self,part,poly,colour,s,**kw):
        """Like paint, with a polygon (z, y) seen from the right (s 1) or the left (-1)."""
        turn=[2,1,0,*range(3,self.parts[part].shape[2])]; self.parts[part]=self.parts[part][:,:,turn]; self.paint(part,poly,colour,look=-s,**kw); self.parts[part]=self.parts[part][:,:,turn]
    def band(self,part,low,high,colour,**kw):
        """Paints between two lines of points with as many points each."""
        for k in range(len(low)-1): self.paint(part,[low[k],low[k+1],high[k+1],high[k]],colour,**kw)
    def slice(self,part,point,normal,colour):
        """Everything on the side of a plane that `normal` points to gets this colour, or goes if there is none."""
        s=self.parts[part]; d=(s[:,:,:3]-point)@np.array(normal,float); d[np.abs(d)<1e-7]=0; inside,out=cut(s,d); inside=inside[:len(inside)*bool(colour)].copy(); inside[:,:,6]=list(COLOURS).index(colour or 'skin'); self.parts[part]=np.concatenate([out,inside]); return self
    def recolour(self,part,old,new,*planes):
        """Faces of colour `old` between planes (point, normal towards the inside) turn `new`."""
        names=list(COLOURS); s=self.parts[part]; on=s[:,0,6].round().astype(int)==names.index(old)
        inside,rest=s[on],[s[~on]]
        for point,normal in planes: d=(inside[:,:,:3]-point)@np.array(normal,float); d[np.abs(d)<1e-7]=0; inside,out=cut(inside,d); rest.append(out)
        inside=inside.copy(); inside[:,:,6]=names.index(new); self.parts[part]=np.concatenate([*rest,inside])
    def puff(self,part,much):
        """Shades a part of the head more like one round shape, as drawn characters are."""
        s=self.parts[part]=self.parts[part].copy(); v=s[:,:,:3]-[0,CHIN+TALL*.5,.01]; v/=np.linalg.norm(v,axis=2,keepdims=True); n=s[:,:,3:6]*(1-much)+v*much; s[:,:,3:6]=n/np.maximum(np.linalg.norm(n,axis=2,keepdims=True),1e-6)
    def write(self,name,hand):
        self.blend(); self.puff(self.skull,.7)
        for k in range(self.hair,len(self.parts)): self.puff(k,.25)
        airbrush(self)
        for k,s in enumerate(self.parts):      # the head to its place; necks and collars are drawn out, and end up shorter
            if k==self.skull or k>self.neck: y=s[:,:,1]; top=CHIN+TALL*.6; s[:,:,1]=np.where(y>top,top+(y-top)*.87,y); s[:,:,:3]=(s[:,:,:3]-[0,CHIN,0])*HEAD_SIZE+[0,CHIN_AT,0]      # low crowns
            else: s[:,:,1]=np.where(s[:,:,1]>1.43,1.43+(s[:,:,1]-1.43)*.62,s[:,:,1])
        s=np.concatenate(self.parts); q=np.linalg.norm(np.cross(s[:,1,:3]-s[:,0,:3],s[:,2,:3]-s[:,0,:3]),axis=1); s=s[q>1e-11]; n=s[:,:,3:6]; n=n/np.linalg.norm(n,axis=2,keepdims=True)
        hair=np.concatenate([np.full(len(p),k>=self.hair) for k,p in enumerate(self.parts)])[q>1e-11]
        t=np.concatenate([s[:,:,:3],n,cell(s[:,:,6],len(COLOURS)),s[:,:,-4:],s[:,:,W0:-4]],2); t[:,:,7]=np.where(hair[:,None]&under_helmet(s[:,:,:3]),.25,t[:,:,7]); write_glb(OUT/'characters'/(name+'.glb'),{'Body':t},palette(COLOURS,TINTED),.85,rest_bones(self.side,hand),tint=True); return len(t)

GLOSS=dict(boot=.42,brown_boot=.5,belt=.45,leather=.42,hair=.62,eye=.3,white=.4,ink=.5,lips=.45,skin=.62)
def airbrush(b):
    """The soft shading of the pictures: blush, stubble, darker where cloth folds and light doesn't reach."""
    names=list(COLOURS); gloss=np.array([next((v for k,v in GLOSS.items() if n.startswith(k)),.9) for n in names]); skin=np.array([n in TINTED and not n.startswith('lip') for n in names])
    E,B,N,M=FACE[b.woman]; w=b.woman
    for k,s in enumerate(b.parts):
        c=s[:,:,6].round().astype(int); s[:,:,-1]=gloss[c]; P=s[:,:,:3]; x,y,z=np.abs(P[:,:,0]),P[:,:,1],P[:,:,2]; T=s[:,:,-4:-1]
        def mix(field,colour): T[:]=T*(1-field[...,None]*(1-np.array(colour)))
        if k==b.skull or k==b.neck or b.ears<=k<=b.heads:
            on=skin[c]; v=(y-CHIN)/TALL; f=step(-z,.0,.05)*on
            if k==b.skull:
                mix(f*bell(x,.044,.02)*bell(v,E-.15,.085)*(.85 if w else .5),(1.,.80,.77)); mix(f*bell(x,0,.012)*bell(v,N+.035,.05)*.6,(1.,.82,.78)); mix(f*bell(x,0,.02)*bell(v,.03,.05)*.4,(1.,.86,.82))
                mix(f*bell(x,.034,.022)*bell(v,E+.055,.035)*(.6 if w else .5),(.88,.70,.66)); mix(f*bell(x,.013,.007)*bell(v,E+.03,.07)*.5,(.84,.72,.68))      # over the eyes, beside the nose
                mix(f*bell(x,0,.016)*bell(v,M-.072,.02)*.6,(.84,.72,.68)); mix(f*bell(x,.0125,.006)*bell(v,N-.004,.02)*(.35 if w else .6),(.80,.64,.6)); mix(on*step(v,.70,.86)*.8,(.80,.68,.64)); mix(on*step(x,.052,.07)*.5,(.88,.78,.74))
                if not w: mix(f*bell(x,0,.02)*bell(v,M-.002,.022,.03)*.75,(1.,.74,.70))      # his lips
                if b.beard: edge=np.interp(x,[0,.012,.024,.036,.048,.058,.066],[.105,.11,.14,.19,.26,.34,.42]); q=1-step(v-edge,-.035,.03); q=np.maximum(q,.75*bell(v,.222-x*1.1,.02)*(1-step(x,.022,.03))*step(x,.0,.006)); mix(on*q*(1-.8*bell(x,0,.017)*bell(v,M-.012,.026))*.85,(.60,.50,.48))
            elif k>b.neck: mix(on*.5,(1.,.80,.76))
            if k!=b.skull and k<=b.neck: mix(on*step(y,1.49,1.6)*.75,(.78,.64,.60))
        elif k<b.skull and not skin[c].all():      # clothes
            mix(bell(x,b.side-.006,.026)*bell(y,1.325,.06)*.5,(.6,.6,.66)); mix(bell(x,0,.06)*bell(y,.84,.06)*.45,(.6,.6,.66)); mix(bell(y,b.belt,.014)*.3*(x<.14 if w else x<.19),(.6,.6,.66))
            if w: mix(step(-z,.02,.07)*bell(y,1.232,.035)*bell(x,.05,.06)*.35,(.6,.6,.68))
            else: mix(step(-z,.02,.07)*bell(y,1.262,.022)*bell(x,.07,.06)*.35,(.6,.6,.68))

def cut(s,d):
    """Triangles on the side where d >= 0, and on the other."""
    out=[]
    for e in(d,-d):
        whole=(e>=0).all(1)&((e>0).any(1)|(e is d)); parts=[s[whole]]; more=[]
        for i in np.where((e>0).any(1)&(e<0).any(1))[0]:
            p=[]
            for j in range(3):
                k=(j+1)%3
                if e[i,j]>=0: p.append(s[i,j])
                if e[i,j]*e[i,k]<0: p.append(s[i,j]+(s[i,k]-s[i,j])*e[i,j]/(e[i,j]-e[i,k]))
            more+=[[p[0],p[k],p[k+1]] for k in range(1,len(p)-1)]
        out.append(np.concatenate([parts[0],np.array(more)]) if more else parts[0])
    return out

# --- The body ------------------------------------------------------------------

# Height: half width, depth in front, depth behind.
TRUNK={False:[(.82,.06,.05,.06),(.84,.112,.076,.092),(.868,.155,.096,.11),(.9,.1718,.103,.115),(.95,.1688,.1017,.109),(1,.1525,.0966,.097),(1.05,.1388,.0927,.089),(1.1,.135,.0934,.085),(1.15,.1419,.0982,.087),(1.2,.1559,.1038,.0931),(1.26,.1758,.11,.1029),(1.32,.1939,.1152,.1124),(1.375,.2014,.1114,.1163),(1.415,.2,.1011,.1117),(1.448,.1872,.0877,.1012),(1.475,.146,.0752,.0895),(1.498,.1,.0641,.0782),(1.517,.077,.057,.0681),(1.535,.068,.053,.062),(1.55,.064,.051,.058)],
    True:[(.838,.025,.04,.05),(.848,.07,.062,.08),(.862,.122,.078,.1),(.88,.16,.087,.111),(.9,.176,.092,.118),(.94,.178,.093,.122),(.98,.166,.09,.115),(1.02,.1438,.086,.1),(1.06,.1156,.08,.084),(1.1,.0937,.075,.073),(1.14,.09,.073,.069),(1.18,.0993,.0754,.07),(1.23,.1185,.0826,.0763),(1.28,.1382,.0921,.085),(1.33,.147,.0914,.0934),(1.38,.1474,.082,.0943),(1.42,.1445,.0733,.0902),(1.45,.1321,.0651,.0823),(1.476,.1,.056,.0711),(1.498,.067,.049,.06),(1.517,.048,.042,.05),(1.535,.041,.039,.045),(1.55,.038,.038,.043)]}
# Height: out from the bone, in from it, front, back.
LEGS={False:[(.1,.037,.036,.039,.046),(.2,.039,.037,.041,.05),(.28,.0532,.0462,.048,.0701),(.35,.0665,.0555,.051,.0851),(.41,.0696,.0586,.053,.088),(.46,.0605,.0546,.058,.0707),(.5,.0571,.0542,.0641,.0591),(.55,.0604,.0574,.0674,.06),(.62,.069,.0666,.0775,.07),(.7,.0804,.0807,.0904,.083),(.78,.0857,.0904,.0969,.094),(.84,.0832,.0866,.0944,.1),(.88,.0755,.0726,.0836,.096),(.92,.0645,.0602,.0732,.085)],
    True:[(.1,.034,.033,.035,.042),(.2,.035,.034,.036,.045),(.28,.042,.039,.038,.06),(.35,.053,.047,.041,.075),(.41,.058,.05,.043,.078),(.46,.048,.046,.049,.063),(.5,.043,.042,.055,.053),(.55,.048,.047,.06,.057),(.62,.061,.059,.072,.07),(.7,.0771,.074,.084,.086),(.78,.0894,.085,.088,.1),(.84,.0897,.092,.086,.112),(.88,.0851,.086,.082,.118),(.92,.077,.07,.075,.115)]}
# From the shoulder joint down: out from the bone, in from it, front, back.
ARMS={False:[(0,.0555,.0551,.0721,.0742),(.045,.0696,.053,.0763,.079),(.09,.0708,.0502,.0714,.0763),(.14,.061,.0506,.0671,.0685),(.19,.056,.0523,.0673,.0597),(.24,.0483,.0472,.0575,.0526),(.29,.0461,.0443,.0478,.052),(.33,.0537,.0473,.0505,.0494),(.37,.0537,.0461,.0484,.0474),(.43,.0424,.0382,.0412,.0412),(.49,.0319,.0309,.035,.035),(.54,.0225,.0225,.028,.028)],
    True:[(0,.0334,.044,.053,.055),(.045,.0388,.041,.055,.057),(.09,.0409,.039,.051,.054),(.14,.0417,.037,.047,.048),(.19,.039,.036,.045,.043),(.24,.036,.034,.041,.039),(.29,.034,.033,.036,.039),(.33,.039,.035,.039,.038),(.37,.039,.034,.038,.037),(.43,.033,.03,.033,.033),(.49,.025,.025,.028,.028),(.54,.019,.019,.0235,.0235)]}

bell=lambda v,c,up,down=None:np.exp(-((v-c)/np.where(v>c,up,down or up))**2)

def forms(b,P):
    """The shapes of chest, back and seat on points of the trunk."""
    P=P.copy(); x,y,z=np.abs(P[:,0]),P[:,1],P[:,2]; f=step(-z,.0,.045); k=step(z,.0,.045); d=np.zeros(len(P))
    if b.woman:
        d-=f*bell(y,1.305,.085,.058)*(.042*bell(x,.062,.05)+.013*bell(x,0,.06))
        d+=k*.014*bell(y,.945,.07,.045)*bell(x,.078,.06)
    else:
        d-=f*(.026*bell(y,1.315,.075,.034)*bell(x,.08,.06)+.004*bell(y,1.17,.07)*bell(x,.0,.06))
        d+=k*.012*bell(y,.91,.07,.04)*bell(x,.078,.058)
    d+=k*((.01 if b.woman else .014)*bell(y,1.345,.06,.08)*bell(x,.085,.05)-.009*bell(x,0,.026)*step(y,.98,1.06)*(1-step(y,1.4,1.48)))
    P[:,2]+=d; return P

def wrinkle(P,centre,wave,deep):
    """Pushes points out from `centre` by wave (-1 to 1) times `deep`; returns them and their tint."""
    d=P-centre; d[:,1]=0; d/=np.maximum(np.linalg.norm(d,axis=1,keepdims=True),1e-6); shade=1+.22*wave*(deep/.003); return P+d*(wave*deep)[:,None],np.c_[shade,shade,shade,np.ones(len(P))]

def trunk(b,at,big=1.,loose=0.,sides=56):
    """Rings of the trunk at these heights, `loose` (m) outside the body."""
    return [forms(b,ring(0,0,y,w*big+loose,f*big+loose,k*big+loose,sides,.9 if y<1.46 else .97)) for y,(w,f,k) in zip(at,curve(TRUNK[b.woman],at))]

def limb_ring(centre,across,fwd,t,sides,square=.96):
    """Points round a limb; t is how far it goes along `across`, against it, along `fwd` and against it."""
    a=np.arange(sides)*2*np.pi/sides; c,s=np.cos(a),np.sin(a); f=lambda v:np.sign(v)*np.abs(v)**square
    return centre+(np.where(c>0,t[0],t[1])*f(c))[:,None]*np.array(across,float)+(np.where(s>0,t[2],t[3])*f(s))[:,None]*np.array(fwd,float)

def leg_ring(b,s,y,big=1.,loose=0.,grow=1.,sides=28,at=None):
    return limb_ring(np.array([s*LEG,y if at is None else at,0]),(s,0,0),(0,0,-1),(curve(LEGS[b.woman],[y])[0]*big+loose)*grow,sides)

def leg(b,s,bottom,colour,big=1.,loose=0.,hem=None):
    """A trouser leg, with a ball in the hip. `hem` is the height a straight hem hangs from."""
    at=np.unique(np.r_[np.arange(bottom,KNEE-.07,.025),np.linspace(KNEE-.06,KNEE+.06,9),np.arange(KNEE+.08,HIP-.02,.02),HIP-.01]); at=np.unique(np.r_[at,np.arange(bottom,bottom+.11,.009)]); rings=[]; tint=[]
    for y in at:
        p=leg_ring(b,s,y,big,loose)
        if hem and y<hem: q=leg_ring(b,s,hem,big*.9,loose,at=y); m=np.array([s*LEG,y,0]); far=np.linalg.norm(q-m,axis=1)>np.linalg.norm(p-m,axis=1); p=np.where(far[:,None],q,p)
        # bunched over the boot or hem, creased behind the knee
        a=np.arange(28)*2*np.pi/28; wave=np.sin((y-bottom)/.026*2*np.pi/1.25+1.4*np.sin(a+s)); p,c=wrinkle(p,np.array([s*LEG,0,0]),wave,np.full(28,(.0032 if not b.woman else .0016)*(1-step(y,bottom+.03,bottom+.10))*step(y,bottom,bottom+.012))+.0016*bell(y,KNEE,.04)*bell(a,1.5*np.pi,1.)); tint.append(c); rings.append(p)
    top=curve(LEGS[b.woman],[HIP-.01])[0].mean()
    for a in np.radians([22,42,60,76]): rings.append(leg_ring(b,s,HIP-.01,big,loose,np.cos(a),at=HIP-.01+np.sin(a)*top*.8)); tint.append(np.ones((28,4)))
    return b.loft(rings,[colour[1]]+[colour[0]]*(len(rings)-2) if hem else colour[0],'leg',s,soft='leg',tint=np.concatenate(tint))

def arm_ring(b,s,d,big=1.,loose=0.,grow=1.,at=None,sides=24):
    out=b.along(s); u=np.array([s*np.sin(DROOP),np.cos(DROOP),0]); return limb_ring(np.array([s*b.side,SHOULDER,0])+out*(d if at is None else at),u,(0,0,-1),(curve(ARMS[b.woman],[d])[0]*big+loose)*grow,sides)

def arm(b,s,start,end,colour,big=1.,loose=0.,cuff=None,ball=True,pushed=False):
    """A sleeve or bare arm between two distances from the shoulder joint."""
    at=np.unique(np.r_[start,[d for d in(*np.arange(.02,.2,.022),*np.arange(.2,.36,.009),.375,.4,.425,.45,.475,.5,.52) if start+.008<d<end-.008],end]); rings=[]
    if ball:
        top=curve(ARMS[b.woman],[start])[0].mean()*big
        for q in np.radians([80,62,42,22]): rings.append(arm_ring(b,s,start,big,loose,np.cos(q),at=start-np.sin(q)*top*.7))
    tint=[np.ones((24,4))]*len(rings); a=np.arange(24)*np.pi/12; out=b.along(s); bare=not isinstance(colour,str) or colour=='skin'
    for d in at:      # cloth folds round the elbow, deepest inside it
        p=arm_ring(b,s,d,big,loose); wave=np.sin((d-.2)/.034*2*np.pi+1.6*np.sin(a-.6)); o=np.array([s*b.side,SHOULDER,0])+out*d; e=p-o; e/=np.linalg.norm(e,axis=1,keepdims=True); deep=0 if bare else .0026*bell(d,UPPER-.01,.062)*(.45+.55*np.maximum(np.sin(a),0)); q=1+75*wave*deep; rings.append(p+e*(wave*deep)[:,None] if not bare else p); tint.append(np.c_[q,q,q,np.ones(24)] if not bare else np.ones((24,4)))
    i=b.loft(rings,colour,'arm',s,soft='arm' if ball else None,tint=np.concatenate(tint))
    if pushed:      # a sleeve shoved up the forearm, in folds
        R=[]
        for k,(d,o) in enumerate(((-.07,.0),(-.06,.006),(-.048,.0035),(-.036,.009),(-.024,.0045),(-.012,.0105),(-.002,.0085),(.004,.002),(.0,-.004))): R.append(arm_ring(b,s,end+d,big,loose+o))
        b.loft(R,colour,'arm',s,40)
    elif cuff: b.loft([arm_ring(b,s,end+d,big,loose+o) for d,o in((-.032,.0005),(-.03,.004),(.002,.004),(.006,.002),(.005,-.003))],cuff,'arm',s,40)
    return i

def put_hand(b,s,size):
    M=rest_bones(b.side,size)['Hand'+('R' if s>0 else 'L')]; wrist=(.0235,.0285) if not b.woman else(.02,.0245); H,F,hw,shade=hands.hand(size,wrist); H=H[:,[1,0,2]]*np.array([-s,-1,-1]); w=np.zeros((len(H),len(BONES)))
    for k,d in enumerate(hw):
        for n,v in d.items(): w[k,BONES.index(n+('R' if s>0 else 'L'))]=v
    H=H@M[:3,:3].T+M[:3,3]; F=np.asarray(F); q=H[F]; F=F if np.einsum('ij,ij->i',q[:,0]-H.mean(0),np.cross(q[:,1]-H.mean(0),q[:,2]-H.mean(0))).sum()>0 else F[:,::-1]
    b.add(H,F,np.where(np.array(shade)[F].mean(1)>.3,'skin_dark','skin').tolist(),w,60)

def shoe(b,s,colour,shade,sole,shaft=.29,lace=None,big=1.):
    """A boot with the trousers in it (or a low shoe, by `shaft`) on a sole with a heel."""
    slim=.98 if b.woman else 1.14; z=np.array([.074,.066,.045,.015,-.02,-.055,-.09,-.122,-.15,-.17,-.181,-.186]); half=np.array([.016,.029,.038,.0385,.037,.0405,.046,.0475,.043,.032,.019,.007])*slim; high=1.1*np.array([.085,.1,.112,.112,.103,.09,.078,.072,.067,.058,.046,.034]); a=np.arange(20)*np.pi/10; f=lambda v,k:np.sign(v)*np.abs(v)**k
    def along(low,top,w,close): return [np.stack([s*LEG+w[i]*f(np.cos(a),.75),low[i]+(top[i]-low[i])*(.5+.5*f(np.sin(a),.72)),np.full(20,z[i]+close*(1 if i==0 else -1 if i==len(z)-1 else 0))],1) for i in range(len(z))]
    n=np.ones(len(z)); b.loft(along(n*.002,high,half,0),colour,'foot',s,60)
    lift=np.array([0,0,0,0,.012,.012,.002,0,0,.002,.005,.009]) if shaft>.12 else n*0; b.loft(along(lift,n*.024,half+.0035,.003),sole,'foot',s,30)
    if shaft>.12:
        rows=((.075,.001,.004),(.1,.005,.002),(.122,.0025,.003),(.14,.006,.0),(.16,.0025,0),(.2,.0035,0),(.24,.004,0),(shaft-.014,.005,0),(shaft-.012,.0085,0),(shaft,.0085,0),(shaft+.002,.005,0),(shaft-.01,.0,0))
        b.loft([leg_ring(b,s,max(y,.1),big,o+.003,at=y)+[0,0,q] for y,o,q in rows],[colour]*7+[shade]*4,'leg',s,40)
    if lace:
        b.solid([(s*LEG+x*slim,y,z_) for x,y,z_ in((-.017,.112,-.012),(.017,.112,-.012),(-.02,.082,-.085),(.02,.082,-.085),(-.016,.1,-.01),(.016,.1,-.01),(-.018,.07,-.085),(.018,.07,-.085))],shade,'foot',s)
        for k in range(4): y=.112-.0085*k; q=-.024-.0165*k; b.solid([(s*LEG+x*slim,y+e,q+g) for x in(-.021,.021) for e in(-.004,.005) for g in(-.004,.004)],lace,'foot',s)

# --- Heads ---------------------------------------------------------------------

HEAD_SIZE,CHIN_AT=1.06,1.515      # heads are built at CHIN and end up here
# The ballistic helmet (gear.py), where the head ends up: centre, radii (x, y, z), and the
# height of its rim by angle from the front (radians, either way round).
HELMET=((0,1.652,.012),(.116,.13,.136),([0,.8,1.3,1.6,1.95,2.4,np.pi],[1.676,1.671,1.656,1.65,1.635,1.614,1.608]))
def under_helmet(P):
    """Points a helmet hides: above its rim. Hair there is marked (uv v 0.25) and not drawn
    while one is on (tinted.gdshader hide_marked)."""
    (_,_,cz),_,(at,rim)=HELMET; a=np.abs(np.arctan2(P[...,0],-(P[...,2]-cz))); return P[...,1]>np.interp(a,at,rim)-.004
CHIN,TALL=1.584,.232
# From the chin (0) to the crown (1): half width, depth in front, depth behind.
SKULL={False:[(0,.015,.0865,-.058),(.02,.025,.0885,-.046),(.06,.0355,.0895,-.040),(.12,.0455,.0895,-.018),(.2,.0535,.0905,.01),(.3,.0595,.0915,.046),(.4,.0637,.092,.075),(.5,.0665,.0925,.091),(.6,.069,.0955,.096),(.72,.0695,.096,.096),(.82,.0625,.085,.083),(.9,.0495,.067,.064),(.96,.032,.044,.042),(1,.012,.016,.016)],
    True:[(0,.0105,.0838,-.058),(.02,.0195,.0862,-.046),(.06,.0298,.0875,-.040),(.12,.0412,.0882,-.018),(.2,.0514,.0892,.01),(.3,.0598,.0902,.046),(.4,.0650,.091,.075),(.5,.0678,.092,.091),(.6,.0695,.0955,.096),(.72,.0695,.0955,.096),(.82,.0625,.085,.083),(.9,.0495,.067,.064),(.96,.032,.044,.042),(1,.012,.016,.016)]}

def face_at(b,turn,h):
    """A point of the bare skull: `turn` from straight ahead (degrees, + to the right), `h` from chin to crown."""
    turn,h=np.broadcast_arrays(np.radians(np.asarray(turn,float)),np.asarray(h,float)); w,f,k=np.moveaxis(curve(SKULL[b.woman],h.ravel()).reshape(*h.shape,3),-1,0); mid=(k-f)/2; deep=(f+k)/2; S,C=np.sin(turn),np.cos(turn); g=lambda v:np.sign(v)*np.abs(v)**.9
    return np.stack([w*g(S),CHIN+TALL*h,mid-deep*g(C)],-1)
def outward(p):
    v=p-np.array([0,CHIN+TALL*.52,0]); v=v*[1,.8,1]; return v/np.linalg.norm(v,axis=-1,keepdims=True)

# Where the features sit, from the chin to the crown: eyes, brows, under the nose, mouth.
FACE={False:(.458,.5,.276,.172),True:(.42,.49,.243,.148)}

def head_point(b,P):
    """The features of the face on points of the skull."""
    w=b.woman; P=P.copy(); x,v=np.abs(P[:,0]),(P[:,1]-CHIN)/TALL; front=step(-P[:,2],.02,.05); o=np.zeros(len(P))
    E,B,N,M=FACE[w]; tip=.0095 if w else .0165; n=v-N; ridge=np.interp(n/(E-N),[-.14,-.05,.06,.18,.4,.75,1.1,1.45],[0,.3,.82,1,.74,.36 if w else .5,.14 if w else .26,0])*tip      # the nose: ridge, then wings
    broad=np.interp(n/(E-N),[-.1,.1,.4,1.1],[.007,.006,.0054,.006] if w else [.0095,.008,.0066,.0068]); o+=ridge*np.exp(-(x/broad)**2)+(.0014 if w else .003)*bell(n,.014,.024)*bell(x,.0078 if w else .011,.0046)
    o-=(.0046 if w else .0066)*bell(v,E+.008,.056)*bell(x,.03,.021); o+=.0036*bell(v,E-.004,.036)*bell(x,.034,.016)      # socket and eyeball
    o+=(.0 if w else .0024)*bell(v,B+.012,.035)*bell(x,.024,.024)                                                    # brow
    o+=(.0022 if w else .0016)*bell(v,E-.11,.06)*bell(x,.044,.018)                                                      # cheekbone
    o+=(.004 if w else .003)*bell(v,M+.021,.017)*bell(x,0,.0155)+(.0046 if w else .0036)*bell(v,M-.023,.018)*bell(x,0,.013)-.0024*bell(v,M,.0065)*bell(x,0,.019)      # lips
    o-=.003*bell(v,M-.06,.02)*bell(x,0,.02); o+=(.0024 if w else .0045)*bell(v,.045,.042)*bell(x,0,.016)                 # chin
    P[:,2]-=o*front; return P

# An eye from its inner corner (-1) to its outer (1): the upper lid, then the lower, in half widths and half heights.
LIDS={True:([(-1,-.3),(-.82,.15),(-.5,.66),(-.1,.96),(.3,1.0),(.65,.9),(.88,.7),(1.02,.48)],[(-1,-.3),(-.8,-.55),(-.45,-.84),(-.05,-.98),(.35,-.92),(.7,-.58),(.9,.02),(1.02,.48)]),
    False:([(-1,-.28),(-.82,.18),(-.5,.62),(-.1,.86),(.3,.9),(.65,.74),(.88,.44),(1.02,.1)],[(-1,-.28),(-.8,-.52),(-.45,-.8),(-.05,-.92),(.35,-.88),(.7,-.6),(.9,-.25),(1.02,.1)])}

def head(b,eyes,brow):
    h=np.r_[0,.012,.028,.048,.07,np.arange(.09,.615,.012),.64,.68,.72,.77,.82,.865,.9,.93,.955,.975,.99,1]; turns=np.r_[np.arange(-54,54,2.7),np.arange(54,306,9)]
    i=b.loft([head_point(b,face_at(b,turns,np.full(len(turns),v))) for v in h],'skin','Head',crease=80); w=b.woman; Y=lambda v:CHIN+TALL*v
    q=.036 if w else .058; b.loft([x for y in(1.4,1.42,1.44,1.455,1.468,1.48,1.49,1.5,1.51,1.52,1.535) for x in trunk(b,[y],1.,-.0035)]+[ring(0,c,y,q*k,q*k,q*k*1.04,56) for y,c,k in((1.565,.0065,1.),(1.6,.006,1.),(1.66,.004,.9))],'skin','trunk',crease=80)
    b.skull=i; b.neck=len(b.parts)-1; b.ears=len(b.parts)
    for s in(1,-1):      # ears
        c=face_at(b,s*98,.42)+[s*-.001,0,.002]; a=np.arange(14)*np.pi/7
        def rim(k,out,colour,fwd=0): b.solid([c+[s*(o+.0075*(np.cos(q)+.35)*(o>0)),(.0265*np.sin(q)+.004*np.sin(q)**2)*j*k-.001,.0155*np.cos(q)*j*k*(1-.22*(np.sin(q)<0)*-np.sin(q))+.003+fwd] for o,j in((-.008,.8),(out*.5,1),(out,.86)) for q in a],colour,'Head',crease=60)
        rim(1,.008,'skin'); rim(.6,.0092,'skin_dark',-.0015)
    b.heads=len(b.parts)-1
    E,B,U,M=FACE[w]; cy,cx=Y(E),.0354 if w else .0332; hw,hh=(.0182,.0101) if w else(.0164,.0066); up,low=(np.array(v)*[hw,hh]+[cx,cy] for v in LIDS[w]); kw=dict(both=True)
    b.paint(i,[*up,*low[-2:0:-1]],'white',**kw); whites=('white','white_shade'); b.band(i,up-[0,hh*.42],up,'white_shade',only=('white',),**kw)
    r=hh*(1.1 if w else 1.22); ix,iy=cx-.0006,cy+hh*(.12 if w else .16); disc=lambda rx,ry,dx=0,dy=0,n=14:[(ix+dx+rx*np.cos(t),iy+dy+ry*np.sin(t)) for t in np.arange(n)*2*np.pi/n]
    rx=r*(.93 if w else .95); b.paint(i,disc(rx,r),eyes,only=whites,**kw); b.paint(i,disc(rx*.8,r*.52,0,-r*.34),eyes+'_light',only=(eyes,),**kw); b.paint(i,disc(rx*.42,r*.5,0,-r*.02,10),'ink',only=(eyes,eyes+'_light'),**kw)
    for m in(1,-1):      # the light comes from one side
        for dx,dy,k in((-.36,.3,.27),(.38,-.42,.15)): b.paint(i,[(m*ix+rx*dx+k*r*np.cos(t),iy+r*dy+k*r*np.sin(t)) for t in np.arange(8)*np.pi/4],'white',only=(eyes,eyes+'_light','ink'))
    t=np.linspace(0,1,len(up)); thick=(.0026+.0034*t) if w else (.0017+.0021*t); wing=up.copy(); wing[-1]+=[.0046,.0052] if w else [.0016,.0006]
    b.band(i,up-[0,.0004],np.c_[wing[:,0],wing[:,1]+thick],'ink',**kw)
    if w: b.paint(i,[tuple(low[-2]),(up[-1][0]-.001,up[-1][1]-.0012),(wing[-1][0],wing[-1][1]+.002),(up[-2][0],up[-2][1])],'ink',only=('skin',),**kw)
    b.band(i,low[3:]-[0,.0011 if w else .0008],low[3:],'lash',only=('skin',),**kw)
    fold=up[1:-1]+[0,.0046 if w else .003]; b.band(i,fold,fold+[0,.0009],'skin_dark',only=('skin',),**kw)
    # Brows: a low heavy start at the nose, a rise, and a point.
    y=Y(B); line=np.array([(.0115,-.0026),(.022,.0018),(.0335,.0062),(.0445,.0094),(.0535,.0092)] if w else [(.0095,-.0022),(.021,.0012),(.033,.0048),(.044,.0076),(.0525,.0068)]); fat=np.array([.0036,.0042,.0038,.0027,.0004])*(1.55 if w else 1.95)
    b.band(i,line+[0,y],np.c_[line[:,0],line[:,1]+y+fat],brow,**kw)
    # Mouth: upper lip with its bow, lower lip, and the line between them.
    y=Y(M); m=.0188 if w else .0205; top=[(0,.005),(.0038,.0062),(.0098,.0042),(m,.0016 if w else .0004)]; bow=np.array(top)+[0,y]; mid=np.array([(0,-.0004),(.0038,.0),(.0095,.0),(m,.0014 if w else .0002)])+[0,y]; bottom=np.array([(0,-.0094),(.0058,-.0087),(.0122,-.0052),(m*.97,.001 if w else 0)])+[0,y]
    if w: b.band(i,mid,bow,'lips',**kw); b.band(i,bottom,mid,'lips_light',**kw)
    else: b.band(i,mid+[0,-.0002],mid+(bow-mid)*.62,'skin_dark',**kw); b.paint(i,[(-.0062,y-.0096),(.0062,y-.0096),(.0045,y-.0086),(-.0045,y-.0086)],'skin_shade')
    b.band(i,mid-[0,.0009],mid+[0,.0005],'lip_line',**kw)
    n=.0052 if w else .0068; b.paint(i,[(n-.0022,Y(U-.005)),(n+.0018,Y(U-.001)),(n+.0014,Y(U+.006)),(n-.0018,Y(U+.003))],'skin_shade' if w else 'skin_dark',**kw)
    return i

def cap(b,line,thick,colour,lift=0.,wave=None,kind='Head',light=None,top=1.):
    """Hair (or a hat) over the skull down to `line`: {degrees from the front: height}, the same on both sides."""
    sides=48; t=np.arange(sides)*360/sides; away=np.abs((t+180)%360-180); L=PchipInterpolator(sorted(line),[line[k] for k in sorted(line)])(away); rings=[]
    for u,q in((0,-.15),(.0,.1),(.05,.5),(.14,.85),(.28,1),(.42,1),(.56,1),(.7,1),(.82,1),(.91,1),(.97,1),(1,1)):
        h=np.minimum(L+(top-L)*u,.995); p=face_at(b,t,h); T=np.full(sides,thick*q)
        if wave is not None: T=T*(1+wave(t,u))
        rings.append(p+outward(p)*T[:,None]+[0,1,0]*(lift*step(h,.6,1.))[:,None])
    C=[colour]*(len(rings)-1); c=np.ones(sides*len(rings)); c[:sides*3]=.8; c=c*(1+.10*np.tile(np.random.default_rng(1).uniform(-1,1,sides),len(rings)))
    return b.loft(rings,C,kind,crease=75,tint=np.c_[c,c,c,np.ones(len(c))])

def strand(b,path,width,thick,colour,hang=False,root=.45,steps=14):
    """A lock of hair over the skull: a leaf shape with a long point, fine strands along it and a soft light round the crown.
    path: (degrees, height, distance from the skull) a few times. With `hang` it falls straight below the ears
    instead of following the jaw."""
    P=np.array(path,float); u=np.linspace(0,1,len(P)); v=np.linspace(0,1,steps); P=np.stack([CubicSpline(u,P[:,k])(v) if len(P)>3 and k<2 else PchipInterpolator(u,P[:,k])(v) for k in range(3)],1); h=np.minimum(P[:,1],.992)
    q=face_at(b,P[:,0],np.maximum(h,.5) if hang else np.maximum(h,np.where(np.abs(P[:,0])>75,.4,0))); n=outward(q); low=np.abs(P[:,0])>75; q[low]*=(1-(1.8 if b.woman else 1.)*np.maximum(.4-h[low],0)*(not hang))[:,None]**np.array([1,0,1]); q[:,1]=CHIN+TALL*h; n=n*np.where(hang&(h<.5),0.,1.)[:,None]*[0,1,0]+n*[1,0,1]; n/=np.linalg.norm(n,axis=1,keepdims=True); q+=n*P[:,2:]*(1-.25*step(h,.78,.97))[:,None]; rings=[]
    across=np.linspace(-1,1,13); g=np.random.default_rng(int(abs(P[:,0]@v)*97+width*1e5)); fine=g.uniform(-1,1,13); fine[[0,-1]]=-1.6; rise=np.sqrt(np.maximum(1-across**2,0))**.8*(1+.10*fine); tint=[]
    for k in range(steps):
        d=q[min(k+1,steps-1)]-q[max(k-1,0)]; d/=np.linalg.norm(d); m=n[k]-d*(n[k]@d); m/=np.linalg.norm(m); side=np.cross(d,m); s=v[k]
        w=width*1.1*(root+(1-root)*step(np.array(s),0,.36))*(1-.98*max(0,(s-.36)/.64)**.9); e=thick*(1-.94*s**1.5)
        rings.append(np.array([*[q[k]+side*a*w/2+m*(r*e-.35*e) for a,r in zip(across,rise)],q[k]-m*e*.75]))
        c=(.70+.30*step(np.array(s),.0,.22))*(1+.16*bell(s,.5,.2)-.22*step(np.array(s),.7,1.))*(1+.30*bell(h[k],SHINE,.055)*np.clip(1+.8*fine,0,2))*(1+.13*fine)*(1+.05*g.uniform(-1,1)); tint.append(np.r_[c,.5])
    tint=np.concatenate(tint); return b.loft(rings,colour,'Head',crease=85,tint=np.c_[tint,tint,tint,np.ones(len(tint))])

SHINE=.83      # the height of the light on hair

def curtain(b,frm,low,colour,out=.014):
    """The dark inside of hair that hangs round the back and sides from `frm` degrees, down to height `low`."""
    t=np.linspace(frm,360-frm,40); rows=np.linspace(.78,low,8); O=[]; I=[]
    for h in rows:
        p=face_at(b,t,np.full(40,max(h,.5))); p[:,1]=CHIN+TALL*h; n=p*[1,0,1]; n/=np.linalg.norm(n,axis=1,keepdims=True); O.append(p+n*out); I.append(p+n*(out-.01))
    V=np.concatenate([*O,*I]); F=[]; R=len(rows); N=40; o=lambda r,k:r*N+k; i=lambda r,k:(R+r)*N+k
    for r in range(R-1):
        for k in range(N-1): F+=[(o(r,k),o(r,k+1),o(r+1,k+1)),(o(r,k),o(r+1,k+1),o(r+1,k)),(i(r,k),i(r+1,k+1),i(r,k+1)),(i(r,k),i(r+1,k),i(r+1,k+1))]
        for k,f in((0,1),(N-1,0)): q=[(o(r,k),o(r+1,k),i(r+1,k)),(o(r,k),i(r+1,k),i(r,k))]; F+=q if f else [x[::-1] for x in q]
    for r,f in((0,1),(R-1,0)):
        for k in range(N-1): q=[(o(r,k),i(r,k+1),o(r,k+1)),(o(r,k),i(r,k),i(r,k+1))]; F+=q if f else [x[::-1] for x in q]
    V=np.array(V); b.add(V,F,colour,b.weights(V,'Head'),55)

SHORT={0:.80,14:.785,27:.755,42:.715,58:.665,70:.58,80:.46,90:.47,102:.56,114:.42,130:.24,155:.14,180:.12}

def short_back(b,c,lift=.014,flick=.024,seed=1):
    """The back and sides of short hair: three rows of locks, each over the one below."""
    g=np.random.default_rng(seed); j=lambda s:g.uniform(-s,s); ends=PchipInterpolator([64,78,92,106,120,140,180],[.5,.42,.47,.40,.24,.13,.09])
    for a in np.arange(110,181,17):
        for m in(1,-1): e=float(ends(a)); strand(b,[(m*a,.62,.004),(m*(a+j(4)),.44,lift*.9),(m*(a+3+j(7)),e+.1,lift*.8),(m*(a+6+j(9)),e-.02+j(.02),flick*.4)],.058,.012,c)
    for a in np.arange(72,181,18):
        for m in(1,-1): e=float(ends(a)); strand(b,[(m*(a-6),.88,.006),(m*(a+2+j(4)),.70,lift*1.3),(m*(a+9+j(5)),max(e+.1,.36),lift*1.2),(m*(a+17+j(6)),max(e,.22)+j(.03),flick*1.15)],.062,.014,c)
    for a in np.arange(58,181,22):
        for m in(1,-1): strand(b,[(m*a*.85,.992,.013),(m*(a-3),.91,lift*1.8),(m*(a+6+j(5)),.72,lift*1.75),(m*(a+19+j(6)),.52+j(.05),flick*1.6)],.07,.015,c)

def hair(b,style,c):
    d=c+'_dark'
    if style=='messy':      # parted in the middle: bangs rise, arch over and fall to the brows; every tip flicks out
        cap(b,SHORT,.012,c,.012); short_back(b,c,.014,.034,3)
        for m,o in((1,0),(-1,-8)):
            for path,wide in(([(0,.89,.004),(9,.965,.030),(28,.92,.038),(48,.76,.030),(60,.56,.020),(68,.42,.024)],.062),([(0,.885,.004),(6,.95,.033),(20,.885,.036),(34,.73,.023),(42,.58,.013),(45,.49,.014)],.05),([(0,.88,.004),(3,.93,.030),(12,.85,.031),(21,.70,.017),(25,.585,.010)],.038),([(1,.87,.004),(3,.90,.024),(7,.82,.024),(10,.71,.013),(9,.63,.010)],.026)):
                strand(b,[(m*a*(1 if m>0 else .93)+o,h-(.012 if m<0 else 0),d_) for a,h,d_ in path],wide,.014,c)
        for path in([(-14,.95,.008),(-34,.985,.028),(-62,.88,.036),(-92,.74,.036),(-112,.64,.050)],[(8,.95,.008),(30,.985,.028),(62,.87,.036),(94,.72,.036),(116,.62,.050)],[(-40,.97,.010),(-80,.95,.030),(-118,.80,.034),(-142,.64,.048)],[(36,.97,.010),(84,.94,.030),(122,.78,.034),(148,.60,.048)]): strand(b,path,.06,.014,c)
        for a,h in((66,.70),(84,.60),(102,.72),(118,.52),(138,.66),(160,.54)):
            for m in(1,-1): strand(b,[(m*(a-18),h+.09,.018),(m*(a-8),h+.05,.034),(m*(a+3),h-.01,.048),(m*(a+10),h+.02,.066)],.026,.008,c)
        for m in(1,-1): strand(b,[(m*74,.66,.006),(m*78,.54,.009),(m*80,.43,.007),(m*79,.30,.003)],.036,.007,c)
        for path in([(-10,.955,.010),(-16,.985,.034),(-32,.97,.052)],[(-2,.955,.010),(10,.985,.032),(26,.975,.046)]): strand(b,path,.016,.006,c)
    elif style=='swept':      # a high sweep off a parting, a few bangs under it
        cap(b,SHORT,.013,c,.016); short_back(b,c,.014,.028,5); flip=lambda path:[(-a,h,o) for a,h,o in path]
        for m in(1,-1): strand(b,[(m*74,.66,.006),(m*78,.54,.009),(m*80,.43,.007),(m*79,.32,.003)],.036,.007,c)
        for a,e,h,o in((-12,18,.635,.012),(-10,31,.575,.012),(-8,44,.53,.014)): strand(b,flip([(a-10,.86,.004),(a+6,.915,.034),(e*.8,.83,.034),(e,h+.11,.018),(e*1.02,h,o)]),.042,.013,c)
        for k in range(5):
            f=k/4; strand(b,flip([(-24-f*46,.835+f*.10,.002),(-10-f*20,.90+f*.07,.036-.010*f),(18+f*22,.90+f*.05,.046-.016*f),(46+f*38,.79+f*.05,.038-.010*f),(68+f*52,.63,.026),(88+f*56,.48-f*.02,.036)]),.064,.017,c)
        for k in range(4): strand(b,flip([(-26-k*9,.85+.035*k,.002),(-44-k*8,.83+.03*k,.018),(-68-k*9,.67+.03*k,.016),(-92-k*12,.47+.04*k,.028)]),.05,.013,c)
    elif style=='parted':      # combed, close to the head
        cap(b,SHORT,.012,c,.012); short_back(b,c,.010,.012,7)
        for k in range(5):
            f=k/4; strand(b,[(-30-f*42,.82+f*.14,.0),(-14-f*16,.88+f*.10,.024),(16+f*22,.87+f*.09,.028),(44+f*40,.76+f*.06,.020),(68+f*50,.60,.013),(86+f*56,.48,.012)],.058,.014,c)
        for k in range(4): strand(b,[(-31-k*9,.83+.035*k,.001),(-47-k*8,.80+.03*k,.012),(-70-k*9,.65+.03*k,.011),(-92-k*11,.48+.04*k,.011)],.046,.011,c)
    elif style=='buzz': cap(b,SHORT,.0045,c)
    elif style=='bob':      # off a side parting: a long sweep flicking out at one cheek, the other side tucked behind the ear, the ends flared and curled in
        cap(b,{0:.80,14:.79,26:.765,38:.725,52:.65,66:.57,90:.53,180:.5},.013,c,.012); curtain(b,118,.06,d,.012)
        for a in np.arange(104,181,15):
            for m in(1,-1): strand(b,[(m*a,.66,.018),(m*a,.40,.018),(m*a,.17,.012),(m*(a-2),.03,-.004)],.072,.016,c,True,.9)
        for k,a in enumerate(np.arange(90,181,15)):
            for m in(1,-1): z=1-.65*float(step(np.array(a),105,165)); strand(b,[(m*a*.8,.992,.014),(m*a*.93,.92,.030),(m*a,.70,.034),(m*a,.38,.053*z),(m*(a-2),.14,.046*z-.008*(1-z)),(m*(a-6),.02+.03*(k%2),.014)],.084,.018,c,True)
        for path,wide in(([(-16,.985,.010),(8,.985,.028),(40,.91,.038),(72,.66,.046),(86,.36,.062),(80,.12,.058),(62,.02,.030)],.085),([(-17,.96,.010),(6,.97,.033),(34,.88,.044),(62,.65,.050),(80,.42,.064),(98,.28,.092)],.07),([(-18,.93,.008),(2,.945,.036),(27,.85,.045),(53,.65,.045),(72,.47,.056),(92,.37,.084)],.06),([(-19,.90,.006),(-3,.915,.033),(18,.82,.040),(40,.64,.034),(57,.50,.032),(72,.41,.042)],.05),([(-19,.88,.004),(-8,.885,.026),(7,.78,.029),(20,.65,.018),(27,.56,.012)],.026)): strand(b,path,wide,.018,c,True,steps=15)
        for path,wide in(([(-22,.975,.008),(-40,.94,.024),(-68,.77,.034),(-96,.52,.046),(-104,.28,.060),(-92,.09,.054),(-72,.03,.030)],.08),([(-22,.94,.006),(-38,.88,.023),(-62,.73,.027),(-88,.57,.030),(-108,.40,.046),(-104,.20,.054),(-82,.11,.036)],.06),([(-23,.90,.004),(-34,.84,.016),(-52,.71,.016),(-74,.585,.014),(-98,.52,.018)],.042)): strand(b,path,wide,.016,c,True,steps=15)
    elif style=='bun':      # combed up into a bun, side-swept bangs, a loose lock by each cheek
        cap(b,{**SHORT,180:.16,155:.18},.008,c,.010); p=face_at(b,180,.93)+[0,.042,-.02]; a=np.arange(24)*np.pi/12
        b.loft([p+np.stack([np.cos(a)*.044*np.cos(q),np.full(24,.037*np.sin(q)),np.sin(a)*.044*np.cos(q)],1) for q in np.radians([-80,-58,-36,-14,10,32,54,74,86])],c,'Head',crease=80); b.loft([p+np.stack([np.cos(a)*.027,np.full(24,y),np.sin(a)*.027],1) for y in(-.048,-.026)],'red','Head')
        for q in range(6):      # strands wound round it
            e=q*np.pi/3; ux=np.array([np.cos(e),0,np.sin(e)]); uz=np.array([-np.sin(e),0,np.cos(e)]); rows=[]
            for z in np.linspace(-1.1,1.5,9): k=np.sqrt(max(1-((z-.2)/1.32)**2,.0)); n=ux*np.cos(z)+np.array([0,np.sin(z),0]); rows.append(p+n*[.0455,.039,.0455]+uz*.011*(z-.2)+k*(np.cos(a[::2])[:,None]*uz*.015+np.sin(a[::2])[:,None]*n*.004))
            b.loft(rows,[[d if s in(0,1) else c for s in range(12)]]*8,'Head',crease=75)
        for a_ in np.arange(62,181,17):
            for m in(1,-1): h=float(PchipInterpolator([62,80,100,120,150,180],[.58,.46,.49,.36,.25,.22])(a_)); strand(b,[(m*(165),.93,.014),(m*(a_*.6+70),(h+1.75)/2.7+.2,.016),(m*(a_+6),h+.2,.013),(m*a_,h,.003)],.062,.010,c)
        for k in range(3):
            for m in(1,-1): strand(b,[(m*150,.95,.014),(m*(64+18*k),.93,.016),(m*(30+16*k),.88,.013),(m*(18+14*k),.80-.028*k,.001)],.05,.010,c)
        for k,(e,h) in enumerate(((60,.44),(49,.475),(38,.51),(27,.545),(16,.585),(6,.63))): strand(b,[(-18,.96-.02*k,.004),(-8+e*.2,.95-.018*k,.018),(e*.75,.84,.024),(e+1,(h+.80)/2-.02,.018),(e+7,h-.035*(k%2),.010)],.052,.013,c)
        strand(b,[(-10,.97,.006),(36,.90,.022),(64,.66,.026),(70,.40,.034),(68,.20,.032),(62,.03,.018)],.046,.013,c,True); strand(b,[(-56,.80,.004),(-68,.60,.018),(-71,.38,.022),(-67,.14,.016)],.026,.009,c,True)
    elif style=='beanie':
        cap(b,{0:.715,60:.70,95:.58,180:.42},.017,c,.02,lambda t,u:.05*np.cos(np.radians(t)*24)*(u>0))
        t=np.arange(60)*6; away=np.abs((t+180)%360-180); L=PchipInterpolator([0,60,95,180],[.69,.68,.56,.40])(away); rows=[]
        for q,o in((0,.004),(-.005,.016),(.0,.023),(.03,.0255),(.12,.0255),(.15,.022),(.155,.006)): p=face_at(b,t,L+q); rows.append(p+outward(p)*[1,0,1]*(o+(.0014*np.cos(np.radians(t)*30) if o>.01 else 0))[:,None] if o>.01 else p+outward(p)*[1,0,1]*o)
        b.loft(rows,d,'Head',crease=50)

def beard(b,i,kind,c):
    Y=lambda v:CHIN+TALL*v
    if kind=='full':
        t=np.linspace(-92,92,41); away=np.abs(t); up=PchipInterpolator([0,10,17,24,45,70,92],[.13,.135,.16,.27,.27,.36,.46])(away); rows=[]
        for u,q in((0,-.002),(0,.007),(.15,.012),(.4,.015),(.7,.016),(.92,.014),(1,.008),(1,-.004)): h=up+(np.interp(away,[0,30,92],[-.045,-.03,.12])-up)*u; p=face_at(b,t,np.maximum(h,0)); p[:,1]=Y(h); rows.append(p+outward(p)*[1,.6,1]*q*np.interp(away,[0,60,92],[1,.8,.35])[:,None])
        V=np.concatenate(rows); n=41; F=[]
        for r in range(len(rows)-1):
            for k in range(n-1): a=r*n+k; F+=[(a,a+1,a+n+1),(a,a+n+1,a+n)]
        F=np.array(F); q=V[F]; out=(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])*(q.mean(1)-[0,Y(.3),0])).sum(); part=b.add(V,F,c,b.weights(V,'Head'),60)
        if out*np.einsum('ij,ij->i',q[:,0]-V.mean(0),np.cross(q[:,1]-V.mean(0),q[:,2]-V.mean(0))).sum()<0: s=b.parts[part]; s=s[:,::-1].copy(); s[:,:,3:6]*=-1; b.parts[part]=s
    if kind in('full','goatee','moustache'):
        z=lambda v,x:-curve(SKULL[False],[v])[0][1]+.35*x*x/.06
        for s in(1,-1): b.solid([(s*x,Y(v),z(v,x)-o) for x,v,o in((.0,.262,.009),(.0,.222,.0105),(.014,.258,.007),(.014,.213,.009),(.027,.212,.003),(.026,.185,.003),(0,.24,-.008),(.02,.22,-.008))],c,'Head',crease=50)
    if kind=='goatee': b.solid([(x,Y(v),-curve(SKULL[False],[max(v,0)])[0][1]-o) for x,v,o in((-.014,.135,.004),(.014,.135,.004),(-.019,.07,.008),(.019,.07,.008),(-.014,-.02,.007),(.014,-.02,.007),(0,-.035,.004),(-.015,-.01,-.012),(.015,-.01,-.012),(0,.1,-.01))],c,'Head',crease=50)
    if kind=='short':      # painted on: round the mouth and up the jaw to the ears
        kw=dict(only=('skin',),both=True); line=np.array([(0,.128),(.012,.132),(.022,.15),(.03,.185),(.04,.2),(.05,.235),(.058,.3),(.064,.39),(.08,.45)]); line[:,1]=Y(line[:,1]); b.band(i,np.c_[line[:,0],line[:,1]*0+Y(-.1)],line,c,**kw)
        b.paint(i,[(0,Y(.262)),(0,Y(.222)),(.022,Y(.215)),(.0245,Y(.25))],c,**kw); b.paint(i,[(.022,Y(.215)),(.0245,Y(.25)),(.028,Y(.2)),(.0235,Y(.17))],c,**kw)

# --- Clothes -------------------------------------------------------------------

def person(name,top,bottom,feet,hair_,eyes='eye_brown',face=None,big=1.,wear='shirt',neck='turtle',sleeves='long',brow=None,
    yoke=None,sides=None,arms=None,stripe=None,cargo=False,knees=False):
    """One look. `yoke`, `sides`, `arms` and `stripe` are the colours of shoulders, side panels, sleeves and the stripe down the legs."""
    b=Body(name.endswith('_f')); w=b.woman; size=.88 if w else 1.; t,td=top,top+'_dark'; c,cd=bottom,bottom+'_dark'; kind,fc,fd,sole=feet; boots=kind=='boots'; seam='stitch' if c=='jeans' else cd; creased=boots and c!='jeans' and not cargo
    for s in(1,-1):
        k=leg(b,s,.25 if boots else .092,(c,cd),big,.004,None if boots else .3); shoe(b,s,fc,fd,sole,.29 if boots else .1,'lace' if kind=='sneakers' else None,big); put_hand(b,s,size)
        if creased: b.paint(k,[(s*LEG-.0012,.28),(s*LEG+.0012,.28),(s*LEG+.0012,.87),(s*LEG-.0012,.87)],cd)
        if knees: b.paint(k,[(s*LEG-.048,.415),(s*LEG-.036,.395),(s*LEG+.036,.395),(s*LEG+.048,.415),(s*LEG+.052,.54),(s*LEG+.036,.565),(s*LEG-.036,.565),(s*LEG-.052,.54)],cd)
        if stripe: b.paint_side(k,[(-.011,.1),(.011,.1),(.011,1),(-.011,1)],stripe,s)
        if cargo:      # a flat pocket on the thigh, its flap darker
            def pocket(low,high,out,wide,colour):
                P=[]
                for y in(low,high):
                    o=float(curve(LEGS[w],[y])[0][0])*big+.004
                    for z,q in((-wide,-.027),(-wide*.6,-.002),(wide*.6,-.002),(wide,-.027)): P+=[(s*(LEG+o+q+out),y,z),(s*(LEG+o*.5),y,z*.9)]
                b.solid(P,colour,'leg',s)
            pocket(.63,.745,.007,.054,c); pocket(.718,.758,.011,.057,cd)
    # Trousers round the hips, up to the belt.
    belt=1.095 if w else 1.05; foot=TRUNK[w][0][0]+.002; at=np.r_[foot,foot+.01,np.arange(foot+.023,belt,.018),belt+.012]; hips=b.loft(trunk(b,at,big,.004),c,'trunk',soft='hips',crease=80)
    b.paint(hips,[(-.0013,.9),(.0013,.9),(.0013,belt),(-.0013,belt)],cd); x=.15 if w else .155
    b.paint(hips,[(x-.052,belt),(x-.049,belt),(x+.012,belt-.085),(x+.009,belt-.085)],seam,both=True)      # pockets
    for m in(1,-1): b.paint(hips,[(m*.045,belt-.052),(m*.115,belt-.05),(m*.115,belt-.053),(m*.045,belt-.055)],seam,look=1)
    if creased: b.paint(hips,[(LEG-.0012,.8),(LEG+.0012,.8),(LEG-.012,belt-.03),(LEG-.014,belt-.03)],cd,both=True)
    if stripe:
        for s in(1,-1): b.paint_side(hips,[(-.011,.8),(.011,.8),(.011,1.1),(-.011,1.1)],stripe,s)
    tucked=wear in('shirt','uniform'); loose={'shirt':.003 if w else .005,'uniform':.008,'sweater':.011,'hoodie':.016,'jacket':.014,'pullover':.008}[wear]; low=belt-.004 if tucked else belt-.075
    room=lambda y:loose*(1-.6*step(y,1.4,1.48))+(.009*bell(y,belt+.036,.04,.02) if tucked else (.012*bell(y,low+.062,.05,.018)-.4*loose*bell(y,low,.035)))
    rings=lambda at:[trunk(b,[y],big,float(room(np.array(y))))[0] for y in at]; at=np.unique(np.r_[low,np.arange(low+.012,1.16,.009),np.arange(1.17,1.535,.0135),1.54]); R=rings(at); a=np.arange(56)*np.pi/28; b.belt=belt if tucked else low
    if not tucked:      # clear of the trousers
        for k,y in enumerate(at):
            if y<belt+.02: q=trunk(b,[y],big,.0075)[0]; far=np.linalg.norm(q[:,[0,2]],axis=1)>np.linalg.norm(R[k][:,[0,2]],axis=1); R[k]=np.where(far[:,None],q,R[k])
    tint=[]
    for k,y in enumerate(at): wave=np.sin((y-low)/.048*2*np.pi+2.2*np.sin(a*2+.7)+.8*np.sin(a*5)); R[k],shade=wrinkle(R[k],np.zeros(3),wave,np.full(56,.0022*bell(y,low+.065,.05)+.0011*bell(y,1.22,.05))*(.35+.65*np.abs(np.cos(a)))); tint.append(shade)
    shirt=b.loft(R,t,'trunk',crease=80,soft='chest',tint=np.concatenate(tint))
    def front(y,x=0): q=rings([y])[0]; q=q[q[:,2]<0]; q=q[np.argsort(q[:,0])]; return float(np.interp(x,q[:,0],q[:,2]))
    if not tucked: b.slice(shirt,(0,low+.042,0),(0,-1,0),td)
    else:
        b.loft([r for y,q in((belt,.004),(belt+.002,.0115),(belt+.032,.0115),(belt+.034,.004)) for r in trunk(b,[y],big,q)],'belt','trunk',crease=40); zb=trunk(b,[belt+.017],big,.0115)[0]; zb=zb[zb[:,2]<0]; zb=zb[np.argsort(zb[:,0])]; at_belt=lambda x:float(np.interp(x,zb[:,0],zb[:,2]))
        b.solid([(x,belt+y,at_belt(0)+q) for x in(-.019,.019) for y in(.001,.033) for q in(-.004,.006)],'buckle','trunk'); b.solid([(x,belt+y,at_belt(0)+q) for x in(-.012,.012) for y in(.008,.026) for q in(-.005,.002)],'belt','trunk')
        for x in((-.085,-.048,.048,.085) if w else(-.115,-.062,.062,.115)): b.solid([(x+p,belt+y,at_belt(x)+q) for p in(-.0055,.0055) for y in(-.008,.033) for q in(-.0035,.008)],c,'trunk')
    far={'long':.525,'pushed':.36}[sleeves]
    for s in(1,-1):
        ac=arms or t; k=arm(b,s,0,far,ac,big,loose+.001,ac+'_dark',pushed=far<.5); out=b.along(s); on=lambda d:np.array([s*b.side,SHOULDER,0])+out*d
        if yoke: b.recolour(k,ac,yoke,(on(.058),-out))
        for col in {ac,yoke or ac}: b.recolour(k,col,(col if col.endswith('_dark') else col+'_dark') if col!=yoke else 'ink',((s*(b.side+.0135),0,0),(s,0,0)),((s*(b.side+.0153),0,0),(-s,0,0)))      # the sleeve's seam
        if far<.5: arm(b,s,far-.05,.545,'skin',big,0,ball=False)
    if sides:      # panels from under the arms down to the hips, following the waist
        y=np.linspace(low-.01,1.385,14); x=curve(TRUNK[w],y)[:,0]*big*(.60+.28*step(y,1.2,1.385)); inner=np.c_[x,y]; outer=np.c_[x*0+.4,y]
        for look in(-1,1): b.band(shirt,inner,outer,sides,look=look,both=True,only=(t,))
    if yoke: b.recolour(shirt,t,yoke,((0,1.366,-.1),(0,1,0)))
    # Necks of the shirts.
    r=.039 if w else .061; N=lambda rows,col,kind='trunk':b.loft([ring(0,c_,y,r+o,r+o,(r+o)*1.04,28) for y,o,c_ in rows],col,kind,crease=50)
    def neckline(low_,high,rib):
        n=(0,.14,-(high-low_))
        if rib: b.slice(shirt,(0,low_-rib,-.07),n,td)
        b.slice(shirt,(0,low_,-.07),n,None)
    if neck=='turtle':      # its foot lies on the shoulders, then it stands up and rolls over
        foot=1.503 if w else 1.512; lie=lambda y,o:trunk(b,[y],1.,o)[0]; rows=[lie(foot,.0005),lie(foot+.002,.003),lie(foot+.011,.0035)]+[ring(0,c_,y,r+o,r+o,(r+o)*1.04,56) for y,o,c_ in((1.53,.0115,.0115),(1.544,.0105,.0105),(1.558,.0105,.0085),(1.568,.0095,.0075),(1.573,.006,.007),(1.571,.001,.007),(1.55,-.002,.008))]
        shade=[.72,.8,.95,1.04,1.,1.06,1.1,1.,.7,.6]; b.loft(rows,yoke or t,'trunk',crease=70,tint=np.repeat(np.array([[v,v,v,1] for v in shade]),56,0))
    elif neck=='crew': neckline(1.478,1.515,.010)
    if wear=='uniform':
        neckline(1.503,1.52,0); N([(1.49,.013,.015),(1.512,.011,.0135),(1.534,.0085,.011),(1.537,.005,.011),(1.525,-.001,.011)],t)
        for s in(1,-1): b.solid([(s*x,y,z) for x,y,z in((.006,1.522,-.054),(.006,1.508,-.064),(.052,1.536,-.03),(.056,1.514,-.042),(.044,1.463,front(1.463,.044)-.007),(.034,1.466,front(1.466,.034)-.008),(.044,1.47,front(1.47,.044)+.006))],td,'trunk')
        b.paint(shirt,[(-.013,belt),(.013,belt),(.013,1.49),(-.013,1.49)],td)
        for s in(1,-1): b.paint(shirt,[(s*.042,1.315),(s*.112,1.315),(s*.112,1.385),(s*.042,1.385)],td); b.paint(shirt,[(s*.039,1.37),(s*.115,1.37),(s*.115,1.39),(s*.077,1.383),(s*.039,1.39)][::1],t)
        for y in np.arange(belt+.07,1.47,.075): b.solid([(np.cos(a)*.0055,y+np.sin(a)*.0055,front(y)-q) for a in np.arange(8)*np.pi/4 for q in(-.004,.003)],'white','trunk')
        b.solid([(.078+np.cos(a)*q_,1.42+np.sin(a)*q_*1.15,front(1.42,.078)-q+.004) for k,a in enumerate(np.arange(10)*np.pi/5) for q_ in((.018,.012)[k%2],) for q in(-.004,.009)],'badge','trunk')
    elif wear=='hoodie':
        neckline(1.499,1.52,0); y0=low+.05; b.paint(shirt,[(-.1,y0),(.1,y0),(.105,y0+.055),(.07,y0+.135),(-.07,y0+.135),(-.105,y0+.055)],td); b.paint(shirt,[(-.094,y0),(.094,y0),(.098,y0+.053),(.066,y0+.129),(-.066,y0+.129),(-.098,y0+.053)],t)
        a=np.arange(30)*np.pi/15; k_=np.sin(a); H=[]      # the hood, lying round the neck and down the back
        for o,y in((.010,1.478),(.028,1.474),(.041,1.494),(.04,1.522),(.026,1.541),(.012,1.54),(.003,1.515)): H.append(np.stack([np.cos(a)*(r+o),y+.022*np.clip(k_,0,1)-.026*np.clip(-k_,0,1)**2,.013+k_*(r+o)*np.where(k_>0,1.3,1.12)],1))
        b.loft(H,td,'trunk',crease=70); b.solid([(x,y,z) for x,y,z in((-.078,1.525,.06),(.078,1.525,.06),(-.06,1.55,.09),(.06,1.55,.09),(-.088,1.455,.112),(.088,1.455,.112),(0,1.35,.137),(-.04,1.365,.133),(.04,1.365,.133),(-.05,1.47,.16),(.05,1.47,.16),(0,1.515,.15),(0,1.4,.162))],t,'trunk',crease=70)
        for s in(1,-1):
            for y in np.arange(1.33,1.455,.0125): b.solid([(s*.03+p_,y+e,front(y+e,.03)+q) for e in(0,.0135) for p_ in(-.003,.003) for q in(-.005,.006)],'lace','trunk')
            b.solid([(s*.03+p_,y,front(y,.03)+q) for y in(1.315,1.334) for p_ in(-.0042,.0042) for q in(-.007,.006)],'sneaker_dark','trunk')
    elif wear=='jacket':
        b.paint(shirt,[(0,1.3),(.02,1.36),(.052,1.56),(-.052,1.56),(-.02,1.36)],'tee')
        b.paint(shirt,[(-.0028,low),(.0028,low),(.0028,1.31),(-.0028,1.31)],'buckle'); b.solid([(x,y,front(1.3)-q) for x in(-.004,.004) for y in(1.278,1.302) for q in(-.004,.006)],'buckle','trunk')
        for s in(1,-1):
            b.paint(shirt,[(s*.0,1.295),(s*.004,1.295),(s*.0245,1.36),(s*.0205,1.36)],'buckle'); b.paint(shirt,[(s*.0205,1.36),(s*.0245,1.36),(s*.056,1.54),(s*.052,1.54)],'buckle'); b.paint(shirt,[(s*.1,low+.07),(s*.1035,low+.07),(s*.13,low+.15),(s*.1265,low+.15)],'buckle')
            a=np.linspace(-1.02,np.pi/2,12); f=lambda o,q:[(s*(r+o)*np.cos(v),q+.012*np.sin(v),.013+(r+o)*1.05*np.sin(v)) for v in a]
            b.loft([np.array(f(o+.005,y)+f(o-.005,y)[::-1]) for y,o in((1.472,.026),(1.5,.02),(1.53,.0175),(1.548,.02),(1.552,.018))],td,'trunk',crease=50)
    style,hc=hair_; i=head(b,eyes,brow or ('hair_black_dark' if hc in('hair_black','black') else 'hair_brown_dark'))
    b.beard=face=='stubble'
    if face: beard(b,i,face,hc if hc.startswith('hair') else 'hair_brown')
    b.hair=len(b.parts); hair(b,style,hc); return b.write(name,size)

BOOTS=('boots','boot','boot_dark','sole'); BROWN=('boots','brown_boot','brown_dark','sole'); SNEAKERS=('sneakers','sneaker','sneaker_dark','sneaker_dark')
# top, trousers, feet, hair, then what differs.
PEOPLE=dict(
    ray=dict(top='tan',bottom='jeans',feet=BROWN,hair_=('parted','hair_pale'),eyes='eye_grey',wear='jacket',neck='',big=1.05),
    haskins=dict(top='khaki',bottom='black',feet=BOOTS,hair_=('buzz','hair_pale'),eyes='eye_grey',wear='uniform',neck='',big=1.05),
    lena_f=dict(top='leather',bottom='charcoal',feet=BOOTS,hair_=('bun','hair_black'),wear='jacket',neck=''),
    op_a=dict(top='navy',bottom='stone',feet=BOOTS,hair_=('messy','hair_black'),face='stubble',neck='crew',sleeves='pushed',sides='navy_dark',cargo=True,knees=True),
    op_b=dict(top='navy',bottom='charcoal',feet=BROWN,hair_=('swept','hair_blond'),eyes='eye_grey',sleeves='pushed',yoke='navy_dark',knees=True),
    op_a_f=dict(top='navy',bottom='charcoal',feet=BOOTS,hair_=('bob','hair_auburn'),sides='navy_dark',stripe='navy'),
    op_b_f=dict(top='navy',bottom='slate',feet=BOOTS,hair_=('bun','hair_black'),yoke='navy_dark',cargo=True),
    plain=dict(top='olive',bottom='jeans',feet=BROWN,hair_=('parted','hair_brown'),face='short',wear='sweater',neck='crew',sleeves='pushed',big=1.03),
    officer=dict(top='khaki',bottom='black',feet=BOOTS,hair_=('parted','hair_brown'),face='moustache',wear='uniform',neck='',sleeves='pushed',stripe='khaki_dark'),
    thug_a=dict(top='red',bottom='black',feet=SNEAKERS,hair_=('buzz','hair_black'),face='short',wear='hoodie',neck='',big=1.05,arms='charcoal'),
    thug_b=dict(top='grey',bottom='tan',feet=BROWN,hair_=('beanie','black'),face='full',wear='sweater',neck='crew',sleeves='pushed',big=1.08,yoke='grey_dark',cargo=True),
    thug_c=dict(top='leather',bottom='jeans',feet=BOOTS,hair_=('swept','hair_black'),wear='jacket',neck=''),
    thug_a_f=dict(top='red',bottom='black',feet=SNEAKERS,hair_=('bob','hair_pale'),eyes='eye_blue',wear='hoodie',neck='',stripe='lace'),
    thug_c_f=dict(top='leather',bottom='jeans',feet=BOOTS,hair_=('bob','hair_black'),eyes='eye_grey',wear='pullover',sides='leather_dark'))

if __name__=='__main__':
    for name in sys.argv[1:] or PEOPLE: print(name,person(name,**PEOPLE[name]),'triangles')
