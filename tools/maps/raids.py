"""Assemble the fixed raid scenes and the MOUT test house using the shared mission shell."""
from pathlib import Path
from math import pi

base = Path(__file__).resolve().parents[2]
template = (base/'scenes/mission/mission.tscn').read_text()
assets = {path.stem: path.relative_to(base) for path in (base/'scenes/props').rglob('*.tscn')}


def begin():
    global resources, nodes
    resources = {}
    nodes = ['''[node name="Ground" type="CSGBox3D" parent="Level"]
size = Vector3(78,0.4,54)
position = Vector3(6,-0.2,0)
use_collision = true
material = SubResource("StandardMaterial3D_floor")''']


def ref(name,path,kind='Script'):
    resources[name] = f'[ext_resource type="{kind}" path="res://{path}" id="kit_{name}"]'
    return f'ExtResource("kit_{name}")'


def add(name,x,z,turn=0):
    if name=='car':
        fields = 'script = '+ref(name,'scripts/level/car.gd')
        node_type = 'type="Node3D"'
    elif name in assets:
        fields = ''
        node_type = 'instance='+ref(name,assets[name],'PackedScene')
    else:
        fields = 'script = '+ref('build','scripts/level/building_builder.gd')
        fields += '\nplan = '+ref(name,f'resources/buildings/{name}.tres','Resource')
        node_type = 'type="Node3D"'
    nodes.append(f'''[node name="{name}{len(nodes)}" parent="Level" {node_type}]
position = Vector3({x},0,{z})
rotation = Vector3(0,{turn*pi/2:.6f},0)
{fields}''')


def finish(name,x,z,guards,route,hostiles,settings=''):
    settings = ('hostile_type = '+ref('hostiles',f'resources/hostiles/{hostiles}.tres','Resource')+'\n'+settings).strip()
    def markers(group,points):
        nodes.append(f'[node name="{group}" type="Node3D" parent="."]')
        for i,(px,pz,*options) in enumerate(points):
            yaw = options[0] if options else 0
            hide = '\nmetadata/hide = true' if len(options)>1 else ''
            nodes.append(f'''[node name="Point{i}" type="Marker3D" parent="{group}"]
position = Vector3({px},0,{pz})
rotation = Vector3(0,{yaw*pi/2:.6f},0){hide}''')
    markers('OperatorSpawns',[(x+dx,z+dz) for dz in (0,1.3) for dx in (-.65,.65)])
    markers('HostileSpawns',guards)
    markers('Route',route)
    head = template[:template.index('[node name="Floor"')]
    head = head.replace('navigation_settings =',settings+'\nnavigation_settings =',1)
    head = head.replace('[gd_scene load_steps=10 format=3]','[gd_scene format=3]')
    head = head.replace('[ext_resource','\n'.join(resources.values())+'\n[ext_resource',1)
    tail = template[template.index('[node name="Units"'):]
    (base/f'scenes/mission/maps/{name}.tscn').write_text(head+'\n\n'.join(nodes)+'\n\n'+tail)


begin()
add('l_house',0,0)
add('shed',20,-4)
for x in range(-12,26,3):
    if x not in (-6,-3,12):
        add('wood_panel',x,12)
    add('wood_panel',x,-14)
for z in range(-12,12,3):
    add('wood_panel',-13.5,z,1)
add('sofa',-7,4)
add('bookcase',-1.4,2.6,1)
add('rug',-4,4.5)
add('papers',-6,6)
add('grow_table',5.5,4.9,1)
add('stacked_boxes',1.4,6.65)
add('cook_table',1.6,2)
add('dresser',-7.7,-5)
add('double_bed',-8.4,-8.45)
add('wardrobe',-3.5,-7,1)
add('bathtub',-1,-9)
add('stacked_boxes',6,-6)
add('safe',2,-6.5)
add('crate',17.5,-1.1)
add('parts_shelf',22,-5,1)
add('tool_chest',18,-7)
add('dumpster',11,6)
add('dead_tree',-11,-7)
finish('drug_house',-4,15,[(-7,2.7,2,1),(-2,6,1),(6.95,4.5,1,1),(3,-6,2),
    (-7.7,-6.25,2,1),(-7,-.5,-1),(17,-3,2),(22.9,-6.8,2),(5,2.2,1)],
    [(-4,5),(3,4),(4.5,2.4),(6.8,2.4),(3,2.4),(3,-.5),(3,-5),(3,-.5),(-1,-.5),(-1,-6),(-1,-.5),(-5,-.5),
     (-5,-7),(-5,-.5),(11,-.5),(20,2),(20,-3),(20,-6)],'dealers')

begin()
add('farmhouse',-4,0)
add('barn',20,-1)
add('porch',-7,8.2)
add('sofa',-10,3)
add('bookcase',-4,1.5,1)
add('island',1.8,4,1)
add('fridge',-1.9,1)
add('wardrobe',-10,-8)
add('single_bed',2.6,-7)
add('dresser',-1.9,-5.6,1)
add('vanity',-4,-8)
add('pickup_truck',8,8,1)
add('stacked_hay',0,10,1)
add('stacked_hay',0,12.8,1)
add('stacked_hay',17,-3)
add('crate',23,2)
add('stacked_hay',24,-5)
add('hay_bale',16,3)
add('tree',-16,3)
for x in range(-12,28,3):
    add('farm_rail_panel',x,-13)
