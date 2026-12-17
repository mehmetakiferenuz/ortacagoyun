class_name PlayerBodyMotion
extends Node3D
## Procedural body motion for the placeholder hero (until real animations come).
## Sits between Visual and the meshes and only moves the look, never collision:
##   - leans forward when speeding up, back when braking, forward while running
##   - banks into turns
##   - bobs up and down with each step
##   - tumbles through a full forward roll when dodging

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


func _ready() -> void:
	_last_yaw = get_parent_node_3d().global_rotation.y


func is_rolling() -> bool:
	return _roll_time >= 0.0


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


func _physics_process(delta: float) -> void:
	if body == null or delta <= 0.0:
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

	transform = result


## Current lean in degrees (pitch, bank) for tests and debugging.
func get_lean_degrees() -> Vector2:
	return Vector2(_pitch, _bank)
