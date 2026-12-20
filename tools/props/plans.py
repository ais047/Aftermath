"""Fixed floor plans. Openings use DoorKind integers or wall insert names."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / 'resources/buildings'


def plan(name, style, rooms, doors, inside='drywall'):
    rows = []
    gaps = []
    for label,x,z,w,d in rooms:
        kind = label.split()[0].lower()
        rows.append(f'{{"name":"{label}", "kind":"{kind}", "rect":Rect2({x},{z},{w},{d}), "hallway":{str(kind=="hall").lower()}}}')
    for x,z,width,kind,*vertical in doors:
        value = f'"{kind}"' if isinstance(kind,str) else kind
        gaps.append(f'{{"position":Vector2({x},{z}), "width":{width}, "kind":{value}, "vertical":{str(bool(vertical)).lower()}}}')
    (OUT / (name+'.tres')).write_text(f'''[gd_resource type="Resource" script_class="BuildingData" format=3]
[ext_resource type="Script" path="res://scripts/level/building_data.gd" id="1"]
[resource]
script = ExtResource("1")
wall_style = "{style}"
inside = "{inside}"
rooms = Array[Dictionary]([{',\n'.join(rows)}])
openings = Array[Dictionary]([{',\n'.join(gaps)}])
''')


plan('small_house','siding',[
    ('Living',-9,1,10,7),('Kitchen',1,1,8,7),('Hall',-9,-2,18,3),
    ('Bedroom',-9,-9,7,7),('Bathroom',-2,-9,4,7),('Bedroom east',2,-9,7,7)],
    [(-3,8,1.8,1),(-3,1,2,0),(4,1,1.8,0),(1,5,2,0,1),(-4,-2,1.6,1),
     (0,-2,1.5,1),(4,-2,1.6,1),(9,4,1.6,1,1),(-7,8,2,'window')])

plan('l_house','brick',[
    ('Living',-10,1,10,7),('Grow room',0,1,8,7),('Hall',-10,-2,18,3),
    ('Bedroom',-10,-10,7,8),('Bathroom',-3,-10,4,8),('Stash',1,-8,7,6)],
    [(-4,8,1.8,1),(-4,1,2.4,0),(3,1,1.8,0),(0,4,3,0,1),
     (-5,-2,1.8,2),(-1,-2,1.6,1),(3,-2,1.8,1),(8,-.5,1.6,1,1),
     (-8,8,2,'boarded_window'),(5,8,2,'boarded_window'),(-10,4,2,'boarded_window',1),
     (-7.8,1,3,'studs')])

plan('farmhouse','siding',[
    ('Living',-8,0,9,7),('Kitchen',1,0,7,7),('Hall',-8,-3,16,3),
    ('Bedroom',-8,-9,6,6),('Bathroom',-2,-9,4,6),('Bedroom east',2,-9,6,6)],
    [(-3,7,1.8,1),(-3,0,2,0),(4,0,2,0),(1,3,2,0,1),(-4,-3,1.7,1),
     (0,-3,1.6,1),(4,-3,1.7,1),(8,-1.5,1.8,2,1),(8,4,2,'boarded_window',1)])
plan('barn','barn',[('Barn',-7,-7,14,14)],[(0,7,4,0),(-7,1,2,1,1),(4,-7,2,1)])
plan('trailer','steel',[('Living',-9,-3,7,6),('Hall',-2,-3,5,6),('Bedroom',3,-3,6,6)],
     [(-5,3,1.6,1),(-2,0,2,0,1),(3,0,1.6,1,1),(6,-3,1.6,1)])
rooms, doors = [], []
for i in range(4):
    x = i*7-14
    rooms.extend([(f'Bedroom {101+i}',x,-1,7,6),(f'Bathroom {101+i}',x,-5,7,4)])
    doors.extend([(x+2,5,1.6,1),(x+2,-1,1.5,1),(x+5,5,2,'window')])
plan('motel','block',rooms,doors,'tile')
plan('bar','brick',[('Bar',-11,0,22,10),('Hall',-11,-3,22,3),
     ('Office',-11,-10,6,7),('Bathroom',-5,-10,4,7),('Store',-1,-10,5,7),('Kitchen',4,-10,7,7)],
     [(0,10,2,1),(-7,0,2,0),(7,0,2,0),(-7,-3,1.7,2),(-3,-3,1.6,1),
      (1,-3,1.6,1),(7,-3,1.8,0),(7,-10,1.8,1),(-11,-1.5,1.8,1,1)])
plan('garage','steel',[('Workshop',-12,-3,24,12),('Office',-12,-10,7,7),
     ('Paint booth',-5,-10,10,7),('Store',5,-10,7,7)],
     [(-6,9,4.6,1),(6,9,4.6,1),(-8,-3,1.8,1),(0,-3,3,1),(-1,-10,1.6,2),
      (8,-3,1.8,2),(12,-6,2,1,1),(-12,1,2,0,1),(-12,-6,1.8,1,1)],'block')
plan('corner_store','block',[('Shop',-8,-2,16,9),('Storage',-8,-8,16,6)],
     [(0,7,2,1),(-5,7,3,'window'),(5,7,3,'window'),(4,-2,2,0),(-4,-8,1.8,1)])
plan('office','brick',[('Reception',-7,0,14,6),('Office',-7,-6,7,6),('Office east',0,-6,7,6)],
     [(0,6,1.8,1),(-3,0,1.6,1),(3,0,1.6,1),(4,-6,1.6,1)])
plan('shed','steel',[('Shed',-4.5,-4.5,9,9)],[(0,4.5,2.4,0),(-4.5,1,2,1,1)])

plan('warehouse','steel',[
    ('Warehouse',-16,-8,32,18),('Loading dock',-16,-14,21,6),('Dispatch',5,-14,11,6)],
    [(-10,10,4.4,1),(9,10,4.4,1),(-10,-8,4,0),(1,-8,3,0),(9,-8,1.8,1),
     (5,-11,1.8,1,1),(10,-14,1.8,1)],'block')
plan('office_floor','block',[
    ('Office west',-15,-10,10,8),('Conference',-5,-10,10,8),('Office east',5,-10,10,8),
    ('Hall',-15,-2,30,4),('Reception',-15,2,18,8),('Office south',3,2,12,8)],
    [(-6,10,2.4,1),(-6,2,3,0),(9,2,2,1),(-9,-2,2,1),(0,-2,2,1),(9,-2,2,1),
     (15,0,2,1,1),(-15,0,2,1,1),(0,-10,3,'window')])
plan('compound','block',[
    ('Compound yard',-17,-8,34,21),('Guard room',-17,-15,9,7),
    ('Storage',-8,-15,16,7),('Office',8,-15,9,7)],
    [(0,13,4,1),(17,4,2,2,1),(-13,-8,2,1),(0,-8,3,1),(13,-8,2,1),
     (-17,-11,1.6,1,1)],'block')
plan('shop','brick',[
    ('Shop',-10,-3,20,12),('Office',-10,-9,7,6),('Stockroom',-3,-9,13,6)],
    [(0,9,2.4,1),(-5,9,5,'window'),(5,9,5,'window'),(-6,-3,1.6,1),
     (4,-3,2,0),(4,-9,2.4,1),(-3,-6,1.6,1,1)])
plan('bank','block',[
    ('Lobby',-12,0,24,10),('Office',-12,-5,7,5),('Teller line',-5,-5,17,5),
    ('Hall',-12,-8,24,3),('Vault',-12,-14,14,6),('Security',2,-14,10,6)],
    [(0,10,2.4,1),(-6,10,4,'window'),(6,10,4,'window'),(-8,0,1.6,1),
     (2,0,5,'window'),(9,0,1.8,2),(-8,-5,1.6,1),(2,-5,1.8,0),(-6,-8,2,2),
     (7,-8,1.6,1),(12,-6.5,1.8,1,1)])

# The MOUT test house: a hallway with a dead end, a room off it, and a second
# room you can only reach through the first.
plan('mout_house','block',[
    ('Hall',-6,-8,3,14),('Room A',-3,-1,8,7),('Room B',-3,-8,8,7)],
    [(-4.5,6,1.8,1),(-3,2,1.6,1,1),(3,-1,1.6,0)],'block')
