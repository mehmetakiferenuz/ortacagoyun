class_name HealthComponent
extends Node
## Tracks hit points for any character (player, enemy, destructible).
## Other nodes react through signals instead of polling.

signal health_changed(current: float, maximum: float)
signal damaged(amount: float)
signal healed(amount: float)
signal died

@export var max_health: float = 100.0
## While true, take_damage() is ignored (dodge i-frames, cutscenes).
@export var invulnerable: bool = false

var current_health: float = 0.0


func _ready() -> void:
	current_health = max_health
	health_changed.emit.call_deferred(current_health, max_health)


func take_damage(amount: float) -> void:
	if amount <= 0.0 or invulnerable or is_dead():
		return
	current_health = maxf(current_health - amount, 0.0)
	damaged.emit(amount)
	health_changed.emit(current_health, max_health)
	if is_dead():
		died.emit()


func heal(amount: float) -> void:
	if amount <= 0.0 or is_dead():
		return
	var before: float = current_health
	current_health = minf(current_health + amount, max_health)
	if current_health > before:
		healed.emit(current_health - before)
		health_changed.emit(current_health, max_health)


## Brings a dead (or hurt) character back to full health, e.g. a respawning dummy.
func revive() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)


func is_dead() -> bool:
	return current_health <= 0.0


func get_ratio() -> float:
	return current_health / max_health if max_health > 0.0 else 0.0
