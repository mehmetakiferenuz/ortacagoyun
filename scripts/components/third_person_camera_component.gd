class_name ThirdPersonCameraComponent
extends Node
## Drives a Phantom Camera (THIRD_PERSON follow mode) with mouse / right stick,
## and swings it behind the player towards the lock-on target while locked.

@export var pcam: PhantomCamera3D
@export var lock_on: LockOnComponent

@export_group("Look")
@export var mouse_sensitivity: float = 0.12  # degrees per pixel
@export var stick_sensitivity: float = 160.0  # degrees per second
@export var min_pitch_degrees: float = -70.0
@export var max_pitch_degrees: float = 35.0
@export var start_pitch_degrees: float = -15.0

@export_group("Lock-on")
@export var lock_on_pitch_degrees: float = -18.0
## Higher = camera snaps behind the player faster while locked.
@export var lock_on_turn_speed: float = 8.0

## While locked on, the camera looks past the hero's shoulder from this far to the
## side (negative = left shoulder, away from his sword), so his broad back does not
## hide what the enemy is about to do.
@export var lock_on_shoulder_degrees: float = -32.0

@export_group("Close-up (finisher)")
## Camera distance during a finisher, as a share of the normal distance.
@export_range(0.3, 1.0) var close_up_distance: float = 0.72
## Higher = moves in and out faster.
@export var close_up_speed: float = 5.0

## Set by the owner while the camera should move in on the action.
var close_up: bool = false

var _normal_distance: float = 0.0
var _yaw: float = 0.0
## Part of _yaw that currently comes from the shoulder view (radians).
var _shoulder: float = 0.0
var _pitch: float = 0.0
## The Phantom Camera builds its spring arm in its own _ready(); wait for it.
var _camera_ready: bool = false


func _ready() -> void:
	_pitch = deg_to_rad(start_pitch_degrees)
	_capture_mouse(true)
	if pcam == null:
		push_error("ThirdPersonCameraComponent: pcam is not assigned")
		return
	if not pcam.is_node_ready():
		await pcam.ready
	_yaw = pcam.get_third_person_rotation().y
	_normal_distance = pcam.get_spring_length()
	_camera_ready = true
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _is_locked():
			return
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_yaw -= deg_to_rad(motion.relative.x * mouse_sensitivity)
		_pitch -= deg_to_rad(motion.relative.y * mouse_sensitivity)
	elif event.is_action_pressed(&"pause"):
		_capture_mouse(false)
	elif event is InputEventMouseButton and event.is_pressed() \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capture_mouse(true)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_update_close_up(delta)
	if _is_locked():
		_track_target(delta)
	else:
		_shoulder = lerpf(_shoulder, 0.0, 1.0 - exp(-lock_on_turn_speed * delta))
		var stick: Vector2 = Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
		_yaw -= deg_to_rad(stick.x * stick_sensitivity * delta)
		_pitch -= deg_to_rad(stick.y * stick_sensitivity * delta)
	_apply()


## Horizontal camera yaw in radians; the player moves relative to this.
## The shoulder view is left out, so "forward" still leads straight to the target.
func get_yaw() -> float:
	return _yaw - _shoulder


## Flat forward direction of the camera (for movement and target picking).
func get_flat_forward() -> Vector3:
	return Vector3(-sin(get_yaw()), 0.0, -cos(get_yaw()))


func _update_close_up(delta: float) -> void:
	if not _camera_ready:
		return
	var wanted: float = _normal_distance * (close_up_distance if close_up else 1.0)
	var current: float = pcam.get_spring_length()
	if not is_equal_approx(current, wanted):
		pcam.set_spring_length(lerpf(current, wanted, 1.0 - exp(-close_up_speed * delta)))


func _track_target(delta: float) -> void:
	var from: Vector3 = lock_on.global_position
	var to_target: Vector3 = lock_on.current_target.global_position - from
	to_target.y = 0.0
	if to_target.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-to_target.x, -to_target.z)
	var weight: float = 1.0 - exp(-lock_on_turn_speed * delta)
	var shoulder: float = deg_to_rad(lock_on_shoulder_degrees)
	_shoulder = lerpf(_shoulder, shoulder, weight)
	_yaw = lerp_angle(_yaw, target_yaw + shoulder, weight)
	_pitch = lerpf(_pitch, deg_to_rad(lock_on_pitch_degrees), weight)


func _apply() -> void:
	_pitch = clampf(_pitch, deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))
	_yaw = wrapf(_yaw, -PI, PI)
	if _camera_ready:
		pcam.set_third_person_rotation(Vector3(_pitch, _yaw, 0.0))


func _is_locked() -> bool:
	return lock_on != null and lock_on.is_locked()


func _capture_mouse(capture: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
