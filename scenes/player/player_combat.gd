class_name PlayerCombat
extends Node
## Sword combat for the player: light combo, chargeable heavy attack, running
## attack, blocking, and reactions to incoming hits (stagger, guard break).
##
## PlayerController feeds it input (request_attack, set_block_held,
## set_heavy_held) and reads back whether it may move, how fast it lunges and
## whether it may turn.

signal state_changed(new_state: State)
signal attack_started(attack: AttackData)
signal attack_hit(target: Node3D, hit: HitData)
signal charge_released(power: float)
signal hit_blocked(hit: HitData)
signal guard_broken
signal staggered

enum State { IDLE, WINDUP, ACTIVE, RECOVERY, STAGGER, GUARD_BROKEN, CHARGING }

@export_group("Attacks")
## Light attacks in combo order; the chain loops after the last one.
@export var light_combo: Array[AttackData] = []
@export var heavy_attack: AttackData
## Attack used when the light button is pressed while sprinting.
@export var sprint_attack: AttackData
## How long a button press is remembered while busy (seconds).
@export var input_buffer_time: float = 0.35
## Peak of the lunge curve relative to the attack's lunge_speed. The step
## eases in and out (sine), so ~1.5 keeps the same distance as a flat step.
@export var lunge_peak_scale: float = 1.5

@export_group("Charging")
## Degrees the sword trembles at full charge.
@export var charge_tremble_degrees: float = 3.0

@export_group("Blocking")
## Fraction of damage stopped by a successful block.
@export_range(0.0, 1.0) var block_damage_reduction: float = 0.85
## Stamina lost per point of blocked damage.
@export var block_stamina_per_damage: float = 1.1
## Hits from within this angle of where the hero faces can be blocked.
@export var block_angle_degrees: float = 75.0
@export var block_move_speed: float = 1.8
## Stamina regen multiplier while the guard is up.
@export var block_regen_scale: float = 0.35
@export var guard_break_time: float = 1.1
## Sparks when steel meets steel on a block.
@export var block_effect: PackedScene

@export_group("Getting hit")
@export var stagger_time: float = 0.4

@export_group("Sword poses (pivot rotation, degrees)")
@export var rest_pose: Vector3 = Vector3(-50.0, -10.0, 0.0)
@export var block_pose: Vector3 = Vector3(-10.0, 0.0, 80.0)
@export var block_pose_time: float = 0.12

@export_group("Nodes")
@export var health: HealthComponent
@export var stamina: StaminaComponent
@export var knockback: KnockbackComponent
@export var hitbox: HitboxComponent
@export var hurtbox: HurtboxComponent
## The node the hero faces with (-Z forward); used for block direction.
@export var facing: Node3D
## Rotating node that holds the sword mesh (purely visual).
@export var sword_pivot: Node3D
## Ribbon that follows the blade during the active swing (optional).
@export var sword_trail: SwordTrail
## Phantom Camera noise emitter used for camera shake (optional).
@export var shake_emitter: PhantomCameraNoiseEmitter3D

var state: State = State.IDLE
var current_attack: AttackData = null
## 1 = normal swing, up to the attack's charge_power_multiplier when charged.
var current_power: float = 1.0

var _state_time: float = 0.0
var _combo_index: int = -1  # index of the light attack in progress, -1 = none
var _buffered_attack: StringName = &""
var _buffer_left: float = 0.0
var _block_held: bool = false
var _heavy_held: bool = false
var _was_blocking: bool = false
## Set by the controller while something else owns the body (dodge roll).
var _external_lock: bool = false
var _pose_tween: Tween = null


func _ready() -> void:
	hitbox.hit_landed.connect(_on_hitbox_hit_landed)
	hurtbox.hit_received.connect(_on_hurtbox_hit_received)
	sword_pivot.rotation_degrees = rest_pose


# --- Input from the controller ---------------------------------------------

## kind: &"light", &"heavy" or &"sprint". Remembered for a short time if busy.
func request_attack(kind: StringName) -> void:
	_buffered_attack = kind
	_buffer_left = input_buffer_time


func set_block_held(held: bool) -> void:
	_block_held = held


## While held at the top of a chargeable windup, the blow keeps charging.
func set_heavy_held(held: bool) -> void:
	_heavy_held = held


func set_external_lock(locked: bool) -> void:
	_external_lock = locked


# --- Queries for the controller ---------------------------------------------

func is_attacking() -> bool:
	return state == State.WINDUP or state == State.CHARGING \
			or state == State.ACTIVE or state == State.RECOVERY


func is_charging() -> bool:
	return state == State.CHARGING


## 0..1 while charging.
func get_charge_ratio() -> float:
	if state != State.CHARGING or current_attack == null:
		return 0.0
	return clampf(_state_time / current_attack.max_charge_time, 0.0, 1.0)


func is_blocking() -> bool:
	return state == State.IDLE and _block_held and not _external_lock


## Stunned states take all control away from the player.
func is_stunned() -> bool:
	return state == State.STAGGER or state == State.GUARD_BROKEN


