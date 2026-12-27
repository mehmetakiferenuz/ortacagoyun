@tool
extends EnemyAction
## A short pause when the player is first noticed: turns to face him, weapon up.

@export var reaction_time: float = 0.6


func _generate_name() -> String:
	return "React to sighting (%.1fs)" % reaction_time


func _tick(_delta: float) -> Status:
	if get_target() == null:
		return FAILURE
	enemy.face(to_target())
	if enemy.sighting_pending and elapsed_time < reaction_time:
		return RUNNING
	enemy.sighting_pending = false
	return SUCCESS
