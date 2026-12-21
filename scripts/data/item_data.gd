class_name ItemData
extends Resource
## Base for anything an operator can carry into a mission.

## ATTACHMENT: fitted to a gun (Loadout.attachments), not carried on its own.
enum Slot { PRIMARY, SECONDARY, ARMOR, UTILITY, ATTACHMENT, HELMET }

@export var id: StringName
@export var display_name := ""
@export var slot := Slot.PRIMARY
@export var cost := 0
## Carried weight in kg. Heavier kit slows the operator down.
@export var weight := 1.0
@export_multiline var description := ""
