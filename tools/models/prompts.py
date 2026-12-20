"""What to generate. Keys name the props in tools/props/kit.py and the looks in UnitModel."""
PROP = 'A single low-poly stylized 3D game asset of {}, simple clean chunky shapes, flat solid matte colors, even soft lighting, three-quarter front view from a raised camera looking down at 35 degrees, whole object visible and centered, isolated on a plain white background, no floor, no shadow, no text, no people'
# Naming what they should not wear makes the model draw it: say only what is there.
CHARACTER = 'One full-length 3D anime game character, {}. Modern anime gacha game style, adult, about seven heads tall with a slightly large head, long legs, sharp elegant good-looking face with narrow expressive anime eyes and a small nose, clean matte plain clothes with sharp seams and flat solid colors. Very simple minimal everyday basics, like an unadorned base model before equipment is added. Standing straight in a symmetrical T-pose, both arms stretched out horizontally to the sides, bare hands closed in fists, legs straight and slightly apart, empty hands, no weapon. Soft even lighting without strong shadows, direct orthographic front view at chest height, entire figure centered including feet, on a solid plain white background, no floor, no shadow, no text'
BACK = "Show the same character from directly behind, back view. The back of the head and the back of the clothes are visible, the face is not visible. Same T-pose, same scale, same position, same style, same colors, plain white background."

# Added to BACK where the picture came out wrong without it.
BACKS = {}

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
)

# Bodies in plain clothes only. Vests, belts, helmets and the rest are separate
# models, so they can be swapped and never get painted into the body.
UNIFORM = 'a plain solid navy blue long-sleeved crew neck shirt with long sleeves reaching the wrists, the long shirt hanging smoothly over the hips, plain solid navy blue trousers and simple black boots'
MAN = 'a handsome man in his thirties, strong athletic build with broad shoulders, defined arms and powerful legs'
WOMAN = 'a confident woman in her thirties, strong athletic build with toned shoulders and arms, natural adult figure, strong hips and powerful muscular thighs and calves like a track athlete'
chars = dict(
    op_a=f'{MAN}, short messy dark hair and light stubble, wearing {UNIFORM}',
    op_b=f'{MAN}, short swept-back blond hair, clean shaven, wearing {UNIFORM}',
    op_a_f=f'{WOMAN}, short tousled auburn bob hair, wearing {UNIFORM}',
    op_b_f=f'{WOMAN}, black hair in a short high bun with bangs, wearing {UNIFORM}',
    plain='a rugged handsome man in his forties, strong build, short brown hair and stubble, wearing a plain olive green long-sleeved sweater hanging smoothly over the hips, blue jeans and brown boots',
    officer='a man in his forties, lean build, short brown hair and a thin neat mustache, wearing a plain solid khaki long-sleeved button shirt hanging smoothly over the hips, plain black trousers and simple black boots',
    thug_a='a menacing man in his thirties, muscular build, buzz cut and a goatee, wearing a plain dark red long-sleeved hoodie hanging over the hips, hood down behind the neck, black jeans and white sneakers',
    thug_b='a burly muscular man in his thirties, a full short brown beard and a black beanie, wearing a plain grey long-sleeved sweater hanging over the hips, plain tan trousers and brown boots',
    thug_c='a lean muscular man in his thirties, slicked-back black hair, wearing a smooth closed black leather jacket with long sleeves covering the hips, zipped up to the chin, blue jeans and black boots',
    thug_a_f='a tough woman in her thirties, strong athletic build with powerful legs, short bleached blonde bob hair, wearing a plain dark red long-sleeved hoodie hanging over the hips, hood down behind the neck, black jeans and white sneakers',
    thug_c_f='a tough woman in her thirties, strong athletic build with powerful legs, short black bob hair, wearing a plain black leather long-sleeved pullover sweater with a high neck, hanging over the hips, blue jeans and black boots',
)

BALD = ()
# Skin so pale in the picture that it would be missed. Only with dark hair.
PALE = ('thug_c_f',)
# Where the mesh has the brim (or hairline, brow), nose, mouth and chin, and where
# the cut-out front picture has them, in its 1024 pixels. Read off by eye after the
# cut and mesh steps: redo a line when that character is generated again.
FACES = {}

# Triangle budget for busy things (others get 900).
DETAIL = dict(pallet_stack=2000, dining_chair=1400, crate=1400, bar_stool=1200, office_chair=1500, jukebox=1300, stove=1300, island=1300, dead_tree=1200, cook_table=1800, grow_table=2000, parts_shelf=1500, workbench=1500, engine_hoist=1300, pool_table=1200, bookcase=1300)
# Meshes that came out at an angle.
SKEWED = ('pool_table',)
# White things on white: the background cutter eats holes into them.
SOLID = ('toilet', 'propane_tank', 'washer', 'fridge', 'vanity')
# Concepts that came out wrong with the default seed (7).
SEEDS = dict.fromkeys(['bar_counter', 'dining_table', 'engine_hoist', 'island', 'stacked_hay', 'tool_chest', 'workbench', 'stacked_boxes', 'cook_table', *chars], 11)
