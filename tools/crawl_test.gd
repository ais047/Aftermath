extends SceneTree
## Hands-on animations driven by the AI:
## - A man shot through the hip (can't stand) crawls to his teammate when
##   nobody's in sight, no faster than a crawl, and sits by him (CrawlAction).
## - Cuffing a surrendered man: the cuffer's hands go to the man's wrists
##   (UnitModel.work_at) and the man's hands come down behind his back
##   (UnitModel.being_cuffed) before he's in custody.
##
##   godot4 --headless --fixed-fps 60 -s tools/crawl_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	paused = false
	var hurt = mission.operators[0]
	var mate = mission.operators[1]
	for op in mission.operators.slice(2):
		op.set_dormant(true)
	for team in mission.coordinator.teams.duplicate():
		mission.coordinator.ungroup(team.members.duplicate())
	for hostile in mission.hostiles:
		hostile.set_dormant(true)
	await _crawl(mission, hurt, mate)
	await _cuffing(mission, mate)
	print("CRAWL TEST ", "WRONG" if _failed else "OK")
	quit(1 if _failed else 0)


func _crawl(mission: Node, hurt: Node, mate: Node) -> void:
	# The mate stands still where he is; the hurt man is put a few metres off.
	mate.process_mode = Node.PROCESS_MODE_DISABLED
	var map: RID = mission.get_world_3d().navigation_map
	var start := Vector3.INF
	for angle in 16:
		var want: Vector3 = mate.global_position + Vector3(6.0, 0.0, 0.0).rotated(Vector3.UP, angle * TAU / 16.0)
		var spot := NavigationServer3D.map_get_closest_point(map, want)
		var path := NavigationServer3D.map_get_path(map, spot, mate.global_position, true)
		var length := 0.0
		for i in range(1, path.size()):
			length += path[i - 1].distance_to(path[i])
		if want.distance_to(spot) < 0.3 and length < 8.0:
			start = spot
			break
	_expect(start != Vector3.INF, "found a spot 6 m from the mate")
	if start == Vector3.INF:
		return
	hurt.global_position = start
	hurt.wounds.hips = 1
	hurt.wounds.winded = 0.0
	hurt.health = hurt.max_health
	var crawled := false
	var fastest := 0.0
	var gap: float = Vector3(hurt.global_position - mate.global_position).length()
	for frame in 60 * 40:
		await physics_frame
		crawled = crawled or hurt.model.pose == hurt.model.Pose.CRAWL
		fastest = maxf(fastest, Vector2(hurt.get_real_velocity().x, hurt.get_real_velocity().z).length())
		gap = Vector2(hurt.global_position.x - mate.global_position.x, hurt.global_position.z - mate.global_position.z).length()
		if crawled and not hurt.crawling:
			break
	print("crawl: %.1f m from his mate, fastest %.2f m/s (crawl %.2f), crawled %s, now \"%s\"" % [gap, fastest, hurt.crawl_speed(), crawled, hurt.brain.current_label()])
	_expect(crawled, "he crawled (pose CRAWL)")
	_expect(gap < 1.6, "he got to his mate")
	_expect(fastest < hurt.CRAWL_FAST + 0.15, "no faster than a crawl")
	_expect(not hurt.crawling and hurt.model.pose != hurt.model.Pose.CRAWL, "sitting by him afterwards, not crawling")
	mate.process_mode = Node.PROCESS_MODE_INHERIT


func _cuffing(mission: Node, cuffer: Node) -> void:
	var suspect = mission.hostiles[0]
	suspect.set_dormant(false)
	var map: RID = mission.get_world_3d().navigation_map
	suspect.global_position = NavigationServer3D.map_get_closest_point(map, cuffer.global_position + Vector3(2.5, 0.0, 0.0))
	suspect.weapon.disarm()
	suspect.hidden_gun = null
	suspect.set_custody(suspect.Custody.SURRENDERED)
	var hands_on := false
	var brought_down := false
	var custody := false
	for frame in 60 * 30:
		await physics_frame
		hands_on = hands_on or cuffer.model.hands_at != Vector3.INF and cuffer.model.hands_at.distance_to(suspect.model.wrists()) < 0.3
		brought_down = brought_down or suspect.model.cuffed_by > 0.3
		if suspect.custody == suspect.Custody.IN_CUSTODY:
			custody = true
			break
	print("cuffing: hands on his wrists %s, his hands brought down %s, in custody %s" % [hands_on, brought_down, custody])
	_expect(custody, "he was cuffed")
	_expect(hands_on, "the cuffer's hands went to his wrists")
	_expect(brought_down, "his hands came down behind his back first")
	paused = false
	for frame in 30:
		await physics_frame
	_expect(cuffer.model.hands_at == Vector3.INF, "hands free again afterwards")


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
	print("%s %s" % ["ok   " if ok else "WRONG", what])
