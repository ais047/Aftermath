class_name Wounds
extends RefCounted
## Where a unit has been hit and what that does to it.
##
## - **Head:** dead.
## - **Chest:** the most damage, though it's the only place armor covers.
##   Knocks the wind out: slower and shakier from then on.
## - **Arm:** the support arm hangs. A long gun is hard to aim one-handed, so
##   they go for the pistol, and reloads drag.
## - **Leg:** a limp, no sprinting, and it often takes them off their feet.
##
## Toughness (Composure and experience) decides how they take it: fight on, go
## down for a moment, or freak out and lie there. A suspect who freaks out is
## finished and can be cuffed; an operator pulls himself together after a
## while, sooner with a steady teammate close by.

enum Zone { HEAD, CHEST, ARM, LEG }

const LABELS := {Zone.HEAD: "head", Zone.CHEST: "chest", Zone.ARM: "arm", Zone.LEG: "leg"}
const CRIES := {Zone.CHEST: "I'm hit!", Zone.ARM: "My arm!", Zone.LEG: "My leg!"}
## Share of hits that land on the head, worst Aim to best.
const HEAD_MIN := 0.04
const HEAD_MAX := 0.12
## Up close it's easier, by this much at arm's length and not at all from here (m).
const HEAD_CLOSE := 1.6
const HEAD_CLOSE_RANGE := 8.0
## How the rest split. A kneeling target's legs are mostly behind something.
const SPLIT := {Zone.CHEST: 0.55, Zone.ARM: 0.2, Zone.LEG: 0.25}
const KNEELING_LEG := 0.06
## Damage by zone.
const DAMAGE := {Zone.HEAD: 10.0, Zone.CHEST: 1.0, Zone.ARM: 0.5, Zone.LEG: 0.6}
## How much a hit there shocks, and how easily it takes someone off their feet.
const SHOCK := {Zone.CHEST: 1.2, Zone.ARM: 1.2, Zone.LEG: 1.3}
const TOPPLE := {Zone.CHEST: 1.0, Zone.ARM: 0.35, Zone.LEG: 1.7}
## Every earlier wound makes the next one harder to take.
const PILE_UP := 0.12
## Odds per point of shock, least tough to toughest.
const FREAK_MAX := 0.85
const FREAK_MIN := 0.05
const KNOCK_MAX := 1.1
const KNOCK_MIN := 0.45
## Seconds on the floor, least tough to toughest.
const FREAK_TIME_MAX := 11.0
const FREAK_TIME_MIN := 5.0
const KNOCK_TIME_MAX := 2.6
const KNOCK_TIME_MIN := 1.1
## A steady teammate beside them gets them up this much faster.
const SUPPORT := 2.0
## What each wound leaves of pace and aim.
const LEG_PACE := 0.6
const CHEST_PACE := 0.85
const CHEST_AIM := 0.88
const ARM_AIM_LONG := 0.6
const ARM_AIM_PISTOL := 0.85
const ARM_RELOAD := 0.45

var chest := 0
var arms := 0
var legs := 0
## Seconds left on the floor.
var down := 0.0
## On the floor because they lost it, rather than knocked over.
var freaked := false


## Where a hit lands.
static func roll(shooter: Unit, target: Unit) -> Zone:
	var near := clampf(1.0 - shooter.global_position.distance_to(target.global_position) / HEAD_CLOSE_RANGE, 0.0, 1.0)
	if randf() < lerpf(HEAD_MIN, HEAD_MAX, shooter.data.aim / 100.0) * lerpf(1.0, HEAD_CLOSE, near):
		return Zone.HEAD
	var leg: float = KNEELING_LEG if target.crouching else SPLIT[Zone.LEG]
	var pick := randf() * (SPLIT[Zone.CHEST] + SPLIT[Zone.ARM] + leg)
	if pick < leg:
		return Zone.LEG
	return Zone.ARM if pick < leg + SPLIT[Zone.ARM] else Zone.CHEST


## How high up a hit there lands (m), standing or kneeling.
static func height(zone: Zone, target: Unit) -> float:
	if target.is_down():
		return 0.25
	var standing: float = {Zone.HEAD: 1.65, Zone.CHEST: 1.2, Zone.ARM: 1.15, Zone.LEG: 0.55}[zone]
	return standing * (0.68 if target.crouching else 1.0)


## Damage after armor, which only covers the chest.
static func damage(amount: float, zone: Zone, protection: float) -> float:
	return amount * DAMAGE[zone] * (1.0 - protection if zone == Zone.CHEST else 1.0)


## 0–1, from Composure and what they've been through.
static func toughness(data: OperatorData) -> float:
	var experience := clampf((data.level - 1) / 10.0 + data.missions / 50.0, 0.0, 1.0)
	return clampf(data.composure / 100.0 * 0.8 + experience * 0.3, 0.0, 1.0)


## Marks a hit they survived and decides how they take it. Returns true if
## they go down.
func add(zone: Zone, taken: float, data: OperatorData, supported: bool) -> bool:
	var earlier := count()
	match zone:
		Zone.ARM:
			arms += 1
		Zone.LEG:
			legs += 1
		_:
			chest += 1
	var tough := toughness(data)
	var shock: float = taken / 100.0 * SHOCK[zone] + earlier * PILE_UP
	if randf() < shock * lerpf(FREAK_MAX, FREAK_MIN, tough) * (0.7 if supported else 1.0):
		freaked = true
		down = lerpf(FREAK_TIME_MAX, FREAK_TIME_MIN, tough)
		return true
	if not is_down() and randf() < shock * TOPPLE[zone] * lerpf(KNOCK_MAX, KNOCK_MIN, tough):
		down = lerpf(KNOCK_TIME_MAX, KNOCK_TIME_MIN, tough)
		return true
	return false


## Returns true on the frame they get back up.
func recover(delta: float, supported: bool) -> bool:
	if down <= 0.0:
		return false
	down -= delta * (SUPPORT if supported else 1.0)
	if down > 0.0:
		return false
	down = 0.0
	freaked = false
	return true


func count() -> int:
	return chest + arms + legs


func is_down() -> bool:
	return down > 0.0


func pace() -> float:
	return pow(LEG_PACE, mini(legs, 2)) * pow(CHEST_PACE, mini(chest, 2))


func aim(long_gun: bool) -> float:
	return pow(ARM_AIM_LONG if long_gun else ARM_AIM_PISTOL, mini(arms, 2)) * pow(CHEST_AIM, mini(chest, 2))


func reload_drag() -> float:
	return 1.0 + ARM_RELOAD * mini(arms, 2)


## "leg, arm", or "" when unhurt.
func summary() -> String:
	var parts := PackedStringArray()
	if chest:
		parts.append("chest")
	if arms:
		parts.append("arm")
	if legs:
		parts.append("leg")
	return ", ".join(parts)
