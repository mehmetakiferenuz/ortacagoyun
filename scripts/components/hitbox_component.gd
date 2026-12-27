class_name HitboxComponent
extends Area3D
## The thing that *deals* hits while an attack is active.
##
## Blade mode (when `blade` is set): the hit area is the visible blade itself, a
## thin capsule from `blade_start` to `blade_end` along the blade node's local +Y.
## Every physics frame the blade's motion since the last frame is swept in small
## angular steps, so a fast swing can never skip through a target. When the
## blade first touches a hurtbox the exact moment is found by bisection: damage
## lands on that moment, at the touching point, and if the target is solid
## (`HurtboxComponent.stops_blade`) the blade_stopped signal tells the owner where
## to stop the sword so it never passes through.
##
## Box mode (no blade): the attack's hitbox_size / hitbox_offset box, queried
## every frame. Kept for creatures without a weapon mesh.
##
## Each hurtbox can be hit only once per activation.

signal hit_landed(hurtbox: HurtboxComponent, hit: HitData)
## The blade touched something solid. `contact_rotation_degrees` is the blade
## node's local rotation at the moment of contact (same Euler space the swing
## was animated in), `contact_point` the world point where steel met the target.
signal blade_stopped(contact_rotation_degrees: Vector3, contact_point: Vector3)

@export var shape_node: CollisionShape3D

@export_group("Blade")
## The node that carries the sword mesh (rotated by the swing animation).
@export var blade: Node3D
## Where the sharp part starts and ends along the blade node's local +Y (m).
@export var blade_start: float = 0.22
@export var blade_end: float = 1.82
## Half the thickness of the area swept by the blade (m).
@export var blade_radius: float = 0.06
## Finest angle the sweep may move between two checks (degrees).
@export var max_step_degrees: float = 3.0
## Bisection rounds used to find the exact moment of contact.
@export var contact_refine_steps: int = 7
## Share of the knockback that follows the blade's direction of travel
## (the rest pushes straight away from the attacker).
@export_range(0.0, 1.0) var swing_push_share: float = 0.35
## Bodies on these layers stop the blade without being hurt (companions).
@export_flags_3d_physics var obstacle_mask: int = 0

var _active: bool = false
var _attack: AttackData = null
var _power: float = 1.0
var _already_hit: Array[HurtboxComponent] = []
var _blade_shape: CapsuleShape3D = null
var _prev_global: Transform3D = Transform3D.IDENTITY
var _prev_euler: Vector3 = Vector3.ZERO


func _ready() -> void:
	monitoring = false
	monitorable = false
	if shape_node != null and shape_node.shape != null:
		shape_node.shape = shape_node.shape.duplicate()  # each instance resizes its own box
	_blade_shape = CapsuleShape3D.new()
	_blade_shape.radius = blade_radius
	_blade_shape.height = (blade_end - blade_start) + blade_radius * 2.0


func is_active() -> bool:
	return _active


func uses_blade() -> bool:
	return blade != null


## power scales damage and knockback (charged attacks).
func activate(attack: AttackData, power: float = 1.0) -> void:
	_attack = attack
	_power = power
	_already_hit.clear()
	_active = true
	if uses_blade():
		_prev_global = blade.global_transform
		_prev_euler = blade.rotation_degrees
		_sweep_blade()
		return
	var box: BoxShape3D = shape_node.shape as BoxShape3D
	if box != null:
		box.size = attack.hitbox_size
	shape_node.position = attack.hitbox_offset
	_scan_box()


func deactivate() -> void:
	_active = false
	_attack = null


## True when the blade, posed at `local_rotation_degrees`, touches nothing on
## `mask` (bodies). Used to keep the resting sword out of walls and enemies.
func is_blade_clear(local_rotation_degrees: Vector3, mask: int) -> bool:
	if not uses_blade() or not is_inside_tree():
		return true
	var query: PhysicsShapeQueryParameters3D = _blade_query(_local_to_global(local_rotation_degrees))
	query.collision_mask = mask
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## How far (0..1) the blade can turn from one local rotation towards another before
## it leans on someone it already hit. For blades that go on after a hit.
func get_free_share(from_degrees: Vector3, to_degrees: Vector3) -> float:
	var steps: int = maxi(ceili(from_degrees.distance_to(to_degrees) / max_step_degrees), 1)
	for i: int in range(steps + 1):
		if not _leans_on_hit_target(from_degrees.lerp(to_degrees, float(i) / float(steps))):
			continue
		if i == 0:
			return 0.0
		var lo: float = float(i - 1) / float(steps)
		var hi: float = float(i) / float(steps)
		for r: int in contact_refine_steps:
			var mid: float = (lo + hi) * 0.5
			if _leans_on_hit_target(from_degrees.lerp(to_degrees, mid)):
				hi = mid
			else:
				lo = mid
		return lo
	return 1.0


## The blade node's local rotation, eased back along the way it came until it no
## longer leans into anyone it hit (the body moved, or he was pushed against it).
func ease_out_of_targets(rotation_now: Vector3, came_from: Vector3) -> Vector3:
	var steps: int = maxi(ceili(rotation_now.distance_to(came_from) / max_step_degrees), 1)
	for i: int in range(steps + 1):
		var candidate: Vector3 = rotation_now.lerp(came_from, float(i) / float(steps))
		if not _leans_on_hit_target(candidate):
			return candidate
	return rotation_now


