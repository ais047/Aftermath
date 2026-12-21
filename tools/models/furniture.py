"""The furniture and other props, built from plain solids like the cars (cars.py).

    python tools/models/furniture.py [name ...]

Writes assets/models/props/*.glb. Each piece is drawn at the size kit.py shows it
(SIZE), in metres with its front to -Z, and written in a unit box that kit.py scales
back. Change a size here and in kit.py together, then rerun both."""
import json,sys
from pathlib import Path
import numpy as np
from build import OUT,write_glb
from shapes import Solid,palette,rgb

COLOURS={k:rgb(v) for k,v in dict(oak='a87a52',oak_light='bf9065',oak_dark='7d5738',ash='cbaa80',ash_light='d9bd96',walnut='6b4a35',walnut_dark='4d3527',
    teal='5d8584',teal_light='6f9997',teal_dark='456665',linen='cdc7b8',sheet='b9b2a2',stone='bdb8ab',stone_dark='b5b1a6',white='c9cbc7',white_dark='a7abaa',enamel='b7bdbe',
    steel='8c969e',steel_light='aab3b9',steel_dark='5f6971',iron='3c434a',iron_dark='272c31',black='1d2023',screen='11161b',glass='6d93a1',chrome='c4cbd0',
    red='a8443b',red_light='bd5a4d',red_dark='7c302b',gold='d09c45',gold_dark='a1762f',green='4f7153',green_dark='3a5640',green_bin='3f6149',felt='3c7a58',felt_dark='2f6348',
    leaf='5f8a4e',leaf_light='77a15d',leaf_dark='476b3f',bark='6f5440',bark_dark='57412f',soil='4c3a2d',clay='b06f50',card='c49a6c',card_dark='a67f55',tape='dcc398',straw='d9bb6a',straw_dark='b99a4e',twine='8f7338',
    blue='4d6f95',blue_dark='3a5474',paper='f0ede4',rubber='2a2d30',rust='9c5c42',book_red='964c44',book_blue='486585',book_green='557a5a',book_sand='c9b183',book_plum='6d506b',yellow='e0b04a',yellow_dark='b3862f',lamp='f2e2b4').items()}

# name -> (size across, up, deep; what draws it)
PROPS={}
def prop(*size):
    def keep(f): PROPS[f.__name__]=(size,f); return f
    return keep

def handle(s,x,y,z,w=.12,colour='iron',up=False):
    """A bar handle on a front at depth z."""
    if up: s.box(x,y-w/2,z-.022,.018,w,.016,colour,.004)
    else: s.box(x,y-.009,z-.022,w,.018,.016,colour,.004)
    for k in(-1,1): s.box(x+(0 if up else k*w*.38),y+(k*w*.38 if up else 0)-.006,z-.01,.012,.012,.022,colour,0)

def door(s,x,y,z,w,h,colour,inner=None,grip=None,metal='iron'):
    """A panelled door or drawer front standing out from z, with a sunken middle."""
    s.box(x,y,z-.008,w,h,.02,colour,.005); r=min(.055,w*.2,h*.24)
    if inner: s.box(x,y+r,z-.0185,w-2*r,h-2*r,.004,inner,0)
    if grip=='mid': handle(s,x,y+h*.5,z-.016,min(.16,w*.4),metal)
    elif grip=='top': handle(s,x,y+h-.06 if h>.2 else y+h*.5,z-.016,min(.16,w*.4),metal)
    elif grip in('left','right'): handle(s,x+(w/2-.045)*(1 if grip=='right' else -1),y+h*.5 if h<.9 else y+h*.46,z-.016,.14,metal,True)

def cabinet(s,w,h,d,colour,inner,cols,top=None,kick=.08,rows=1,x=0,grip='doors',z=0):
    """A box on a kick board with a grid of fronts: doors opening in pairs, or drawers."""
    t=.04 if top else 0; s.box(x,0,z+.03,w-.04,kick,d-.08,'iron_dark',0); s.box(x,kick,z+.012,w,h-kick-t,d-.024,colour,.006)
    if top: s.box(x,h-t,z,w+.0,t,d,top,.008)
    cw=(w-.03)/cols; ch=(h-kick-t-.03)/rows
    for i in range(cols):
        for j in range(rows): door(s,x-w/2+.015+cw*(i+.5),kick+.015+ch*j+.005,z-d/2+.024,cw-.012,ch-.01,inner,colour,('left' if i%2 else 'right') if grip=='doors' else grip)

def legs(s,w,d,h,t,colour,inset=.05,taper=.0):
    for x in(-1,1):
        for z in(-1,1): s.box(x*(w/2-inset-t/2),0,z*(d/2-inset-t/2),t,h,t,colour,.005)

def cushion(s,x,y,z,w,h,d,colour,c=.045): s.box(x,y,z,w,h,d,colour,min(c,h*.35))

def couch(s,w,h,d,n,body,seat,arm=.2,feet='walnut'):
    for x in(-1,1):
        for z in(-1,1): s.box(x*(w/2-.1),0,z*(d/2-.1),.06,.09,.06,feet,.005)
    s.box(0,.08,.02,w-.04,.26,d-.06,body,.02); s.box(0,.2,d/2-.14,w-.04,h-.24,.24,body,.05)
    for x in(-1,1): s.box(x*(w/2-arm/2),.08,0,arm,.56,d,body,.045)
    a=(w-2*arm)/n
    for i in range(n):
        x=-w/2+arm+a*(i+.5); cushion(s,x,.33,-.1,a-.014,.17,d-.3,seat)
        s.at(x,.48,d/2-.27,tilt=-9); s.box(0,0,0,a-.02,h-.52,.17,seat,.05); s.at()

def books(s,x0,x1,y,z,h,seed,colours=('book_red','book_blue','book_green','book_sand','book_plum','linen')):
    r=np.random.default_rng(seed); x=x0
    while x<x1-.03:
        b=r.uniform(.028,.055); t=h*r.uniform(.68,.95)
        if r.random()<.1: x+=.07; continue
        s.box(x+b/2,y,z,b-.003,t,.2,str(r.choice(colours)),.003); x+=b

def bed(s,w,h,d,pillows):
    legs(s,w,d,.16,.08,'walnut',.02); s.box(0,.14,-.02,w,.16,d-.06,'oak',.01); s.box(0,.1,d/2-.04,w,h-.1,.08,'oak',.015); s.box(0,h-.06,d/2-.045,w,.06,.1,'oak_dark',.01)
    cushion(s,0,.29,-.04,w-.05,.2,d-.14,'linen',.05)
    cushion(s,0,.34,-.36,w-.005,.19,d-.86,'teal',.045); s.box(0,.385,.365,w,.155,.22,'teal_light',.04)
    a=w/pillows
    for i in range(pillows): s.at(-w/2+a*(i+.5),.48,d/2-.34,tilt=-12); cushion(s,0,0,0,min(a-.1,.74),.13,.42,'white',.055); s.at()

