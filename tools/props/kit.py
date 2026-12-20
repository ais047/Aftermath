"""Author the fixed Prop scenes and catalog from metre-scale primitive assemblies.

Pieces listed in MODELS show a baked model (tools/models) instead of their
primitives. The primitives still give its size; collision never changes."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
palette = dict(oak="996f50", ash="c5a780", steel="596570", iron="333a40",
               chalk="d8d5c5", cloth="527575", leaf="567348", pine="364f3c",
               rust="995548", sand="c7b58c", tyre="242728", gold="cc9946",
               glass="86afba", brick="955e50", siding="829490", block="898980",
               tile="abc1ba", drywall="c9c1ad", barn="83493d")
for key, color in palette.items():
    rgb = ', '.join(f'{int(color[i:i+2],16)/255:.4f}' for i in (0,2,4))
    alpha = '0.28' if key == 'glass' else '1'
    mode = 'transparency = 1\n' if key == 'glass' else ''
    (ROOT / f'assets/materials/{key}.tres').write_text(
        f'[gd_resource type="StandardMaterial3D" format=3]\n\n[resource]\n{mode}albedo_color = Color({rgb}, {alpha})\nroughness = 0.86\n')

# Piece -> settings: model (if named differently), w h d (visual size where it
# differs, e.g. something stands on top), n (copies side by side), tipped (on its
# back), turn (a quarter turn: it came out lengthwise), keep (materials whose primitives stay).
MODELS = {name: {} for name in """sofa armchair coffee_table tv_stand bookcase counter island fridge stove
    dining_table dining_chair double_bed single_bed nightstand dresser wardrobe toilet vanity
    washer bar_counter booth bar_stool pool_table jukebox desk office_chair filing_cabinet safe workbench
    tool_chest parts_shelf tyre_stack engine_hoist oil_drum grow_table cook_table stacked_boxes dumpster
    wheelie_bin pallet_stack crate stacked_hay propane_tank picnic_table tree dead_tree tall_bush
    small_bush pickup_truck van""".split()}
MODELS['dryer'] = dict(model='washer')
MODELS['knocked_over_chair'] = dict(model='dining_chair', tipped=True)
MODELS['car_on_lift'] = dict(model='sedan', keep=('steel','gold'))
for name, height in dict(vanity=1.1, desk=1.12, workbench=1.75, cook_table=1.35,
                         stove=1.08, van=2.2).items():
    MODELS[name]['h'] = height
for name, copies in dict(bookcase=2, parts_shelf=2, stacked_boxes=2, wardrobe=2).items():
    MODELS[name]['n'] = copies
for name, w, h, d in [('tree',2.7,3.3,2.6), ('dead_tree',2.2,3.4,1.5), ('small_bush',.95,.8,.95), ('tall_bush',1.05,1.35,1)]:
    MODELS[name].update(w=w, h=h, d=d)
for name in ('pool_table', 'bar_counter', 'engine_hoist', 'office_chair'):
    MODELS[name]['turn'] = True
SIZES = json.loads((ROOT / 'tools/models/sizes.json').read_text())

catalog = []
def v(*args):
    return 'Vector3(' + ', '.join(f'{x:g}' for x in args) + ')'


class Piece:
    def __init__(self, name, w, d, h, color='oak', place=2, base=True, hide=None):
        self.name, self.w, self.d, self.h = name, w, d, h
        self.meshes, self.shapes = [], []
        self.place, self.color = place, color
        self.hide = h >= 1.1 if hide is None else hide
        self.cover = 2 if h >= 1.7 else int(h >= 1.1)
        items.append(self)
        if base:
            self.part(w,h,d,0,0,0,color)
            self.shape(w,h,d)

    def part(self,w,h,d,x=0,y=0,z=0,color=None,form='box',angle=0):
        self.meshes.append((w,h,d,x,y,z,color or self.color,form,angle))
        return self

    def shape(self,w,h,d,x=0,y=0,z=0):
        if h >= .4:
            self.shapes.append((w,h,d,x,y,z))
        return self

    def baked(self, model):
        """Scene text placing the baked model over this piece's primitives."""
        low = [1e9]*3
        high = [-1e9]*3
        for w,h,d,x,y,z,mat,form,_ in self.meshes:
            if mat in model.get('keep',''):
                continue
            if form == 'wheel':
                w,h = h,w
            for k,(at,half) in enumerate([(x,w/2),(y+h/2,h/2),(z,d/2)]):
                low[k], high[k] = min(low[k],at-half), max(high[k],at+half)
        w,h,d = (high[k]-low[k] for k in range(3))
        w,h,d = model.get('w',w), model.get('h',h), model.get('d',d)
        n = model.get('n',1)
        name = model.get('model',self.name)
        sx,sy,sz = SIZES[name]
        if model.get('turn'):
            sx,sz = sz,sx
        stretch = [w/sx, d/sy, h/sz] if model.get('tipped') else [w/n/sx, h/sy, d/sz]
        if max(stretch) > 1.6*min(stretch):
            print(f'{self.name}: stretched', *(f'{s/min(stretch):.2f}' for s in stretch))
        nodes = []
        for i in range(n):
            x = (low[0]+high[0])/2 + (i-(n-1)/2)*w/n
            basis = [w/n,0,0, 0,h,0, 0,0,d]
            origin = [x,low[1],(low[2]+high[2])/2]
            if model.get('turn'):
                basis = [0,0,w/n, 0,h,0, -d,0,0]
            if model.get('tipped'):
                # Lying on its back: up turns to +Z, the front faces up.
                basis = [w,0,0, 0,0,-h, 0,d,0]
                origin = [x,h/2,low[2]]
            numbers = ', '.join(f'{q:g}' for q in basis+origin)
            nodes.append(f'[node name="Model{i}" parent="." instance=ExtResource("model")]\ntransform = Transform3D({numbers})')
        folder = 'vehicles' if name in ('sedan','van','pickup_truck') else 'props'
        return f'[ext_resource type="PackedScene" path="res://assets/models/{folder}/{name}.glb" id="model"]', nodes

    def save(self):
        path = f'scenes/props/{category}/{self.name}.tscn'
        catalog.append(path)
        model = MODELS.get(self.name)
        meshes = self.meshes
        ext = ['[gd_scene format=3]', '[ext_resource type="Script" path="res://scripts/level/prop.gd" id="prop"]']
        nodes = []
        if model is not None:
            resource, nodes = self.baked(model)
            ext.append(resource)
            meshes = [m for m in meshes if m[6] in model.get('keep','')]
        for mat in sorted({m[6] for m in meshes}):
            ext.append(f'[ext_resource type="Material" path="res://assets/materials/{mat}.tres" id="{mat}"]')
        kinds = '", "'.join(rooms.split())
        body = [f'''[node name="{self.name}" type="StaticBody3D"]
collision_layer = 1
collision_mask = 0
script = ExtResource("prop")
footprint = Vector2({self.w:g}, {self.d:g})
placement = {self.place}
clearance = {0 if self.h < .4 else 1.2 if self.place < 2 else .8}
cover = {self.cover}
room_kinds = PackedStringArray("{kinds}")''', *nodes]
        for i,(w,h,d,x,y,z,mat,form,angle) in enumerate(meshes):
            if form == 'box':
                kind, size = 'BoxMesh', 'size = ' + v(w,h,d)
            else:
                kind = 'CylinderMesh'
                top = w/8 if form == 'cone' else w/2
                size = f'top_radius = {top:g}\nbottom_radius = {w/2:g}\nheight = {h:g}\nradial_segments = 10'
            ext.append(f'[sub_resource type="{kind}" id="m{i}"]\nmaterial = ExtResource("{mat}")\n{size}')
            rotation = v(0,angle,0)
            if form == 'wheel':
                rotation = v(0,0,1.570796)
                y += (w-h)/2
            paint = '\nmetadata/paint = true' if mat == self.color else ''
            body.append(f'[node name="Part{i}" type="MeshInstance3D" parent="."]\nposition = {v(x,y+h/2,z)}\nrotation = {rotation}\nmesh = SubResource("m{i}"){paint}')
        for i,(w,h,d,x,y,z) in enumerate(self.shapes):
            ext.append(f'[sub_resource type="BoxShape3D" id="c{i}"]\nsize = {v(w,h,d)}')
            body.append(f'[node name="Body{i}" type="CollisionShape3D" parent="."]\nposition = {v(x,y+h/2,z)}\nshape = SubResource("c{i}")')
        if self.hide:
            side = self.place in (0,1)
            pos = v(self.w/2+.76,0,0) if side else v(0,0,self.d/2+.76)
            body.append(f'[node name="HideSpot" type="Marker3D" parent="."]\nposition = {pos}')
        out = ROOT / path
        out.parent.mkdir(exist_ok=True,parents=True)
        out.write_text('\n\n'.join(ext+body)+'\n')


