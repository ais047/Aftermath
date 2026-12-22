class_name FigureRig
extends RefCounted
## A person's skeleton: the joints UnitModel poses, the bones of the skinned body that
## follow them, and the ways to place a limb (legs to a spot on the floor, hands onto
## something). Paired joints are arrays, left first.
##
## There are more bones than joints. The spine shares the chest's lean and twist, the
## Mid bones halve each joint's bend so the skin curves, the collarbones follow the
## shoulders, the forearms take part of a hand's roll, and the fingers close by Grip.
## Bones and where they rest: tools/models/build.py and hands.py.

const L := 0
const R := 1
const HIP_HEIGHT := 0.92
const HIP_WIDTH := 0.1
## Hip to knee, knee to ankle, and the ankle above the sole.
const THIGH := 0.44
const SHIN := 0.38
const ANKLE := 0.1
## Hip to ankle, not quite locked straight.
const LEG := 0.8197
## Ankle to where the toes bend, and what a tipped foot rolls on: the ball or the heel.
const TOE := Vector3(0.0, -0.085, -0.075)
const BALL := Vector3(0.0, -ANKLE, -0.075)
const HEEL := Vector3(0.0, -ANKLE, 0.05)
## Shoulder to elbow, and elbow to wrist.
const UPPER_ARM := 0.29
const FOREARM := 0.25
const SHOULDER_HEIGHT := 0.5
## The bodies rest with their arms this far out from hanging (DROOP in build.py).
const ARMS_OUT := deg_to_rad(18.0)
## How far (m) the shoulder itself goes along with the arm: in, up and forward.
const SHOULDER_GIVE := Vector3(0.025, 0.055, 0.06)
## Where the spine bends, from the hips, and the lower bend's share.
const SPINE_LOW := Vector3(0.0, 0.05, 0.0)
const SPINE_HIGH := Vector3(0.0, 0.2, 0.0)
const SPINE_SHARE := 0.45
const COLLAR := Vector3(0.02, 0.5, 0.0)
## How far a bent knee or elbow pushes out, so it doesn't thin.
const BULGE := 0.016
const BULGE_ARM := 0.004
## The most a wrist bends (radians).
const WRIST_BEND := 1.15

## How the fingers are held. TRIGGER has the finger in, GRIP along the frame.
enum Grip { RELAXED, GRIP, TRIGGER, GUARD, WRAP, FLAT, FIST }
## Curl of the index finger's three joints, then the other fingers' (radians), then
## which way the thumb's two bones point (to the fingertips, to the palm, to the thumb side).
const GRIPS := {
	Grip.RELAXED: [0.25, 0.4, 0.25, 0.4, 0.5, 0.35, Vector3(0.8, 0.4, 0.45), Vector3(0.9, 0.4, 0.1)],
	Grip.GRIP: [0.2, 0.15, 0.1, 1.05, 1.35, 0.75, Vector3(0.7, 0.62, 0.35), Vector3(0.85, 0.5, 0.0)],
	Grip.TRIGGER: [0.45, 0.85, 0.45, 1.05, 1.35, 0.75, Vector3(0.7, 0.62, 0.35), Vector3(0.85, 0.5, 0.0)],
	Grip.GUARD: [0.6, 0.85, 0.6, 0.7, 0.9, 0.65, Vector3(0.55, 0.35, 0.75), Vector3(0.75, 0.5, 0.45)],
	Grip.WRAP: [0.75, 1.0, 0.6, 0.85, 1.05, 0.65, Vector3(0.85, 0.3, 0.45), Vector3(0.95, 0.3, 0.1)],
	Grip.FLAT: [0.15, 0.2, 0.15, 0.2, 0.25, 0.15, Vector3(0.7, 0.25, 0.65), Vector3(0.9, 0.3, 0.3)],
	Grip.FIST: [1.35, 1.5, 0.9, 1.4, 1.5, 0.9, Vector3(0.65, 0.75, 0.1), Vector3(0.35, 0.8, -0.45)],
}
const FINGER_BONES: Array[String] = ["Index1", "Index2", "Index3", "Grip1", "Grip2", "Grip3", "Thumb1", "Thumb2"]
## Where those bones sit in the hand, as JOINTS in hands.py (to the tips, palm, thumb side).
const FINGER_AT: Array[Vector3] = [
	Vector3(0.09, 0, 0.03), Vector3(0.124, 0, 0.03), Vector3(0.146, 0, 0.03),
	Vector3(0.09, 0, -0.008), Vector3(0.124, 0, -0.008), Vector3(0.146, 0, -0.008),
	Vector3(0.026, 0.006, 0.026), Vector3(0.054, 0.018, 0.05),
]
const LIMB_BONES: Array[String] = ["Thigh", "HipMid", "Shin", "KneeMid", "Foot", "Toe", "Clavicle", "UpperArm",
	"ShoulderMid", "Forearm", "ElbowMid", "ForeTwist", "Hand"]