def tree_(s,blobs,h,r):
    s.rod(0,0,0,r,h*.62,'bark',sides=8,r2=r*.62)
    for x,y,z,q,c,k in blobs: s.blob(x,y,z,q,q*.86,q,c,k,38,.08)

@prop(.76,1.2,1.0)
def office_chair(s,w,h,d):
    for k in range(5):
        a=k*2*np.pi/5+np.pi/2; x,z=np.cos(a),np.sin(a); s.hull([(x*q+z*t,y,z*q-x*t) for q,y0,y1 in((.02,.07,.13),(.31,.065,.09)) for t in(-.022,.022) for y in(y0,y1)],'iron'); s.rod(x*.31-.02,.035,z*.31,.035,.04,'rubber','x',8)
    s.rod(0,.1,0,.028,.36,'steel',sides=10); s.box(0,.42,0,.28,.05,.28,'iron',.01); cushion(s,0,.46,-.02,.56,.1,.54,'steel_dark')
    s.box(0,.45,.27,.07,.26,.03,'iron',.005); s.at(0,.66,.27,tilt=8); cushion(s,0,0,0,.52,h-.68,.09,'steel_dark',.035); s.at()
    for x in(-1,1): s.box(x*.32,.48,.05,.035,.22,.05,'iron',.005); s.box(x*.32,.69,-.0,.07,.035,.32,'iron',.01)

def tyre(s,x,y,z,r,w,axis='y'):
    s.rod(x,y,z,r,w,'rubber',axis,18,c=w*.22)

@prop(2.6,1.2,1.0)
def sofa(s,w,h,d): couch(s,w,h-.1,d,3,'teal','teal_light')
@prop(1.1,1.2,1.0)
def armchair(s,w,h,d): couch(s,w,h-.1,d,1,'teal','teal_light',.19)
@prop(1.3,.46,.68)
def coffee_table(s,w,h,d):
    legs(s,w,d,h-.05,.065,'oak_dark',.03); s.box(0,h-.05,0,w,.05,d,'oak',.012); s.box(0,.13,0,w-.14,.025,d-.14,'oak_light',.004); s.box(.28,.155,.05,.28,.03,.2,'book_blue',.004); s.box(.28,.185,.05,.25,.025,.19,'linen',.004)
@prop(1.7,1.23,.535)
def tv_stand(s,w,h,d):
    cabinet(s,w,.5,d,'oak','oak_light',3,'oak_dark'); s.box(0,.5,.03,.5,.025,.24,'black',.005); s.box(0,.5,.05,.1,.12,.05,'black',0); s.box(0,.58,.04,1.36,.65,.05,'black',.012); s.box(0,.6,.0135,1.31,.605,.004,'screen',0)
@prop(1.5,2.0,.432)
def bookcase(s,w,h,d):
    s.box(0,0,d/2-.015,w-.02,h-.02,.02,'oak_dark',0)
    for x in(-w/2+.02,0,w/2-.02): s.box(x,0,.0,.04,h,d,'oak',.005)
    for k,y in enumerate((0,.42,.81,1.2,1.59,h-.04)):
        s.box(0,y+(.0 if k else .05),0,w-.03,.035,d-.02,'oak',.003)
        if k<5:
            for i in(0,1):
                a,b=(-w/2+.05,-.03) if i==0 else(.03,w/2-.05); stop=b-[.0,.25,.12,.3,.05][(k+2*i)%5]; books(s,a,stop,y+(.035 if k else .085),-.03,.32,k*2+i+3)
                if stop<b-.2: s.box(b-.1,y+(.035 if k else .085),0,.13,.14,.13,('clay','blue','gold')[(k+i)%3],.02)
    s.box(0,0,.02,w-.02,.06,d-.06,'oak_dark',0)
@prop(2.0,1.2,.785)
def counter(s,w,h,d): cabinet(s,w,h,d,'oak','oak_light',4,'stone')
@prop(2.4,1.2,1.135)
def island(s,w,h,d):
    cabinet(s,w-.1,h-.02,d,'teal_dark','teal',4,'stone'); s.box(0,h-.05,0,w,.05,d,'stone',.01); s.box(.55,h-.008,.1,.5,.004,.34,'steel_light',0)
@prop(1.6,1.2,1.6)
def corner_counter(s,w,h,d):
    for W,D,x,z in((w,.7,0,.45),(.7,.92,.45,-.34)): s.box(x,.08,z,W-.03,h-.12,D-.03,'oak',.004); s.box(x,0,z,W-.12,.08,D-.12,'iron_dark',0); s.box(x,h-.04,z,W,.04,D,'stone',0)
    for x in(-.62,-.22): door(s,x,.1,.115,.37,h-.17,'oak_light','oak','right' if x<-.5 else 'left')
    s.at(.115,0,0,turn=90)
    for z in(.18,.57): door(s,z,.1,0,.37,h-.17,'oak_light','oak','right' if z<.4 else 'left')
    s.at()
@prop(.9,1.95,.895)
def fridge(s,w,h,d):
    s.box(0,.05,.03,w,h-.05,d-.07,'white',.02); s.box(0,0,.03,w-.08,.06,d-.12,'iron_dark',0); s.box(0,.08,-d/2+.035,w-.01,1.16,.065,'white',.018); s.box(0,1.26,-d/2+.035,w-.01,.66,.065,'white',.018); s.box(0,1.235,-d/2+.07,w-.02,.03,.04,'steel_dark',0)
    for y,l in((.95,.4),(1.42,.28)): handle(s,-w/2+.09,y,-d/2+.012+.02,l,'steel_light',True)
@prop(.85,1.08,.735)
def stove(s,w,h,d):
    s.box(0,.05,.015,w,.84,d-.07,'white',.012); s.box(0,0,.02,w-.06,.06,d-.1,'iron_dark',0); s.box(0,.885,0,w,.025,d-.02,'iron',.005); s.box(0,.9,d/2-.04,w,h-.9,.07,'white',.012)
    s.box(0,.24,-d/2+.035,w-.05,.46,.045,'white_dark',.01); s.box(0,.31,-d/2+.013,w-.22,.27,.006,'screen',0); handle(s,0,.655,-d/2+.015+.015,w-.2,'steel_light'); s.box(0,.07,-d/2+.035,w-.05,.14,.04,'white_dark',.008)
    for k in range(5): s.rod(-.3+.15*k,.79,-d/2+.05,.026,-.035,'iron','z',10)
    for x in(-.2,.2):
        for z in(-.17,.15): s.rod(x,.905,z,.105,.012,'black',sides=14); s.rod(x,.912,z,.04,.014,'steel_dark',sides=10); s.box(x,.922,z,.2,.012,.016,'iron_dark',0); s.box(x,.922,z,.016,.012,.2,'iron_dark',0)
