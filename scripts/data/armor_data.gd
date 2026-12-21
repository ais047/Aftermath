class_name ArmorData
extends ItemData

## Body armor (slot ARMOR) covers the chest; a helmet (slot HELMET) the head.
## What gets through is in Wounds.strike.
##
## Fraction of the damage absorbed (0–1) from a round it stops.
@export_range(0.0, 1.0) var protection := 0.2
## Plates: stops rifle rounds too. Soft armor keeps only Wounds.SOFT_VS_RIFLE
## of its protection against them.
@export var rifle_rated := false
## Share of hits on its zone that land on it rather than round it (the sides
## under the arms, the face under a helmet).
@export_range(0.0, 1.0) var coverage := 0.9
