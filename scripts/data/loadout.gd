class_name Loadout
extends Resource
## What an operator carries. Each operator has a default loadout; a copy is
## taken at deployment so a run can change it without touching the default.

@export var primary: WeaponData
@export var secondary: WeaponData
@export var armor: ArmorData
## A ballistic helmet (ArmorData in slot HELMET), or none.
@export var helmet: ArmorData
@export var utility: Array[UtilityData] = []
## What's fitted to each gun: slot (PRIMARY or SECONDARY) -> item ids. For now
## only the suppressor.
@export var attachments := {}
## Spare magazines carried for each gun, past the one in it (WeaponHandler draws
## its reloads from them; once they're gone there are no more). Each weighs
## MAG_WEIGHT, so more ammo is a slower man.
@export var primary_mags := 3
@export var secondary_mags := 2

const MAG_WEIGHT := 0.4
const MAX_MAGS := 8


func main_weapon() -> WeaponData:
	return primary if primary else secondary


func total_weight() -> float:
	var weight := 0.0
	for item in items():
		weight += item.weight
	return weight + MAG_WEIGHT * ((primary_mags if primary else 0) + (secondary_mags if secondary else 0))


func items() -> Array[ItemData]:
	var result: Array[ItemData] = []
	for item: ItemData in [primary, secondary, armor, helmet]:
		if item:
			result.append(item)
	for item in utility:
		if item:
			result.append(item)
	for slot: int in attachments:
		if get_slot(slot as ItemData.Slot):
			for id: StringName in attachments[slot]:
				var fitted := ItemCatalog.get_item(id)
				if fitted:
					result.append(fitted)
	return result


func get_slot(slot: ItemData.Slot) -> ItemData:
	match slot:
		ItemData.Slot.PRIMARY:
			return primary
		ItemData.Slot.SECONDARY:
			return secondary
		ItemData.Slot.ARMOR:
			return armor
		ItemData.Slot.HELMET:
			return helmet
	return null


func equip(item: ItemData) -> void:
	if item is WeaponData and item.slot == ItemData.Slot.PRIMARY:
		primary = item
	elif item is WeaponData and item.slot == ItemData.Slot.SECONDARY:
		secondary = item
	elif item is ArmorData and item.slot == ItemData.Slot.HELMET:
		helmet = item
	elif item is ArmorData:
		armor = item
	elif item is UtilityData:
		utility.append(item)


func has_radio() -> bool:
	return utility.any(func(item: UtilityData) -> bool: return item and item.kind == UtilityData.Kind.RADIO)


func has_kind(kind: UtilityData.Kind) -> bool:
	return utility.any(func(item: UtilityData) -> bool: return item and item.kind == kind)


func has_attachment(slot: ItemData.Slot, id: StringName) -> bool:
	return id in attachments.get(slot, [])


func is_suppressed(slot: ItemData.Slot) -> bool:
	return has_attachment(slot, &"suppressor") and get_slot(slot) != null


## Fits it if it isn't there, takes it off if it is.
func toggle_attachment(slot: ItemData.Slot, id: StringName) -> void:
	var fitted: Array = attachments.get(slot, []).duplicate()
	if id in fitted:
		fitted.erase(id)
	else:
		fitted.append(id)
	attachments[slot] = fitted


## Copies the slots but shares the item definitions, which are read-only.
func copy() -> Loadout:
	var result := Loadout.new()
	result.primary = primary
	result.secondary = secondary
	result.armor = armor
	result.helmet = helmet
	result.utility = utility.duplicate()
	result.attachments = attachments.duplicate(true)
	result.primary_mags = primary_mags
	result.secondary_mags = secondary_mags
	return result