## Measured on the shapes themselves: a man who was just killed no longer answers
## physics queries, but his falling body is still in the way.
func _leans_on_hit_target(local_rotation_degrees: Vector3) -> bool:
	var xform: Transform3D = _local_to_global(local_rotation_degrees)
	var a: Vector3 = xform * Vector3(0.0, blade_start, 0.0)
	var b: Vector3 = xform * Vector3(0.0, blade_end, 0.0)
	for hurtbox: HurtboxComponent in _already_hit:
		if not is_instance_valid(hurtbox) or not hurtbox.stops_blade or not hurtbox.is_visible_in_tree():
			continue
		var core: PackedVector3Array = hurtbox.get_core_segment()
		var closest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(a, b, core[0], core[1])
		if closest[0].distance_to(closest[1]) < blade_radius + hurtbox.get_surface_radius():
			return true
	return false


## World-space ends of the sharp part of the blade right now (for tests/debug).
func get_blade_segment() -> PackedVector3Array:
	if not uses_blade():
		return PackedVector3Array()
	var xform: Transform3D = blade.global_transform
	return PackedVector3Array([xform * Vector3(0.0, blade_start, 0.0), xform * Vector3(0.0, blade_end, 0.0)])


func _physics_process(_delta: float) -> void:
	if _active and not uses_blade():
		_scan_box()


func _process(_delta: float) -> void:
	# The swing animation (a physics tween) moves the blade *after* every node's
	# _physics_process. Sweeping here, after physics and right before the frame
	# is drawn, means a blade that reached a target is stopped at its surface
	# before it is ever shown inside it.
	if _active and uses_blade():
		_sweep_blade()


# --- Blade mode ---------------------------------------------------------------

func _sweep_blade() -> void:
	var current: Transform3D = blade.global_transform
	var current_euler: Vector3 = blade.rotation_degrees
	var turn: float = _prev_global.basis.get_rotation_quaternion().angle_to(current.basis.get_rotation_quaternion())
	var travel: float = _prev_global.origin.distance_to(current.origin)
	var steps: int = clampi(ceili(maxf(rad_to_deg(turn) / max_step_degrees, travel / (blade_radius * 2.0))), 1, 96)

	for i in range(1, steps + 1):
		var t: float = float(i) / float(steps)
		if not _is_met_at(_lerp_xform(current, t)):
			continue
		# Something is touched between the previous check and this one: find
		# the first moment of contact.
		var lo: float = float(i - 1) / float(steps)
		var hi: float = t
		for r in contact_refine_steps:
			var mid: float = (lo + hi) * 0.5
			if _is_met_at(_lerp_xform(current, mid)):
				hi = mid
			else:
				lo = mid
		var contact_xform: Transform3D = _lerp_xform(current, hi)
		var before_xform: Transform3D = _lerp_xform(current, maxf(hi - 1.0 / float(steps), 0.0))
		var stopped: bool = false
		var stop_point: Vector3 = Vector3.ZERO
		for hurtbox: HurtboxComponent in _new_targets_at(contact_xform):
			_already_hit.append(hurtbox)
			var point: Vector3 = _contact_point(contact_xform, hurtbox)
			var swing_dir: Vector3 = point - before_xform * (contact_xform.affine_inverse() * point)
			var hit: HitData = _build_hit(hurtbox, point, swing_dir)
			if not hurtbox.receive_hit(hit):
				continue  # rolled through it (i-frames) or already dead: the blade flies on
			hit_landed.emit(hurtbox, hit)
			if hurtbox.stops_blade and not stopped:
				stopped = true
				stop_point = point
		if not _active:
			return  # the owner was interrupted by the hit's side effects
		if not stopped and _is_obstructed(contact_xform):
			stopped = true
			stop_point = contact_xform * Vector3(0.0, (blade_start + blade_end) * 0.5, 0.0)
		if stopped:
			var contact_euler: Vector3 = _settle_outside(_prev_euler, _prev_euler.lerp(current_euler, hi))
			_prev_euler = contact_euler
			_prev_global = _local_to_global(contact_euler)
			blade_stopped.emit(contact_euler, stop_point)
			return
	_prev_global = current
	_prev_euler = current_euler


## The body also moved during this frame (lunge), so the contact rotation is
## re-checked where the body is now and eased back until the blade is outside.
func _settle_outside(clear_euler: Vector3, contact_euler: Vector3) -> Vector3:
	if not _touches_hit_target(_local_to_global(contact_euler)):
		return contact_euler
	if _touches_hit_target(_local_to_global(clear_euler)):
		return clear_euler
	var lo: float = 0.0  # clear
	var hi: float = 1.0  # touching
	for r in contact_refine_steps:
		var mid: float = (lo + hi) * 0.5
		if _touches_hit_target(_local_to_global(clear_euler.lerp(contact_euler, mid))):
			hi = mid
		else:
			lo = mid
	return clear_euler.lerp(contact_euler, lo)


