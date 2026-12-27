class_name HumanoidRigComponent
extends SkeletonModifier3D
## Moves the skeleton of a human model from what the character is doing, without
## animation files: the hands hold the weapon wherever the combat code turns it, the
## feet step at the speed the body really moves, the chest follows the blade, the
## cape and clothes come along.
##
## It only poses bones, after the game logic has run. Combat, hit detection and
## collision never read anything from it. Bones carry Mixamo names, so recorded
## animations can replace parts of this later.
##
## All maths here is in skeleton space: +Y up, +Z where the model looks, +X its left.

const PREFIX: String = "mixamorig_"
const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Pinky"]

@export_group("Nodes")
@export var body: CharacterBody3D
## Leans, rolls and topples the whole model.
@export var motion: BodyMotionComponent
## Turns with the character but does not lean: the feet stay flat on its floor.
@export var ground: Node3D
## The node that carries the weapon mesh (blade along +Y).
@export var weapon: Node3D
@export var health: HealthComponent
## While this one casts, the left hand goes to it (optional).
@export var spells: SpellCasterComponent

@export_group("Grip")
## Where the hands hold the weapon, along its +Y (metres).
@export var right_grip: float = 0.08
@export var left_grip: float = -0.18
@export var two_handed: bool = true
## The left hand never comes closer to the right one than this.
@export var hand_width: float = 0.095
## Distance from the palm's bones to the middle of the grip.
@export var palm_gap: float = 0.036
## Degrees each finger joint closes around the grip.
@export var finger_curl: Vector3 = Vector3(58.0, 72.0, 42.0)
@export var thumb_curl: Vector3 = Vector3(18.0, 26.0, 34.0)

@export_group("Stance")
## Foot positions when standing: x outwards, y forwards (metres).
@export var left_foot_stance: Vector2 = Vector2(0.17, 0.17)
@export var right_foot_stance: Vector2 = Vector2(0.18, -0.20)
@export var stance_crouch: float = 0.05
## Chest turned to the weapon side while standing (degrees).
@export var stance_twist: float = 20.0
## Extra chest turn when the blade points to the weapon side / across the body.
@export var twist_to_weapon_side: float = 32.0
@export var twist_across: float = 16.0
@export var stance_lean: float = 7.0
## Lean added when the blade goes from raised to down in front (degrees).
@export var blade_lean: float = 11.0
@export var twist_smoothing: float = 20.0

@export_group("Steps")
## Length of two steps when creeping / at full run (metres).
@export var short_stride: float = 1.0
@export var long_stride: float = 2.7
@export var run_speed: float = 6.0
@export var walk_lift: float = 0.09
@export var run_lift: float = 0.24
@export var walk_bob: float = 0.014
@export var run_bob: float = 0.040
## Feet are this far apart sideways while walking.
@export var track_width: float = 0.10
## Turning on the spot counts as this much walking (metres per radian).
@export var turn_steps: float = 0.35

@export_group("Dazed and rolling")
@export var dazed_lean: float = 20.0
@export var tuck_lean: float = 62.0


class Limb:
	var upper: int
	var middle: int
	var end: int
	var upper_length: float
	var lower_length: float
	## Rest directions the target pose is measured against.
	var upper_dir: Vector3
	var lower_dir: Vector3
	var bend: Vector3
	var side: float


class Hand:
	var limb: Limb
	var clavicle: int
	var frame: Basis  # rest: finger direction, thumb side (index - little finger), palm
	var reach: float  # wrist to the middle of the palm
	var handed: float
	var fingers: Dictionary[int, Quaternion] = {}
	var elbow: Vector3
	var finger_dir: Vector3 = Vector3.ZERO
	var closed: float = 1.0


var _ready_for: Skeleton3D = null
var _rest: Array[Transform3D] = []
var _hips: int
var _spine: Array[int] = []
var _neck: int
var _head: int
var _left_leg: Limb
var _right_leg: Limb
var _left_hand: Hand
var _right_hand: Hand
var _foot_height: float
var _phase: float = 0.0
var _stride_weight: float = 0.0
var _direction: Vector3 = Vector3.BACK
var _twist: float = 0.0
var _lean: float = 0.0
var _hip_yaw: float = 0.0
var _tuck: float = 0.0
var _planted: float = 1.0
var _left_on_weapon: float = 1.0
var _casting: float = 0.0
var _dead: float = 0.0
var _daze: float = 0.0
var _last_yaw: float = 0.0
var _speed: float = 0.0


