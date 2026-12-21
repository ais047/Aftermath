class_name Progression
## How the company grows: reputation earns promotion through the tiers, from
## a small-town local contractor to a Tier 1 contractor. Each tier relocates
## the company, raises the
## roster cap, unlocks equipment and opens bigger contracts. There is no end:
## Tier 1 is the top, and the unit keeps taking contracts there.

const TIERS := [
	{
		name = "Local Contractor",
		location = "Ashford, a small town",
		reputation = 0,
		roster_cap = 6,
		unlocks = [&"pistol", &"soft_armor", &"flashbang", &"lockpick", &"haligan", &"medkit"],
	},
	{
		name = "County-Licensed Contractor",
		location = "Harlow County seat",
		reputation = 100,
		roster_cap = 8,
		unlocks = [&"carbine", &"radio", &"suppressor", &"ballistic_helmet"],
	},
	{
		name = "State-Certified Contractor",
		location = "The state capital",
		reputation = 300,
		roster_cap = 10,
		unlocks = [&"plate_carrier", &"breaching_charge"],
	},
	{
		name = "Federal Contractor",
		location = "The federal capital",
		reputation = 700,
		roster_cap = 12,
		unlocks = [],
	},
	{
		name = "Tier 1 Contractor",
		location = "An undisclosed location",
		reputation = 1500,
		roster_cap = 16,
		unlocks = [],
	},
]

const KIA_PENALTY := 8
const INJURY_PENALTY := 2
## Extra share of the reward for a success with no one hurt.
const CLEAN_BONUS := 0.25


static func tier_info(tier: int) -> Dictionary:
	return TIERS[clampi(tier, 0, TIERS.size() - 1)]


## The highest tier in the game for now (Chapters.LAST).
static func max_tier() -> int:
	return Chapters.LIST[Chapters.LAST].top_tier


static func tier_for_reputation(reputation: int) -> int:
	var tier := 0
	for i in TIERS.size():
		if reputation >= TIERS[i].reputation:
			tier = i
	return mini(tier, max_tier())


## Reputation needed for the next tier, or -1 at the top.
static func next_threshold(tier: int) -> int:
	return TIERS[tier + 1].reputation if tier < max_tier() else -1


static func mission_reputation(contract: ContractData, success: bool, killed: int, injured: int) -> int:
	var reward := contract.reputation_reward
	var change := reward if success else -reward / 2
	if success and killed == 0 and injured == 0:
		change += roundi(reward * CLEAN_BONUS)
	change -= killed * KIA_PENALTY + injured * INJURY_PENALTY
	return change


## How well one mission went, 0–100, for the contract's performance score.
## A flawless success is 100; a failure still scores a little if no one died.
static func mission_performance(success: bool, deployed: int, killed: int, injured: int) -> int:
	var score := 100.0 if success else 25.0
	if deployed > 0:
		score -= 60.0 * killed / deployed
		score -= 15.0 * injured / deployed
	return clampi(roundi(score), 0, 100)


static func performance_label(performance: int) -> String:
	if performance >= 85:
		return "Outstanding"
	if performance >= 70:
		return "Good"
	if performance >= 50:
		return "Adequate"
	if performance >= 30:
		return "Poor"
	return "Unacceptable"


## Better-known units attract better recruits.
static func recruit_quality(rng: RandomNumberGenerator, tier: int) -> float:
	return clampf(rng.randf_range(0.0, 0.35) + tier * 0.15, 0.0, 1.0)
