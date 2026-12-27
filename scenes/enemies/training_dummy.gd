class_name TrainingDummy
extends CharacterBody3D
## Straw training dummy: a lock-on target that takes hits, gets knocked back,
## flashes when struck and stands back up a few seconds after being destroyed.

## Seconds before a destroyed dummy comes back. 0 = stays destroyed.
@export var respawn_delay: float = 3.0
@export var flash_color: Color = Color(1.0, 0.85, 0.6)
@export var flash_time: float = 0.12
## How far the dummy tilts when struck (degrees).
@export var wobble_degrees: float = 14.0

@onready var health: HealthComponent = %HealthComponent
@onready var knockback: KnockbackComponent = %KnockbackComponent
@onready var hurtbox: HurtboxComponent = %Hurtbox
@onready var mesh: MeshInstance3D = %Mesh
## Sits at the dummy's feet so the wobble tilts it from the base.
@onready var mesh_pivot: Node3D = %MeshPivot
@onready var body_shape: CollisionShape3D = %CollisionShape3D

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _material: StandardMaterial3D = null
var _spawn_transform: Transform3D
var _wobble_tween: Tween = null


func _ready() -> void:
	add_to_group(LockOnComponent.TARGET_GROUP)
	_spawn_transform = global_transform
	_material = (mesh.get_active_material(0) as StandardMaterial3D).duplicate()
	mesh.material_override = _material
	health.died.connect(_on_died)
	hurtbox.hit_received.connect(_on_hit_received)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	velocity.x = knockback.velocity.x
	velocity.z = knockback.velocity.z
	move_and_slide()


func is_destroyed() -> bool:
	return not visible


func _on_hit_received(hit: HitData) -> void:
	knockback.apply(hit.knockback)
	_flash()
	_wobble(hit.knockback)


func _flash() -> void:
	_material.emission_enabled = true
	_material.emission = flash_color
	_material.emission_energy_multiplier = 1.5
	var tween: Tween = create_tween()
	tween.tween_property(_material, ^"emission_energy_multiplier", 0.0, flash_time)


func _wobble(push: Vector3) -> void:
	if push.length_squared() < 0.0001:
		return
	# Tilt away from the blow around the axis perpendicular to the push.
	var axis: Vector3 = Vector3.UP.cross(push.normalized())
	var tilt: Basis = Basis(axis, deg_to_rad(wobble_degrees))
	if _wobble_tween != null and _wobble_tween.is_valid():
		_wobble_tween.kill()
	# Gives way quickly under the blade, then springs back upright.
	_wobble_tween = create_tween()
	_wobble_tween.tween_property(mesh_pivot, ^"basis", tilt, 0.08) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_wobble_tween.tween_property(mesh_pivot, ^"basis", Basis.IDENTITY, 0.45) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _on_died() -> void:
	remove_from_group(LockOnComponent.TARGET_GROUP)
	Events.enemy_killed.emit(self)
	_set_present(false)
	if respawn_delay > 0.0:
		get_tree().create_timer(respawn_delay, false).timeout.connect(_respawn)


func _respawn() -> void:
	global_transform = _spawn_transform
	knockback.clear()
	velocity = Vector3.ZERO
	health.revive()
	_set_present(true)
	add_to_group(LockOnComponent.TARGET_GROUP)


func _set_present(present: bool) -> void:
	visible = present
	body_shape.set_deferred(&"disabled", not present)
	hurtbox.set_deferred(&"monitorable", present)
	set_physics_process(present)
