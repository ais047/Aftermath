class_name UtilityData
extends ItemData
## Throwables and tools. Flashbangs and charges are used up and restocked for
## each mission; the lockpick and the Haligan stay with whoever carries them.
## Flashbangs are thrown into rooms before entry; breaching charges open
## locked doors (see Breach, CqbCoordinator).

enum Kind { FLASHBANG, FRAG, BREACHING_CHARGE, LOCKPICK, HALIGAN }

@export var kind := Kind.FLASHBANG
@export var radius := 4.0
