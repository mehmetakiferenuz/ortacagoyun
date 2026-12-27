class_name PerceptionComponent
extends Node3D
## Eyes and ears of an enemy. Place it at eye height.
##
## Spots the nearest living member of `target_group` that is inside the vision
## cone with nothing solid in between, or simply too close to miss. Once spotted,
## the target is remembered for a while after it slips out of sight.

signal target_spotted(target: Node3D)
signal target_lost

@export var target_group: StringName = &"player"
## Node whose -Z is where the character looks.
@export var facing: Node3D

@export_group("Sight")
@export var sight_range: float = 13.0
## Full width of the vision cone (degrees).
@export var sight_angle_degrees: float = 130.0
## Layers that block the view.
@export_flags_3d_physics var sight_block_mask: int = 1
## Height on the target that has to be visible.
@export var target_height: float = 1.4

@export_group("Hearing")
## Anyone this close is noticed, even from behind (walls still help).
@export var close_range: float = 3.0
## Running footsteps are heard from this far.
@export var running_hearing_range: float = 7.0
## Speed (m/s) above which footsteps count as running.
@export var running_speed: float = 4.5

@export_group("Memory")
## The target is given up when it gets farther away than this.
@export var lose_range: float = 20.0
## Seconds the target is still chased after it was last noticed.
@export var memory_time: float = 5.0
## Seconds between two looks around.
@export var check_interval: float = 0.1

var target: Node3D = null

var _unseen_time: float = 0.0
var _check_left: float = 0.0


func _physics_process(delta: float) -> void:
	_check_left -= delta
	if _check_left > 0.0:
		return
	var elapsed: float = check_interval - _check_left
	_check_left = check_interval
	if target == null:
		_look_for_target()
	else:
		_keep_track(elapsed)


func has_target() -> bool:
	return target != null


## Notices `new_target` right away (e.g. it just hit us).
func alert(new_target: Node3D) -> void:
	if target != null or not _is_valid_target(new_target):
		return
	target = new_target
	_unseen_time = 0.0
	target_spotted.emit(target)


func forget() -> void:
	if target == null:
		return
	target = null
	target_lost.emit()


func _look_for_target() -> void:
	var best: Node3D = null
	var best_distance: float = INF
	for node: Node in get_tree().get_nodes_in_group(target_group):
		var candidate: Node3D = node as Node3D
		if not _is_valid_target(candidate):
			continue
		var distance: float = global_position.distance_to(candidate.global_position)
		if distance < best_distance and (_can_see(candidate, true) or _can_hear(candidate)):
			best = candidate
			best_distance = distance
	if best != null:
		alert(best)


func _keep_track(elapsed: float) -> void:
	if not _is_valid_target(target) or global_position.distance_to(target.global_position) > lose_range:
		forget()
		return
	# Already on guard: follows the target around without a vision cone.
	if _can_see(target, false) or _can_hear(target):
		_unseen_time = 0.0
		return
	_unseen_time += elapsed
	if _unseen_time >= memory_time:
		forget()


func _is_valid_target(candidate: Node3D) -> bool:
	if not is_instance_valid(candidate) or not candidate.is_inside_tree():
		return false
	var target_health: HealthComponent = candidate.get(&"health") as HealthComponent
	return target_health == null or not target_health.is_dead()


func _can_see(candidate: Node3D, use_cone: bool) -> bool:
	var to_target: Vector3 = candidate.global_position + Vector3.UP * target_height - global_position
	if use_cone:
		if to_target.length() > sight_range:
			return false
		var flat: Vector3 = Vector3(to_target.x, 0.0, to_target.z)
		var forward: Vector3 = -facing.global_basis.z
		forward.y = 0.0
		if rad_to_deg(forward.angle_to(flat)) > sight_angle_degrees * 0.5:
			return false
	return _has_clear_view(global_position + to_target)


func _can_hear(candidate: Node3D) -> bool:
	var distance: float = global_position.distance_to(candidate.global_position + Vector3.UP * target_height)
	if distance <= close_range:
		return _has_clear_view(candidate.global_position + Vector3.UP * target_height)
	var walker: CharacterBody3D = candidate as CharacterBody3D
	if walker == null or distance > running_hearing_range:
		return false
	return Vector2(walker.velocity.x, walker.velocity.z).length() >= running_speed


func _has_clear_view(point: Vector3) -> bool:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			global_position, point, sight_block_mask)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()