func _process_modification_with_delta(delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or body == null or weapon == null or ground == null:
		return
	if _ready_for != skeleton:
		_measure(skeleton)
	delta = clampf(delta, 0.0, 0.1)
	_update_state(skeleton, delta)

	var to_skeleton: Transform3D = skeleton.global_transform.affine_inverse()
	var grip: Transform3D = to_skeleton * weapon.global_transform
	grip.basis = grip.basis.orthonormalized()
	# The floor the feet stand on, seen from the (leaning) skeleton.
	var flat: Transform3D = Transform3D(ground.global_basis.orthonormalized() * Basis(Vector3.UP, PI), ground.global_position)
	var floor_frame: Transform3D = Transform3D.IDENTITY.interpolate_with(to_skeleton * flat, _planted)

	var feet: Array[Transform3D] = [_foot_target(_phase, 1.0), _foot_target(_phase + 0.5, -1.0)]
	for i: int in 2:
		feet[i] = floor_frame * feet[i]
	_pose_hips(skeleton, feet)
	_pose_spine(skeleton, grip, delta)
	_pose_leg(skeleton, _left_leg, feet[0])
	_pose_leg(skeleton, _right_leg, feet[1])
	_pose_weapon_hand(skeleton, _right_hand, grip, right_grip, 1.0, Vector3.ZERO, delta)
	_pose_left_arm(skeleton, grip, to_skeleton, delta)
	_pose_head(skeleton)


# --- Measuring the model once -----------------------------------------------------

func _bone(skeleton: Skeleton3D, bone_name: String) -> int:
	var index: int = skeleton.find_bone(PREFIX + bone_name)
	if index < 0:
		push_error("HumanoidRigComponent: bone %s is missing" % bone_name)
	return index


func _measure(skeleton: Skeleton3D) -> void:
	_ready_for = skeleton
	_rest.clear()
	for i: int in skeleton.get_bone_count():
		_rest.append(skeleton.get_bone_global_rest(i))
	_hips = _bone(skeleton, "Hips")
	_spine = [_bone(skeleton, "Spine"), _bone(skeleton, "Spine1"), _bone(skeleton, "Spine2")]
	_neck = _bone(skeleton, "Neck")
	_head = _bone(skeleton, "Head")
	_left_leg = _measure_limb(skeleton, "LeftUpLeg", "LeftLeg", "LeftFoot", 1.0, Vector3(0.0, 0.0, 1.0))
	_right_leg = _measure_limb(skeleton, "RightUpLeg", "RightLeg", "RightFoot", -1.0, Vector3(0.0, 0.0, 1.0))
	_left_hand = _measure_hand(skeleton, "Left", 1.0)
	_right_hand = _measure_hand(skeleton, "Right", -1.0)
	_foot_height = _rest[_left_leg.end].origin.y
	_last_yaw = ground.global_rotation.y


func _measure_limb(skeleton: Skeleton3D, upper: String, middle: String, end: String, side: float, bend: Vector3) -> Limb:
	var limb: Limb = Limb.new()
	limb.upper = _bone(skeleton, upper)
	limb.middle = _bone(skeleton, middle)
	limb.end = _bone(skeleton, end)
	limb.side = side
	var a: Vector3 = _rest[limb.upper].origin
	var b: Vector3 = _rest[limb.middle].origin
	var c: Vector3 = _rest[limb.end].origin
	limb.upper_length = a.distance_to(b)
	limb.lower_length = b.distance_to(c)
	limb.upper_dir = (b - a).normalized()
	limb.lower_dir = (c - b).normalized()
	# Which way the joint points when it bends.
	var line: Vector3 = (c - a).normalized()
	var out: Vector3 = (b - a) - line * (b - a).dot(line)
	limb.bend = (out.normalized() if bend == Vector3.ZERO else bend)
	return limb


func _measure_hand(skeleton: Skeleton3D, side_name: String, side: float) -> Hand:
	var hand: Hand = Hand.new()
	hand.limb = _measure_limb(skeleton, side_name + "Arm", side_name + "ForeArm", side_name + "Hand", side, Vector3.ZERO)
	hand.clavicle = _bone(skeleton, side_name + "Shoulder")
	var wrist: Vector3 = _rest[hand.limb.end].origin
	var knuckle: Vector3 = _rest[_bone(skeleton, side_name + "HandMiddle1")].origin
	var fingers: Vector3 = (knuckle - wrist).normalized()
	var across: Vector3 = _rest[_bone(skeleton, side_name + "HandIndex1")].origin \
			- _rest[_bone(skeleton, side_name + "HandPinky1")].origin
	across = (across - fingers * across.dot(fingers)).normalized()
	var palm: Vector3 = fingers.cross(across)
	# Relaxed fingers already bend a little towards the palm.
	var tip: Vector3 = _rest[_bone(skeleton, side_name + "HandMiddle3")].origin - knuckle
	hand.handed = signf(palm.dot(tip))
	palm *= hand.handed
	hand.frame = Basis(fingers, across, palm)
	hand.reach = wrist.distance_to(knuckle) * 0.80
	hand.elbow = _rest[hand.limb.middle].origin
	var curl_axis: Vector3 = fingers.cross(palm).normalized()
	for finger: String in FINGERS:
		for joint: int in 3:
			_add_curl(skeleton, hand, "%sHand%s%d" % [side_name, finger, joint + 1], curl_axis, finger_curl[joint])
	# The thumb closes over the fingers from the other side.
	var thumb: Vector3 = (_rest[_bone(skeleton, side_name + "HandThumb3")].origin
			- _rest[_bone(skeleton, side_name + "HandThumb1")].origin).normalized()
	var thumb_axis: Vector3 = thumb.cross((palm - across * 0.6).normalized()).normalized()
	for joint: int in 3:
		_add_curl(skeleton, hand, "%sHandThumb%d" % [side_name, joint + 1], thumb_axis, thumb_curl[joint])
	return hand


func _add_curl(skeleton: Skeleton3D, hand: Hand, bone_name: String, axis: Vector3, degrees: float) -> void:
	var index: int = _bone(skeleton, bone_name)
	var local_axis: Vector3 = (_rest[index].basis.inverse() * axis).normalized()
	hand.fingers[index] = skeleton.get_bone_rest(index).basis.get_rotation_quaternion() \
			* Quaternion(local_axis, deg_to_rad(degrees))


# --- What the character is doing ----------------------------------------------------

func _update_state(skeleton: Skeleton3D, delta: float) -> void:
	var is_dead: bool = health != null and health.is_dead()
	var tumbling: bool = motion != null and motion.is_tumbling()
	var fallen: bool = motion != null and motion.is_collapsed()
	_dead = move_toward(_dead, 1.0 if is_dead else 0.0, delta * 3.0)
	_tuck = move_toward(_tuck, 1.0 if tumbling else 0.0, delta * (9.0 if tumbling else 6.0))
	_planted = 0.0 if tumbling or fallen else move_toward(_planted, 1.0, delta * 8.0)
	_daze = move_toward(_daze, 1.0 if motion != null and motion.dazed else 0.0, delta * 4.0)
	_casting = move_toward(_casting, 1.0 if spells != null and spells.is_casting() else 0.0, delta * 7.0)

	var turned: Basis = ground.global_basis.orthonormalized() * Basis(Vector3.UP, PI)
	var velocity: Vector3 = turned.inverse() * body.get_real_velocity()
	velocity.y = 0.0
	var speed: float = 0.0 if fallen else velocity.length()
	_speed = lerpf(_speed, speed, 1.0 - exp(-14.0 * delta))
	if speed > 0.3:
		_direction = _direction.slerp(velocity / speed, 1.0 - exp(-12.0 * delta)) \
				if _direction.dot(velocity / speed) > -0.98 else velocity / speed
		_direction = _direction.normalized()
	var yaw: float = ground.global_rotation.y
	var turn_rate: float = absf(wrapf(yaw - _last_yaw, -PI, PI)) / maxf(delta, 0.001)
	_last_yaw = yaw
	var stepping: float = maxf(_speed, minf(turn_rate, 6.0) * turn_steps if _speed < 0.5 else 0.0)
	_stride_weight = move_toward(_stride_weight, clampf(stepping / 0.9, 0.0, 1.0), delta * 7.0)
	if _stride_weight > 0.01:
		_phase = fposmod(_phase + stepping / _stride_length() * delta, 1.0)
	# Hips turn into a sideways step, so the legs do not cross.
	var heading: float = atan2(_direction.x, _direction.z)
	if absf(heading) > PI * 0.55:
		heading = wrapf(heading + PI, -PI, PI)
	heading = clampf(heading, -0.75, 0.75) * _stride_weight * clampf(_speed, 0.0, 1.0)
	_hip_yaw = lerpf(_hip_yaw, heading, 1.0 - exp(-10.0 * delta))


func _run_ratio() -> float:
	return clampf(_speed / run_speed, 0.0, 1.0)


func _stride_length() -> float:
	return lerpf(short_stride, long_stride, sqrt(_run_ratio()))


## Share of a step cycle a foot spends on the ground.
func _ground_share() -> float:
	return lerpf(0.62, 0.36, _run_ratio())


## Ankle position and foot direction on the floor for one leg. side: 1 left, -1 right.
func _foot_target(phase: float, side: float) -> Transform3D:
	var stance: Vector2 = left_foot_stance if side > 0.0 else right_foot_stance
	var standing: Vector3 = Vector3(stance.x * side, 0.0, stance.y)
	var ratio: float = _run_ratio()
	var on_ground: float = _ground_share()
	var half: float = _stride_length() * on_ground * 0.5
	phase = fposmod(phase, 1.0)
	var along: float = 0.0
	var lift: float = 0.0
	var pitch: float = 0.0  # + = toes down
	if phase < on_ground:
		var t: float = phase / on_ground
		along = half * (1.0 - 2.0 * t)
		pitch = -18.0 * (1.0 - smoothstep(0.0, 0.18, t)) + lerpf(26.0, 40.0, ratio) * smoothstep(0.62, 1.0, t)
	else:
		var t: float = (phase - on_ground) / (1.0 - on_ground)
		along = lerpf(-half, half, smoothstep(0.0, 1.0, t))
		lift = sin(pow(t, 0.85) * PI) * lerpf(walk_lift, run_lift, ratio)
		pitch = lerpf(lerpf(26.0, 40.0, ratio), -18.0, smoothstep(0.0, 0.85, t))
	var walking: Vector3 = _direction * along * clampf(_speed / 0.9, 0.15, 1.0) \
			+ Vector3(side * track_width, lift, 0.0).rotated(Vector3.UP, _hip_yaw)
	var spot: Vector3 = standing.lerp(walking, _stride_weight)
	pitch *= _stride_weight * clampf(_speed / 1.5, 0.0, 1.0)
	# On the ball of the foot the heel comes up.
	spot.y += _foot_height + maxf(sin(deg_to_rad(pitch)), 0.0) * 0.13
	var yaw: float = lerpf(deg_to_rad(16.0 if side > 0.0 else -34.0), _hip_yaw + side * 0.08, _stride_weight)
	var turn: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
	# Rolled up: knees to the chest.
	var hips: float = _rest[_hips].origin.y
	spot = spot.lerp(Vector3(side * 0.13, hips * 0.52, 0.16), _tuck)
	# Lying: the legs fall apart, one knee a little bent.
	spot = spot.lerp(Vector3(side * 0.20, _foot_height + (0.10 if side > 0.0 else 0.02), 0.05), _dead)
	return Transform3D(turn, spot)


# --- Posing -------------------------------------------------------------------------

func _pose_hips(skeleton: Skeleton3D, feet: Array[Transform3D]) -> void:
	var ratio: float = _run_ratio()
	var rest: Transform3D = _rest[_hips]
	var turn: float = lerpf(-deg_to_rad(stance_twist) * 0.45, _hip_yaw + sin(_phase * TAU) * deg_to_rad(7.0), _stride_weight)
	turn *= 1.0 - _dead
	var pose: Transform3D = Transform3D(Basis(Vector3.UP, turn) * rest.basis, rest.origin)
	var bob: float = -lerpf(walk_bob, run_bob, ratio) * cos((_phase - _ground_share() * 0.5) * TAU * 2.0)
	pose.origin.y += bob * _stride_weight - (stance_crouch + ratio * 0.03) * (1.0 - _dead) - _daze * 0.05 - _tuck * 0.12
	# Weight between the feet while standing.
	if _tuck < 0.5 and _dead < 0.5:
		var middle: Vector3 = (feet[0].origin + feet[1].origin) * 0.5
		pose.origin.x += clampf(middle.x, -0.12, 0.12) * 0.7 * (1.0 - _stride_weight)
		pose.origin.z += clampf(middle.z, -0.12, 0.12) * 0.7 * (1.0 - _stride_weight)
	# Sink until both feet can be reached.
	var limbs: Array[Limb] = [_left_leg, _right_leg]
	for i: int in 2:
		var joint: Vector3 = pose * (rest.affine_inverse() * _rest[limbs[i].upper].origin)
		var gap: Vector3 = joint - feet[i].origin
		var length: float = (limbs[i].upper_length + limbs[i].lower_length) * 0.992
		var flat: float = minf(Vector2(gap.x, gap.z).length(), length * 0.95)
		pose.origin.y -= clampf(gap.y - sqrt(length * length - flat * flat), 0.0, 0.35)
	skeleton.set_bone_global_pose(_hips, pose)


func _pose_spine(skeleton: Skeleton3D, grip: Transform3D, delta: float) -> void:
	var blade: Vector3 = grip.basis.y
	var alive: float = 1.0 - _dead
	var twist: float = -stance_twist
	twist += blade.x * (twist_across if blade.x > 0.0 else twist_to_weapon_side)
	var lean: float = stance_lean - blade.y * blade_lean * (1.0 if blade.z < 0.35 else 0.4)
	lean += _daze * dazed_lean
	var weight: float = 1.0 - exp(-twist_smoothing * delta)
	_twist = lerpf(_twist, twist * alive, weight)
	_lean = lerpf(_lean, lean * alive, weight)
	var total_twist: float = _twist * lerpf(1.0, 0.75, _casting) - rad_to_deg(sin(_phase * TAU) * 0.10 * _stride_weight * alive)
	var total_lean: float = lerpf(_lean, tuck_lean, _tuck)
	for i: int in _spine.size():
		var share: float = [0.25, 0.35, 0.40][i]
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(total_twist * share)) * Basis(Vector3.RIGHT, deg_to_rad(total_lean * share))
		_turn_bone(skeleton, _spine[i], turn)


