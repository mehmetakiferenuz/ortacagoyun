class_name PlayerCombat
extends Node
## Sword combat for the player: light combo, chargeable heavy attack, running
## attack, blocking, and reactions to incoming hits (stagger, guard break).
## Spells take their turn here too, but SpellCasterComponent does the casting.
##
## PlayerController feeds it input (request_attack, set_block_held,
## set_heavy_held) and reads back whether it may move, how fast it lunges and
## whether it may turn.

signal state_changed(new_state: State)
signal attack_started(attack: AttackData)
signal attack_hit(target: Node3D, hit: HitData)
signal charge_released(power: float)
signal hit_blocked(hit: HitData)
## The guard went up just before the blow: no harm done, a counter is open.
signal hit_parried(hit: HitData)
signal guard_broken
signal staggered
## A blow landed but the swing was too heavy to be stopped by it.
signal hit_shrugged_off(hit: HitData)

enum State { IDLE, WINDUP, ACTIVE, RECOVERY, STAGGER, GUARD_BROKEN, CHARGING, CASTING }

@export_group("Attacks")
## Light attacks in combo order; the chain loops after the last one.
@export var light_combo: Array[AttackData] = []
@export var heavy_attack: AttackData
## Attack used when the light button is pressed while sprinting.
@export var sprint_attack: AttackData
## Quick answer: the light button shortly after a timed block.
@export var counter_attack: AttackData
## Great blow against a reeling enemy: the heavy button while one is in reach.
@export var finisher_attack: AttackData
## How long a button press is remembered while busy (seconds).
@export var input_buffer_time: float = 0.35
## The same for a spell, which has to wait until the swing is completely over.
@export var spell_buffer_time: float = 0.6
## Peak of the lunge curve relative to the attack's lunge_speed. The step
## eases in and out (sine), so ~1.5 keeps the same distance as a flat step.
@export var lunge_peak_scale: float = 1.5

@export_group("Charging")
## Degrees the sword trembles at full charge.
@export var charge_tremble_degrees: float = 3.0

## The button has to stay down this long past the windup before a blow turns into
## its held version (light attack -> sweep), so an ordinary click never does.
@export var held_version_delay: float = 0.1
## Time to draw the sword further back into the held version's windup.
@export var held_version_draw_time: float = 0.2

@export_group("Cleaving")
## Longest the blade pushes against one enemy before the swing gets stuck.
@export var cleave_push_time: float = 0.4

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

@export_group("Timed block")
## A blow that lands within this long after the block button goes down is
## parried: no damage and no stamina lost.
@export var parry_window: float = 0.2
## Pressing again within this long halves the window, so mashing does not work.
@export var parry_spam_time: float = 0.5
## The window never shrinks below this.
@export var parry_window_min: float = 0.07
## How long the counter attack stays available after a timed block.
@export var counter_window: float = 0.9
@export var parry_hit_stop: float = 0.12
## The hero's blade glints while the counter is open.
@export var sword_mesh: MeshInstance3D
@export var counter_glint_color: Color = Color(1.0, 0.85, 0.55)
@export var counter_glint_energy: float = 1.6

@export_group("Finisher")
## The hero moves to this distance from the enemy before the blow falls.
@export var finisher_distance: float = 1.55
## Fastest he may stride in, and step back when he stands too close (m/s).
@export var finisher_stride_speed: float = 6.5
@export var finisher_back_step_speed: float = 2.5
## Portion of the windup in which he gets into place, 0..1.
@export_range(0.1, 1.0) var finisher_stride_ratio: float = 0.85

@export_group("Getting hit")
@export var stagger_time: float = 0.4
## Share of the knockback that still moves the hero when his swing holds.
@export_range(0.0, 1.0) var armored_knockback_scale: float = 0.3

@export_group("Sword poses (pivot rotation, degrees)")
@export var rest_pose: Vector3 = Vector3(-50.0, -10.0, 0.0)
@export var block_pose: Vector3 = Vector3(-10.0, 0.0, 80.0)
@export var dead_pose: Vector3 = Vector3(0.0, 0.0, -165.0)
@export var block_pose_time: float = 0.12

