class_name Enemy
extends CharacterBody3D
## Body shared by every walking enemy: moves where the AI asks, turns, takes hits,
## dies. The decisions live in the LimboAI behavior tree (BTPlayer node), the
## weapon in EnemyCombat, the senses in PerceptionComponent.
##
## Each physics frame the active AI task calls move_to() / move_along() / face().
## When nobody asks for anything the enemy simply slows down and stands.

@export_group("Movement")
@export var walk_speed: float = 1.5
## Speed while circling around the target.
@export var strafe_speed: float = 1.7
@export var run_speed: float = 4.4
@export var acceleration: float = 11.0
@export var deceleration: float = 14.0
## Higher = turns quicker.
@export var turn_speed: float = 7.0
## Turn speed while winding up a blow (low, so the player can step around it).
@export var attack_turn_speed: float = 3.5
## A lunge stops this close to the target, so there is room to swing the weapon.
@export var lunge_stop_distance: float = 1.3

@export_group("Companions")
## Enemies this close are warned when he spots the player.
@export var alert_radius: float = 9.0
## Keeps at least this much room to companions while moving around.
@export var companion_distance: float = 2.1

@export_group("Getting hit")
## The visible body, which lights up when he is hit.
@export var model: Node3D
@export var flinch_degrees: float = 12.0
@export var stagger_degrees: float = 24.0
## Share of the push left when a blow breaks his balance: he reels on the spot
## instead of flying off, so the hero can reach him for a finisher.
@export_range(0.0, 1.0) var stagger_knockback_scale: float = 0.45
@export var flash_color: Color = Color(0.9, 0.35, 0.2)
@export var flash_time: float = 0.12
@export_range(0.0, 1.0) var flash_strength: float = 0.28

@export_group("Death")
## Seconds the body stays on the ground.
@export var corpse_time: float = 6.0
## Seconds after that before he comes back at his post. 0 = gone for good.
@export var respawn_delay: float = 0.0

@onready var health: HealthComponent = %HealthComponent
@onready var knockback: KnockbackComponent = %KnockbackComponent
@onready var combat: EnemyCombat = %EnemyCombat
@onready var perception: PerceptionComponent = %PerceptionComponent
@onready var hurtbox: HurtboxComponent = %Hurtbox
@onready var visual: Node3D = %Visual
@onready var body_motion: BodyMotionComponent = %Model
@onready var navigation: NavigationAgent3D = %NavigationAgent3D
@onready var brain: BTPlayer = %BTPlayer

## Where he was placed in the level; he returns here when he loses the player.
var home: Transform3D
## Set when a new target is spotted, cleared by the ReactToSighting task.
var sighting_pending: bool = false
## Set when he is staggered: he jumps clear as soon as he is steady again, so he
## cannot be beaten to death without ever getting a turn. Cleared by EvadeAttack.
var needs_space: bool = false

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _wanted_velocity: Vector3 = Vector3.ZERO
var _wanted_facing: Vector3 = Vector3.ZERO
var _flash_material: StandardMaterial3D = null
var _flash_tween: Tween = null
## Every visible part of the body, weapon not included.
var _skin: Array[MeshInstance3D] = []


func _ready() -> void:
	add_to_group(LockOnComponent.TARGET_GROUP)
	home = global_transform
	_prepare_flash()
	hurtbox.hit_received.connect(_on_hit_received)
	health.died.connect(_on_died)
	perception.target_spotted.connect(_on_target_spotted)
	perception.target_lost.connect(_on_target_lost)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	body_motion.dazed = combat.is_dazed()

	var wanted: Vector3 = Vector3.ZERO
	if combat.is_attacking():
		wanted = get_facing() * combat.get_lunge_speed()
		if get_target() != null:
			if distance_to(get_target().global_position) < lunge_stop_distance:
				wanted = Vector3.ZERO
			if combat.can_turn():
				_turn_towards(get_target().global_position - global_position, attack_turn_speed, delta)
	elif not combat.is_stunned():
		wanted = _wanted_velocity
		_turn_towards(_wanted_facing, turn_speed, delta)
	_wanted_velocity = Vector3.ZERO
	_wanted_facing = Vector3.ZERO

	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var rate: float = deceleration if wanted == Vector3.ZERO else acceleration
	if combat.is_attacking():
		rate = acceleration * 2.0
	horizontal = horizontal.move_toward(wanted, rate * delta)
	velocity.x = horizontal.x + knockback.velocity.x
	velocity.z = horizontal.z + knockback.velocity.z
	move_and_slide()
	velocity.x -= knockback.velocity.x
	velocity.z -= knockback.velocity.z


# --- For the AI tasks -------------------------------------------------------------

func get_target() -> Node3D:
	return perception.target


func is_dead() -> bool:
	return health.is_dead()


## Flat distance to a point.
func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Direction the body faces, flat.
func get_facing() -> Vector3:
	var forward: Vector3 = -visual.global_basis.z
	forward.y = 0.0
	return forward.normalized()


