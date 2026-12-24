class_name Wounds
extends RefCounted
## Where a unit has been hit and what that does to it.
##
## - **Head:** dead, unless a helmet takes it and stops that round (strike):
##   then rocked, reeling, but alive. A rifle round glances off it HELMET_GLANCE
##   of the time.
## - **Chest:** the most damage. Body armor covers most of it (ArmorData.coverage);
##   a round it stops does a share of the damage and doesn't bleed. One that
##   gets through (round the plates, or a rifle round through soft armor)
##   bleeds (bleed), worse the harder it hit. Anyone can slow it once things are
##   quiet (field_dress: a chest seal or packing, on himself or another); only
##   a medic stops it (MedicAction). Knocks the wind out: slower and shakier from then on.
## - **Arm:** the support arm hangs. A long gun is hard to aim one-handed, so
##   they go for the pistol, and reloads drag.
## - **Leg:** a limp, no sprinting, and it often takes them off their feet.
## - **Hip:** nothing covers it. Straight down on their backside, winded for a
##   few seconds, then they fight from where they sit but never get up again.
##
## A round in the chest can knock them back on their backside, winded (can't
## act for a few seconds), then they get up. How likely depends on the round
## (WeaponData.cartridge), not the armor: a round the plates stop still hits
## like a hammer.
##
## **Armor keeps them alive more than it keeps them in the fight.** What it
## stops costs less health and doesn't bleed, but how they take the hit
## (reeling, freaking out) goes mostly by the round's full force (strike: force,
## ARMOR_BLOW), and knock-downs don't care about armor at all.
## Soft armor does little against a rifle (ArmorData.rifle_rated).
##
## Toughness (Composure and experience) decides how they take it: flinch and fight
## on, reel for a moment without going down, or freak out and drop to the floor.
## Being drilled (Tactics and experience: drilled) is the rest: a well-trained man
## has been taught to fight through a hit, so he's knocked down and freaks out far
## less often, and is back up sooner (DRILL_ODDS, DRILL_TIME). A suspect who freaks out is
## finished and can be cuffed; an operator pulls himself together after a
## while, sooner with a steady teammate close by.

enum Zone { HEAD, CHEST, ARM, LEG, HIP }

const LABELS := {Zone.HEAD: "head", Zone.CHEST: "chest", Zone.ARM: "arm", Zone.LEG: "leg", Zone.HIP: "hip"}
const CRIES := {Zone.HEAD: "Ugh! My head!", Zone.CHEST: "I'm hit!", Zone.ARM: "My arm!", Zone.LEG: "My leg!", Zone.HIP: "I'm hit! I can't get up!"}
## Share of hits that land on the head, worst Aim to best.
const HEAD_MIN := 0.04
const HEAD_MAX := 0.12
## Up close it's easier, by this much at arm's length and not at all from here (m).
const HEAD_CLOSE := 1.6
const HEAD_CLOSE_RANGE := 8.0
## How the rest split. A kneeling target's legs are mostly behind something.
const SPLIT := {Zone.CHEST: 0.55, Zone.ARM: 0.2, Zone.LEG: 0.18, Zone.HIP: 0.07}
const KNEELING_LEG := 0.05
const KNEELING_HIP := 0.03
## Damage by zone.
const DAMAGE := {Zone.HEAD: 10.0, Zone.CHEST: 1.0, Zone.ARM: 0.5, Zone.LEG: 0.6, Zone.HIP: 0.8}
## How much a hit there shocks, and how easily it sends someone reeling.
const SHOCK := {Zone.CHEST: 1.2, Zone.ARM: 1.2, Zone.LEG: 1.3, Zone.HIP: 1.4}
const TOPPLE := {Zone.CHEST: 1.0, Zone.ARM: 0.35, Zone.LEG: 1.7, Zone.HIP: 0.0}
## Chance a chest hit knocks them on their backside, by WeaponData.Cartridge
## (pistol, buckshot, rifle), armor or not; scaled by KNOCK_TOUGH (least tough
## to toughest).
const KNOCK := [0.2, 0.5, 0.55]
const KNOCK_TOUGH_MAX := 1.2
const KNOCK_TOUGH_MIN := 0.6
## Soft armor (not ArmorData.rifle_rated) keeps this share of its protection
## against a rifle round.
const SOFT_VS_RIFLE := 0.25
## Bleeding from a chest wound that got through: health per second per point
## of damage taken, least to worst (rolled per wound). A hip wound bleeds HIP_BLEED
## of that.
const BLEED_MIN := 0.003
const BLEED_MAX := 0.016
const HIP_BLEED := 0.5
## Field aid (MedicAction without a kit: a chest seal, packing): what's left
## of the bleeding. Only a medic stops it.
const FIELD_AID := 0.35
## Share of a round's full blow a stopped one still delivers, for how they take
## it: armor gives a small edge in the fight, not a big one.
const ARMOR_BLOW := 0.75
## Seconds reeling from a round a helmet stops.
const HELMET_REEL := 1.4
## Share of rifle rounds that hit a helmet and glance off it instead of going
## through: it isn't rated for them, but the shell is round.
const HELMET_GLANCE := 0.5
## Seconds winded on their backside, least tough to toughest: a chest knock,
## and a hip wound (which they never get up from).
const WIND_TIME_MAX := 3.5
const WIND_TIME_MIN := 1.5
const HIP_WIND_MAX := 4.5
const HIP_WIND_MIN := 2.0
## Drilled to fight through it (drilled, 0–1): the odds of being knocked down or
## freaking out shrink by up to DRILL_ODDS, and the time on the floor by up to
## DRILL_TIME.
const DRILL_ODDS := 0.8
const DRILL_TIME := 0.5
## Every earlier wound makes the next one harder to take.
const PILE_UP := 0.12
## Odds per point of shock, least tough to toughest.
const FREAK_MAX := 0.85
const FREAK_MIN := 0.05
const REEL_MAX := 1.1
const REEL_MIN := 0.45
## Seconds on the floor, and reeling, least tough to toughest.
const FREAK_TIME_MAX := 11.0
const FREAK_TIME_MIN := 5.0
const REEL_TIME_MAX := 1.5
const REEL_TIME_MIN := 0.6
## The last of their time on the floor goes into getting up.
const RISE_TIME := 1.4
## A steady teammate beside them gets them over it this much faster.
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
var hips := 0
## Seconds left winded on their backside (can't act).
var winded := 0.0
## Health lost per second to open wounds (strike, add). 0: not bleeding.
var bleed := 0.0
## Field-dressed since the last wound that bled (field_dress).
var dressed := false
## Seconds left on the floor.
var down := 0.0
## Seconds left reeling: still on their feet (or a knee), but no use to anyone.
var reel := 0.0
## Lost it, and on the floor because of that.
var freaked := false


