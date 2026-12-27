@tool
class_name EnemyAction
extends BTAction
## Base of the enemy AI actions: typed access to the enemy and his target.

## Companions closer in angle than this count as in line: then each has a fixed side to go
## to, so that two of them never hesitate in front of each other.
const SAME_LINE_DEGREES: float = 25.0

var enemy: Enemy:
	get:
		return agent as Enemy


func get_target() -> Node3D:
	return enemy.get_target()


## The target's list of who may attack him (null: nobody keeps one).
func get_attack_turns() -> AttackTurnsComponent:
	var player: PlayerController = get_target() as PlayerController
	return player.attack_turns if player != null else null


## Flat vector from the enemy to his target.
func to_target() -> Vector3:
	var offset: Vector3 = get_target().global_position - enemy.global_position
	offset.y = 0.0
	return offset


## Sideways around the target, away from the nearest companion who is closer in angle
## than `degrees`. Zero when he has room.
func get_spread_direction(degrees: float) -> Vector3:
	var forward: Vector3 = to_target().normalized()
	var nearest: float = deg_to_rad(degrees)
	var side: float = 0.0
	for companion: Enemy in enemy.get_companions():
		if companion.get_target() != get_target():
			continue
		var offset: Vector3 = get_target().global_position - companion.global_position
		offset.y = 0.0
		var angle: float = forward.signed_angle_to(offset, Vector3.UP)
		if absf(angle) < nearest:
			nearest = absf(angle)
			side = signf(angle)
			if nearest < deg_to_rad(SAME_LINE_DEGREES):
				side = 1.0 if enemy.get_instance_id() < companion.get_instance_id() else -1.0
	return forward.cross(Vector3.UP) * side
