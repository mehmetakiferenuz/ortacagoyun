@tool
extends EnemyAction
## Nobody around: walks back to his post if he strayed, then stands there and
## looks around now and then.

@export var arrive_distance: float = 0.6
@export var look_time_min: float = 2.0
@export var look_time_max: float = 5.0
## How far to each side he turns while looking around (degrees).
@export var look_angle_degrees: float = 55.0

var _look_direction: Vector3 = Vector3.ZERO
var _look_left: float = 0.0
var _arrived: bool = true


func _generate_name() -> String:
	return "Guard post"


func _enter() -> void:
	_look_left = 0.0


func _tick(delta: float) -> Status:
	var distance: float = enemy.distance_to(enemy.home.origin)
	# Walks all the way back, but is not bothered by being nudged a little.
	_arrived = distance <= (arrive_distance * 3.0 if _arrived else arrive_distance)
	if not _arrived:
		enemy.move_to(enemy.home.origin, enemy.walk_speed)
		return RUNNING
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = randf_range(look_time_min, look_time_max)
		var angle: float = deg_to_rad(randf_range(-look_angle_degrees, look_angle_degrees))
		_look_direction = -enemy.home.basis.z.rotated(Vector3.UP, angle)
	# Slow turns: he is bored, not alarmed.
	enemy.face(enemy.get_facing().slerp(_look_direction.normalized(), 0.15))
	return RUNNING