@prop(1.9,.82,.96)
def dining_table(s,w,h,d):
    legs(s,w,d,h-.05,.085,'oak_dark',.05); s.box(0,h-.14,0,w-.2,.1,d-.2,'oak_dark',.004)
    for k in range(4): s.box(0,h-.05,(k-1.5)*d/4,w,.05,d/4-.004,('oak','oak_light')[k%2],.006)
@prop(.54,.9,.56)
def dining_chair(s,w,h,d):
    for x in(-1,1): s.box(x*(w/2-.035),0,-d/2+.045,.045,.45,.045,'oak_dark',.005); s.box(x*(w/2-.035),0,d/2-.04,.045,h,.045,'oak_dark',.006); s.box(x*(w/2-.035),.18,0,.025,.03,d-.1,'oak_dark',0)
    s.box(0,.44,-.01,w,.045,d-.02,'oak',.012)
    for y in(.58,.76): s.box(0,y,d/2-.04,w-.09,.1,.022,'oak',.005)
@prop(1.9,.9,2.2)
def double_bed(s,w,h,d): bed(s,w,h,d,2)
@prop(1.0,.9,2.2)
def single_bed(s,w,h,d): bed(s,w,h,d,1)
@prop(1.4,.25,2.0)
def mattress(s,w,h,d):
    cushion(s,0,0,0,w,h,d,'linen',.05); s.box(0,h*.42,0,w,.03,d,'sheet',0)
@prop(.6,.64,.555)
def nightstand(s,w,h,d): cabinet(s,w,h,d,'oak','oak_light',1,'oak_dark',rows=2,grip='mid')
@prop(1.55,1.2,.635)
def dresser(s,w,h,d): cabinet(s,w,h,d,'oak','oak_light',2,'oak_dark',rows=4,grip='mid')
@prop(1.7,2.15,.735)
def wardrobe(s,w,h,d): cabinet(s,w,h,d,'oak','oak_light',3,'oak_dark')
@prop(.56,.86,.82)
def toilet(s,w,h,d):
    s.hull([(x*a,y,z) for y,a,z0,z1 in((0,.13,-.2,.2),(.24,.15,-.24,.2)) for x in(-1,1) for z in(z0,z1)],'white'); a=np.linspace(0,np.pi,9)
    rim=lambda r,y,k=1:[(np.cos(q)*r*.2,y,-.14-np.sin(q)*.25*r*k) for q in a]+[(x*.2*r,y,.18) for x in(-1,1)]
    s.hull(rim(.72,.2)+rim(1,.36)+rim(1,.4),'white'); s.hull(rim(1.06,.405)+rim(1.06,.43)+rim(1.0,.445),'white_dark'); s.box(0,.36,.3,w-.1,.44,.2,'white',.02); s.box(0,.8,.3,w-.06,.05,.22,'white',.012); s.box(0,.845,.3,.07,.015,.04,'chrome',.003)
@prop(1.9,.64,.9)
def bathtub(s,w,h,d):
    a=np.arange(20)*2*np.pi/20; box=lambda v:np.sign(v)*np.abs(v)**.45; ring=lambda W,D,y:np.stack([W/2*box(np.cos(a)),np.full(20,y),D/2*box(np.sin(a))],1)
    R=[ring(w-.2,d-.2,0),ring(w-.06,d-.06,.5),ring(w-.0,d-.0,h-.05),ring(w,d,h),ring(w-.16,d-.16,h),ring(w-.24,d-.24,.3),ring(w-.5,d-.42,.16)]; t=[]
    for p,q in zip(R,R[1:]):
        for i in range(20): j=(i+1)%20; t+=[[p[i],q[j],p[j]],[p[i],q[i],q[j]]]
    for i in range(20): t.append([R[-1][i],[0,.16,0],R[-1][(i+1)%20]])
    t=np.array(t,float); t=t if np.cross(t[0,1]-t[0,0],t[0,2]-t[0,0])@t[0,0]>0 else t[:,::-1]
    k=4*40; s.add(t[:k],'white'); s.add(t[k:],'white_dark'); s.box(w/2-.1,h,0,.05,.03,.2,'chrome',.004)
@prop(1.1,2.12,1.115)
def shower_stall(s,w,h,d):
    s.box(0,0,0,w,.12,d,'white',.015); s.box(0,.1,d/2-.02,w,h-.1,.04,'enamel',0); s.box(w/2-.02,.1,0,.04,h-.1,d,'enamel',0)
    for y in np.arange(.4,2,.3): s.box(0,y,d/2-.042,w-.04,.008,.004,'white_dark',0); s.box(w/2-.042,y,0,.004,.008,d-.04,'white_dark',0)
    s.box(-w/2+.02,.12,0,.03,h-.15,d-.02,'glass',0); s.box(0,h-.05,-d/2+.03,w,.04,.04,'steel_light',0)
    for k in range(6): s.box(-w/2+.09+.085*k,.16,-d/2+.03+.012*(k%2),.09,h-.22,.02,('teal','teal_light')[k%2],.006)
    s.rod(.3,1.5,d/2-.06,.012,.42,'chrome',sides=8); s.rod(.3,1.88,d/2-.16,.07,.03,'chrome',sides=12)
@prop(1.3,1.1,.655)
def vanity(s,w,h,d):
    cabinet(s,w,.86,d,'oak','oak_light',3,None); s.box(0,.84,0,w,.05,d,'stone',.008); s.box(0,.86,d/2-.02,w,h-.86,.03,'stone',.005); a=np.arange(16)*np.pi/8
    for r,y,c in((1,.892,'white'),(.82,.897,'white_dark'),(.2,.9,'iron')): s.hull([(np.cos(q)*.27*r,y+k,-.03+np.sin(q)*.19*r) for q in a for k in(-.02,0)],c)
    s.rod(0,.88,.2,.018,.15,'chrome',sides=8); s.box(0,1.015,.13,.028,.022,.16,'chrome',.004)
@prop(.8,.89,.82)
def washer(s,w,h,d):
    s.box(0,.02,.02,w,h-.02,d-.04,'white',.018); s.box(0,h-.16,-d/2+.018,w-.04,.12,.02,'white_dark',.004); z=-d/2+.02
    for r,q,c in((.27,.02,'steel_light'),(.22,.0,'iron'),(.185,-.008+.01,'glass')): s.rod(0,.4,z+.02,r,-.03-{'steel_light':0,'iron':.005,'glass':.008}[c],c,'z',20)
    s.rod(.26,h-.1,z+.0,.035,-.02,'steel_dark','z',12); s.box(-.2,h-.125,z-.006,.2,.05,.008,'screen',0)
@prop(3.0,1.25,.885)
def bar_counter(s,w,h,d):
    s.box(0,0,.04,w-.1,.1,d-.18,'black',0); s.box(0,.1,.04,w-.06,h-.17,d-.14,'walnut',.006); s.box(0,h-.07,0,w,.07,d,'walnut_dark',.02); n=6; a=(w-.12)/n
    for i in range(n): door(s,-w/2+.06+a*(i+.5),.16,-d/2+.1,a-.05,h-.34,'oak_dark','walnut')
    s.rod(-w/2+.04,.2,-d/2+.04,.022,w-.08,'gold','x',10)
    for i in range(4): s.box(-w/2+.3+i*(w-.6)/3,.185,-d/2+.06,.03,.03,.1,'gold_dark',0)