func _pose_head(skeleton: Skeleton3D) -> void:
	# The eyes stay on what is in front, whatever the chest does.
	var up: Basis = skeleton.get_bone_global_pose(_head).basis * _rest[_head].basis.inverse()
	var level: Basis = Basis(Vector3.RIGHT, deg_to_rad(4.0 + 22.0 * _daze + 38.0 * _tuck))
	var amount: float = 0.85 * (1.0 - _dead)
	var correction: Quaternion = Quaternion.IDENTITY.slerp(
			level.get_rotation_quaternion() * up.orthonormalized().get_rotation_quaternion().inverse(), amount)
	_turn_bone(skeleton, _neck, Basis(Quaternion.IDENTITY.slerp(correction, 0.45)))
	_turn_bone(skeleton, _head, Basis(Quaternion.IDENTITY.slerp(correction, 0.55)))


func _pose_leg(skeleton: Skeleton3D, limb: Limb, foot: Transform3D) -> void:
	var pole: Vector3 = Vector3(limb.side * 0.16, 0.0, 1.0)
	var hips: Basis = skeleton.get_bone_global_pose(_hips).basis * _rest[_hips].basis.inverse()
	pole = (hips.slerp(foot.basis.orthonormalized(), 0.4) if _tuck < 0.5 else hips) * pole
	_solve(skeleton, limb, foot.origin, pole)
	skeleton.set_bone_global_pose(limb.end, Transform3D(foot.basis * _rest[limb.end].basis,
			skeleton.get_bone_global_pose(limb.end).origin))


