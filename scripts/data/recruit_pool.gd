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
		background = "Mall security", bio = "Eight years walking the same mall. Has broken up a lot of food court fights and never once drawn a weapon."},
	{id = &"trina", name = "Trina Vasquez", callsign = "Cuff", rarity = Rarity.COMMON, woman = true, look = "op_b", skin = 2,
		position = P.RIFLEMAN, lean = {grappling = 8, aim = -4},
		background = "County jail guard", bio = "Worked the night shift at the county lockup. Knows how to put a man on the floor and keep him there."},
	{id = &"bo", name = "Bo Pruitt", callsign = "Mule", rarity = Rarity.COMMON, woman = false, look = "op_b", skin = 0,
		position = P.BREACHER, lean = {strength = 10, mobility = -6},
		background = "Bar bouncer", bio = "Big, calm, and used to being the wall at the door. Has kicked in exactly one door before, his own."},
	{id = &"kenji", name = "Kenji Sato", callsign = "Tag", rarity = Rarity.COMMON, woman = false, look = "op_a", skin = 1,
		position = P.POINT, lean = {reflexes = 8, composure = -6},
		background = "Airsoft champion", bio = "Regional airsoft champion three years running. Fast hands, but nobody has ever shot back at him for real."},
	{id = &"rhonda", name = "Rhonda Mayes", callsign = "Doc", rarity = Rarity.COMMON, woman = true, look = "op_a", skin = 3,
		position = P.MEDIC, lean = {composure = 6, strength = -4},
		background = "ER orderly", bio = "Spent six years in a county ER. Steady around blood, new to everything else."},
	{id = &"wade", name = "Wade Colter", callsign = "Buck", rarity = Rarity.COMMON, woman = false, look = "op_b", skin = 1,
		position = P.MARKSMAN, lean = {aim = 9, tactics = -5},
		background = "Hunting guide", bio = "Grew up guiding elk hunts. A patient shot at long range; rooms and doors are new to him."},
	{id = &"lou", name = "Louis Ferraro", callsign = "Repo", rarity = Rarity.COMMON, woman = false, look = "op_a", skin = 0,
		position = P.BREACHER, lean = {cardio = 6, tactics = 3, aim = -5},
		background = "Repo man", bio = "Took back cars for a living. Good at getting in places people don't want him in, and at leaving fast."},
	{id = &"jess", name = "Jessie Rowe", callsign = "Spark", rarity = Rarity.COMMON, woman = true, look = "op_b", skin = 0,
		position = P.RIFLEMAN, lean = {cardio = 8, composure = 4, aim = -4},
		background = "Volunteer firefighter", bio = "Volunteer firefighter in a town of nine hundred. Used to going into buildings everyone else is leaving."},
	{id = &"marcus", name = "Marcus Bell", callsign = "Gym", rarity = Rarity.COMMON, woman = false, look = "op_a", skin = 4,
		position = P.POINT, lean = {strength = 6, mobility = 6, tactics = -6},
		background = "Personal trainer", bio = "In the best shape of anyone who applies. Watches a lot of training videos online."},
	{id = &"ana", name = "Ana Petrov", callsign = "Ranger", rarity = Rarity.COMMON, woman = true, look = "op_a", skin = 0,
		position = P.MARKSMAN, lean = {aim = 6, cardio = 4, grappling = -5},
		background = "Park ranger", bio = "State park ranger, mostly writing tickets for campfires. Qualifies expert with a rifle every year."},

	# --- Uncommon: police patrol and ordinary military service.
	{id = &"greg", name = "Greg Halvorsen", callsign = "Beat", rarity = Rarity.UNCOMMON, woman = false, look = "op_b", skin = 0,
		position = P.RIFLEMAN, lean = {composure = 6, tactics = 4},
		background = "City patrol officer", bio = "Twelve years on patrol in a mid-sized city. Has cleared houses on alarm calls more times than he can count."},
	{id = &"dee", name = "Deanna Brooks", callsign = "Deputy", rarity = Rarity.UNCOMMON, woman = true, look = "op_b", skin = 3,
		position = P.POINT, lean = {reflexes = 5, composure = 5},
		background = "County sheriff's deputy", bio = "Rural deputy who often worked alone, forty minutes from backup. Careful, and quick when it counts."},
	{id = &"ray_s", name = "Raymond Soto", callsign = "Grunt", rarity = Rarity.UNCOMMON, woman = false, look = "op_a", skin = 2,
		position = P.RIFLEMAN, lean = {cardio = 6, aim = 4, grappling = -3},
		background = "Marine infantry, one enlistment", bio = "Four years in the Marines, one deployment. Did his time and got out, then missed it."},
	{id = &"carla", name = "Carla Nguyen", callsign = "Picket", rarity = Rarity.UNCOMMON, woman = true, look = "op_a", skin = 1,
		position = P.BREACHER, lean = {tactics = 6, strength = 3},
		background = "National Guard military police", bio = "Guard MP who did base security overseas. Good with procedure, checkpoints and people who won't cooperate."},
	{id = &"tyrell", name = "Tyrell Hayes", callsign = "Bounty", rarity = Rarity.UNCOMMON, woman = false, look = "op_b", skin = 4,
		position = P.POINT, lean = {grappling = 7, cardio = 5, tactics = -3},
		background = "Bail enforcement agent", bio = "Brought in skips for a bail bondsman for six years. Has chased more people through backyards than anyone here."},
	{id = &"sam", name = "Samuel Okafor", callsign = "Block", rarity = Rarity.UNCOMMON, woman = false, look = "op_a", skin = 4,
		position = P.BREACHER, lean = {strength = 7, composure = 4, mobility = -3},
		background = "Corrections tactical team", bio = "On the prison's cell extraction team. Knows how to go through a door into someone who wants a fight."},
	{id = &"holly", name = "Holly Brandt", callsign = "Medic", rarity = Rarity.UNCOMMON, woman = true, look = "op_b", skin = 0,
		position = P.MEDIC, lean = {composure = 7, tactics = 3},
		background = "Army combat medic, one tour", bio = "Did a tour as an Army medic, then paramedic work back home. Has treated gunshot wounds under fire."},
	{id = &"eli", name = "Elijah Strand", callsign = "Scope", rarity = Rarity.UNCOMMON, woman = false, look = "op_b", skin = 1,
		position = P.MARKSMAN, lean = {aim = 8, reflexes = -3},
		background = "Police department sniper", bio = "Part-time sniper on a small department's team. Lots of range time, a few real call-outs."},

	# --- Rare: full-time police tactical teams and experienced soldiers.
	{id = &"mike", name = "Mike Dunleavy", callsign = "Ram", rarity = Rarity.RARE, woman = false, look = "op_a", skin = 0,
		position = P.BREACHER, lean = {strength = 8, tactics = 4},
		background = "Big-city SWAT breacher", bio = "Nine years on a big-city SWAT team, most of them carrying the ram. Has opened every kind of door there is."},
	{id = &"rosa", name = "Rosa Delgado", callsign = "Vector", rarity = Rarity.RARE, woman = true, look = "op_a", skin = 2,
		position = P.POINT, lean = {reflexes = 6, mobility = 5},
		background = "State police tactical team", bio = "Point on a state police tactical team for six years. Fast through a door and fast to read the room."},
	{id = &"hank", name = "Hank Lindqvist", callsign = "Sarge", rarity = Rarity.RARE, woman = false, look = "op_b", skin = 0,
		position = P.RIFLEMAN, lean = {composure = 7, tactics = 5},
		background = "Army infantry sergeant, three deployments", bio = "Squad leader through three combat deployments. Calm on the radio when everything is going wrong."},
	{id = &"imani", name = "Imani Cole", callsign = "Shepherd", rarity = Rarity.RARE, woman = true, look = "op_b", skin = 4,
		position = P.MEDIC, lean = {composure = 6, cardio = 4},
		background = "Flight paramedic, former Army medic", bio = "Army medic turned flight paramedic. Works fast, talks calm, and has kept people alive in the back of a helicopter."},
	{id = &"diego", name = "Diego Ramos", callsign = "Line", rarity = Rarity.RARE, woman = false, look = "op_a", skin = 2,
		position = P.MARKSMAN, lean = {aim = 7, composure = 4},
		background = "Border patrol tactical unit", bio = "Served on the border patrol's tactical unit. Long nights on overwatch in rough country."},
	{id = &"nate", name = "Nathan Pike", callsign = "Shadow", rarity = Rarity.RARE, woman = false, look = "op_b", skin = 1,
		position = P.POINT, lean = {tactics = 6, reflexes = 4},
		background = "Executive protection specialist", bio = "Ex-cop who spent years protecting executives abroad. Always knows where the exits are and who is watching."},

	# --- Epic: special operations and federal tactical teams.
	{id = &"cole", name = "Cole Whitaker", callsign = "Raider", rarity = Rarity.EPIC, woman = false, look = "op_a", skin = 1,
		position = P.POINT, lean = {reflexes = 6, aim = 5},
		background = "Marine special operations", bio = "Spent eight years in Marine special operations. Has done hundreds of real night raids and it shows in how quiet he is."},
	{id = &"vera", name = "Vera Lund", callsign = "Glass", rarity = Rarity.EPIC, woman = true, look = "op_b", skin = 0,
		position = P.MARKSMAN, lean = {aim = 8, composure = 5},
		background = "Federal hostage rescue team sniper", bio = "Sniper on the bureau's hostage rescue team. Has taken the shot nobody else would, twice."},
	{id = &"andre", name = "Andre Mbeki", callsign = "Saint", rarity = Rarity.EPIC, woman = false, look = "op_b", skin = 3,
		position = P.MEDIC, lean = {composure = 6, tactics = 5},
		background = "Army Special Forces medic", bio = "Special Forces medical sergeant. Trained to keep a team alive for days with what he carries, and to fight while doing it."},
	{id = &"jo", name = "Joanna Reyes", callsign = "Hammer", rarity = Rarity.EPIC, woman = true, look = "op_a", skin = 2,
		position = P.BREACHER, lean = {strength = 6, tactics = 6},
		background = "Army Ranger, assault breacher", bio = "One of the first women through Ranger selection, then years as an assault breacher. Explosives, tools, shotguns: all of it."},

	# --- Legendary: the very top.
	{id = &"walker", name = "Tom Walker", callsign = "Ghost", rarity = Rarity.LEGENDARY, woman = false, look = "op_a", skin = 0,
		position = P.POINT, lean = {tactics = 8, reflexes = 6},
		background = "Former Tier 1 assaulter", bio = "Fourteen years in the army's special missions unit, the one nobody names. Has led more doors than anyone alive and doesn't talk about any of them."},
	{id = &"mara", name = "Mara Kovac", callsign = "Ivory", rarity = Rarity.LEGENDARY, woman = true, look = "op_b", skin = 1,
		position = P.MARKSMAN, lean = {aim = 9, composure = 7},
		background = "Former NIA paramilitary officer", bio = "Ran operations for the NIA's paramilitary branch in places that don't make the news. John knows her name, and that's all he'll say."},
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