var hips: Node3D
var torso: Node3D
var head: Node3D
var thigh: Array[Node3D] = []
var knee: Array[Node3D] = []
var foot: Array[Node3D] = []
var shoulder: Array[Node3D] = []
var elbow: Array[Node3D] = []
var hand: Array[Node3D] = []
## How far the toes bend up (radians).
var toe: Array[float] = [0.0, 0.0]
## Every joint, parents before children.
var joints: Array[Node3D] = []
## Middle to shoulder joint, and the size of the hands, for this body.
var shoulder_at := 0.16
var hand_size := 1.0

var _skeleton: Skeleton3D
## First limb bone and first finger bone of each side.
var _limb: Array[int] = [0, 0]
var _finger: Array[int] = [0, 0]
## Curl now and wanted per side: six angles and two directions.
var _curl: Array[Array] = [[], []]
var _grip: Array[int] = [Grip.RELAXED, Grip.RELAXED]


func _init(parent: Node3D) -> void:
	hips = _joint(parent, Vector3(0, HIP_HEIGHT, 0))
	torso = _joint(hips, Vector3.ZERO)
	head = _joint(torso, Vector3(0, 0.66, 0))
	for i in 2:
		var side := side_of(i)
		thigh.append(_joint(hips, Vector3(side * HIP_WIDTH, 0, 0)))
		knee.append(_joint(thigh[i], Vector3(0, -THIGH, 0)))
		foot.append(_joint(knee[i], Vector3(0, -SHIN, 0)))
		shoulder.append(_joint(torso, Vector3(side * shoulder_at, SHOULDER_HEIGHT, 0)))
		elbow.append(_joint(shoulder[i], Vector3(0, -UPPER_ARM, 0)))
		hand.append(_joint(elbow[i], Vector3(0, -FOREARM, 0)))


static func side_of(i: int) -> float:
	return 1.0 if i == R else -1.0


## Puts the skinned `mesh` on the joints.
func dress(parent: Node3D, mesh: Mesh, material: Material) -> void:
	var bones: Array[String] = ["Hips", "Spine", "Torso", "NeckMid", "Head"]
	for i in 2:
		var tag := "R" if i == R else "L"
		_limb[i] = bones.size()
		for bone in LIMB_BONES:
			bones.append(bone + tag)
		_finger[i] = bones.size()
		for bone in FINGER_BONES:
			bones.append(bone + tag)
	_skeleton = BakedModel.add_skinned(parent, mesh, material, bones)
	for i in 2:
		var above := _limb[i] + LIMB_BONES.find("Hand")
		for k in FINGER_BONES.size():
			var first := k == 0 or k == 3 or k == 6
			_skeleton.set_bone_parent(_finger[i] + k, above if first else _finger[i] + k - 1)
		_curl[i] = (GRIPS[_grip[i]] as Array).duplicate()
		_close_fingers(i)


