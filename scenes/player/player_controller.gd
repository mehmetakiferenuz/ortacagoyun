class_name PlayerController
extends CharacterBody3D
## The hero: a 2 m peasant carrying a zweihander.
## Handles locomotion (walk, sprint, dodge roll), facing and lock-on, and feeds
## input to PlayerCombat. Health, stamina, camera, targeting and combat live in
## child components.

@export_group("Movement")
@export var walk_speed: float = 3.6
@export var sprint_speed: float = 6.2
## Speed while locked on (strafing around a target).
@export var strafe_speed: float = 2.8
@export var acceleration: float = 14.0
@export var deceleration: float = 18.0
## How fast the body turns to face the move direction (higher = snappier).
@export var turn_speed: float = 10.0
## Turn speed while winding up an attack (small, so swings can be aimed a bit).
@export var attack_turn_speed: float = 4.0

@export_group("Stamina costs")
@export var sprint_stamina_per_second: float = 18.0
@export var dodge_stamina_cost: float = 25.0

@export_group("Dodge roll")
@export var dodge_speed: float = 8.5
@export var dodge_duration: float = 0.45
## Invulnerability window, measured from the start of the roll.
@export var dodge_iframe_duration: float = 0.3

@onready var health: HealthComponent = %HealthComponent
@onready var stamina: StaminaComponent = %StaminaComponent
@onready var lock_on: LockOnComponent = %LockOnComponent
@onready var camera: ThirdPersonCameraComponent = %ThirdPersonCameraComponent
@onready var combat: PlayerCombat = %PlayerCombat
@onready var knockback: KnockbackComponent = %KnockbackComponent
@onready var visual: Node3D = %Visual

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _dodge_time_left: float = 0.0
var _dodge_direction: Vector3 = Vector3.ZERO
## Sprint stays blocked after stamina runs out until the button is released.
var _sprint_locked_out: bool = false


func _ready() -> void:
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	stamina.stamina_changed.connect(_on_stamina_changed)
	lock_on.target_changed.connect(_on_lock_on_target_changed)


func _unhandled_input(event: InputEvent) -> void:
	if health.is_dead():
		return
	if event.is_action_pressed(&"lock_on"):
		lock_on.toggle(camera.get_flat_forward())
	elif event.is_action_pressed(&"dodge"):
		_try_dodge()
	elif event.is_action_pressed(&"attack_light"):
		combat.request_attack(&"light")
	elif event.is_action_pressed(&"attack_heavy"):
		combat.request_attack(&"heavy")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var alive: bool = not health.is_dead()
	combat.set_block_held(alive and Input.is_action_pressed(&"block"))
	combat.set_external_lock(is_dodging() or not alive)

	if is_dodging():
		_process_dodge(delta)
	elif not alive or combat.is_stunned():
		_apply_horizontal(Vector3.ZERO, deceleration, delta)
	elif combat.is_attacking():
		_process_attack_movement(delta)
	else:
		_process_locomotion(delta)

	velocity.x += knockback.velocity.x
	velocity.z += knockback.velocity.z
	move_and_slide()
	velocity.x -= knockback.velocity.x
	velocity.z -= knockback.velocity.z


func is_dodging() -> bool:
	return _dodge_time_left > 0.0


## Camera-relative input direction on the ground plane.
func get_move_direction() -> Vector3:
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if input == Vector2.ZERO:
		return Vector3.ZERO
	var basis_yaw: Basis = Basis(Vector3.UP, camera.get_yaw())
	var direction: Vector3 = basis_yaw * Vector3(input.x, 0.0, input.y)
	return direction.limit_length(1.0)


## Direction the hero's body faces (-Z of the visual), flat.
func get_facing() -> Vector3:
	var forward: Vector3 = -visual.global_basis.z
	forward.y = 0.0
	return forward.normalized()


func _process_locomotion(delta: float) -> void:
	var direction: Vector3 = get_move_direction()
	var wants_sprint: bool = Input.is_action_pressed(&"sprint")
	if not wants_sprint:
		_sprint_locked_out = false

	var speed: float = walk_speed
	var sprinting: bool = false
	if combat.is_blocking():
		speed = combat.block_move_speed
	elif lock_on.is_locked():
		speed = strafe_speed
	if wants_sprint and not combat.is_blocking() and not _sprint_locked_out and direction != Vector3.ZERO:
		if stamina.drain(sprint_stamina_per_second * delta):
			speed = sprint_speed
			sprinting = true
		else:
			_sprint_locked_out = true

	var rate: float = acceleration if direction != Vector3.ZERO else deceleration
	_apply_horizontal(direction * speed, rate, delta)

	# Face the target while locked (unless sprinting away), otherwise face movement.
	if lock_on.is_locked() and not sprinting:
		_face(lock_on.current_target.global_position - global_position, turn_speed, delta)
	elif direction != Vector3.ZERO:
		_face(direction, turn_speed, delta)


func _process_attack_movement(delta: float) -> void:
	# The body commits to the swing: only the lunge moves it forward.
	if combat.can_turn_while_attacking():
		var aim: Vector3 = get_move_direction()
		if lock_on.is_locked():
			aim = lock_on.current_target.global_position - global_position
		if aim != Vector3.ZERO:
			_face(aim, attack_turn_speed, delta)
	var lunge: Vector3 = get_facing() * combat.get_lunge_speed()
	_apply_horizontal(lunge, acceleration * 2.0, delta)


func _try_dodge() -> void:
	if is_dodging() or not is_on_floor() or not combat.can_dodge():
		return
	if not stamina.try_consume(dodge_stamina_cost):
		return
	combat.cancel_attack()
	var direction: Vector3 = get_move_direction()
	if direction == Vector3.ZERO:
		direction = -get_facing()  # no input: hop backwards
	_dodge_direction = direction.normalized()
	_dodge_time_left = dodge_duration
	health.invulnerable = true


func _process_dodge(delta: float) -> void:
	_dodge_time_left -= delta
	velocity.x = _dodge_direction.x * dodge_speed
	velocity.z = _dodge_direction.z * dodge_speed
	if dodge_duration - _dodge_time_left >= dodge_iframe_duration:
		health.invulnerable = false
	if _dodge_time_left <= 0.0:
		_dodge_time_left = 0.0
		health.invulnerable = false


func _apply_horizontal(target: Vector3, rate: float, delta: float) -> void:
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(Vector3(target.x, 0.0, target.z), rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _face(direction: Vector3, speed: float, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	# Model faces -Z, so the yaw that points it along `direction`:
	var target_yaw: float = atan2(-direction.x, -direction.z)
	var weight: float = 1.0 - exp(-speed * delta)
	visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, weight)


func _on_health_changed(current: float, maximum: float) -> void:
	Events.player_health_changed.emit(current, maximum)


func _on_stamina_changed(current: float, maximum: float) -> void:
	Events.player_stamina_changed.emit(current, maximum)


func _on_lock_on_target_changed(target: Node3D) -> void:
	Events.lock_on_target_changed.emit(target)


func _on_died() -> void:
	lock_on.release()
	Events.player_died.emit()