@prop(2.1,1.2,1.0)
def booth(s,w,h,d):
    s.box(0,0,.04,w-.06,.12,d-.12,'black',0); s.box(0,.1,0,w,.28,d-.02,'walnut',.01); s.box(0,.1,d/2-.09,w,h-.1,.16,'walnut',.015); n=6; a=(w-.06)/n; cushion(s,0,.36,-.1,w-.02,.15,d-.22,'red',.04)
    for i in range(n): s.at(-w/2+.03+a*(i+.5),.48,d/2-.22,tilt=-7); s.box(0,0,0,a-.004,h-.56,.12,'red' if i%2 else 'red_light',.035); s.at()
@prop(.46,.8,.44)
def bar_stool(s,w,h,d): s.rod(0,0,0,.2,.03,'steel',sides=18,c=.008); s.rod(0,.02,0,.028,.68,'steel_light',sides=10); s.rod(0,.25,0,.16,.018,'steel',sides=18); s.rod(0,h-.12,0,.2,.03,'steel_light',sides=18); s.rod(0,h-.095,0,.215,.095,'red',sides=18,c=.03)
@prop(2.6,.905,1.45)
def pool_table(s,w,h,d):
    for x in(-1,1):
        for z in(-1,1): s.box(x*(w/2-.22),0,z*(d/2-.2),.17,.6,.17,'walnut_dark',.02)
    s.box(0,.55,0,w-.12,.24,d-.12,'walnut',.02); s.box(0,.8,0,w-.16,.035,d-.16,'felt',0)
    for z in(-1,1): s.box(0,.76,z*(d/2-.065),w,.12,.13,'walnut',.015); s.box(0,.82,z*(d/2-.15),w-.4,.045,.05,'felt_dark',.008)
    for x in(-1,1): s.box(x*(w/2-.065),.76,0,.13,.12,d,'walnut',.015); s.box(x*(w/2-.15),.82,0,.05,.045,d-.4,'felt_dark',.008)
    for x in(-1,0,1):
        for z in(-1,1): s.rod(x*(w/2-.13),.83,z*(d/2-(.13 if x else .1)),.065,.056,'black',sides=14)
    for i,(x,z,c) in enumerate(((.5,0,'red'),(.56,.034,'gold'),(.56,-.034,'blue'),(.62,.068,'black'),(.62,0,'red_dark'),(.62,-.068,'green'),(-.6,.1,'paper'),(-.1,-.3,'gold'))): s.blob(x,.865,z,.03,.03,.03,c,i,24,0)
    s.at(-.2,.895,.1,turn=12); s.rod(-.7,0,0,.009,1.35,'ash_light','x',6); s.at()
@prop(.86,1.72,.7)
def jukebox(s,w,h,d):
    a=np.linspace(0,np.pi,11); arch=lambda W,y,t,z0,z1:[(np.cos(q)*W/2,y+np.sin(q)*t,z) for q in a for z in(z0,z1)]+[(x*W/2,.06,z) for x in(-1,1) for z in(z0,z1)]
    s.box(0,0,.03,w,.1,d-.06,'walnut_dark',.01); s.hull(arch(w-.04,1.32,.4,-d/2+.1,d/2-.02),'red'); s.hull(arch(w-.14,1.32,.33,-d/2+.06,0),'gold'); s.hull(arch(w-.26,1.32,.26,-d/2+.035,0),'red_dark')
    s.hull([(np.cos(q)*.27,1.22+np.sin(q)*.27,z) for q in a for z in(-d/2+.02,0)],'screen'); s.rod(0,1.3,-d/2+.025,.12,-.006,'black','z',18); s.rod(0,1.3,-d/2+.02,.04,-.006,'gold','z',12)
    s.hull([(x,y,z) for x in(-.3,.3) for y,z in((.98,-d/2+.04),(1.12,-d/2+.04),(1.0,-d/2),(.98,0),(1.12,0))],'chrome')
    for i in range(6): s.box(-.2+.08*i,.16,-d/2+.028,.045,.72,.016,('gold','lamp')[i%2],.004)
@prop(1.8,1.12,.85)
def desk(s,w,h,d):
    s.box(0,.74,0,w,.05,d,'oak',.01)
    for x in(-1,1): s.box(x*(w/2-.04),0,0,.045,.74,d-.08,'iron',.005)
    s.box(0,.4,d/2-.06,w-.12,.34,.02,'steel_dark',0); s.box(w/2-.34,.2,.02,.46,.54,d-.16,'steel',.008)
    for k in range(3): door(s,w/2-.34,.21+.178*k,-d/2+.1+.008,.44,.168,'steel_light',None,'mid')
    s.box(-.1,.79,.2,.24,.02,.18,'black',.004); s.box(-.1,.8,.24,.05,.1,.03,'black',0); s.box(-.1,.83,.215,.6,.29,.03,'black',.008); s.box(-.1,.845,.197,.56,.25,.004,'screen',0); s.box(-.1,.79,-.1,.42,.02,.14,'iron',.004); s.box(.22,.79,-.1,.06,.025,.1,'iron',.01)
    for k in range(3): s.at(.58,.79+.012*k,.05,turn=5*k-5); s.box(0,0,0,.21,.011,.29,'paper',0); s.at()
    s.rod(-.62,.79,.12,.04,.1,'red',sides=12)
def filing(s,w,h,d,n):
    s.box(0,.03,.01,w,h-.03,d-.03,'steel',.008); s.box(0,0,.02,w-.05,.04,d-.06,'iron_dark',0); a=(h-.07)/n
    for k in range(n): door(s,0,.05+a*k,-d/2+.024,w-.04,a-.015,'steel_light',None); handle(s,0,.05+a*(k+.42),-d/2+.01,.16,'iron'); s.box(0,.05+a*(k+.66),-d/2+.005,.14,.06,.006,'paper',0)
@prop(.74,1.2,.715)
def filing_cabinet(s,w,h,d): filing(s,w,h,d,3)
@prop(.85,1.16,.835)
def safe(s,w,h,d):
    for x in(-1,1):
        for z in(-1,1): s.box(x*.32,0,z*.3,.1,.06,.1,'black',0)
    s.box(0,.05,.03,w,h-.05,d-.07,'iron',.025); s.box(0,.12,-d/2+.06,w-.12,h-.2,.06,'steel_dark',.015); s.box(0,.17,-d/2+.032,w-.22,h-.3,.012,'iron',.005)
    s.rod(-.1,.75,-d/2+.035,.075,-.03,'chrome','z',20); s.rod(-.1,.75,-d/2+.01,.045,-.01,'iron_dark','z',16)
    for k in range(3): a=k*2*np.pi/3+.5; s.hull([(-.1+np.cos(a)*q-np.sin(a)*t,.5+np.sin(a)*q+np.cos(a)*t,-d/2+.012+z) for q in(0,.11) for t in(-.011,.011) for z in(0,.02)],'chrome')
    s.rod(-.1,.5,-d/2+.035,.03,-.034,'chrome','z',12)
    for y in(.28,.9): s.box(w/2-.05,y,-d/2+.05,.05,.13,.05,'chrome',.008)
