class_name RecruitPool
## The people the company can recruit: a fixed cast, each with a rarity. A
## recruit draw (GameState.recruit) rolls a rarity, then picks someone of that
## rarity the company has never had: no duplicates, and the dead don't come
## back. Rarer people come with better stats, more job experience and a
## heavier background (military, police tactical units, special operations).
## Looks use the current operator models; rarity shows in the backstory.

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }
const RARITY_NAMES := ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
const RARITY_COLORS: Array[Color] = [
	Color(0.75, 0.77, 0.8), Color(0.45, 0.85, 0.45), Color(0.4, 0.65, 1.0),
	Color(0.75, 0.45, 1.0), Color(1.0, 0.72, 0.25),
]
## Stat average for each rarity (each stat gets the character's lean and
## STAT_SPREAD of noise on top), starting level, and XP in their usual job.
const RARITY_STAT: Array[int] = [34, 44, 54, 64, 74]
const RARITY_LEVEL: Array[int] = [1, 1, 2, 3, 4]
const RARITY_POSITION_XP: Array[int] = [2, 6, 12, 22, 38]
const STAT_SPREAD := 5.0
## Draw odds (%) per rarity at Local standing; each tier up moves TIER_SHIFT
## points from Common to the others (see odds()).
const BASE_ODDS: Array[float] = [55.0, 27.0, 12.0, 5.0, 1.0]
const TIER_SHIFT: Array[float] = [-8.0, 1.0, 3.0, 2.5, 1.5]
## A draw costs this, plus DRAW_COST_PER_TIER for each tier of standing.
const DRAW_COST := 450
const DRAW_COST_PER_TIER := 200
## Rarer people want more: added to their salary each mission.
const RARITY_SALARY: Array[int] = [0, 15, 35, 70, 120]

const P := OperatorData.Position

