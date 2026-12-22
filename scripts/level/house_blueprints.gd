class_name HouseBlueprints
## Floor plans for generated houses (HouseGenerator), by size. Each is a real
## kind of house drawn as a slicing tree: the footprint is cut in two, again
## and again, and the leaves are the rooms. Proportions are rolled within the
## ranges, so the same plan comes out different every time while rooms stay
## where they'd be in a real house: living room at the front door, kitchen
## with the back door, bedrooms off a hall, the en-suite through the main
## bedroom.
##
## Game scale, like the hand-made houses (resources/buildings): halls about
## 3 m wide, doors 1.6 m, so two men and the AI's stacks fit.
##
## A plan: name, w and d (footprint ranges in metres, x across, z deep; the
## front is +z, where the squad comes from), tree, links and exits.
## - tree node: a leaf {id, room (kind; "" is outside, for L shapes), name}
##   or a cut {cut = "x" or "z", one of at (share of the extent), m (metres
##   from the a side) or mb (metres from the b side), a, b}. a is west (x) or
##   back (z).
## - links: [id, id, "door" or "open"]: how the rooms connect. A pair that
##   doesn't share enough wall makes the generator roll again.
## - exits: [id, "front" | "back" | "side"]: outside doors. The first is the
##   front door, where the squad lines up.

enum Size { SMALL, MEDIUM, LARGE }

const SIZE_NAMES: Array[String] = ["Small", "Medium", "Large"]

const HALL_M := [2.6, 3.0]

const SMALL: Array[Dictionary] = [
	{
		name = "Shotgun house", w = [9.5, 10.5], d = [19.0, 22.0],
		tree = {cut = "z", at = [0.30, 0.36],
			a = {cut = "x", at = [0.56, 0.62],
				a = {id = "bed", room = "bedroom", name = "Bedroom"},
				b = {id = "bath", room = "bathroom", name = "Bathroom"}},
			b = {cut = "z", at = [0.40, 0.48],
				a = {id = "kitchen", room = "kitchen", name = "Kitchen"},
				b = {id = "living", room = "living", name = "Living room"}}},
		links = [["living", "kitchen", "open"], ["kitchen", "bed", "door"], ["kitchen", "bath", "door"]],
		exits = [["living", "front"], ["kitchen", "side"]],
	},
	{
		name = "Two-bed bungalow", w = [15.0, 17.0], d = [14.0, 15.5],
		tree = {cut = "z", at = [0.40, 0.46],
			a = {cut = "x", at = [0.36, 0.42],
				a = {id = "bed1", room = "bedroom", name = "Bedroom 1"},
				b = {cut = "x", at = [0.36, 0.42],
					a = {id = "bath", room = "bathroom", name = "Bathroom"},
					b = {id = "bed2", room = "bedroom", name = "Bedroom 2"}}},
			b = {cut = "z", m = HALL_M,
				a = {id = "hall", room = "hall", name = "Hall"},
				b = {cut = "x", at = [0.55, 0.62],
					a = {id = "living", room = "living", name = "Living room"},
					b = {id = "kitchen", room = "kitchen", name = "Kitchen"}}}},
		links = [["living", "hall", "open"], ["living", "kitchen", "open"], ["hall", "bed1", "door"],
			["hall", "bath", "door"], ["hall", "bed2", "door"]],
		exits = [["living", "front"], ["kitchen", "side"]],
	},
	{
		name = "Garden flat", w = [13.0, 14.5], d = [13.0, 14.5],
		tree = {cut = "x", at = [0.56, 0.62],
			a = {cut = "z", at = [0.42, 0.50],
				a = {id = "kitchen", room = "kitchen", name = "Kitchen"},
				b = {id = "living", room = "living", name = "Living room"}},
			b = {cut = "z", at = [0.38, 0.44],
				a = {id = "bath", room = "bathroom", name = "Bathroom"},
				b = {id = "bed", room = "bedroom", name = "Bedroom"}}},
		links = [["living", "kitchen", "open"], ["living", "bed", "door"], ["bed", "bath", "door"]],
		exits = [["living", "front"], ["kitchen", "back"]],
	},
]