## Puts on something skinned to the same bones (armor, tools/models/gear.py).
func wear(mesh: Mesh, material: Material) -> void:
	BakedModel.add_on(_skeleton, mesh, material)


# --- Placing things (call settle_spine first; it moves the shoulders) ------------

## Shares the chest's turn out over the spine. Call once the torso's rotation is final.
func settle_spine() -> void:
	var low := _low_spine()
	torso.position = SPINE_LOW + low * (SPINE_HIGH - SPINE_LOW) - torso.basis * SPINE_HIGH


## The chest in the model's space.
func chest() -> Transform3D:
	return hips.transform * torso.transform


func _low_spine() -> Basis:
	return Basis(Quaternion.IDENTITY.slerp(torso.basis.get_rotation_quaternion(), SPINE_SHARE))


## Two-bone leg IK: the ankle goes to `ankle` with the foot turned to `sole` (both in
## the model's space). The knee bends the way `front` points.
func place_leg(i: int, ankle: Vector3, sole: Basis, front: Vector3) -> void:
	var to := hips.transform.affine_inverse() * ankle - thigh[i].position
	var distance := clampf(to.length(), 0.2, THIGH + SHIN - 0.0002)
	var direction := to.normalized()
	var along := clampf((THIGH * THIGH + distance * distance - SHIN * SHIN) / (2.0 * THIGH * distance), -1.0, 1.0)
	var ahead := hips.basis.inverse() * front
	var bend := (ahead - direction * direction.dot(ahead)).normalized()
	# The whole leg turns with the knee, not just the line of the thigh.
	var upper := direction * along + bend * sqrt(1.0 - along * along)
	thigh[i].basis = _hang(upper, bend)
	knee[i].basis = turn_to(thigh[i].basis.inverse() * (direction * distance - upper * THIGH))
	foot[i].basis = (hips.basis * thigh[i].basis * knee[i].basis).inverse() * sole


## Two-bone arm IK in the chest's space: the wrist goes to `wrist`, the elbow toward
## `pole`. The shoulder goes along with the reach. Leaves the hand in line.
func reach(i: int, wrist: Vector3, pole := Vector3.ZERO) -> void:
	var side := side_of(i)
	_set_shoulder(i, wrist - _shoulder_home(side))
	var to := wrist - shoulder[i].position
	var distance := clampf(to.length(), 0.1, UPPER_ARM + FOREARM - 0.004)
	var direction := to.normalized()
	var along := clampf((UPPER_ARM * UPPER_ARM + distance * distance - FOREARM * FOREARM) / (2.0 * UPPER_ARM * distance), -1.0, 1.0)
	if pole == Vector3.ZERO:
		pole = Vector3(side * 0.4, -1.0, 0.1)
	var out := (pole - direction * pole.dot(direction)).normalized()
	var upper := direction * along + out * sqrt(1.0 - along * along)
	_point_arm(i, upper, direction * distance - upper * UPPER_ARM)
	hand[i].basis = Basis.IDENTITY


## Takes hold of something at `point` (chest space) with the hand turned as `turned`
## (see hand_way). `thick` is half as thick as what's held.
func hold(i: int, point: Vector3, turned: Basis, thick: float, pole: Vector3) -> void:
	var palm := from_hand(Vector3(0.068, 0.014 + thick, 0.008), side_of(i)) * hand_size
	var way := turned
	# A wrist that can't bend that far moves the hand, so the arm goes again to suit.
	for again in 3:
		reach(i, point - way * palm, pole)
		var fore := shoulder[i].basis * elbow[i].basis
		hand[i].basis = _bend_wrist((fore.inverse() * turned).get_rotation_quaternion())
		var got := fore * hand[i].basis
		if got.is_equal_approx(way):
			break
		way = got