finish('farmhouse',-7,13,[(-10,1.8,2,1),(2.95,4,1,1),(-10,-6,2),(1,-6,2),
      (17,-4.6,2,1),(24,-2,1),(16,1,1),(23,.7,2),(20,-6,2)],
      [(-7,4),(-7,-1.5),(0,-1.5),(0,4.5),(2.9,5.95),(0,4),(0,-1.5),(-8,-1.5),(-8,-6),(-8,-1.5),(-4,-6),(-4,-1.5),
       (0,-6),(0,-1.5),(8,-1.5),(16,0),(20,-5),(22,-2),(20,3)],'farmhands')

begin()
add('bar',0,0)
add('bar_counter',0,3)
add('bar_counter',3,3)
add('bar_stool',1,4.3)
add('jukebox',2,6.6)
add('bookcase',-3.2,3.5,1)
add('booth',-6,8.6)
add('stacked_boxes',8.7,1.3)
add('pool_table',-6,6)
add('booth',-9,3,1)
add('booth',9,6,-1)
add('jukebox',-3.3,6.4)
add('stacked_boxes',5.4,7)
add('desk',-9,-6)
add('filing_cabinet',-6,-9)
add('toilet',-3,-9)
add('parts_shelf',2.95,-7,1)
add('counter',9,-7,1)
add('fridge',5,-8)
add('van',-14,4)
finish('gang_bar',0,15,[(-9,6,-1),(0,1.6,2,1),(-3,-8,2),(-8,-8,2),(1,-7,2),
    (9.9,-7,1,1),(5.3,5.4,1,1),(-9.9,-5,-1),(7,-8,2)],
    [(0,6),(-1.8,4.8),(-7,3),(-7,-1.5),(-7,-7),(-7,-1.5),(-3,-7),(-3,-1.5),(1,-7),
     (1,-1.5),(7,-1.5),(7,-7),(7,3),(7,7)],'bikers')

begin()
add('garage',0,0)
add('shed',25,-5)
add('tool_chest',23,-3)
add('stacked_boxes',27,-7)
for x in (-8,8):
    add('car',x,4,1)
    add('parts_shelf',x*.45,3,1)
    add('tool_chest',x*.65,-1)
add('car_on_lift',0,5.5)
add('tyre_stack',10,1)
add('stacked_boxes',-2.4,-1.9)
add('tyre_stack',2,-1)
add('workbench',-10,-1)
add('desk',-10,-7)
add('filing_cabinet',-6,-8)
add('oil_drum',-3,-7)
add('parts_shelf',-1.9,-5.8,1)
add('stacked_boxes',3.5,-4.4)
add('parts_shelf',3.6,6.4,1)
add('stacked_boxes',-9.8,1.3)
add('stacked_boxes',3.6,-8.7)
add('parts_shelf',-4,6.6,1)
add('tool_chest',-8,7.8)
add('tool_chest',2,-6)
add('parts_shelf',10,-8)
add('van',-5,13,1)
add('van',5,13,1)
add('stacked_boxes',0,12)
add('chain_link_panel',-14,6,1)
add('dumpster',14,3)
finish('chop_shop',-17,-6,[(-5.6,2,2),(-3.6,-8.5,2),(8,-7,2),(-9,-8.3,2,1),
     (9.3,-9.1,2,1),(25,-8,2),(23,-4.2,2,1),(27,-3,1),(11,-5,1)],
     [(-8,-6),(-8,0),(-6,5.5),(-6,0),(0,0),(0,-7),(0,0),(8,0),(8,-6),(14,-6),(18,-4),(25,-4),(25,-7)],'chop_crew')

# MOUT test house: more posts than hostiles, so each run differs.
begin()
add('mout_house',0,0)
add('crate',-5.35,.2)
add('tyre_stack',-3.62,-3.2)
add('stacked_boxes',-5.32,-5.7,1)
add('sofa',1.1,2.2,1)
add('coffee_table',3.1,2.3,1)
add('bookcase',-1.6,5.66)
add('knocked_over_chair',-.7,4.2)
add('dining_table',3.5,5.2)
add('dining_chair',3.1,4.2,2)
add('tv_stand',-1.4,-.6,2)
add('filing_cabinet',4.45,-.5,2)
add('barricade',1.6,-4.3,2)
add('stacked_boxes',-1.95,-2.6)
add('single_bed',-2.3,-6.75,2)
add('wardrobe',.5,-7.5,2)
add('desk',4.4,-5.2,1)
add('office_chair',3.2,-6.9)
add('oil_drum',4.5,-1.6)
add('concrete_barrier',0,9.6)
add('sandbag_wall',-9.5,9,1)
add('pallet_stack',2.6,7.4)
add('dumpster',7,2,1)
finish('mout_house',-4.5,10.5,[(-5.2,-7.2,2,1),(2.5,2.2,1,1),(3.6,3.4,1),
    (1.6,-5.6,2,1),(3.4,-5.2,2),(-2.2,-4.2,-1,1),(-.4,-5.6,-1)],
    [(-4.2,4),(-4.2,2),(-4.2,-4.5),(-4.2,2),(-1.6,2),(-.3,3.2),(3,3.4),(3,.6),(3,-2.4),
     (.2,-2.6),(-.6,-5.6),(3.2,-5.8)],
    'role_players','location_name = "MOUT house"\npractice_hostiles = Vector2i(1, 3)')
