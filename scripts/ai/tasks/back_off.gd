@tool
extends EnemyAction
## Steps back from the target, still facing him, to catch his breath.

@export var time_min: float = 0.6
@export var time_max: float = 1.2
## Far enough: stops here.
@export var safe_distance: float = 4.5

var _duration: float = 1.0


func _generate_name() -> String:
	return "Back off %.1f-%.1fs" % [time_min, time_max]


func _enter() -> void:
	_duration = randf_range(time_min, time_max)


func _tick(_delta: float) -> Status:
	if get_target() == null:
		return FAILURE
	var offset: Vector3 = to_target()
	if elapsed_time >= _duration or offset.length() >= safe_distance:
		return SUCCESS
	enemy.move_along(-offset, enemy.strafe_speed * 1.2)
	enemy.face(offset)
	return RUNNING
