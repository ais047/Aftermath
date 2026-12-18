class_name Hearing
## Sound the AI can hear. Gunfire carries through walls: every enemy within
## its own hearing range learns roughly where the shooter is (a contact report,
## not sight), and the mission can show an alert.


static func gunfire(source: Unit) -> void:
	for node in source.get_tree().get_nodes_in_group(&"units"):
		var listener := node as Unit
		if listener == null or listener == source or not listener.is_enemy(source):
			continue
		if listener.global_position.distance_to(source.global_position) <= listener.perception.hearing_range:
			listener.perception.report_contact(source, source.global_position)
	Events.gunfire.emit(source)


## A loud noise that isn't gunfire (a breach, a flashbang): enemies within
## `range` learn roughly where it came from. Doesn't raise a Shots fired alert.
static func noise(source: Unit, range: float) -> void:
	for node in source.get_tree().get_nodes_in_group(&"units"):
		var listener := node as Unit
		if listener == null or listener == source or not listener.is_enemy(source):
			continue
		if listener.global_position.distance_to(source.global_position) <= range:
			listener.perception.report_contact(source, source.global_position)