## Walks to `point` around obstacles (navigation mesh) this frame, facing the way he goes.
func move_to(point: Vector3, speed: float) -> void:
	if navigation.target_position.distance_to(point) > 0.25:
		navigation.target_position = point
	var next: Vector3 = point
	# Without a baked navigation map, walk straight at it.
	if NavigationServer3D.map_get_iteration_id(navigation.get_navigation_map()) > 0:
		var path_point: Vector3 = navigation.get_next_path_position()
		if distance_to(path_point) > 0.05:
			next = path_point
	var direction: Vector3 = next - global_position
	direction.y = 0.0
	move_along(direction.normalized(), speed)
	face(direction)


## Moves in `direction` this frame without turning, making room for companions.
func move_along(direction: Vector3, speed: float) -> void:
	var way: Vector3 = Vector3(direction.x, 0.0, direction.z).limit_length(1.0)
	for companion: Enemy in get_companions():
		var apart: Vector3 = global_position - companion.global_position
		apart.y = 0.0
		var distance: float = apart.length()
		if distance > 0.01 and distance < companion_distance:
			way += apart / distance * (1.0 - distance / companion_distance) * 2.0
	_wanted_velocity = way.limit_length(1.0) * speed


## The other living enemies.
func get_companions() -> Array[Enemy]:
	var companions: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(LockOnComponent.TARGET_GROUP):
		var other: Enemy = node as Enemy
		if other != null and other != self:
			companions.append(other)
	return companions


## Turns towards `direction` this frame.
func face(direction: Vector3) -> void:
	_wanted_facing = Vector3(direction.x, 0.0, direction.z)


## A quick push off the ground (dodging back).
func hop(direction: Vector3, speed: float) -> void:
	var push: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized() * speed
	velocity.x = push.x
	velocity.z = push.z


# --- Reactions --------------------------------------------------------------------

func _on_target_spotted(target: Node3D) -> void:
	sighting_pending = true
	combat.set_on_guard(true)
	for companion: Enemy in get_companions():
		if companion.perception.is_physics_processing() and distance_to(companion.global_position) <= alert_radius:
			companion.perception.alert(target)


func _on_target_lost() -> void:
	sighting_pending = false
	combat.set_on_guard(false)


func _on_hit_received(hit: HitData) -> void:
	knockback.apply(hit.knockback)  # before the damage: decides which way he falls
	health.take_damage(hit.damage)
	_flash()
	if health.is_dead():
		return
	if hit.attacker != null:
		perception.alert(hit.attacker)
	sighting_pending = false  # no time to be surprised
	var is_staggered: bool = combat.take_poise_damage(hit.poise_damage)
	if hit.attack != null and hit.attack.is_finisher:
		combat.survive_finisher()
		is_staggered = true
	elif is_staggered and not (hit.attack != null and hit.attack.cleaves):
		knockback.velocity *= stagger_knockback_scale
	needs_space = needs_space or is_staggered
	body_motion.play_flinch(hit.knockback, stagger_degrees if is_staggered else flinch_degrees)


## A glow laid over the whole model for a moment, whatever materials it has.
func _prepare_flash() -> void:
	for mesh: Node in model.find_children("*", "MeshInstance3D", true, false):
		_skin.append(mesh as MeshInstance3D)
	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _flash() -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	_flash_material.albedo_color = Color(flash_color, flash_strength)
	_set_overlay(_flash_material)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_material, ^"albedo_color:a", 0.0, flash_time)
	_flash_tween.tween_callback(_set_overlay.bind(null))


func _set_overlay(overlay: Material) -> void:
	for mesh: MeshInstance3D in _skin:
		mesh.material_overlay = overlay


func _on_died() -> void:
	remove_from_group(LockOnComponent.TARGET_GROUP)
	combat.die()
	body_motion.collapse(knockback.velocity)
	_set_alive(false)
	Events.enemy_killed.emit(self)
	get_tree().create_timer(corpse_time, false).timeout.connect(_remove_corpse)


func _remove_corpse() -> void:
	if respawn_delay <= 0.0:
		queue_free()
		return
	visible = false
	get_tree().create_timer(respawn_delay, false).timeout.connect(_respawn)


func _respawn() -> void:
	global_transform = home
	visual.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	knockback.clear()
	combat.reset()
	needs_space = false
	body_motion.stand_up()
	health.revive()
	visible = true
	_set_alive(true)
	add_to_group(LockOnComponent.TARGET_GROUP)


## A dead enemy neither thinks, sees, blocks the way nor gets hit. His body still
## slides and falls with physics.
func _set_alive(alive: bool) -> void:
	collision_layer = 4 if alive else 0
	collision_mask = 7 if alive else 1
	hurtbox.set_deferred(&"monitorable", alive)
	perception.forget()
	perception.set_physics_process(alive)
	brain.active = alive


func _turn_towards(direction: Vector3, speed: float, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-direction.x, -direction.z) - global_rotation.y
	visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-speed * delta))