func _pose_left_arm(skeleton: Skeleton3D, grip: Transform3D, to_skeleton: Transform3D, delta: float) -> void:
	var hold: float = left_grip
	var wanted: float = 0.0
	if two_handed and _casting <= 0.0 and _dead <= 0.0:
		# As low on the grip as the arm can reach; no reach at all, no left hand.
		var shoulder: Vector3 = skeleton.get_bone_global_pose(_left_hand.limb.upper).origin
		var arm: float = (_left_hand.limb.upper_length + _left_hand.limb.lower_length) + _left_hand.reach * 0.75 + 0.05
		for i: int in 5:
			hold = lerpf(left_grip, right_grip - hand_width, float(i) / 4.0)
			if (grip * Vector3(0.0, hold, 0.0)).distance_to(shoulder) < arm:
				wanted = 1.0
				break
	_left_on_weapon = move_toward(_left_on_weapon, wanted, delta * 9.0)
	var free: Vector3 = _free_hand_target(skeleton)
	if _casting > 0.0:
		free = free.lerp(to_skeleton * spells.global_position + Vector3(0.0, -0.03, -0.10), smoothstep(0.0, 1.0, _casting))
	_pose_weapon_hand(skeleton, _left_hand, grip, hold, smoothstep(0.0, 1.0, _left_on_weapon), free, delta)