items = []
def group(name, kinds):
    global category, rooms
    for item in items:
        item.save()
    items.clear()
    category, rooms = name, kinds


def table(name,w,d,h,mat='oak',place=2):
    p = Piece(name,w,d,h,mat,place,False).shape(w,h,d)
    p.part(w,.1,d,0,h-.1)
    for side in (-1,1):
        p.part(.11,h-.1,d*.85,side*(w/2-.12),color='iron')
    return p


def cabinet(name,w,d,h,mat='oak',count=3,place=0):
    p = Piece(name,w,d,h,mat,place)
    for i in range(count):
        p.part(w*.94,h/count-.035,.025,0,h*i/count+.02,-d/2,'ash' if mat=='oak' else 'steel')
        p.part(w*.35,.036,.04,0,h*(i+.66)/count,-d/2-.015,'iron')
    return p


def shelf(name,w,d,h,mat='oak'):
    p = Piece(name,w,d,h,mat,0)
    for i in range(3):
        p.part(w-.12,h*.26,.03,0,h*(i+.1)/3,-d/2,'iron')
        p.part(w*.42,h*.21,.04,-w*.18,h*(i+.1)/3,-d/2-.012,['ash','rust','steel'][i])
    return p


def seat(name,w,mat='cloth'):
    p = Piece(name,w,1,1.2,mat,base=False)
    p.part(w,.53,1).shape(w,.53,1)
    p.part(w,1.2,.26,0,0,.37).shape(w,1.2,.26,0,0,.37)
    for s in (-1,1):
        p.part(.15,.25,.74,s*(w/2-.075),.53,-.13)
    for i in range(round(w)):
        a = (w-.32)/round(w)
        p.part(a-.02,.08,.72,a*(i+.5-round(w)/2),.53,-.13,'siding')


