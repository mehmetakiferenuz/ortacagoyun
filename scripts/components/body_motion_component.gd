class_name BodyMotionComponent
extends Node3D
## Procedural motion of the whole body (HumanoidRigComponent moves the limbs).
## Sits between Visual and the meshes and only moves the look, never collision:
##   - leans forward when speeding up, back when braking, forward while running
##   - banks into turns
##   - bobs up and down with each step
##   - tumbles through a full forward roll when dodging
##   - sways on his feet while dazed
##   - rocks away from a blow (flinch) and topples over when killed (collapse)

@export var body: CharacterBody3D

@export_group("Lean")
## Degrees of pitch per m/s² of forward acceleration.
@export var lean_per_acceleration: float = 0.9
## Extra forward lean at full sprint speed (degrees).
@export var run_lean_degrees: float = 7.0
## Degrees of bank per (rad/s turn rate × m/s speed).
@export var bank_per_turn: float = 2.2
@export var max_lean_degrees: float = 12.0
## How quickly the lean follows its target (higher = stiffer).
@export var lean_smoothing: float = 9.0
@export var reference_sprint_speed: float = 6.2

@export_group("Step bob")
@export var bob_height: float = 0.05
## Steps per metre travelled.
@export var steps_per_metre: float = 0.75

@export_group("Roll")
## Height of the body centre the roll turns around.
@export var roll_pivot_height: float = 1.0

@export_group("Hit reactions")
## Time to rock away from a blow, then time to straighten up again (seconds).
@export var flinch_out_time: float = 0.07
@export var flinch_back_time: float = 0.32
## How long a killed character takes to hit the ground.
@export var collapse_time: float = 0.6
## Half the body's thickness: how high the body axis lies once it is on the ground.
@export var lying_height: float = 0.4
## The weapon he holds: it drops flat beside the body (optional).
@export var weapon: Node3D
## Where its grip ends up: share of the way from feet to head, metres to the side.
@export var dropped_weapon_spot: Vector2 = Vector2(0.95, 0.42)
@export var dropped_weapon_height: float = 0.05

@export_group("Dazed")
## Sideways sway while reeling (degrees), and how often per second.
@export var daze_sway_degrees: float = 4.0
@export var daze_sways_per_second: float = 0.9

## Set by the owner while the character reels, open to a finisher.
var dazed: bool = false

var _daze_amount: float = 0.0
var _daze_phase: float = 0.0
var _pitch: float = 0.0
var _bank: float = 0.0
var _bob_phase: float = 0.0
var _bob_offset: float = 0.0
var _last_velocity: Vector3 = Vector3.ZERO
var _last_yaw: float = 0.0
var _roll_time: float = -1.0
var _roll_duration: float = 0.5
var _roll_axis_world: Vector3 = Vector3.RIGHT
var _roll_full: bool = true
var _flinch_time: float = -1.0
var _flinch_axis: Vector3 = Vector3.RIGHT
var _flinch_angle: float = 0.0
var _collapse_elapsed: float = -1.0
var _collapse_axis: Vector3 = Vector3.RIGHT
var _weapon_held: Transform3D
var _weapon_dropped: Transform3D


func _ready() -> void:
	_last_yaw = get_parent_node_3d().global_rotation.y


func is_rolling() -> bool:
	return _roll_time >= 0.0


## True during a full roll (head over heels), false during a hop backwards.
func is_tumbling() -> bool:
	return is_rolling() and _roll_full


## Tumbles the body once along `direction` (world, flat) over `duration` seconds.
func play_roll(direction: Vector3, duration: float) -> void:
	_roll_axis_world = Vector3.UP.cross(direction.normalized()).normalized()
	_roll_duration = maxf(duration, 0.05)
	_roll_full = true
	_roll_time = 0.0


## A quick hop backwards: the body rocks back and crouches, no tumble.
func play_backstep(duration: float) -> void:
	_roll_duration = maxf(duration, 0.05)
	_roll_full = false
	_roll_time = 0.0


## Rocks the body away from a blow. `push` is the world direction of the blow.
func play_flinch(push: Vector3, degrees: float) -> void:
	_flinch_axis = _tilt_axis(push)
	_flinch_angle = deg_to_rad(degrees)
	_flinch_time = 0.0


## Topples the body over along `push` and leaves it on the ground until stand_up().
func collapse(push: Vector3) -> void:
	_collapse_axis = _tilt_axis(push)
	_collapse_elapsed = 0.0
	_roll_time = -1.0
	if weapon != null:
		_plan_weapon_drop()


func is_collapsed() -> bool:
	return _collapse_elapsed >= 0.0


## Finds where the weapon comes to rest, seen from the parent (floor at y = 0).
func _plan_weapon_drop() -> void:
	_weapon_held = weapon.transform
	var along: Vector3 = _collapse_axis.cross(Vector3.UP).normalized()  # feet to head
	var side: Vector3 = along.cross(Vector3.UP)
	if side.dot(transform * _weapon_held.origin) < 0.0:
		side = -side
	var blade: Vector3 = (side * 0.45 - along).normalized()  # past the feet, away from the legs
	_weapon_dropped = Transform3D(Basis(Vector3.UP, blade, Vector3.UP.cross(blade)),
			along * dropped_weapon_spot.x + side * dropped_weapon_spot.y + Vector3.UP * dropped_weapon_height)


## Clears every pose at once (respawn).
func stand_up() -> void:
	if weapon != null and is_collapsed():
		weapon.position = _weapon_held.origin  # its turn is up to the combat code
	_collapse_elapsed = -1.0
	_daze_amount = 0.0
	_flinch_time = -1.0
	_roll_time = -1.0
	_pitch = 0.0
	_bank = 0.0
	_last_velocity = Vector3.ZERO
	transform = Transform3D.IDENTITY


