@tool
extends EnemyAction
## Closes in until `distance` from the target: runs when far, walks when near.

@export var distance: float = 3.4
## Runs while farther than this, walks below it.
@export var run_beyond: float = 5.0
## Gives up (FAILURE) after this many seconds. 0 = never.
@export var give_up_time: float = 0.0


func _generate_name() -> String:
	return "Approach target to %.1f m" % distance


func _tick(_delta: float) -> Status:
	if get_target() == null:
		return FAILURE
	var remaining: float = to_target().length()
	if remaining <= distance:
		enemy.face(to_target())
		return SUCCESS
	if give_up_time > 0.0 and elapsed_time > give_up_time:
		return FAILURE
	enemy.move_to(get_target().global_position, enemy.run_speed if remaining > run_beyond else enemy.walk_speed * 1.5)
	return RUNNING