def drum(name,w,h,color,place=2):
    p = Piece(name,w,w,h,color,place,False)
    p.part(w,h,w,form='round').shape(w,h,w)
    for y in (.15,.82):
        p.part(w+.02,.045,w,0,h*y,0,'iron','round')
    return p


group('living','living lounge')
seat('sofa',2.6)
seat('armchair',1.1)
table('coffee_table',1.3,.68,.46)
cabinet('tv_stand',1.7,.5,.55,count=1).part(1.36,.68,.1,0,.55,0,'tyre').shape(1.36,1.23,.1)
items[-1].cover, items[-1].hide = 1, True
shelf('bookcase',1.5,.4,2)
p = Piece('floor_lamp',.45,.45,.5,'gold',base=False)
p.part(.4,.06,.4,form='round').part(.06,1.3,.06,form='round').part(.45,.35,.45,0,1.3,0,'sand','cone').shape(.08,.5,.08)
Piece('rug',2.4,1.6,.018,'rust').part(2.24,.005,1.44,0,.018,0,'sand').part(2.12,.005,1.32,0,.023,0,'rust')

group('kitchen','kitchen dining')
for name,w,d,place in [('counter',2,.75,0),('island',2.4,1.1,2)]:
    cabinet(name,w,d,1.16,count=2,place=place).part(w,.04,d,0,1.16,0,'chalk')
