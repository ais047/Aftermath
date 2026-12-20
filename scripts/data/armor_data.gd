class_name ArmorData
extends ItemData

## Fraction of the damage absorbed (0–1) when hit in the chest. It covers
## nothing else (see Wounds).
@export_range(0.0, 1.0) var protection := 0.2