@prop(2.4,1.75,.84)
def workbench(s,w,h,d):
    legs(s,w,d,.82,.09,'steel_dark',.03); s.box(0,.8,0,w,.09,d,'ash',.01); s.box(0,.22,.04,w-.14,.04,d-.16,'steel',0)
    s.box(-.55,.28,0,.6,.5,d-.2,'red',.008)
    for k in range(3): door(s,-.55,.29+.163*k,-d/2+.11,.57,.153,'red_light',None,'mid','chrome')
    s.box(.45,.26,.05,.42,.26,.34,'card',.005); s.box(.45,.515,.05,.43,.012,.06,'tape',0); s.box(0,.89,d/2-.03,w,h-.89,.04,'ash_light',.005); z=d/2-.06
    for x in(-.95,-.72,-.5): s.box(x,1.12,z,.035,.42,.02,'steel_light',.004); s.box(x,1.12,z-.004,.05,.17,.03,('red','blue','gold')[round(x*4)%3],.008)
    s.box(-.15,1.25,z,.24,.035,.025,'oak_dark',.005); s.box(-.04,1.2,z,.06,.13,.04,'steel_dark',.006)
    for k in range(4): s.rod(.25+.13*k,1.35,z+.02,.045-.006*k,-.02,'steel_light','z',10)
    s.box(.85,1.1,z-.04,.5,.02,.14,'steel',0)
    for k in range(4): s.box(.67+.12*k,1.12,z-.04,.09,.12,.09,('green','red','gold','blue')[k],.008)
    s.box(.75,.89,-.22,.16,.05,.2,'blue_dark',.008); s.box(.75,.94,-.16,.13,.09,.06,'blue',.008); s.box(.75,.94,-.29,.13,.09,.05,'blue',.008); s.rod(.75,.97,-.4,.012,.12,'chrome','z',8)
@prop(1.28,1.16,.735)
def tool_chest(s,w,h,d):
    for x in(-1,1):
        for z in(-1,1): s.rod(x*(w/2-.12)-.02,.05,z*(d/2-.12),.05,.04,'rubber','x',10)
    s.box(0,.1,.015,w,h-.14,d-.05,'red',.012); s.box(0,h-.045,0,w,.045,d,'iron',.01); y=.13
    for a in(.24,.2,.16,.14,.12,.1): s.box(0,y,-d/2+.035,w-.06,a-.012,.02,'red_light',.004); handle(s,0,y+a*.62,-d/2+.028,w-.3,'chrome'); y+=a
@prop(2.6,2.16,.882)
def parts_shelf(s,w,h,d):
    for x in(-w/2+.03,0,w/2-.03):
        for z in(-d/2+.03,d/2-.03): s.box(x,0,z,.05,h,.05,'steel_dark',0)
    for k,y in enumerate((.12,.8,1.48)):
        s.box(0,y,0,w,.045,d,'steel',.004)
        for i in range(4):
            x=-w/2+.36+i*.625; c=(i*2+k)%5; y0=y+.045
            if c==0: s.box(x,y0,0,.48,.38,.56,'card',.005); s.box(x,y0+.376,0,.485,.008,.07,'tape',0); s.box(x,y0+.14,-.283,.18,.12,.004,'paper',0)
            elif c==1:
                for q in(-.13,.13): s.rod(x+q,y0,-.08,.1,.3,('blue','red')[q>0],sides=12,c=.01); s.rod(x+q,y0+.29,-.08,.06,.02,'steel_light',sides=10)
            elif c==2: s.box(x,y0,0,.46,.2,.58,'blue',.012); s.box(x,y0+.2,0,.44,.18,.54,'gold',.012)
            elif c==3: tyre(s,x-.2,y0+.25,0,.25,.16,'x'); tyre(s,x-.01,y0+.25,0,.25,.16,'x')
            else: s.box(x,y0,.02,.44,.24,.5,'card_dark',.005); s.box(x-.04,y0+.24,0,.32,.2,.38,'card',.005)
@prop(.94,1.21,.92)
def tyre_stack(s,w,h,d):
    n=5
    for k in range(n): x,z=[(0,0),(.012,-.01),(-.01,.006),(.008,.01),(-.004,-.006)][k]; tyre(s,x,k*h/n,z,.45,h/n-.004); s.rod(x,k*h/n+.0+h/n*.45,z,.452,.012,'iron_dark',sides=18)
    s.rod(0,h-.012,0,.28,.0135,'black',sides=18); s.rod(0,h-.01,0,.23,.013,'iron_dark',sides=18)
@prop(1.2,2.14,1.8)
def engine_hoist(s,w,h,d):
    for x in(-1,1):
        s.hull([(x*(q+t),y,z) for q,z in((.5,-d/2+.05),(.26,d/2-.16)) for t in(-.05,.05) for y in(.1,.2)],'yellow')
        for q,z in((.5,-d/2+.08),(.3,d/2-.12)): s.rod(x*q-.03,.06,z,.06,.06,'rubber','x',10)
    s.box(0,.1,d/2-.2,.7,.1,.12,'yellow',.008); s.box(0,.1,d/2-.2,.14,1.72,.14,'yellow',.01)
    s.hull([(x,y+q,z) for x in(-.06,.06) for y,z in((1.76,d/2-.14),(h-.12,-d/2+.12)) for q in(0,.12)],'yellow_dark'); s.hull([(x,y,z+q) for x in(-.035,.035) for y,z in((.75,d/2-.3),(1.8,d/2-.72)) for q in(-.04,.04)],'iron')
    s.rod(0,1.55,-d/2+.16,.012,.48,'steel_light',sides=6); s.box(0,1.46,-d/2+.16,.06,.1,.05,'red',.01); s.box(0,1.38,-d/2+.13,.03,.09,.03,'iron',0)
@prop(.68,.89,.66)
def oil_drum(s,w,h,d):
    s.rod(0,0,0,.315,h-.015,'red',sides=20,c=.012)
    for y in(.0,.28,.57,h-.04): s.rod(0,y,0,.33,.035,'red_light',sides=20,c=.008)
    s.rod(0,h-.02,0,.29,.012,'red_dark',sides=20); s.rod(.16,h-.012,.06,.045,.012,'steel_light',sides=10); s.rod(-.14,h-.012,-.1,.025,.012,'steel_light',sides=10)