p = Piece('corner_counter',1.6,1.6,1.2,place=1,base=False)
for w,d,x,z in [(1.6,.7,0,.45),(.7,.9,.45,-.35)]:
    p.part(w,1.16,d,x,0,z).part(w,.04,d,x,1.16,z,'chalk').shape(w,1.2,d,x,0,z)
cabinet('fridge',.9,.86,1.95,'chalk',2)
p = Piece('stove',.85,.72,.9,'chalk',0).part(.66,.46,.03,0,.22,-.36,'iron')
for x in (-.2,.2):
    for z in (-.16,.16):
        p.part(.25,.02,.25,x,.9,z,'tyre','round')
table('dining_table',1.9,.96,.82)
table('dining_chair',.54,.56,.47).part(.54,.43,.08,0,.47,.24).shape(.54,.9,.08,0,0,.24)
p = Piece('knocked_over_chair',.58,.9,.54,base=False).shape(.58,.54,.9)
p.part(.58,.06,.9).part(.58,.52,.08,0,0,.02)
for x in (-.23,.23):
    p.part(.08,.08,.46,x,.45,-.22)

group('bedroom','bedroom motel')
for name,w in [('double_bed',1.9),('single_bed',1)]:
    p = Piece(name,w,2.2,.6,'cloth',0).part(w,.18,2.2,0,.42,0,'chalk')
    p.part(w,.04,1.24,0,.6,-.46).part(w*.8,.14,.42,0,.6,.76,'sand')
    p.part(w,.9,.1,0,0,1.05,'oak').shape(w,.9,.1,0,0,1.05)
Piece('mattress',1.4,2,.23,'sand').part(1.36,.02,1.96,0,.23,0,'chalk')
cabinet('nightstand',.6,.52,.64,count=2)
cabinet('dresser',1.55,.6,1.2)
cabinet('wardrobe',1.7,.7,2.15,count=1)

group('bathroom','bathroom laundry')
Piece('toilet',.56,.82,.44,'chalk',0).part(.56,.86,.25,0,0,.285).part(.38,.02,.38,0,.44,-.09,'steel','round').shape(.56,.86,.25,0,0,.285)
Piece('bathtub',1.9,.9,.62,'chalk',0).part(1.68,.02,.69,0,.62,0,'siding')
Piece('shower_stall',1.1,1.1,2.1,'tile',1).part(1,.02,.96,0,2.1,0,'steel').part(.96,1.94,.03,0,.08,-.55,'cloth')
cabinet('vanity',1.3,.62,.89,count=2).part(.7,.03,.46,0,.89,0,'chalk')
for name,mat in [('washer','iron'),('dryer','steel')]:
    Piece(name,.8,.8,.89,'chalk',0).part(.56,.52,.04,0,.12,-.4,mat).part(.22,.09,.03,.2,.74,-.4,'tyre')

group('business','bar office')
cabinet('bar_counter',3,.85,1.2,'oak',2,2).part(3,.05,.85,0,1.2,0,'iron')
seat('booth',2.1,'rust')
drum('bar_stool',.44,.8,'rust')
p = table('pool_table',2.6,1.45,.88)
p.part(2.43,.02,1.28,0,.88,0,'pine')
for x in (-1.15,0,1.15):
    for z in (-.6,.6):
        p.part(.14,.025,.14,x,.88,z,'tyre','round')
Piece('jukebox',.86,.66,1.72,'rust',0).part(.71,1.4,.04,0,.2,-.33,'gold').part(.59,.63,.04,0,.26,-.35,'iron')
table('desk',1.8,.85,.8).part(.55,.7,.75,.55,0,0,'steel')
seat('office_chair',.76,'steel')
cabinet('filing_cabinet',.74,.68,1.2,'steel')
cabinet('safe',.85,.8,1.16,'iron',1)

group('workshop','garage workshop')
table('workbench',2.4,.84,1.2,'ash',0).part(2.3,1.1,.7,0,0,.05,'steel')
cabinet('tool_chest',1.28,.7,1.16,'rust',5,2)
shelf('parts_shelf',2.6,.85,2.16,'steel').place = 2
p = drum('tyre_stack',.92,1.2,'tyre')
p.part(.5,.01,.5,0,1.2,0,'steel','round')
p = Piece('engine_hoist',1.2,1.8,.5,'gold',base=False)
for x in (-.5,.5):
    p.part(.2,.14,1.8,x)
