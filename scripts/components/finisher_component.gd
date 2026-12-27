class_name FinisherComponent
extends Node3D
## Finds a reeling enemy the hero can finish off with one great blow, and shows
## the prompt above his head while the chance lasts. PlayerCombat asks for the
## target when the heavy button is pressed. Place this node at chest height.

## Closest reeling enemy this near can be finished; the hero steps in by himself.
@export var max_range: float = 3.6
## Only enemies within this angle of where the hero faces count.
@export var max_angle_degrees: float = 80.0
## Walls on these layers block the finisher.
@export_flags_3d_physics var wall_mask: int = 1
## How far above the enemy's feet the prompt floats.
@export var prompt_height: float = 2.55

@export_group("Nodes")
## The node the hero faces with (-Z forward).
@export var facing: Node3D
@export var health: HealthComponent
## Text shown over the enemy (optional).
@export var prompt: Label3D


func _ready() -> void:
	if prompt != null:
		prompt.visible = false


func _process(_delta: float) -> void:
	if prompt == null:
		return
	var target: Enemy = find_target()
	prompt.visible = target != null
	if target != null:
		prompt.global_position = target.global_position + Vector3.UP * prompt_height


## The nearest enemy that can be finished right now, or null.
func find_target() -> Enemy:
	if health.is_dead():
		return null
	var best: Enemy = null
	var best_distance: float = max_range
	var forward: Vector3 = -facing.global_basis.z
	forward.y = 0.0
	for node: Node in get_tree().get_nodes_in_group(LockOnComponent.TARGET_GROUP):
		var enemy: Enemy = node as Enemy
		if enemy == null or not enemy.combat.can_be_finished():
			continue
		var distance: float = enemy.distance_to(global_position)
		if distance > best_distance:
			continue
		var to_enemy: Vector3 = enemy.global_position - global_position
		to_enemy.y = 0.0
		if rad_to_deg(forward.angle_to(to_enemy)) > max_angle_degrees or _is_wall_between(enemy):
			continue
		best = enemy
		best_distance = distance
	return best


func _is_wall_between(enemy: Enemy) -> bool:
	var chest: Vector3 = Vector3(enemy.global_position.x, global_position.y, enemy.global_position.z)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position, chest, wall_mask)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
