class_name PlayerController
extends CharacterBody3D
## The hero: a 2 m peasant carrying a zweihander.
## Handles locomotion (walk, sprint, dodge roll), facing and lock-on, and feeds
## input to PlayerCombat. Health, stamina, mana, spells, camera, targeting, combat and the
## procedural body motion live in child components.
##
## The movement is tuned to feel heavy: the hero has to turn before he can run
## at full speed, builds up to a sprint slowly, carves wide turns while
## sprinting and gets winded when his stamina runs dry.

@export_group("Movement")
@export var walk_speed: float = 3.6
@export var sprint_speed: float = 6.2
## Speed while locked on (strafing around a target).
@export var strafe_speed: float = 2.8
@export var acceleration: float = 12.0
## Acceleration above walking speed: a big man takes a moment to get running.
@export var sprint_acceleration: float = 6.0
@export var deceleration: float = 16.0
## Turn speed at walking pace (higher = snappier).
@export var turn_speed: float = 10.0
## Turn speed at full sprint: wide, heavy arcs.
@export var sprint_turn_speed: float = 4.0
## Turn speed while winding up an attack (small, so swings can be aimed a bit).
@export var attack_turn_speed: float = 4.0
## Turn speed towards the enemy while winding up a finisher.
@export var finisher_turn_speed: float = 14.0
## Turn speed while gathering a spell.
@export var cast_turn_speed: float = 9.0
## Speed multiplier when asked to move straight away from where the body faces.
## The hero turns first and only then picks up speed.
@export_range(0.0, 1.0) var reverse_speed_factor: float = 0.3

@export_group("Stamina")
@export var sprint_stamina_per_second: float = 18.0
@export var dodge_stamina_cost: float = 25.0
## Seconds the hero is winded after his stamina hits zero.
@export var winded_time: float = 1.2
## Movement speed multiplier while winded.
@export_range(0.0, 1.0) var winded_speed_factor: float = 0.65

@export_group("Dodge roll")
## Speed at the start of the roll; it eases down to dodge_end_speed.
@export var dodge_speed: float = 9.5
@export var dodge_end_speed: float = 3.0
@export var dodge_duration: float = 0.5
## Invulnerability window, measured from the start of the roll.
@export var dodge_iframe_duration: float = 0.32
## Short moment after the roll where the hero gets back on his feet.
@export var dodge_recovery_time: float = 0.15
## Dodge with no movement input: a short hop backwards instead of a roll.
@export_range(0.0, 1.0) var backstep_distance_factor: float = 0.6

## A dodge pressed while a swing still holds the hero is remembered this long.
@export var dodge_buffer_time: float = 0.35

@export_group("Getting hit")
## How far the body rocks away from an unblocked blow (degrees).
@export var hit_flinch_degrees: float = 14.0
## Smaller rock when a heavy swing carries him through the blow.
@export var armored_flinch_degrees: float = 6.0

@onready var health: HealthComponent = %HealthComponent
@onready var stamina: StaminaComponent = %StaminaComponent
@onready var mana: ManaComponent = %ManaComponent
@onready var spells: SpellCasterComponent = %SpellCasterComponent
@onready var lock_on: LockOnComponent = %LockOnComponent
@onready var camera: ThirdPersonCameraComponent = %ThirdPersonCameraComponent
@onready var combat: PlayerCombat = %PlayerCombat
@onready var knockback: KnockbackComponent = %KnockbackComponent
@onready var body_motion: BodyMotionComponent = %Model
@onready var visual: Node3D = %Visual
## Decides which of the enemies around him may attack.
@onready var attack_turns: AttackTurnsComponent = %AttackTurnsComponent

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _dodge_time: float = -1.0  # time since roll start, -1 = not rolling
var _dodge_direction: Vector3 = Vector3.ZERO
var _dodge_speed_scale: float = 1.0
var _dodge_buffer_left: float = 0.0
var _recovery_left: float = 0.0
var _winded_left: float = 0.0
## Sprint stays blocked after stamina runs out until the button is released.
var _sprint_locked_out: bool = false
var _sprinting: bool = false


func _ready() -> void:
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	stamina.stamina_changed.connect(_on_stamina_changed)
	stamina.exhausted.connect(_on_stamina_exhausted)
	mana.mana_changed.connect(_on_mana_changed)
	spells.cast_denied.connect(_on_cast_denied)
	spells.cast_released.connect(_on_cast_released)
	lock_on.target_changed.connect(_on_lock_on_target_changed)
	combat.staggered.connect(_on_staggered)
	combat.hit_shrugged_off.connect(_on_hit_shrugged_off)


