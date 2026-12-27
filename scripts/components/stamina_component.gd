class_name StaminaComponent
extends Node
## Stamina pool for attacks, blocking, dodging and sprinting.
## Regenerates after a short delay once nothing has spent it.

signal stamina_changed(current: float, maximum: float)
## Fired when stamina hits zero; useful for a "winded" state later.
signal exhausted

@export var max_stamina: float = 100.0
## Stamina regained per second.
@export var regen_rate: float = 25.0
## Seconds to wait after spending before regen starts.
@export var regen_delay: float = 0.8

var current_stamina: float = 0.0
## Multiplies regen_rate; set lower while blocking.
var regen_scale: float = 1.0
var _regen_cooldown: float = 0.0


func _ready() -> void:
	current_stamina = max_stamina
	stamina_changed.emit.call_deferred(current_stamina, max_stamina)


func _physics_process(delta: float) -> void:
	if _regen_cooldown > 0.0:
		_regen_cooldown -= delta
		return
	if current_stamina < max_stamina:
		_set_stamina(current_stamina + regen_rate * regen_scale * delta)


func has_stamina(amount: float) -> bool:
	return current_stamina >= amount


## Spends a fixed cost only if there is enough (attacks, dodge). Returns success.
func try_consume(amount: float) -> bool:
	if not has_stamina(amount):
		return false
	_spend(amount)
	return true


## Spends whatever is available (sprint drain, block absorbing a hit).
## Returns true while stamina remains.
func drain(amount: float) -> bool:
	_spend(minf(amount, current_stamina))
	return current_stamina > 0.0


func get_ratio() -> float:
	return current_stamina / max_stamina if max_stamina > 0.0 else 0.0


func _spend(amount: float) -> void:
	if amount <= 0.0:
		return
	_regen_cooldown = regen_delay
	_set_stamina(current_stamina - amount)
	if current_stamina <= 0.0:
		exhausted.emit()


func _set_stamina(value: float) -> void:
	var clamped: float = clampf(value, 0.0, max_stamina)
	# Snap float dust to zero, otherwise a drain can leave 0.0000001 forever
	# and the pool never counts as empty.
	if clamped < 0.001:
		clamped = 0.0
	if clamped == current_stamina:
		return
	current_stamina = clamped
	stamina_changed.emit(current_stamina, max_stamina)