@export_group("Blade contact")
## After the edge bites into something solid the sword is held there this long
## (game time, on top of the hit-stop) before it is pulled free.
@export var blade_bite_time: float = 0.07
## How far (degrees along the swing) the sword springs back when it is pulled free.
@export var blade_recoil_degrees: float = 16.0
@export var blade_recoil_time: float = 0.1
## Time to pull the blade up and clear of the target before returning to guard.
@export var blade_lift_time: float = 0.14
## Physics layers the resting sword keeps out of (world + enemy bodies).
@export_flags_3d_physics var rest_clearance_mask: int = 5
## Most the resting sword may be raised to stay out of a wall or an enemy.
@export var rest_clearance_max_lift: float = 60.0
## How fast the resting sword lifts / lowers (degrees per second).
@export var rest_clearance_speed: float = 240.0

@export_group("Nodes")
@export var health: HealthComponent
@export var stamina: StaminaComponent
@export var knockback: KnockbackComponent
@export var finisher: FinisherComponent
## Magic (optional).
@export var spells: SpellCasterComponent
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
## The reeling enemy the current finisher is meant for.
var finisher_target: Enemy = null
## 1 = normal swing, up to the attack's charge_power_multiplier when charged.
var current_power: float = 1.0

var _state_time: float = 0.0
var _combo_index: int = -1  # index of the light attack in progress, -1 = none
var _buffered_attack: StringName = &""
var _buffer_left: float = 0.0
var _block_held: bool = false
var _heavy_held: bool = false
var _light_held: bool = false
var _was_blocking: bool = false
## The current charge is held with the light button, not the heavy one.
var _charges_with_light: bool = false
## Where the sword was when charging began.
var _charge_from: Quaternion = Quaternion.IDENTITY
var _cleave_time: float = 0.0
var _cleave_push_left: float = 0.0
## Enemies met by the current cleaving swing.
var _cleave_hits: int = 0
## Time left in which the raised guard parries.
var _parry_left: float = 0.0
var _current_parry_window: float = 0.0
var _since_block_press: float = INF
var _counter_left: float = 0.0
var _sword_material: StandardMaterial3D = null
## Set by the controller while something else owns the body (dodge roll).
var _external_lock: bool = false
var _pose_tween: Tween = null
## Extra upward tilt of the resting sword so it does not sink into things.
var _rest_lift: float = 0.0
## The last swing was stopped by a target; the next one must pull free first.
var _blade_in_target: bool = false
var _recoil_quat: Quaternion = Quaternion.IDENTITY


