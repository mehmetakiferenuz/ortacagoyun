class_name HurtboxComponent
extends Area3D
## The area that can *receive* hits. Hitboxes find it with a shape query.
## Put it on layer "player_hurtbox" or "enemy_hurtbox".

signal hit_received(hit: HitData)

@export var health: HealthComponent
## When false, the owner handles damage itself (e.g. the player checks blocking first).
@export var apply_damage: bool = true


func _ready() -> void:
	monitoring = false
	monitorable = true


## Returns false when the hit is ignored (dead or invulnerable, e.g. dodge i-frames).
func receive_hit(hit: HitData) -> bool:
	if health != null and (health.invulnerable or health.is_dead()):
		return false
	if apply_damage and health != null:
		health.take_damage(hit.damage)
	hit_received.emit(hit)
	return true
