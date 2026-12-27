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
## Height of the impact point above this node (when the hit has no exact contact point).
@export var impact_height: float = 1.1
## How much bigger the effect is when a finisher lands.
@export var finisher_effect_scale: float = 1.7
## Solid targets stop a blade where it touches them instead of letting it pass through.
@export var stops_blade: bool = true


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
	var scene: PackedScene = hit.impact_effect if hit.impact_effect != null else impact_effect
	if scene == null:
		return
	var effect: Node3D = scene.instantiate() as Node3D
	var world: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	world.add_child(effect)
	var toward_attacker: Vector3 = hit.get_direction_to_attacker(global_position)
	if hit.has_contact:
		effect.global_position = hit.contact_point
	else:
		effect.global_position = global_position + Vector3.UP * impact_height + toward_attacker * 0.35
	# Debris flies back toward the attacker's side and along the push.
	if toward_attacker != Vector3.ZERO:
		effect.look_at(effect.global_position + toward_attacker, Vector3.UP)
	if hit.attack != null and hit.attack.is_finisher:
		effect.scale = Vector3.ONE * finisher_effect_scale


## World centre of the first collision shape (falls back to this node).
func get_centre() -> Vector3:
	var shape: CollisionShape3D = _first_shape()
	return shape.global_position if shape != null else global_position


## Half of the shape's upright extent, used to judge where along it a blade lands.
func get_half_height() -> float:
	var shape: CollisionShape3D = _first_shape()
	if shape == null:
		return 1.0
	if shape.shape is CapsuleShape3D:
		return (shape.shape as CapsuleShape3D).height * 0.5
	if shape.shape is CylinderShape3D:
		return (shape.shape as CylinderShape3D).height * 0.5
	if shape.shape is BoxShape3D:
		return (shape.shape as BoxShape3D).size.y * 0.5
	if shape.shape is SphereShape3D:
		return (shape.shape as SphereShape3D).radius
	return 1.0


## Upright core line of the shape and the radius around it (capsule-like
## approximation used to find where a blade touches the surface).
func get_core_segment() -> PackedVector3Array:
	var centre: Vector3 = get_centre()
	var reach: float = maxf(get_half_height() - get_surface_radius(), 0.0)
	var up: Vector3 = global_basis.y.normalized()
	return PackedVector3Array([centre - up * reach, centre + up * reach])


func get_surface_radius() -> float:
	var shape: CollisionShape3D = _first_shape()
	if shape == null:
		return 0.5
	if shape.shape is CapsuleShape3D:
		return (shape.shape as CapsuleShape3D).radius
	if shape.shape is CylinderShape3D:
		return (shape.shape as CylinderShape3D).radius
	if shape.shape is SphereShape3D:
		return (shape.shape as SphereShape3D).radius
	if shape.shape is BoxShape3D:
		var size: Vector3 = (shape.shape as BoxShape3D).size
		return minf(size.x, size.z) * 0.5
	return 0.5


func _first_shape() -> CollisionShape3D:
	for child: Node in get_children():
		if child is CollisionShape3D:
			return child as CollisionShape3D
	return null