## The cast. id: unique, kept in saves. look: "op_a" or "op_b" (woman adds
## "_f"). skin: index into UnitModel.SKIN_TONES. lean: stat -> points over or
## under the rarity average. position: the job they've done before.
const CHARACTERS: Array[Dictionary] = [
	# --- Common: no tactical background; keen, cheap and green.
	{id = &"dale", name = "Dale Hutchins", callsign = "Gate", rarity = Rarity.COMMON, woman = false, look = "op_a", skin = 1,
		position = P.RIFLEMAN, lean = {composure = 6, cardio = -4},
		background = "Mall security supervisor", bio = "Eight years at the mall taught Dale to spot a fight by the way the crowd moves. He's talked down whole food courts. His holster still looks new."},
	{id = &"trina", name = "Trina Vasquez", callsign = "Cuff", rarity = Rarity.COMMON, woman = true, look = "op_b", skin = 2,
		position = P.RIFLEMAN, lean = {grappling = 8, aim = -4},
		background = "Night shift jail officer", bio = "Trina worked county intake on Friday nights. She can get cuffs on a man twice her size, then finish the story she was telling."},
	{id = &"bo", name = "Bo Pruitt", callsign = "Mule", rarity = Rarity.COMMON, woman = false, look = "op_b", skin = 0,
		position = P.BREACHER, lean = {strength = 10, mobility = -6},
		background = "Nightclub doorman", bio = "Bo kept the peace at a bar with a single exit. His one forced entry was at home, when his toddler turned the deadbolt."},
	{id = &"kenji", name = "Kenji Sato", callsign = "Tag", rarity = Rarity.COMMON, woman = false, look = "op_a", skin = 1,
		position = P.POINT, lean = {reflexes = 8, composure = -6},
		background = "Regional airsoft champion", bio = "Kenji won three regional titles on the strength of his first shot. At his first live exercise he flinched hard enough to lose his ear protection."},
	{id = &"rhonda", name = "Rhonda Mayes", callsign = "Doc", rarity = Rarity.COMMON, woman = true, look = "op_a", skin = 3,
		position = P.MEDIC, lean = {composure = 6, strength = -4},
		background = "County ER orderly", bio = "Six years in the ER gave Rhonda a knack for keeping frightened people talking. She still checks her watch whenever somebody goes quiet."},
	{id = &"wade", name = "Wade Colter", callsign = "Buck", rarity = Rarity.COMMON, woman = false, look = "op_b", skin = 1,
		position = P.MARKSMAN, lean = {aim = 9, tactics = -5},
		background = "Backcountry hunting guide", bio = "Wade once spent two days getting a client close enough for a clean shot. Put him in a hallway and he keeps looking for more room."},
	{id = &"lou", name = "Louis Ferraro", callsign = "Repo", rarity = Rarity.COMMON, woman = false, look = "op_a", skin = 0,
		position = P.BREACHER, lean = {cardio = 6, tactics = 3, aim = -5},
		background = "Vehicle recovery driver", bio = "Lou could hook up a car and be gone before the porch light came on. He took this job for the regular hours. Nobody's told him yet."},
	{id = &"jess", name = "Jessie Rowe", callsign = "Spark", rarity = Rarity.COMMON, woman = true, look = "op_b", skin = 0,
		position = P.RIFLEMAN, lean = {cardio = 8, composure = 4, aim = -4},
		background = "Volunteer fire crew", bio = "Jess knows every stairwell in a town of nine hundred. She ran the company fitness test twice so the last applicant had someone to finish with."},
	{id = &"marcus", name = "Marcus Bell", callsign = "Gym", rarity = Rarity.COMMON, woman = false, look = "op_a", skin = 4,
		position = P.POINT, lean = {strength = 6, mobility = 6, tactics = -6},
		background = "Strength coach", bio = "Marcus cleared the obstacle course in record time. On his first run through the practice house he left three teammates at the front door."},
	{id = &"ana", name = "Ana Petrov", callsign = "Ranger", rarity = Rarity.COMMON, woman = true, look = "op_a", skin = 0,
		position = P.MARKSMAN, lean = {aim = 6, cardio = 4, grappling = -5},
		background = "State park ranger", bio = "Ana qualified expert with a rifle every year at the park. The only time she called for backup was a wrestling match over a cooler."},

	# --- Uncommon: police patrol and ordinary military service.
	{id = &"greg", name = "Greg Halvorsen", callsign = "Beat", rarity = Rarity.UNCOMMON, woman = false, look = "op_b", skin = 0,
		position = P.RIFLEMAN, lean = {composure = 6, tactics = 4},
		background = "City patrol veteran", bio = "Twelve years of burglar alarms taught Greg to take the quiet calls seriously. He still writes the address on his wrist before he goes in."},
	{id = &"dee", name = "Deanna Brooks", callsign = "Deputy", rarity = Rarity.UNCOMMON, woman = true, look = "op_b", skin = 3,
		position = P.POINT, lean = {reflexes = 5, composure = 5},
		background = "Rural patrol deputy", bio = "Deanna's backup was usually forty minutes out. She could give dispatch a plate, a face and a direction before the driver got into gear."},
	{id = &"ray_s", name = "Raymond Soto", callsign = "Grunt", rarity = Rarity.UNCOMMON, woman = false, look = "op_a", skin = 2,
		position = P.RIFLEMAN, lean = {cardio = 6, aim = 4, grappling = -3},
		background = "Marine rifleman", bio = "After four years and one deployment, Raymond wanted a bed of his own. Six months later he was up at dawn running with his old pack."},
	{id = &"carla", name = "Carla Nguyen", callsign = "Picket", rarity = Rarity.UNCOMMON, woman = true, look = "op_a", skin = 1,
		position = P.BREACHER, lean = {tactics = 6, strength = 3},
		background = "National Guard MP", bio = "Carla ran a base checkpoint overseas. She caught a truck on its third pass because the driver had changed his shirt."},
	{id = &"tyrell", name = "Tyrell Hayes", callsign = "Bounty", rarity = Rarity.UNCOMMON, woman = false, look = "op_b", skin = 4,
		position = P.POINT, lean = {grappling = 7, cardio = 5, tactics = -3},
		background = "Bail recovery agent", bio = "Six years chasing skips through backyards made Tyrell quick over a fence. His old partner says he could use a little more patience at the gate."},
	{id = &"sam", name = "Samuel Okafor", callsign = "Block", rarity = Rarity.UNCOMMON, woman = false, look = "op_a", skin = 4,
		position = P.BREACHER, lean = {strength = 7, composure = 4, mobility = -3},
		background = "Prison response officer", bio = "Sam spent years on a cell extraction team. His favorite shifts were the ones where he sat outside a door and talked until it opened."},
	{id = &"holly", name = "Holly Brandt", callsign = "Medic", rarity = Rarity.UNCOMMON, woman = true, look = "op_b", skin = 0,
		position = P.MEDIC, lean = {composure = 7, tactics = 3},
		background = "Army medic and paramedic", bio = "Holly came home from one tour and went straight onto an ambulance. She can give a hospital a clear handoff over a siren and two shouting cops."},
	{id = &"eli", name = "Elijah Strand", callsign = "Scope", rarity = Rarity.UNCOMMON, woman = false, look = "op_b", skin = 1,
		position = P.MARKSMAN, lean = {aim = 8, reflexes = -3},
		background = "Police sniper on call", bio = "Eli worked patrol between sniper callouts. His range notebook spans six years. Three pages cover every shot he's taken on duty."},

	# --- Rare: full-time police tactical teams and experienced soldiers.
	{id = &"mike", name = "Mike Dunleavy", callsign = "Ram", rarity = Rarity.RARE, woman = false, look = "op_a", skin = 0,
		position = P.BREACHER, lean = {strength = 8, tactics = 4},
		background = "SWAT entry specialist", bio = "Mike carried the ram for nine years on city SWAT. He keeps a bent brass doorknob on his desk to remind him of the one that took four swings."},
	{id = &"rosa", name = "Rosa Delgado", callsign = "Vector", rarity = Rarity.RARE, woman = true, look = "op_a", skin = 2,
		position = P.POINT, lean = {reflexes = 6, mobility = 5},
		background = "State police point operator", bio = "Rosa spent six years first through the door for state police. Her team learned to watch her shoulders for the split second she decided to stop."},
	{id = &"hank", name = "Hank Lindqvist", callsign = "Sarge", rarity = Rarity.RARE, woman = false, look = "op_b", skin = 0,
		position = P.RIFLEMAN, lean = {composure = 7, tactics = 5},
		background = "Infantry squad leader", bio = "Hank led a squad through three deployments. The worse things got, the softer he spoke. His people would recognize that voice through a wall."},
	{id = &"imani", name = "Imani Cole", callsign = "Shepherd", rarity = Rarity.RARE, woman = true, look = "op_b", skin = 4,
		position = P.MEDIC, lean = {composure = 6, cardio = 4},
		background = "Flight paramedic", bio = "Imani left the Army for a flight crew. She learned to read a patient's lips in a helicopter and still catches the things people say under their breath."},
	{id = &"diego", name = "Diego Ramos", callsign = "Line", rarity = Rarity.RARE, woman = false, look = "op_a", skin = 2,
		position = P.MARKSMAN, lean = {aim = 7, composure = 4},
		background = "Border tactical marksman", bio = "Diego spent long nights watching desert crossings. He kept a pocket atlas of the ridges and penciled in each place he'd seen a light."},
	{id = &"nate", name = "Nathan Pike", callsign = "Shadow", rarity = Rarity.RARE, woman = false, look = "op_b", skin = 1,
		position = P.POINT, lean = {tactics = 6, reflexes = 4},
		background = "Close protection officer", bio = "Nathan traded a patrol car for overseas protection work. He once moved a whole dinner party because the same waiter came in wearing different shoes."},

	# --- Epic: special operations and federal tactical teams.
	{id = &"cole", name = "Cole Whitaker", callsign = "Raider", rarity = Rarity.EPIC, woman = false, look = "op_a", skin = 1,
		position = P.POINT, lean = {reflexes = 6, aim = 5},
		background = "Marine special operator", bio = "Eight years of night raids left Cole with a habit of walking the house in the dark. His daughter put a bell on his slippers."},
	{id = &"vera", name = "Vera Lund", callsign = "Glass", rarity = Rarity.EPIC, woman = true, look = "op_b", skin = 0,
		position = P.MARKSMAN, lean = {aim = 8, composure = 5},
		background = "Federal rescue sniper", bio = "Twice the bureau put a hostage's life in Vera's hands. Both came home. She still takes the first train out to the range every Monday."},
	{id = &"andre", name = "Andre Mbeki", callsign = "Saint", rarity = Rarity.EPIC, woman = false, look = "op_b", skin = 3,
		position = P.MEDIC, lean = {composure = 6, tactics = 5},
		background = "Special Forces medical sergeant", bio = "Andre kept a wounded teammate alive for three days waiting for a flight. He makes every new hire unpack his medical bag and put it back by feel."},
	{id = &"jo", name = "Joanna Reyes", callsign = "Hammer", rarity = Rarity.EPIC, woman = true, look = "op_a", skin = 2,
		position = P.BREACHER, lean = {strength = 6, tactics = 6},
		background = "Ranger assault breacher", bio = "Joanna was among the first women through Ranger selection. Years on entry teams taught her to hear a bad hinge. She fixes them for friends on weekends."},

	# --- Legendary: the very top.
	{id = &"walker", name = "Tom Walker", callsign = "Ghost", rarity = Rarity.LEGENDARY, woman = false, look = "op_a", skin = 0,
		position = P.POINT, lean = {tactics = 8, reflexes = 6},
		background = "Special missions team lead", bio = "Tom spent fourteen years leading entries for an Army unit he leaves off his résumé. Ray saw his name on the list and canceled the interview. He had the job."},
	{id = &"mara", name = "Mara Kovac", callsign = "Ivory", rarity = Rarity.LEGENDARY, woman = true, look = "op_b", skin = 1,
		position = P.MARKSMAN, lean = {aim = 9, composure = 7},
		background = "Army sniper, NIA Project Ivory", bio = "The NIA grew Mara in a lab and raised her for war. After two tours as an Army sniper, she broke into her own file. Twelve more girls had her face."},
]


