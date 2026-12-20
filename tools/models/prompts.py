"""What to generate. Keys name the props in tools/props/kit.py and the looks in UnitModel."""
PROP = 'A single low-poly stylized 3D game asset of {}, simple clean chunky shapes, flat solid matte colors, even soft lighting, three-quarter front view from a raised camera looking down at 35 degrees, whole object visible and centered, isolated on a plain white background, no floor, no shadow, no text, no people'
CHARACTER = 'One full-length stylized 3D animated-film character, {}. Realistic adult proportions with a slightly large head, clean smooth sculpted forms, appealing simple shapes, clear silhouette, plain solid-colored fabrics with a few soft folds. Standing straight in a symmetrical T-pose, both arms stretched out horizontally to the sides, hands closed in fists, legs straight and slightly apart, empty hands, no weapon. Soft even lighting without strong shadows, direct orthographic front view at chest height, entire figure centered including feet, on a solid plain white background, no floor, no shadow, no text, no logo'
BACK = "Show the same character from directly behind, back view. The back of the head and the back of the clothes are visible, the face is not visible. Same T-pose, same scale, same position, same style, same colors, plain white background."

# Added to BACK where the picture came out wrong without it.
BACKS = dict(thug_a=' The head is completely bald and shaved, with bare skin and no hair at the back.')

props = dict(
    sofa='a three-seat fabric couch with thick arms, muted teal cushions, very low base',
    armchair='a fabric armchair with thick arms, muted teal cushions',
    coffee_table='a simple low rectangular wooden coffee table',
    tv_stand='a low wide wooden TV stand with a flat black television on top',
    bookcase='a tall wooden bookcase full of books in muted colors',
    counter='a very wide low kitchen sideboard with four wooden doors in a row and a smooth pale stone slab as the top',
    island='a long rectangular kitchen cabinet block with wooden doors and a flat plain pale stone top, no sink, no stove, nothing above it',
    fridge='a tall off-white two-door refrigerator with steel handles',
    stove='an off-white kitchen stove with oven door and four black burners on top',
    dining_table='one single bare rectangular wooden table with four legs, nothing on it, nothing around it',
    dining_chair='a simple wooden dining chair',
    double_bed='a double bed with wooden headboard, two pillows, muted teal blanket and white sheets',
    single_bed='a narrow single bed with wooden headboard, one pillow, muted teal blanket and white sheets',
    nightstand='a small wooden nightstand with two drawers',
    dresser='a wide wooden dresser with three rows of drawers',
    wardrobe='a tall wooden wardrobe with two doors',
    toilet='a white bathroom toilet with tank, lid closed',
    vanity='a bathroom vanity cabinet, wooden doors, white sink on top',
    washer='an off-white front-loading washing machine with a round dark door',
    bar_counter='one single long straight wooden saloon bar counter, a solid box with panelled front and flat dark top, nothing above it',
    booth='a diner booth bench seat with a high back, dark red vinyl',
    bar_stool='a round bar stool with red vinyl seat and steel leg',
    pool_table='a pool table with green felt, dark wood sides and a few balls',
    jukebox='a retro jukebox with red body and golden lit front',
    desk='a wooden office desk with steel drawer unit, a closed laptop and a paper stack on top',
    office_chair='a black and grey office chair on wheels',
    filing_cabinet='a grey steel filing cabinet with three drawers',
    safe='a heavy dark steel safe with a dial and handle on the door',
    workbench='a sturdy long garage workbench with a thick wooden top, steel frame with drawers below, a small blue vice and a few hand tools lying flat on top, no lamp',
    tool_chest='a red rolling mechanic tool cabinet, closed, flat top, many wide drawers with steel handles, on small casters',
    parts_shelf='a tall wide steel shelf rack loaded with cardboard boxes, cans and car parts',
    tyre_stack='a straight stack of five black car tyres',
    engine_hoist='a small workshop engine hoist: two parallel yellow steel floor legs on casters, one vertical yellow post, one horizontal yellow boom arm with a chain and hook, no vehicle, no cabin',
    oil_drum='a rusty red steel oil drum',
    grow_table='a steel table covered with rows of leafy green potted plants',
    cook_table='a messy steel kitchen table crowded with pots, a hot plate and jars, nothing on the ground',
    stacked_boxes='a neat wide stack of cardboard moving boxes, two boxes wide and three high, flat sides',
    dumpster='a dark green steel dumpster with closed black lids',
    wheelie_bin='a dark green plastic wheelie bin with closed lid',
    pallet_stack='a stack of wooden shipping pallets',
    crate='a wooden shipping crate, cube shaped',
    stacked_hay='six rectangular straw blocks stacked neatly as a brick wall two rows high and three wide, smooth flat box shapes, golden yellow',
    propane_tank='an upright white propane gas tank cylinder with a valve on top',
    picnic_table='a wooden picnic table with attached benches',
    tree='a leafy green tree with a thick trunk and rounded foliage',
    dead_tree='a bare dead tree with a thick trunk and few branches',
    tall_bush='a tall rounded dense green bush',
    small_bush='a small rounded dense green bush',
    sedan='a plain four-door sedan car, light grey paint, black tinted windows, black tyres',
    cruiser='a patrol car sedan, white body with plain black front doors, black push bar on the front bumper, black tinted windows, bare white roof with nothing on it, completely unmarked, no letters, no logo',
    pickup_truck='a pickup truck with an open empty cargo bed, faded steel blue paint, black tinted windows, black tyres',
    van='a plain white cargo van, black tinted windows, black tyres',
)