func _ready() -> void:
	hitbox.hit_landed.connect(_on_hitbox_hit_landed)
	hitbox.blade_stopped.connect(_on_blade_stopped)
	hurtbox.hit_received.connect(_on_hurtbox_hit_received)
	if spells != null:
		spells.cast_released.connect(_on_spell_released)
		spells.cast_finished.connect(_on_spell_finished)
	sword_pivot.rotation_degrees = rest_pose
	if sword_mesh != null:
		_sword_material = (sword_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
		_sword_material.emission_enabled = true
		_sword_material.emission = counter_glint_color
		_sword_material.emission_energy_multiplier = 0.0
		sword_mesh.material_override = _sword_material


# --- Input from the controller ---------------------------------------------

## kind: &"light", &"heavy", &"sprint" or &"spell". Remembered for a short time if busy.
func request_attack(kind: StringName) -> void:
	_buffered_attack = kind
	_buffer_left = spell_buffer_time if kind == &"spell" else input_buffer_time


## Forgets a remembered attack press (the player decided to roll instead).
func clear_buffered_attack() -> void:
	_buffered_attack = &""
	_buffer_left = 0.0


func set_block_held(held: bool) -> void:
	if held and not _block_held:
		_open_parry_window()
	_block_held = held


## While held at the top of a chargeable windup, the blow keeps charging.
func set_heavy_held(held: bool) -> void:
	_heavy_held = held


## Held through the windup, a light attack becomes the wide sweep.
func set_light_held(held: bool) -> void:
	_light_held = held


func set_external_lock(locked: bool) -> void:
	_external_lock = locked


# --- Queries for the controller ---------------------------------------------

func is_attacking() -> bool:
	return state == State.WINDUP or state == State.CHARGING \
			or state == State.ACTIVE or state == State.RECOVERY


## True from the first gesture of a spell until the hero has recovered from it.
func is_casting() -> bool:
	return state == State.CASTING


func is_charging() -> bool:
	return state == State.CHARGING


## True from the first step of a finisher until the sword is pulled free.
func is_finishing() -> bool:
	return is_attacking() and current_attack.is_finisher


## 0..1 while charging.
func get_charge_ratio() -> float:
	if state != State.CHARGING or current_attack == null:
		return 0.0
	return clampf(_state_time / current_attack.max_charge_time, 0.0, 1.0)


func is_blocking() -> bool:
	# A quick tap keeps the guard up until its parry window has passed.
	return state == State.IDLE and (_block_held or _parry_left > 0.0) and not _external_lock


## True while a blow would be parried instead of merely blocked.
func is_parrying() -> bool:
	return is_blocking() and _parry_left > 0.0


## True while the light button would answer with the counter attack.
func can_counter() -> bool:
	return _counter_left > 0.0 and counter_attack != null


## Stunned states take all control away from the player.
func is_stunned() -> bool:
	return state == State.STAGGER or state == State.GUARD_BROKEN


## Free movement is allowed only when idle (blocking slows it down).
func can_move() -> bool:
	return state == State.IDLE


## A roll may cut recovery short, but only after the sword's weight has been
## paid for; never windup, charging or the active swing.
func can_dodge() -> bool:
	if state == State.CASTING:
		return spells.can_dodge()
	return state == State.IDLE \
			or (state == State.RECOVERY and _state_time >= current_attack.dodge_cancel_time)


## True while the swing is too far along for a small blow to stop it.
func is_armored() -> bool:
	if current_attack == null or current_attack.armor <= 0.0:
		return false
	if state == State.WINDUP:
		return _state_time >= current_attack.windup_time * current_attack.armor_start_ratio
	return state == State.CHARGING or state == State.ACTIVE


## The hero may still turn during windup and charging to aim the swing.
func can_turn_while_attacking() -> bool:
	return state == State.WINDUP or state == State.CHARGING


## A spell can be aimed until it leaves the hand.
func can_turn_while_casting() -> bool:
	return state == State.CASTING and spells.is_gathering()


## Forward step speed this frame while attacking (m/s). The step swells and
## fades like a real weight shift instead of switching on and off.
func get_lunge_speed() -> float:
	if current_attack == null or _cleave_hits > 0:
		return 0.0  # leaning on someone with the blade: he stands firm
	if is_finishing() and is_instance_valid(finisher_target):
		return _get_finisher_stride()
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


## Steps in (or back) so that the great blow lands with the middle of the blade.
func _get_finisher_stride() -> float:
	if state != State.WINDUP:
		return 0.0
	var time_left: float = maxf(current_attack.windup_time * finisher_stride_ratio - _state_time, 0.05)
	var gap: float = finisher_target.distance_to(facing.global_position) - finisher_distance
	return clampf(gap / time_left, -finisher_back_step_speed, finisher_stride_speed)


## The hero was killed: the sword drops to his side.
func die() -> void:
	_interrupt(State.IDLE)
	_tween_pose(dead_pose, 0.5, Tween.EASE_IN)


## Cancels an attack or a spell in recovery (used when the hero rolls out of it).
func cancel_attack() -> void:
	if not is_attacking() and not is_casting():
		return
	_stop_casting()
	_end_swing()
	current_attack = null
	_combo_index = -1
	_set_state(State.IDLE)
	_tween_pose(rest_pose, 0.15, Tween.EASE_OUT)


# --- State machine ------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_state_time += delta
	_since_block_press += delta
	_parry_left = maxf(_parry_left - delta, 0.0)
	_counter_left = maxf(_counter_left - delta, 0.0)
	_update_glint()
	if _buffer_left > 0.0:
		_buffer_left -= delta
		if _buffer_left <= 0.0:
			_buffered_attack = &""

	match state:
		State.IDLE:
			_update_blocking()
			_update_rest_clearance(delta)
			if _buffered_attack != &"" and not _external_lock:
				_try_start_buffered(false)
		State.WINDUP:
			if _state_time >= current_attack.windup_time:
				if current_attack.chargeable and _heavy_held:
					_begin_charging(false)
				elif current_attack.held_version != null and _light_held:
					if _state_time >= current_attack.windup_time + held_version_delay:
						_begin_held_version()
				else:
					_enter_active(1.0)
		State.CHARGING:
			_process_charging()
		State.ACTIVE:
			if current_attack.cleaves:
				_process_cleave(delta)
			elif _state_time >= current_attack.active_time:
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


func _begin_charging(with_light: bool) -> void:
	_charges_with_light = with_light
	_charge_from = sword_pivot.quaternion
	_set_state(State.CHARGING)


## The button is still down at the top of the windup: a bigger blow begins.
func _begin_held_version() -> void:
	var attack: AttackData = current_attack.held_version
	if not stamina.try_consume(attack.stamina_cost):
		_enter_active(1.0)  # too tired: it stays an ordinary cut
		return
	current_attack = attack
	_begin_charging(true)
	attack_started.emit(attack)


func _process_charging() -> void:
	var ratio: float = get_charge_ratio()
	if not (_light_held if _charges_with_light else _heavy_held) or ratio >= 1.0:
		var power: float = lerpf(1.0, current_attack.charge_power_multiplier, ratio)
		charge_released.emit(power)
		_enter_active(power)
		return
	# The arms strain: the raised sword trembles harder the longer it is held.
	if _pose_tween != null and _pose_tween.is_valid():
		_pose_tween.kill()
	var tremble: float = charge_tremble_degrees * ratio
	var pose: Vector3 = current_attack.windup_pose + Vector3(
			randf_range(-tremble, tremble), randf_range(-tremble, tremble), randf_range(-tremble, tremble))
	var drawn: float = clampf(_state_time / maxf(held_version_draw_time, 0.01), 0.0, 1.0)
	if _charges_with_light and drawn < 1.0:
		sword_pivot.quaternion = _charge_from.slerp(_quat_of(pose), smoothstep(0.0, 1.0, drawn))
	else:
		sword_pivot.rotation_degrees = pose


func _try_start_buffered(chaining: bool) -> bool:
	if _buffered_attack == &"spell":
		# The sword has to come to rest first: the hand must be free.
		return not chaining and _try_start_spell()
	var attack: AttackData = null
	var next_index: int = -1
	if can_counter() and not chaining and _buffered_attack != &"heavy":
		_buffered_attack = &"counter"
	var reeling: Enemy = null
	if _buffered_attack == &"heavy" and finisher != null and finisher_attack != null:
		reeling = finisher.find_target()
		if reeling != null:
			_buffered_attack = &"finisher"
	match _buffered_attack:
		&"finisher":
			attack = finisher_attack
		&"counter":
			attack = counter_attack
			next_index = 1  # a following light attack goes on with the combo finisher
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
	_counter_left = 0.0
	_start_attack(attack)
	if reeling != null:
		finisher_target = reeling
		reeling.combat.hold_for_finisher(attack.windup_time + attack.active_time + 0.1)
	return true


func _try_start_spell() -> bool:
	_buffered_attack = &""
	_buffer_left = 0.0
	if spells == null or not spells.try_begin():
		return false
	_counter_left = 0.0
	_set_state(State.CASTING)
	# The sword goes aside in one hand, by the shortest way.
	_append_slerp(_new_pose_tween(), sword_pivot.quaternion, _quat_of(spells.spell.sword_pose),
			spells.spell.cast_time * 0.6, Tween.EASE_OUT)
	return true


func _on_spell_released(spell: SpellData) -> void:
	_shake(spell.camera_shake)
	Events.spell_cast.emit(spell.id)
	var rest: Vector3 = _clear_rest_pose()
	var tween: Tween = _new_pose_tween()
	_append_slerp(tween, sword_pivot.quaternion, _quat_of(rest), spell.recovery_time, Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void: sword_pivot.rotation_degrees = rest)


func _on_spell_finished() -> void:
	if state == State.CASTING:
		_set_state(State.IDLE)


func _stop_casting() -> void:
	if spells != null:
		spells.interrupt()


func _start_attack(attack: AttackData) -> void:
	var pull_free: bool = _blade_in_target and state == State.RECOVERY
	var chaining: bool = state == State.RECOVERY
	_blade_in_target = false
	_end_swing()
	current_attack = attack
	current_power = 1.0
	finisher_target = null
	_set_state(State.WINDUP)
	# Slow, heavy lift: fast at first, easing into the top of the windup.
	if pull_free:
		_pull_free_into(attack)
	elif chaining or attack == counter_attack:
		# Straight out of the guard or the last swing, the shortest way round.
		var tween: Tween = _new_pose_tween()
		_append_slerp(tween, sword_pivot.quaternion, _quat_of(attack.windup_pose), attack.windup_time * 0.9, Tween.EASE_OUT)
		tween.tween_callback(func() -> void: sword_pivot.rotation_degrees = attack.windup_pose)
	else:
		_tween_pose(attack.windup_pose, attack.windup_time, Tween.EASE_OUT)
	attack_started.emit(attack)


## Chaining out of a blow that landed: the sword first springs back and up out of
## the target, then goes over into the next windup. Swinging straight to the next
## windup would drag it through the target's body.
func _pull_free_into(attack: AttackData) -> void:
	var lift: Quaternion = _lifted(_recoil_quat)
	var time: float = attack.windup_time
	var tween: Tween = _new_pose_tween()
	_append_slerp(tween, sword_pivot.quaternion, _recoil_quat, time * 0.15, Tween.EASE_OUT)
	_append_slerp(tween, _recoil_quat, lift, time * 0.4, Tween.EASE_IN_OUT)
	_append_slerp(tween, lift, _quat_of(attack.windup_pose), time * 0.4, Tween.EASE_IN_OUT)
	# Same pose, written as the angles the strike starts from.
	tween.tween_callback(func() -> void: sword_pivot.rotation_degrees = attack.windup_pose)


func _enter_active(power: float) -> void:
	current_power = power
	_blade_in_target = false
	_cleave_hits = 0
	_set_state(State.ACTIVE)
	if current_attack.cleaves:
		_cleave_time = 0.0
		_cleave_push_left = cleave_push_time
		if _pose_tween != null and _pose_tween.is_valid():
			_pose_tween.kill()
		sword_pivot.rotation_degrees = current_attack.windup_pose
	else:
		# The blade accelerates through the arc.
		_tween_pose(current_attack.strike_pose, current_attack.active_time, Tween.EASE_IN)
	hitbox.activate(current_attack, power)
	if sword_trail != null:
		sword_trail.start()


## Turns the blade by hand instead of with a tween: after a hit it keeps leaning on
## the enemy and only moves on as he is thrown out of the way.
func _process_cleave(delta: float) -> void:
	var attack: AttackData = current_attack
	var before: Vector3 = hitbox.ease_out_of_targets(_get_cleave_pose(_cleave_time), attack.windup_pose)
	_cleave_time = _get_time_of_cleave_pose(before)
	var wanted_time: float = minf(_cleave_time + delta, attack.active_time)
	var free_share: float = hitbox.get_free_share(before, _get_cleave_pose(wanted_time))
	if free_share >= 1.0:
		_cleave_time = wanted_time
	else:
		var reached: float = lerpf(_get_cleave_progress(_cleave_time), _get_cleave_progress(wanted_time), free_share)
		_cleave_time = _get_cleave_time(reached)
		_cleave_push_left -= delta
	sword_pivot.rotation_degrees = _get_cleave_pose(_cleave_time)
	if _cleave_time >= attack.active_time - 0.0001:
		_enter_recovery()
	elif _cleave_push_left <= 0.0:
		_stop_blade(sword_pivot.rotation_degrees)


## The blade gathers speed through the arc.
func _get_cleave_progress(time: float) -> float:
	return pow(clampf(time / current_attack.active_time, 0.0, 1.0), 2.0)


func _get_cleave_time(progress: float) -> float:
	return sqrt(clampf(progress, 0.0, 1.0)) * current_attack.active_time


func _get_time_of_cleave_pose(pose: Vector3) -> float:
	var arc: Vector3 = current_attack.strike_pose - current_attack.windup_pose
	return _get_cleave_time((pose - current_attack.windup_pose).dot(arc) / arc.length_squared())


func _get_cleave_pose(time: float) -> Vector3:
	return current_attack.windup_pose.lerp(current_attack.strike_pose, _get_cleave_progress(time))


func _enter_recovery() -> void:
	_end_swing()
	_set_state(State.RECOVERY)
	# Shortest way back to the guard (no sweeping back through the arc).
	var rest: Vector3 = _clear_rest_pose()
	var tween: Tween = _new_pose_tween()
	var from: Quaternion = sword_pivot.quaternion
	var time: float = current_attack.recovery_time
	if current_attack.cleaves:
		# Up and over, not back through whoever is still standing in front.
		var lift: Quaternion = _lifted(from)
		_append_slerp(tween, from, lift, time * 0.45, Tween.EASE_IN_OUT)
		from = lift
		time *= 0.55
	_append_slerp(tween, from, _quat_of(rest), time, Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void: sword_pivot.rotation_degrees = rest)


func _end_swing() -> void:
	_cleave_hits = 0
	hitbox.deactivate()
	if sword_trail != null:
		sword_trail.stop()


func _set_state(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	state_changed.emit(new_state)


# --- Blocking -----------------------------------------------------------------

## Each fresh press gives a short window; pressing in a hurry shrinks it.
func _open_parry_window() -> void:
	if _since_block_press < parry_spam_time:
		_current_parry_window = maxf(_current_parry_window * 0.5, parry_window_min)
	else:
		_current_parry_window = parry_window
	_since_block_press = 0.0
	_parry_left = _current_parry_window


func _parry(hit: HitData) -> void:
	hit.blocked = true
	hit.parried = true
	_parry_left = 0.0
	_since_block_press = INF  # a clean parry wipes the mashing penalty
	_counter_left = counter_window
	_spawn_block_effect(1.7)
	HitStop.freeze(parry_hit_stop)
	_shake(2.5)
	hit_parried.emit(hit)


func _update_glint() -> void:
	if _sword_material == null:
		return
	var left: float = _counter_left / counter_window if counter_window > 0.0 else 0.0
	_sword_material.emission_energy_multiplier = counter_glint_energy * sqrt(left)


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


func _spawn_block_effect(size: float = 1.0) -> void:
	if block_effect == null:
		return
	var effect: Node3D = block_effect.instantiate() as Node3D
	var world: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	world.add_child(effect)
	# Where the blade crosses in front of the chest.
	effect.global_position = facing.global_position + Vector3.UP * 1.3 - facing.global_basis.z * 0.6
	effect.global_basis = facing.global_basis.scaled(Vector3.ONE * size)


# --- Being hit ----------------------------------------------------------------

func _on_hurtbox_hit_received(hit: HitData) -> void:
	if is_blocking() and _is_in_block_arc(hit):
		if is_parrying():
			_parry(hit)
			return
		hit.blocked = true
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

	var holds: bool = is_armored() and hit.poise_damage <= current_attack.armor \
			and hit.damage < health.current_health
	# Before the damage: a killing blow decides which way he falls.
	knockback.apply(hit.knockback * (armored_knockback_scale if holds else 1.0))
	health.take_damage(hit.damage)
	if holds:
		_shake(2.0)
		hit_shrugged_off.emit(hit)
		return
	if not health.is_dead():
		_interrupt(State.STAGGER)
		_tween_pose(rest_pose + Vector3(25.0, 0.0, 0.0), 0.15, Tween.EASE_OUT)
		staggered.emit()
	_shake(2.0)


func _interrupt(new_state: State) -> void:
	_stop_casting()
	_end_swing()
	current_attack = null
	_combo_index = -1
	_buffered_attack = &""
	_buffer_left = 0.0
	_counter_left = 0.0
	_set_state(new_state)


# --- Dealing hits -------------------------------------------------------------

func _on_hitbox_hit_landed(hurtbox_hit: HurtboxComponent, hit: HitData) -> void:
	# Charged blows freeze and shake a little longer.
	HitStop.freeze(hit.attack.hit_stop_time * sqrt(hit.power))
	_shake(hit.attack.camera_shake * hit.power)
	var target: Node3D = hurtbox_hit.owner as Node3D
	attack_hit.emit(target, hit)
	Events.hit_landed.emit(hit.attacker, target, hit.damage)


## The edge met something solid.
func _on_blade_stopped(contact_rotation_degrees: Vector3, _contact_point: Vector3) -> void:
	if state != State.ACTIVE or current_attack == null:
		return
	if not current_attack.cleaves:
		_stop_blade(contact_rotation_degrees)
		return
	# A cleaving blade only pauses here; _process_cleave carries on.
	sword_pivot.rotation_degrees = contact_rotation_degrees
	_cleave_time = _get_time_of_cleave_pose(contact_rotation_degrees)
	_cleave_push_left = cleave_push_time
	_cleave_hits += 1


## The sword stops where it touched instead of passing through, bites for a moment,
## springs back, is pulled up clear of the target and only then returns to the guard.
func _stop_blade(contact_rotation_degrees: Vector3) -> void:
	var tween: Tween = _new_pose_tween()
	sword_pivot.rotation_degrees = contact_rotation_degrees
	_end_swing()
	_set_state(State.RECOVERY)

	var arc: Vector3 = current_attack.strike_pose - current_attack.windup_pose
	var recoil: Vector3 = contact_rotation_degrees
	if arc.length() > 0.01:
		recoil -= arc.normalized() * blade_recoil_degrees
	# Pull the blade straight up (in its own vertical plane), so it leaves the
	# target upwards instead of sweeping sideways through it.
	var recoil_q: Quaternion = _quat_of(recoil)
	var lift_q: Quaternion = _lifted(recoil_q)
	_recoil_quat = recoil_q
	_blade_in_target = true
	var rest: Vector3 = _clear_rest_pose()
	var settle_time: float = maxf(current_attack.recovery_time - blade_bite_time
			- blade_recoil_time - blade_lift_time, 0.12)

	tween.tween_interval(blade_bite_time)
	tween.tween_property(sword_pivot, ^"rotation_degrees", recoil, blade_recoil_time) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_append_slerp(tween, recoil_q, lift_q, blade_lift_time, Tween.EASE_IN_OUT)
	_append_slerp(tween, lift_q, _quat_of(rest), settle_time, Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void: sword_pivot.rotation_degrees = rest)


## The same pose with the blade raised upright, in its own vertical plane.
func _lifted(from: Quaternion) -> Quaternion:
	var blade_dir: Vector3 = (from * Vector3.UP).normalized()
	if blade_dir.dot(Vector3.UP) <= -0.95:
		return from
	return (Quaternion(blade_dir, Vector3.UP) * from).normalized()


## While idle, raise the resting sword just enough that it never sinks into an
## enemy or a wall the hero walks up to.
func _update_rest_clearance(delta: float) -> void:
	if _was_blocking or health.is_dead():
		return
	if _pose_tween != null and _pose_tween.is_running():
		_rest_lift = -1.0  # the tween owns the sword for now
		return
	if _rest_lift < 0.0:
		# Pick up from wherever the last tween left the sword.
		_rest_lift = clampf(sword_pivot.rotation_degrees.x - rest_pose.x, 0.0, rest_clearance_max_lift)
	var target: float = _clear_rest_pose().x - rest_pose.x
	_rest_lift = move_toward(_rest_lift, target, rest_clearance_speed * delta)
	sword_pivot.rotation_degrees = rest_pose + Vector3(_rest_lift, 0.0, 0.0)


## The rest pose, tilted up just enough to keep the blade out of things.
func _clear_rest_pose() -> Vector3:
	var lift: float = 0.0
	while lift < rest_clearance_max_lift:
		var pose: Vector3 = rest_pose + Vector3(lift, 0.0, 0.0)
		if hitbox.is_blade_clear(pose, rest_clearance_mask):
			return pose
		lift += 10.0
	return rest_pose + Vector3(rest_clearance_max_lift, 0.0, 0.0)


## Extra upward tilt the resting sword currently has to stay clear (degrees).
func get_rest_lift() -> float:
	return maxf(_rest_lift, 0.0)


# --- Feel helpers ---------------------------------------------------------------

func _shake(amplitude: float) -> void:
	if shake_emitter == null or shake_emitter.noise == null or amplitude <= 0.0:
		return
	shake_emitter.noise.amplitude = amplitude
	shake_emitter.emit()


func _new_pose_tween() -> Tween:
	if _pose_tween != null and _pose_tween.is_valid():
		_pose_tween.kill()
	_pose_tween = create_tween()
	_pose_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	return _pose_tween


## Appends a rotation along the shortest path (quaternion slerp) to `tween`.
func _append_slerp(tween: Tween, from: Quaternion, to: Quaternion, duration: float,
		ease_type: Tween.EaseType) -> void:
	tween.tween_method(func(weight: float) -> void:
		sword_pivot.quaternion = from.slerp(to, weight),
		0.0, 1.0, maxf(duration, 0.01)).set_trans(Tween.TRANS_CUBIC).set_ease(ease_type)


func _quat_of(rotation_deg: Vector3) -> Quaternion:
	var radians: Vector3 = Vector3(deg_to_rad(rotation_deg.x), deg_to_rad(rotation_deg.y), deg_to_rad(rotation_deg.z))
	return Basis.from_euler(radians, sword_pivot.rotation_order).get_rotation_quaternion()


func _tween_pose(target: Vector3, duration: float, ease_type: Tween.EaseType) -> void:
	_new_pose_tween()
	_pose_tween.tween_property(sword_pivot, ^"rotation_degrees", target, maxf(duration, 0.01)) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(ease_type)
