class_name HostileTypeData
extends Resource
## Who the squad is up against on a map: what they're called, what they wear,
## which guns they favour and how steady they are. How good they are still
## comes from the contract (hostile_quality). Set on a mission scene as
## `hostile_type`; empty means ordinary suspects.

@export var id: StringName
## Shown over their heads.
@export var label := "Suspect"
## Characters under assets/models/characters they may look like without armor.
@export var looks: Array[String] = []
## Below this gear roll (0–1) they only have a pistol.
@export_range(0.0, 1.0) var pistol_below := 0.2
## What they carry between a pistol and a carbine, by item id.
@export var weapons: Array[StringName] = [&"smg", &"shotgun"]
## Share of them with no gun showing. Of those, CONCEALED carry a handgun they
## can pull (Unit.hidden_gun); the rest have nothing.
@export_range(0.0, 1.0) var unarmed := 0.0
@export_range(0.0, 1.0) var concealed := 0.5
## Added to their Composure: negative breaks and gives up sooner.
@export_range(-40, 40) var nerve := 0
## Role players: both sides use blue training guns that fire paint, and
## anyone hit too often is out, not dead.
@export var training := false