## Odds (%) of each rarity at this tier of standing.
static func odds(tier: int) -> Array[float]:
	var result: Array[float] = []
	for i in BASE_ODDS.size():
		result.append(maxf(0.5, BASE_ODDS[i] + TIER_SHIFT[i] * tier))
	return result


static func draw_cost(tier: int) -> int:
	return DRAW_COST + DRAW_COST_PER_TIER * tier


## The cast members not in `taken` (character ids), by rarity.
static func left(taken: Array) -> Array[Array]:
	var by_rarity: Array[Array] = [[], [], [], [], []]
	for character in CHARACTERS:
		if character.id not in taken:
			by_rarity[character.rarity].append(character)
	return by_rarity


## Draws someone not in `taken`: a rarity by the tier's odds, then a person of
## it. If that rarity has nobody left, the nearest one with someone does (down
## first). Null when the whole cast has been taken.
static func draw(rng: RandomNumberGenerator, tier: int, taken: Array) -> OperatorData:
	var pool := left(taken)
	var weights := odds(tier)
	var total := 0.0
	for w in weights:
		total += w
	var roll := rng.randf() * total
	var rarity := 0
	while rarity < weights.size() - 1 and roll >= weights[rarity]:
		roll -= weights[rarity]
		rarity += 1
	for step in [0, -1, 1, -2, 2, -3, 3, -4, 4]:
		var r: int = rarity + step
		if r >= 0 and r < pool.size() and not pool[r].is_empty():
			var picks: Array = pool[r]
			return make(picks[rng.randi() % picks.size()], rng)
	return null


## Builds an operator from a cast member.
static func make(character: Dictionary, rng: RandomNumberGenerator) -> OperatorData:
	var op := OperatorData.new()
	var rarity: int = character.rarity
	op.character_id = character.id
	op.rarity = rarity
	op.full_name = character.name
	op.callsign = character.callsign
	op.background = character.background
	op.bio = character.bio
	op.look = character.look + ("_f" if character.woman else "")
	op.skin = character.skin
	var lean: Dictionary = character.lean
	for stat in OperatorData.STATS:
		op.set_stat(stat, roundi(RARITY_STAT[rarity] + lean.get(stat, 0) + rng.randfn(0.0, STAT_SPREAD)))
	op.level = RARITY_LEVEL[rarity]
	op.position = character.position
	if op.position != OperatorData.Position.RIFLEMAN:
		op.position_xp[op.position] = RARITY_POSITION_XP[rarity]
	op.loadout = ItemCatalog.starter_loadout()
	return op


static func character(id: StringName) -> Dictionary:
	for c in CHARACTERS:
		if c.id == id:
			return c
	return {}
