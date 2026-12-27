class_name HitData
extends RefCounted
## Everything a hurtbox needs to know about one incoming hit.

var attacker: Node3D = null
var attack: AttackData = null
var damage: float = 0.0
## Balance damage: decides flinch, stagger and whether an armored swing holds.
var poise_damage: float = 0.0
## 1 = normal; higher for charged blows (scales hit-stop and shake too).
var power: float = 1.0
## Horizontal impulse (m/s) pushing the target away from the attacker.
var knockback: Vector3 = Vector3.ZERO
## World point where the weapon touched the target (valid when has_contact).
var contact_point: Vector3 = Vector3.ZERO
var has_contact: bool = false
## Shown instead of the target's own impact effect (fire draws no blood).
var impact_effect: PackedScene = null
## Set by the target while it handles the hit: a raised guard caught the blow.
var blocked: bool = false
## The guard went up at the very last moment (always blocked too).
var parried: bool = false


## Direction from the target towards the attacker on the ground plane.
func get_direction_to_attacker(target_position: Vector3) -> Vector3:
	if attacker == null:
		return Vector3.ZERO
	var direction: Vector3 = attacker.global_position - target_position
	direction.y = 0.0
	return direction.normalized()
