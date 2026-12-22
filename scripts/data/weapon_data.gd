class_name WeaponData
extends ItemData

## What it fires: what armor stops (Wounds.stops) and how likely a chest hit is
## to knock someone over (Wounds.knock_chance).
enum Cartridge { PISTOL, BUCKSHOT, RIFLE }

@export var damage := 25.0
@export var cartridge := Cartridge.PISTOL
## Shots per second.
@export var fire_rate := 4.0
## Hit chance for a perfect shooter within effective range (0–1).
@export_range(0.0, 1.0) var accuracy := 0.8
## Beyond this distance accuracy falls off.
@export var effective_range := 15.0
@export var magazine_size := 30
@export var reload_time := 2.5
## Seconds to bring the weapon onto a new target. Short guns are faster.
@export var ready_time := 0.25
## How far (radians) each shot kicks the muzzle up, before Aim (WeaponHandler).
@export var recoil := 0.025