p.part(.18,2.1,.2,0,0,.75).part(.18,.18,1.62,0,1.96,0).part(.06,.5,.06,0,1.5,-.72,'iron').shape(1.2,.5,1.8)
drum('oil_drum',.66,.89,'rust')


def vehicle(name,mat,lift=False):
    p = Piece(name,2.2,4.8,1.8,mat,3 if not lift else 2,False)
    y = .42 if lift else 0
    p.part(2,.88,4.8,0,.27+y).shape(2,1.15+y,4.8)
    length = 4 if name=='van' else 2
    p.part(1.9,.56,length,0,1.15+y,0,'iron').part(1.94,.09,length,0,1.71+y)
    p.shape(1.94,1.8+y,length)
    for side in (-1,1):
        for z in (-1.5,1.5):
            p.part(.74,.25,.74,side*.97,y,z,'tyre','wheel')
        p.part(.44,.18,.04,side*.66,.73+y,-2.4,'sand')
    if lift:
        p.part(2.2,.69,3,0,0,0,'steel').part(2.2,.12,3,0,.55,0,'gold')
    if name=='pickup_truck':
        p.part(1.72,.02,1.23,0,1.15,1.65,'iron')


vehicle('car_on_lift','rust',True)
group('stash','grow cook stash')
p = table('grow_table',2.2,1.1,1.2,'pine')
p.part(2.2,.56,1.1,0,.64,0,'leaf')
for x in (-.8,-.27,.27,.8):
    p.part(.44,.22,.44,x,1.01,0,'pine','cone')
table('cook_table',1.9,.9,.89,'steel').part(.84,.35,.64,0,.89,0,'iron').shape(.84,1.24,.64)
items[-1].cover, items[-1].hide = 1, True
p = Piece('stacked_boxes',1.8,1.1,1.8,'ash')
for x in (-.45,.45):
    p.part(.1,1.82,1.11,x,0,0,'sand')
p.part(1.81,.03,1.11,0,.9,0,'oak')
Piece('barricade',2.5,.9,1.2,'oak').part(1.3,.52,.91,-.55,.5,0,'cloth',angle=.04).part(.72,.81,.92,.74,.35,0,'ash')

