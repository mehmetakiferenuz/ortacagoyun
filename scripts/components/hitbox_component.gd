class_name HitboxComponent
extends Area3D
## The area that *deals* hits while an attack is active.
## Instead of relying on overlap signals (which lag one physics frame), it runs
## a shape query every physics frame while active, so short swings never miss.
## Each hurtbox can be hit only once per activation.

signal hit_landed(hurtbox: HurtboxComponent, hit: HitData)

@export var shape_node: CollisionShape3D

var _active: bool = false
var _attack: AttackData = null
var _power: float = 1.0
var _already_hit: Array[HurtboxComponent] = []


func _ready() -> void:
	monitoring = false
	monitorable = false
	if shape_node != null and shape_node.shape != null:
		shape_node.shape = shape_node.shape.duplicate()  # each instance resizes its own box


func is_active() -> bool:
	return _active


## power scales damage and knockback (charged attacks).
func activate(attack: AttackData, power: float = 1.0) -> void:
	_attack = attack
	_power = power
	_already_hit.clear()
	var box: BoxShape3D = shape_node.shape as BoxShape3D
	if box != null:
		box.size = attack.hitbox_size
	shape_node.position = attack.hitbox_offset
	_active = true
	_scan()


func deactivate() -> void:
	_active = false
	_attack = null


func _physics_process(_delta: float) -> void:
	if _active:
		_scan()


func _scan() -> void:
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
		var hit: HitData = _build_hit(hurtbox)
		if hurtbox.receive_hit(hit):
			hit_landed.emit(hurtbox, hit)


func _build_hit(hurtbox: HurtboxComponent) -> HitData:
	var hit: HitData = HitData.new()
	hit.attacker = owner as Node3D
	hit.attack = _attack
	hit.damage = _attack.damage * _power
	hit.power = _power
	var push: Vector3 = hurtbox.global_position - global_position
	push.y = 0.0
	if push.length_squared() < 0.0001:
		push = global_basis.z * -1.0
	hit.knockback = push.normalized() * _attack.knockback_force * _power
	return hit
