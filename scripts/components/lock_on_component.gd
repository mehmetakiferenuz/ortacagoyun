class_name LockOnComponent
extends Node3D
## Picks and tracks a lock-on target. Targets join the "lock_on_target" group
## (enemies, training dummies). Place this node at the owner's chest height.

signal target_changed(target: Node3D)  # null when released

const TARGET_GROUP: StringName = &"lock_on_target"

@export var max_distance: float = 15.0
## Lock breaks when the target goes farther than this.
@export var break_distance: float = 20.0
## Only targets inside this cone (degrees from view direction) can be picked.
@export var max_angle_degrees: float = 60.0

var current_target: Node3D = null


func _physics_process(_delta: float) -> void:
	if current_target == null:
		return
	if not is_instance_valid(current_target) \
			or not current_target.is_inside_tree() \
			or not current_target.is_in_group(TARGET_GROUP) \
			or global_position.distance_to(current_target.global_position) > break_distance:
		release()


func is_locked() -> bool:
	return current_target != null


## Locks onto the best target around view_forward, or releases if already locked.
func toggle(view_forward: Vector3) -> void:
	if is_locked():
		release()
	else:
		_set_target(find_best_target(view_forward))


func release() -> void:
	_set_target(null)


## Best = smallest angle from view direction, with distance as a tie-breaker.
func find_best_target(view_forward: Vector3) -> Node3D:
	var flat_forward: Vector3 = Vector3(view_forward.x, 0.0, view_forward.z).normalized()
	var best: Node3D = null
	var best_score: float = INF
	for node: Node in get_tree().get_nodes_in_group(TARGET_GROUP):
		var candidate: Node3D = node as Node3D
		if candidate == null or candidate == owner:
			continue
		var to_target: Vector3 = candidate.global_position - global_position
		var distance: float = to_target.length()
		if distance > max_distance or distance < 0.01:
			continue
		var flat_to: Vector3 = Vector3(to_target.x, 0.0, to_target.z).normalized()
		var angle: float = rad_to_deg(flat_forward.angle_to(flat_to))
		if angle > max_angle_degrees:
			continue
		var score: float = angle + distance * 2.0
		if score < best_score:
			best_score = score
			best = candidate
	return best


func _set_target(target: Node3D) -> void:
	if target == current_target:
		return
	current_target = target
	target_changed.emit(current_target)
