@tool
class_name EnemyAction
extends BTAction
## Base of the enemy AI actions: typed access to the enemy and his target.

var enemy: Enemy:
	get:
		return agent as Enemy


func get_target() -> Node3D:
	return enemy.get_target()


## Flat vector from the enemy to his target.
func to_target() -> Vector3:
	var offset: Vector3 = get_target().global_position - enemy.global_position
	offset.y = 0.0
	return offset
