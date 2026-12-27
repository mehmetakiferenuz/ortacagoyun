@tool
extends EnemyAction
## Circles around the target at arm's length for a moment, weapon up, looking for
## an opening. Changes direction when something is in the way.

@export var time_min: float = 0.8
@export var time_max: float = 2.2
## Distance he tries to keep.
@export var preferred_distance: float = 3.2
## Stops circling when the target gets farther away than this.
@export var leave_distance: float = 5.0

var _duration: float = 1.0
var _side: float = 1.0
## elapsed_time of the last change of direction.
var _turned_at: float = 0.0


func _generate_name() -> String:
	return "Circle target %.1f-%.1fs" % [time_min, time_max]


func _enter() -> void:
	_duration = randf_range(time_min, time_max)
	_side = 1.0 if randf() < 0.5 else -1.0
	_turned_at = 0.0


func _tick(_delta: float) -> Status:
	if get_target() == null:
		return FAILURE
	var offset: Vector3 = to_target()
	if elapsed_time >= _duration or offset.length() > leave_distance:
		return SUCCESS
	if enemy.is_on_wall() and elapsed_time - _turned_at > 0.4:
		_side = -_side
		_turned_at = elapsed_time
	var forward: Vector3 = offset.normalized()
	var sideways: Vector3 = forward.cross(Vector3.UP) * _side
	# Drifts in or out to hold the distance.
	var correction: float = clampf(offset.length() - preferred_distance, -1.0, 1.0)
	enemy.move_along(sideways + forward * correction, enemy.strafe_speed)
	enemy.face(offset)
	return RUNNING
