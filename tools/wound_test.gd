extends SceneTree
## Rolls many hits on green and tough people and checks that where they're hit,
## and how tough they are, matters the way it should.
##   godot4 --headless -s tools/wound_test.gd

const ROLLS := 4000
const ZONES := {1: "chest", 2: "arm", 3: "leg"}

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var wounds = load("res://scripts/ai/wounds.gd")
	var rates := {}
	# Plates on every chest hit (full coverage), against a pistol round.
	var plates = load("res://resources/items/plate_carrier.tres").duplicate()
	plates.coverage = 1.0
	var bare = load("res://scripts/data/loadout.gd").new()
	var plated = load("res://scripts/data/loadout.gd").new()
	plated.armor = plates
	for profile in [["green", 25, 1, 0], ["average", 50, 3, 5], ["tough", 85, 8, 30]]:
		var data = load("res://scripts/data/operator_data.gd").new()
		data.composure = profile[1]
		data.level = profile[2]
		data.missions = profile[3]
		for zone in ZONES:
			for armored in [false, true]:
				var struck: Dictionary = wounds.strike(46.0, zone, plated if armored else bare, 0)
				var taken: float = struck.taken
				var freaked := 0
				var reeled := 0
				for i in ROLLS:
					var w = wounds.new()
					if w.add(zone, taken, data, false, 0.0, struck.stopped, struck.force):
						if w.freaked:
							freaked += 1
						elif w.is_reeling() and not w.is_down():
							reeled += 1
				var key := "%s %s%s" % [profile[0], ZONES[zone], " plates" if armored else ""]
				rates[key] = [float(freaked) / ROLLS, float(reeled) / ROLLS, taken]
				print("%-22s damage %4.1f  freaks out %4.1f%%  reels %4.1f%%" % [key, taken, 100.0 * freaked / ROLLS, 100.0 * reeled / ROLLS])
	_expect(rates["green chest"][0] > rates["tough chest"][0] * 2.0, "green people freak out more")
	_expect(rates["average leg"][1] > rates["average arm"][1] * 2.0, "legs make people reel more than arms")
	_expect(rates["average chest plates"][2] < rates["average chest"][2] * 0.5, "plates protect the chest")
	_expect(rates["average chest plates"][0] < rates["average chest"][0] and rates["average chest plates"][0] > rates["average chest"][0] * 0.65 \
			and rates["average chest plates"][1] > rates["average chest"][1] * 0.65,
			"and take a little of the blow: plates keep him alive more than in the fight")
	_expect(is_equal_approx(rates["average leg plates"][2], rates["average leg"][2]), "plates don't protect legs")
	_expect(wounds.strike(27.0, 0, plated, 0).taken >= 100.0, "a headshot kills (no helmet)")
	var hurt = wounds.new()
	hurt.legs = 1
	_expect(hurt.pace() < 0.7 and hurt.aim(true) == 1.0, "a leg costs pace, not aim")
	hurt = wounds.new()
	hurt.arms = 1
	_expect(hurt.pace() == 1.0 and hurt.aim(true) < hurt.aim(false), "an arm costs aim, less with a pistol")
	print("WOUND TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
