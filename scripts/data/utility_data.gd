class_name UtilityData
extends ItemData
## Throwables and tools, used up when used and restocked for each mission.
## Flashbangs are thrown into rooms before entry; breaching charges open
## locked doors (see Breach, CqbCoordinator).

enum Kind { FLASHBANG, FRAG, BREACHING_CHARGE }

@export var kind := Kind.FLASHBANG
@export var radius := 4.0
