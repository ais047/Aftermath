class_name ContractCatalog
## Every contract in the game. Add new .tres files here. Those from chapters
## that aren't in the game yet (Chapters.LAST) aren't offered.

const CONTRACTS := [
	preload("res://resources/contracts/fugitive_recovery.tres"),
	preload("res://resources/contracts/county_narcotics.tres"),
	preload("res://resources/contracts/gang_suppression.tres"),
	preload("res://resources/contracts/hostage_response.tres"),
	preload("res://resources/contracts/state_fugitive.tres"),
	preload("res://resources/contracts/organized_crime.tres"),
	preload("res://resources/contracts/domestic_counter_terror.tres"),
	preload("res://resources/contracts/classified_direct_action.tres"),
]


static func all() -> Array[ContractData]:
	var result: Array[ContractData] = []
	for contract: ContractData in CONTRACTS:
		if contract.chapter <= Chapters.LAST:
			result.append(contract)
	return result