## Where an empty left hand hangs: beside the hip, swinging against the left leg, or
## held up in front as a counterweight on guard.
func _free_hand_target(skeleton: Skeleton3D) -> Vector3:
	var shoulder: Vector3 = skeleton.get_bone_global_pose(_left_hand.limb.upper).origin
	var arm: float = _left_hand.limb.upper_length + _left_hand.limb.lower_length
	var swing: float = -cos(_phase * TAU) * lerpf(0.16, 0.34, _run_ratio()) * _stride_weight
	var hanging: Vector3 = shoulder + Vector3(0.13, -arm * lerpf(0.90, 0.74, _run_ratio()), 0.12 + swing)
	return hanging.lerp(shoulder + Vector3(0.28, -arm * 0.35, 0.18), _dead)


## Puts one hand on the grip (hold = 1) or to `free` (hold = 0) and closes the fingers.
func _pose_weapon_hand(skeleton: Skeleton3D, hand: Hand, grip: Transform3D, along: float, hold: float,
		free: Vector3, delta: float) -> void:
	var limb: Limb = hand.limb
	var hilt: Vector3 = grip.basis.y
	var point: Vector3 = grip * Vector3(0.0, along, 0.0)
	# Fingers go around the grip away from the elbow, tilted a little along it, the
	# way a hammer is held.
	var forearm: Vector3 = (point - hand.elbow).normalized()
	var around: Vector3 = forearm - hilt * forearm.dot(hilt)
	if hand.finger_dir == Vector3.ZERO:
		hand.finger_dir = around.normalized()
	var last: Vector3 = (hand.finger_dir - hilt * hand.finger_dir.dot(hilt)).normalized()
	if around.length() > 0.05:
		last = last.lerp(around.normalized(), (1.0 - exp(-24.0 * delta)) * clampf(around.length() * 2.0, 0.0, 1.0)).normalized()
	hand.finger_dir = last
	var tilt: float = clampf(asin(clampf(forearm.dot(hilt), -1.0, 1.0)), deg_to_rad(-28.0), deg_to_rad(38.0))
	var fingers: Vector3 = last * cos(tilt) + hilt * sin(tilt)
	var across: Vector3 = hilt * cos(tilt) - last * sin(tilt)
	var palm: Vector3 = fingers.cross(across) * hand.handed
	var turn: Basis = Basis(fingers, across, palm) * hand.frame.inverse()
	var wrist: Vector3 = point - fingers * hand.reach - palm * palm_gap

	if hold < 1.0:
		var loose_dir: Vector3 = (free - hand.elbow).normalized()
		var chest: Basis = skeleton.get_bone_global_pose(_spine[2]).basis * _rest[_spine[2]].basis.inverse()
		var loose: Basis = Basis(Quaternion((chest * hand.frame.x).normalized(), loose_dir)) * chest
		wrist = free.lerp(wrist, hold)
		turn = Basis(loose.orthonormalized().get_rotation_quaternion().slerp(turn.orthonormalized().get_rotation_quaternion(), hold))

	_reach_with_shoulder(skeleton, hand, wrist)
	var raised: float = clampf((wrist.y - skeleton.get_bone_global_pose(limb.upper).origin.y) / 0.4, 0.0, 1.0)
	var pole: Vector3 = Vector3(limb.side * lerpf(0.55, 0.9, raised), lerpf(-1.0, -0.35, raised), lerpf(-0.45, 0.25, raised))
	_solve(skeleton, limb, wrist, pole)
	hand.elbow = skeleton.get_bone_global_pose(limb.middle).origin
	skeleton.set_bone_global_pose(limb.end, Transform3D(turn.orthonormalized() * _rest[limb.end].basis,
			skeleton.get_bone_global_pose(limb.end).origin))
	var spell_hand: float = _casting if limb.side > 0.0 else 0.0
	var closed: float = lerpf(lerpf(0.30, 0.05, spell_hand), 1.0, hold)
	for bone: int in hand.fingers:
		skeleton.set_bone_pose_rotation(bone,
				skeleton.get_bone_rest(bone).basis.get_rotation_quaternion().slerp(hand.fingers[bone], closed))


