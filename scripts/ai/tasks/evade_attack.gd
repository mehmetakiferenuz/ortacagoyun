@tool
extends EnemyAction
## Jumps back when the player winds up a blow in front of him (sometimes, not
## always), and always once after being staggered. FAILURE when there is no need.

## Chance to react to each blow the player starts.
@export_range(0.0, 1.0) var chance: float = 0.35
## Only blows started closer than this are worth dodging.
@export var danger_range: float = 3.0
@export var hop_speed: float = 6.5
@export var hop_time: float = 0.45
## Seconds before he may dodge a blow again.
@export var cooldown: float = 2.5

var _hop_left: float = 0.0
var _ready_at_frame: int = 0
## The player's current blow was already considered.
var _judged: bool = false


func _generate_name() -> String:
	return "Evade attack (%d%%)" % roundi(chance * 100.0)


func _exit() -> void:
	_hop_left = 0.0


func _tick(delta: float) -> Status:
	if get_target() == null:
		return FAILURE
	if _hop_left > 0.0:
		_hop_left -= delta
		enemy.face(to_target())
		return RUNNING if _hop_left > 0.0 else SUCCESS
	if not enemy.combat.is_idle() or not _wants_to_hop():
		return FAILURE
	enemy.needs_space = false
	_ready_at_frame = Engine.get_physics_frames() + roundi(cooldown * Engine.physics_ticks_per_second)
	_hop_left = hop_time
	enemy.hop(-to_target(), hop_speed)
	return RUNNING


func _wants_to_hop() -> bool:
	var threatened: bool = _is_threatened()
	if enemy.needs_space:
		return true
	if not threatened:
		_judged = false
		return false
	if _judged or Engine.get_physics_frames() < _ready_at_frame:
		return false
	_judged = true
	return randf() < chance


func _is_threatened() -> bool:
	var player: PlayerController = get_target() as PlayerController
	if player == null or to_target().length() > danger_range:
		return false
	var state: PlayerCombat.State = player.combat.state
	if state != PlayerCombat.State.WINDUP and state != PlayerCombat.State.CHARGING:
		return false
	return player.get_facing().dot(-to_target().normalized()) > 0.5