## True when the blade meets somebody new or an obstacle here.
func _is_met_at(blade_xform: Transform3D) -> bool:
	return not _new_targets_at(blade_xform).is_empty() or _is_obstructed(blade_xform)


func _is_obstructed(blade_xform: Transform3D) -> bool:
	if obstacle_mask == 0:
		return false
	var query: PhysicsShapeQueryParameters3D = _blade_query(blade_xform)
	query.collision_mask = obstacle_mask
	query.collide_with_areas = false
	query.collide_with_bodies = true
	if owner is CollisionObject3D:
		query.exclude = [(owner as CollisionObject3D).get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _touches_hit_target(blade_xform: Transform3D) -> bool:
	if _is_obstructed(blade_xform):
		return true
	var results: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(_blade_query(blade_xform), 16)
	for result: Dictionary in results:
		var hurtbox: HurtboxComponent = result.get("collider") as HurtboxComponent
		if hurtbox != null and hurtbox.stops_blade and _already_hit.has(hurtbox):
			return true
	return false


func _local_to_global(local_rotation_degrees: Vector3) -> Transform3D:
	var parent: Node3D = blade.get_parent_node_3d()
	var parent_xform: Transform3D = parent.global_transform if parent != null else Transform3D.IDENTITY
	var euler: Vector3 = Vector3(deg_to_rad(local_rotation_degrees.x),
			deg_to_rad(local_rotation_degrees.y), deg_to_rad(local_rotation_degrees.z))
	return parent_xform * Transform3D(Basis.from_euler(euler, blade.rotation_order), blade.position)


func _lerp_xform(current: Transform3D, t: float) -> Transform3D:
	return _prev_global.interpolate_with(current, t)


func _blade_query(blade_xform: Transform3D) -> PhysicsShapeQueryParameters3D:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = _blade_shape
	var middle: float = (blade_start + blade_end) * 0.5
	query.transform = blade_xform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0.0, middle, 0.0))
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	return query


func _new_targets_at(blade_xform: Transform3D) -> Array[HurtboxComponent]:
	var found: Array[HurtboxComponent] = []
	var results: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(_blade_query(blade_xform), 16)
	for result: Dictionary in results:
		var hurtbox: HurtboxComponent = result.get("collider") as HurtboxComponent
		if hurtbox == null or hurtbox.owner == owner or _already_hit.has(hurtbox) or found.has(hurtbox):
			continue
		found.append(hurtbox)
	return found


## Where the edge meets the target's surface at the moment of contact: the
## point of the blade nearest the target's core line, pushed onto its surface.
func _contact_point(blade_xform: Transform3D, hurtbox: HurtboxComponent) -> Vector3:
	var a: Vector3 = blade_xform * Vector3(0.0, blade_start, 0.0)
	var b: Vector3 = blade_xform * Vector3(0.0, blade_end, 0.0)
	var core: PackedVector3Array = hurtbox.get_core_segment()
	var best_blade: Vector3 = a
	var best_core: Vector3 = core[0]
	var best_distance: float = INF
	for i in 41:
		var p: Vector3 = a.lerp(b, float(i) / 40.0)
		var q: Vector3 = Geometry3D.get_closest_point_to_segment(p, core[0], core[1])
		var d: float = p.distance_to(q)
		if d < best_distance:
			best_distance = d
			best_blade = p
			best_core = q
	var outward: Vector3 = best_blade - best_core
	if outward.length_squared() < 0.000001:
		return best_blade
	return best_core + outward.normalized() * hurtbox.get_surface_radius()


# --- Box mode -----------------------------------------------------------------

func _scan_box() -> void:
	if shape_node == null or shape_node.shape == null:
		return
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape_node.shape
	query.transform = shape_node.global_transform
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var results: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(query, 16)
	for result: Dictionary in results:
		var hurtbox: HurtboxComponent = result.get("collider") as HurtboxComponent
		if hurtbox == null or hurtbox.owner == owner or _already_hit.has(hurtbox):
			continue
		_already_hit.append(hurtbox)
		var hit: HitData = _build_hit(hurtbox, Vector3.ZERO, Vector3.ZERO)
		hit.has_contact = false
		if hurtbox.receive_hit(hit):
			hit_landed.emit(hurtbox, hit)


func _build_hit(hurtbox: HurtboxComponent, point: Vector3, swing_dir: Vector3) -> HitData:
	var hit: HitData = HitData.new()
	hit.attacker = owner as Node3D
	hit.attack = _attack
	hit.damage = _attack.damage * _power
	hit.poise_damage = _attack.poise_damage * _power
	hit.power = _power
	hit.contact_point = point
	hit.has_contact = true
	var away: Vector3 = hurtbox.global_position - global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = global_basis.z * -1.0
	away = away.normalized()
	swing_dir.y = 0.0
	var push: Vector3 = away
	if swing_dir.length_squared() > 0.000001:
		push = (away * (1.0 - swing_push_share) + swing_dir.normalized() * swing_push_share).normalized()
	hit.knockback = push * _attack.knockback_force * _power
	return hit
