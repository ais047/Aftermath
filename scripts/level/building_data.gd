class_name BuildingData
extends Resource
## Unfurnished plan in local X/Z metres. Rect edges are wall centrelines.
@export var wall_style := "siding"
@export var inside := "drywall"
## Each room has name, kind, rect and hallway.
@export var rooms: Array[Dictionary]
## Position is the gap centre. Vertical walls run north-south.
@export var openings: Array[Dictionary]
