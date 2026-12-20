class_name Chapters
## Story mode: the campaign's chapters. Each opens when the company reaches
## a point in its rise and plays a short story scene at the base. Chapter 0
## is the school prologue, and chapter 1 opens with the company itself (its
## scene is the base walkthrough). After chapter 5 the open-ended contract
## loop carries on. See docs/GAME_DESIGN.md, Story mode.

## The last chapter in the game for now. Later contracts (ContractData.chapter),
## promotions and scenes stay out until this goes up; the open-ended loop
## carries on with the contracts there are.
const LAST := 2

## `top_tier` is the highest standing the company can reach in the chapter.
const LIST: Array[Dictionary] = [
	{title = "The School", work = "Ashford Elementary", top_tier = 0},
	{title = "Bounty Hunting", work = "Fugitive recovery", top_tier = 0},
	{title = "Raids with the Locals", work = "Raids with the county sheriff's office", top_tier = 1},
	{title = "State Recognition", work = "State contracts", top_tier = 2},
	{title = "Federal Money", work = "Federal counter-terrorism", top_tier = 3},
	{title = "Black Ops", work = "Tier 1 operations", top_tier = 4},
]


## The latest chapter the campaign has reached.
static func reached(state: Node) -> int:
	return mini(_reached(state), LAST)


static func _reached(state: Node) -> int:
	var tier: int = state.tier
	if tier >= 4:
		return 5
	if tier >= 3:
		return 4
	if tier >= 2:
		return 3
	if state.contracts_completed >= 1:
		return 2
	if state.company_named:
		return 1
	return 0


static func title(index: int) -> String:
	return "Chapter %d: %s" % [index, LIST[index].title]


## The story scene that opens a chapter (chapters 2 onward; 0 and 1 have
## their own flows).
static func intro(index: int) -> Array:
	match index:
		2:
			return StoryText.CHAPTER_2
		3:
			return StoryText.CHAPTER_3
		4:
			return StoryText.CHAPTER_4
		5:
			return StoryText.CHAPTER_5
	return []