UNIFORM = 'a navy blue long-sleeved combat uniform tucked at the belt, a dark olive green ballistic helmet with chin strap, black gloves and black boots'
MAN = 'tactical police operator, a fit man with a strong jaw and short stubble'
WOMAN = 'tactical police operator, an athletic woman with dark auburn hair in a small low bun'
chars = dict(
    op_none=f'{MAN}, wearing {UNIFORM}, nothing over the shirt',
    op_soft=f'{MAN}, wearing {UNIFORM}, with a slim smooth black kevlar vest over the shirt',
    op_plate=f'{MAN}, wearing {UNIFORM}, with a bulky olive green plate carrier with three magazine pouches on the belly over the shirt',
    op_none_f=f'{WOMAN}, wearing {UNIFORM}, nothing over the shirt',
    op_soft_f=f'{WOMAN}, wearing {UNIFORM}, with a slim smooth black kevlar vest over the shirt',
    op_plate_f=f'{WOMAN}, wearing {UNIFORM}, with a bulky olive green plate carrier with three magazine pouches on the belly over the shirt',
    plain='a fit man in his forties with short brown hair and stubble, wearing a closed olive canvas work jacket, blue jeans and brown boots',
    officer='a county sheriff deputy, a man with a mustache, wearing a khaki long-sleeved uniform shirt, a black vest with a golden star badge, black trousers, black boots and a black baseball cap',
    thug_a='a stocky man with a shaved head and a goatee, wearing a dark red pullover hoodie, black jeans and white sneakers',
    thug_b='a burly man with a full brown beard, wearing a black beanie, a grey flannel work shirt with long sleeves, tan work trousers and brown boots',
    thug_c='a lean man with slicked-back black hair, wearing a closed black leather biker jacket, blue jeans and black boots',
    thug_a_f='a tough woman with short bleached blonde hair, wearing a dark red pullover hoodie, black jeans and white sneakers',
    thug_c_f='a tough woman with a short black bob haircut, wearing a closed black leather biker jacket, blue jeans and black boots',
    thug_plate='a man wearing a black balaclava that covers the whole head except the eyes, a grey long-sleeved shirt, a tan plate carrier with magazine pouches, dark grey cargo trousers and tan boots',
    thug_soft='a man with a short brown crew cut, wearing a dark green long-sleeved shirt, a slim black kevlar vest, blue jeans and brown boots',
)

BALD = ('thug_a',)
# Where the mesh has the brim (or hairline, brow), nose, mouth and chin, and where
# the cut-out front picture has them, in its 1024 pixels. Read off by eye after the
# cut and mesh steps: redo a line when that character is generated again.
FACES = dict(
    op_none=[(158, 129), (188, 178), (200, 189), (232, 218)],
    op_soft=[(142, 124), (176, 172), (187, 182), (215, 206)],
    op_plate=[(137, 124), (177, 170), (189, 182), (215, 210)],
    op_none_f=[(153, 139), (198, 197), (210, 210), (238, 232)],
    op_soft_f=[(151, 133), (189, 186), (205, 197), (232, 217)],
    op_plate_f=[(147, 133), (190, 185), (203, 197), (235, 220)],
    plain=[(110, 98), (140, 128), (195, 172), (207, 180), (250, 225)],
    officer=[(132, 106), (172, 165), (192, 187), (245, 240)],
    thug_a=[(138, 110), (163, 147), (182, 155), (250, 215)],
    thug_b=[(131, 114), (170, 165), (185, 176), (255, 250)],
    thug_c=[(125, 101), (137, 126), (182, 165), (199, 177), (234, 210)],
    thug_a_f=[(113, 107), (168, 157), (197, 186), (209, 196), (235, 217)],
    thug_c_f=[(105, 102), (160, 150), (187, 176), (200, 191), (221, 210)],
    thug_plate=[(130, 122), (146, 140), (235, 233)],
    thug_soft=[(122, 97), (138, 127), (175, 166), (187, 175), (230, 213)],
)

VEHICLES = ('sedan', 'cruiser', 'pickup_truck', 'van')
# Triangle budget for busy things (others get 900).
DETAIL = dict(pallet_stack=2000, dining_chair=1400, crate=1400, bar_stool=1200, office_chair=1500, jukebox=1300, stove=1300, island=1300, dead_tree=1200, sedan=1300, cruiser=1300, pickup_truck=1300, van=1100, cook_table=1800, grow_table=2000, parts_shelf=1500, workbench=1500, engine_hoist=1300, pool_table=1200, bookcase=1300)
# Meshes that came out at an angle.
SKEWED = ('pool_table',)
# White things on white: the background cutter eats holes into them.
SOLID = ('toilet', 'propane_tank', 'washer', 'fridge', 'vanity')
# Concepts that came out wrong with the default seed (7).
SEEDS = dict.fromkeys(['bar_counter', 'cruiser', 'dining_table', 'engine_hoist', 'island', 'stacked_hay', 'tool_chest', 'workbench', 'stacked_boxes', 'cook_table', 'op_none'], 11)