## Free movement is allowed only when idle (blocking slows it down).
func can_move() -> bool:
	return state == State.IDLE


## A roll may cancel recovery, but not windup, charging or the active swing.
func can_dodge() -> bool:
	return state == State.IDLE or state == State.RECOVERY


## The hero may still turn during windup and charging to aim the swing.
func can_turn_while_attacking() -> bool:
	return state == State.WINDUP or state == State.CHARGING


## Forward step speed this frame while attacking (m/s). The step swells and
## fades like a real weight shift instead of switching on and off.
func get_lunge_speed() -> float:
	if current_attack == null:
		return 0.0
	var lunge_windup: float = current_attack.windup_time * current_attack.lunge_start_ratio
	var window: float = lunge_windup + current_attack.active_time
	if window <= 0.0:
		return 0.0
	var elapsed: float = -1.0
	if state == State.WINDUP:
		elapsed = _state_time - (current_attack.windup_time - lunge_windup)
	elif state == State.ACTIVE:
		elapsed = lunge_windup + _state_time
	if elapsed < 0.0:
		return 0.0
	var t: float = clampf(elapsed / window, 0.0, 1.0)
	return current_attack.lunge_speed * lunge_peak_scale * sin(t * PI)


## Cancels an attack in recovery (used when the hero rolls out of it).
func cancel_attack() -> void:
	if not is_attacking():
		return
	_end_swing()
	current_attack = null
	_combo_index = -1
	_set_state(State.IDLE)
	_tween_pose(rest_pose, 0.15, Tween.EASE_OUT)


# --- State machine ------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_state_time += delta
	if _buffer_left > 0.0:
		_buffer_left -= delta
		if _buffer_left <= 0.0:
			_buffered_attack = &""

	match state:
		State.IDLE:
			_update_blocking()
			if _buffered_attack != &"" and not _external_lock:
				_try_start_buffered(false)
		State.WINDUP:
			if _state_time >= current_attack.windup_time:
				if current_attack.chargeable and _heavy_held:
					_set_state(State.CHARGING)
				else:
					_enter_active(1.0)
		State.CHARGING:
			_process_charging()
		State.ACTIVE:
			if _state_time >= current_attack.active_time:
				_enter_recovery()
		State.RECOVERY:
			if _buffered_attack != &"" and _state_time >= current_attack.combo_window_start:
				if _try_start_buffered(true):
					return
			if _state_time >= current_attack.recovery_time:
				current_attack = null
				_combo_index = -1
				_set_state(State.IDLE)
		State.STAGGER:
			if _state_time >= stagger_time:
				_set_state(State.IDLE)
				_tween_pose(rest_pose, 0.2, Tween.EASE_OUT)
		State.GUARD_BROKEN:
			if _state_time >= guard_break_time:
				_set_state(State.IDLE)
				_tween_pose(rest_pose, 0.25, Tween.EASE_OUT)

	# Leaving IDLE drops the guard; the new state already set its own sword pose.
	if state != State.IDLE and _was_blocking:
		_was_blocking = false
		stamina.regen_scale = 1.0


func _process_charging() -> void:
	var ratio: float = get_charge_ratio()
	if not _heavy_held or ratio >= 1.0:
		var power: float = lerpf(1.0, current_attack.charge_power_multiplier, ratio)
		charge_released.emit(power)
		_enter_active(power)
		return
	# The arms strain: the raised sword trembles harder the longer it is held.
	if _pose_tween != null and _pose_tween.is_valid():
		_pose_tween.kill()
	var tremble: float = charge_tremble_degrees * ratio
	sword_pivot.rotation_degrees = current_attack.windup_pose + Vector3(
			randf_range(-tremble, tremble), randf_range(-tremble, tremble), randf_range(-tremble, tremble))


func _try_start_buffered(chaining: bool) -> bool:
	var attack: AttackData = null
	var next_index: int = -1
	match _buffered_attack:
		&"heavy":
			attack = heavy_attack
		&"sprint":
			# A running attack only starts from a run, never mid-combo.
			attack = sprint_attack if not chaining and sprint_attack != null else null
			next_index = 0  # a following light attack continues with the 2nd combo hit
			if attack == null and not light_combo.is_empty():
				next_index = (_combo_index + 1) % light_combo.size() if chaining else 0
				attack = light_combo[next_index]
		_:
			if not light_combo.is_empty():
				next_index = (_combo_index + 1) % light_combo.size() if chaining else 0
				attack = light_combo[next_index]
	if attack == null:
		_buffered_attack = &""
		return false
	# Not enough stamina: the swing simply does not happen.
	if not stamina.try_consume(attack.stamina_cost):
		_buffered_attack = &""
		_buffer_left = 0.0
		return false
	_buffered_attack = &""
	_buffer_left = 0.0
	_combo_index = next_index
	_start_attack(attack)
	return true


