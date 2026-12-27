@tool
extends EnemyAction
## Asks the target for a turn to attack. While others are at it he prowls further
## out, spreading away from his companions. SUCCESS once it is his turn.

## Distance he keeps while waiting, out of reach of everybody's weapon.
@export var waiting_distance: float = 4.4
## Goes after the target (FAILURE, new round) when it gets farther away than this.
@export var leave_distance: float = 7.0
## Moves around the target while a companion is closer than this angle.
@export var spread_degrees: float = 80.0


func _generate_name() -> String:
	return "Wait for a turn at %.1f m" % waiting_distance


func _tick(_delta: float) -> Status:
	if get_target() == null:
		return FAILURE
	var turns: AttackTurnsComponent = get_attack_turns()
	if turns == null or turns.request(enemy):
		return SUCCESS
	var offset: Vector3 = to_target()
	if offset.length() > leave_distance:
		return FAILURE
	var forward: Vector3 = offset.normalized()
	var correction: float = clampf(offset.length() - waiting_distance, -1.0, 1.0)
	enemy.move_along(get_spread_direction(spread_degrees) + forward * correction, enemy.strafe_speed)
	enemy.face(offset)
	return RUNNING
