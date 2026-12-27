@tool
extends EnemyAction
## Performs a combo (one or more attacks in a row) and waits until it is over.
## Holds the first blow until no companion is in its way or striking right now.

@export var combo: Array[AttackData] = []
## Room he needs around him to swing without hitting a companion.
@export var swing_room: float = 1.9
## Distance he keeps while looking for the opening.
@export var ready_distance: float = 2.0
## Lets it be (FAILURE) when there was no opening for this long.
@export var patience: float = 1.2

var _started: bool = false


func _generate_name() -> String:
	var names: PackedStringArray = []
	for attack: AttackData in combo:
		names.append(String(attack.id) if attack != null else "?")
	return "Attack: %s" % " + ".join(names)


func _enter() -> void:
	_started = false


func _exit() -> void:
	var turns: AttackTurnsComponent = get_attack_turns()
	if turns != null:
		turns.release(enemy)


func _tick(_delta: float) -> Status:
	if _started:
		return RUNNING if enemy.combat.is_attacking() else SUCCESS
	if get_target() == null or elapsed_time > patience:
		return FAILURE
	var turns: AttackTurnsComponent = get_attack_turns()
	if _has_swing_room() and (turns == null or turns.try_strike()):
		_started = enemy.combat.start_attack(combo)
		return RUNNING if _started else FAILURE
	var correction: float = clampf(to_target().length() - ready_distance, -1.0, 1.0)
	enemy.move_along(get_spread_direction(60.0) + to_target().normalized() * correction, enemy.strafe_speed)
	enemy.face(to_target())
	return RUNNING


func _has_swing_room() -> bool:
	for companion: Enemy in enemy.get_companions():
		if enemy.distance_to(companion.global_position) < swing_room:
			return false
	return true
