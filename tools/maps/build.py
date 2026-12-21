"""Generate Chapter 1 scenes from the shared mission shell. Coordinates are X, Z."""
from pathlib import Path

MISSION = Path(__file__).resolve().parents[2] / "scenes/mission"
TEMPLATE = (MISSION / "mission.tscn").read_text()
START = TEMPLATE[:TEMPLATE.index('[node name="Floor"')]
END = TEMPLATE[TEMPLATE.index('[node name="Units"'):]
COLORS = {
    "wood": "0.49, 0.4, 0.31", "tile": "0.43, 0.51, 0.51",
    "linen": "0.68, 0.66, 0.56", "fabric": "0.21, 0.33, 0.36",
    "paving": "0.42, 0.43, 0.41", "metal": "0.22, 0.25, 0.26",
}


def vector(x, y, z):
    return f"Vector3({x:g}, {y:g}, {z:g})"


def node(group, name, kind, x, y, z, **fields):
    parent = group if group.endswith("Spawns") or group == "Route" else "Level/" + group
    lines = [f'[node name="{name}" type="{kind}" parent="{parent}"]',
             f'position = {vector(x, y, z)}']
    lines.extend(f"{key} = {value}" for key, value in fields.items())
    groups[group].append("\n".join(lines))


def begin():
    global groups
    groups = {key: [] for key in ("Building", "Furniture", "Rooms", "Doorways",
                                  "OperatorSpawns", "HostileSpawns", "Route")}
    box("Ground", 0, 0, 48, 40, .5, "floor", -.5)


def box(name, x, z, width, depth, height, material="furniture", bottom=0):
    group = "Building" if material in ("wall", "floor", "wood", "tile", "paving") else "Furniture"
    node(group, name, "CSGBox3D", x, bottom + height / 2, z, use_collision="true",
         size=vector(width, height, depth), material=f'SubResource("StandardMaterial3D_{material}")')


def furnish(name, model, x, z, width, depth, height, facing=0, copies=1, rise=0, bottom=0):
    """A model in a box collider. Facing 0 is -Z, 90 -X, 180 +Z, 270 +X; `rise` is the
    model's own height if it stands above the collider."""
    node("Furniture", name, "StaticBody3D", x, bottom + height / 2, z,
         script='ExtResource("12_furnishing")', model=f'"{model}"',
         size=vector(width, height, depth), facing=facing, copies=copies, model_height=rise)


def wall(name, fixed, start, end, *doors, vertical=False):
    """Split the wall and place door markers using the same opening dimensions."""
    cursor = start
    for index, opening in enumerate((*doors, None)):
        if opening:
            label, center, kind, width = opening
            x, z = (fixed, center) if vertical else (center, fixed)
            node("Doorways", label, "Node3D", x, 0, z,
                 rotation=vector(0, 1.570796 if vertical else 0, 0),
                 script='ExtResource("10_door")', width=width, door=kind)
            stop = center - width / 2
        else:
            stop = end
        length = stop - cursor
        assert length > 0
        mid = (cursor + stop) / 2
        rect = (fixed, mid, .24, length) if vertical else (mid, fixed, length, .24)
        box(f"{name}{index}", *rect, 3, "wall")
        if opening:
            cursor = center + width / 2


def room(label, left, north, right, south, finish="wood"):
    x, z = (left + right) / 2, (north + south) / 2
    w, d = right - left, south - north
    name = label.replace(" ", "")
    node("Rooms", name, "Node3D", x, 1.5, z, script='ExtResource("9_room")',
         size=vector(w, 3, d), display_name=f'"{label}"',
         hallway="true" if label == "Hall" else "false")
    box(name + "Floor", x, z, w, d, .02, finish)


def bed(name, x, z):
    furnish(name, "double_bed", x, z, 1.8, 2.2, .58, 180, rise=.9)


def spawn(name, x, z, yaw=3.14159, hide=False):
    fields = {"rotation": vector(0, yaw, 0)}
    if hide:
        fields["metadata/hide"] = "true"
    node("HostileSpawns", name, "Marker3D", x, 0, z, **fields)


