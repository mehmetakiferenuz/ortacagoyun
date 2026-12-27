class_name AttackTurnsComponent
extends Node
## Hands out turns to the enemies around this character, so that a crowd presses
## him without all striking at once. An enemy asks before he steps in, and gives
## the turn back when his attack is over. Those who wait are served in order.

## Most enemies that may attack at the same time.
@export var max_attackers: int = 2
## A second attacker only steps in this long after the first one.
@export var grant_spacing: float = 0.9
## Two blows never begin closer together than this.
@export var strike_spacing: float = 0.7
## Attackers must come from directions at least this far apart, so that they do
## not cut into each other.
@export var min_angle_degrees: float = 60.0
## A turn that led to no attack is taken back after this long.
@export var turn_time_limit: float = 5.5
## An enemy who has not asked for this long is no longer waiting.
@export var waiting_time_limit: float = 0.5

## Enemy -> seconds since he got his turn.
var _turns: Dictionary[Enemy, float] = {}
## Enemy -> seconds since he last asked, in order of arrival.
var _waiting: Dictionary[Enemy, float] = {}
var _since_grant: float = INF
var _since_strike: float = INF


## True when `enemy` may attack now. Ask every frame while waiting.
func request(enemy: Enemy) -> bool:
	if _turns.has(enemy):
		return true
	_waiting[enemy] = 0.0
	if _turns.size() >= max_attackers or (not _turns.is_empty() and _since_grant < grant_spacing):
		return false
	for candidate: Enemy in _waiting:
		if is_instance_valid(candidate) and _has_room(candidate):
			if candidate != enemy:
				return false  # he was here first
			_waiting.erase(enemy)
			_turns[enemy] = 0.0
			_since_grant = 0.0
			return true
	return false


## Asked right before a blow begins, so that two never fall in the same moment.
func try_strike() -> bool:
	if _since_strike < strike_spacing:
		return false
	_since_strike = 0.0
	return true


func release(enemy: Enemy) -> void:
	_turns.erase(enemy)


func has_turn(enemy: Enemy) -> bool:
	return _turns.has(enemy)


func get_attackers() -> Array[Enemy]:
	return _turns.keys()


func _physics_process(delta: float) -> void:
	_since_grant += delta
	_since_strike += delta
	for enemy: Variant in _turns.keys():
		if not is_instance_valid(enemy):
			_turns.erase(enemy)
			continue
		var attacker: Enemy = enemy as Enemy
		_turns[attacker] += delta
		var busy: bool = attacker.combat.is_attacking()
		if attacker.combat.is_stunned() or attacker.get_target() != owner \
				or (_turns[attacker] > turn_time_limit and not busy):
			_turns.erase(attacker)
	for enemy: Variant in _waiting.keys():
		if not is_instance_valid(enemy):
			_waiting.erase(enemy)
			continue
		_waiting[enemy] += delta
		if _waiting[enemy] > waiting_time_limit:
			_waiting.erase(enemy)


func _has_room(enemy: Enemy) -> bool:
	var centre: Vector3 = (owner as Node3D).global_position
	for attacker: Enemy in _turns:
		if is_instance_valid(attacker) and rad_to_deg(_flat(enemy.global_position - centre).angle_to(
				_flat(attacker.global_position - centre))) < min_angle_degrees:
			return false
	return true


func _flat(offset: Vector3) -> Vector3:
	return Vector3(offset.x, 0.0, offset.z)