const MEDIUM: Array[Dictionary] = [
	{
		name = "Ranch", w = [19.0, 22.0], d = [14.0, 16.0],
		tree = {cut = "x", at = [0.42, 0.48],
			a = {cut = "z", at = [0.50, 0.56],
				a = {id = "kitchen", room = "kitchen", name = "Kitchen"},
				b = {id = "living", room = "living", name = "Living room"}},
			b = {cut = "x", m = HALL_M,
				a = {id = "hall", room = "hall", name = "Hall"},
				b = {cut = "z", at = [0.36, 0.42],
					a = {id = "bed1", room = "bedroom", name = "Main bedroom"},
					b = {cut = "z", at = [0.40, 0.48],
						a = {id = "bath", room = "bathroom", name = "Bathroom"},
						b = {id = "bed2", room = "bedroom", name = "Bedroom 2"}}}}},
		links = [["living", "kitchen", "open"], ["living", "hall", "open"], ["kitchen", "hall", "door"],
			["hall", "bed1", "door"], ["hall", "bath", "door"], ["hall", "bed2", "door"]],
		exits = [["living", "front"], ["kitchen", "back"]],
	},
	{
		name = "Three-bed bungalow", w = [21.0, 24.0], d = [14.0, 16.0],
		tree = {cut = "z", at = [0.40, 0.46],
			a = {cut = "x", at = [0.28, 0.32],
				a = {id = "bed1", room = "bedroom", name = "Main bedroom"},
				b = {cut = "x", at = [0.30, 0.36],
					a = {id = "bath", room = "bathroom", name = "Bathroom"},
					b = {cut = "x", at = [0.46, 0.54],
						a = {id = "bed2", room = "bedroom", name = "Bedroom 2"},
						b = {id = "bed3", room = "bedroom", name = "Bedroom 3"}}}},
			b = {cut = "z", m = HALL_M,
				a = {id = "hall", room = "hall", name = "Hall"},
				b = {cut = "x", at = [0.38, 0.44],
					a = {id = "living", room = "living", name = "Living room"},
					b = {cut = "x", at = [0.42, 0.50],
						a = {id = "dining", room = "dining", name = "Dining room"},
						b = {id = "kitchen", room = "kitchen", name = "Kitchen"}}}}},
		links = [["living", "hall", "open"], ["living", "dining", "open"], ["dining", "kitchen", "open"],
			["kitchen", "hall", "door"], ["hall", "bed1", "door"], ["hall", "bath", "door"],
			["hall", "bed2", "door"], ["hall", "bed3", "door"]],
		exits = [["living", "front"], ["kitchen", "side"]],
	},
	{
		name = "L-shaped ranch", w = [19.0, 22.0], d = [16.0, 18.0],
		tree = {cut = "x", at = [0.50, 0.56],
			a = {cut = "z", at = [0.28, 0.34],
				a = {id = "yard", room = "", name = ""},
				b = {cut = "z", at = [0.45, 0.52],
					a = {id = "kitchen", room = "kitchen", name = "Kitchen"},
					b = {id = "living", room = "living", name = "Living room"}}},
			b = {cut = "x", m = HALL_M,
				a = {id = "hall", room = "hall", name = "Hall"},
				b = {cut = "z", at = [0.34, 0.40],
					a = {id = "bed1", room = "bedroom", name = "Main bedroom"},
					b = {cut = "z", at = [0.38, 0.46],
						a = {id = "bath", room = "bathroom", name = "Bathroom"},
						b = {id = "bed2", room = "bedroom", name = "Bedroom 2"}}}}},
		links = [["living", "kitchen", "open"], ["living", "hall", "open"], ["kitchen", "hall", "door"],
			["hall", "bed1", "door"], ["hall", "bath", "door"], ["hall", "bed2", "door"]],
		exits = [["living", "front"], ["kitchen", "back"]],
	},
]

