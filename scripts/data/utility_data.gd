class_name UtilityData
extends ItemData
## Throwables and tools. Flashbangs and charges are used up and restocked for
## each mission; the lockpick and the Haligan stay with whoever carries them.
## Flashbangs are thrown into rooms before entry; breaching charges open
## locked doors (see Breach, CqbCoordinator). The radio isn't part of a kit: the
## company issues one to everyone once it has them (GameState.build_run_loadout).

enum Kind { FLASHBANG, FRAG, BREACHING_CHARGE, LOCKPICK, HALIGAN, RADIO, MEDKIT }

@export var kind := Kind.FLASHBANG
@export var radius := 4.0