func _unhandled_input(event: InputEvent) -> void:
	if health.is_dead():
		return
	if event.is_action_pressed(&"lock_on"):
		lock_on.toggle(camera.get_flat_forward())
	elif event.is_action_pressed(&"dodge"):
		_request_dodge()
	elif event.is_action_pressed(&"attack_light"):
		_dodge_buffer_left = 0.0  # the last button pressed wins
		combat.request_attack(&"sprint" if is_sprinting() else &"light")
	elif event.is_action_pressed(&"attack_heavy"):
		_dodge_buffer_left = 0.0
		combat.request_attack(&"heavy")
	elif event.is_action_pressed(&"cast_spell"):
		_dodge_buffer_left = 0.0
		combat.request_attack(&"spell")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	if _winded_left > 0.0:
		_winded_left -= delta
	if _dodge_buffer_left > 0.0:
		_dodge_buffer_left -= delta
		if combat.is_stunned() or health.is_dead():
			_dodge_buffer_left = 0.0
		elif combat.can_dodge():
			_dodge_buffer_left = 0.0
			_try_dodge()

	var alive: bool = not health.is_dead()
	combat.set_block_held(alive and Input.is_action_pressed(&"block"))
	combat.set_light_held(alive and Input.is_action_pressed(&"attack_light"))
	combat.set_heavy_held(alive and Input.is_action_pressed(&"attack_heavy"))
	camera.close_up = combat.is_finishing()
	combat.set_external_lock(is_dodging() or is_recovering() or not alive)

	_sprinting = false
	if is_dodging():
		_process_dodge(delta)
	elif is_recovering():
		_recovery_left -= delta
		_apply_horizontal(Vector3.ZERO, deceleration, delta)
	elif not alive or combat.is_stunned():
		_apply_horizontal(Vector3.ZERO, deceleration, delta)
	elif combat.is_attacking():
		_process_attack_movement(delta)
	elif combat.is_casting():
		_process_cast_movement(delta)
	else:
		_process_locomotion(delta)

	velocity.x += knockback.velocity.x
	velocity.z += knockback.velocity.z
	move_and_slide()
	velocity.x -= knockback.velocity.x
	velocity.z -= knockback.velocity.z


func is_dodging() -> bool:
	return _dodge_time >= 0.0


## True during the short get-up after a roll.
func is_recovering() -> bool:
	return _recovery_left > 0.0


func is_winded() -> bool:
	return _winded_left > 0.0


## True while actually running at sprint speed (used for the running attack).
func is_sprinting() -> bool:
	return _sprinting or (Input.is_action_pressed(&"sprint") and get_horizontal_speed() > walk_speed * 1.15)


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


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
	if combat.is_blocking():
		speed = combat.block_move_speed
	elif lock_on.is_locked():
		speed = strafe_speed
	var can_sprint: bool = wants_sprint and not combat.is_blocking() and not is_winded() \
			and not _sprint_locked_out and direction != Vector3.ZERO
	if can_sprint:
		if stamina.drain(sprint_stamina_per_second * delta):
			speed = sprint_speed
			_sprinting = true
		else:
			_sprint_locked_out = true
	if is_winded():
		speed *= winded_speed_factor

	var strafing: bool = lock_on.is_locked() and not _sprinting
	# Free movement: the body must face where it is going before it can run.
	if not strafing and direction != Vector3.ZERO:
		var alignment: float = get_facing().dot(direction.normalized())
		speed *= lerpf(reverse_speed_factor, 1.0, smoothstep(-0.3, 0.9, alignment))

	var rate: float = deceleration
	if direction != Vector3.ZERO:
		rate = sprint_acceleration if get_horizontal_speed() >= walk_speed * 0.95 and _sprinting else acceleration
	_apply_horizontal(direction * speed, rate, delta)

	# Turning slows down as the hero speeds up.
	var speed_ratio: float = clampf(inverse_lerp(walk_speed, sprint_speed, get_horizontal_speed()), 0.0, 1.0)
	var current_turn_speed: float = lerpf(turn_speed, sprint_turn_speed, speed_ratio)
	if strafing:
		_face(lock_on.current_target.global_position - global_position, turn_speed, delta)
	elif direction != Vector3.ZERO:
		_face(direction, current_turn_speed, delta)