## The shoulder blade helps when the arm alone is nearly stretched.
func _reach_with_shoulder(skeleton: Skeleton3D, hand: Hand, wrist: Vector3) -> void:
	var limb: Limb = hand.limb
	var root: Vector3 = skeleton.get_bone_global_pose(hand.clavicle).origin
	var joint: Vector3 = skeleton.get_bone_global_pose(limb.upper).origin
	var stretch: float = joint.distance_to(wrist) / (limb.upper_length + limb.lower_length)
	var help: float = smoothstep(0.72, 1.02, stretch) * 0.42
	if help <= 0.0:
		return
	var swing: Quaternion = Quaternion((joint - root).normalized(), (wrist - root).normalized())
	_turn_bone(skeleton, hand.clavicle, Basis(Quaternion.IDENTITY.slerp(swing, help)))


## Two-bone inverse kinematics: bends the limb so that its end lands on `target`,
## with the joint pointing towards `pole`.
func _solve(skeleton: Skeleton3D, limb: Limb, target: Vector3, pole: Vector3) -> void:
	var root: Vector3 = skeleton.get_bone_global_pose(limb.upper).origin
	var line: Vector3 = target - root
	var a: float = limb.upper_length
	var b: float = limb.lower_length
	var distance: float = clampf(line.length(), absf(a - b) + 0.02, (a + b) * 0.998)
	var axis: Vector3 = line.normalized()
	var out: Vector3 = pole - axis * pole.dot(axis)
	out = out.normalized() if out.length() > 0.001 else axis.cross(Vector3.RIGHT).normalized()
	var angle: float = acos(clampf((a * a + distance * distance - b * b) / (2.0 * a * distance), -1.0, 1.0))
	var upper_dir: Vector3 = axis * cos(angle) + out * sin(angle)
	var joint: Vector3 = root + upper_dir * a
	var lower_dir: Vector3 = (root + axis * distance - joint).normalized()
	skeleton.set_bone_global_pose(limb.upper, Transform3D(
			_aim(limb.upper_dir, limb.bend, upper_dir, out) * _rest[limb.upper].basis, root))
	skeleton.set_bone_global_pose(limb.middle, Transform3D(
			_aim(limb.lower_dir, limb.bend, lower_dir, out) * _rest[limb.middle].basis, joint))


## The rotation that turns one direction (and what is beside it) into another.
func _aim(from: Vector3, from_side: Vector3, to: Vector3, to_side: Vector3) -> Basis:
	return _frame(to, to_side) * _frame(from, from_side).inverse()


func _frame(forward: Vector3, side: Vector3) -> Basis:
	var right: Vector3 = (side - forward * side.dot(forward)).normalized()
	return Basis(forward, right, forward.cross(right))


## Turns a bone (and everything on it) in skeleton space around its own joint.
func _turn_bone(skeleton: Skeleton3D, bone: int, turn: Basis) -> void:
	var pose: Transform3D = skeleton.get_bone_global_pose(bone)
	skeleton.set_bone_global_pose(bone, Transform3D(turn * pose.basis, pose.origin))
