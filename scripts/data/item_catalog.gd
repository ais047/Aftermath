class_name ItemCatalog
## Every item definition in the game. Add new .tres files here.

const ITEMS := [
	preload("res://resources/items/pistol.tres"),
	preload("res://resources/items/smg.tres"),
	preload("res://resources/items/carbine.tres"),
	preload("res://resources/items/shotgun.tres"),
	preload("res://resources/items/soft_armor.tres"),
	preload("res://resources/items/plate_carrier.tres"),
	preload("res://resources/items/ballistic_helmet.tres"),
	preload("res://resources/items/flashbang.tres"),
	preload("res://resources/items/breaching_charge.tres"),
	preload("res://resources/items/lockpick.tres"),
	preload("res://resources/items/haligan.tres"),
	preload("res://resources/items/radio.tres"),
	preload("res://resources/items/medkit.tres"),
	preload("res://resources/items/suppressor.tres"),
]


static func get_item(id: StringName) -> ItemData:
	for item: ItemData in ITEMS:
		if item.id == id:
			return item
	push_error("Unknown item id: %s" % id)
	return null


static func items_for_slot(slot: ItemData.Slot, ids: Array[StringName]) -> Array[ItemData]:
	var result: Array[ItemData] = []
	for id in ids:
		var item := get_item(id)
		if item and item.slot == slot:
			result.append(item)
	return result


static func starter_loadout() -> Loadout:
	var loadout := Loadout.new()
	# A new company has handguns only; long guns come later.
	loadout.secondary = get_item(&"pistol")
	loadout.armor = get_item(&"soft_armor")
	loadout.utility.append(get_item(&"flashbang") as UtilityData)
	return loadout
