extends SceneTree
## Recruit draws (RecruitPool, GameState.recruit): never the same person twice,
## the dead don't come back, the rarity mix follows the odds and gets better
## with standing, rarer people are better and cost more, and once the whole
## cast has been taken there's nobody left. Also how long the wounded sit out.
##   godot4 --headless -s tools/recruit_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.funds = 1000000
	# Lots of room on the roster for this.
	gs.tier = 0
	var drawn := {}
	var dupes := 0
	var count := 0
	while true:
		# Make room: the cap isn't what's being tested here.
		for op in gs.roster:
			if op.status != OperatorData.Status.KIA:
				op.status = OperatorData.Status.KIA
		var op = gs.recruit()
		if op == null:
			break
		count += 1
		if drawn.has(op.character_id):
			dupes += 1
		drawn[op.character_id] = true
	_expect(dupes == 0, "nobody drawn twice")
	_expect(count == RecruitPool.CHARACTERS.size(), "every one of the cast can be drawn (%d of %d)" % [count, RecruitPool.CHARACTERS.size()])
	_expect(gs.recruit() == null and not gs.can_hire(), "with the whole cast taken (the dead too) there's nobody left")

	# The mix by standing, over many fresh pools.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for tier in [0, 4]:
		var seen := [0, 0, 0, 0, 0]
		for i in 4000:
			var op := RecruitPool.draw(rng, tier, [])
			seen[op.rarity] += 1
		var odds := RecruitPool.odds(tier)
		var total := 0.0
		for w in odds:
			total += w
		var shares := PackedStringArray()
		var close := true
		for r in 5:
			var want: float = odds[r] / total
			var got: float = seen[r] / 4000.0
			shares.append("%s %.1f%% (odds %.1f%%)" % [RecruitPool.RARITY_NAMES[r], got * 100.0, want * 100.0])
			close = close and absf(got - want) < 0.03
		print("  tier %d: %s" % [tier, ", ".join(shares)])
		_expect(close, "tier %d draws follow the odds" % tier)
	_expect(RecruitPool.odds(4)[4] > RecruitPool.odds(0)[4] and RecruitPool.odds(4)[0] < RecruitPool.odds(0)[0], "a bigger name draws better people")

	# Rarer is better and dearer.
	var ratings := []
	var salaries := []
	for r in 5:
		var total_rating := 0
		var total_salary := 0
		var cast: Array = RecruitPool.CHARACTERS.filter(func(c): return c.rarity == r)
		for c in cast:
			var op := RecruitPool.make(c, rng)
			total_rating += op.rating()
			total_salary += op.salary()
		ratings.append(total_rating / cast.size())
		salaries.append(total_salary / cast.size())
	print("  average rating by rarity %s, salary %s" % [ratings, salaries])
	var rising := true
	for r in range(1, 5):
		rising = rising and ratings[r] > ratings[r - 1] and salaries[r] > salaries[r - 1]
	_expect(rising, "each rarity up rates higher and costs more")
	var callsigns := {}
	for c in RecruitPool.CHARACTERS:
		callsigns[c.callsign] = true
	_expect(callsigns.size() == RecruitPool.CHARACTERS.size(), "every callsign is different")

	# Wounds.
	_expect(gs.recovery_for(0.95) == 1 and gs.recovery_for(0.6, "arm") == 1 and gs.recovery_for(0.7, "leg, bleeding") == 1, "a graze, an arm or a leg is one mission out")
	_expect(gs.recovery_for(0.2) == 2 and gs.recovery_for(0.05, "leg") == 2 and gs.recovery_for(0.8, "chest") == 2 and gs.recovery_for(0.6, "hip") == 2, "really badly hurt (or a torso wound) is two")

	print("RECRUIT TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
