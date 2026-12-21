class_name AttachmentData
extends ItemData
## Something fitted to a gun (Loadout.attachments): for now only the suppressor.
## Fitted per gun, to the primary or the secondary.

enum Kind { SUPPRESSOR }

@export var kind := Kind.SUPPRESSOR
## Seconds added to bringing the gun onto a target: a longer gun is slower to swing.
@export var ready_penalty := 0.03
