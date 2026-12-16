class_name HurtboxComponent
extends Area3D
## The area that can *receive* hits. Hitboxes find it with a shape query.
## Put it on layer "player_hurtbox" or "enemy_hurtbox".

signal hit_received(hit: HitData)

@export var health: HealthComponent
## When false, the owner handles damage itself (e.g. the player checks blocking first).
@export var apply_damage: bool = true
## Effect spawned where the blow lands (straw chips for a dummy, blood later...).
@export var impact_effect: PackedScene
## Height of the impact point above this node.
@export var impact_height: float = 1.1


func _ready() -> void:
	monitoring = false
	monitorable = true


## Returns false when the hit is ignored (dead or invulnerable, e.g. dodge i-frames).
func receive_hit(hit: HitData) -> bool:
	if health != null and (health.invulnerable or health.is_dead()):
		return false
	if apply_damage and health != null:
		health.take_damage(hit.damage)
	_spawn_impact(hit)
	hit_received.emit(hit)
	return true


func _spawn_impact(hit: HitData) -> void:
	if impact_effect == null:
		return
	var effect: Node3D = impact_effect.instantiate() as Node3D
	var world: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	world.add_child(effect)
	var toward_attacker: Vector3 = hit.get_direction_to_attacker(global_position)
	effect.global_position = global_position + Vector3.UP * impact_height + toward_attacker * 0.35
	# Debris flies back toward the attacker's side and along the push.
	if toward_attacker != Vector3.ZERO:
		effect.look_at(effect.global_position + toward_attacker, Vector3.UP)