## Where a hit lands.
static func roll(shooter: Unit, target: Unit) -> Zone:
	var near := clampf(1.0 - shooter.global_position.distance_to(target.global_position) / HEAD_CLOSE_RANGE, 0.0, 1.0)
	if randf() < lerpf(HEAD_MIN, HEAD_MAX, shooter.data.aim / 100.0) * lerpf(1.0, HEAD_CLOSE, near):
		return Zone.HEAD
	var leg: float = KNEELING_LEG if target.crouching else SPLIT[Zone.LEG]
	var hip: float = KNEELING_HIP if target.crouching else SPLIT[Zone.HIP]
	var pick := randf() * (SPLIT[Zone.CHEST] + SPLIT[Zone.ARM] + leg + hip)
	if pick < leg:
		return Zone.LEG
	if pick < leg + hip:
		return Zone.HIP
	return Zone.ARM if pick < leg + hip + SPLIT[Zone.ARM] else Zone.CHEST


## How high up a hit there lands (m), standing or kneeling.
static func height(zone: Zone, target: Unit) -> float:
	if target.is_down():
		return 0.25
	if target.wounds.is_sitting():
		return {Zone.HEAD: 0.85, Zone.CHEST: 0.55, Zone.ARM: 0.5, Zone.LEG: 0.12, Zone.HIP: 0.15}[zone]
	var standing: float = {Zone.HEAD: 1.65, Zone.CHEST: 1.2, Zone.ARM: 1.15, Zone.LEG: 0.55, Zone.HIP: 0.95}[zone]
	return standing * (0.68 if target.crouching else 1.0)


## Does this armor stop this round (WeaponData.Cartridge)? Pistol rounds and
## buckshot, anything does; rifle rounds, only rifle-rated plates.
static func stops(armor: ArmorData, cartridge: int) -> bool:
	return armor != null and (cartridge != WeaponData.Cartridge.RIFLE or armor.rifle_rated)


## A round of `amount` to `zone` against what he's wearing: { taken (damage),
## force (what it would have done bare, for how he takes it), covered (it hit
## the armor), stopped (and the armor stopped it) }. Body armor covers the
## chest, a helmet the head, each only ArmorData.coverage of it.
static func strike(amount: float, zone: Zone, loadout: Loadout, cartridge: int) -> Dictionary:
	var armor: ArmorData = null
	if loadout and zone == Zone.CHEST:
		armor = loadout.armor
	elif loadout and zone == Zone.HEAD:
		armor = loadout.helmet
	var covered := armor != null and randf() < armor.coverage
	var stopped := covered and (stops(armor, cartridge) or zone == Zone.HEAD and randf() < HELMET_GLANCE)
	var kept := 0.0
	if stopped:
		kept = armor.protection
	elif covered:
		# Soft armor slows a rifle round a little.
		kept = armor.protection * SOFT_VS_RIFLE
	var base: float = 1.0 if stopped and zone == Zone.HEAD else DAMAGE[zone]
	return {taken = amount * base * (1.0 - kept), force = amount * base, covered = covered, stopped = stopped}


