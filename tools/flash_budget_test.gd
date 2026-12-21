extends SceneTree
## Whether a team spends a flashbang on a room (CqbCoordinator.flash_worth):
## plenty of them, one left, someone known to be in there, everyone already
## found, a rookie team, a loud raid.
##   godot4 --headless --fixed-fps 60 -s tools/flash_budget_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	# Frozen where they are, but still out there to be found.
	for hostile in mission.hostiles:
		hostile.process_mode = Node.PROCESS_MODE_DISABLED
	var cqb = mission.cqb
	var doorway = mission.get_node("Level/Doorways/Yard")
	var room = mission.get_node("Level/Rooms/Twinbedroom")
	var entry = load("res://scripts/ai/cqb/room_entry.gd").new()
	entry.doorway = doorway
	entry.room = room
	entry.members.assign(mission.operators.slice(0, 4))
	print("rooms unchecked %d, hostiles unaccounted %d of %d" % [cqb._rooms_unchecked(), cqb._unaccounted_hostiles(), mission.hostiles.size()])

	_kit(mission, 80, 3)
	_expect(cqb.flash_worth(entry), "pros with plenty of bangs use one")
	_kit(mission, 80, 0)
	mission.operators[0].loadout.utility.append(load("res://resources/items/flashbang.tres"))
	_expect(not cqb.flash_worth(entry), "pros down to their last one keep it for a room that needs it")
	cqb.notice_noise()
	print("  loud: worth %s" % cqb.flash_worth(entry))
	cqb._last_noise = -1000.0
	_kit(mission, 20, 0)
	mission.operators[0].loadout.utility.append(load("res://resources/items/flashbang.tres"))
	_expect(cqb.flash_worth(entry), "rookies bang every door while they have one")

	# Someone heard in the room.
	_kit(mission, 80, 0)
	mission.operators[0].loadout.utility.append(load("res://resources/items/flashbang.tres"))
	var inside: Vector3 = room.center()
	mission.operators[1].perception.report_contact(mission.hostiles[0], inside)
	_expect(cqb.knows_occupied(room), "a hostile heard in there puts him in the room")
	_expect(cqb.flash_worth(entry), "and the last bang goes on him")
	mission.operators[1].perception.forget(mission.hostiles[0])

	# Everyone found, somewhere else.
	_kit(mission, 80, 3)
	var away: Vector3 = mission.operators[0].global_position + Vector3(0, 0, -30)
	for hostile in mission.hostiles:
		mission.operators[2].perception.report_contact(hostile, away)
	_expect(cqb._unaccounted_hostiles() == 0, "every hostile located")
	_expect(not cqb.flash_worth(entry), "pros don't bang a room once they know where everyone is")
	_kit(mission, 20, 3)
	_expect(cqb.flash_worth(entry), "rookies still do")

	print("FLASH BUDGET TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## Every operator's Tactics, and `bangs` flashbangs each.
func _kit(mission, tactics: int, bangs: int) -> void:
	for member in mission.operators:
		member.data.tactics = tactics
		member.loadout.utility = member.loadout.utility.filter(func(item): return item.kind != UtilityData.Kind.FLASHBANG)
		for i in bangs:
			member.loadout.utility.append(load("res://resources/items/flashbang.tres"))


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