def save(name, front, south, route):
    for i in range(4):
        node("OperatorSpawns", f"Spawn{i+1}", "Marker3D",
             front + (i % 2 - .5) * 1.2, 0, south + 4 + i // 2 * 1.2)
    for i, (x, z) in enumerate(route, 1):
        node("Route", f"Point{i}", "Marker3D", x, 0, z)
    materials = "".join(f'[sub_resource type="StandardMaterial3D" id="StandardMaterial3D_{key}"]\nalbedo_color = Color({color}, 1)\n\n'
                        for key, color in COLORS.items())
    head = START.replace('[node name="Mission"', materials + '[node name="Mission"')
    head = head.replace("load_steps=10", f"load_steps={17 + len(COLORS)}")
    for group, children in groups.items():
        parent = "." if group.endswith("Spawns") or group == "Route" else "Level"
        head += f'[node name="{group}" type="Node3D" parent="{parent}"]\n\n'
        head += "\n\n".join(children) + "\n\n"
    (MISSION / "maps" / f"{name}.tscn").write_text(head + END)


def house():
    begin()
    room("Living room", -8, 1, 1, 7)
    room("Kitchen", 1, 1, 8, 7, "tile")
    room("Hall", -8, -1.6, 8, 1)
    room("Main bedroom", -8, -7, -2, -1.6)
    room("Bathroom", -2, -7, 2, -1.6, "tile")
    room("Twin bedroom", 2, -7, 8, -1.6)
    wall("West", -8, -7, 7, vertical=True)
    wall("East", 8, -7, 7, vertical=True)
    wall("Front", 7, -8.12, 8.12, ("Porch", -2, 1, 1.6))
    wall("Rear", -7, -8.12, 8.12, ("Yard", 3.6, 1, 1.5))
    wall("HallSouth", 1, -8, 8, ("Lounge", -2, 0, 2), ("Kitchen", 3.5, 0, 1.6))
    wall("HallNorth", -1.6, -8, 8, ("Main", -3.5, 1, 1.5),
         ("Bath", 0, 1, 1.4), ("Twins", 3.6, 1, 1.5))
    wall("Dining", 1, 1, 7, ("DiningPassage", 4.5, 0, 2), vertical=True)
    for x in (-2, 2):
        wall("Partition" + str(x), x, -7, -1.6, vertical=True)
    furnish("Sofa", "sofa", -5.4, 4, 1, 3, 1.35, 90)
    furnish("MediaConsole", "tv_stand", -7.5, 4, .6, 2, .68, 270, rise=1.23)
    furnish("Island", "island", 5.6, 4.4, .9, 2.2, 1.36, 90)
    furnish("Sink", "counter", 6.2, 1.54, 3, .8, 1, 180, 2)
    bed("Double", -6.7, -5.6)
    furnish("Wardrobe", "wardrobe", -5.6, -3.45, 2.6, .75, 2, 180, 2)
    furnish("Tub", "bathtub", 0, -6.25, 3.3, 1.1, .7, 0)
    furnish("BathScreen", "screen", 1.05, -3.38, 1.62, .16, 1.8, 0)
    furnish("Vanity", "vanity", -1.44, -4.4, .8, 1.8, 1.1, 270)
    bed("NorthBed", 6.8, -5.64)
    bed("SouthBed", 6.8, -3)
    furnish("Bookcase", "bookcase", 5.36, -3.1, .7, 2.6, 1.9, 90, 2)
    box("Patio", 3.6, -9, 6, 4, .02, "paving")
    furnish("GardenFence", "fence", -5, -12, 13, .2, 1.85, 0, 6)
    furnish("Planter", "planter", 6, -9, .7, 3, .72, 90)
    box("FrontPath", -2, 10, 2.6, 6, .02, "paving")
    spawn("BehindSofa", -6.6, 4, -1.57, True)
    spawn("BehindIsland", 6.84, 4.5, 1.57, True)
    spawn("ByWardrobe", -5, -4.65, hide=True)
    spawn("BesideTub", 1.15, -4.55, hide=True)
    spawn("Hall", -6, -.3, -1.57)
    spawn("TwinBeds", 4.3, -5.2)
    save("house", -2, 7, [(-2, 4), (-4.4, 2), (-2, 4), (3.6, 4.5),
         (3.5, -.3), (3.6, -5), (3.6, -.3), (0, -.3), (0, -4.5),
         (0, -.3), (-3.5, -.3), (-3.5, -5.2)])


def trailer():
    begin()
    room("Lounge", -10, -2.5, -4, 2.5)
    room("Galley", -4, -2.5, 1, 2.5, "tile")
    room("Washroom", 1, -2.5, 4.5, 2.5, "tile")
    room("Bedroom", 4.5, -2.5, 10, 2.5)
    wall("Front", 2.5, -10.12, 10.12, ("FrontDoor", -5.7, 1, 1.6))
    wall("Rear", -2.5, -10.12, 10.12, ("BackDoor", 6, 1, 1.5))
    wall("West", -10, -2.5, 2.5, vertical=True)
    wall("East", 10, -2.5, 2.5, vertical=True)
    for name, x, z, kind in [("Galley", -4, .8, 0), ("Laundry", 1, .8, 1), ("Bedroom", 4.5, .8, 1)]:
        wall(name, x, -2.5, 2.5, (name + "Door", z, kind, 1.6), vertical=True)
    furnish("Sofa", "sofa", -7.72, -.74, .86, 3.1, 1.38, 270)
    furnish("TV", "tv_stand", -5.7, -2, 2, .65, 1, 180, rise=1.23)
    furnish("BreakfastBar", "bar_counter", -1.6, -.48, 2.8, .66, 1.36, 180)
    furnish("Washer", "washer_dryer", 1.7, -.54, 1, .84, 1.5, 180)
    furnish("Shower", "shower_stall", 3.98, -1.34, .76, 1.96, 2, 90)
    bed("Bed", 8.79, -1.08)
    furnish("Dresser", "wardrobe", 7.51, .02, .68, 1.84, 1.7, 90)
    box("Pad", -5.7, 4.25, 5, 3.5, .02, "paving")
    furnish("Scrap", "tyre_stack", -10, 5, 2.4, 1, 1.35, 0, 3)
    furnish("Crate", "crate", -11, 6.2, 1, 1, .94, 0)
    furnish("WorkBench", "workbench", 3, -5, 3, 1, 1.1, 180, rise=1.75)
    furnish("Tank", "tank", 11.4, -4, 3.2, 1.4, 1.8, 0)
    furnish("PrivacyFence", "fence", -6, -6, 10, .18, 1.9, 0, 5)
    spawn("Sofa", -9, -.85, -1.57, True)
    spawn("Bar", -1.5, -1.6, hide=True)
    spawn("Laundry", 2.39, -1.73, hide=True)
    spawn("Dresser", 8.9, .86, 1.57, True)
    spawn("Entry", -6, -.7)
    spawn("Bedside", 6.3, -1)
    save("trailer", -5.7, 2.5, [(-5.7, .95), (-8.85, 1.53), (-5.7, .95),
         (-1.4, .92), (2.8, .92), (6, .92), (6.15, -1.25)])


def motel():
    begin()
    entries = []
    exits = []
    route = []
    for i in range(4):
        number = str(101 + i)
        x = -10.5 + i * 7
        side = 1 if i % 2 == 0 else -1
        entry = x - 1.5 * side
        entries.append(("Entry" + number, entry, 1, 1.6))
        if i in (0, 3):
            exits.append(("Rear" + number, entry, 1, 1.6))
        wall("West" + number, x - 3.5, -5, 5, vertical=True)
        wall("Bath" + number, -1, x - 3.5, x + 3.5, ("BathDoor" + number, entry, 1, 1.5))
        room("Room " + number, x - 3.5, -1, x + 3.5, 5)
        room("Bath " + number, x - 3.5, -5, x + 3.5, -1, "tile")
        bed("Queen" + number, x + side * 2.23, .54)
        furnish("Closet" + number, "wardrobe", x + side * .6, 2.48, .74, 1.91, 2.05, 90 if side > 0 else 270)
        furnish("Tub" + number, "bathtub", x + side * 2.65, -3, 1.2, 3.28, .75, 90)
        furnish("Sink" + number, "vanity", x + side * .64, -4.47, 2.2, .74, 1.1, 180)
        spawn("Closet" + number, x + side * 2, 2.6, side * 1.57, True)
        if i in (1, 2):
            furnish("LinenRack" + number, "bookcase", x + side * .04, -1.9, .25, 1.4, 1.8, 90)
        spawn("Bath" + number, x + side, -2.42, side * 1.57, i in (1, 2))
        route.extend([(entry, 6.8), (entry, 2.2), (entry, -3), (entry, 2.2), (entry, 6.8)])
    wall("East", 14, -5, 5, vertical=True)
    wall("Front", 5, -14.12, 14.12, *entries)
    wall("Back", -5, -14.12, 14.12, *exits)
    box("Walkway", 0, 6.65, 29, 3.3, .02, "paving")
    box("Parking", 0, 12, 32, 7.4, .02, "metal")
    for i, x in enumerate((-8, 0, 8)):
        furnish(f"Planter{i}", "planter", x, 8.45, 3, .8, .8)
        furnish(f"Hedge{i}", "hedge", x, 8.45, 2.85, .72, .68, bottom=.8)
    furnish("Dumpster", "dumpster", 3, -8, 3, 1.7, 1.75, 0)
    furnish("LaundryCart", "laundry_cart", -6, -7, 1.9, 1, 1.2, 0)
    save("motel", -12, 5, route)


if __name__ == "__main__":
    house()
    trailer()
    motel()