## Chance a chest hit from this round puts them on their backside.
static func knock_chance(cartridge: int, data: OperatorData) -> float:
	return KNOCK[clampi(cartridge, 0, 2)] * lerpf(KNOCK_TOUGH_MAX, KNOCK_TOUGH_MIN, toughness(data))


## 0–1, from Tactics (how well they've been trained to keep fighting when hit)
## and what they've been through.
static func drilled(data: OperatorData) -> float:
	var experience := clampf((data.level - 1) / 10.0 + data.missions / 50.0, 0.0, 1.0)
	return clampf(data.tactics / 100.0 * 0.7 + experience * 0.3, 0.0, 1.0)


## 0–1, from Composure and what they've been through.
static func toughness(data: OperatorData) -> float:
	var experience := clampf((data.level - 1) / 10.0 + data.missions / 50.0, 0.0, 1.0)
	return clampf(data.composure / 100.0 * 0.8 + experience * 0.3, 0.0, 1.0)


## Marks a hit they survived and decides how they take it. Returns true if it
## takes them out of the fight for a moment: down (is_down), winded or reeling.
## `knock`: the chance a chest hit puts them on their backside (knock_chance).
## `force`: what the round would have done bare (strike); how they take it goes
## by ARMOR_BLOW of the way from `taken` to that. `taken` decides the bleeding.
## Negative: just `taken`.
func add(zone: Zone, taken: float, data: OperatorData, supported: bool, knock := 0.0, stopped := false, force := -1.0) -> bool:
	var earlier := count()
	var tough := toughness(data)
	var drill := drilled(data)
	var odds := 1.0 - DRILL_ODDS * drill
	var floor_time := 1.0 - DRILL_TIME * drill
	if not stopped and zone in [Zone.CHEST, Zone.HIP]:
		bleed += taken * randf_range(BLEED_MIN, BLEED_MAX) * (HIP_BLEED if zone == Zone.HIP else 1.0)
		dressed = false
	match zone:
		Zone.HEAD:
			# Only alive because the helmet stopped it.
			reel = maxf(reel, HELMET_REEL * lerpf(1.3, 0.7, tough))
			return true
		Zone.ARM:
			arms += 1
		Zone.LEG:
			legs += 1
		Zone.HIP:
			hips += 1
			# Straight down, whatever else.
			reel = 0.0
			winded = maxf(winded, lerpf(HIP_WIND_MAX, HIP_WIND_MIN, tough))
			return true
		_:
			chest += 1
			if not is_down() and randf() < knock * odds:
				reel = 0.0
				winded = maxf(winded, lerpf(WIND_TIME_MAX, WIND_TIME_MIN, tough) * floor_time)
				return true
	var blow := taken if force < 0.0 else lerpf(taken, force, ARMOR_BLOW)
	var shock: float = blow / 100.0 * SHOCK[zone] + earlier * PILE_UP
	if randf() < shock * lerpf(FREAK_MAX, FREAK_MIN, tough) * (0.7 if supported else 1.0) * odds:
		freaked = true
		reel = 0.0
		down = maxf(lerpf(FREAK_TIME_MAX, FREAK_TIME_MIN, tough) * floor_time, RISE_TIME + 0.5)
		return true
	if not is_down() and randf() < shock * TOPPLE[zone] * lerpf(REEL_MAX, REEL_MIN, tough) * lerpf(1.0, odds, 0.5):
		reel = lerpf(REEL_TIME_MAX, REEL_TIME_MIN, tough) * floor_time
		return true
	return false


## Returns true on the frame they're back in the fight.
func recover(delta: float, supported: bool) -> bool:
	if not is_down() and not is_reeling() and not is_winded():
		return false
	var by := delta * (SUPPORT if supported else 1.0)
	reel = maxf(0.0, reel - by)
	winded = maxf(0.0, winded - by)
	if is_down():
		# Getting up takes as long as it takes.
		down = maxf(0.0, down - (delta if is_rising() else by))
		freaked = is_down()
	return not is_down() and not is_reeling() and not is_winded()


## A chest seal or packing (anyone can): it slows, a medic stops it.
func field_dress() -> void:
	bleed *= FIELD_AID
	dressed = true


func is_bleeding() -> bool:
	return bleed > 0.0


func count() -> int:
	return chest + arms + legs + hips


## On their backside, knocked there: no use to anyone yet.
func is_winded() -> bool:
	return winded > 0.0


## Sitting on the floor: winded, or for good with a hip wound.
func is_sitting() -> bool:
	return hips > 0 or is_winded()


## Can't get off the spot: a hip wound, or still winded.
func is_grounded() -> bool:
	return is_sitting()


func is_down() -> bool:
	return down > 0.0


## Still down, but on the way back up.
func is_rising() -> bool:
	return is_down() and down <= RISE_TIME


func is_reeling() -> bool:
	return reel > 0.0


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
	if hips:
		parts.append("hip")
	if bleed > 0.0:
		parts.append("bleeding")
	return ", ".join(parts)