func _start_attack(attack: AttackData) -> void:
	_end_swing()
	current_attack = attack
	current_power = 1.0
	_set_state(State.WINDUP)
	# Slow, heavy lift: fast at first, easing into the top of the windup.
	_tween_pose(attack.windup_pose, attack.windup_time, Tween.EASE_OUT)
	attack_started.emit(attack)


func _enter_active(power: float) -> void:
	current_power = power
	_set_state(State.ACTIVE)
	# The blade accelerates through the arc.
	_tween_pose(current_attack.strike_pose, current_attack.active_time, Tween.EASE_IN)
	hitbox.activate(current_attack, power)
	if sword_trail != null:
		sword_trail.start()


func _enter_recovery() -> void:
	_end_swing()
	_set_state(State.RECOVERY)
	_tween_pose(rest_pose, current_attack.recovery_time, Tween.EASE_IN_OUT)


func _end_swing() -> void:
	hitbox.deactivate()
	if sword_trail != null:
		sword_trail.stop()


func _set_state(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	state_changed.emit(new_state)


# --- Blocking -----------------------------------------------------------------

func _update_blocking() -> void:
	var blocking: bool = is_blocking()
	if blocking != _was_blocking:
		_set_blocking_visual(blocking)


func _set_blocking_visual(blocking: bool) -> void:
	_was_blocking = blocking
	stamina.regen_scale = block_regen_scale if blocking else 1.0
	_tween_pose(block_pose if blocking else rest_pose, block_pose_time, Tween.EASE_OUT)


func _is_in_block_arc(hit: HitData) -> bool:
	var to_attacker: Vector3 = hit.get_direction_to_attacker(facing.global_position)
	if to_attacker == Vector3.ZERO:
		return true
	var forward: Vector3 = -facing.global_basis.z
	forward.y = 0.0
	return rad_to_deg(forward.normalized().angle_to(to_attacker)) <= block_angle_degrees


func _spawn_block_effect() -> void:
	if block_effect == null:
		return
	var effect: Node3D = block_effect.instantiate() as Node3D
	var world: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	world.add_child(effect)
	# Where the blade crosses in front of the chest.
	effect.global_position = facing.global_position + Vector3.UP * 1.3 - facing.global_basis.z * 0.6
	effect.global_basis = facing.global_basis


# --- Being hit ----------------------------------------------------------------

func _on_hurtbox_hit_received(hit: HitData) -> void:
	if is_blocking() and _is_in_block_arc(hit):
		var cost: float = hit.damage * block_stamina_per_damage
		if stamina.has_stamina(cost):
			stamina.drain(cost)
			health.take_damage(hit.damage * (1.0 - block_damage_reduction))
			knockback.apply(hit.knockback * 0.4)
			_spawn_block_effect()
			HitStop.freeze(0.05)
			_shake(1.0)
			hit_blocked.emit(hit)
			return
		# Not enough stamina to hold the guard: it breaks open.
		stamina.drain(stamina.current_stamina)
		health.take_damage(hit.damage * (1.0 - block_damage_reduction * 0.5))
		knockback.apply(hit.knockback * 0.7)
		_interrupt(State.GUARD_BROKEN)
		_tween_pose(Vector3(30.0, 0.0, 40.0), 0.2, Tween.EASE_OUT)
		_spawn_block_effect()
		_shake(2.5)
		guard_broken.emit()
		return

	health.take_damage(hit.damage)
	knockback.apply(hit.knockback)
	if not health.is_dead():
		_interrupt(State.STAGGER)
		_tween_pose(rest_pose + Vector3(25.0, 0.0, 0.0), 0.15, Tween.EASE_OUT)
		staggered.emit()
	_shake(2.0)


func _interrupt(new_state: State) -> void:
	_end_swing()
	current_attack = null
	_combo_index = -1
	_buffered_attack = &""
	_buffer_left = 0.0
	_set_state(new_state)


# --- Dealing hits -------------------------------------------------------------

func _on_hitbox_hit_landed(hurtbox_hit: HurtboxComponent, hit: HitData) -> void:
	# Charged blows freeze and shake a little longer.
	HitStop.freeze(hit.attack.hit_stop_time * sqrt(hit.power))
	_shake(hit.attack.camera_shake * hit.power)
	var target: Node3D = hurtbox_hit.owner as Node3D
	attack_hit.emit(target, hit)
	Events.hit_landed.emit(hit.attacker, target, hit.damage)


# --- Feel helpers ---------------------------------------------------------------

func _shake(amplitude: float) -> void:
	if shake_emitter == null or shake_emitter.noise == null or amplitude <= 0.0:
		return
	shake_emitter.noise.amplitude = amplitude
	shake_emitter.emit()


func _tween_pose(target: Vector3, duration: float, ease_type: Tween.EaseType) -> void:
	if _pose_tween != null and _pose_tween.is_valid():
		_pose_tween.kill()
	_pose_tween = create_tween()
	_pose_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_pose_tween.tween_property(sword_pivot, ^"rotation_degrees", target, maxf(duration, 0.01)) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(ease_type)
