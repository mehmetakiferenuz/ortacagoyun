@tool
extends EnemyAction
## Performs a combo (one or more attacks in a row) and waits until it is over.

@export var combo: Array[AttackData] = []

var _started: bool = false


func _generate_name() -> String:
	var names: PackedStringArray = []
	for attack: AttackData in combo:
		names.append(String(attack.id) if attack != null else "?")
	return "Attack: %s" % " + ".join(names)


func _enter() -> void:
	_started = enemy.combat.start_attack(combo)


func _tick(_delta: float) -> Status:
	if not _started:
		return FAILURE
	return RUNNING if enemy.combat.is_attacking() else SUCCESS