@prop(2.2,1.23,1.1)
def grow_table(s,w,h,d):
    legs(s,w,d,.6,.07,'steel_dark',.02); s.box(0,.56,0,w,.05,d,'steel',.005); s.box(0,.6,0,w,.07,d,'white_dark',.008); r=0
    for i in range(5):
        for j in range(2):
            x,z=(i-2)*.43,(j-.5)*.5; s.rod(x,.64,z,.13,.2,'iron',sides=12,r2=.16); s.rod(x,.825,z,.145,.02,'soil',sides=12); r+=1
            for k in range(3): a=k*2.1+r; s.blob(x+np.cos(a)*.08,.96+.07*k,z+np.sin(a)*.08,.145,.12,.145,('leaf_dark','leaf','leaf_light')[k],r*3+k,20,.18)
@prop(1.9,1.35,.9)
def cook_table(s,w,h,d):
    legs(s,w,d,.86,.05,'steel_dark',.02); s.box(0,.85,0,w,.04,d,'steel_light',.005); s.box(0,.25,0,w-.1,.03,d-.1,'steel',0)
    s.box(-.5,.89,.05,.62,.08,.42,'iron',.01)
    for x in(-.65,-.35): s.rod(x,.965,.05,.11,.012,'black',sides=14)
    s.rod(-.65,.977,.05,.12,.2,'steel',sides=16,c=.01); s.rod(-.65,1.17,.05,.125,.015,'steel_dark',sides=16); s.rod(-.35,.977,.05,.07,.1,'glass',sides=12,r2=.1); s.rod(-.35,1.075,.05,.035,.1,'glass',sides=10)
    s.rod(.1,.89,.2,.15,.4,'blue',sides=16,c=.02); s.rod(.1,1.28,.2,.05,.07,'white',sides=10)
    for x,z,c in((.4,.22,'white'),(.58,.2,'gold'),(.76,.24,'white')): s.rod(x,.89,z,.07,.2,c,sides=12,c=.01); s.rod(x,1.09,z,.05,.03,'iron',sides=10)
    s.box(.5,.89,-.2,.4,.03,.28,'steel',.005); s.box(.42,.92,-.2,.12,.05,.2,'paper',.01); s.box(.62,.92,-.2,.1,.05,.18,'teal_light',.01); s.box(-.1,.89,-.25,.16,.05,.22,'card',.005); s.rod(-.5,.28,0,.13,.4,'red',sides=14,c=.015); s.rod(-.2,.28,.05,.13,.4,'white_dark',sides=14,c=.015); s.box(.45,.28,0,.5,.3,.4,'card',.006)
@prop(1.81,1.82,1.11)
def stacked_boxes(s,w,h,d):
    def crate_(x,y,z,W,H,D,t=0): s.at(x,y,z,turn=t); s.box(0,0,0,W,H,D,'card',.006); s.box(0,H-.004,0,.07,.0065,D+.004,'tape',0); s.box(0,H*.72,-D/2-.001,.07,H*.28,.004,'tape',0); s.box(W*.27,H*.16,-D/2-.001,W*.24,H*.2,.004,'paper',0); s.at()
    for x,y,z,W,H,D,t in((-.46,0,0,.86,.62,1.0,0),(.46,0,.02,.86,.62,.98,1.5),(-.47,.62,.02,.82,.6,.94,-2),(.45,.62,0,.84,.6,.94,2),(-.44,1.22,.03,.8,.59,.86,3),(.5,1.22,0,.66,.42,.7,-8)): crate_(x,y,z,W,H,D,t)
@prop(2.5,1.2,.928)
def barricade(s,w,h,d):
    s.box(-.5,0,.1,1.4,.5,.66,'teal_dark',.04); s.at(-.5,.5,.12,turn=3); s.box(0,0,0,1.3,.5,.7,'oak',.01); s.box(0,.06,-.35,1.1,.38,.012,'oak_light',.004); s.at()      # a dresser on a couch
    s.at(.72,0,.05,turn=-5); s.box(0,0,0,.8,.6,.72,'card',.006); s.box(0,.596,0,.07,.008,.724,'tape',0); s.box(.03,.6,0,.66,.5,.6,'card_dark',.006); s.at()
    s.hull([(x,y+q,z) for x,y in((-1.2,.18),(1.2,.98)) for q in(0,.17) for z in(-.43,-.39)],'ash_light'); s.hull([(x,y+q,z) for x,y in((-1.2,1.0),(1.2,.3)) for q in(0,.17) for z in(-.465,-.435)],'ash')
@prop(2.2,1.23,1.3)
def dumpster(s,w,h,d):
    for x in(-1,1):
        for z in(-1,1): s.rod(x*.85-.03,.07,z*.45,.07,.06,'rubber','x',10)
    s.hull([(x*q,y,z) for q,y,z0,z1 in((1.0,.13,-.5,.55),(1.05,.95,-.61,.61),(1.05,1.12,-.52,.61)) for x in(-1,1) for z in(z0,z1)],'green_bin')
    for x in np.linspace(-.8,.8,5): s.hull([(x+q,y,z) for q in(-.03,.03) for y,z in((.18,-.48),(.9,-.58),(.18,-.55),(.9,-.645))],'green')
    s.box(0,.9,-.615,2.18,.07,.06,'green',.008)
    for x in(-1,1): s.box(x*1.07,.55,0,.06,.1,.9,'green',.01); s.hull([(x*.53+q,y+t,z) for q in(-.51,.51) for y,z in((1.1,-.6),(1.19,.63)) for t in(0,.035)],'iron'); s.box(x*.53,1.13,-.585,.3,.025,.06,'iron_dark',0)
@prop(.62,1.15,.72)
def wheelie_bin(s,w,h,d):
    s.hull([(x*q,y,z) for q,y,z0,z1 in((.22,.05,-.22,.24),(.28,1.0,-.3,.28)) for x in(-1,1) for z in(z0,z1)],'green_bin'); s.box(0,.95,-.01,w-.02,.06,.66,'green',.012)
    s.hull([(x*q,y,z) for q,y,z0,z1 in((.3,1.01,-.35,.3),(.27,h-.04,-.28,.28)) for x in(-1,1) for z in(z0,z1)],'green'); s.rod(-.2,h-.1,.33,.018,.4,'green_dark','x',8)
    for x in(-1,1): s.rod(x*.26-.025,.1,.25,.1,.05,'rubber','x',14)
    s.box(0,.45,-.272,.22,.2,.012,'green',.004)
@prop(1.32,.8,1.02)
def pallet_stack(s,w,h,d):
    n=5; a=h/n
    for k in range(n):
        y=k*a; s.at(0,y,0,turn=[0,1.2,-1,.8,-.6][k])
        for x in(-1,0,1): s.box(x*(w/2-.07),.02,0,.1,a-.045,d-.03,'ash',.004)
        for q in range(6): s.box(0,a-.026,(q-2.5)*(d-.14)/5,w-.04,.022,.12,('ash_light','ash')[(q+k)%2],.003)
        for q in(-1,0,1): s.box(0,.0,q*(d/2-.07),w-.04,.02,.1,'ash',0)
        s.at()
