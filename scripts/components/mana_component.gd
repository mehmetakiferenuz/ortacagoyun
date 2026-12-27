class_name ManaComponent
extends Node
## Mana pool for spells. Trickles back slowly, so magic is a choice for the right
## moment and the sword stays the main weapon.

signal mana_changed(current: float, maximum: float)

@export var max_mana: float = 100.0
## Mana regained per second.
@export var regen_rate: float = 5.0
## Seconds to wait after a spell before regen starts.
@export var regen_delay: float = 1.5

var current_mana: float = 0.0
var _regen_cooldown: float = 0.0


func _ready() -> void:
	current_mana = max_mana
	mana_changed.emit.call_deferred(current_mana, max_mana)


func _physics_process(delta: float) -> void:
	if _regen_cooldown > 0.0:
		_regen_cooldown -= delta
	elif current_mana < max_mana:
		_set_mana(current_mana + regen_rate * delta)


func has_mana(amount: float) -> bool:
	return current_mana >= amount


## Spends a fixed cost only if there is enough. Returns success.
func try_consume(amount: float) -> bool:
	if not has_mana(amount):
		return false
	if amount > 0.0:
		_regen_cooldown = regen_delay
		_set_mana(current_mana - amount)
	return true


## Gives mana back at once (potions, shrines).
func restore(amount: float) -> void:
	if amount > 0.0:
		_set_mana(current_mana + amount)


func get_ratio() -> float:
	return current_mana / max_mana if max_mana > 0.0 else 0.0


func _set_mana(value: float) -> void:
	var clamped: float = clampf(value, 0.0, max_mana)
	if clamped == current_mana:
		return
	current_mana = clamped
	mana_changed.emit(current_mana, max_mana)