## Local axis that tips the top of the body towards `push` (backwards if zero).
func _tilt_axis(push: Vector3) -> Vector3:
	var parent_basis: Basis = get_parent_node_3d().global_basis.orthonormalized()
	var flat: Vector3 = Vector3(push.x, 0.0, push.z)
	if flat.length_squared() < 0.0001:
		flat = parent_basis.z
	return (parent_basis.inverse() * Vector3.UP.cross(flat.normalized())).normalized()


func _process_collapse(delta: float) -> void:
	_collapse_elapsed = minf(_collapse_elapsed + delta, collapse_time)
	var t: float = _collapse_elapsed / maxf(collapse_time, 0.01)
	# Falls like a tree: slow to tip over, fast into the ground.
	var angle: float = deg_to_rad(90.0) * t * t
	transform = Transform3D(Basis(_collapse_axis, angle), Vector3(0.0, sin(angle) * lying_height, 0.0))
	if weapon != null:
		var held: Transform3D = transform * _weapon_held
		weapon.transform = transform.affine_inverse() * held.interpolate_with(_weapon_dropped, t * t)


func _get_flinch(delta: float) -> Basis:
	if _flinch_time < 0.0:
		return Basis.IDENTITY
	_flinch_time += delta
	var amount: float = 0.0
	if _flinch_time < flinch_out_time:
		amount = ease(_flinch_time / flinch_out_time, 0.4)
	else:
		var back: float = (_flinch_time - flinch_out_time) / maxf(flinch_back_time, 0.01)
		if back >= 1.0:
			_flinch_time = -1.0
			return Basis.IDENTITY
		amount = 1.0 - smoothstep(0.0, 1.0, back)
	return Basis(_flinch_axis, _flinch_angle * amount)


func _get_daze(delta: float) -> Basis:
	_daze_amount = move_toward(_daze_amount, 1.0 if dazed else 0.0, delta * 5.0)
	if _daze_amount <= 0.0:
		_daze_phase = 0.0
		return Basis.IDENTITY
	_daze_phase += delta * daze_sways_per_second * TAU
	return Basis(Vector3.BACK, deg_to_rad(daze_sway_degrees) * sin(_daze_phase) * _daze_amount)


func _physics_process(delta: float) -> void:
	if body == null or delta <= 0.0:
		return
	if is_collapsed():
		_process_collapse(delta)
		return
	var velocity: Vector3 = Vector3(body.velocity.x, 0.0, body.velocity.z)
	var accel: Vector3 = (velocity - _last_velocity) / delta
	_last_velocity = velocity
	var parent: Node3D = get_parent_node_3d()
	var yaw: float = parent.global_rotation.y
	var yaw_rate: float = wrapf(yaw - _last_yaw, -PI, PI) / delta
	_last_yaw = yaw

	var forward: Vector3 = -parent.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var speed: float = velocity.length()

	# Target lean: forward with acceleration and running speed, bank into turns.
	var forward_accel: float = accel.dot(forward)
	var target_pitch: float = -forward_accel * lean_per_acceleration \
			- run_lean_degrees * clampf(velocity.dot(forward) / reference_sprint_speed, 0.0, 1.0)
	var target_bank: float = yaw_rate * speed * bank_per_turn
	target_pitch = clampf(target_pitch, -max_lean_degrees, max_lean_degrees)
	target_bank = clampf(target_bank, -max_lean_degrees, max_lean_degrees)
	var weight: float = 1.0 - exp(-lean_smoothing * delta)
	_pitch = lerpf(_pitch, target_pitch, weight)
	_bank = lerpf(_bank, target_bank, weight)

	# Two bobs per step cycle (left foot, right foot).
	if body.is_on_floor() and speed > 0.3:
		_bob_phase += speed * steps_per_metre * PI * delta
		_bob_offset = absf(sin(_bob_phase)) * bob_height * clampf(speed / 3.6, 0.0, 1.4)
	else:
		_bob_offset = lerpf(_bob_offset, 0.0, weight)

	var lean_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(_pitch), 0.0, deg_to_rad(_bank)))
	var result: Transform3D = Transform3D(lean_basis, Vector3(0.0, _bob_offset, 0.0))

	if is_rolling():
		_roll_time += delta
		var t: float = clampf(_roll_time / _roll_duration, 0.0, 1.0)
		var tumble: Basis
		var dip: float
		if _roll_full:
			var angle: float = TAU * ease(t, -1.8)  # quick in the middle, soft at both ends
			var axis_local: Vector3 = (parent.global_basis.inverse() * _roll_axis_world).normalized()
			tumble = Basis(axis_local, angle)
			dip = sin(t * PI) * 0.35  # dip a little so it reads as a roll
		else:
			# Backstep: rock back (positive pitch tips the top toward +Z) and crouch.
			tumble = Basis(Vector3.RIGHT, deg_to_rad(14.0) * sin(t * PI))
			dip = sin(t * PI) * 0.15
		var pivot: Vector3 = Vector3(0.0, roll_pivot_height, 0.0)
		result = Transform3D(tumble, pivot - tumble * pivot - Vector3(0.0, dip, 0.0))
		if t >= 1.0:
			_roll_time = -1.0

	# Tilted from the feet, on top of everything else.
	transform = Transform3D(_get_flinch(delta) * _get_daze(delta), Vector3.ZERO) * result


## Current lean in degrees (pitch, bank) for tests and debugging.
func get_lean_degrees() -> Vector2:
	return Vector2(_pitch, _bank)