func _process_attack_movement(delta: float) -> void:
	# The body commits to the swing: only the lunge moves it forward.
	if combat.is_finishing() and is_instance_valid(combat.finisher_target):
		if combat.can_turn_while_attacking():
			_face(combat.finisher_target.global_position - global_position, finisher_turn_speed, delta)
	elif combat.can_turn_while_attacking():
		var aim: Vector3 = get_move_direction()
		if lock_on.is_locked():
			aim = lock_on.current_target.global_position - global_position
		if aim != Vector3.ZERO:
			_face(aim, attack_turn_speed, delta)
	var lunge: Vector3 = get_facing() * combat.get_lunge_speed()
	_apply_horizontal(lunge, acceleration * 2.0, delta)


## Stands his ground while casting and turns to where the spell should go: the
## locked enemy, the direction held on the stick, or where the camera looks.
func _process_cast_movement(delta: float) -> void:
	if combat.can_turn_while_casting():
		var aim: Vector3 = get_move_direction()
		if lock_on.is_locked():
			aim = lock_on.current_target.global_position - global_position
		elif aim == Vector3.ZERO:
			aim = camera.get_flat_forward()
		_face(aim, cast_turn_speed, delta)
	_apply_horizontal(Vector3.ZERO, deceleration, delta)


## Rolls now, or as soon as the swing in progress lets go of the hero.
func _request_dodge() -> void:
	combat.clear_buffered_attack()
	if (combat.is_attacking() or combat.is_casting()) and not combat.can_dodge():
		_dodge_buffer_left = dodge_buffer_time
		return
	_try_dodge()


func _try_dodge() -> void:
	if is_dodging() or is_recovering() or not is_on_floor() or not combat.can_dodge():
		return
	if not stamina.try_consume(dodge_stamina_cost):
		return
	combat.cancel_attack()
	var direction: Vector3 = get_move_direction()
	var backstep: bool = direction == Vector3.ZERO
	if backstep:
		direction = -get_facing()  # no input: hop backwards, still facing forward
	_dodge_direction = direction.normalized()
	_dodge_speed_scale = backstep_distance_factor if backstep else 1.0
	_dodge_time = 0.0
	health.invulnerable = true
	if backstep:
		body_motion.play_backstep(dodge_duration * 0.8)
		return
	# Free roll: the hero turns into the roll. Locked on: he keeps facing the target.
	if not lock_on.is_locked():
		visual.rotation.y = atan2(-_dodge_direction.x, -_dodge_direction.z)
	body_motion.play_roll(_dodge_direction, dodge_duration)


func _process_dodge(delta: float) -> void:
	_dodge_time += delta
	var t: float = clampf(_dodge_time / dodge_duration, 0.0, 1.0)
	# Explosive start that runs out of momentum.
	var speed: float = lerpf(dodge_speed, dodge_end_speed, pow(t, 1.6)) * _dodge_speed_scale
	velocity.x = _dodge_direction.x * speed
	velocity.z = _dodge_direction.z * speed
	if _dodge_time >= dodge_iframe_duration:
		health.invulnerable = false
	if _dodge_time >= dodge_duration:
		_dodge_time = -1.0
		health.invulnerable = false
		_recovery_left = dodge_recovery_time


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


func _on_mana_changed(current: float, maximum: float) -> void:
	Events.player_mana_changed.emit(current, maximum)


func _on_cast_denied(spell: SpellData) -> void:
	Events.spell_denied.emit(spell.id)


## His whole weight goes into the gesture.
func _on_cast_released(spell: SpellData) -> void:
	body_motion.play_flinch(get_facing(), spell.body_thrust_degrees)


func _on_stamina_exhausted() -> void:
	_winded_left = winded_time


func _on_lock_on_target_changed(target: Node3D) -> void:
	Events.lock_on_target_changed.emit(target)


func _on_staggered() -> void:
	body_motion.play_flinch(knockback.velocity, hit_flinch_degrees)


func _on_hit_shrugged_off(hit: HitData) -> void:
	body_motion.play_flinch(hit.knockback, armored_flinch_degrees)


func _on_died() -> void:
	lock_on.release()
	combat.die()
	body_motion.collapse(knockback.velocity)
	Events.player_died.emit()
