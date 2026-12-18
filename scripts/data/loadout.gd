class_name Loadout
extends Resource
## What an operator carries. Each operator has a default loadout; a copy is
## taken at deployment so a run can change it without touching the default.

@export var primary: WeaponData
@export var secondary: WeaponData
@export var armor: ArmorData
@export var utility: Array[UtilityData] = []


func main_weapon() -> WeaponData:
	return primary if primary else secondary


func total_weight() -> float:
	var weight := 0.0
	for item in items():
		weight += item.weight
	return weight


func items() -> Array[ItemData]:
	var result: Array[ItemData] = []
	for item: ItemData in [primary, secondary, armor]:
		if item:
			result.append(item)
	for item in utility:
		if item:
			result.append(item)
	return result


func get_slot(slot: ItemData.Slot) -> ItemData:
	match slot:
		ItemData.Slot.PRIMARY:
			return primary
		ItemData.Slot.SECONDARY:
			return secondary
		ItemData.Slot.ARMOR:
			return armor
	return null


func equip(item: ItemData) -> void:
	if item is WeaponData and item.slot == ItemData.Slot.PRIMARY:
		primary = item
	elif item is WeaponData and item.slot == ItemData.Slot.SECONDARY:
		secondary = item
	elif item is ArmorData:
		armor = item
	elif item is UtilityData:
		utility.append(item)


## Copies the slots but shares the item definitions, which are read-only.
func copy() -> Loadout:
	var result := Loadout.new()
	result.primary = primary
	result.secondary = secondary
	result.armor = armor
	result.utility = utility.duplicate()
	return result
