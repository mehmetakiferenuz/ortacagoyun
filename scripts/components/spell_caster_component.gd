class_name SpellCasterComponent
extends Node3D
## Casts the equipped spell: checks the mana, gathers power in the hand, lets the
## spell go and recovers. Place this node where the casting hand is.
##
## PlayerCombat decides when a cast may begin and stops it when the hero is hit.
## Mana is only paid at the moment of release, so a spoiled cast costs nothing.

signal cast_started(spell: SpellData)
signal cast_released(spell: SpellData)
## The cast has run its full course.
signal cast_finished
## Not enough mana.
signal cast_denied(spell: SpellData)

enum Phase { NONE, CASTING, RECOVERY }

@export var spell: SpellData

@export_group("Nodes")
## Who the spell belongs to; it starts at his feet.
@export var caster: Node3D
## The node the hero faces with (-Z forward).
@export var facing: Node3D
@export var mana: ManaComponent
## Fire gathering in the hand: grows during the cast (optional).
@export var hand_effect: Node3D
@export var hand_light: OmniLight3D

@export_group("Hand glow")
@export var hand_light_energy: float = 2.2
## How fast the hand goes dark after the release (per second).
@export var hand_fade_speed: float = 6.0

var phase: Phase = Phase.NONE

var _phase_time: float = 0.0
var _glow: float = 0.0


func _ready() -> void:
	_show_glow()


func is_casting() -> bool:
	return phase != Phase.NONE


## True until the spell leaves the hand: it can still be aimed (and spoiled).
func is_gathering() -> bool:
	return phase == Phase.CASTING


func can_dodge() -> bool:
	return phase == Phase.NONE or (phase == Phase.RECOVERY and _phase_time >= spell.dodge_cancel_time)


## Returns false (and says so) when there is not enough mana.
func try_begin() -> bool:
	if spell == null or is_casting():
		return false
	if not mana.has_mana(spell.mana_cost):
		cast_denied.emit(spell)
		return false
	_set_phase(Phase.CASTING)
	cast_started.emit(spell)
	return true


func interrupt() -> void:
	_set_phase(Phase.NONE)


func _physics_process(delta: float) -> void:
	_phase_time += delta
	match phase:
		Phase.CASTING:
			_glow = clampf(_phase_time / maxf(spell.cast_time, 0.01), 0.0, 1.0)
			if _phase_time >= spell.cast_time:
				_release()
		Phase.RECOVERY:
			if _phase_time >= spell.recovery_time:
				_set_phase(Phase.NONE)
				cast_finished.emit()
	if phase != Phase.CASTING:
		_glow = move_toward(_glow, 0.0, hand_fade_speed * delta)
	_show_glow()


func _release() -> void:
	mana.try_consume(spell.mana_cost)
	_set_phase(Phase.RECOVERY)
	var direction: Vector3 = -facing.global_basis.z
	direction.y = 0.0
	var effect: Node3D = spell.effect.instantiate() as Node3D
	var world: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	world.add_child(effect)
	effect.call(&"launch", caster, spell, caster.global_position, direction.normalized())
	cast_released.emit(spell)


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	_phase_time = 0.0


func _show_glow() -> void:
	if hand_effect != null:
		hand_effect.visible = _glow > 0.01
		hand_effect.scale = Vector3.ONE * maxf(_glow, 0.01)
	if hand_light != null:
		hand_light.visible = _glow > 0.01
		hand_light.light_energy = hand_light_energy * _glow
