extends Node
## Global signal bus for things several systems care about.

signal funds_changed(funds: int)
signal reputation_changed(reputation: int, tier: int)
signal contract_changed
signal company_renamed(company_name: String)
signal roster_changed
signal unit_killed(victim: Unit, killer: Unit)
signal gunfire(shooter: Unit)
signal mission_finished(result: Dictionary)