group('clutter','living bedroom office')
for name,mat,h,shape in [('papers','chalk',.01,'box'),('bottles','pine',.28,'round'),('rubbish_bags','tyre',.36,'cone'),('clothes_pile','cloth',.09,'box')]:
    p = Piece(name,1.2,.84,h,mat,base=False)
    for i in range(4):
        w = .11 if name=='bottles' else .39
        x,z = (i%2-.5)*.49,(i//2-.5)*.32
        p.part(w,h,w*.7,x,i*.004,z,mat,shape,i*.43)
        if name=='bottles':
            p.part(.055,.09,.055,x,h,z,mat,'round')

group('yard','yard street')
for name,w,d,h in [('dumpster',2.2,1.3,1.2),('wheelie_bin',.62,.72,1.12)]:
    Piece(name,w,d,h,'pine',3).part(w,.07,d,0,h-.04,0,'iron')
p = Piece('pallet_stack',1.3,1,.8,'ash',3)
for i in range(4):
    p.part(1.32,.05,1.02,0,i*.2+.06,0,'oak')
for name,w,d,h,mat in [('crate',1,1,1.2,'oak'),('hay_bale',1.6,1,.85,'sand'),('stacked_hay',2.8,1.5,1.82,'sand')]:
    p = Piece(name,w,d,h,mat,3)
    for x in (-w*.3,w*.3):
        p.part(.07,h+.01,d+.02,x,0,0,'ash')
    if h>1.7:
        p.part(w+.02,.04,d+.02,0,.9,0,'oak')
drum('propane_tank',1.18,1.73,'chalk',3).part(.28,.1,.28,0,1.73,0,'iron','round')
p = table('picnic_table',2,1.7,.84,place=3)
for z in (-.72,.72):
    p.part(2,.46,.24,0,0,z,'ash')
vehicle('pickup_truck','steel')
vehicle('van','chalk')

group('plants','yard garden')
Piece('hedge',3,.9,1.8,'pine',3).part(2.96,.07,.86,0,1.75,0,'leaf')
p = Piece('corner_hedge',2,2,1.8,'pine',3,False)
for w,d,x,z in [(2,.9,0,.55),(.9,1.1,.55,-.45)]:
    p.part(w,1.8,d,x,0,z).shape(w,1.8,d,x,0,z)
for name,h in [('small_bush',.65),('tall_bush',1.2),('grass_clump',.29)]:
    p = Piece(name,1,1,h,'leaf',3,False)
    for x in (-.23,0,.23):
        p.part(.54,h,.54,x,0,0,'leaf' if x else 'pine','cone')
    if name=='tall_bush':
        p.shape(.89,h,.48)
for name in ['tree','dead_tree']:
    p = Piece(name,2,2,2.7,'oak',3,False)
    p.part(.54,2.7,.54,form='round').shape(.5,2.7,.5)
    for x in (-.4,.4):
        p.part(.88,.15,.2,x,2+x,0)
        if name=='tree':
            p.part(1.2,1.4,1.2,x,2.18+x/2,0,'leaf' if x>0 else 'pine','cone')
Piece('planter',1.8,.68,.72,'block',3).part(1.7,.16,.58,0,.72,0,'leaf')

group('fences','yard street')
for style,mat,height in [('wood','oak',1.9),('chain_link','steel',2),('picket','chalk',.88),('farm_rail','ash',1.2)]:
    solid = style=='wood'
    p = Piece(style+'_panel',3,.14,height if solid else .5,mat,3,solid)
    if not solid:
        p.shape(3,.5,.12)
    for y in (.2,height-.14):
        p.part(3,.09,.14,0,y,0,'iron' if style=='chain_link' else mat)
    for i in range(8 if style!='farm_rail' else 2):
        x = (i-3.5)*.399 if style!='farm_rail' else i*2.84-1.42
        p.part(.04 if style=='chain_link' else .12,height,.12,x,0,0,mat)
    for kind,width in [('post',.2),('gate_gap',2.4)]:
        p = Piece(style+'_'+kind,width,.2,height if solid and width<1 else .5,mat,3,False)
        for x in ([0] if width<1 else [-1.1,1.1]):
            p.part(.2,height,.2,x).shape(.2,p.h,.2,x)

group('walls','building')
for style in ['siding','brick','block','steel','barn','drywall','tile','studs']:
    p = Piece(style,3,.24,.5 if style=='studs' else 3,'oak' if style=='studs' else style,0,style!='studs',False)
    if style=='studs':
        p.shape(3,.5,.24)
        for x in (-1.42,-.9,.9,1.42):
            p.part(.13,3,.24,x)
        p.part(3,.12,.24,0,2.88).part(3,.14,.24)
    elif style!='drywall':
        horizontal = style in ('siding','brick','block','tile')
        if style in ('brick','block','tile'):
            for i in range(3):
                p.part(.024,3,.25,i-.98,0,0,'ash' if style=='brick' else 'steel')
        for i in range(1,9):
            if horizontal:
                p.part(3,.025,.248,0,i/3,0,'ash' if style=='brick' else 'steel')
            else:
                p.part(.038,3,.25,i/3-1.5,0,0,'iron')
p = Piece('window',2,.24,1,'drywall',0,False,False)
for y,h in [(0,1),(2.2,.8)]:
    p.part(2,h,.24,0,y).shape(2,h,.24,0,y)
p.part(2,1.2,.032,0,1,0,'glass')
p = Piece('boarded_window',2,.24,3,'iron',0,True,False)
for i in range(6):
    p.part(2,.46,.26,0,i*.5,0,'oak' if i%2 else 'ash')
Piece('half_wall',3,.24,1.1,'block',0)
Piece('column',.45,.45,3,'block',2)
p = Piece('garage_opening',4.8,.24,.5,'steel',0,False)
for x in (-2.3,2.3):
    p.part(.2,3,.24,x).shape(.2,.5,.24,x)
p.part(4.4,.36,.24,0,2.64)
p = Piece('porch',4.8,2.4,.5,'ash',3,False)
p.part(4.8,.035,2.4)
for x in (-2.25,2.25):
    p.part(.18,2.5,.18,x,0,-1).shape(.18,.5,.18,x,0,-1)
group('docks','warehouse docks')
p = shelf('pallet_rack',3.6,1.3,2.32,'gold')
p.place = 2
for x in (-1.7,1.7):
    p.part(.12,2.34,1.34,x,0,0,'steel')
p = Piece('shipping_container',2.44,6.1,2.6,'rust',3)
for i in range(7):
    p.part(2.38,.045,.1,0,2.6,i*.86-2.58,'barn')
for x in (-.57,.57):
    p.part(1.08,2.34,.04,x,.1,-3.05,'iron').part(.06,2.18,.045,x,.18,-3.07,'steel')
p = Piece('forklift',1.64,3.3,1.2,'gold',base=False)
p.part(1.55,1.2,1.9,0,0,.65).shape(1.55,1.2,1.9,0,0,.65)
p.part(1.4,.82,1.24,0,1.2,.54,'iron').part(1.48,.11,1.35,0,2.02,.54)
p.shape(1.4,2.13,1.24,0,0,.54)
p.cover = 2
for x in (-.53,.53):
    p.part(.14,2.25,.18,x,0,-.27,'iron').part(.18,.12,1.4,x,0,-.95,'steel')
    for z in (0,1.18):
        p.part(.6,.24,.6,x*1.31,0,z,'tyre','wheel')
p = Piece('cable_roll',1.3,1.3,1.1,'ash',base=False)
p.part(1.16,1.1,1.16,color='tyre',form='round').shape(1.16,1.1,1.16)
for y in (0,1.06):
    p.part(1.3,.06,1.3,0,y,0,'ash','round')
p.part(.34,.03,.34,0,1.12,0,'iron','round')
p = table('conveyor',4,1.2,.87,'iron')
for i in range(8):
    p.part(.3,.03,1.1,i*.48-1.68,.87,0,'steel')
p = Piece('loading_dock_edge',4,.65,.78,'block',3)
for x in range(-3,4):
    p.part(.24,.025,.62,x*.53,.78,0,'gold',angle=.3)

group('corporate','office reception government')
p = Piece('cubicle_wall',2.2,.13,1.23,'cloth')
for x in (-1.05,1.05):
    p.part(.08,1.24,.15,x,0,0,'steel')
p = cabinet('reception_desk',3.6,1,1.18,'oak',2,2)
p.part(3.6,.07,1,0,1.18,0,'chalk').part(1.9,.5,.04,0,.38,-.52,'cloth')
p = table('conference_table',4,1.55,.79)
for x in (-1.4,0,1.4):
    p.part(.45,.02,.24,x,.79,0,'iron')
p = Piece('server_rack',.86,1.1,2.2,'tyre')
for i in range(5):
    p.part(.74,.3,.04,0,.12+i*.4,-.55,'iron').part(.1,.06,.02,.23,.21+i*.4,-.585,'leaf')
p = Piece('glass_partition',2.4,.12,.5,'steel',base=False)
p.shape(2.4,.5,.1).part(2.4,2.2,.045,color='glass')
for x in (-1.16,1.16):
    p.part(.08,2.2,.12,x)
for y in (.04,1,2.14):
    p.part(2.4,.06,.1,0,y)
p = Piece('metal_detector',1.94,.54,.5,'steel',base=False)
for x in (-.88,.88):
    p.part(.18,2.25,.54,x).shape(.18,.5,.54,x)
p.part(1.94,.11,.54,0,2.25).part(.44,.06,.04,0,2.27,-.27,'leaf')
p = Piece('vending_machine',1.24,.92,1.94,'rust',0)
p.part(.81,1.4,.04,-.13,.39,-.46,'iron').part(.2,.39,.04,.43,.9,-.46,'tyre')
for i in range(4):
    p.part(.7,.16,.025,-.13,.55+i*.31,-.49,['leaf','rust','tile','gold'][i])

group('compound','compound yard')
p = Piece('sandbag_wall',2.8,.72,1.2,'sand',3,False).shape(2.8,1.2,.72)
for i in range(4):
    for j in range(3):
        p.part(.91,.296,.7,(j-1)*.92,i*.3,.017*(i%2),'sand' if (i+j)%2 else 'ash')
p = Piece('concrete_barrier',3,.8,1.16,'block',3,False)
p.part(3,.46,.8).part(3,.7,.38,0,.46).shape(3,.46,.8).shape(3,1.16,.38)
for x in (-1,0,1):
    p.part(.2,.03,.38,x,1.16,0,'gold')
p = Piece('guard_booth',2.2,2.1,1.2,'pine',3,False)
p.part(2.2,1.2,.16,0,0,-.97).shape(2.2,1.2,.16,0,0,-.97)
for x in (-1,1):
    p.part(.2,1.2,2.1,x).shape(.2,1.2,2.1,x)
    p.part(.2,1,2.1,x,1.2,0,'glass')
p.part(1.8,.86,.05,0,1.2,-.97,'glass').part(1.8,.14,.16,0,2.06,-.97)
p = Piece('generator',2.2,1.16,1.2,'pine',3)
p.part(1.14,.8,.045,-.36,.22,-.58,'iron')
for i in range(5):
    p.part(.94,.055,.04,-.36,.29+i*.15,-.6,'steel')
p.part(.49,.4,.05,.69,.6,-.58,'tyre')
drum('water_tank',2.25,2.74,'siding',3).part(.62,.06,.62,0,2.74,0,'steel','round')
p = Piece('razor_wire_fence',3,.35,.5,'iron',3,False).shape(3,.5,.1)
for x in (-1.44,1.44):
    p.part(.1,2.15,.1,x)
for i in range(7):
    p.part(3,.038,.04,0,.22+i*.29,0)
for z in (-.15,.15):
    p.part(3,.035,.035,0,2.13,z,'steel')
p = Piece('camouflage_net',3,.26,.5,'pine',3,False).shape(3,.5,.14)
for x in (-1.43,1.43):
    p.part(.14,2.2,.14,x,0,0,'oak')
for i in range(8):
    p.part(.38,1.3,.09,i*.37-1.29,.72+abs(i-3.5)*.05,0,['pine','leaf','ash'][i%3])

group('public','shop lobby restaurant hospital theatre')
shelf('shop_shelf',2.6,.8,1.94,'siding').place = 2
p = Piece('checkout_counter',2.45,.9,1.12,'cloth')
p.part(1.58,.04,.81,-.34,1.12,0,'iron').part(.51,.12,.56,.86,1.12,0,'steel')
table('restaurant_table',1.28,1.28,.8,'ash').part(.36,.025,.36,0,.8,0,'chalk','round')
for name,w,mat in [('waiting_room_seats',2.4,'cloth'),('theatre_seat_row',3.6,'rust')]:
    p = Piece(name,w,.83,1.12,mat,base=False)
    p.shape(w,.49,.83).shape(w,1.12,.17,0,0,.33)
    count = round(w/.6)
    for i in range(count):
        x = (i+.5)*w/count-w/2
        p.part(w/count-.035,.49,.83,x).part(w/count-.035,1.12,.17,x,0,.33)
p = Piece('hospital_bed',1.13,2.24,.82,'tile')
p.part(1.08,.09,2.2,0,.73,0,'chalk').part(.84,.08,.47,0,.82,.78,'sand')
for x in (-.53,.53):
    p.part(.07,.23,1.5,x,.65,0,'steel')

group('end','')
paths = ''.join(f'\tpreload("res://{path}"),\n' for path in catalog)
(ROOT/'scripts/level/prop_catalog.gd').write_text(
    'class_name PropCatalog\n## All placeable pieces, grouped by scene folder.\nconst ITEMS := [\n'+paths+']\n')
print(len(catalog),'props')