## `local` (a hand's turn from its forearm) within what a wrist can do.
func _bend_wrist(local: Quaternion) -> Basis:
	# Roll first, then the bend, which a wrist only has so much of.
	var roll := Quaternion(Vector3.UP, _roll(local))
	var bend := local * roll.inverse()
	var angle := wrapf(bend.get_angle(), -PI, PI)
	if absf(angle) > WRIST_BEND:
		bend = Quaternion(bend.get_axis(), clampf(angle, -WRIST_BEND, WRIST_BEND))
	return Basis(bend * roll)


## A hand turned so the fingers go `along` and the palm faces `palm`.
static func hand_way(i: int, along: Vector3, palm: Vector3) -> Basis:
	var y := -along.normalized()
	var x := -side_of(i) * (palm - y * palm.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


## From (to the fingertips, to the palm, to the thumb side) to a hand's own space.
static func from_hand(v: Vector3, side: float) -> Vector3:
	return Vector3(-side * v.y, -v.x, -v.z)


## Swings the arm: `raise` forward, `out` to its side, and the elbow by `bend` (radians).
func swing_arm(i: int, raise: float, bend: float, out: float) -> void:
	var turned := Basis.from_euler(Vector3(raise, 0.0, side_of(i) * out))
	_set_shoulder(i, turned * Vector3.DOWN * UPPER_ARM)
	_point_arm(i, turned * Vector3.DOWN, turned * Basis(Vector3.RIGHT, bend) * Vector3.DOWN)
	hand[i].basis = Basis.IDENTITY


## Moves the fingers toward `grip`, `amount` of the way there.
func close_hand(i: int, grip: Grip, amount := 1.0) -> void:
	var wanted: Array = GRIPS[grip]
	var now: Array = _curl[i]
	if now.is_empty() or (_grip[i] == grip and is_equal_approx(now[3], wanted[3]) and is_equal_approx(now[0], wanted[0])):
		return
	_grip[i] = grip
	for k in now.size():
		now[k] = lerp(now[k], wanted[k], amount)
		if k < 6 and absf(now[k] - wanted[k]) < 0.004:
			now[k] = wanted[k]
	_close_fingers(i)


func _close_fingers(i: int) -> void:
	var side := side_of(i)
	var now: Array = _curl[i]
	for k in 6:
		var from := Vector3.ZERO if k % 3 == 0 else FINGER_AT[k - 1]
		_skeleton.set_bone_pose(_finger[i] + k, Transform3D(Basis(Vector3.BACK, -side * (now[k] as float)),
				from_hand(FINGER_AT[k] - from, side) * hand_size))
	var rest := from_hand(FINGER_AT[7] - FINGER_AT[6], side).normalized()
	var base := Basis(Quaternion(rest, from_hand(now[6], side).normalized()))
	var tip := Basis(Quaternion(rest, from_hand(now[7], side).normalized()))
	_skeleton.set_bone_pose(_finger[i] + 6, Transform3D(base, from_hand(FINGER_AT[6], side) * hand_size))
	_skeleton.set_bone_pose(_finger[i] + 7, Transform3D(base.inverse() * tip, from_hand(FINGER_AT[7] - FINGER_AT[6], side) * hand_size))


# --- The body follows ----------------------------------------------------------

## Moves the bones to where the joints are.
func follow() -> void:
	var pelvis := hips.transform
	var low := _low_spine()
	var breast := pelvis * torso.transform
	_skeleton.set_bone_pose(0, pelvis)
	_skeleton.set_bone_pose(1, pelvis * Transform3D(low, SPINE_LOW - low * SPINE_LOW))
	_skeleton.set_bone_pose(2, breast)
	_skeleton.set_bone_pose(3, breast * Transform3D(_half(head.basis), head.position))
	_skeleton.set_bone_pose(4, breast * head.transform)
	for i in 2:
		var side := side_of(i)
		var bone := _limb[i]
		var upper := pelvis * thigh[i].transform
		var lower := upper * knee[i].transform
		var sole := lower * foot[i].transform
		_skeleton.set_bone_pose(bone, upper)
		_skeleton.set_bone_pose(bone + 1, pelvis * Transform3D(_half(thigh[i].basis), thigh[i].position))
		_skeleton.set_bone_pose(bone + 2, lower)
		_skeleton.set_bone_pose(bone + 3, upper * _mid(knee[i], BULGE))
		_skeleton.set_bone_pose(bone + 4, sole)
		_skeleton.set_bone_pose(bone + 5, sole * Transform3D(Basis(Vector3.RIGHT, toe[i]), TOE))
		var collar := Vector3(side * COLLAR.x, COLLAR.y, COLLAR.z)
		var home := _shoulder_home(side) - collar
		_skeleton.set_bone_pose(bone + 6, breast * Transform3D(Basis(Quaternion(home.normalized(), (shoulder[i].position - collar).normalized())), collar))
		var arm := breast * shoulder[i].transform
		var fore := arm * elbow[i].transform
		var rest := arm_rest(side)
		_skeleton.set_bone_pose(bone + 7, arm)
		_skeleton.set_bone_pose(bone + 8, breast * Transform3D(_half(shoulder[i].basis * rest.inverse()) * rest, shoulder[i].position))
		_skeleton.set_bone_pose(bone + 9, fore)
		_skeleton.set_bone_pose(bone + 10, arm * _mid(elbow[i], BULGE_ARM))
		_skeleton.set_bone_pose(bone + 11, fore * Transform3D(Basis(Vector3.UP, _roll(hand[i].basis.get_rotation_quaternion()) * 0.6), Vector3.ZERO))
		_skeleton.set_bone_pose(bone + 12, fore * hand[i].transform)


## Half of `turn`.
func _half(turn: Basis) -> Basis:
	return Basis(Quaternion.IDENTITY.slerp(turn.get_rotation_quaternion(), 0.5))


## The bone on a hinge: turned half as far, and pushed out of the bend.
func _mid(joint: Node3D, bulge: float) -> Transform3D:
	return Transform3D(_half(joint.basis), joint.position - (Vector3.UP - joint.basis.y) * bulge)


## How much of a turn is about the arm's own line.
static func _roll(turn: Quaternion) -> float:
	return wrapf(2.0 * atan2(turn.y, turn.w), -PI, PI)


func _shoulder_home(side: float) -> Vector3:
	return Vector3(side * shoulder_at, SHOULDER_HEIGHT, 0.0)


## The shoulder blade slides with the arm: forward and in for a reach to the front, up
## for one overhead.
func _set_shoulder(i: int, to: Vector3) -> void:
	var side := side_of(i)
	var way := to / maxf(to.length(), UPPER_ARM)
	var ahead := maxf(0.0, -way.z)
	shoulder[i].position = _shoulder_home(side) + Vector3(-side * SHOULDER_GIVE.x * ahead, SHOULDER_GIVE.y * smoothstep(-0.2, 1.0, way.y),
			-SHOULDER_GIVE.z * ahead + 0.03 * maxf(0.0, way.z))


## Turns the arm bones to point these ways (chest space) by the shortest turn from how
## the body rests, so the sleeves don't wring.
func _point_arm(i: int, upper: Vector3, lower: Vector3) -> void:
	var rest := arm_rest(side_of(i))
	shoulder[i].basis = Basis(Quaternion((rest * Vector3.DOWN).normalized(), upper.normalized())) * rest
	elbow[i].basis = turn_to(shoulder[i].basis.inverse() * lower)


static func arm_rest(side: float) -> Basis:
	return Basis(Vector3.BACK, side * ARMS_OUT)


## A limb (they hang along -Y) pointing along `direction`, its front toward `front`.
static func _hang(direction: Vector3, front: Vector3) -> Basis:
	var y := -direction.normalized()
	var x := front.cross(y).normalized()
	return Basis(x, y, x.cross(y))


## Turns a limb to point along `direction`, the shortest way.
static func turn_to(direction: Vector3) -> Basis:
	if direction.normalized().y > 0.999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.DOWN, direction.normalized()))


func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	joints.append(node)
	return node