@prop(1.0,1.21,1.02)
def crate(s,w,h,d):
    s.box(0,.02,0,w-.07,h-.04,d-.07,'oak',0)
    for f in range(4):
        s.at(turn=90*f); W=w if f%2==0 else d; D=(d if f%2==0 else w)/2
        for k in range(5): s.box(0,.06+k*(h-.12)/5,-D+.03,W-.1,(h-.12)/5-.012,.02,('oak_light','oak')[k%2],.003)
        for y in(0,h-.1): s.box(0,y,-D+.018,W-.002,.1,.036,'oak_dark',.005)
        for x in(-1,1): s.box(x*(W/2-.05),.05,-D+.018,.1,h-.1,.036,'oak_dark',.005)
        s.at()
    for k in range(5): s.box((k-2)*(w-.1)/5,h-.04,0,(w-.1)/5-.01,.03,d-.08,('oak_light','oak')[k%2],.003)
def bale(s,x,y,z,w,h,d):
    s.box(x,y,z,w,h,d,'straw',.035)
    for q in(-.24,.24): s.box(x+q*w,y-.0,z,.025,h+.004,d+.006,'twine',.03)
    for k,q in enumerate((-.4,-.1,.12,.38)): s.box(x+q*w,y+h*(.25+.13*k),z-d/2-.0005,w*.14,.012,.004,'straw_dark',0)
@prop(1.6,.86,1.02)
def hay_bale(s,w,h,d): bale(s,0,0,0,w-.01,h-.01,d-.02)
@prop(2.82,1.83,1.52)
def stacked_hay(s,w,h,d):
    a=h/3-.002
    for k in range(3):
        for i in range(2):
            for j in range(2): bale(s,(i-.5)*(w/2)*(1 if k<2 else .92),k*h/3,(j-.5)*d/2*.99,w/2-.02,a,d/2-.02)
@prop(1.2,1.83,1.18)
def propane_tank(s,w,h,d):
    s.rod(0,0,0,.42,.1,'steel_dark',sides=20); s.rod(0,.06,0,.57,1.46,'white',sides=24,c=.12)
    for y in(.3,1.24): s.rod(0,y,0,.575,.03,'white_dark',sides=24)
    s.rod(0,1.5,0,.2,.2,'steel',sides=14); s.rod(0,1.68,0,.06,.1,'iron',sides=10); s.rod(0,h-.07,0,.11,.04,'red',sides=12); s.box(0,.75,-.575,.36,.24,.012,'red',0); s.box(0,.8,-.583,.24,.14,.004,'paper',0)
@prop(2.0,.84,1.7)
def picnic_table(s,w,h,d):
    for k in range(5): s.box(0,h-.045,(k-2)*.15,w,.045,.14,('ash','ash_light')[k%2],.006)
    for z in(-1,1):
        for k in range(2): s.box(0,.42,z*(.62+.15*k),w,.045,.14,('ash_light','ash')[k],.006)
    for x in(-1,1):
        s.box(x*.7,.35,0,.06,.08,d-.1,'oak_dark',.004); s.box(x*.7,h-.12,0,.06,.08,.68,'oak_dark',.004)
        for z in(-1,1): s.hull([(x*.7+q,y,z*(p+t)) for q in(-.07,-.02) for y,p in((0,.62),(h-.05,.2)) for t in(-.05,.05)],'oak_dark')
@prop(2.7,3.3,2.6)
def tree(s,w,h,d): tree_(s,[(0,2.2,0,1.0,'leaf_dark',1),(.5,2.35,.35,.78,'leaf',2),(-.52,2.45,-.25,.78,'leaf',3),(.15,2.72,-.3,.66,'leaf_light',4),(-.2,2.2,.6,.64,'leaf',5),(-.1,2.8,.15,.56,'leaf_light',6),(.6,2.1,-.55,.56,'leaf_dark',7)],h,.2)
@prop(2.2,3.4,1.5)
def dead_tree(s,w,h,d):
    def limb(a,b,r0,r1,c='bark'):
        a,b=np.array(a,float),np.array(b,float); u=np.cross(b-a,(.3,.2,1)); u/=np.linalg.norm(u); v=np.cross(b-a,u); v/=np.linalg.norm(v); q=np.arange(7)*2*np.pi/7; s.hull([p+r*(np.cos(t)*u+np.sin(t)*v) for p,r in((a,r0),(b,r1)) for t in q],c)
    limb((0,0,0),(.05,1.3,.03),.21,.15); limb((.05,1.25,.03),(-.08,2.3,-.05),.15,.1); limb((-.08,2.25,-.05),(.12,3.36,.05),.1,.02)
    for a,b,c in(((.04,1.35,0),(.62,2.0,.2),(1.05,2.75,.3)),((-.02,1.7,0),(-.6,2.3,-.25),(-1.05,2.5,-.5)),((-.05,2.2,0),(.35,2.75,-.4),(.45,3.2,-.65)),((-.6,2.28,-.25),(-.72,2.8,-.1),(-.65,3.15,.1))): limb(a,b,.085,.05,'bark_dark'); limb(b,c,.05,.012,'bark_dark')
def bush(s,w,h,d,n,seed):
    r=np.random.default_rng(seed); s.blob(0,h*.45,0,w*.42,h*.46,d*.42,'leaf_dark',seed,40,.1)
    for k in range(n): a=k*2*np.pi/n+.4; y=h*(.32+.36*(k%2)); q=.27+.03*r.random(); s.blob(np.cos(a)*w*.22,y,np.sin(a)*d*.22,w*q,h*.28,d*q,('leaf','leaf_light')[k%2],seed+k,26,.14)
    s.blob(0,h*.74,0,w*.28,h*.25,d*.28,'leaf_light',seed+50,26,.12)
@prop(.95,.8,.95)
def small_bush(s,w,h,d): bush(s,w,h,d,5,3)
@prop(1.05,1.35,1.0)
def tall_bush(s,w,h,d): bush(s,w,h,d,6,11)

# For the maps laid out in boxes (Furnishing): garden, motel and school.
@prop(1.6,1.8,.16)
def screen(s,w,h,d):
    for k in range(4): x=-w/2+w/8+k*w/4; s.at(x,0,0,turn=9*(1 if k%2 else -1)); s.box(0,.05,0,w/4-.01,h-.05,.03,'oak',.004); s.box(0,.14,0,w/4-.09,h-.23,.04,'linen',.003); s.at()
@prop(2.0,1.85,.2)
def fence(s,w,h,d):
    for k in range(10): s.box(-w/2+.1+k*.2,.04,-.03,.186,h-.08-.03*(k%2),.028,('ash','ash_light')[k%2],.004)
    for y in(.35,1.4): s.box(0,y,.015,w,.09,.04,'oak_dark',0)
    s.box(0,0,.055,.1,h,.09,'oak_dark',.008)