const LARGE: Array[Dictionary] = [
	{
		name = "Family home", w = [26.0, 29.0], d = [18.0, 20.0],
		tree = {cut = "z", at = [0.44, 0.50],
			a = {cut = "x", at = [0.28, 0.32],
				a = {id = "bed1", room = "bedroom", name = "Main bedroom"},
				b = {cut = "x", at = [0.16, 0.20],
					a = {id = "ensuite", room = "bathroom", name = "Main bath"},
					b = {cut = "x", at = [0.20, 0.24],
						a = {id = "bath", room = "bathroom", name = "Bathroom"},
						b = {cut = "x", at = [0.46, 0.54],
							a = {id = "bed2", room = "bedroom", name = "Bedroom 2"},
							b = {id = "bed3", room = "bedroom", name = "Bedroom 3"}}}}},
			b = {cut = "z", m = [2.8, 3.2],
				a = {id = "hall", room = "hall", name = "Hall"},
				b = {cut = "x", at = [0.34, 0.40],
					a = {id = "living", room = "living", name = "Living room"},
					b = {cut = "x", at = [0.34, 0.40],
						a = {id = "dining", room = "dining", name = "Dining room"},
						b = {cut = "x", at = [0.58, 0.66],
							a = {id = "kitchen", room = "kitchen", name = "Kitchen"},
							b = {id = "laundry", room = "laundry", name = "Laundry"}}}}}},
		links = [["living", "hall", "open"], ["living", "dining", "open"], ["dining", "kitchen", "open"],
			["kitchen", "laundry", "door"], ["kitchen", "hall", "door"], ["hall", "bed1", "door"],
			["bed1", "ensuite", "door"], ["hall", "bath", "door"], ["hall", "bed2", "door"], ["hall", "bed3", "door"]],
		exits = [["living", "front"], ["laundry", "side"]],
	},
	{
		name = "Ranch with garage", w = [28.0, 31.0], d = [16.0, 18.0],
		tree = {cut = "x", at = [0.24, 0.27],
			a = {cut = "z", at = [0.36, 0.44],
				a = {id = "laundry", room = "laundry", name = "Laundry"},
				b = {id = "garage", room = "garage", name = "Garage"}},
			b = {cut = "x", at = [0.42, 0.48],
				a = {cut = "z", at = [0.48, 0.55],
					a = {id = "kitchen", room = "kitchen", name = "Kitchen"},
					b = {id = "living", room = "living", name = "Living room"}},
				b = {cut = "x", m = HALL_M,
					a = {id = "hall", room = "hall", name = "Hall"},
					b = {cut = "z", at = [0.34, 0.40],
						a = {id = "bed1", room = "bedroom", name = "Main bedroom"},
						b = {cut = "z", at = [0.36, 0.44],
							a = {id = "bath", room = "bathroom", name = "Bathroom"},
							b = {id = "bed2", room = "bedroom", name = "Bedroom 2"}}}}}},
		links = [["garage", "laundry", "door"], ["laundry", "kitchen", "door"], ["kitchen", "living", "open"],
			["living", "hall", "open"], ["kitchen", "hall", "door"], ["hall", "bed1", "door"],
			["hall", "bath", "door"], ["hall", "bed2", "door"]],
		exits = [["living", "front"], ["kitchen", "back"], ["garage", "front"]],
	},
	{
		name = "Four-bed split plan", w = [30.0, 33.0], d = [19.0, 21.0],
		tree = {cut = "x", at = [0.32, 0.36],
			a = {cut = "x", mb = HALL_M,
				a = {cut = "z", at = [0.42, 0.48],
					a = {id = "bed1", room = "bedroom", name = "Main bedroom"},
					b = {cut = "z", at = [0.38, 0.46],
						a = {id = "ensuite", room = "bathroom", name = "Main bath"},
						b = {id = "bed4", room = "bedroom", name = "Bedroom 4"}}},
				b = {id = "hallw", room = "hall", name = "West hall"}},
			b = {cut = "x", at = [0.52, 0.58],
				a = {cut = "z", at = [0.42, 0.48],
					a = {cut = "x", at = [0.52, 0.60],
						a = {id = "kitchen", room = "kitchen", name = "Kitchen"},
						b = {id = "dining", room = "dining", name = "Dining room"}},
					b = {id = "living", room = "living", name = "Family room"}},
				b = {cut = "x", m = HALL_M,
					a = {id = "halle", room = "hall", name = "East hall"},
					b = {cut = "z", at = [0.36, 0.42],
						a = {id = "bed2", room = "bedroom", name = "Bedroom 2"},
						b = {cut = "z", at = [0.40, 0.48],
							a = {id = "bath", room = "bathroom", name = "Bathroom"},
							b = {id = "bed3", room = "bedroom", name = "Bedroom 3"}}}}}},
		links = [["living", "hallw", "open"], ["living", "halle", "open"], ["living", "dining", "open"],
			["kitchen", "dining", "open"], ["kitchen", "hallw", "door"], ["dining", "halle", "door"],
			["hallw", "bed1", "door"], ["bed1", "ensuite", "door"], ["hallw", "bed4", "door"],
			["halle", "bed2", "door"], ["halle", "bath", "door"], ["halle", "bed3", "door"]],
		exits = [["living", "front"], ["kitchen", "back"]],
	},
]


static func of_size(size: int) -> Array[Dictionary]:
	match size:
		Size.SMALL:
			return SMALL
		Size.LARGE:
			return LARGE
	return MEDIUM
