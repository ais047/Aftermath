class_name ContractCatalog
## Every contract in the game. Add new .tres files here.

const CONTRACTS := [
	preload("res://resources/contracts/town_warrant_support.tres"),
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
		result.append(contract)
	return result