@prop(3.0,.8,.8)
def planter(s,w,h,d):
    s.box(0,0,0,w-.06,h-.06,d-.06,'stone',.015); s.box(0,h-.12,0,w,.12,d,'stone_dark',.015); s.box(0,h-.04,0,w-.16,.035,d-.16,'soil',0)
    for k in range(7): s.blob((k-3)*(w-.5)/6,h-.04+.0,(-.1,.1)[k%2],.2,.09,.2,('leaf','leaf_light','leaf_dark')[k%3],k,20,.16)
@prop(2.85,.68,.72)
def hedge(s,w,h,d):
    s.box(0,0,0,w-.1,h-.08,d-.1,'leaf_dark',.06)
    for k in range(6): s.blob((k-2.5)*w/6.2,h*.52,(-.05,.05)[k%2],.27,h*.46,d*.46,('leaf','leaf_light')[k%2],k+2,30,.1)
@prop(.85,1.78,.82)
def washer_dryer(s,w,h,d):
    start=len(s.tris); washer(s,w,h/2,d); lower=s.tris[start:]
    s.tris+=[q+np.array([0,h/2,0,0]) for q in lower]
@prop(3.2,1.8,1.4)
def tank(s,w,h,d):
    r=.66; s.rod(-w/2,h-.14-r,0,r,w,'white','x',24,c=.2)
    for x in(-.9,.9): s.box(x,0,0,.22,.75,1.0,'stone_dark',.01); s.rod(x-.04,h-.14-r,0,r+.012,.08,'steel','x',24)
    s.rod(0,h-.2,0,.2,.16,'steel_dark',sides=16,c=.02); s.rod(0,h-.06,0,.07,.06,'red',sides=10); s.box(0,h-.45-r,-r-.008,.6,.3,.03,'red',0); s.box(0,h-.4-r,-r-.014,.46,.2,.03,'paper',0)
@prop(.8,2.0,.4)
def lockers(s,w,h,d):
    s.box(0,0,.01,w,.1,d-.04,'iron_dark',0); s.box(0,.1,.01,w,h-.1,d-.02,'blue_dark',.004)
    for x in(-w/4,w/4):
        s.box(x,.12,-d/2+.012,w/2-.016,h-.15,.02,'blue',.004); s.box(x+.12,1.0,-d/2+.001,.035,.13,.014,'steel_light',.003)
        for k in range(3): s.box(x,1.68+.05*k,-d/2+.001,.2,.016,.006,'blue_dark',0); s.box(x,.26+.05*k,-d/2+.001,.2,.016,.006,'blue_dark',0)
@prop(3.0,.45,.35)
def bench(s,w,h,d):
    for x in(-w/2+.3,w/2-.3): s.box(x,0,0,.06,h-.04,d-.06,'iron',.005)
    for z in(-1,1): s.box(0,h-.05,z*d/4,w,.05,d/2-.008,'oak_light',.008)
    s.box(0,.2,0,w-.6,.04,.04,'iron',0)
@prop(3.0,1.2,1.2)
def bleachers(s,w,h,d):
    for k in range(3):
        y=h*(k+1)/3; z=-d/2+.2+.4*k; s.box(0,y-.05,z,w,.05,.3,'oak_light',.008); s.box(0,y-.4,z+.16,w,.36,.02,'steel',0)
        for x in(-w/2+.08,0,w/2-.08): s.box(x,0,z,.05,y-.05,.05,'steel_dark',0)
@prop(2.0,.8,1.2)
def gym_mats(s,w,h,d):
    for k in range(4): s.at((.01,-.015,.0,.012)[k],k*h/4,0,turn=(0,1,-.8,.5)[k]); s.box(0,0,0,w-.04,h/4-.006,d-.04,('blue','red')[k%2],.03); s.at()
    for k in range(4):
        for x in(-.6,.6): s.box(x,k*h/4+.07,-d/2+.008,.16,.04,.012,'linen',0)
def cart(s,w,h,d,colour):
    for x in(-1,1):
        for z in(-1,1): s.rod(x*(w/2-.12)-.02,.05,z*(d/2-.12),.05,.04,'rubber','x',10); s.box(x*(w/2-.03),.1,z*(d/2-.03),.05,h-.1,.05,'steel_dark',.004)
    s.box(0,.1,0,w,.05,d,'steel',.005)
    for z in(-1,1): s.box(0,h-.05,z*(d/2-.025),w,.05,.05,'steel_dark',0)
    for x in(-1,1): s.box(x*(w/2-.025),h-.05,0,.05,.05,d,'steel_dark',0)
    if colour: s.hull([(x*(w/2-a),y,z*(d/2-a)) for x in(-1,1) for z in(-1,1) for y,a in((.2,.12),(h-.12,.03))],colour)
@prop(1.6,1.0,1.0)
def ball_cart(s,w,h,d):
    cart(s,w,h,d,None)
    for x in np.linspace(-w/2+.12,w/2-.12,6)[1:-1]:
        for z in(-1,1): s.box(x,.12,z*(d/2-.025),.025,h-.15,.025,'steel_light',0)
    for j in range(3):
        for i in range(5):
            for k in range(3): s.blob((i-2)*.28,.28+j*.25,(k-1)*.28,.135,.135,.135,('clay','clay','red','paper','blue')[(i*2+j+k)%5],i+j*5+k,30,0)
@prop(1.9,1.2,1.0)
def laundry_cart(s,w,h,d):
    cart(s,w,h,d,'blue')
    for k,(x,z) in enumerate(((-.5,-.1),(.0,.12),(.5,-.05),(-.2,-.2),(.3,.2))): s.blob(x,h-.14,z,.36,.14,.26,('linen','white','sheet')[k%3],k,24,.14)

if __name__=='__main__':
    book=Path(__file__).with_name('sizes.json'); sizes=json.loads(book.read_text())
    for name in sys.argv[1:] or PROPS:
        size,draw=PROPS[name]; s=Solid(COLOURS); draw(s,*size); t=s.soup(); size=np.array(size); lo,hi=t[:,:,:3].min((0,1)),t[:,:,:3].max((0,1))
        over=np.maximum(np.maximum(-lo-size/2*[1,0,1],hi-size*[.5,1,.5]),0).max()
        t[:,:,:3]/=size; n=t[:,:,3:6]*size; t[:,:,3:6]=n/np.linalg.norm(n,axis=2,keepdims=True)
        write_glb(OUT/'props'/(name+'.glb'),{'Body':t},palette(COLOURS),.8); sizes[name]=[round(float(v/size.max()),3) for v in size]; print(f'{name:16} {len(t):5} triangles'+(f'  STICKS OUT {over*100:.1f} cm' if over>.012 else ''),'' if np.all(hi-lo>size*.85) else f'  small: {(hi-lo).round(2)} of {size}')
    book.write_text(json.dumps(dict(sorted(sizes.items())),indent=1)+'\n')
